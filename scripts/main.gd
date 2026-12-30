extends Control
## 《星辉冒险》第 2 周原型：村外草坡（单/双怪、反击、药水、升级、通关、首通、最小存档）
## 战斗规则在 scripts/core/battle_sim.gd；本脚本只负责显示、动画与按键。

const SCREEN := Vector2(480, 854)
const BattleSim = preload("res://scripts/core/battle_sim.gd")
const Bar = preload("res://scripts/ui/mini_bar.gd")
const FRAME_DIR := "res://assets/char/moonrabbit/frames/"
const SLIME_DIR := "res://assets/mobs/slime/"
const PLAYER_POS := Vector2(24, 280)
const GROUND_Y := 470.0
const ENEMY_Y := 374.0
const ENEMY_X := [336.0, 232.0, 140.0]
const ATTACK_ANIM_TIME := 0.86
const SLIME_HIT_FRAME := 0.1
const SLIME_DEATH_FRAME := 0.09
const NOTICE_TIME := 2.6

class EnemyView:
	var index := 0
	var sprite: TextureRect
	var name_label: Label
	var bar
	var mark: Label
	var uid := 0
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
var _slime_idle: Array = []
var _slime_hit: Array = []
var _slime_death: Array = []
var _player_anim := "idle"
var _player_t := 0.0
var _player_i := 0
var _floats: Array = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	_font = _make_font()
	_load_textures()
	_build_ui()

	_sim = BattleSim.new()
	_sim.name = "BattleSim"
	_sim.player_hit.connect(_on_player_hit)
	_sim.enemy_hit_player.connect(_on_enemy_hit_player)
	_sim.enemy_died.connect(_on_enemy_died)
	_sim.player_died.connect(_on_player_died)
	_sim.stage_cleared.connect(_on_stage_cleared)
	_sim.level_up.connect(_on_level_up)
	_sim.potion_used.connect(_on_potion_used)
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
	add_child(_label("空格 暂停/继续 · R 重新开始 · L 循环/推进 · H 测试药水", Vector2(24, 814), 9, "#6b5b49"))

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
	v.name_label = _label("", Vector2(x, ENEMY_Y - 36.0), 9, "#6b5b49")
	v.name_label.visible = false
	add_child(v.name_label)
	v.bar = Bar.new()
	v.bar.position = Vector2(x, ENEMY_Y - 20.0)
	v.bar.size = Vector2(96, 10)
	v.bar.fill_color = Color.html("#ff6b6b")
	v.bar.visible = false
	add_child(v.bar)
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
	_combat_label.text = "击杀 %d · 金币 %d · 倒下 %d" % [int(_sim.total_kills), int(_sim.gold), int(_sim.deaths)]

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
				free.uid = uid
				free.anim = "idle"
				free.t = 0.0
				free.i = 0
				free.sprite.visible = true
				_set_frame(free.sprite, _slime_idle, 0)
	for v in _views:
		if v.uid == 0:
			v.sprite.visible = false
			v.name_label.visible = false
			v.bar.visible = false
			v.mark.visible = false
			continue
		if active.has(v.uid):
			var e: Dictionary = active[v.uid]
			v.sprite.visible = true
			v.name_label.visible = true
			v.bar.visible = true
			v.name_label.text = "%s %d/%d" % [str(e.get("name", "")), int(ceil(float(e.get("hp", 0.0)))), int(e.get("max_hp", 1))]
			v.bar.set_ratio(clampf(float(e.get("hp", 0.0)) / maxf(1.0, float(e.get("max_hp", 1.0))), 0.0, 1.0))
			var is_target: bool = int(e["uid"]) == int(_sim.target_uid)
			v.mark.visible = is_target
			v.bar.fill_color = Color.html("#ff6b6b") if is_target else Color.html("#c08a8a")
		else:
			if v.anim != "death" and v.anim != "dead":
				v.anim = "death"
				v.t = 0.0
				v.i = 0
				_set_frame(v.sprite, _slime_death, 0)
			v.name_label.visible = false
			v.bar.visible = false
			v.mark.visible = false

func _update_enemy_anim(v: EnemyView, delta: float) -> void:
	if v.uid == 0 or v.anim == "dead":
		return
	v.t += delta
	if v.anim == "death":
		if v.t >= SLIME_DEATH_FRAME:
			v.t -= SLIME_DEATH_FRAME
			v.i += 1
			if v.i >= _slime_death.size():
				v.anim = "dead"
				v.sprite.visible = false
				v.uid = 0
			else:
				_set_frame(v.sprite, _slime_death, v.i)
	elif v.anim == "hit":
		if v.t >= SLIME_HIT_FRAME:
			v.t -= SLIME_HIT_FRAME
			v.i += 1
			if v.i >= _slime_hit.size():
				v.anim = "idle"
				v.i = 0
			else:
				_set_frame(v.sprite, _slime_hit, v.i)
	else:
		if v.t >= 1.0 / 6.0:
			v.t -= 1.0 / 6.0
			v.i = (v.i + 1) % max(1, _slime_idle.size())
			_set_frame(v.sprite, _slime_idle, v.i)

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
			_set_frame(v.sprite, _slime_hit, 0)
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
		_set_frame(v.sprite, _slime_death, 0)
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

# ---------- 输入 ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			_sim.set_paused(not _sim.paused)
			_pause_overlay.visible = _sim.paused
		KEY_L:
			_sim.loop = not _sim.loop
			_show_notice("循环本关 开" if _sim.loop else "自动推进 开")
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
	_player_anim = "idle"
	_player_i = 0
	_player_t = 0.0
	_set_frame(_player, _idle_frames, 0)
	for v in _views:
		v.uid = 0
		v.anim = "idle"
		v.t = 0.0
		v.i = 0
		v.sprite.visible = false
		v.name_label.visible = false
		v.bar.visible = false
		v.mark.visible = false
	_refresh()

# ---------- 工具 ----------

func _load_textures() -> void:
	for i in range(0, 40):
		_idle_frames.append(_tex(FRAME_DIR + "f_%03d.png" % i))
	for i in range(51, 62):
		_attack_frames.append(_tex(FRAME_DIR + "f_%03d.png" % i))
	for i in range(1, 7):
		_slime_idle.append(_tex(SLIME_DIR + "mob_slime_idle_%02d.png" % i))
	for i in range(1, 3):
		_slime_hit.append(_tex(SLIME_DIR + "mob_slime_hit_%02d.png" % i))
	for i in range(1, 5):
		_slime_death.append(_tex(SLIME_DIR + "mob_slime_death_%02d.png" % i))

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
