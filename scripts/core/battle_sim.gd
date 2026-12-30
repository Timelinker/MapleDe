extends Node
## 第 1 周战斗原型：自动攻击一只史莱姆（V0.12 数值子集）
## 对照 HTML：tick() / playerAttack() / playerStrike() / enemyAttack() / killEnemy() / newEnemy() + adjust12()
## 尚未实现（留给第 2 周以后）：升级、关卡通关与首通奖励、装备与掉落、元素与技能、精英怪

signal player_hit(dmg: int, crit: bool)
signal enemy_hit_player(dmg: int)
signal enemy_died(gold_gain: int, xp_gain: int)
signal enemy_spawned
signal player_died
signal state_changed

const StatsCalc = preload("res://scripts/core/stats_calc.gd")
const STAGE_INDEX := 0
const MONSTER_ID := "slime"
const SPAWN_DELAY := 0.55
const INITIAL_SPAWN_TIMER := 0.2
const TOUCH_FIRST_MIN := 0.45
const TOUCH_FIRST_VAR := 0.25

var stats: Dictionary = {}
var hp := 150.0
var mp := 120.0
var gold := 156
var xp := 0
var kills := 0
var paused := false
var enemy: Dictionary = {}
var player_cd := 0.0
var spawn_timer := INITIAL_SPAWN_TIMER
var gold_bonus := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	load_player()

func load_player() -> void:
	var np: Dictionary = RefData.new_player
	stats = StatsCalc.compute(np, RefData.equipment.get("weapons", {}))
	hp = clampf(float(np.get("hp", stats["max_hp"])), 1.0, float(stats["max_hp"]))
	mp = clampf(float(np.get("mp", stats["max_mp"])), 0.0, float(stats["max_mp"]))
	gold = int(np.get("gold", 0))
	xp = int(np.get("xp", 0))
	kills = 0
	enemy = {}
	player_cd = 0.0
	spawn_timer = INITIAL_SPAWN_TIMER

func restart() -> void:
	paused = false
	load_player()
	state_changed.emit()

func set_paused(value: bool) -> void:
	paused = value
	state_changed.emit()

func _process(delta: float) -> void:
	step(delta)

func step(dt: float) -> void:
	if paused:
		return
	# 1) 无敌人时计时，到点刷怪（V0.12：spawnTimer<=0 -> spawnGroup）
	if enemy.is_empty():
		spawn_timer -= dt
		if spawn_timer <= 0.0:
			_spawn_enemy()
	# 2) 生命 / 魔力恢复（maxHP*0.0012*dt；mpRegen*dt）
	hp = minf(float(stats["max_hp"]), hp + float(stats["max_hp"]) * StatsCalc.HP_REGEN_RATE * dt)
	mp = minf(float(stats["max_mp"]), mp + float(stats["mp_regen"]) * dt)
	if enemy.is_empty():
		return
	# 3) 玩家自动攻击（playerCd<=0 -> playerAttack，然后 playerCd += 武器速度）
	player_cd -= dt
	if player_cd <= 0.0:
		_player_attack()
		player_cd += float(stats["attack_interval"])
		if enemy.is_empty():
			return
	# 4) 怪物接触伤害（touchTimer<=0 -> enemyAttack，然后 touchTimer += touchInterval）
	enemy["touch_timer"] = float(enemy["touch_timer"]) - dt
	if float(enemy["touch_timer"]) <= 0.0:
		var touch: float = float(enemy["touch_dmg"])
		_enemy_attack(touch)
		if enemy.is_empty():
			return
		enemy["touch_timer"] = float(enemy["touch_timer"]) + float(enemy["touch_interval"])

func _spawn_enemy() -> void:
	var stages: Array = RefData.balance.get("stages", [])
	if stages.is_empty():
		return
	var row: Dictionary = stages[STAGE_INDEX]
	var tmpl: Dictionary = RefData.waves.get("monsters", {}).get(MONSTER_ID, {})
	var e_hp := float(row.get("hp", 155))
	enemy = {
		"id": MONSTER_ID,
		"name": str(tmpl.get("name", "野生史莱姆")),
		"type": str(tmpl.get("type", "contact")),
		"hp": e_hp,
		"max_hp": e_hp,
		"def": float(row.get("def", 0)),
		"touch_dmg": float(row.get("touch", 0)),
		"touch_interval": float(tmpl.get("touchInterval", 1.2)),
		"touch_timer": TOUCH_FIRST_MIN + _rng.randf() * TOUCH_FIRST_VAR,
		"exp": int(row.get("xp", 0)),
		"gold": int(row.get("gold", 0)),
	}
	enemy_spawned.emit()

func _player_attack() -> void:
	var crit: bool = _rng.randf() < float(stats["crit_rate"])
	var e_def: float = float(enemy.get("def", 0.0))
	var factor: float = (0.95 + _rng.randf() * 0.1) * (float(stats["crit_dmg"]) if crit else 1.0)
	var mode: String = str(stats["weapon_mode"])
	var element: String = "magic" if mode == "magic" else ""
	var main_mult: float = 1.0
	var ratio: float = 80.0 / (e_def + 80.0)
	if element != "":
		main_mult = _element_multiplier(str(enemy.get("id", "")), element)
		ratio = main_mult
	var raw_dmg: float = float(stats["attack"]) * ratio * factor
	var dmg: int = max(1, int(floor(raw_dmg)))
	enemy["hp"] = float(enemy.get("hp", 0.0)) - float(dmg)
	player_hit.emit(dmg, crit)
	if float(enemy.get("hp", 0.0)) <= 0.0:
		_kill_enemy()

func _element_multiplier(id: String, element: String) -> float:
	var aff: Array = RefData.waves.get("affinities", {}).get(id, [])
	if aff.size() >= 2:
		if str(aff[0]) == element:
			return 1.5
		if str(aff[1]) == element:
			return 0.5
	return 1.0

func _kill_enemy() -> void:
	var gold_gain: int = int(floor(float(enemy.get("gold", 0)) * (1.0 + gold_bonus)))
	var xp_gain: int = int(enemy.get("exp", 0))
	kills += 1
	gold += gold_gain
	xp += xp_gain
	enemy = {}
	spawn_timer = SPAWN_DELAY
	enemy_died.emit(gold_gain, xp_gain)

func _enemy_attack(raw: float) -> void:
	var def: float = float(stats["defense"])
	if str(enemy.get("type", "")) == "ranged":
		def = float(stats["magic_defense"])
	var k: float = maxf(18.0, raw * 2.5)
	var dr: float = minf(0.75, def / (def + k))
	var dmg: int = max(1, int(floor(raw * (1.0 - dr))))
	hp -= float(dmg)
	enemy_hit_player.emit(dmg)
	if hp <= 0.0:
		_player_death()

func _player_death() -> void:
	# 第 1 周原型只有一关：不后退关卡，按 V0.12 的复活规则回 58% 生命 / 45% 魔力
	hp = maxf(1.0, floor(float(stats["max_hp"]) * 0.58))
	mp = floor(float(stats["max_mp"]) * 0.45)
	enemy = {}
	spawn_timer = 0.8
	player_died.emit()

func enemy_hp_ratio() -> float:
	if enemy.is_empty():
		return 0.0
	return clampf(float(enemy.get("hp", 0.0)) / maxf(1.0, float(enemy.get("max_hp", 1.0))), 0.0, 1.0)

func hp_ratio() -> float:
	return clampf(hp / float(stats["max_hp"]), 0.0, 1.0)

func mp_ratio() -> float:
	return clampf(mp / float(stats["max_mp"]), 0.0, 1.0)
