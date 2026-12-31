class_name GSMmBalance
extends RefCounted

## Splits whole tickets into sides as evenly as it can, and says how even that was.
##
## [b]Tickets, never people.[/b] Every assignment here moves a whole party, because the
## alternative — balance the people, then notice two friends ended up apart — is the thing
## a party exists to prevent, and it is exactly what a balancer optimising a number will do
## the moment splitting a party makes the number better.
##
## [b]Exhaustive where it is cheap, greedy where it is not.[/b] Two sides of up to sixteen
## tickets (the default [param exhaustive_limit]) is at most 2^15 assignments (the first ticket's side is fixed, since swapping
## every side is the same split), which is a few milliseconds and finds the actual best. Past
## that, or with more than two sides, it places the strongest ticket first into the weakest
## side with room and then tries every single swap that improves things. Both are
## deterministic: the same tickets in the same order always give the same sides, so a
## server and a client explaining a match to a player agree about why.

## The default for [param exhaustive_limit] ([member GSMmPlaylist.exhaustive_limit]): past this
## many tickets on two sides, stop enumerating. The cost doubles per ticket.
const EXHAUSTIVE_LIMIT := 16

## The most tickets an enumeration can index: the mask is a 64-bit int and ticket 0 is fixed.
## Not a tuning cap: past it the mask overflows, so a limit that asks for more is an error.
const EXHAUSTIVE_BITS := 63


## [param sizes] and [param strengths] are per ticket; returns an Array of Arrays of ticket indexes, one per side, or an empty Array when the tickets
## cannot be packed at all (three parties of two cannot make two sides of three). [param exhaustive_limit]: most tickets on two sides that are enumerated,
## 0 = unlimited (every two-sided split is enumerated; a [GSLog] error and greedy past [constant EXHAUSTIVE_BITS], where the mask cannot index the tickets).
static func split(sizes: Array, strengths: Array, sides: int, per_side: int,
		exhaustive_limit: int = EXHAUSTIVE_LIMIT) -> Array:
	if sides == 2 and exhaustive_limit <= 0 and sizes.size() > EXHAUSTIVE_BITS:
		GSLog.error("matchmaking", "exhaustive balance asked for more tickets than a 64-bit mask holds; balancing greedily",
			{"tickets": sizes.size(), "exhaustive_limit": exhaustive_limit, "most": EXHAUSTIVE_BITS})
	return GSSimMatchmakerNode.split_sides(sizes, strengths, sides, per_side, exhaustive_limit)


## The spread between the strongest and weakest side, in summed strength.
static func spread(assignment: Array, strengths: Array) -> float:
	var lo := INF
	var hi := -INF
	for side in assignment:
		var sum := 0.0
		for i in side:
			sum += float(strengths[int(i)])
		lo = minf(lo, sum)
		hi = maxf(hi, sum)
	return 0.0 if assignment.is_empty() else hi - lo
