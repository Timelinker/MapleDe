extends Node
## 一键测试：自动跑完第一关并打印结果（无窗口可跑）
## 运行：godot --headless --path output/Starlight res://tests/test_stage1.tscn

const BattleSim = preload("res://scripts/core/battle_sim.gd")

func _ready() -> void:
	var ok := true
	# ---------- 自动推进模式：12 杀首通 ----------
	var sim = BattleSim.new()
	sim.auto_save = false
	sim.load_new_game()
	sim.seed_rng(20261230)
	var t := 0.0
	while not sim.wins.has(1) and t < 600.0:
		sim.step(BattleSim.LOGIC_STEP)
		t += BattleSim.LOGIC_STEP
	print("== 自动推进：首次通关 ==")
	print("耗时 %.1f 秒 | 等级 Lv.%d | 金币 %d | 经验 %d/%d | 击杀 %d | 首通 %s | 属性点 %d | 天赋点 %d | 当前关 %d | 倒下 %d" % [
		t, sim.level, sim.gold, sim.xp, sim.xp_next, sim.total_kills, str(sim.wins),
		sim.attr_points, sim.skill_points, sim.stage, sim.deaths])
	var pass1: bool = (sim.level == 2 and sim.gold == 252 and sim.xp == 10 and sim.xp_next == 111 and sim.total_kills == 12 and sim.wins.has(1) and sim.wins.size() == 1 and sim.attr_points == 3 and sim.skill_points == 6 and sim.stage == 2)
	print("RESULT_AUTO ", "PASS" if pass1 else "FAIL")
	ok = ok and pass1
	sim.free()

	# ---------- 循环本关模式：两轮不重领首通 ----------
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

	# ---------- 药水 + 新开局首组怪 ----------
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

	print("RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
