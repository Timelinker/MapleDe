extends Node
## 第 4 周：卷轴掉落与强化 / 火球术（主动技能）/ 第二关“静谧森林” / 选关与循环（V0.12 数值子集）
## 对照 HTML：enhance() / scrollAward12() / dropScroll() / tier12 / fee12 / skillCost() / useActiveSkill() /
##           playerStrike() / multiplier() / travel() / tick() / killEnemy()
## 第 3 周已有：dropGear() / receive12() / equip() / sellBagItem() / rarity() / sellPrice() / allocate() / refund()
## 待后续实现：天赋树其余节点与元素专精、精英怪、外观、离线结算

signal player_hit(uid: int, dmg: int, crit: bool)
signal skill_cast(skill_id: String, uid: int, dmg: int, crit: bool, element: String, elem_mult: float)
signal enemy_hit_player(dmg: int)
signal enemy_died(uid: int, gold_gain: int, xp_gain: int)
signal enemy_spawned
signal player_died(new_stage: int)
signal stage_cleared(stage: int, first: bool)
signal level_up(new_level: int)
signal potion_used(kind: String, restore: int, cost: int)
signal gear_dropped(gear: Dictionary)
signal gear_auto_sold(gear: Dictionary, price: int)
signal gear_enhanced(gear: Dictionary, tier: String, success: bool, bonus: int)
signal scroll_dropped(stat: String, tier: String)
signal stage_traveled(stage: int)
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
const SAVE_VERSION := 3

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

# ---------- 第 4 周：卷轴 / 强化 / 主动技能 / 元素 ----------
## V0.12：tier12 = {'100':2,'60':4,'10':20}；fee12 = 12 + 5*level + enhanceUsed*9
const SCROLL_TIERS := ["100", "60", "10"]
const SCROLL_BONUS := {"100": 2, "60": 4, "10": 20}
const SCROLL_CHANCE := {"100": 1.0, "60": 0.6, "10": 0.1}
const SCROLL_NAMES := {"100": "100%", "60": "60%", "10": "10%"}
const SCROLL_STATS := ["str", "int", "dex"]
const SCROLL_DRY_LIMIT := 12
const SCROLL_LOW_TOTAL := 6
const ELEMENTS := {"fire": "火", "ice": "冰", "lightning": "雷", "holy": "圣", "dark": "暗"}
## 第 4 周只做火球术；数值与 reference/talents.json 的 fireball 节点一致
const SKILL_ORDER := ["fireball"]
const SKILLS := {
	"fireball": {"id": "fireball", "name": "火球术", "kind": "active", "element": "fire", "target": "single", "mult": 1.8, "cd": 3.0, "mp": 12},
}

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

# 卷轴、强化保底、已学技能与冷却
var scrolls: Dictionary = {}
var scroll_dry := 0
var skill_levels: Dictionary = {}
var skill_cd: Dictionary = {}
## 存档路径单独成变量，测试可改到临时文件，避免覆盖正式存档
var save_path := SAVE_PATH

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

# ---------- 第 4 周：卷轴与强化 ----------

## V0.12 freshV4 + defaultState：10% 档 str1/int2/dex1，60% 档各 1，100% 档各 3
func _init_scrolls() -> void:
	scrolls = {
		"str": 1, "int": 2, "dex": 1,
		"scroll60": {"str": 1, "int": 1, "dex": 1},
		"scroll100": {"str": 3, "int": 3, "dex": 3},
	}
	scroll_dry = 0

func _load_scrolls(src: Dictionary) -> void:
	_init_scrolls()
	for stat in SCROLL_STATS:
		scrolls[stat] = int(src.get(stat, 0))
	for tier in ["60", "100"]:
		var key: String = "scroll" + tier
		var bucket = src.get(key, {})
		if typeof(bucket) == TYPE_DICTIONARY:
			for stat in SCROLL_STATS:
				scrolls[key][stat] = int(bucket.get(stat, 0))

func _scrolls_copy() -> Dictionary:
	return {
		"str": int(scrolls.get("str", 0)), "int": int(scrolls.get("int", 0)), "dex": int(scrolls.get("dex", 0)),
		"scroll60": {
			"str": int(scrolls.get("scroll60", {}).get("str", 0)),
			"int": int(scrolls.get("scroll60", {}).get("int", 0)),
			"dex": int(scrolls.get("scroll60", {}).get("dex", 0)),
		},
		"scroll100": {
			"str": int(scrolls.get("scroll100", {}).get("str", 0)),
			"int": int(scrolls.get("scroll100", {}).get("int", 0)),
			"dex": int(scrolls.get("scroll100", {}).get("dex", 0)),
		},
	}

## 10% 档存在 scrolls[stat]；60% / 100% 档存在 scrolls.scroll60 / scrolls.scroll100
func scroll_count(tier: String, stat: String) -> int:
	if not SCROLL_STATS.has(stat):
		return 0
	if tier == "10":
		return int(scrolls.get(stat, 0))
	var bucket = scrolls.get("scroll" + tier, {})
	if typeof(bucket) != TYPE_DICTIONARY:
		return 0
	return int(bucket.get(stat, 0))

func _add_scroll(tier: String, stat: String, n: int) -> void:
	if not SCROLL_STATS.has(stat):
		return
	if tier == "10":
		scrolls[stat] = maxi(0, int(scrolls.get(stat, 0)) + n)
		return
	var key: String = "scroll" + tier
	var bucket = scrolls.get(key, {})
	if typeof(bucket) != TYPE_DICTIONARY:
		bucket = {}
		scrolls[key] = bucket
	bucket[stat] = maxi(0, int(bucket.get(stat, 0)) + n)

func scrolls_total(stat: String) -> int:
	return scroll_count("10", stat) + scroll_count("60", stat) + scroll_count("100", stat)

## V0.12 fee12：12 + 5*装备等级 + 已强化次数*9
func enhance_fee(g: Dictionary) -> int:
	return 12 + 5 * int(g.get("level", 1)) + int(g.get("enhance_used", 0)) * 9

## 界面用：返回不能强化的原因（空字符串表示可以强化）
func enhance_block_reason(g: Dictionary, tier: String) -> String:
	if int(g.get("enhance_used", 0)) >= int(g.get("max_enhance", 0)):
		return "次数已满"
	if scroll_count(tier, str(g.get("main_stat", "str"))) <= 0:
		return "卷轴不足"
	if gold < enhance_fee(g):
		return "金币不足"
	return ""

## V0.12 enhance(tier)：次数满 / 缺卷轴 / 金币不足都直接拒绝且不扣任何资源；
## 成功扣卷轴 + 金币、次数 +1，再按 100% / 60% / 10% 判定成败；失败同样消耗次数与卷轴
func enhance(gear_id: String, tier: String) -> Dictionary:
	var res: Dictionary = {"ok": false, "success": false, "bonus": 0, "cost": 0, "reason": "", "main_before": 0, "main_after": 0}
	if not SCROLL_BONUS.has(tier):
		res["reason"] = "未知卷轴"
		return res
	var g: Dictionary = find_gear(gear_id)
	if g.is_empty():
		res["reason"] = "找不到装备"
		return res
	var ms: String = str(g.get("main_stat", "str"))
	var before: int = int(g.get("main", 0))
	res["main_before"] = before
	res["main_after"] = before
	if int(g.get("enhance_used", 0)) >= int(g.get("max_enhance", 0)):
		res["reason"] = "强化次数已满"
		return res
	if scroll_count(tier, ms) <= 0:
		res["reason"] = "对应卷轴不足"
		return res
	var cost: int = enhance_fee(g)
	if gold < cost:
		res["reason"] = "金币不足"
		return res
	res["cost"] = cost
	_add_scroll(tier, ms, -1)
	gold -= cost
	g["enhance_used"] = int(g.get("enhance_used", 0)) + 1
	var bonus: int = int(SCROLL_BONUS[tier])
	var ok: bool = _rng.randf() < float(SCROLL_CHANCE[tier])
	res["ok"] = true
	res["success"] = ok
	if ok:
		g["main"] = before + bonus
		g["enhance_success"] = int(g.get("enhance_success", 0)) + 1
		res["bonus"] = bonus
		res["main_after"] = before + bonus
		# 只有穿在身上的装备才影响面板；生命/魔力当前值不变（上限可能提高）
		for slot in SLOT_ORDER:
			var worn = equipment.get(slot)
			if typeof(worn) == TYPE_DICTIONARY and str(worn.get("id", "")) == gear_id:
				_recalc_stats()
				break
	gear_enhanced.emit(g, tier, ok, bonus)
	state_changed.emit()
	return res

func find_gear(id: String) -> Dictionary:
	if id == "":
		return {}
	for slot in SLOT_ORDER:
		var g = equipment.get(slot)
		if typeof(g) == TYPE_DICTIONARY and str(g.get("id", "")) == id:
			return g
	for item in bag:
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == id:
			return item
	return {}

## V0.12 scrollAward12：主属性三档卷不足 6 张记“缺货”，连续 12 杀保底掉一张；已通关的关卡基础掉率×0.25
func _scroll_award(rate: float) -> bool:
	var primary: String = str(stats.get("weapon_stat", "int"))
	var low: bool = scrolls_total(primary) < SCROLL_LOW_TOTAL
	var r: float = rate
	if wins.has(stage):
		r *= 0.25
	scroll_dry = scroll_dry + 1 if low else 0
	if scroll_dry >= SCROLL_DRY_LIMIT:
		drop_scroll(true)
	elif _rng.randf() < r:
		drop_scroll(false)
	else:
		return false
	return true

## V0.12 dropScroll：68%（或保底强制）掉当前武器主属性卷，否则另两属性随机；
## 档位概率：10% 档 = 关≥9 ? 15% : 关≥5 ? 10% : 5%；60% 档 = 29% + 3.4%×关；其余 100%
func drop_scroll(force: bool = false) -> Dictionary:
	var primary: String = str(stats.get("weapon_stat", "int"))
	var rest: Array = []
	for k in SCROLL_STATS:
		if k != primary:
			rest.append(k)
	var stat: String = primary
	if not force and rest.size() > 0:
		if _rng.randf() >= 0.68:
			stat = str(rest[0]) if _rng.randf() < 0.5 else str(rest[1])
	var rr: float = _rng.randf()
	var p10: float = 0.15 if stage >= 9 else (0.10 if stage >= 5 else 0.05)
	var tier: String = "10" if rr < p10 else ("60" if rr < 0.29 + 0.034 * float(stage) else "100")
	if stat == primary:
		scroll_dry = 0
	_add_scroll(tier, stat, 1)
	scroll_dropped.emit(stat, tier)
	return {"stat": stat, "tier": tier}

# ---------- 第 4 周：主动技能（火球术） ----------

func skill_cost(id: String) -> int:
	var sk: Dictionary = SKILLS.get(id, {})
	return int(sk.get("mp", 0))

## 角色页花 1 天赋点学习火球术（第 4 周只开放这一个主动技能）
func learn_skill(id: String) -> bool:
	if not SKILLS.has(id):
		return false
	if int(skill_levels.get(id, 0)) > 0:
		return false
	if skill_points < 1:
		return false
	skill_points -= 1
	skill_levels[id] = 1
	skill_cd[id] = 0.0
	state_changed.emit()
	return true

## V0.12 元素专精加成：目前没有天赋专精，恒为 1.0（第 4 周只保留公式结构）
func _element_bonus(_el: String) -> float:
	return 1.0

## 按 V0.12 的 tick 顺序：每个已学主动技能先减冷却，冷却好了、蓝够、有活怪就施放并重置冷却
func _tick_active_skills(dt: float) -> void:
	if _target_enemy().is_empty():
		return
	for id in SKILL_ORDER:
		if int(skill_levels.get(id, 0)) <= 0:
			continue
		var sk: Dictionary = SKILLS.get(id, {})
		if sk.is_empty():
			continue
		var left: float = maxf(0.0, float(skill_cd.get(id, 0.0)) - dt)
		skill_cd[id] = left
		if left > 0.0:
			continue
		var cost: int = skill_cost(id)
		if mp < float(cost) or _target_enemy().is_empty():
			continue
		mp -= float(cost)
		_use_active_skill(sk)
		skill_cd[id] = float(sk.get("cd", 0.0))

## V0.12 useActiveSkill：火球术按 法术强度 × 元素专精 计算，倍率 1.8×(1+0.2×(等级-1))，可暴击
func _use_active_skill(sk: Dictionary) -> void:
	var e: Dictionary = _target_enemy()
	if e.is_empty():
		return
	var id: String = str(sk.get("id", ""))
	var el: String = str(sk.get("element", ""))
	var amp: float = float(stats["attack"])
	if el != "":
		amp = float(stats["spell_power"]) * _element_bonus(el)
	var lv: int = maxi(1, int(skill_levels.get(id, 1)))
	var mult: float = float(sk.get("mult", 1.0)) * (1.0 + 0.2 * float(lv - 1))
	var targets: Array = [e]
	if str(sk.get("target", "single")) == "all":
		targets = []
		for x in enemies:
			if bool(x.get("alive", false)) and float(x.get("hp", 0.0)) > 0.0:
				targets.append(x)
	for t in targets:
		_strike(t, amp * mult, el, true, id)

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
	_init_scrolls()
	skill_levels = {}
	skill_cd = {}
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
		_tick_active_skills(dt)
		if paused or cleared:
			return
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

func stage_is_boss(n: int) -> bool:
	if n >= 1 and n <= stage_waves.size():
		return bool(stage_waves[n - 1].get("boss", false))
	return false

## 该关会出现的怪物 id（按出场顺序去重；有召唤师时补上小鬼），供选关面板显示弱点/抗性
func stage_foes(n: int) -> Array:
	var seen: Array = []
	for grp in _stage_groups(n):
		if typeof(grp) != TYPE_ARRAY:
			continue
		for id in grp:
			if not seen.has(str(id)):
				seen.append(str(id))
	if seen.has("shaman") and not seen.has("minion"):
		seen.append("minion")
	return seen

func monster_name(id: String) -> String:
	return str(monsters.get(id, {}).get("name", id))

## V0.12 选关面板：弱[第一弱点] 抗[第二抗性]
func affinity_text(id: String) -> String:
	var aff: Array = affinities.get(id, [])
	if aff.size() >= 2:
		return "弱%s 抗%s" % [str(ELEMENTS.get(str(aff[0]), aff[0])), str(ELEMENTS.get(str(aff[1]), aff[1]))]
	return ""

## V0.12 travel(n)：选关出发，回满生命/魔力、清空冷却与本关击杀数，并立刻刷第一组怪
func travel(n: int) -> bool:
	if n < 1 or n > MAX_STAGE:
		return false
	stage = n
	group_index = 0
	stage_kills = 0
	cleared = false
	paused = false
	hp = float(stats["max_hp"])
	mp = float(stats["max_mp"])
	player_cd = 0.0
	hp_potion_cd = 0.0
	mp_potion_cd = 0.0
	spawn_timer = 0.0
	for id in skill_cd.keys():
		skill_cd[id] = 0.0
	enemies = []
	target_uid = 0
	_acc = 0.0
	_spawn_group()
	stage_traveled.emit(n)
	state_changed.emit()
	return true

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
	# 参考 waves.json 导出时去掉了模板的 touchDmg / attackDmg 数值标记；按 V0.12 模板规则补回：
	# contact 与 summon 只有接触伤害；melee / ranged / buff / minion / boss 接触与主动攻击都有
	var has_touch: bool = true
	var has_attack: bool = etype != "contact" and etype != "summon"
	if tmpl.has("touchDmg"):
		has_touch = float(tmpl.get("touchDmg", 0.0)) > 0.0
	if tmpl.has("attackDmg"):
		has_attack = float(tmpl.get("attackDmg", 0.0)) > 0.0
	var atk_dmg := 0.0
	if has_attack:
		atk_dmg = float(row.get("hit", 0)) * (0.65 if etype == "buff" else 1.0)
		atk_dmg = round(atk_dmg)
	var touch_dmg := 0.0
	if has_touch:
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

## V0.12 playerStrike：物理/无属性走 80/(防+80) 减伤；带元素走元素倍率（弱 ×1.5 / 抗 ×0.5）；
## 可暴击；skill_id 为空表示普攻（发 player_hit），否则发 skill_cast 供界面区分飘字
func _strike(e: Dictionary, base: float, element: String, can_crit: bool, skill_id: String = "") -> int:
	if not bool(e.get("alive", false)) or float(e.get("hp", 0.0)) <= 0.0:
		return 0
	var crit: bool = can_crit and _rng.randf() < float(stats["crit_rate"])
	var e_def: float = float(e.get("def", 0.0))
	var factor: float = (0.95 + _rng.randf() * 0.1) * (float(stats["crit_dmg"]) if crit else 1.0)
	var eid: String = str(e.get("id", ""))
	var main: float = 80.0 / (e_def + 80.0)
	if element != "":
		main = _element_multiplier(eid, element)
	var dmg: int = max(1, int(floor(base * main * factor)))
	e["hp"] = float(e.get("hp", 0.0)) - float(dmg)
	if skill_id == "":
		player_hit.emit(int(e["uid"]), dmg, crit)
	else:
		var el: String = element if ELEMENTS.has(element) else ""
		var k: float = _element_multiplier(eid, el) if el != "" else 1.0
		skill_cast.emit(skill_id, int(e["uid"]), dmg, crit, el, k)
	if float(e.get("hp", 0.0)) <= 0.0:
		_kill_enemy(e)
	return dmg

func _player_attack() -> void:
	var e: Dictionary = _target_enemy()
	if e.is_empty():
		return
	var el: String = "magic" if str(stats["weapon_mode"]) == "magic" else ""
	_strike(e, float(stats["attack"]), el, true)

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
	var row: Dictionary = stages[clampi(stage - 1, 0, maxi(0, stages.size() - 1))]
	_scroll_award(float(row.get("scroll", 0.0)))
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

# ---------- 存档（版本 3：装备 + 背包 + 加点 + 卷轴/保底 + 已学技能；兼容版本 1 / 2） ----------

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
		"scrolls": _scrolls_copy(),
		"scroll_dry": scroll_dry,
		"skill_levels": skill_levels,
		"saved_at": int(Time.get_unix_time_from_system()),
	}

## 第 4 周：先写 .tmp 并读回校验，再把旧档改名为 .bak、把 .tmp 换到正式位置，防止写一半损坏存档
func save_game() -> bool:
	if not auto_save:
		return false
	var tmp_path: String = save_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_save(), "  "))
	f.close()
	var back = JSON.parse_string(FileAccess.get_file_as_string(tmp_path))
	if typeof(back) != TYPE_DICTIONARY or int(back.get("version", 0)) != SAVE_VERSION:
		return false
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	var main_name: String = save_path.get_file()
	var tmp_name: String = main_name + ".tmp"
	var bak_name: String = main_name + ".bak"
	if FileAccess.file_exists(save_path):
		if FileAccess.file_exists(save_path + ".bak"):
			dir.remove(bak_name)
		if dir.rename(main_name, bak_name) != OK:
			return false
	return dir.rename(tmp_name, main_name) == OK

func _read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt: String = FileAccess.get_file_as_string(path)
	if txt == "":
		return {}
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return d

## 第 4 周：兼容 v1 / v2 / v3；正式档读不出来时自动回退到 .bak 备份
func load_game() -> bool:
	var d: Dictionary = _read_save(save_path)
	if d.is_empty():
		d = _read_save(save_path + ".bak")
	if d.is_empty():
		return false
	var ver: int = int(d.get("version", 0))
	if ver < 1 or ver > SAVE_VERSION:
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
	_init_scrolls()
	skill_levels = {}
	skill_cd = {}
	if ver >= 3:
		var sc = d.get("scrolls", {})
		if typeof(sc) == TYPE_DICTIONARY:
			_load_scrolls(sc)
		scroll_dry = maxi(0, int(d.get("scroll_dry", 0)))
		var sl = d.get("skill_levels", {})
		if typeof(sl) == TYPE_DICTIONARY:
			for id in SKILL_ORDER:
				var lv: int = int(sl.get(id, 0))
				if lv > 0:
					skill_levels[id] = lv
					skill_cd[id] = 0.0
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
