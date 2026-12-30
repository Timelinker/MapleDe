extends Node
## 一键测试：第 2 周回归 + 第 3 周装备/背包/加点规则（无窗口可跑）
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

	print("RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
