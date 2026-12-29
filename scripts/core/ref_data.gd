extends Node
## 只读参考数据加载：把验证包 reference/ 下的 7 份 JSON 暴露给游戏代码

var balance: Dictionary = {}
var waves: Dictionary = {}
var equipment: Dictionary = {}
var talents: Array = []
var outfits: Dictionary = {}
var new_player: Dictionary = {}
var benchmarks: Dictionary = {}

func _ready() -> void:
	balance = _load("res://reference/balance.json", {})
	waves = _load("res://reference/waves.json", {})
	equipment = _load("res://reference/equipment.json", {})
	talents = _load("res://reference/talents.json", [])
	outfits = _load("res://reference/outfits.json", {})
	new_player = _load("res://reference/new_player.json", {})
	benchmarks = _load("res://reference/benchmarks.json", {})

func _load(path: String, fallback):
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d != null:
			return d
	return fallback

func stage_count() -> int:
	return balance.get("stages", []).size()

func weapon_count() -> int:
	return equipment.get("weapons", {}).size()

func outfit_item_count() -> int:
	var n := 0
	for g in outfits.get("groups", []):
		n += g.get("look", []).size()
	return n

func summary_line() -> String:
	return "%d 关 / %d 天赋 / %d 武器 / %d 外观" % [stage_count(), talents.size(), weapon_count(), outfit_item_count()]
