extends Node
## 第 2 周：第一关完整规则（V0.12 数值子集）
## 对照 HTML：tick() / playerAttack() / playerStrike() / enemyAttack() / killEnemy() /
##           newEnemy()+adjust12() / stageClear() / addXp() / maybePotion() / playerDeath()
## 待后续实现：装备与掉落、卷轴、天赋效果、主动技能、精英怪、外观、离线结算

signal player_hit(uid: int, dmg: int, crit: bool)
signal enemy_hit_player(dmg: int)
signal enemy_died(uid: int, gold_gain: int, xp_gain: int)
signal enemy_spawned
signal player_died(new_stage: int)
signal stage_cleared(stage: int, first: bool)
signal level_up(new_level: int)
signal potion_used(kind: String, restore: int, cost: int)
signal state_changed

const StatsCalc = preload("res://scripts/core/stats_calc.gd")
const LOGIC_STEP := 0.1
const AUTOSAVE_SEC := 5.0
const MAX_LEVEL := 10
const MAX_STAGE := 10
const SPAWN_DELAY := 0.55
const SPAWN_DELAY_AFTER_CLEAR := 0.8
const SPAWN_DELAY_AFTER_DEATH := 0.8
const INITIAL_SPAWN_TIMER := 0.2
const TOUCH_FIRST_MIN := 0.45
const TOUCH_FIRST_VAR := 0.25
const HP_REGEN := 0.0012
const POTION_HP_CD := 8.0
const POTION_MP_CD := 7.0
const SAVE_PATH := "user://save_starlight.json"
const SAVE_VERSION := 1

var base_player: Dictionary = {}
var weapons_cfg: Dictionary = {}
var stages: Array = []
var stage_waves: Array = []
var monsters: Dictionary = {}
var affinities: Dictionary = {}

var stats: Dictionary = {}
var level := 1
var xp := 0
var xp_next := 74
var attr_points := 0
var skill_points := 5
var gold := 156
var hp := 150.0
var mp := 120.0
var stage := 1
var stage_kills := 0
var group_index := 0
var wins: Array = []
var deaths := 0
var total_kills := 0
var loop := false
var paused := false
var cleared := false
var auto_save := true
var auto_potion := true
var hp_threshold := 45
var mp_threshold := 30
var hp_potion: Dictionary = {}
var mp_potion: Dictionary = {}
var hp_potion_cd := 0.0
var mp_potion_cd := 0.0
var game_clock := 0.0
var player_cd := 0.0
var spawn_timer := INITIAL_SPAWN_TIMER
var enemies: Array = []
var target_uid := 0
var gold_bonus := 0.0

var _acc := 0.0
var _save_acc := 0.0
var _uid_counter := 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_init_refs()
	if not load_game():
		load_new_game()

func _process(delta: float) -> void:
	advance(delta)

func seed_rng(s: int) -> void:
	_rng.seed = s

func _init_refs() -> void:
	base_player = RefData.new_player
	weapons_cfg = RefData.equipment.get("weapons", {})
	stages = RefData.balance.get("stages", [])
	stage_waves = RefData.waves.get("waves", [])
	monsters = RefData.waves.get("monsters", {})
	affinities = RefData.waves.get("affinities", {})

func load_new_game() -> void:
	_init_refs()
	level = int(base_player.get("level", 1))
	xp = int(base_player.get("xp", 0))
	xp_next = int(base_player.get("xpNext", _xp_need(level)))
	attr_points = int(base_player.get("attrPoints", 0))
	skill_points = int(base_player.get("skillPoints", 5))
	gold = int(base_player.get("gold", 0))
	stage = int(base_player.get("stage", 1))
	stage_kills = int(base_player.get("stageKills", 0))
	# V0.12 freshV4：新开局 groupIndex=0（先刷第一组 ['slime']）。new_player.json 是中局快照，groupIndex=1 不能套用
	group_index = 0
	wins = []
	deaths = 0
	total_kills = 0
	var st: Dictionary = base_player.get("settings", {})
	loop = bool(st.get("loop", false))
	auto_potion = bool(st.get("autoPotion", true))
	hp_threshold = int(st.get("hpThreshold", 45))
	mp_threshold = int(st.get("mpThreshold", 30))
	hp_potion = base_player.get("hpPotion", {})
	mp_potion = base_player.get("mpPotion", {})
	_recalc_stats()
	hp = clampf(float(base_player.get("hp", stats["max_hp"])), 1.0, float(stats["max_hp"]))
	mp = clampf(float(base_player.get("mp", stats["max_mp"])), 0.0, float(stats["max_mp"]))
	enemies = []
	target_uid = 0
	player_cd = 0.0
	spawn_timer = INITIAL_SPAWN_TIMER
	hp_potion_cd = 0.0
	mp_potion_cd = 0.0
	game_clock = 0.0
	_acc = 0.0
	_save_acc = 0.0
	cleared = false
	paused = false

func restart() -> void:
	load_new_game()
	save_game()
	state_changed.emit()

func set_paused(value: bool) -> void:
	paused = value
	state_changed.emit()

func _recalc_stats() -> void:
	stats = StatsCalc.compute(base_player, weapons_cfg, level)

func advance(delta: float) -> void:
	if paused:
		_acc = 0.0
		return
	_acc += delta
	var guard := 0
	while _acc >= LOGIC_STEP and guard < 60:
		_acc -= LOGIC_STEP
		step(LOGIC_STEP)
		guard += 1
	if guard >= 60:
		_acc = 0.0

func step(dt: float) -> void:
	if paused or cleared:
		return
	# 1) 无存活敌人时计时刷怪
	if enemies.is_empty():
		spawn_timer -= dt
		if spawn_timer <= 0.0:
			_spawn_group()
	game_clock += dt
	# 2) 生命 / 魔力恢复
	hp = minf(float(stats["max_hp"]), hp + float(stats["max_hp"]) * HP_REGEN * dt)
	mp = minf(float(stats["max_mp"]), mp + float(stats["mp_regen"]) * dt)
	# 3) 玩家攻击 + 怪物行动
	player_cd -= dt
	if not enemies.is_empty():
		_refresh_target()
		if player_cd <= 0.0:
			_player_attack()
			player_cd += float(stats["attack_interval"])
		for e in enemies.duplicate():
			if hp <= 0.0:
				break
			if not bool(e.get("alive", false)):
				continue
			_enemy_step(e, dt)
	# 4) 药水与死亡
	if hp > 0.0:
		_maybe_potion(dt)
	if hp <= 0.0:
		_player_death()
	# 5) 自动存档
	if auto_save:
		_save_acc += dt
		if _save_acc >= AUTOSAVE_SEC:
			_save_acc = 0.0
			save_game()

# ---------- 关卡与刷怪 ----------

func kills_needed() -> int:
	if stage >= 1 and stage <= stages.size():
		return int(stages[stage - 1].get("count", 12))
	return 12

func stage_name() -> String:
	if stage >= 1 and stage <= stages.size():
		return str(stages[stage - 1].get("name", "未知"))
	return "未知"

func _stage_groups(st: int) -> Array:
	if st >= 1 and st <= stage_waves.size():
		return stage_waves[st - 1].get("groups", [])
	return []

func _spawn_group() -> void:
	if paused or cleared:
		return
	if stage_kills >= kills_needed():
		return
	var groups: Array = _stage_groups(stage)
	if groups.is_empty():
		groups = [["slime"]]
	var ids: Array = groups[group_index % groups.size()]
	group_index += 1
	for id in ids:
		enemies.append(_new_enemy(str(id)))
	_refresh_target()
	spawn_timer = 0.0
	enemy_spawned.emit()

func _new_enemy(id: String) -> Dictionary:
	var row: Dictionary = stages[clampi(stage - 1, 0, max(0, stages.size() - 1))]
	var tmpl: Dictionary = monsters.get(id, monsters.get("slime", {}))
	var etype: String = str(tmpl.get("type", "contact"))
	var small := 1.0
	if etype == "buff":
		small = 0.86
	elif etype == "summon":
		small = 1.08
	var e_hp: float = float(round(float(row.get("hp", 155)) * small))
	var atk_dmg := 0.0
	if float(tmpl.get("attackDmg", 0.0)) > 0.0:
		atk_dmg = float(row.get("hit", 0)) * (0.65 if etype == "buff" else 1.0)
		atk_dmg = round(atk_dmg)
	var touch_dmg := 0.0
	if float(tmpl.get("touchDmg", 0.0)) > 0.0:
		touch_dmg = float(row.get("touch", 0))
	var atk_interval: float = float(tmpl.get("attackInterval", 99.0))
	_uid_counter += 1
	return {
		"uid": _uid_counter,
		"id": id,
		"name": str(tmpl.get("name", id)),
		"type": etype,
		"hp": e_hp,
		"max_hp": e_hp,
		"def": float(row.get("def", 0)),
		"touch_dmg": touch_dmg,
		"touch_interval": float(tmpl.get("touchInterval", 1.2)),
		"touch_timer": TOUCH_FIRST_MIN + _rng.randf() * TOUCH_FIRST_VAR,
		"attack_dmg": atk_dmg,
		"attack_interval": atk_interval,
		"attack_cd": float(tmpl.get("attackFirst", atk_interval)),
		"windup": 0.0,
		"windup_duration": float(tmpl.get("windupDuration", 0.35)),
		"exp": int(row.get("xp", 0)),
		"gold": int(row.get("gold", 0)),
		"alive": true,
		"age": 0.0,
	}

# ---------- 目标与攻击 ----------

func _refresh_target() -> void:
	var best_uid := 0
	var best_score := 99999.0
	for e in enemies:
		if not bool(e.get("alive", false)) or float(e.get("hp", 0.0)) <= 0.0:
			continue
		var p := 3
		match str(e.get("type", "")):
			"minion":
				p = 0
			"buff":
				p = 1
			"summon":
				p = 2
		var score: float = float(p) * 100.0 + float(e.get("hp", 0.0)) / maxf(1.0, float(e.get("max_hp", 1.0)))
		if score < best_score:
			best_score = score
			best_uid = int(e.get("uid", 0))
	target_uid = best_uid

func _target_enemy() -> Dictionary:
	for e in enemies:
		if int(e.get("uid", 0)) == target_uid and bool(e.get("alive", false)):
			return e
	return {}

func _player_attack() -> void:
	var e: Dictionary = _target_enemy()
	if e.is_empty():
		return
	var crit: bool = _rng.randf() < float(stats["crit_rate"])
	var e_def: float = float(e.get("def", 0.0))
	var factor: float = (0.95 + _rng.randf() * 0.1) * (float(stats["crit_dmg"]) if crit else 1.0)
	var ratio: float = 80.0 / (e_def + 80.0)
	if str(stats["weapon_mode"]) == "magic":
		ratio = _element_multiplier(str(e.get("id", "")), "magic")
	var dmg: int = max(1, int(floor(float(stats["attack"]) * ratio * factor)))
	e["hp"] = float(e.get("hp", 0.0)) - float(dmg)
	player_hit.emit(int(e["uid"]), dmg, crit)
	if float(e.get("hp", 0.0)) <= 0.0:
		_kill_enemy(e)

func _element_multiplier(id: String, element: String) -> float:
	var aff: Array = affinities.get(id, [])
	if aff.size() >= 2:
		if str(aff[0]) == element:
			return 1.5
		if str(aff[1]) == element:
			return 0.5
	return 1.0

func _enemy_step(e: Dictionary, dt: float) -> void:
	e["age"] = float(e.get("age", 0.0)) + dt
	if float(e.get("touch_dmg", 0.0)) > 0.0:
		e["touch_timer"] = float(e["touch_timer"]) - dt
		if float(e["touch_timer"]) <= 0.0:
			_enemy_attack(e, float(e["touch_dmg"]), str(e.get("type", "")) == "summon")
			if hp <= 0.0:
				return
			e["touch_timer"] = float(e["touch_timer"]) + float(e["touch_interval"])
	if not bool(e.get("alive", false)):
		return
	if float(e.get("attack_dmg", 0.0)) > 0.0:
		if float(e["windup"]) > 0.0:
			e["windup"] = float(e["windup"]) - dt
			if float(e["windup"]) <= 0.0:
				_enemy_attack(e, float(e["attack_dmg"]), str(e.get("type", "")) == "ranged")
				e["windup"] = 0.0
				e["attack_cd"] = float(e["attack_interval"])
		else:
			e["attack_cd"] = float(e["attack_cd"]) - dt
			if float(e["attack_cd"]) <= 0.0:
				e["windup"] = float(e["windup_duration"])

func _enemy_attack(e: Dictionary, raw: float, magic: bool) -> void:
	var def: float = float(stats["magic_defense"]) if magic else float(stats["defense"])
	var k: float = maxf(18.0, raw * 2.5)
	var dr: float = minf(0.75, def / (def + k))
	var dmg: int = max(1, int(floor(raw * (1.0 - dr))))
	hp -= float(dmg)
	enemy_hit_player.emit(dmg)

# ---------- 击杀与奖励 ----------

func _kill_enemy(e: Dictionary) -> void:
	if not bool(e.get("alive", false)):
		return
	e["alive"] = false
	stage_kills += 1
	total_kills += 1
	var gold_gain: int = int(floor(float(e.get("gold", 0.0)) * (1.0 + gold_bonus)))
	var xp_gain: int = int(e.get("exp", 0))
	gold += gold_gain
	enemy_died.emit(int(e["uid"]), gold_gain, xp_gain)
	add_xp(xp_gain)
	var kept: Array = []
	for x in enemies:
		if bool(x.get("alive", false)):
			kept.append(x)
	enemies = kept
	_refresh_target()
	if stage_kills >= kills_needed():
		_stage_clear()
		return
	if enemies.is_empty():
		spawn_timer = SPAWN_DELAY

func _xp_need(lv: int) -> int:
	return 45 + lv * 25 + lv * lv * 4

func add_xp(n: int) -> void:
	xp += n
	while xp >= xp_next and level < MAX_LEVEL:
		xp -= xp_next
		level += 1
		attr_points += 3
		skill_points += 1
		xp_next = _xp_need(level)
		_recalc_stats()
		hp = float(stats["max_hp"])
		mp = float(stats["max_mp"])
		level_up.emit(level)
	if level >= MAX_LEVEL:
		xp = mini(xp, xp_next)

func _stage_clear() -> void:
	var n := stage
	var first: bool = not wins.has(n)
	if first:
		wins.append(n)
		var row: Dictionary = stages[clampi(n - 1, 0, max(0, stages.size() - 1))]
		var fg: int = int(row.get("firstGold", 0))
		var fx: int = int(row.get("firstXp", 0))
		if fg != 0 or fx != 0:
			gold += fg
			add_xp(fx)
	enemies = []
	target_uid = 0
	group_index = 0
	spawn_timer = SPAWN_DELAY_AFTER_CLEAR
	if loop:
		stage_kills = 0
	elif n < MAX_STAGE:
		hp = minf(float(stats["max_hp"]), hp + 0.35 * float(stats["max_hp"]))
		mp = minf(float(stats["max_mp"]), mp + 0.35 * float(stats["max_mp"]))
		stage += 1
		stage_kills = 0
	else:
		cleared = true
		paused = true
	stage_cleared.emit(n, first)

# ---------- 药水与死亡 ----------

func _maybe_potion(dt: float) -> void:
	hp_potion_cd = maxf(0.0, hp_potion_cd - dt)
	mp_potion_cd = maxf(0.0, mp_potion_cd - dt)
	if not auto_potion:
		return
	var hp_cost: int = int(hp_potion.get("cost", 0))
	if hp_potion_cd <= 0.0 and hp > 0.0 and hp < float(stats["max_hp"]) * float(hp_threshold) / 100.0 and gold >= hp_cost:
		gold -= hp_cost
		var restore: int = int(maxf(float(hp_potion.get("restore", 0)), round(float(stats["max_hp"]) * float(hp_potion.get("heal", 0.0)))))
		hp = minf(float(stats["max_hp"]), hp + float(restore))
		hp_potion_cd = POTION_HP_CD
		potion_used.emit("hp", restore, hp_cost)
	var mp_cost: int = int(mp_potion.get("cost", 0))
	if mp_potion_cd <= 0.0 and mp < float(stats["max_mp"]) * float(mp_threshold) / 100.0 and gold >= mp_cost:
		gold -= mp_cost
		var restore_mp: int = int(maxf(float(mp_potion.get("restore", 0)), round(float(stats["max_mp"]) * float(mp_potion.get("heal", 0.0)))))
		mp = minf(float(stats["max_mp"]), mp + float(restore_mp))
		mp_potion_cd = POTION_MP_CD
		potion_used.emit("mp", restore_mp, mp_cost)

func _player_death() -> void:
	deaths += 1
	if loop:
		stage_kills = 0
		group_index = 0
	else:
		stage = maxi(1, stage - 1)
		stage_kills = 0
		group_index = 0
	hp = maxf(1.0, floor(float(stats["max_hp"]) * 0.58))
	mp = floor(float(stats["max_mp"]) * 0.45)
	hp_potion_cd = 0.0
	mp_potion_cd = 0.0
	enemies = []
	target_uid = 0
	spawn_timer = SPAWN_DELAY_AFTER_DEATH
	player_died.emit(stage)

# ---------- 最小存档 ----------

func to_save() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"level": level,
		"xp": xp,
		"xp_next": xp_next,
		"attr_points": attr_points,
		"skill_points": skill_points,
		"gold": gold,
		"stage": stage,
		"stage_kills": stage_kills,
		"group_index": group_index,
		"wins": wins,
		"deaths": deaths,
		"total_kills": total_kills,
		"hp": hp,
		"mp": mp,
		"loop": loop,
		"auto_potion": auto_potion,
		"hp_threshold": hp_threshold,
		"mp_threshold": mp_threshold,
		"saved_at": int(Time.get_unix_time_from_system()),
	}

func save_game() -> bool:
	if not auto_save:
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_save(), "  "))
	f.close()
	return true

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	if int(d.get("version", 0)) != SAVE_VERSION:
		return false
	_init_refs()
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	xp_next = int(d.get("xp_next", _xp_need(level)))
	attr_points = int(d.get("attr_points", 0))
	skill_points = int(d.get("skill_points", 0))
	gold = int(d.get("gold", 0))
	stage = int(d.get("stage", 1))
	stage_kills = int(d.get("stage_kills", 0))
	group_index = int(d.get("group_index", 0))
	wins = d.get("wins", [])
	deaths = int(d.get("deaths", 0))
	total_kills = int(d.get("total_kills", 0))
	loop = bool(d.get("loop", false))
	auto_potion = bool(d.get("auto_potion", true))
	hp_threshold = int(d.get("hp_threshold", 45))
	mp_threshold = int(d.get("mp_threshold", 30))
	hp_potion = base_player.get("hpPotion", {})
	mp_potion = base_player.get("mpPotion", {})
	_recalc_stats()
	hp = clampf(float(d.get("hp", stats["max_hp"])), 1.0, float(stats["max_hp"]))
	mp = clampf(float(d.get("mp", stats["max_mp"])), 0.0, float(stats["max_mp"]))
	enemies = []
	target_uid = 0
	player_cd = 0.0
	spawn_timer = INITIAL_SPAWN_TIMER
	hp_potion_cd = 0.0
	mp_potion_cd = 0.0
	game_clock = 0.0
	_acc = 0.0
	_save_acc = 0.0
	cleared = false
	return true

# ---------- 界面用的小工具 ----------

func hp_ratio() -> float:
	return clampf(hp / float(stats["max_hp"]), 0.0, 1.0)

func mp_ratio() -> float:
	return clampf(mp / float(stats["max_mp"]), 0.0, 1.0)

func xp_ratio() -> float:
	return clampf(float(xp) / maxf(1.0, float(xp_next)), 0.0, 1.0)
