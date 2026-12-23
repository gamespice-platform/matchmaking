extends RefCounted

## matchmaking_selftest's checks on calls that overlap: an allocator and a site that take their time.
## Its own file for the suite's 800-line budget. [param t] is the suite: its _check counts.


## An allocator that has to ask somebody, answering when the suite says so.
class SlowAllocator:
	extends RefCounted
	signal answered(res: GSResult)
	var asked: int = 0

	func allocate(_m: GSMmMatch) -> GSResult:
		asked += 1
		return await answered


## While a match waits for its server, its players are in no queue and must not join one.
static func placing(t: Node, mm: GSMatchmaker) -> void:
	var slow := SlowAllocator.new()
	mm.allocator = slow
	mm.queue_for(&"duel").playlist.accept_timeout_sec = 0.0
	var ready: Array = []
	var backs: Array = []
	var gone: Array = []
	mm.match_ready.connect(func(m: GSMmMatch) -> void: ready.append(m))
	mm.match_cancelled.connect(func(_m: GSMmMatch, _r: String, back: PackedStringArray) -> void: backs.append(back))
	mm.left_queue.connect(func(id: String, _r: String) -> void: gone.append(id))

	mm.enqueue("p1", &"duel", PackedStringArray(["ann"]), [{"eu": 20}])
	mm.enqueue("p2", &"duel", PackedStringArray(["ben"]), [{"eu": 20}])
	mm.run_pass()
	t._check(slow.asked == 1 and ready.is_empty(), "a match waits for a slow allocator")
	t._check(not mm.enqueue("p1b", &"duel", PackedStringArray(["ann"]), [{"eu": 20}]).ok, "and its players cannot queue meanwhile")
	slow.answered.emit(GSResult.fail(GSError.CODE_STATE, "none free"))
	t._check(backs.size() == 1 and (backs[0] as PackedStringArray).size() == 2, "so both tickets go back when there is no server")

	mm.run_pass()
	t._check(mm.cancel("p1"), "a ticket can be cancelled while its match is placed")
	slow.answered.emit(GSResult.fail(GSError.CODE_STATE, "none free"))
	t._check(gone == ["p1"] and mm.queue_for(&"duel").get_ticket("p1") == null, "and then does not go back")
	t._check(mm.queue_for(&"duel").get_ticket("p2") != null, "while the other does")

	mm.enqueue("p3", &"duel", PackedStringArray(["cat"]), [{"eu": 20}])
	mm.run_pass()
	slow.answered.emit(GSResult.success({"address": "10.0.0.2:27015"}))
	t._check(ready.size() == 1, "and a placed match is ready")
	t._check(mm.enqueue("p2b", &"duel", PackedStringArray(["ben"]), [{"eu": 20}]).ok, "after which its players may queue again")
	mm.queue_free()


## A site that answers when the suite says so.
class SlowBackbone:
	extends RefCounted
	signal answered
	var matches: PackedStringArray = []

	func post_integration(_path: String, body: Dictionary) -> GSResult:
		matches.append(str(body.get("matchId", "")))
		await answered
		return GSResult.success({"ok": true, "ratings": {}})


## A flush asked for while another waits. [param fake] is the suite's FakeBackbone.
static func flushes(t: Node, fake: RefCounted) -> void:
	fake.status = 503
	var bb := GSMmBackbone.new(fake, GSMmRatingStore.new())
	bb.max_pending = 2
	for id in ["f1", "f2"]:
		await bb.submit(&"duel", id, [["k1"], ["k2"]], [1, 2])
	var slow := SlowBackbone.new()
	bb.client = slow
	bb.flush()
	var second := await bb.flush()
	t._check(second.ok and int(second.value) == 0 and slow.matches == PackedStringArray(["f1"]), "a flush during a flush sends nothing twice")

	# The one being sent is pushed out by a newer failure before its answer arrives.
	bb.client = fake
	await bb.submit(&"duel", "f3", [["k1"], ["k2"]], [1, 2])
	bb.client = slow
	slow.answered.emit()
	t._check(slow.matches == PackedStringArray(["f1", "f2"]) and bb.pending_count() == 2, "and a result dropped on its way takes no other with it")
	slow.answered.emit()
	slow.answered.emit()
	t._check(slow.matches == PackedStringArray(["f1", "f2", "f3"]) and bb.pending_count() == 0, "so every kept one is sent once")
	bb.client = fake
	fake.status = 200
	t._check((await bb.flush()).ok, "and the next flush runs")
