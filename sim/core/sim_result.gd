class_name SimResult
extends RefCounted
## Everything produced by a finished match. Read-only snapshot for printers/UI/stats.

var match_seed: int
var winner: int
var duration: float
var decided_by_time_limit := false
var draft: SimDraft
var teams: Array[SimTeamState] = []
var events: Array[SimEvent] = []


func winner_state() -> SimTeamState:
	return teams[winner]


func loser_state() -> SimTeamState:
	return teams[1 - winner]
