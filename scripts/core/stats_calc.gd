extends RefCounted
## V0.12 角色属性公式（HTML getStats 的"无天赋 / 无专精 / 无药水 / 无转生"子集）
## 输入：reference/new_player.json 与 reference/equipment.json 的 weapons

const HP_REGEN_RATE := 0.0012

static func compute(player: Dictionary, weapons: Dictionary, level_override: int = 0) -> Dictionary:
	var a = player.get("attr", {})
	var attr := {
		"str": float(a.get("str", 0)),
		"int": float(a.get("int", 0)),
		"dex": float(a.get("dex", 0)),
		"luk": float(a.get("luk", 0)),
	}
	var wa := 0.0
	var gd := 0.0
	var gh := 0.0
	var gm := 0.0
	var weapon_gear: Dictionary = {}
	var equipment: Dictionary = player.get("equipment", {})
	for slot in equipment.keys():
		var g = equipment[slot]
		if typeof(g) != TYPE_DICTIONARY:
			continue
		var ms: String = str(g.get("mainStat", ""))
		var ss: String = str(g.get("subStat", ""))
		if attr.has(ms):
			attr[ms] += float(g.get("main", 0))
		if attr.has(ss):
			attr[ss] += float(g.get("sub", 0))
		wa += float(g.get("atk", 0))
		gd += float(g.get("def", 0))
		gh += float(g.get("hp", 0))
		gm += float(g.get("mp", 0))
		if str(slot) == "weapon":
			weapon_gear = g

	var lv: int = int(player.get("level", 1)) if level_override <= 0 else level_override
	var wtype: String = str(weapon_gear.get("weaponType", "staff"))
	var w: Dictionary = weapons.get(wtype, weapons.get("staff", {}))
	var wstat: String = str(w.get("stat", "int"))
	var wmult: float = float(w.get("mult", 1.0))
	var speed: float = float(w.get("speed", 1.0))
	var mode: String = str(w.get("mode", "magic"))

	var atk_attr: float = float(attr.get(wstat, 0.0))
	var base: float = (atk_attr * 2.35 + wa + lv * 2.0) * wmult
	var attack: float = base
	var spell_power: float = (attr["int"] * 2.6 + wa * 0.45 + lv * 2.0)
	var defense: float = attr["str"] * 0.55 + attr["dex"] * 0.20 + gd
	var magic_defense: float = attr["int"] * 0.72 + gd * 0.55
	var max_hp: float = 100.0 + lv * 10.0 + attr["str"] * 2.0 + gh
	var max_mp: float = 66.0 + attr["int"] * 5.0 + lv * 6.0 + gm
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
