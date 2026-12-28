extends SceneTree

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	await process_frame
	for t: String in [
		"test_autoloads",
		"test_input_actions",
		"test_main_scene_instantiates",
		"test_court_scene_scoring_and_on_fire",
	]:
		if call(t) != true:
			failed += 1
			push_error("FAIL %s" % t)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func assert_true(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s" % label)

func test_autoloads() -> bool:
	var gs := root.get_node_or_null("GameState")
	var am := root.get_node_or_null("AudioManager")
	assert_true(gs != null, "GameState autoload present")
	assert_true(am != null, "AudioManager autoload present")
	gs.start_new_run(42)
	assert_true(gs.run_active and gs.run_seed == 42, "GameState start_new_run works")
	return true

func test_input_actions() -> bool:
	for action: String in ["move_left", "move_right", "move_up", "move_down", "action_primary", "action_secondary", "action_special", "action_turbo", "pause"]:
		assert_true(InputMap.has_action(action), "InputMap has %s" % action)
	return true

func test_main_scene_instantiates() -> bool:
	var packed := load("res://scenes/main.tscn") as PackedScene
	assert_true(packed != null, "main.tscn loads")
	var inst := packed.instantiate()
	root.add_child(inst)
	assert_true(inst != null, "main.tscn instantiates")
	inst.queue_free()
	return true

func test_court_scene_scoring_and_on_fire() -> bool:
	var packed := load("res://scenes/court/court_scene.tscn") as PackedScene
	assert_true(packed != null, "court_scene.tscn loads")
	var court := packed.instantiate()
	root.add_child(court)
	assert_true(court.players.size() == 4, "2v2 spawns 4 players")

	# Pass to teammate
	court.pass_to_teammate()
	assert_true(court.ball["carrier"] == 1 and court.user_idx == 1, "pass_to_teammate switches carrier")

	# 3 consecutive made baskets trigger On-Fire
	for i in range(3):
		court.ball["carrier"] = 0
		court.players[0]["pos"] = Vector3(14.0, 0.0, 0.0) # Dunk range
		court.shoot_ball()
		court.ball["will_score"] = true
		court._step_ball_flight(1.0)
	assert_true(court.player_score == 6, "3 dunks score 6 points")
	assert_true(court.on_fire_active == true, "3-streak activates On-Fire")

	court.queue_free()
	return true
