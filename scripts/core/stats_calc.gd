extends RefCounted
## V0.12 角色属性公式（HTML getStats 的"无天赋 / 无专精 / 无药水 / 无转生"子集）
## 输入：weapons 配置、基础属性、已加点数、当前已穿戴装备、等级

const HP_REGEN_RATE := 0.0012
const SLOT_ORDER := ["helmet", "armor", "pants", "shoes", "gloves", "weapon", "cloak"]

static func compute(weapons: Dictionary, base_attr: Dictionary, alloc: Dictionary, equipment: Dictionary, lv: int) -> Dictionary:
	var attr := {
		"str": float(base_attr.get("str", 0)) + float(alloc.get("str", 0)),
		"int": float(base_attr.get("int", 0)) + float(alloc.get("int", 0)),
		"dex": float(base_attr.get("dex", 0)) + float(alloc.get("dex", 0)),
		"luk": float(base_attr.get("luk", 0)) + float(alloc.get("luk", 0)),
	}
	var wa := 0.0
	var gd := 0.0
	var gh := 0.0
	var gm := 0.0
	var weapon_gear: Dictionary = {}
	for slot in SLOT_ORDER:
		var g = equipment.get(slot)
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var ms: String = str(g.get("main_stat", ""))
		var ss: String = str(g.get("sub_stat", ""))
		if attr.has(ms):
			attr[ms] += float(g.get("main", 0))
		if attr.has(ss):
			attr[ss] += float(g.get("sub", 0))
		wa += float(g.get("atk", 0))
		gd += float(g.get("def", 0))
		gh += float(g.get("hp", 0))
		gm += float(g.get("mp", 0))
		if slot == "weapon":
			weapon_gear = g

	var wtype: String = str(weapon_gear.get("weapon_type", "staff"))
	var w: Dictionary = weapons.get(wtype, weapons.get("staff", {}))
	var wstat: String = str(w.get("stat", "int"))
	var wmult: float = float(w.get("mult", 1.0))
	var speed: float = float(w.get("speed", 1.0))
	var mode: String = str(w.get("mode", "magic"))

	var atk_attr: float = float(attr.get(wstat, 0.0))
	var base: float = (atk_attr * 2.35 + wa + float(lv) * 2.0) * wmult
	var attack: float = base
	var spell_power: float = (attr["int"] * 2.6 + wa * 0.45 + float(lv) * 2.0)
	var defense: float = attr["str"] * 0.55 + attr["dex"] * 0.20 + gd
	var magic_defense: float = attr["int"] * 0.72 + gd * 0.55
	var max_hp: float = 100.0 + float(lv) * 10.0 + attr["str"] * 2.0 + gh
	var max_mp: float = 66.0 + attr["int"] * 5.0 + float(lv) * 6.0 + gm
	var crit_rate: float = clampf(0.045 + attr["luk"] * 0.004 + attr["dex"] * 0.0015, 0.03, 0.55)
	var crit_dmg: float = minf(3.0, 1.5 + attr["luk"] * 0.012)
	return {
		"attr": attr,
		"level": lv,
		"weapon_type": wtype,
		"weapon_mode": mode,
		"weapon_stat": wstat,
		"base": base,
		"attack": attack,
		"spell_power": spell_power,
		"defense": defense,
		"magic_defense": magic_defense,
		"max_hp": max_hp,
		"max_mp": max_mp,
		"crit_rate": crit_rate,
		"crit_dmg": crit_dmg,
		"mp_regen": 2.4,
		"attack_interval": speed,
	}
