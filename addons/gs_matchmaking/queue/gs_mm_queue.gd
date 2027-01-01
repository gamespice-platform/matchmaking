class_name GSMmQueue
extends RefCounted

## One playlist's queue, and the pure function that turns waiting tickets into matches.
##
## [b]Oldest first, always.[/b] Each pass walks the tickets in the order they arrived and
## tries to build a match around each one — the anchor — from whoever is compatible with
## it. The anchor is the one whose window has grown the most, so the question asked is
## always "who can the person who has waited longest play with", which is the only
## ordering that cannot starve anybody: whoever is stuck at the edge of the ladder
## eventually becomes the oldest, and the window grows until it reaches somebody.
##
## [b]Where, before who.[/b] A match is placed in one region, and a ticket is only a
## candidate for a region it can reach within [i]its own[/i] latency ceiling — never the
## anchor's. A long wait is a reason for the person who waited to accept a worse match,
## not for a newcomer to be handed eighty extra milliseconds on their first search.
##
## [b]Filling is a search, bounded.[/b] Candidates are tried closest in skill first, and a
## set that fills the match but cannot be split into even sides (three parties of two for
## two sides of three) or is too lopsided for the anchor's current quality bar is
## abandoned for the next set rather than accepted. The search has a node budget, because
## a queue pass runs inside a frame and must finish in one whatever is waiting.
##
## [b]No clock inside.[/b] [method form] takes [code]now[/code]. Everything here is a function
## of the tickets and that number, which is what lets the suite replay a queue minute by
## minute in a millisecond.

# No log channel: a pure function of the tickets and [code]now[/code], run every pass.
# GSMatchmaker logs what comes out of it -- queued, match found, fell through.

## Default for [member GSMmPlaylist.search_budget]: subsets tried per anchor before giving
## up on it for this pass.
const SEARCH_BUDGET := 4000

## Searches that ran out of [member GSMmPlaylist.search_budget] (cumulative). GSMatchmaker
## warns when it moves, so an anchor left waiting by the budget is never silent.
var budget_exhausted: int = 0
## What the native search builds a found match from.
const _MM_MATCH := preload("gs_mm_match.gd")

var playlist: GSMmPlaylist = null

## ticket id -> GSMmTicket
var _tickets: Dictionary = {}

## player id -> ticket id, so nobody is in one queue twice.
var _players: Dictionary = {}

var _formed: int = 0


func _init(p_playlist: GSMmPlaylist = null) -> void:
	playlist = p_playlist


# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
func add(ticket: GSMmTicket) -> GSResult:
	var ok := ticket.validate(playlist)
	if not ok.ok:
		return ok
	if _tickets.has(ticket.id):
		return GSResult.fail(GSError.CODE_CONFLICT, "That ticket is already queued.", ticket.id)
	for pid in ticket.member_ids():
		if _players.has(pid):
			return GSResult.fail(
				GSError.CODE_CONFLICT,
				"Somebody on this ticket is already in the queue.",
				"%s is on %s" % [pid, _players[pid]]
			)
	ticket.playlist = playlist.id
	_tickets[ticket.id] = ticket
	for pid in ticket.member_ids():
		_players[pid] = ticket.id
	return GSResult.success(ticket)


func remove(ticket_id: String) -> GSMmTicket:
	var t: GSMmTicket = _tickets.get(ticket_id)
	if t == null:
		return null
	_tickets.erase(ticket_id)
	for pid in t.member_ids():
		if str(_players.get(pid, "")) == ticket_id:
			_players.erase(pid)
	return t


func get_ticket(ticket_id: String) -> GSMmTicket:
	return _tickets.get(ticket_id)


func ticket_of_player(player_id: String) -> String:
	return str(_players.get(player_id, ""))


func size() -> int:
	return _tickets.size()


func players() -> int:
	return _players.size()


## Every ticket, oldest first. Ties by id so the order is total.
func ordered() -> Array:
	var out := _tickets.values()
	out.sort_custom(func(a: GSMmTicket, b: GSMmTicket) -> bool:
		if a.enqueued_at != b.enqueued_at:
			return a.enqueued_at < b.enqueued_at
		return a.id < b.id
	)
	return out


## One pass: every match that can be made now. Matched tickets leave the queue.
func form(now: float) -> Array:
	return GSSimMatchmakerNode.form_matches(self, now)


## How long the oldest ticket has waited, for a queue screen's "estimated wait".
func oldest_wait(now: float) -> float:
	var order := ordered()
	if order.is_empty():
		return 0.0
	return (order[0] as GSMmTicket).waited(now)


func describe_lines(now: float) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("%s: %d tickets, %d players, oldest %.0fs, %d formed" % [
		playlist.id, size(), players(), oldest_wait(now), _formed,
	])
	return out
