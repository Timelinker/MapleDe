extends Control
## 《星辉冒险》竖屏骨架（正式工程第一版）
## 用 V0.12 迁移验证包导出的 150 帧，确认分层/整帧素材在 Godot 竖屏下可读、可播放。

const INDEX_PATH := "res://assets/char/moonrabbit/index.json"
const FRAME_DIR := "res://assets/char/moonrabbit/frames/"
const FPS := 10.0
const SCREEN := Vector2(480, 854)

var _frames: Array = []
var _clips: Array = []
var _textures: Array = []
var _index := 0
var _held := false
var _acc := 0.0
var _sprite: TextureRect
var _clip_label: Label
var _frame_label: Label
var _ref_label: Label
var _font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = _make_font()

	var bg := ColorRect.new()
	bg.color = Color.html("#f3e8d3")
	bg.position = Vector2.ZERO
	bg.size = SCREEN
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var header := ColorRect.new()
	header.color = Color.html("#312d48")
	header.position = Vector2.ZERO
	header.size = Vector2(480, 64)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)

	var title := _label("星辉冒险 · 竖屏骨架", Vector2(16, 10), 16, "#ffda8a")
	add_child(title)
	_clip_label = _label("", Vector2(16, 36), 11, "#fff1cf")
	add_child(_clip_label)

	# 角色舞台
	_sprite = TextureRect.new()
	_sprite.position = Vector2(144, 280)
	_sprite.size = Vector2(192, 192)
	_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sprite)

	var ground := ColorRect.new()
	ground.color = Color.html("#d9c6a6")
	ground.position = Vector2(40, 472)
	ground.size = Vector2(400, 2)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)

	_frame_label = _label("", Vector2(16, 500), 11, "#443644")
	add_child(_frame_label)
	_ref_label = _label("", Vector2(16, 522), 11, "#6b5b49")
	add_child(_ref_label)
	_ref_label.text = "reference 读取：" + RefData.summary_line()

	var hint := _label("空格 暂停 · ←/→ 逐帧 · N 下一段 · R 回第一帧", Vector2(16, 812), 10, "#6b5b49")
	add_child(hint)

	_load_frames()
	_show()

func _load_frames() -> void:
	if not FileAccess.file_exists(INDEX_PATH):
		push_error("缺少角色索引: " + INDEX_PATH)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	_frames = data.get("frames", [])
	_clips = data.get("clips", [])
	for f in _frames:
		var path: String = "res://assets/char/moonrabbit/" + str(f.get("file", ""))
		_textures.append(load(path) if ResourceLoader.exists(path) else null)

func _process(delta: float) -> void:
	if _held or _textures.is_empty():
		return
	_acc += delta
	if _acc >= 1.0 / FPS:
		_acc = fmod(_acc, 1.0 / FPS)
		_index = (_index + 1) % _textures.size()
		_show()

func _show() -> void:
	if _textures.is_empty():
		return
	_sprite.texture = _textures[_index]
	_frame_label.text = "帧 %d / %d   ·   %.0f fps" % [_index + 1, _textures.size(), FPS]
	_clip_label.text = "片段：" + _clip_of(_index).get("label", "-")

func _clip_of(i: int) -> Dictionary:
	for c in _clips:
		if i >= int(c.get("start", 0)) and i < int(c.get("start", 0)) + int(c.get("count", 0)):
			return c
	return {}

func _next_clip() -> void:
	for c in _clips:
		var s := int(c.get("start", 0))
		if s > _index:
			_index = s
			_show()
			return
	_index = 0
	_show()

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			_held = not _held
		KEY_LEFT, KEY_RIGHT:
			_held = true
			var n := _textures.size()
			if n > 0:
				_index = posmod(_index + (1 if event.keycode == KEY_RIGHT else -1), n)
				_show()
		KEY_N:
			_next_clip()
		KEY_R:
			_index = 0
			_show()
	_acc = 0.0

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
