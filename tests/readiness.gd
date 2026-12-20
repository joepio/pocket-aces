extends SceneTree
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
func run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	var seats := [{"index":0,"occupant":{"kind":"human","player_id":"one"}}, {"index":1,"occupant":{"kind":"human","player_id":"two"}}]
	var profiles := [{"id":"one","name":"Clover"},{"id":"two","name":"Peaches"}]
	main.prepare("ready-test",seats,profiles)
	main.live = true
	main.roster_change(seats, [{"id":"one","name":"Picked Clover","color":"#abcdef"}], [])
	check(main.game.players[0].name == "Picked Clover" and main.game.players[0].color == "#abcdef", "Pickup refreshes the public profile without replacing the seat")
	check(main.game.hand == 0 and main.game.pot() == 0, "No deal or blinds before phones ready")
	check(main.game.players.all(func(p): return p.cards.is_empty()), "No private cards exist before ready")
	main.phone_message("one", {"action":"ready","ready":true})
	check(main.ready_count() == 0,"Offline ready messages cannot start a seat")
	main.phone_presence("one",true)
	main.phone_presence("two",true)
	main.phone_message("stranger", {"action":"ready","ready":true})
	check(main.ready_count() == 0,"Unknown sender cannot ready someone else")
	main.phone_message("one", {"action":"ready","ready":true})
	check(main.game.hand == 0,"One ready phone cannot start table")
	main.phone_presence("one",false)
	check(main.ready_count() == 0,"Final socket disconnect clears readiness")
	main.phone_presence("one",true)
	main.live = false
	for id in ["one","two"]: main.phone_message(id,{"action":"ready","ready":true})
	check(main.game.hand == 0,"Host pause blocks deal even when all ready")
	main.live = true
	main.begin_if_ready()
	check(main.game.hand == 1 and main.game.pot() == 30,"All ready starts exactly one hand with blinds")
	main.begin_if_ready()
	check(main.game.hand == 1,"Repeated ready evaluation does not redeal")
	# The host's own message for a name changed while the game runs.
	var sdk = root.get_node("GameNight")
	sdk.session = "ready-test"
	var chips = main.game.players.map(func(p): return p.chips)
	sdk._handle({"type":"players_updated","session":"ready-test","players":[{"id":"two","name":"Maarten","color":"#123456"}]})
	check(main.game.players[1].name == "Maarten" and main.game.players[1].color == "#123456","A name changed mid-hand shows at once")
	check(main.phone_seats()[1].name == "Maarten" and main.game.players[0].name == "Picked Clover","Phones get the new name, the others keep theirs")
	check(main.game.hand == 1 and main.game.players.map(func(p): return p.chips) == chips,"A new name leaves the hand and chips alone")
	main.phone_presence("one",false)
	main._process(0.0)
	check(not main.setup_ui.visible, "No waiting-for-phone overlay mid-hand")
	var away_turn: bool = main.game.players[main.game.turn].id == "one"
	if not away_turn:
		var revision: int = main.game.revision
		main.phone_message("two", {"action":"call" if main.game.legal(main.game.turn).call > 0 else "check","revision":revision})
		check(main.game.revision > revision,"Connected phone keeps playing while another phone is away")
	check(main.game.players[main.game.turn].id == "one" or main.game.over,"Turn reaches the away player")
	if not main.game.over:
		check(main.turn_limit() == main.AWAY_SECONDS,"Away player gets the short clock")
		var hand: int = main.game.hand
		var revision: int = main.game.revision
		main.turn_time = main.AWAY_SECONDS - 1
		main._process(0.0)
		check(main.game.revision == revision,"Away player still has time before the short clock ends")
		main.turn_time = main.AWAY_SECONDS
		main._process(0.0)
		check(main.game.revision > revision and main.game.hand == hand,"Away player checks or folds after the short clock, same hand")
	main.phone_presence("one",true)
	check(main.all_connected() and main.turn_limit() == main.timeout_seconds,"Reconnect restores the normal clock")
	print("POCKET_ACES_READINESS_", "PASS" if failures == 0 else "FAIL")
	main.free()
	quit(failures)
