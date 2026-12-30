extends Control
## 《星辉冒险》第 1 周原型：村外草坡 · 自动攻击史莱姆
## 战斗规则在 scripts/core/battle_sim.gd；本脚本只负责显示、动画与按键。

const SCREEN := Vector2(480, 854)
const BattleSim = preload("res://scripts/core/battle_sim.gd")
const Bar = preload("res://scripts/ui/mini_bar.gd")
const FRAME_DIR := "res://assets/char/moonrabbit/frames/"
const SLIME_DIR := "res://assets/mobs/slime/"
const PLAYER_POS := Vector2(24, 280)
const SLIME_POS := Vector2(336, 374)
const GROUND_Y := 470.0
const ATTACK_ANIM_TIME := 0.86
const SLIME_HIT_FRAME := 0.1
const SLIME_DEATH_FRAME := 0.09

var _sim
var _font: Font
var _player: TextureRect
var _slime: TextureRect
var _enemy_bar
var _enemy_name: Label
var _hp_bar
var _mp_bar
var _hp_label: Label
var _mp_label: Label
var _stat_label: Label
var _stat2_label: Label
var _combat_label: Label
var _gold_label: Label
var _float_root: Control
var _pause_overlay: Control

var _idle_frames: Array = []
var _attack_frames: Array = []
var _slime_idle: Array = []
var _slime_hit: Array = []
var _slime_death: Array = []
var _player_anim := "idle"
var _player_t := 0.0
var _player_i := 0
var _slime_anim := "idle"
var _slime_t := 0.0
var _slime_i := 0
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
	_sim.enemy_spawned.connect(_on_enemy_spawned)
	_sim.player_died.connect(_on_player_died)
	add_child(_sim)
	_refresh()

# ---------- 界面 ----------

func _build_ui() -> void:
	var bg := _rect(Vector2.ZERO, SCREEN, "#f3e8d3")
	add_child(bg)

	var header := _rect(Vector2.ZERO, Vector2(480, 56), "#312d48")
	add_child(header)
	add_child(_label("星辉冒险 · 村外草坡", Vector2(14, 7), 14, "#ffda8a"))
	add_child(_label("第 1 周原型 · 自动攻击史莱姆", Vector2(14, 30), 9, "#fff1cf"))
	_gold_label = _label("金币 156", Vector2(300, 14), 14, "#ffe08a")
	_gold_label.size = Vector2(166, 24)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_gold_label)

	add_child(_rect(Vector2(24, GROUND_Y), Vector2(432, 2), "#d9c6a6"))

	_player = TextureRect.new()
	_player.position = PLAYER_POS
	_player.size = Vector2(192, 192)
	_player.stretch_mode = TextureRect.STRETCH_SCALE
	_player.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_player)

	_slime = TextureRect.new()
	_slime.position = SLIME_POS
	_slime.size = Vector2(96, 96)
	_slime.stretch_mode = TextureRect.STRETCH_SCALE
	_slime.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_slime.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slime)

	_enemy_name = _label("野生史莱姆", Vector2(336, 320), 9, "#6b5b49")
	add_child(_enemy_name)
	_enemy_bar = Bar.new()
	_enemy_bar.position = Vector2(336, 340)
	_enemy_bar.size = Vector2(120, 12)
	_enemy_bar.fill_color = Color.html("#ff8b5e")
	add_child(_enemy_bar)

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
	_combat_label = _label("", Vector2(24, 652), 11, "#312d48")
	add_child(_combat_label)
	add_child(_label("空格 暂停 / 继续 · R 重新开始", Vector2(24, 814), 9, "#6b5b49"))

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

# ---------- 每帧 ----------

func _process(delta: float) -> void:
	_refresh()
	_update_floats(delta)
	if _sim == null or _sim.paused:
		return
	_update_player_anim(delta)
	_update_slime_anim(delta)

func _refresh() -> void:
	if _sim == null:
		return
	var st: Dictionary = _sim.stats
	_gold_label.text = "金币 %d" % int(_sim.gold)
	_enemy_bar.set_ratio(_sim.enemy_hp_ratio())
	if _sim.enemy.is_empty():
		_enemy_name.text = "史莱姆 · 待刷新"
	else:
		_enemy_name.text = "%s %d/%d" % [str(_sim.enemy["name"]), int(ceil(float(_sim.enemy["hp"]))), int(_sim.enemy["max_hp"])]
	_hp_bar.set_ratio(_sim.hp_ratio())
	_mp_bar.set_ratio(_sim.mp_ratio())
	_hp_label.text = "生命 %d / %d" % [int(ceil(_sim.hp)), int(st["max_hp"])]
	_mp_label.text = "魔力 %d / %d" % [int(_sim.mp), int(st["max_mp"])]
	_stat_label.text = "攻击 %.1f · 攻速 %.2fs · 暴击 %.1f%%（×%.2f）" % [float(st["attack"]), float(st["attack_interval"]), float(st["crit_rate"]) * 100.0, float(st["crit_dmg"])]
	_stat2_label.text = "防御 %.0f · 魔防 %.0f · 生命上限 %d · 魔力上限 %d" % [float(st["defense"]), float(st["magic_defense"]), int(st["max_hp"]), int(st["max_mp"])]
	_combat_label.text = "击杀 %d · 金币 %d · 经验 %d" % [int(_sim.kills), int(_sim.gold), int(_sim.xp)]

# ---------- 动画 ----------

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

func _update_slime_anim(delta: float) -> void:
	if _slime_anim == "dead":
		return
	_slime_t += delta
	if _slime_anim == "death":
		if _slime_t >= SLIME_DEATH_FRAME:
			_slime_t -= SLIME_DEATH_FRAME
			_slime_i += 1
			if _slime_i >= _slime_death.size():
				_slime_anim = "dead"
				_slime.visible = false
			else:
				_set_frame(_slime, _slime_death, _slime_i)
	elif _slime_anim == "hit":
		if _slime_t >= SLIME_HIT_FRAME:
			_slime_t -= SLIME_HIT_FRAME
			_slime_i += 1
			if _slime_i >= _slime_hit.size():
				_slime_anim = "idle"
				_slime_i = 0
			else:
				_set_frame(_slime, _slime_hit, _slime_i)
	else:
		if _slime_t >= 1.0 / 6.0:
			_slime_t -= 1.0 / 6.0
			_slime_i = (_slime_i + 1) % max(1, _slime_idle.size())
			_set_frame(_slime, _slime_idle, _slime_i)

func _set_frame(node: TextureRect, frames: Array, i: int) -> void:
	if frames.is_empty():
		return
	var t = frames[clampi(i, 0, frames.size() - 1)]
	if t != null:
		node.texture = t

# ---------- 飘字 ----------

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
		if age >= 0.7:
			n.queue_free()
		else:
			n.position.y = float(f["y0"]) - 34.0 * (age / 0.7)
			n.modulate.a = 1.0 - smoothstep(0.35, 0.7, age)
			keep.append(f)
	_floats = keep

# ---------- 事件 ----------

func _on_player_hit(dmg: int, crit: bool) -> void:
	_player_anim = "attack"
	_player_t = 0.0
	_player_i = 0
	_set_frame(_player, _attack_frames, 0)
	_slime_anim = "hit"
	_slime_t = 0.0
	_slime_i = 0
	_set_frame(_slime, _slime_hit, 0)
	var tx: float = SLIME_POS.x + 48.0 + _rng.randf_range(-18.0, 18.0)
	if crit:
		_spawn_float("暴击 %d" % dmg, Vector2(tx - 18.0, SLIME_POS.y - 6.0), Color.html("#ffcf48"), true)
	else:
		_spawn_float(str(dmg), Vector2(tx, SLIME_POS.y - 6.0), Color.html("#fff2b0"), false)

func _on_enemy_hit_player(dmg: int) -> void:
	var fx: float = PLAYER_POS.x + 96.0 + _rng.randf_range(-14.0, 14.0)
	_spawn_float("-%d" % dmg, Vector2(fx, PLAYER_POS.y + 12.0), Color.html("#9fe5ff"), false)

func _on_enemy_died(gold_gain: int, _xp_gain: int) -> void:
	_slime_anim = "death"
	_slime_t = 0.0
	_slime_i = 0
	_set_frame(_slime, _slime_death, 0)
	_spawn_float("+%d 金币" % gold_gain, Vector2(SLIME_POS.x + 22.0, SLIME_POS.y - 26.0), Color.html("#ffe08a"), true)

func _on_enemy_spawned() -> void:
	_slime_anim = "idle"
	_slime_t = 0.0
	_slime_i = 0
	_slime.visible = true
	_set_frame(_slime, _slime_idle, 0)

func _on_player_died() -> void:
	_spawn_float("倒下…", Vector2(PLAYER_POS.x + 62.0, PLAYER_POS.y + 20.0), Color.html("#ff8b72"), true)

# ---------- 输入 ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			_sim.set_paused(not _sim.paused)
			_pause_overlay.visible = _sim.paused
		KEY_R:
			_sim.restart()
			for f in _floats:
				f["node"].queue_free()
			_floats = []
			_pause_overlay.visible = false
			_player_anim = "idle"
			_player_i = 0
			_player_t = 0.0
			_slime_anim = "idle"
			_slime_i = 0
			_slime_t = 0.0
			_slime.visible = true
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
