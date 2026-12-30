extends Node
## 第 3 周：装备掉落 / 背包 / 换装 / 出售 / 属性加点与免费重置（V0.12 数值子集）
## 对照 HTML：tick() / playerAttack() / killEnemy() / dropGear() / receive12() / equip() /
##           sellBagItem() / rarity() / sellPrice() / allocate() / refund() / stageClear() / addXp()
## 待后续实现：卷轴与强化（第 4 周）、天赋效果、主动技能、精英怪、外观、离线结算

signal player_hit(uid: int, dmg: int, crit: bool)
signal enemy_hit_player(dmg: int)
signal enemy_died(uid: int, gold_gain: int, xp_gain: int)
signal enemy_spawned
signal player_died(new_stage: int)
signal stage_cleared(stage: int, first: bool)
signal level_up(new_level: int)
signal potion_used(kind: String, restore: int, cost: int)
signal gear_dropped(gear: Dictionary)
signal gear_auto_sold(gear: Dictionary, price: int)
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
const SAVE_VERSION := 2

# ---------- 第 3 周：装备 / 背包 / 属性 ----------
const SLOT_ORDER := ["helmet", "armor", "pants", "shoes", "gloves", "weapon", "cloak"]
const SLOT_NAMES := {
	"helmet": "头盔", "armor": "胸甲", "pants": "下装", "shoes": "鞋子",
	"gloves": "手套", "weapon": "武器", "cloak": "披风",
}
const WEAPON_NAMES := {
	"dual": "流风双刀", "spear": "银羽长枪", "book": "群星魔法书", "staff": "古木法杖",
	"sword": "旅者短剑", "greatsword": "铁脊大剑", "bow": "风语长弓",
}
const ATTR_KEYS := ["str", "int", "dex", "luk"]
const ATTR_NAMES := {"str": "力量", "int": "智力", "dex": "敏捷", "luk": "幸运"}
const BASE_ATTR := {"str": 12, "int": 12, "dex": 12, "luk": 8}
const BAG_CAPACITY := 40
const BAG_PAGE_SIZE := 20
const RARITY_SELL := {"gray": 1, "white": 3, "blue": 7, "orange": 35, "red": 90}
const RARITY_NAMES := {"gray": "灰色", "white": "白色", "blue": "蓝色", "orange": "橙色", "red": "红色"}
const GEAR_PREFIXES := ["旅者", "星砂", "青叶"]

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

# 装备、背包、加点
var equipment: Dictionary = {}
var bag: Array = []
var alloc: Dictionary = {"str": 0, "int": 0, "dex": 0, "luk": 0}
var reallocated := 0
var recalc_count := 0
## 测试开关：为 true 时每只怪必掉一把更好的同类法杖（正式掉率不变）；test_drop_once 只作用于下一只怪
var test_force_staff_drop := false
var test_drop_once := false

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

func _init_starter_gear() -> void:
	equipment = {}
	var eq = base_player.get("equipment", {})
	if typeof(eq) == TYPE_DICTIONARY:
		for slot in SLOT_ORDER:
			var g = eq.get(slot)
			if typeof(g) == TYPE_DICTIONARY:
				equipment[slot] = _norm_gear(g)
	bag = []
	var bg = base_player.get("bag", [])
	if typeof(bg) == TYPE_ARRAY:
		for item in bg:
			if typeof(item) == TYPE_DICTIONARY:
				bag.append(_norm_gear(item))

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
	alloc = {"str": 0, "int": 0, "dex": 0, "luk": 0}
	reallocated = 0
	_init_starter_gear()
	test_force_staff_drop = false
	test_drop_once = false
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
	stats = StatsCalc.compute(weapons_cfg, BASE_ATTR, alloc, equipment, level)
	recalc_count += 1

# ---------- 装备模板 / 实例 ----------

## 把关卡表或存档里的装备（camelCase 或 snake_case）整理成统一的实例字典
func _norm_gear(src: Dictionary) -> Dictionary:
	var slot: String = str(src.get("slot", "weapon"))
	var main_val: int = int(src.get("main", 0))
	var sub_val: int = int(src.get("sub", 0))
	var g: Dictionary = {
		"id": str(src.get("id", "")),
		"name": str(src.get("name", "装备")),
		"slot": slot,
		"main_stat": str(src.get("main_stat", src.get("mainStat", "str"))),
		"main": main_val,
		"sub_stat": str(src.get("sub_stat", src.get("subStat", "luk"))),
		"sub": sub_val,
		"atk": int(src.get("atk", 0)),
		"def": int(src.get("def", 0)),
		"hp": int(src.get("hp", 0)),
		"mp": int(src.get("mp", 0)),
		"level": int(src.get("level", 1)),
		"ilvl": int(src.get("ilvl", src.get("level", 1))),
		"max_enhance": int(src.get("max_enhance", src.get("maxEnhance", 5))),
		"enhance_used": int(src.get("enhance_used", src.get("enhanceUsed", 0))),
		"enhance_success": int(src.get("enhance_success", src.get("enhanceSuccess", 0))),
		"base_main": int(src.get("base_main", src.get("baseMain", main_val))),
		"base_sub": int(src.get("base_sub", src.get("baseSub", sub_val))),
		"main_mean": int(src.get("main_mean", src.get("mainMean", 3))),
		"appearance": bool(src.get("appearance", false)),
	}
	if g["id"] == "":
		g["id"] = _gen_id()
	if slot == "weapon":
		var wt: String = str(src.get("weapon_type", src.get("weaponType", "sword")))
		g["weapon_type"] = wt
		g["handed"] = str(src.get("handed", "two" if (wt == "greatsword" or wt == "bow") else "one"))
	return g

func _gen_id() -> String:
	var chars := "0123456789abcdefghijklmnopqrstuvwxyz"
	for attempt in range(30):
		var s := "g"
		for i in range(7):
			s += chars[_rng.randi() % 36]
		if not _id_exists(s):
			return s
	return "g" + str(_rng.randi())

func _id_exists(id: String) -> bool:
	for slot in SLOT_ORDER:
		var g = equipment.get(slot)
		if typeof(g) == TYPE_DICTIONARY and str(g.get("id", "")) == id:
			return true
	for item in bag:
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == id:
			return true
	return false

## 生成一件全新装备（对应 V0.12 makeStarter；模板数据在这里，实例结果独立保存）
func _make_gear(slot: String, gname: String, main_stat: String, sub_stat: String, main_val: int, sub_val: int, atk_val: int, def_val: int, hp_val: int, mp_val: int, max_enhance: int) -> Dictionary:
	var g: Dictionary = {
		"id": _gen_id(),
		"name": gname,
		"slot": slot,
		"main_stat": main_stat,
		"main": main_val,
		"sub_stat": sub_stat,
		"sub": sub_val,
		"atk": atk_val,
		"def": def_val,
		"hp": hp_val,
		"mp": mp_val,
		"level": 1,
		"ilvl": 1,
		"max_enhance": max_enhance,
		"enhance_used": 0,
		"enhance_success": 0,
		"base_main": main_val,
		"base_sub": sub_val,
		"main_mean": 3,
		"appearance": false,
	}
	return g

func equipped_weapon_type() -> String:
	var w = equipment.get("weapon")
	if typeof(w) == TYPE_DICTIONARY:
		return str(w.get("weapon_type", "staff"))
	return "staff"

## V0.12 dropGear：按当前关卡的装备等级区间随机生成一件装备并放入背包（或满包自动出售）
func drop_gear(boss: bool = false) -> Dictionary:
	var row: Dictionary = stages[clampi(stage - 1, 0, maxi(0, stages.size() - 1))]
	var lv_range: Array = row.get("level", [1, 2])
	var lo: int = int(lv_range[0]) if lv_range.size() > 0 else 1
	var hi: int = int(lv_range[1]) if lv_range.size() > 1 else lo
	var ilvl: int = _rng.randi_range(lo, maxi(lo, hi))
	var slot: String = SLOT_ORDER[_rng.randi() % SLOT_ORDER.size()]
	var wt: String = ""
	if slot == "weapon":
		var wkeys: Array = weapons_cfg.keys()
		wt = equipped_weapon_type() if _rng.randf() < 0.38 else str(wkeys[_rng.randi() % maxi(1, wkeys.size())])
	var cur_stat: String = str(stats.get("weapon_stat", "int"))
	var main_stat: String = ""
	if slot == "weapon":
		var wcfg: Dictionary = weapons_cfg.get(wt, {})
		main_stat = str(wcfg.get("stat", "int"))
	elif _rng.randf() < 0.38:
		main_stat = cur_stat
	else:
		main_stat = str(["str", "int", "dex"][_rng.randi() % 3])
	var mean: int = 2 + int(floor(float(ilvl - 1) * 0.85))
	var half: int = 2 if ilvl >= 7 else 1
	var main_val: int = mean - half + _rng.randi_range(0, half * 2) + (1 if boss else 0)
	var sub_val: int = 1 + _rng.randi_range(0, 1 + int(floor(float(ilvl) / 4.0)))
	var atk_val: int = 0
	if slot == "weapon":
		atk_val = 6 + ilvl * 2 + _rng.randi_range(0, 4) + (6 if boss else 0)
	var def_val: int = 0
	if slot != "weapon":
		def_val = int(round(1.0 + float(ilvl) * 0.9 + _rng.randf() * 3.0))
	var hp_val: int = 0
	if slot == "armor":
		hp_val = 8 + ilvl * 4
	elif slot == "pants":
		hp_val = 4 + ilvl
	var mp_val: int = 0
	if slot == "helmet" or slot == "cloak":
		mp_val = 4 + ilvl * 2
	var max_enh: int = 3 + (1 if boss else 0) + _rng.randi_range(0, 3)
	var gname: String = ""
	if slot == "weapon":
		gname = str(WEAPON_NAMES.get(wt, "武器"))
	else:
		gname = str(GEAR_PREFIXES[_rng.randi() % GEAR_PREFIXES.size()]) + str(SLOT_NAMES.get(slot, slot))
	if boss:
		gname = "王者·" + gname
	var g: Dictionary = _make_gear(slot, gname, main_stat, "luk", main_val, sub_val, atk_val, def_val, hp_val, mp_val, max_enh)
	g["level"] = ilvl
	g["ilvl"] = ilvl
	g["main_mean"] = mean
	if slot == "weapon":
		g["weapon_type"] = wt
		g["handed"] = "two" if (wt == "greatsword" or wt == "bow") else "one"
	receive_gear(g)
	return g

## 测试开关专用：生成一把比当前武器更好的同类法杖（主属性 +2、攻击 +3）
func make_test_staff() -> Dictionary:
	var wt: String = equipped_weapon_type()
	var wcfg: Dictionary = weapons_cfg.get(wt, {})
	var cur = equipment.get("weapon")
	var cur_main := 0
	var cur_atk := 0
	if typeof(cur) == TYPE_DICTIONARY:
		cur_main = int(cur.get("main", 0))
		cur_atk = int(cur.get("atk", 0))
	var row: Dictionary = stages[clampi(stage - 1, 0, maxi(0, stages.size() - 1))]
	var lv_range: Array = row.get("level", [1, 2])
	var ilvl: int = int(lv_range[0]) if lv_range.size() > 0 else 1
	var mean: int = 2 + int(floor(float(ilvl - 1) * 0.85))
	var g: Dictionary = _make_gear("weapon", str(WEAPON_NAMES.get(wt, "法杖")), str(wcfg.get("stat", "int")), "luk",
		cur_main + 2, 2, cur_atk + 3, 0, 0, 0, 5)
	g["level"] = ilvl
	g["ilvl"] = ilvl
	g["main_mean"] = mean
	g["weapon_type"] = wt
	g["handed"] = "two" if (wt == "greatsword" or wt == "bow") else "one"
	g["test_drop"] = true
	return g

func rarity(g: Dictionary) -> String:
	var max_enh: int = int(g.get("max_enhance", 0))
	var used: int = int(g.get("enhance_used", 0))
	var succ: int = int(g.get("enhance_success", 0))
	if max_enh > 0 and used >= max_enh and succ >= max_enh:
		return "red"
	if used > 0:
		return "orange"
	var v: int = int(g.get("base_main", g.get("main", 3)))
	var m: int = int(g.get("main_mean", 3))
	if v < m:
		return "gray"
	if v > m:
		return "blue"
	return "white"

func sell_price(g: Dictionary) -> int:
	var base: int = int(RARITY_SELL.get(rarity(g), 3))
	var ilvl: int = int(g.get("ilvl", g.get("level", 1)))
	return int(round(float(base) * (1.0 + 0.07 * float(maxi(0, ilvl - 1)))))

## V0.12 receive12：自动贩卖该品级 或 背包满 40 件 → 直接卖成金币；否则进背包
func receive_gear(g: Dictionary) -> bool:
	var r: String = rarity(g)
	var st: Dictionary = base_player.get("settings", {})
	var auto_sell: Dictionary = st.get("autoSellByRarity", {})
	if bool(auto_sell.get(r, false)) or bag.size() >= BAG_CAPACITY:
		var price: int = sell_price(g)
		gold += price
		gear_auto_sold.emit(g, price)
		return false
	bag.append(g)
	gear_dropped.emit(g)
	return true

func _bag_index(id: String) -> int:
	for i in range(bag.size()):
		if str(bag[i].get("id", "")) == id:
			return i
	return -1

## V0.12 equip：从背包穿到对应部位；旧装备回到背包最前；只重算一次属性；生命/魔力按上限比例换算
func equip(id: String) -> bool:
	var idx: int = _bag_index(id)
	if idx < 0:
		return false
	var g: Dictionary = bag[idx]
	var slot: String = str(g.get("slot", ""))
	if not SLOT_ORDER.has(slot):
		return false
	var old_hp_max: float = float(stats.get("max_hp", 1.0))
	var old_mp_max: float = float(stats.get("max_mp", 1.0))
	var old = equipment.get(slot)
	bag.remove_at(idx)
	if typeof(old) == TYPE_DICTIONARY:
		bag.insert(0, old)
	equipment[slot] = g
	_recalc_stats()
	hp = minf(float(stats["max_hp"]), hp / maxf(1.0, old_hp_max) * float(stats["max_hp"]))
	mp = minf(float(stats["max_mp"]), mp / maxf(1.0, old_mp_max) * float(stats["max_mp"]))
	state_changed.emit()
	return true

## V0.12 sellBagItem：从背包卖掉一件，按品级与装等结算
func sell_bag_item(id: String) -> int:
	var idx: int = _bag_index(id)
	if idx < 0:
		return 0
	var g: Dictionary = bag[idx]
	bag.remove_at(idx)
	var price: int = sell_price(g)
	gold += price
	state_changed.emit()
	return price

## V0.12 allocate：加点；有"重置后待分配"的点数时先消耗它，不重复给 +5 生命 / +3 魔力
func allocate(key: String) -> bool:
	if attr_points <= 0 or not alloc.has(key):
		return false
	alloc[key] = int(alloc[key]) + 1
	attr_points -= 1
	_recalc_stats()
	if reallocated > 0:
		reallocated -= 1
	else:
		hp = minf(float(stats["max_hp"]), hp + 5.0)
		mp = minf(float(stats["max_mp"]), mp + 3.0)
	state_changed.emit()
	return true

func refundable_points() -> int:
	var n := 0
	for k in ATTR_KEYS:
		n += maxi(0, int(alloc.get(k, 0)))
	return n

## V0.12 refund：免费重置已加点数；记录 reallocated，防止反复重置刷生命/魔力回复
func refund_points() -> int:
	var n: int = refundable_points()
	if n <= 0:
		return 0
	reallocated += n
	attr_points += n
	alloc = {"str": 0, "int": 0, "dex": 0, "luk": 0}
	_recalc_stats()
	hp = minf(hp, float(stats["max_hp"]))
	mp = minf(mp, float(stats["max_mp"]))
	state_changed.emit()
	return n

func _maybe_drop_gear(e: Dictionary) -> void:
	if test_force_staff_drop or test_drop_once:
		test_drop_once = false
		receive_gear(make_test_staff())
		return
	var row: Dictionary = stages[clampi(stage - 1, 0, maxi(0, stages.size() - 1))]
	var rate: float = float(row.get("gear", 0.0))
	var is_boss: bool = str(e.get("type", "")) == "boss"
	if is_boss or _rng.randf() < rate:
		drop_gear(is_boss)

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
	var row: Dictionary = stages[clampi(stage - 1, 0, maxi(0, stages.size() - 1))]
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
	_maybe_drop_gear(e)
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
		var row: Dictionary = stages[clampi(n - 1, 0, maxi(0, stages.size() - 1))]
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

# ---------- 存档（版本 2：装备 + 背包 + 加点；兼容版本 1） ----------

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
		"alloc": alloc,
		"reallocated": reallocated,
		"equipment": equipment,
		"bag": bag,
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
	var ver: int = int(d.get("version", 0))
	if ver != 1 and ver != SAVE_VERSION:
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
	alloc = {"str": 0, "int": 0, "dex": 0, "luk": 0}
	reallocated = 0
	equipment = {}
	bag = []
	if ver >= 2:
		var al = d.get("alloc", {})
		if typeof(al) == TYPE_DICTIONARY:
			for k in ATTR_KEYS:
				alloc[k] = int(al.get(k, 0))
		reallocated = int(d.get("reallocated", 0))
		var eq = d.get("equipment", {})
		if typeof(eq) == TYPE_DICTIONARY:
			for slot in SLOT_ORDER:
				var g = eq.get(slot)
				if typeof(g) == TYPE_DICTIONARY:
					equipment[slot] = _norm_gear(g)
		var bg = d.get("bag", [])
		if typeof(bg) == TYPE_ARRAY:
			for item in bg:
				if typeof(item) == TYPE_DICTIONARY:
					bag.append(_norm_gear(item))
	else:
		_init_starter_gear()
	test_force_staff_drop = false
	test_drop_once = false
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
