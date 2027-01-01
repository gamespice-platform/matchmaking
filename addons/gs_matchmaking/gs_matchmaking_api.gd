extends RefCounted

## GameSpice Matchmaking's API level. The rule for bumping it is on [GSAddonApi].
##
## LEVEL rises for anything new a game could call; OLDEST rises to LEVEL when a callable
## is removed or changes meaning.

# 1: everything before this file existed.
# 2: Gone with the move into GameSpice Sim (needs 1129): GSMmQueue.evaluate.
const LEVEL := 2
const OLDEST := 2
