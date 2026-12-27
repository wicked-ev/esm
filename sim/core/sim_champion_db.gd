class_name SimChampionDB
extends RefCounted
## The champion roster. Data-driven: edit data/champions.json to add/tune champions.

const DEFAULT_PATH := "res://data/champions.json"

var champions: Array[SimChampion] = []
var _by_id: Dictionary[String, SimChampion] = {}


static func load_from_json(path: String = DEFAULT_PATH) -> SimChampionDB:
	var db := SimChampionDB.new()
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("SimChampionDB: could not read %s" % path)
		return db
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("SimChampionDB: %s must contain a JSON array" % path)
		return db
	for entry in parsed:
		if typeof(entry) == TYPE_DICTIONARY:
			db.add(SimChampion.from_dict(entry))
	return db


func add(champion: SimChampion) -> void:
	champions.append(champion)
	_by_id[champion.id] = champion


func find(id: String) -> SimChampion:
	return _by_id.get(id)


func for_role(role: int) -> Array[SimChampion]:
	var out: Array[SimChampion] = []
	for c in champions:
		if c.can_play(role):
			out.append(c)
	return out
