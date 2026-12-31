extends Control
## 《星辉冒险》第 4 周原型：卷轴强化 / 第二关静谧森林（哥布林素材+弱点抗性）/ 火球术 / 选关与循环
## 战斗规则在 scripts/core/battle_sim.gd；本脚本只负责显示、动画、面板与按键。

const SCREEN := Vector2(480, 854)
const BattleSim = preload("res://scripts/core/battle_sim.gd")
const Bar = preload("res://scripts/ui/mini_bar.gd")
const FRAME_DIR := "res://assets/char/moonrabbit/frames/"
const MOB_DIR := "res://assets/mobs/"
const MOB_KINDS := ["slime", "goblin"]
const PLAYER_POS := Vector2(24, 280)
const GROUND_Y := 470.0
const ENEMY_Y := 374.0
const ENEMY_X := [336.0, 232.0, 140.0]
const ATTACK_ANIM_TIME := 0.86
const MOB_HIT_FRAME := 0.1
const MOB_DEATH_FRAME := 0.09
const MOB_IDLE_FRAME := 1.0 / 6.0
const NOTICE_TIME := 2.6
const RARITY_BG := {"gray": "#d9d2c7", "white": "#fff6e0", "blue": "#bfe0ff", "orange": "#ffd39a", "red": "#ffb0b0"}
const RARITY_TXT := {"gray": "#5c5044", "white": "#312d48", "blue": "#1c4f8a", "orange": "#8a4a10", "red": "#9b1c3c"}
const ATTR_HINTS := {
	"str": "剑、枪、双刀攻击与物防、生命",
	"int": "杖、书攻击与法术、法力、魔防",
	"dex": "弓类攻击、部分物防与暴击",
	"luk": "暴击率与暴击伤害",
}

class EnemyView:
	var index := 0
	var sprite: TextureRect
	var name_label: Label
	var hp_label: Label
	var bar
	var mark: Label
	var uid := 0
	var kind := "slime"
	var anim := "idle"
	var t := 0.0
	var i := 0

var _sim
var _font: Font
var _player: TextureRect
var _hp_bar
var _mp_bar
var _xp_bar
var _hp_label: Label
var _mp_label: Label
var _stage_label: Label
var _lv_label: Label
var _gold_label: Label
var _mode_label: Label
var _stat_label: Label
var _stat2_label: Label
var _combat_label: Label
var _notice_label: Label
var _notice_t := 0.0
var _float_root: Control
var _pause_overlay: Control
var _views: Array = []
var _idle_frames: Array = []
var _attack_frames: Array = []
## 怪物帧：kind -> {"idle": [...], "hit": [...], "death": [...]}
var _mob_frames: Dictionary = {}
var _player_anim := "idle"
var _player_t := 0.0
var _player_i := 0
var _floats: Array = []
var _rng := RandomNumberGenerator.new()
var _panel_root: Control
var _panel_content: Control
var _panel_title: Label
var _panel_msg: Label
var _tab_map_btn: Button
var _tab_char_btn: Button
var _tab_gear_btn: Button
var _panel_tab := "gear"
var _panel_open := false
var _prev_paused := false
var _sel_gear_id := ""
var _bag_page := 0
var _map_sel := 1

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	_font = _make_font()
	_load_textures()
	_build_ui()
	_build_panel()

	_sim = BattleSim.new()
	_sim.name = "BattleSim"
	_sim.player_hit.connect(_on_player_hit)
	_sim.enemy_hit_player.connect(_on_enemy_hit_player)
	_sim.enemy_died.connect(_on_enemy_died)
	_sim.player_died.connect(_on_player_died)
	_sim.stage_cleared.connect(_on_stage_cleared)
	_sim.level_up.connect(_on_level_up)
	_sim.potion_used.connect(_on_potion_used)
	_sim.gear_dropped.connect(_on_gear_dropped)
	_sim.gear_auto_sold.connect(_on_gear_auto_sold)
	_sim.gear_enhanced.connect(_on_gear_enhanced)
	_sim.scroll_dropped.connect(_on_scroll_dropped)
	_sim.skill_cast.connect(_on_skill_cast)
	add_child(_sim)
	_refresh()

# ---------- 界面 ----------

func _build_ui() -> void:
	add_child(_rect(Vector2.ZERO, SCREEN, "#f3e8d3"))

	add_child(_rect(Vector2.ZERO, Vector2(480, 78), "#312d48"))
	add_child(_label("星辉冒险 · 竖屏原型", Vector2(14, 4), 13, "#ffda8a"))
	_stage_label = _label("", Vector2(14, 24), 9, "#fff1cf")
	add_child(_stage_label)
	_lv_label = _label("", Vector2(14, 40), 8, "#fff1cf")
	add_child(_lv_label)
	_xp_bar = Bar.new()
	_xp_bar.position = Vector2(14, 60)
	_xp_bar.size = Vector2(452, 8)
	_xp_bar.fill_color = Color.html("#ffe17a")
	add_child(_xp_bar)
	_gold_label = _label("金币 156", Vector2(300, 4), 14, "#ffe08a")
	_gold_label.size = Vector2(166, 22)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_gold_label)
	_mode_label = _label("", Vector2(300, 28), 8, "#fff1cf")
	_mode_label.size = Vector2(166, 14)
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_mode_label)

	add_child(_rect(Vector2(24, GROUND_Y), Vector2(432, 2), "#d9c6a6"))

	_player = TextureRect.new()
	_player.position = PLAYER_POS
	_player.size = Vector2(192, 192)
	_player.stretch_mode = TextureRect.STRETCH_SCALE
	_player.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_player)

	for i in range(3):
		_views.append(_make_enemy_view(i))

	_hp_bar = Bar.new()
	_hp_bar.position = Vector2(24, 556)
	_hp_bar.size = Vector2(432, 18)
	add_child(_hp_bar)
	_hp_label = _label("", Vector2(24, 556), 9, "#ffffff")
	_hp_label.size = Vector2(432, 18)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_hp_label)

	_mp_bar = Bar.new()
	_mp_bar.position = Vector2(24, 582)
	_mp_bar.size = Vector2(432, 12)
	_mp_bar.fill_color = Color.html("#5fc8ff")
	add_child(_mp_bar)
	_mp_label = _label("", Vector2(24, 582), 8, "#ffffff")
	_mp_label.size = Vector2(432, 12)
	_mp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_mp_label)

	_stat_label = _label("", Vector2(24, 612), 9, "#443644")
	add_child(_stat_label)
	_stat2_label = _label("", Vector2(24, 628), 9, "#443644")
	add_child(_stat2_label)
	_combat_label = _label("", Vector2(24, 650), 11, "#312d48")
	add_child(_combat_label)
	_notice_label = _label("", Vector2(24, 680), 10, "#d63f7a")
	add_child(_notice_label)
	add_child(_label("空格 暂停 · R 重开 · L 循环 · M 选关 · H 药水 · T 测试掉法杖 · B 背包 · C 角色", Vector2(18, 814), 8, "#6b5b49"))

	_float_root = Control.new()
	_float_root.position = Vector2.ZERO
	_float_root.size = SCREEN
	_float_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_root)

	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.08, 0.06, 0.12, 0.62)
	_pause_overlay.position = Vector2.ZERO
	_pause_overlay.size = SCREEN
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.visible = false
	add_child(_pause_overlay)
	var pt := _label("已暂停", Vector2(0, 376), 24, "#ffffff")
	pt.size = Vector2(480, 36)
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_overlay.add_child(pt)
	var ps := _label("按空格继续", Vector2(0, 420), 11, "#ffe08a")
	ps.size = Vector2(480, 20)
	ps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_overlay.add_child(ps)

func _make_enemy_view(i: int) -> EnemyView:
	var v := EnemyView.new()
	v.index = i
	var x: float = ENEMY_X[i]
	v.mark = _label("▼", Vector2(x + 40.0, ENEMY_Y - 50.0), 10, "#ffda8a")
	v.mark.visible = false
	add_child(v.mark)
	v.name_label = _label("", Vector2(x, ENEMY_Y - 36.0), 8, "#6b5b49")
	v.name_label.visible = false
	add_child(v.name_label)
	v.bar = Bar.new()
	v.bar.position = Vector2(x, ENEMY_Y - 20.0)
	v.bar.size = Vector2(96, 10)
	v.bar.fill_color = Color.html("#ff6b6b")
	v.bar.visible = false
	add_child(v.bar)
	v.hp_label = _label("", Vector2(x, ENEMY_Y - 20.0), 7, "#ffffff")
	v.hp_label.size = Vector2(96, 10)
	v.hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.hp_label.visible = false
	add_child(v.hp_label)
	v.sprite = TextureRect.new()
	v.sprite.position = Vector2(x, ENEMY_Y)
	v.sprite.size = Vector2(96, 96)
	v.sprite.stretch_mode = TextureRect.STRETCH_SCALE
	v.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	v.sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.sprite.visible = false
	add_child(v.sprite)
	return v

# ---------- 每帧 ----------

func _process(delta: float) -> void:
	_refresh()
	_update_floats(delta)
	_tick_notice(delta)
	_sync_enemies()
	if _sim == null or _sim.paused:
		return
	_update_player_anim(delta)
	for v in _views:
		_update_enemy_anim(v, delta)

func _refresh() -> void:
	if _sim == null:
		return
	var st: Dictionary = _sim.stats
	_stage_label.text = "第 %d 关 · %s · 击杀 %d/%d" % [int(_sim.stage), _sim.stage_name(), int(_sim.stage_kills), int(_sim.kills_needed())]
	_lv_label.text = "Lv.%d · 经验 %d/%d · 属性点 %d · 天赋点 %d" % [int(_sim.level), int(_sim.xp), int(_sim.xp_next), int(_sim.attr_points), int(_sim.skill_points)]
	_xp_bar.set_ratio(_sim.xp_ratio())
	_gold_label.text = "金币 %d" % int(_sim.gold)
	_mode_label.text = ("循环本关" if _sim.loop else "自动推进") + (" · 药水开" if _sim.auto_potion else " · 药水关")
	_hp_bar.set_ratio(_sim.hp_ratio())
	_mp_bar.set_ratio(_sim.mp_ratio())
	_hp_label.text = "生命 %d / %d" % [int(ceil(_sim.hp)), int(st["max_hp"])]
	_mp_label.text = "魔力 %d / %d" % [int(_sim.mp), int(st["max_mp"])]
	_stat_label.text = "攻击 %.1f · 攻速 %.2fs · 暴击 %.1f%%（×%.2f）" % [float(st["attack"]), float(st["attack_interval"]), float(st["crit_rate"]) * 100.0, float(st["crit_dmg"])]
	_stat2_label.text = "防御 %.0f · 魔防 %.0f · 生命上限 %d · 魔力上限 %d" % [float(st["defense"]), float(st["magic_defense"]), int(st["max_hp"]), int(st["max_mp"])]
	var skill_txt := ""
	if int(_sim.skill_levels.get("fireball", 0)) > 0:
		var cd: float = float(_sim.skill_cd.get("fireball", 0.0))
		skill_txt = " · 火球 %s" % ("就绪" if cd <= 0.0 else "%.1fs" % cd)
	_combat_label.text = "击杀 %d · 金币 %d · 倒下 %d%s" % [int(_sim.total_kills), int(_sim.gold), int(_sim.deaths), skill_txt]

# ---------- 敌人视图同步 ----------

func _view_of(uid: int):
	for v in _views:
		if v.uid == uid:
			return v
	return null

func _free_view():
	for v in _views:
		if v.uid == 0:
			return v
	return null

## 取某种怪物的三组帧；没有对应素材时退回史莱姆
func _frames(kind: String) -> Dictionary:
	var f = _mob_frames.get(kind, _mob_frames.get("slime", {}))
	if typeof(f) == TYPE_DICTIONARY:
		return f
	return {"idle": [], "hit": [], "death": []}

func _sync_enemies() -> void:
	if _sim == null:
		return
	var active: Dictionary = {}
	for e in _sim.enemies:
		if bool(e.get("alive", false)):
			active[int(e["uid"])] = e
	for uid in active.keys():
		if _view_of(uid) == null:
			var free = _free_view()
			if free != null:
				var ne: Dictionary = active[uid]
				var nkind: String = str(ne.get("id", "slime"))
				if not _mob_frames.has(nkind):
					nkind = "slime"
				free.uid = uid
				free.kind = nkind
				free.anim = "idle"
				free.t = 0.0
				free.i = 0
				free.sprite.visible = true
				_set_frame(free.sprite, _frames(nkind)["idle"], 0)
	for v in _views:
		if v.uid == 0:
			v.sprite.visible = false
			v.name_label.visible = false
			v.hp_label.visible = false
			v.bar.visible = false
			v.mark.visible = false
			continue
		if active.has(v.uid):
			var e: Dictionary = active[v.uid]
			v.sprite.visible = true
			v.name_label.visible = true
			v.hp_label.visible = true
			v.bar.visible = true
			var aff: String = _sim.affinity_text(str(e.get("id", "")))
			var nm_txt: String = str(e.get("name", ""))
			if aff != "":
				nm_txt = "%s %s" % [nm_txt, aff]
			v.name_label.text = nm_txt
			v.hp_label.text = "%d/%d" % [int(ceil(float(e.get("hp", 0.0)))), int(e.get("max_hp", 1))]
			v.bar.set_ratio(clampf(float(e.get("hp", 0.0)) / maxf(1.0, float(e.get("max_hp", 1.0))), 0.0, 1.0))
			var is_target: bool = int(e["uid"]) == int(_sim.target_uid)
			v.mark.visible = is_target
			v.bar.fill_color = Color.html("#ff6b6b") if is_target else Color.html("#c08a8a")
		else:
			if v.anim != "death" and v.anim != "dead":
				v.anim = "death"
				v.t = 0.0
				v.i = 0
				_set_frame(v.sprite, _frames(v.kind)["death"], 0)
			v.name_label.visible = false
			v.hp_label.visible = false
			v.bar.visible = false
			v.mark.visible = false

func _update_enemy_anim(v: EnemyView, delta: float) -> void:
	if v.uid == 0 or v.anim == "dead":
		return
	var fr: Dictionary = _frames(v.kind)
	var idle_frames: Array = fr.get("idle", [])
	var hit_frames: Array = fr.get("hit", [])
	var death_frames: Array = fr.get("death", [])
	v.t += delta
	if v.anim == "death":
		if v.t >= MOB_DEATH_FRAME:
			v.t -= MOB_DEATH_FRAME
			v.i += 1
			if v.i >= death_frames.size():
				v.anim = "dead"
				v.sprite.visible = false
				v.uid = 0
			else:
				_set_frame(v.sprite, death_frames, v.i)
	elif v.anim == "hit":
		if v.t >= MOB_HIT_FRAME:
			v.t -= MOB_HIT_FRAME
			v.i += 1
			if v.i >= hit_frames.size():
				v.anim = "idle"
				v.i = 0
			else:
				_set_frame(v.sprite, hit_frames, v.i)
	else:
		if v.t >= MOB_IDLE_FRAME:
			v.t -= MOB_IDLE_FRAME
			v.i = (v.i + 1) % max(1, idle_frames.size())
			_set_frame(v.sprite, idle_frames, v.i)

# ---------- 玩家动画 ----------

func _update_player_anim(delta: float) -> void:
	if _player_anim == "attack" and _attack_frames.size() > 0:
		_player_t += delta
		var step_t: float = ATTACK_ANIM_TIME / float(_attack_frames.size())
		if _player_t >= step_t:
			_player_t -= step_t
			_player_i += 1
			if _player_i >= _attack_frames.size():
				_player_anim = "idle"
				_player_i = 0
			if _player_anim == "attack":
				_set_frame(_player, _attack_frames, _player_i)
			else:
				_set_frame(_player, _idle_frames, _player_i)
	else:
		_player_anim = "idle"
		_player_t += delta
		if _player_t >= 0.1:
			_player_t -= 0.1
			_player_i = (_player_i + 1) % max(1, _idle_frames.size())
			_set_frame(_player, _idle_frames, _player_i)

func _set_frame(node: TextureRect, frames: Array, i: int) -> void:
	if frames.is_empty():
		return
	var t = frames[clampi(i, 0, frames.size() - 1)]
	if t != null:
		node.texture = t

# ---------- 飘字 / 提示 ----------

func _spawn_float(text: String, pos: Vector2, color: Color, big: bool) -> void:
	var l := _label(text, pos, 12 if big else 10, "#ffffff")
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.html("#36223e"))
	l.add_theme_constant_override("outline_size", 2)
	_float_root.add_child(l)
	_floats.append({"node": l, "age": 0.0, "y0": pos.y})

func _update_floats(delta: float) -> void:
	var keep: Array = []
	for f in _floats:
		var age: float = float(f["age"]) + delta
		f["age"] = age
		var n: Label = f["node"]
		if age >= 0.8:
			n.queue_free()
		else:
			n.position.y = float(f["y0"]) - 34.0 * (age / 0.8)
			n.modulate.a = 1.0 - smoothstep(0.4, 0.8, age)
			keep.append(f)
	_floats = keep

func _show_notice(text: String) -> void:
	_notice_label.text = text
	_notice_t = NOTICE_TIME

func _tick_notice(delta: float) -> void:
	if _notice_t > 0.0:
		_notice_t -= delta
		if _notice_t <= 0.0:
			_notice_label.text = ""

# ---------- 事件 ----------

func _on_player_hit(uid: int, dmg: int, crit: bool) -> void:
	_player_anim = "attack"
	_player_t = 0.0
	_player_i = 0
	_set_frame(_player, _attack_frames, 0)
	var v = _view_of(uid)
	var ex: float = ENEMY_X[0]
	if v != null:
		ex = float(ENEMY_X[clampi(v.index, 0, 2)])
		if v.anim != "death":
			v.anim = "hit"
			v.t = 0.0
			v.i = 0
			_set_frame(v.sprite, _frames(v.kind)["hit"], 0)
	var tx: float = ex + 48.0 + _rng.randf_range(-18.0, 18.0)
	if crit:
		_spawn_float("暴击 %d" % dmg, Vector2(tx - 18.0, ENEMY_Y - 10.0), Color.html("#ffcf48"), true)
	else:
		_spawn_float(str(dmg), Vector2(tx, ENEMY_Y - 10.0), Color.html("#fff2b0"), false)

func _on_enemy_hit_player(dmg: int) -> void:
	var fx: float = PLAYER_POS.x + 96.0 + _rng.randf_range(-14.0, 14.0)
	_spawn_float("-%d" % dmg, Vector2(fx, PLAYER_POS.y + 12.0), Color.html("#9fe5ff"), false)

func _on_enemy_died(uid: int, gold_gain: int, _xp_gain: int) -> void:
	var v = _view_of(uid)
	var ex: float = ENEMY_X[0]
	if v != null:
		ex = float(ENEMY_X[clampi(v.index, 0, 2)])
		v.anim = "death"
		v.t = 0.0
		v.i = 0
		_set_frame(v.sprite, _frames(v.kind)["death"], 0)
	_spawn_float("+%d 金币" % gold_gain, Vector2(ex + 22.0, ENEMY_Y - 28.0), Color.html("#ffe08a"), true)

func _on_player_died(new_stage: int) -> void:
	_spawn_float("倒下…", Vector2(PLAYER_POS.x + 62.0, PLAYER_POS.y + 20.0), Color.html("#ff8b72"), true)
	_show_notice("在第 %d 关复活（生命 58%%）" % new_stage)

func _on_stage_cleared(stage_n: int, first: bool) -> void:
	var nm := "第 %d 关" % stage_n
	var fg := 0
	var fx := 0
	if stage_n >= 1 and stage_n <= _sim.stages.size():
		var row: Dictionary = _sim.stages[stage_n - 1]
		nm = "「%s」" % str(row.get("name", nm))
		fg = int(row.get("firstGold", 0))
		fx = int(row.get("firstXp", 0))
	if first:
		_show_notice("首次通关%s：+%d 金币 / +%d 经验" % [nm, fg, fx])
	else:
		_show_notice("通关%s" % nm)

func _on_level_up(new_level: int) -> void:
	_show_notice("升级！Lv.%d（+3 属性点 / +1 天赋点）" % new_level)

func _on_potion_used(kind: String, restore: int, cost: int) -> void:
	var label_text: String = "+%d 生命" % restore if kind == "hp" else "+%d 魔力" % restore
	_spawn_float("%s（-%d 金）" % [label_text, cost], Vector2(PLAYER_POS.x + 30.0, PLAYER_POS.y + 40.0), Color.html("#8ef5b0"), false)

func _on_gear_dropped(g: Dictionary) -> void:
	var r: String = _sim.rarity(g)
	_show_notice("获得装备：%s（%s · 装等 %d）" % [str(g.get("name", "")), str(BattleSim.RARITY_NAMES.get(r, r)), int(g.get("ilvl", 1))])
	_spawn_float("获得 %s" % str(g.get("name", "")), Vector2(210, ENEMY_Y - 44.0), Color.html("#d63f7a"), true)

func _on_gear_auto_sold(g: Dictionary, price: int) -> void:
	_show_notice("包裹已满，自动出售 %s（+%d 金币）" % [str(g.get("name", "")), price])

func _on_gear_enhanced(g: Dictionary, _tier: String, success: bool, bonus: int) -> void:
	if success:
		_show_notice("强化成功：%s %s +%d" % [str(g.get("name", "")), str(BattleSim.ATTR_NAMES.get(str(g.get("main_stat", "")), "")), bonus])
	else:
		_show_notice("强化失败：%s 次数与卷轴已消耗" % str(g.get("name", "")))

func _on_scroll_dropped(stat: String, tier: String) -> void:
	var txt: String = "掉落 %s%s强化卷轴" % [str(BattleSim.ATTR_NAMES.get(stat, stat)), str(BattleSim.SCROLL_NAMES.get(tier, tier))]
	_show_notice(txt)
	_spawn_float(txt, Vector2(176, ENEMY_Y - 70.0), Color.html("#c68cff"), true)

## 第 4 周：火球术命中。飘字按 V0.12：弱 ×1.5 用亮黄、抗 ×0.5 用冰蓝、暴击用橙黄，并标出元素与弱/抗
func _on_skill_cast(skill_id: String, uid: int, dmg: int, crit: bool, element: String, elem_mult: float) -> void:
	_player_anim = "attack"
	_player_t = 0.0
	_player_i = 0
	_set_frame(_player, _attack_frames, 0)
	var v = _view_of(uid)
	var ex: float = ENEMY_X[0]
	if v != null:
		ex = float(ENEMY_X[clampi(v.index, 0, 2)])
		if v.anim != "death":
			v.anim = "hit"
			v.t = 0.0
			v.i = 0
			_set_frame(v.sprite, _frames(v.kind)["hit"], 0)
	var el_name: String = str(BattleSim.ELEMENTS.get(element, ""))
	var tag := ""
	if el_name != "":
		var weak: String = "弱" if elem_mult > 1.0 else ("抗" if elem_mult < 1.0 else "")
		tag = " " + weak + el_name
	var text: String = ("暴击 " if crit else "") + str(dmg) + tag
	var col := "#fff2b0"
	if elem_mult > 1.0:
		col = "#fff26e"
	elif elem_mult < 1.0:
		col = "#9ed3ff"
	elif crit:
		col = "#ffcf48"
	var tx: float = ex + 48.0 + _rng.randf_range(-18.0, 18.0)
	_spawn_float(text, Vector2(tx - 18.0, ENEMY_Y - 10.0), Color.html(col), true)
	var sk_name: String = str(BattleSim.SKILLS.get(skill_id, {}).get("name", skill_id))
	var cast_txt: String = sk_name if el_name == "" else "%s·%s" % [sk_name, el_name]
	_spawn_float(cast_txt, Vector2(PLAYER_POS.x + 84.0, PLAYER_POS.y + 24.0), Color.html("#fff38a"), true)

# ---------- 输入 ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			if _panel_open:
				return
			_sim.set_paused(not _sim.paused)
			_pause_overlay.visible = _sim.paused
		KEY_ESCAPE:
			if _panel_open:
				_close_panel()
		KEY_B:
			if _panel_open and _panel_tab == "gear":
				_close_panel()
			else:
				_open_panel("gear")
		KEY_C:
			if _panel_open and _panel_tab == "char":
				_close_panel()
			else:
				_open_panel("char")
		KEY_T:
			_sim.test_drop_once = true
			_show_notice("测试开关：下一只怪必掉一把更好的同类法杖")
			if _panel_open:
				_panel_message("测试开关：下一只怪必掉一把更好的同类法杖")
		KEY_M:
			if _panel_open and _panel_tab == "map":
				_close_panel()
			else:
				_open_panel("map")
		KEY_L:
			_sim.loop = not _sim.loop
			_show_notice("循环本关 开" if _sim.loop else "自动推进 开")
			if _panel_open and _panel_tab == "map":
				_rebuild_panel()
			_refresh()
		KEY_H:
			# 仅测试用：把生命压到 30%、魔力压到 20%，验证自动药水触发与扣费
			_sim.hp = float(_sim.stats["max_hp"]) * 0.30
			_sim.mp = float(_sim.stats["max_mp"]) * 0.20
			_show_notice("测试：生命 30% / 魔力 20%，等待药水触发")
		KEY_R:
			_sim.restart()
			_reset_views()

func _reset_views() -> void:
	for f in _floats:
		f["node"].queue_free()
	_floats = []
	_notice_t = 0.0
	_notice_label.text = ""
	_pause_overlay.visible = false
	_sel_gear_id = ""
	_bag_page = 0
	_map_sel = int(_sim.stage)
	if _panel_open:
		_panel_open = false
		_panel_root.visible = false
	_panel_msg.text = ""
	_player_anim = "idle"
	_player_i = 0
	_player_t = 0.0
	_set_frame(_player, _idle_frames, 0)
	for v in _views:
		v.uid = 0
		v.kind = "slime"
		v.anim = "idle"
		v.t = 0.0
		v.i = 0
		v.sprite.visible = false
		v.name_label.visible = false
		v.hp_label.visible = false
		v.bar.visible = false
		v.mark.visible = false
	_refresh()

# ---------- 第 3 周：装备背包 / 角色加点面板 ----------

func _build_panel() -> void:
	_panel_root = Control.new()
	_panel_root.position = Vector2.ZERO
	_panel_root.size = SCREEN
	_panel_root.visible = false
	_panel_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel_root)
	var bg := ColorRect.new()
	bg.color = Color.html("#f3e8d3")
	bg.position = Vector2.ZERO
	bg.size = SCREEN
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel_root.add_child(bg)
	_panel_root.add_child(_rect(Vector2.ZERO, Vector2(480, 46), "#312d48"))
	_panel_title = _label("", Vector2(14, 10), 14, "#ffda8a")
	_panel_root.add_child(_panel_title)
	_tab_map_btn = _make_button("地图", Vector2(188, 8), Vector2(80, 30), _on_tab_pressed.bind("map"), "#4a4266", "#fff1cf", 10)
	_tab_char_btn = _make_button("角色", Vector2(272, 8), Vector2(84, 30), _on_tab_pressed.bind("char"), "#4a4266", "#fff1cf", 10)
	_tab_gear_btn = _make_button("装备背包", Vector2(360, 8), Vector2(104, 30), _on_tab_pressed.bind("gear"), "#4a4266", "#fff1cf", 10)
	_panel_root.add_child(_tab_map_btn)
	_panel_root.add_child(_tab_char_btn)
	_panel_root.add_child(_tab_gear_btn)
	_panel_content = Control.new()
	_panel_content.position = Vector2(0, 50)
	_panel_content.size = Vector2(480, 770)
	_panel_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_root.add_child(_panel_content)
	_panel_msg = _label("", Vector2(14, 792), 9, "#d63f7a")
	_panel_msg.size = Vector2(452, 20)
	_panel_root.add_child(_panel_msg)
	_panel_root.add_child(_label("B 装备背包 · C 角色加点 · M 选关 · T 测试掉法杖 · Esc 关闭", Vector2(14, 822), 8, "#6b5b49"))

func _open_panel(tab: String) -> void:
	if not _panel_open:
		_prev_paused = _sim.paused
	_panel_open = true
	_panel_tab = tab
	if tab == "map":
		_map_sel = int(_sim.stage)
	if not _sim.paused:
		_sim.set_paused(true)
	_pause_overlay.visible = false
	_panel_root.visible = true
	_panel_msg.text = ""
	_rebuild_panel()

func _close_panel() -> void:
	_panel_open = false
	_panel_root.visible = false
	if not _prev_paused:
		_sim.set_paused(false)
	_pause_overlay.visible = _sim.paused
	_refresh()

func _clear_children(node: Node) -> void:
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()

func _style(bg: String, border: String = "#b49a78", border_w: int = 1, radius: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.html(bg)
	sb.border_color = Color.html(border)
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb

func _make_button(text: String, pos: Vector2, sz: Vector2, cb: Callable, bg: String = "#fff8e8", fg: String = "#312d48", font_size: int = 9, border: String = "#b49a78", border_w: int = 1) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color.html(fg))
	b.add_theme_color_override("font_hover_color", Color.html(fg))
	b.add_theme_color_override("font_pressed_color", Color.html(fg))
	b.add_theme_color_override("font_disabled_color", Color.html("#a89c8c"))
	b.add_theme_stylebox_override("normal", _style(bg, border, border_w))
	b.add_theme_stylebox_override("hover", _style("#" + Color.html(bg).lightened(0.10).to_html(false), "#d63f7a"))
	b.add_theme_stylebox_override("pressed", _style("#" + Color.html(bg).darkened(0.08).to_html(false), "#d63f7a"))
	b.add_theme_stylebox_override("disabled", _style("#e9e0d0", "#cfc3b0"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

func _panel_box(pos: Vector2, sz: Vector2, bg: String = "#fff8e8", border: String = "#d7c3a7") -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _style(bg, border))
	return p

func _panel_message(text: String) -> void:
	_panel_msg.text = text

func _on_tab_pressed(tab: String) -> void:
	_panel_tab = tab
	_panel_msg.text = ""
	_rebuild_panel()

func _rebuild_panel() -> void:
	if not _panel_open:
		return
	if _panel_tab == "map":
		_panel_title.text = "选择区域"
	elif _panel_tab == "char":
		_panel_title.text = "角色与加点"
	else:
		_panel_title.text = "装备与背包"
	_style_tab(_tab_map_btn, _panel_tab == "map")
	_style_tab(_tab_char_btn, _panel_tab == "char")
	_style_tab(_tab_gear_btn, _panel_tab == "gear")
	_clear_children(_panel_content)
	if _panel_tab == "gear":
		_build_gear_tab()
	elif _panel_tab == "char":
		_build_char_tab()
	else:
		_build_map_tab()

func _style_tab(btn: Button, active: bool) -> void:
	var bg: String = "#ffe08a" if active else "#4a4266"
	var fg: Color = Color.html("#312d48" if active else "#fff1cf")
	btn.add_theme_stylebox_override("normal", _style(bg, "#ffda8a"))
	btn.add_theme_stylebox_override("hover", _style("#ffe9a8" if active else "#5a5178", "#ffda8a"))
	btn.add_theme_stylebox_override("pressed", _style("#ffd76a" if active else "#3c3554", "#ffda8a"))
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)

# ---------- 装备与背包页 ----------

func _build_gear_tab() -> void:
	var c: Control = _panel_content
	c.add_child(_label("已穿戴 · 点击查看（%d/7）" % _sim.equipment.size(), Vector2(12, 4), 9, "#6b5b49"))
	for i in range(BattleSim.SLOT_ORDER.size()):
		var slot: String = str(BattleSim.SLOT_ORDER[i])
		var col: int = i % 4
		var row: int = 0 if i < 4 else 1
		var pos := Vector2(10 + col * 117, 22 + row * 46)
		var g = _sim.equipment.get(slot)
		if typeof(g) == TYPE_DICTIONARY:
			var gd: Dictionary = g
			var r: String = _sim.rarity(gd)
			var gid: String = str(gd.get("id", ""))
			var txt: String = "%s·%s" % [str(BattleSim.SLOT_NAMES.get(slot, slot)), str(gd.get("name", ""))]
			var selected: bool = gid == _sel_gear_id
			c.add_child(_make_button(txt, pos, Vector2(112, 42), _on_gear_cell_pressed.bind(gid), str(RARITY_BG.get(r, "#fff8e8")), str(RARITY_TXT.get(r, "#312d48")), 8, "#d63f7a" if selected else "#b49a78", 2 if selected else 1))
		else:
			var b := _make_button("%s·空" % str(BattleSim.SLOT_NAMES.get(slot, slot)), pos, Vector2(112, 42), Callable(), "#e9e0d0", "#a89c8c", 8)
			b.disabled = true
			c.add_child(b)
	var total: int = _sim.bag.size()
	var pages: int = maxi(1, int(ceil(float(total) / float(BattleSim.BAG_PAGE_SIZE))))
	_bag_page = clampi(_bag_page, 0, pages - 1)
	c.add_child(_label("包裹 %d/%d · 第 %d/%d 页" % [total, BattleSim.BAG_CAPACITY, _bag_page + 1, pages], Vector2(12, 118), 9, "#6b5b49"))
	var prev_btn := _make_button("上一页", Vector2(324, 112), Vector2(64, 28), _on_bag_page.bind(-1), "#fff8e8", "#312d48", 8)
	prev_btn.disabled = _bag_page <= 0
	c.add_child(prev_btn)
	var next_btn := _make_button("下一页", Vector2(396, 112), Vector2(64, 28), _on_bag_page.bind(1), "#fff8e8", "#312d48", 8)
	next_btn.disabled = _bag_page + 1 >= pages
	c.add_child(next_btn)
	var start: int = _bag_page * BattleSim.BAG_PAGE_SIZE
	for i in range(BattleSim.BAG_PAGE_SIZE):
		var col: int = i % 5
		var row: int = int(i / 5.0)
		var pos := Vector2(10 + col * 92, 148 + row * 72)
		var idx: int = start + i
		if idx < total:
			var g: Dictionary = _sim.bag[idx]
			var r: String = _sim.rarity(g)
			var gid: String = str(g.get("id", ""))
			var txt := "Lv%d %s" % [int(g.get("ilvl", 1)), str(g.get("name", ""))]
			var selected: bool = gid == _sel_gear_id
			c.add_child(_make_button(txt, pos, Vector2(88, 66), _on_gear_cell_pressed.bind(gid), str(RARITY_BG.get(r, "#fff8e8")), str(RARITY_TXT.get(r, "#312d48")), 8, "#d63f7a" if selected else "#b49a78", 2 if selected else 1))
		else:
			var empty_btn := _make_button("空", pos, Vector2(88, 66), Callable(), "#e9e0d0", "#a89c8c", 8)
			empty_btn.disabled = true
			c.add_child(empty_btn)
	c.add_child(_panel_box(Vector2(10, 438), Vector2(460, 208)))
	_build_gear_detail(c)
	c.add_child(_label("不自动换装。强化只作用于选中那件（失败也消耗次数与卷轴）；包裹满 40 件时新掉落自动出售。", Vector2(12, 654), 8, "#6b5b49"))

func _build_gear_detail(c: Control) -> void:
	var g: Dictionary = _find_gear(_sel_gear_id)
	if g.is_empty():
		c.add_child(_label("点选一件装备，查看属性与操作；强化在下方选卷轴", Vector2(22, 520), 9, "#8a7c6a"))
		return
	var slot: String = str(g.get("slot", ""))
	var r: String = _sim.rarity(g)
	var equipped: bool = _equipped_slot_of(_sel_gear_id) != ""
	var gid: String = str(g.get("id", ""))
	var ms: String = str(g.get("main_stat", "str"))
	var ss: String = str(g.get("sub_stat", "luk"))
	c.add_child(_label("%s · %s · 装等 %d" % [str(g.get("name", "")), str(BattleSim.RARITY_NAMES.get(r, r)), int(g.get("ilvl", 1))], Vector2(22, 444), 11, str(RARITY_TXT.get(r, "#312d48"))))
	c.add_child(_label("%s +%d · %s +%d · 攻%d 防%d · HP+%d MP+%d" % [str(BattleSim.ATTR_NAMES.get(ms, ms)), int(g.get("main", 0)), str(BattleSim.ATTR_NAMES.get(ss, ss)), int(g.get("sub", 0)), int(g.get("atk", 0)), int(g.get("def", 0)), int(g.get("hp", 0)), int(g.get("mp", 0))], Vector2(22, 464), 9, "#443644"))
	var line2: String = "强化 %d/%d · %s" % [int(g.get("enhance_used", 0)), int(g.get("max_enhance", 0)), str(BattleSim.SLOT_NAMES.get(slot, slot))]
	if slot == "weapon":
		var wt: String = str(g.get("weapon_type", "staff"))
		var wcfg: Dictionary = _sim.weapons_cfg.get(wt, {})
		var wstat: String = str(wcfg.get("stat", "int"))
		line2 = "强化 %d/%d · %s · %s加成 %.2f秒/击" % [int(g.get("enhance_used", 0)), int(g.get("max_enhance", 0)), str(wcfg.get("name", wt)), str(BattleSim.ATTR_NAMES.get(wstat, wstat)), float(wcfg.get("speed", 1.0))]
	c.add_child(_label(line2, Vector2(22, 482), 9, "#443644"))
	var fee: int = _sim.enhance_fee(g)
	c.add_child(_label("强化主属性 %s +%d → 选卷轴：+2(必成) / +4(60%%) / +20(10%%) · 本次费用 %dG" % [str(BattleSim.ATTR_NAMES.get(ms, ms)), int(g.get("main", 0)), fee], Vector2(22, 502), 8, "#443644"))
	for i in range(BattleSim.SCROLL_TIERS.size()):
		var tier: String = str(BattleSim.SCROLL_TIERS[i])
		var stock: int = _sim.scroll_count(tier, ms)
		var bonus: int = int(BattleSim.SCROLL_BONUS[tier])
		var chance: float = float(BattleSim.SCROLL_CHANCE[tier])
		var txt: String = "%s卷×%d %s+%d" % [str(BattleSim.SCROLL_NAMES[tier]), stock, ("必成" if chance >= 1.0 else "%.0f%%" % (chance * 100.0)), bonus]
		var reason: String = _sim.enhance_block_reason(g, tier)
		var btn := _make_button(txt, Vector2(20 + i * 148, 522), Vector2(142, 36), _on_enhance_pressed.bind(gid, tier), "#ffe08a" if reason == "" else "#e9e0d0", "#312d48" if reason == "" else "#a89c8c", 9, "#d63f7a" if reason == "" else "#cfc3b0")
		btn.disabled = reason != ""
		c.add_child(btn)
		if reason != "":
			c.add_child(_label(reason, Vector2(20 + i * 148, 560), 8, "#d63f7a"))
	if equipped:
		c.add_child(_label("已穿戴 · 强化成功会立刻提升面板属性（生命/魔力按上限提高，当前值不变）", Vector2(22, 586), 8, "#3a8a5c"))
		return
	var old = _sim.equipment.get(slot)
	var cy: float = 578.0
	if typeof(old) == TYPE_DICTIONARY:
		var od: Dictionary = old
		c.add_child(_label("当前穿戴：%s · %s +%d · 攻%d 防%d" % [str(od.get("name", "")), str(BattleSim.ATTR_NAMES.get(str(od.get("main_stat", "str")), "")), int(od.get("main", 0)), int(od.get("atk", 0)), int(od.get("def", 0))], Vector2(22, cy), 8, "#6b5b49"))
		cy += 20.0
	c.add_child(_make_button("穿戴", Vector2(22, cy + 4.0), Vector2(120, 38), _on_equip_pressed.bind(gid), "#ffe08a", "#312d48", 10))
	c.add_child(_make_button("出售 %dG" % _sim.sell_price(g), Vector2(154, cy + 4.0), Vector2(120, 38), _on_sell_pressed.bind(gid), "#fff8e8", "#d63f7a", 10))

func _find_gear(id: String) -> Dictionary:
	if id == "":
		return {}
	for slot in BattleSim.SLOT_ORDER:
		var g = _sim.equipment.get(slot)
		if typeof(g) == TYPE_DICTIONARY and str(g.get("id", "")) == id:
			var gd: Dictionary = g
			return gd
	for item in _sim.bag:
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == id:
			var bd: Dictionary = item
			return bd
	return {}

func _equipped_slot_of(id: String) -> String:
	if id == "":
		return ""
	for slot in BattleSim.SLOT_ORDER:
		var g = _sim.equipment.get(slot)
		if typeof(g) == TYPE_DICTIONARY and str(g.get("id", "")) == id:
			return str(slot)
	return ""

func _on_gear_cell_pressed(id: String) -> void:
	_sel_gear_id = id
	_panel_msg.text = ""
	_rebuild_panel()

func _on_bag_page(delta: int) -> void:
	_bag_page += delta
	_rebuild_panel()

func _on_equip_pressed(id: String) -> void:
	var g: Dictionary = _find_gear(id)
	var gname: String = str(g.get("name", "装备"))
	if _sim.equip(id):
		_sel_gear_id = id
		_panel_message("已穿戴 %s；属性只重算一次，生命/魔力按上限比例换算" % gname)
		_rebuild_panel()

func _on_sell_pressed(id: String) -> void:
	var g: Dictionary = _find_gear(id)
	var gname: String = str(g.get("name", "装备"))
	var price: int = _sim.sell_bag_item(id)
	if price > 0:
		if _sel_gear_id == id:
			_sel_gear_id = ""
		_panel_message("出售 %s，获得 %d 金币" % [gname, price])
		_rebuild_panel()

## 强化：资源不足直接返回且不扣任何东西；成功/失败都消耗次数与卷轴
func _on_enhance_pressed(id: String, tier: String) -> void:
	var res: Dictionary = _sim.enhance(id, tier)
	if not bool(res.get("ok", false)):
		_panel_message("未强化：%s（金币与卷轴都没扣）" % str(res.get("reason", "无法强化")))
		return
	var g: Dictionary = _find_gear(id)
	var gname: String = str(g.get("name", "装备"))
	var ms: String = str(g.get("main_stat", "str"))
	var atr: String = str(BattleSim.ATTR_NAMES.get(ms, ms))
	if bool(res.get("success", false)):
		_panel_message("强化成功！%s %s +%d（- %dG，剩 %s卷×%d）" % [gname, atr, int(res.get("bonus", 0)), int(res.get("cost", 0)), str(BattleSim.SCROLL_NAMES.get(tier, tier)), _sim.scroll_count(tier, ms)])
	else:
		_panel_message("强化失败：%s 次数与卷轴已消耗（- %dG，剩 %s卷×%d，次数 %d/%d）" % [gname, int(res.get("cost", 0)), str(BattleSim.SCROLL_NAMES.get(tier, tier)), _sim.scroll_count(tier, ms), int(g.get("enhance_used", 0)), int(g.get("max_enhance", 0))])
	_rebuild_panel()

# ---------- 角色与加点页 ----------

func _alloc_total() -> int:
	var n := 0
	for k in BattleSim.ATTR_KEYS:
		n += int(_sim.alloc.get(k, 0))
	return n

func _build_char_tab() -> void:
	var c: Control = _panel_content
	var st: Dictionary = _sim.stats
	var wtype: String = str(st.get("weapon_type", "staff"))
	var wcfg: Dictionary = _sim.weapons_cfg.get(wtype, {})
	var wstat: String = str(wcfg.get("stat", "int"))
	c.add_child(_label("冒险者 Lv.%d · 属性点 %d · 天赋点 %d · 金币 %d" % [int(_sim.level), int(_sim.attr_points), int(_sim.skill_points), int(_sim.gold)], Vector2(12, 6), 10, "#312d48"))
	c.add_child(_panel_box(Vector2(10, 28), Vector2(460, 88)))
	c.add_child(_label("攻击 %.1f · 攻速 %.2fs/击 · 暴击 %.1f%%（×%.2f）" % [float(st["attack"]), float(st["attack_interval"]), float(st["crit_rate"]) * 100.0, float(st["crit_dmg"])], Vector2(22, 38), 9, "#443644"))
	c.add_child(_label("法术强度 %.1f · 物理防御 %.1f · 魔法防御 %.1f" % [float(st["spell_power"]), float(st["defense"]), float(st["magic_defense"])], Vector2(22, 60), 9, "#443644"))
	c.add_child(_label("生命上限 %d · 魔力上限 %d · 武器：%s（%s加成）" % [int(st["max_hp"]), int(st["max_mp"]), str(wcfg.get("name", wtype)), str(BattleSim.ATTR_NAMES.get(wstat, wstat))], Vector2(22, 82), 9, "#443644"))
	c.add_child(_label("自由属性（已加点数 %d，可返还 %d）" % [_alloc_total(), _sim.refundable_points()], Vector2(12, 126), 10, "#312d48"))
	var refund_btn := _make_button("免费重置", Vector2(346, 120), Vector2(114, 34), _on_refund_pressed, "#ffe08a", "#312d48", 10)
	refund_btn.disabled = _sim.refundable_points() <= 0
	c.add_child(refund_btn)
	for i in range(BattleSim.ATTR_KEYS.size()):
		var key: String = str(BattleSim.ATTR_KEYS[i])
		var y: float = 162.0 + float(i) * 74.0
		c.add_child(_panel_box(Vector2(10, y), Vector2(460, 66)))
		var total: int = int(st["attr"].get(key, 0))
		var tag: String = "（武器加成）" if key == wstat else ""
		c.add_child(_label("%s  %d  %s   加点 +%d" % [str(BattleSim.ATTR_NAMES.get(key, key)), total, tag, int(_sim.alloc.get(key, 0))], Vector2(22, y + 8), 10, "#312d48"))
		c.add_child(_label(str(ATTR_HINTS.get(key, "")), Vector2(22, y + 32), 8, "#6b5b49"))
		var add_btn := _make_button("+1", Vector2(394, y + 15), Vector2(64, 36), _on_alloc_pressed.bind(key), "#ffe08a", "#312d48", 11)
		add_btn.disabled = _sim.attr_points <= 0
		c.add_child(add_btn)
	c.add_child(_label("加点时 +5 生命 / +3 魔力（上限封顶）；重置返还的点再次分配不会重复回复。", Vector2(12, 466), 8, "#6b5b49"))
	c.add_child(_panel_box(Vector2(10, 486), Vector2(460, 122)))
	c.add_child(_label("主动技能 · 剩余天赋点 %d" % int(_sim.skill_points), Vector2(22, 494), 10, "#312d48"))
	var fb: Dictionary = BattleSim.SKILLS.get("fireball", {})
	var learned: bool = int(_sim.skill_levels.get("fireball", 0)) > 0
	c.add_child(_label("火球术：火属性单体 · 法术强度×%.1f · %.0f 秒冷却 · 耗蓝 %d" % [float(fb.get("mult", 1.8)), float(fb.get("cd", 3.0)), int(fb.get("mp", 12))], Vector2(22, 516), 9, "#443644"))
	c.add_child(_label("打史莱姆 ×1.5（弱火）· 打蘑菇哥布林 ×0.5（抗火）；按法术强度计算，可暴击。", Vector2(22, 534), 8, "#6b5b49"))
	if learned:
		c.add_child(_label("已学会 · 冷却结束自动对当前目标施放", Vector2(22, 570), 9, "#3a8a5c"))
	else:
		var learn_btn := _make_button("学习（1 天赋点）", Vector2(22, 558), Vector2(160, 36), _on_learn_skill_pressed.bind("fireball"), "#ffe08a", "#312d48", 10)
		learn_btn.disabled = int(_sim.skill_points) < 1
		c.add_child(learn_btn)
		c.add_child(_label("花 1 点天赋点学会；不学也能正常游玩。", Vector2(192, 570), 8, "#6b5b49"))

func _on_alloc_pressed(key: String) -> void:
	if _sim.allocate(key):
		_panel_message("%s +1（剩余属性点 %d）" % [str(BattleSim.ATTR_NAMES.get(key, key)), int(_sim.attr_points)])
		_rebuild_panel()

func _on_refund_pressed() -> void:
	var n: int = _sim.refund_points()
	if n > 0:
		_panel_message("已免费返还 %d 点属性（装备与天赋不变）" % n)
	else:
		_panel_message("没有可返还的属性点")
	_rebuild_panel()

func _on_learn_skill_pressed(id: String) -> void:
	if _sim.learn_skill(id):
		_panel_message("已学会火球术（消耗 1 天赋点，剩余 %d；冷却好了自动施放）" % int(_sim.skill_points))
	else:
		_panel_message("学习失败：天赋点不足，或已经学会")
	_rebuild_panel()

# ---------- 第 4 周：选关面板 ----------

func _build_map_tab() -> void:
	var c: Control = _panel_content
	_map_sel = clampi(_map_sel, 1, BattleSim.MAX_STAGE)
	c.add_child(_label("征服 %d / %d ｜ 当前：第 %d 关 %s" % [int(_sim.wins.size()), BattleSim.MAX_STAGE, int(_sim.stage), _sim.stage_name()], Vector2(12, 6), 9, "#312d48"))
	for i in range(BattleSim.MAX_STAGE):
		var n: int = i + 1
		var row: Dictionary = _sim.stages[i] if i < _sim.stages.size() else {}
		var is_boss: bool = _sim.stage_is_boss(n)
		var mark := ""
		if _sim.wins.has(n):
			mark = " ✓"
		elif is_boss:
			mark = " 王"
		var nm: String = str(row.get("name", "第 %d 关" % n))
		var col: int = i % 2
		var r: int = int(i / 2.0)
		var pos := Vector2(10 + col * 232, 28 + r * 50)
		var picked: bool = n == _map_sel
		var bg: String = "#ffe08a" if picked else "#fff8e8"
		var fg: String = "#312d48" if picked else "#5c5044"
		c.add_child(_make_button("%02d %s%s" % [n, nm, mark], pos, Vector2(222, 46), _on_map_stage_pressed.bind(n), bg, fg, 10, "#d63f7a" if picked else "#b49a78", 2 if picked else 1))
	var box_y: float = 286.0
	c.add_child(_panel_box(Vector2(10, box_y), Vector2(460, 338)))
	var sr: Dictionary = _sim.stages[_map_sel - 1] if _map_sel <= _sim.stages.size() else {}
	var sname: String = str(sr.get("name", "?"))
	var head: String = "第 %d 关 · %s" % [_map_sel, sname]
	if _sim.stage_is_boss(_map_sel):
		head += " · BOSS"
	else:
		head += " · 击败 %d 只" % int(sr.get("count", 12))
	c.add_child(_label(head, Vector2(22, box_y + 10.0), 12, "#312d48"))
	var lv: Array = sr.get("level", [1, 2])
	c.add_child(_label("装备等级 %d – %d ｜ 每次击败 +%dG · +%d 经验" % [int(lv[0]), int(lv[1]), int(sr.get("gold", 0)), int(sr.get("xp", 0))], Vector2(22, box_y + 36.0), 9, "#443644"))
	var cleared_n: bool = _sim.wins.has(_map_sel)
	c.add_child(_label("首通奖励：+%d 金币 / +%d 经验（%s）" % [int(sr.get("firstGold", 0)), int(sr.get("firstXp", 0)), "已领取" if cleared_n else "未领取"], Vector2(22, box_y + 54.0), 9, "#443644"))
	var rate_note: String = " ｜ 已通关再挑战按 25% 计" if cleared_n else ""
	c.add_child(_label("装备掉率 %.1f%% · 卷轴基础掉率 %.0f%%%s" % [float(sr.get("gear", 0.0)) * 100.0, float(sr.get("scroll", 0.0)) * 100.0, rate_note], Vector2(22, box_y + 72.0), 9, "#443644"))
	var fy: float = box_y + 96.0
	for id in _sim.stage_foes(_map_sel):
		var aff: String = _sim.affinity_text(str(id))
		var grow_txt: String = "%s　%s" % [_sim.monster_name(str(id)), aff] if aff != "" else _sim.monster_name(str(id))
		c.add_child(_label(grow_txt, Vector2(22, fy), 9, "#443644"))
		fy += 20.0
	c.add_child(_label("弱点伤害 ×1.5，抗性伤害 ×0.5；其他属性与物理伤害不受影响。", Vector2(22, maxf(fy + 4.0, box_y + 184.0)), 8, "#6b5b49"))
	c.add_child(_make_button("循环本关：%s" % ("开" if _sim.loop else "关"), Vector2(22, box_y + 214.0), Vector2(200, 40), _on_map_loop_pressed, "#ffe08a" if _sim.loop else "#fff8e8", "#312d48", 10))
	var go_txt: String = "重新挑战" if _map_sel == int(_sim.stage) else "前往 第 %d 关" % _map_sel
	c.add_child(_make_button(go_txt, Vector2(236, box_y + 214.0), Vector2(224, 40), _on_map_travel_pressed, "#ffb7d0", "#5a1030", 11))
	c.add_child(_label("出发回满生命与魔力并清空本关击杀数；自动推进通关回复 35% 生命/魔力。", Vector2(22, box_y + 266.0), 8, "#6b5b49"))
	c.add_child(_label("循环本关：通关后留在本关继续刷，不再推进下一关（首通奖励只领一次）。", Vector2(22, box_y + 284.0), 8, "#6b5b49"))
	c.add_child(_label("已通关关卡卷轴基础掉率降为 25%，但“主属性卷不足 6 张时 12 杀保底”不受影响。", Vector2(22, box_y + 302.0), 8, "#6b5b49"))

func _on_map_stage_pressed(n: int) -> void:
	_map_sel = n
	_panel_message("")
	_rebuild_panel()

func _on_map_loop_pressed() -> void:
	_sim.loop = not _sim.loop
	_panel_message("循环本关：%s" % ("开（通关后留在本关继续刷）" if _sim.loop else "关（通关后自动推进下一关）"))
	_rebuild_panel()

func _on_map_travel_pressed() -> void:
	var n: int = _map_sel
	if not _sim.travel(n):
		_panel_message("无法前往第 %d 关" % n)
		return
	var nm: String = _sim.stage_name()
	_reset_views()
	_show_notice("进入第 %d 关「%s」：生命/魔力已回满，本关重新计数" % [n, nm])

# ---------- 工具 ----------

func _load_textures() -> void:
	for i in range(0, 40):
		_idle_frames.append(_tex(FRAME_DIR + "f_%03d.png" % i))
	for i in range(51, 62):
		_attack_frames.append(_tex(FRAME_DIR + "f_%03d.png" % i))
	for kind in MOB_KINDS:
		var base: String = MOB_DIR + kind + "/mob_" + kind + "_"
		var fr: Dictionary = {"idle": [], "hit": [], "death": []}
		for i in range(1, 7):
			fr["idle"].append(_tex(base + "idle_%02d.png" % i))
		for i in range(1, 3):
			fr["hit"].append(_tex(base + "hit_%02d.png" % i))
		for i in range(1, 5):
			fr["death"].append(_tex(base + "death_%02d.png" % i))
		_mob_frames[kind] = fr

func _tex(path: String):
	if ResourceLoader.exists(path):
		return load(path)
	return null

func _make_font() -> Font:
	var dir := DirAccess.open("res://assets/fonts")
	if dir != null:
		for f in dir.get_files():
			var ext := f.get_extension().to_lower()
			if ext == "ttf" or ext == "otf":
				var ff = load("res://assets/fonts/" + f)
				if ff is FontFile:
					ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
					ff.hinting = TextServer.HINTING_NONE
					return ff
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei", "sans-serif"])
	sf.allow_system_fallback = true
	return sf

func _label(text: String, pos: Vector2, size: int, color: String) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.html(color))
	return l

func _rect(pos: Vector2, size: Vector2, color: String) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = Color.html(color)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
