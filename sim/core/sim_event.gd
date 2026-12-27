class_name SimEvent
extends RefCounted
## One line of the match log. UI can later filter/style by type.

enum Type { INFO, KILL, GANK, TEAMFIGHT, TOWER, INHIBITOR, DRAGON, BARON, NEXUS }

var time: float
var type: int
## -1 = neutral
var side: int
var text: String


func _init(p_time: float, p_type: int, p_side: int, p_text: String) -> void:
	time = p_time
	type = p_type
	side = p_side
	text = p_text


func type_name() -> String:
	return Type.keys()[type]
