extends Node
## 一键测试：第 2/3 周回归 + 第 4 周卷轴强化 / 火球术 / 第二关与选关 / 存档 v3（无窗口可跑）
## 运行：godot --headless --path . res://tests/test_stage1.tscn

const BattleSim = preload("res://scripts/core/battle_sim.gd")

func _ready() -> void:
	var ok := true
	# ---------- 自动推进模式：12 杀首通（第 2 周回归） ----------
	var sim = BattleSim.new()
	sim.auto_save = false
	sim.load_new_game()
	sim.seed_rng(20261230)
	var t := 0.0
	while not sim.wins.has(1) and t < 600.0:
		sim.step(BattleSim.LOGIC_STEP)
		t += BattleSim.LOGIC_STEP
	print("== 自动推进：首次通关 ==")
	print("耗时 %.1f 秒 | 等级 Lv.%d | 金币 %d | 经验 %d/%d | 击杀 %d | 首通 %s | 属性点 %d | 天赋点 %d | 当前关 %d | 倒下 %d | 背包 %d" % [
		t, sim.level, sim.gold, sim.xp, sim.xp_next, sim.total_kills, str(sim.wins),
		sim.attr_points, sim.skill_points, sim.stage, sim.deaths, sim.bag.size()])
	print("面板：攻击 %.1f | 攻速 %.2fs | 暴击 %.1f%%×%.3f | 防御 %.2f | 魔防 %.2f | HP %d | MP %d" % [
		float(sim.stats["attack"]), float(sim.stats["attack_interval"]), float(sim.stats["crit_rate"]) * 100.0,
		float(sim.stats["crit_dmg"]), float(sim.stats["defense"]), float(sim.stats["magic_defense"]),
		int(sim.stats["max_hp"]), int(sim.stats["max_mp"])])
	var pass1: bool = (sim.level == 2 and sim.gold == 252 and sim.xp == 10 and sim.xp_next == 111 and sim.total_kills == 12 and sim.wins.has(1) and sim.wins.size() == 1 and sim.attr_points == 3 and sim.skill_points == 6 and sim.stage == 2)
	print("RESULT_AUTO ", "PASS" if pass1 else "FAIL")
	ok = ok and pass1
	sim.free()

	# ---------- 循环本关模式：两轮不重领首通（第 2 周回归） ----------
	var sim2 = BattleSim.new()
	sim2.auto_save = false
	sim2.load_new_game()
	sim2.seed_rng(20261230)
	sim2.loop = true
	var t2 := 0.0
	var first_snapshot := ""
	while sim2.total_kills < 24 and t2 < 1200.0:
		sim2.step(BattleSim.LOGIC_STEP)
		t2 += BattleSim.LOGIC_STEP
		if first_snapshot == "" and sim2.total_kills == 12:
			first_snapshot = "第一轮后 金币 %d | 经验 %d/%d | 等级 %d | 关 %d | 首通 %s" % [sim2.gold, sim2.xp, sim2.xp_next, sim2.level, sim2.stage, str(sim2.wins)]
	print("== 循环本关：两轮 ==")
	print(first_snapshot)
	print("第二轮后 金币 %d | 经验 %d/%d | 等级 %d | 关 %d | 首通 %s | 击杀 %d | 倒下 %d" % [sim2.gold, sim2.xp, sim2.xp_next, sim2.level, sim2.stage, str(sim2.wins), sim2.total_kills, sim2.deaths])
	var pass2: bool = (sim2.wins.has(1) and sim2.wins.size() == 1 and sim2.stage == 1 and sim2.level == 2 and sim2.xp_next == 111 and sim2.total_kills == 24)
	print("RESULT_LOOP ", "PASS" if pass2 else "FAIL")
	ok = ok and pass2
	sim2.free()

	# ---------- 药水 + 新开局首组怪（第 2 周回归） ----------
	var sim3 = BattleSim.new()
	sim3.auto_save = false
	sim3.load_new_game()
	sim3.seed_rng(7)
	var potion_log: Array = []
	sim3.potion_used.connect(func(kind, restore, cost): potion_log.append([kind, restore, cost]))
	sim3.step(BattleSim.LOGIC_STEP)
	sim3.step(BattleSim.LOGIC_STEP)
	var first_group_single: bool = sim3.enemies.size() == 1
	sim3.hp = float(sim3.stats["max_hp"]) * 0.30
	sim3.mp = float(sim3.stats["max_mp"]) * 0.20
	var gold_before: int = sim3.gold
	sim3.step(BattleSim.LOGIC_STEP)
	print("== 药水测试 ==")
	print("首组怪数量 %d | 触发 %s | 金币 %d → %d | 生命 %d/%d | 魔力 %d/%d" % [sim3.enemies.size(), str(potion_log), gold_before, sim3.gold, int(ceil(sim3.hp)), int(sim3.stats["max_hp"]), int(sim3.mp), int(sim3.stats["max_mp"])])
	var pass3: bool = first_group_single and potion_log.size() == 2 and sim3.gold == gold_before - 9 and sim3.hp > float(sim3.stats["max_hp"]) * 0.5 and sim3.mp > float(sim3.stats["max_mp"]) * 0.4
	print("RESULT_POTION ", "PASS" if pass3 else "FAIL")
	ok = ok and pass3
	sim3.free()

	# ---------- 第 3 周：装备掉落 / 换装 / 出售 / 满包 ----------
	var sim4 = BattleSim.new()
	sim4.auto_save = false
	sim4.load_new_game()
	sim4.seed_rng(424242)
	var old_weapon: Dictionary = sim4.equipment["weapon"]
	var old_id: String = str(old_weapon["id"])
	var old_main: int = int(old_weapon["main"])
	var old_atk: int = int(old_weapon["atk"])
	var bag_before: int = sim4.bag.size()
	var attack_before: float = float(sim4.stats["attack"])
	var maxhp_before: float = float(sim4.stats["max_hp"])
	var maxmp_before: float = float(sim4.stats["max_mp"])
	# 同种子单次伤害探针（穿前）：100000 血木桩不会被击杀，不产生掉落
	sim4.seed_rng(777)
	var probe_old = sim4._new_enemy("slime")
	probe_old["hp"] = 100000.0
	probe_old["max_hp"] = 100000.0
	sim4.enemies = [probe_old]
	sim4._refresh_target()
	sim4._player_attack()
	var dmg_old: int = int(round(100000.0 - float(probe_old["hp"])))
	# 测试开关：下一只怪必掉一把更好的同类法杖
	sim4.test_drop_once = true
	var e = sim4._new_enemy("slime")
	sim4.enemies = [e]
	sim4._refresh_target()
	e["hp"] = 1.0
	sim4._kill_enemy(e)
	var dropped: Dictionary = sim4.bag[sim4.bag.size() - 1] if sim4.bag.size() > 0 else {}
	var drop_ok: bool = (sim4.bag.size() == bag_before + 1 and not dropped.is_empty())
	var dropped_rarity: String = "无"
	if drop_ok:
		dropped_rarity = sim4.rarity(dropped)
		drop_ok = (str(dropped.get("id", "")) != old_id and str(dropped.get("slot", "")) == "weapon"
			and str(dropped.get("weapon_type", "")) == "staff" and int(dropped.get("main", 0)) == old_main + 2
			and int(dropped.get("atk", 0)) == old_atk + 3 and int(dropped.get("base_main", 0)) == old_main + 2
			and int(dropped.get("max_enhance", 0)) == 5 and int(dropped.get("enhance_used", 0)) == 0
			and dropped_rarity == "blue" and not sim4.test_drop_once)
	print("== 装备：测试开关掉法杖 ==")
	print("旧武器 %s 智力+%d 攻%d ｜ 掉落 %s 智力+%d 攻%d 品级 %s ｜ 背包 %d → %d ｜ 掉率配置 %.3f" % [
		str(old_weapon["name"]), old_main, old_atk, str(dropped.get("name", "")), int(dropped.get("main", 0)),
		int(dropped.get("atk", 0)), dropped_rarity,
		bag_before, sim4.bag.size(), float(sim4.stages[0].get("gear", 0.0))])
	# 穿戴：只重算一次、旧装备回包最前、生命/魔力按上限比例换算
	sim4.hp = maxhp_before * 0.5
	sim4.mp = maxmp_before * 0.5
	var recalc_before: int = sim4.recalc_count
	var new_id: String = str(dropped.get("id", ""))
	var equip_ok: bool = sim4.equip(new_id)
	var new_max_hp: float = float(sim4.stats["max_hp"])
	var new_max_mp: float = float(sim4.stats["max_mp"])
	var hp_after_equip: float = sim4.hp
	var mp_after_equip: float = sim4.mp
	var expect_attack: float = 80.8
	var equip_pass: bool = (equip_ok and sim4.recalc_count == recalc_before + 1
		and str(sim4.equipment["weapon"]["id"]) == new_id
		and sim4.bag.size() == bag_before + 1 and str(sim4.bag[0]["id"]) == old_id
		and absf(float(sim4.stats["attack"]) - expect_attack) < 0.01
		and absf(new_max_mp - 235.0) < 0.01 and absf(new_max_hp - maxhp_before) < 0.01
		and absf(hp_after_equip - maxhp_before * 0.5) < 0.01
		and absf(mp_after_equip - maxmp_before * 0.5 / maxmp_before * new_max_mp) < 0.01)
	print("穿戴后：攻击 %.1f → %.1f ｜ 魔上限 %.0f → %.0f ｜ 生命 %.1f 魔力 %.1f ｜ 重算次数 +%d ｜ 背包首件 %s" % [
		attack_before, float(sim4.stats["attack"]), maxmp_before, new_max_mp, hp_after_equip, mp_after_equip,
		sim4.recalc_count - recalc_before, str(sim4.bag[0]["name"]) if sim4.bag.size() > 0 else "无"])
	# 同种子单次伤害探针（穿后）
	sim4.seed_rng(777)
	var probe_new = sim4._new_enemy("slime")
	probe_new["hp"] = 100000.0
	probe_new["max_hp"] = 100000.0
	sim4.enemies = [probe_new]
	sim4._refresh_target()
	sim4._player_attack()
	var dmg_new: int = int(round(100000.0 - float(probe_new["hp"])))
	var dmg_pass: bool = dmg_new > dmg_old
	print("同种子单次伤害：穿前 %d → 穿后 %d" % [dmg_old, dmg_new])
	# 出售旧法杖（白色 Lv1 → 3 金）
	sim4.enemies = []
	var sell_target: Dictionary = sim4.bag[0]
	var sell_id: String = str(sell_target["id"])
	var expect_sell: int = sim4.sell_price(sell_target)
	var gold_before_sell: int = sim4.gold
	var got_sell: int = sim4.sell_bag_item(sell_id)
	var sell_pass: bool = (expect_sell == 3 and got_sell == 3 and sim4.gold == gold_before_sell + 3
		and sim4.bag.size() == bag_before and sim4._bag_index(sell_id) < 0)
	print("出售：%s 得 %d 金（预期 %d）｜ 金币 %d → %d ｜ 背包 %d" % [str(sell_target["name"]), got_sell, expect_sell, gold_before_sell, sim4.gold, sim4.bag.size()])
	# 满包：40 格后新掉落直接卖成金币；普通 drop_gear 仍按关卡配置生成实例
	while sim4.bag.size() < 40:
		sim4.bag.append(sim4._make_gear("armor", "测试胸甲", "int", "luk", 2, 1, 0, 2, 8, 0, 3))
	var filler: Dictionary = sim4._make_gear("helmet", "测试软帽", "int", "luk", 2, 1, 0, 2, 0, 4, 3)
	var gold_before_full: int = sim4.gold
	var kept_filler: bool = sim4.receive_gear(filler)
	var full_pass: bool = ((not kept_filler) and sim4.bag.size() == 40 and sim4.gold == gold_before_full + sim4.sell_price(filler))
	var gold_before_drop: int = sim4.gold
	var dg: Dictionary = sim4.drop_gear(false)
	var ilvl_ok: bool = int(dg.get("ilvl", 0)) >= 1 and int(dg.get("ilvl", 0)) <= 2
	var enh_ok: bool = int(dg.get("max_enhance", 0)) >= 3 and int(dg.get("max_enhance", 0)) <= 6
	full_pass = full_pass and ilvl_ok and enh_ok and sim4.bag.size() == 40 and sim4.gold == gold_before_drop + sim4.sell_price(dg)
	var rate_ok: bool = absf(float(sim4.stages[0].get("gear", 0.0)) - 0.135) < 0.0001
	print("满包：40 格后填入 %s 保留=%s ｜ drop_gear 装等 %d 强化上限 %d 品级 %s ｜ 包裹 %d ｜ 正式掉率 %.3f" % [
		str(filler["name"]), str(kept_filler), int(dg.get("ilvl", 0)), int(dg.get("max_enhance", 0)), sim4.rarity(dg), sim4.bag.size(), float(sim4.stages[0].get("gear", 0.0))])
	var pass4: bool = drop_ok and equip_pass and dmg_pass and sell_pass and full_pass and rate_ok
	print("RESULT_GEAR ", "PASS" if pass4 else "FAIL")
	ok = ok and pass4
	sim4.free()

	# ---------- 第 3 周：属性加点与免费重置 ----------
	var sim5 = BattleSim.new()
	sim5.auto_save = false
	sim5.load_new_game()
	sim5.seed_rng(99)
	sim5.attr_points = 3
	sim5.hp = 100.0
	sim5.mp = 100.0
	var atk_base: float = float(sim5.stats["attack"])
	var def_base: float = float(sim5.stats["defense"])
	var hp_max_base: float = float(sim5.stats["max_hp"])
	var int_base: int = int(sim5.stats["attr"]["int"])
	var weapon_id_base: String = str(sim5.equipment["weapon"]["id"])
	var a1: bool = sim5.allocate("int")
	var hp_after1: float = sim5.hp
	var mp_after1: float = sim5.mp
	var a2: bool = sim5.allocate("int")
	var a3: bool = sim5.allocate("str")
	var a4: bool = sim5.allocate("dex")
	var alloc_ok: bool = (a1 and a2 and a3 and (not a4) and sim5.attr_points == 0
		and int(sim5.alloc["int"]) == 2 and int(sim5.alloc["str"]) == 1 and int(sim5.alloc["dex"]) == 0
		and absf(hp_after1 - 105.0) < 0.01 and absf(mp_after1 - 103.0) < 0.01
		and absf(sim5.hp - 115.0) < 0.01 and absf(sim5.mp - 109.0) < 0.01
		and absf(float(sim5.stats["attack"]) - 77.8) < 0.01
		and absf(float(sim5.stats["defense"]) - 20.55) < 0.01
		and int(sim5.stats["attr"]["int"]) == int_base + 2)
	print("== 属性加点与免费重置 ==")
	print("初始：攻击 %.1f 防御 %.1f HP上限 %.0f 智力 %d ｜ 加点：攻击 %.1f 防御 %.1f HP %.1f→%.1f→%.1f MP %.1f→%.1f→%.1f 属性点 %d ｜ 第4次加点=%s" % [
		atk_base, def_base, hp_max_base, int_base, float(sim5.stats["attack"]), float(sim5.stats["defense"]),
		100.0, hp_after1, sim5.hp, 100.0, mp_after1, sim5.mp, sim5.attr_points, str(a4)])
	# 免费重置：返还 3 点、属性回到基础+装备；重置本身不回血
	var n1: int = sim5.refund_points()
	var refund_ok: bool = (n1 == 3 and sim5.attr_points == 3 and sim5.reallocated == 3 and sim5.refundable_points() == 0
		and absf(float(sim5.stats["attack"]) - atk_base) < 0.001
		and absf(float(sim5.stats["defense"]) - def_base) < 0.001
		and int(sim5.stats["attr"]["int"]) == int_base
		and str(sim5.equipment["weapon"]["id"]) == weapon_id_base
		and absf(sim5.hp - 115.0) < 0.01 and absf(sim5.mp - 109.0) < 0.01 and absf(float(sim5.stats["max_hp"]) - hp_max_base) < 0.001)
	# 重置后再分配：不再给 +5 生命 / +3 魔力
	sim5.allocate("int")
	sim5.allocate("int")
	sim5.allocate("str")
	var realloc_ok: bool = (sim5.reallocated == 0 and sim5.attr_points == 0
		and absf(sim5.hp - 115.0) < 0.01 and absf(sim5.mp - 109.0) < 0.01
		and absf(float(sim5.stats["attack"]) - 77.8) < 0.01
		and int(sim5.stats["attr"]["int"]) == int_base + 2)
	# 反复重置 10 轮：点数不复制、不刷回复、装备属性不丢
	var cycle_ok := true
	for cyc in range(10):
		var before_hp: float = sim5.hp
		var before_mp: float = sim5.mp
		var rn: int = sim5.refund_points()
		if rn != 3 or sim5.attr_points != 3 or sim5.refundable_points() != 0:
			cycle_ok = false
		if absf(float(sim5.stats["attack"]) - atk_base) > 0.001 or int(sim5.stats["attr"]["int"]) != int_base:
			cycle_ok = false
		sim5.allocate("int")
		sim5.allocate("int")
		sim5.allocate("str")
		if sim5.attr_points != 0 or sim5.reallocated != 0 or absf(sim5.hp - before_hp) > 0.01 or absf(sim5.mp - before_mp) > 0.01:
			cycle_ok = false
		if absf(float(sim5.stats["attack"]) - 77.8) > 0.01 or int(sim5.stats["attr"]["int"]) != int_base + 2:
			cycle_ok = false
		if str(sim5.equipment["weapon"]["id"]) != weapon_id_base or sim5.stats["attr"].size() != 4:
			cycle_ok = false
	var empty_refund: int = sim5.refund_points()
	var empty_ok: bool = empty_refund == 3 and sim5.refund_points() == 0 and sim5.attr_points == 3
	print("重置：返还 %d 点 ｜ 重置后攻击 %.1f 防御 %.1f 智力 %d HP %.1f MP %.1f ｜ 再分配后 HP %.1f MP %.1f 攻击 %.1f ｜ 10 轮循环=%s ｜ 无点可返时再重置=%d" % [
		n1, float(sim5.stats["attack"]), float(sim5.stats["defense"]), int(sim5.stats["attr"]["int"]),
		115.0, 109.0, sim5.hp, sim5.mp, float(sim5.stats["attack"]), str(cycle_ok), empty_refund])
	var pass5: bool = alloc_ok and refund_ok and realloc_ok and cycle_ok and empty_ok
	print("RESULT_ATTR ", "PASS" if pass5 else "FAIL")
	ok = ok and pass5
	sim5.free()

	# ---------- 第 4 周：卷轴与强化 ----------
	var sim6 = BattleSim.new()
	sim6.auto_save = false
	sim6.load_new_game()
	sim6.seed_rng(13579)
	var staff0: Dictionary = sim6.equipment["weapon"]
	var staff_id: String = str(staff0["id"])
	var int0: int = int(sim6.stats["attr"]["int"])
	var atk0: float = float(sim6.stats["attack"])
	var maxmp0: float = float(sim6.stats["max_mp"])
	var gold0: int = sim6.gold
	var fee1: int = sim6.enhance_fee(staff0)
	var recalc0: int = sim6.recalc_count
	# 100% 卷：新号古木法杖 智力 3→5，金币 156→139，卷轴 3→2，次数 0→1，攻击 73.1→77.8，魔力上限 225→235
	var r1: Dictionary = sim6.enhance(staff_id, "100")
	var ok_first: bool = (bool(r1["ok"]) and bool(r1["success"]) and fee1 == 17 and int0 == 26
		and absf(atk0 - 73.1) < 0.01 and absf(maxmp0 - 225.0) < 0.01
		and sim6.gold == gold0 - 17 and sim6.scroll_count("100", "int") == 2
		and int(staff0["main"]) == 5 and int(staff0["enhance_used"]) == 1 and int(staff0["enhance_success"]) == 1
		and absf(float(sim6.stats["attack"]) - 77.8) < 0.01 and int(sim6.stats["attr"]["int"]) == 28
		and absf(float(sim6.stats["max_mp"]) - 235.0) < 0.01
		and int(r1["main_after"]) == 5 and int(r1["bonus"]) == 2 and int(r1["cost"]) == 17
		and sim6.recalc_count == recalc0 + 1)
	# 60% 卷：费用 26，成则 +4（智力 32 → 攻击 87.2），败不改主属性；成败都扣次数与卷轴
	var m_before2: int = int(staff0["main"])
	var recalc1: int = sim6.recalc_count
	var r2: Dictionary = sim6.enhance(staff_id, "60")
	var s2: bool = bool(r2["success"])
	var ok_second: bool = (bool(r2["ok"]) and int(r2["cost"]) == 26 and sim6.gold == 113
		and int(staff0["enhance_used"]) == 2 and sim6.scroll_count("60", "int") == 0
		and int(staff0["main"]) == (m_before2 + 4 if s2 else m_before2)
		and int(staff0["enhance_success"]) == (2 if s2 else 1)
		and absf(float(sim6.stats["attack"]) - (87.2 if s2 else 77.8)) < 0.01
		and sim6.recalc_count == recalc1 + (1 if s2 else 0))
	# 缺卷轴：拒绝且一分不扣
	var gold_before3: int = sim6.gold
	var r3: Dictionary = sim6.enhance(staff_id, "60")
	var ok_third: bool = ((not bool(r3["ok"])) and str(r3["reason"]) == "对应卷轴不足"
		and sim6.gold == gold_before3 and int(staff0["enhance_used"]) == 2 and sim6.scroll_count("60", "int") == 0)
	# 10% 卷：费用 35，成则 +20、败只消耗；成败都扣卷轴与次数
	var m_before4: int = int(staff0["main"])
	var succ_before4: int = int(staff0["enhance_success"])
	var gold_before4: int = sim6.gold
	var r4: Dictionary = sim6.enhance(staff_id, "10")
	var s4: bool = bool(r4["success"])
	var ok_fourth: bool = (bool(r4["ok"]) and int(r4["cost"]) == 35 and sim6.gold == gold_before4 - 35
		and int(staff0["enhance_used"]) == 3 and sim6.scroll_count("10", "int") == 1
		and int(staff0["main"]) == (m_before4 + 20 if s4 else m_before4)
		and int(staff0["enhance_success"]) == succ_before4 + (1 if s4 else 0)
		and int(r4["main_after"]) == int(staff0["main"]))
	# 金币不足：拒绝且不扣卷轴
	sim6.gold = 0
	var sc_before5: int = sim6.scroll_count("100", "int")
	var r5: Dictionary = sim6.enhance(staff_id, "100")
	var ok_fifth: bool = ((not bool(r5["ok"])) and str(r5["reason"]) == "金币不足" and sim6.gold == 0
		and sim6.scroll_count("100", "int") == sc_before5 and int(staff0["enhance_used"]) == 3)
	# 次数用尽：拒绝且不扣金币/卷轴
	sim6.gold = 1000
	staff0["enhance_used"] = int(staff0["max_enhance"])
	var r6: Dictionary = sim6.enhance(staff_id, "100")
	var ok_sixth: bool = ((not bool(r6["ok"])) and str(r6["reason"]) == "强化次数已满" and sim6.gold == 1000
		and sim6.scroll_count("100", "int") == sc_before5 and int(staff0["enhance_used"]) == int(staff0["max_enhance"]))
	# 背包里的装备强化成功不改面板属性（不触发重算）
	var dummy: Dictionary = sim6._make_gear("armor", "测试胸甲", "str", "luk", 2, 1, 0, 2, 8, 0, 1000)
	sim6.bag.append(dummy)
	sim6.gold = 50000000
	for k in BattleSim.SCROLL_STATS:
		sim6.scrolls[k] = 1000
		sim6.scrolls["scroll60"][k] = 1000
		sim6.scrolls["scroll100"][k] = 1000
	var did: String = str(dummy["id"])
	var recalc_bag: int = sim6.recalc_count
	var rb: Dictionary = sim6.enhance(did, "100")
	var bag_ok: bool = (bool(rb["ok"]) and bool(rb["success"]) and int(dummy["main"]) == 4 and sim6.recalc_count == recalc_bag)
	# 概率校准：10% 卷 400 次、60% 卷 400 次（统计区间留足余量）
	var n10 := 0
	var s10 := 0
	for i in range(400):
		var a10: Dictionary = sim6.enhance(did, "10")
		if bool(a10["ok"]):
			n10 += 1
			if bool(a10["success"]):
				s10 += 1
	var n60 := 0
	var s60 := 0
	for i in range(400):
		var a60: Dictionary = sim6.enhance(did, "60")
		if bool(a60["ok"]):
			n60 += 1
			if bool(a60["success"]):
				s60 += 1
	var p10: float = float(s10) / float(maxi(1, n10))
	var p60: float = float(s60) / float(maxi(1, n60))
	var prob_ok: bool = (n10 == 400 and n60 == 400 and p10 >= 0.04 and p10 <= 0.17 and p60 >= 0.50 and p60 <= 0.70)
	var pass6: bool = ok_first and ok_second and ok_third and ok_fourth and ok_fifth and ok_sixth and bag_ok and prob_ok
	print("== 卷轴与强化 ==")
	print("100%%卷首次：费用 %d 金币 %d→%d 卷轴 %d→%d 主属性 %d→%d 攻击 %.1f→%.1f 重算+%d ｜ 60%%卷 %s 攻击 %.1f ｜ 10%%卷 %s 费用 %d ｜ 拒绝：%s / %s / %s" % [
		fee1, gold0, gold0 - 17, 3, 2, 3, 5, atk0, 77.8, 1, "成功" if s2 else "失败", 87.2 if s2 else 77.8,
		"成功" if s4 else "失败", int(r4["cost"]), str(r3["reason"]), str(r5["reason"]), str(r6["reason"])])
	print("概率校准：10%% 卷 %d/%d = %.1f%% ｜ 60%% 卷 %d/%d = %.1f%% ｜ 背包强化不改面板=%s" % [s10, n10, p10 * 100.0, s60, n60, p60 * 100.0, str(bag_ok)])
	print("RESULT_SCROLL ", "PASS" if pass6 else "FAIL")
	ok = ok and pass6
	sim6.free()

	# ---------- 第 4 周：火球术 ----------
	var sim7 = BattleSim.new()
	sim7.auto_save = false
	sim7.load_new_game()
	sim7.seed_rng(2468)
	var tjson = JSON.parse_string(FileAccess.get_file_as_string("res://reference/talents.json"))
	var fb_row: Dictionary = {}
	if typeof(tjson) == TYPE_ARRAY:
		for n in tjson:
			if typeof(n) == TYPE_DICTIONARY and str(n.get("id", "")) == "fireball":
				fb_row = n
	var fb_cfg: Dictionary = BattleSim.SKILLS.get("fireball", {})
	var cfg_ok: bool = (not fb_row.is_empty() and str(fb_cfg.get("element", "")) == str(fb_row.get("element", ""))
		and str(fb_cfg.get("target", "")) == str(fb_row.get("target", ""))
		and absf(float(fb_cfg.get("mult", 0.0)) - float(fb_row.get("mult", 0.0))) < 0.0001
		and absf(float(fb_cfg.get("cd", 0.0)) - float(fb_row.get("cd", 0.0))) < 0.0001
		and int(fb_cfg.get("mp", 0)) == int(fb_row.get("mp", 0)))
	var sp0: int = sim7.skill_points
	var learn1: bool = sim7.learn_skill("fireball")
	var learn2: bool = sim7.learn_skill("fireball")
	var learn_ok: bool = (learn1 and (not learn2) and sim7.skill_points == sp0 - 1 and int(sim7.skill_levels.get("fireball", 0)) == 1)
	var sim7b = BattleSim.new()
	sim7b.auto_save = false
	sim7b.load_new_game()
	sim7b.skill_points = 0
	var no_point_ok: bool = not sim7b.learn_skill("fireball")
	sim7b.free()
	# 关掉暴击消除随机，只比较元素倍率：史莱姆弱火 ×1.5，哥布林抗火 ×0.5，同种子伤害差 3 倍
	sim7.stats["crit_rate"] = 0.0
	sim7.player_cd = 99.0
	sim7.mp = 100.0
	var sp: float = float(sim7.stats["spell_power"])
	var slime_p: Dictionary = sim7._new_enemy("slime")
	slime_p["hp"] = 100000.0
	slime_p["max_hp"] = 100000.0
	sim7.enemies = [slime_p]
	sim7._refresh_target()
	sim7.seed_rng(555)
	sim7._tick_active_skills(BattleSim.LOGIC_STEP)
	var dmg_slime: float = 100000.0 - float(slime_p["hp"])
	var mp_after_cast: float = sim7.mp
	var cd_after_cast: float = float(sim7.skill_cd.get("fireball", -1.0))
	var cast_ok: bool = (absf(mp_after_cast - 88.0) < 0.001 and absf(cd_after_cast - 3.0) < 0.001
		and dmg_slime >= floor(sp * 1.8 * 1.5 * 0.95) and dmg_slime <= floor(sp * 1.8 * 1.5 * 1.05 + 1.0))
	var gob_p: Dictionary = sim7._new_enemy("goblin")
	gob_p["hp"] = 100000.0
	gob_p["max_hp"] = 100000.0
	sim7.enemies = [gob_p]
	sim7._refresh_target()
	sim7.skill_cd["fireball"] = 0.0
	sim7.mp = 100.0
	sim7.seed_rng(555)
	sim7._tick_active_skills(BattleSim.LOGIC_STEP)
	var dmg_gob: float = 100000.0 - float(gob_p["hp"])
	var elem_ok: bool = (absf(dmg_slime - 3.0 * dmg_gob) <= 3.0
		and dmg_gob >= floor(sp * 1.8 * 0.5 * 0.95) and dmg_gob <= floor(sp * 1.8 * 0.5 * 1.05 + 1.0))
	# 蓝不够：不施放、不进冷却
	sim7.skill_cd["fireball"] = 0.0
	sim7.mp = 11.0
	var gob_hp_before: float = float(gob_p["hp"])
	sim7.seed_rng(556)
	sim7._tick_active_skills(BattleSim.LOGIC_STEP)
	var no_mp_ok: bool = (absf(sim7.mp - 11.0) < 0.001 and absf(float(gob_p["hp"]) - gob_hp_before) < 0.001 and absf(float(sim7.skill_cd.get("fireball", -1.0))) < 0.001)
	# 冷却中：只走冷却、不扣蓝
	sim7.skill_cd["fireball"] = 2.0
	sim7.mp = 100.0
	sim7._tick_active_skills(BattleSim.LOGIC_STEP)
	var cd_ok: bool = (absf(sim7.mp - 100.0) < 0.001 and absf(float(sim7.skill_cd["fireball"]) - 1.9) < 0.001)
	# 完整 step：回蓝 2.4×0.1 后再放火球扣 12，冷却置 3.0
	var sim7c = BattleSim.new()
	sim7c.auto_save = false
	sim7c.load_new_game()
	sim7c.seed_rng(97531)
	sim7c.learn_skill("fireball")
	var sl2: Dictionary = sim7c._new_enemy("slime")
	sl2["hp"] = 100000.0
	sl2["max_hp"] = 100000.0
	sim7c.enemies = [sl2]
	sim7c._refresh_target()
	sim7c.mp = 100.0
	sim7c.step(BattleSim.LOGIC_STEP)
	var mp_step_ok: bool = (absf(sim7c.mp - (100.0 + 2.4 * 0.1 - 12.0)) < 0.01 and absf(float(sim7c.skill_cd.get("fireball", -1.0)) - 3.0) < 0.001)
	for i in range(10):
		sim7c.step(BattleSim.LOGIC_STEP)
	var cd_decay_ok: bool = absf(float(sim7c.skill_cd["fireball"]) - 2.0) < 0.011
	var pass7: bool = cfg_ok and learn_ok and no_point_ok and cast_ok and elem_ok and no_mp_ok and cd_ok and mp_step_ok and cd_decay_ok
	print("== 火球术 ==")
	print("配置与 talents.json 一致=%s ｜ 学习 -1 点=%s 再学=%s 无点学习=%s ｜ 法术强度 %.1f 火球打史莱姆 %d（弱火×1.5）打哥布林 %d（抗火×0.5）｜ 耗蓝 %.0f 冷却 %.1f ｜ 蓝不足=%s 冷却中=%s" % [
		str(cfg_ok), str(learn_ok), str(learn2), str(no_point_ok), sp, int(dmg_slime), int(dmg_gob), mp_after_cast, cd_after_cast, str(no_mp_ok), str(cd_ok)])
	print("RESULT_SKILL ", "PASS" if pass7 else "FAIL")
	ok = ok and pass7
	sim7.free()
	sim7c.free()

	# ---------- 第 4 周：第二关 + 选关 + 卷轴掉率与保底 ----------
	var sim8 = BattleSim.new()
	sim8.auto_save = false
	sim8.load_new_game()
	sim8.seed_rng(31337)
	sim8.hp = 30.0
	sim8.mp = 10.0
	var t_ok: bool = sim8.travel(2)
	var e0: Dictionary = sim8.enemies[0] if sim8.enemies.size() > 0 else {}
	var travel_ok: bool = (t_ok and sim8.stage == 2 and sim8.stage_kills == 0 and sim8.group_index == 1
		and (not sim8.cleared) and (not sim8.paused)
		and absf(sim8.hp - float(sim8.stats["max_hp"])) < 0.01 and absf(sim8.mp - float(sim8.stats["max_mp"])) < 0.01
		and sim8.enemies.size() == 1 and str(e0.get("id", "")) == "goblin"
		and sim8.kills_needed() == 16 and sim8.stage_name() == "静谧森林"
		and int(e0.get("hp", 0)) == 270 and int(e0.get("max_hp", 0)) == 270
		and (not sim8.travel(0)) and (not sim8.travel(11)))
	sim8.enemies = []
	sim8._spawn_group()
	var ids: Array = []
	for e in sim8.enemies:
		ids.append(str(e.get("id", "")))
	var group_ok: bool = (sim8.enemies.size() == 2 and ids.has("goblin") and ids.has("slime") and sim8.group_index == 2)
	var kn2: int = sim8.kills_needed()
	var sn2: String = sim8.stage_name()
	var foes2: Array = sim8.stage_foes(2)
	var aff_ok: bool = (foes2.size() == 2 and str(foes2[0]) == "goblin" and str(foes2[1]) == "slime"
		and sim8.affinity_text("goblin") == "弱冰 抗火" and sim8.affinity_text("slime") == "弱火 抗冰"
		and sim8.stage_is_boss(5) and sim8.stage_is_boss(10) and (not sim8.stage_is_boss(2))
		and sim8.monster_name("goblin") == "蘑菇哥布林")
	# 掉率分布：第 2 关下 10% 档 5%、60% 档 35.8%、100% 档 59.2%；主属性约 68%
	sim8.enemies = []
	sim8.seed_rng(20260101)
	var c10 := 0
	var c60 := 0
	var c100 := 0
	var cpri := 0
	for i in range(2000):
		var dr: Dictionary = sim8.drop_scroll(false)
		match str(dr["tier"]):
			"10":
				c10 += 1
			"60":
				c60 += 1
			_:
				c100 += 1
		if str(dr["stat"]) == "int":
			cpri += 1
	var f10: float = float(c10) / 2000.0
	var f60: float = float(c60) / 2000.0
	var f100: float = float(c100) / 2000.0
	var fpri: float = float(cpri) / 2000.0
	var dist_ok: bool = (f10 >= 0.02 and f10 <= 0.09 and f60 >= 0.25 and f60 <= 0.37 and f100 >= 0.57 and f100 <= 0.72 and fpri >= 0.62 and fpri <= 0.74)
	# 保底：主属性三档卷 <6、掉率 0 时，连续 12 杀强制掉 1 张主属性卷并清零计数
	sim8.stage = 2
	sim8.wins = [2]
	sim8.scrolls = {"str": 0, "int": 0, "dex": 0, "scroll60": {"str": 0, "int": 0, "dex": 0}, "scroll100": {"str": 0, "int": 0, "dex": 0}}
	sim8.scroll_dry = 0
	var pity_drops := 0
	for i in range(11):
		if sim8._scroll_award(0.0):
			pity_drops += 1
	var dry_at_11: int = sim8.scroll_dry
	var got_12: bool = sim8._scroll_award(0.0)
	var pity_ok: bool = (pity_drops == 0 and dry_at_11 == 11 and got_12 and sim8.scroll_dry == 0 and sim8.scrolls_total("int") == 1)
	# 卷轴够 6 张：不攒保底、掉率 0 时不会掉
	sim8.scroll_dry = 0
	for k in BattleSim.SCROLL_STATS:
		sim8.scrolls["scroll100"][k] = 0
	sim8.scrolls["scroll100"]["int"] = 10
	var no_pity: bool = true
	for i in range(20):
		if sim8._scroll_award(0.0):
			no_pity = false
	var full_ok: bool = (no_pity and sim8.scroll_dry == 0 and sim8.scrolls_total("int") == 10)
	# 第 2 关整关跑通：16 杀首通、首通奖励、自动推进到第 3 关
	sim8.loop = false
	sim8.wins = []
	sim8.equipment["weapon"]["main"] = 20
	sim8.equipment["armor"]["hp"] = 400
	sim8._recalc_stats()
	var gold_before2: int = sim8.gold
	sim8.travel(2)
	var t8 := 0.0
	while (not sim8.wins.has(2)) and t8 < 300.0:
		sim8.step(BattleSim.LOGIC_STEP)
		t8 += BattleSim.LOGIC_STEP
	var clear_ok: bool = (sim8.wins.has(2) and sim8.stage == 3 and sim8.stage_kills == 0
		and sim8.total_kills >= 16 and sim8.gold >= gold_before2 + 112 and sim8.xp > 0)
	var pass8: bool = travel_ok and group_ok and aff_ok and dist_ok and pity_ok and full_ok and clear_ok
	print("== 第二关与选关 ==")
	print("前往第 2 关：%s 击杀 %d/%d 首组 %s ｜ 下一组 %s ｜ 弱点 %s ｜ 掉率 10%%=%.1f%% 60%%=%.1f%% 100%%=%.1f%% 主属性=%.1f%% ｜ 保底 11 杀无 %s 第 12 杀 %s 计数=%d ｜ 卷轴充足=%s ｜ 第 2 关 %d 秒通关 金币 +%d" % [
		str(travel_ok), kn2, 16, sn2, str(ids), sim8.affinity_text("goblin"),
		f10 * 100.0, f60 * 100.0, f100 * 100.0, fpri * 100.0, str(dry_at_11), str(got_12), int(sim8.scroll_dry), str(full_ok), int(t8), sim8.gold - gold_before2])
	print("RESULT_MAP ", "PASS" if pass8 else "FAIL")
	ok = ok and pass8
	sim8.free()

	# ---------- 第 4 周：存档 v3（临时文件 + .bak 回退 + 兼容 v2） ----------
	var udir := DirAccess.open("user://")
	var test_path := "user://save_starlight_test.json"
	var v2_path := "user://save_starlight_v2_test.json"
	for p_ in [test_path, test_path + ".bak", test_path + ".tmp", v2_path, v2_path + ".bak"]:
		if FileAccess.file_exists(p_) and udir != null:
			udir.remove(p_.get_file())
	var sim9 = BattleSim.new()
	sim9.auto_save = false
	sim9.save_path = test_path
	sim9.load_new_game()
	sim9.seed_rng(8888)
	sim9.enhance(str(sim9.equipment["weapon"]["id"]), "100")
	sim9.learn_skill("fireball")
	sim9.scroll_dry = 7
	sim9.travel(2)
	sim9.auto_save = true
	var saved1: bool = sim9.save_game()
	var tmp_gone: bool = (saved1 and FileAccess.file_exists(test_path) and not FileAccess.file_exists(test_path + ".tmp"))
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(test_path))
	var file_ok: bool = (tmp_gone and typeof(parsed) == TYPE_DICTIONARY and int(parsed.get("version", 0)) == 3
		and int(parsed.get("scroll_dry", -1)) == 7
		and absf(float(parsed["scrolls"]["scroll100"]["int"]) - 2.0) < 0.001
		and int(parsed["skill_levels"]["fireball"]) == 1)
	sim9.gold = 999
	var saved2: bool = sim9.save_game()
	var bak_ok: bool = (saved2 and FileAccess.file_exists(test_path + ".bak") and not FileAccess.file_exists(test_path + ".tmp"))
	var sim9b = BattleSim.new()
	sim9b.auto_save = false
	sim9b.save_path = test_path
	var loaded1: bool = sim9b.load_game()
	var w9: Dictionary = sim9b.equipment.get("weapon", {})
	var roundtrip_ok: bool = (loaded1 and sim9b.stage == 2 and sim9b.gold == 999 and sim9b.skill_points == 4
		and int(sim9b.skill_levels.get("fireball", 0)) == 1 and int(sim9b.scroll_dry) == 7
		and sim9b.scroll_count("100", "int") == 2 and sim9b.scroll_count("60", "int") == 1 and sim9b.scroll_count("10", "int") == 2
		and int(w9.get("main", 0)) == 5 and int(w9.get("enhance_used", 0)) == 1 and int(w9.get("enhance_success", 0)) == 1
		and absf(float(sim9b.stats["attack"]) - 77.8) < 0.01)
	# 破坏正式档 → 回退 .bak（保存的是上一份：金币 139）
	var fbad := FileAccess.open(test_path, FileAccess.WRITE)
	fbad.store_string("{broken")
	fbad.close()
	var sim9c = BattleSim.new()
	sim9c.auto_save = false
	sim9c.save_path = test_path
	var loaded_bak: bool = sim9c.load_game()
	var bak_load_ok: bool = (loaded_bak and sim9c.stage == 2 and sim9c.gold == 139 and int(sim9c.scroll_dry) == 7)
	# 兼容 v2：去掉 v3 字段后读档，卷轴回到初始配置、技能为空、装备与金币保留
	var sim9d = BattleSim.new()
	sim9d.auto_save = false
	sim9d.save_path = v2_path
	sim9d.load_new_game()
	var v2data: Dictionary = sim9d.to_save()
	v2data["version"] = 2
	v2data.erase("scrolls")
	v2data.erase("scroll_dry")
	v2data.erase("skill_levels")
	v2data["gold"] = 321
	v2data["stage"] = 1
	v2data["wins"] = []
	var fv2 := FileAccess.open(v2_path, FileAccess.WRITE)
	fv2.store_string(JSON.stringify(v2data))
	fv2.close()
	var sim9e = BattleSim.new()
	sim9e.auto_save = false
	sim9e.save_path = v2_path
	var loaded_v2: bool = sim9e.load_game()
	var v2_ok: bool = (loaded_v2 and sim9e.stage == 1 and sim9e.gold == 321 and sim9e.equipment.size() == 7
		and sim9e.scroll_count("100", "int") == 3 and sim9e.scroll_count("60", "int") == 1 and sim9e.scroll_count("10", "int") == 2
		and sim9e.scrolls_total("int") == 6 and sim9e.scroll_dry == 0 and sim9e.skill_levels.is_empty())
	# 清理测试存档，避免影响正式存档与下次测试
	for p2 in [test_path, test_path + ".bak", test_path + ".tmp", v2_path, v2_path + ".bak"]:
		if FileAccess.file_exists(p2) and udir != null:
			udir.remove(p2.get_file())
	var pass9: bool = file_ok and bak_ok and roundtrip_ok and bak_load_ok and v2_ok
	print("== 存档 v3 ==")
	print("写入(无.tmp)=%s 版本=%s ｜ 生成.bak=%s ｜ 读回：关%d 金币%d 卷轴100=%d 保底=%d 技能=%s 攻击%.1f ｜ 坏档回退.bak：金币%d=%s ｜ 兼容v2：金币%d 卷轴合计%d=%s" % [
		str(tmp_gone), str(int(parsed.get("version", 0))) if typeof(parsed) == TYPE_DICTIONARY else "?", str(bak_ok),
		sim9b.stage, sim9b.gold, sim9b.scroll_count("100", "int"), sim9b.scroll_dry, str(sim9b.skill_levels), float(sim9b.stats["attack"]),
		sim9c.gold, str(bak_load_ok), sim9e.gold, sim9e.scrolls_total("int"), str(v2_ok)])
	print("RESULT_SAVE ", "PASS" if pass9 else "FAIL")
	ok = ok and pass9
	sim9.free()
	sim9b.free()
	sim9c.free()
	sim9d.free()
	sim9e.free()

	print("RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
