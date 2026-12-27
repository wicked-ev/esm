class_name SimEnums
extends RefCounted
## Shared enums and small lookup helpers for the match simulation.
## Roles/sides are stored as plain ints elsewhere to keep typing friction low.

enum Role { TOP, JUNGLE, MID, BOT, SUPPORT }
enum Side { BLUE, RED }
## The situation a participant's strength is being evaluated in.
enum Context { LANE, SKIRMISH, TEAMFIGHT, MACRO }
enum Archetype { TANK, FIGHTER, ASSASSIN, MAGE, MARKSMAN, ENCHANTER }

const ROLES: Array[int] = [Role.TOP, Role.JUNGLE, Role.MID, Role.BOT, Role.SUPPORT]
## Map lanes, keyed by the role that usually plays there.
const LANES: Array[int] = [Role.TOP, Role.MID, Role.BOT]


static func role_name(role: int) -> String:
	return Role.keys()[role]


static func role_from_string(text: String) -> int:
	return Role.get(text.strip_edges().to_upper(), -1)


static func archetype_from_string(text: String) -> int:
	return Archetype.get(text.strip_edges().to_upper(), Archetype.FIGHTER)


static func archetype_name(archetype: int) -> String:
	return Archetype.keys()[archetype].capitalize()


static func side_name(side: int) -> String:
	return "Blue" if side == Side.BLUE else "Red"


static func lane_name(lane: int) -> String:
	match lane:
		Role.TOP: return "top"
		Role.MID: return "mid"
		Role.BOT: return "bot"
	return "?"
