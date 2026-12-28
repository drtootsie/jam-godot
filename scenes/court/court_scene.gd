extends Node3D

const COURT_HALF_L: float = 18.0
const COURT_HALF_W: float = 10.5
const HOOP_X_LEFT: float = -16.2
const HOOP_X_RIGHT: float = 16.2
const HOOP_Y: float = 3.2
const THREE_PT_R: float = 7.8

var _camera: Camera3D
var _ball_mesh: MeshInstance3D
var _ball_shadow: MeshInstance3D
var _score_label: Label
var _callout_label: Label
var _hud_layer: CanvasLayer

var player_score: int = 0
var cpu_score: int = 0
var quarter_clock: float = 120.0
var on_fire_streak: int = 0
var on_fire_active: bool = false
var _callout_timer: float = 0.0
var _hit_stop: float = 0.0

var players: Array[Dictionary] = []
var user_idx: int = 0
var ball: Dictionary = {
	"pos": Vector3(0.0, 1.1, 0.0),
	"vel": Vector3.ZERO,
	"carrier": 0,
	"in_air": false,
	"flight_t": 0.0,
	"flight_dur": 0.75,
	"start_pos": Vector3.ZERO,
	"end_pos": Vector3.ZERO,
	"shot_pts": 2,
	"shot_team": 0,
	"will_score": true,
}

func _ready() -> void:
	_build_environment_and_camera()
	_build_court()
	_build_actors()
	_build_hud()
	_reset_possession(0)

func _make_mat(col: Color, unshaded: bool = false, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	return m

func _build_environment_and_camera() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#090D16")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.88, 0.95)
	e.ambient_light_energy = 0.55
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	sun.light_energy = 1.35
	add_child(sun)

	_camera = Camera3D.new()
	_camera.fov = 52.0
	_camera.position = Vector3(0.0, 14.0, 21.0)
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 1.0, 0.0))

func _build_court() -> void:
	# Hardwood floor
	var floor_m := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(COURT_HALF_L * 2.0 + 2.0, 0.3, COURT_HALF_W * 2.0 + 2.0)
	floor_m.mesh = fbox
	floor_m.position = Vector3(0.0, -0.15, 0.0)
	floor_m.material_override = _make_mat(Color("#C98A4B"))
	add_child(floor_m)

	# Center court circle + half-court line
	var mid := MeshInstance3D.new()
	var mbox := BoxMesh.new()
	mbox.size = Vector3(0.18, 0.02, COURT_HALF_W * 2.0)
	mid.mesh = mbox
	mid.position = Vector3(0.0, 0.01, 0.0)
	mid.material_override = _make_mat(Color.WHITE, true)
	add_child(mid)

	var c_ring := MeshInstance3D.new()
	var ctorus := TorusMesh.new()
	ctorus.inner_radius = 2.2
	ctorus.outer_radius = 2.4
	c_ring.mesh = ctorus
	c_ring.position = Vector3(0.0, 0.02, 0.0)
	c_ring.material_override = _make_mat(Color("#C2410C"), true)
	add_child(c_ring)

	# Two hoops (left = CPU basket, right = Player attack basket)
	_build_hoop(HOOP_X_LEFT, 1.0)
	_build_hoop(HOOP_X_RIGHT, -1.0)

func _build_hoop(hx: float, facing: float) -> void:
	var post := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(0.35, 4.2, 0.35)
	post.mesh = pbox
	post.position = Vector3(hx - facing * 1.1, 2.1, 0.0)
	post.material_override = _make_mat(Color("#1E293B"))
	add_child(post)

	var board := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(0.12, 1.6, 2.4)
	board.mesh = bbox
	board.position = Vector3(hx - facing * 0.55, HOOP_Y + 0.55, 0.0)
	board.material_override = _make_mat(Color(0.85, 0.94, 1.0, 0.65), true)
	add_child(board)

	var rim := MeshInstance3D.new()
	var rtorus := TorusMesh.new()
	rtorus.inner_radius = 0.42
	rtorus.outer_radius = 0.54
	rim.mesh = rtorus
	rim.position = Vector3(hx, HOOP_Y, 0.0)
	rim.material_override = _make_mat(Color("#F97316"), true, 1.2)
	add_child(rim)

func _build_actors() -> void:
	var configs := [
		{"team": 0, "col": Color("#2563EB"), "pos": Vector3(-4.0, 0.0, -2.5)},
		{"team": 0, "col": Color("#38BDF8"), "pos": Vector3(-5.0, 0.0, 3.0)},
		{"team": 1, "col": Color("#DC2626"), "pos": Vector3(4.0, 0.0, -2.5)},
		{"team": 1, "col": Color("#F87171"), "pos": Vector3(6.5, 0.0, 2.5)},
	]
	for i in range(configs.size()):
		var c: Dictionary = configs[i]
		var node := Node3D.new()
		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.45
		cap.height = 1.6
		body.mesh = cap
		body.position = Vector3(0.0, 0.95, 0.0)
		body.material_override = _make_mat(c["col"])
		node.add_child(body)

		var ring := MeshInstance3D.new()
		var rmesh := TorusMesh.new()
		rmesh.inner_radius = 0.65
		rmesh.outer_radius = 0.85
		ring.mesh = rmesh
		ring.position = Vector3(0.0, 0.04, 0.0)
		ring.material_override = _make_mat(Color("#FACC15"), true, 1.5)
		ring.visible = (i == 0)
		node.add_child(ring)

		node.position = c["pos"]
		add_child(node)
		players.append({
			"node": node,
			"ring": ring,
			"team": c["team"],
			"pos": c["pos"],
			"vel": Vector3.ZERO,
			"stun": 0.0,
		})

	_ball_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.34
	sm.height = 0.68
	_ball_mesh.mesh = sm
	_ball_mesh.material_override = _make_mat(Color("#EA580C"), false, 0.3)
	add_child(_ball_mesh)

	_ball_shadow = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38
	cm.bottom_radius = 0.38
	cm.height = 0.03
	_ball_shadow.mesh = cm
	_ball_shadow.material_override = _make_mat(Color(0, 0, 0, 0.45), true)
	add_child(_ball_shadow)

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)

	_score_label = Label.new()
	_score_label.position = Vector2(24.0, 16.0)
	_score_label.add_theme_font_size_override("font_size", 26)
	_score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_score_label.add_theme_constant_override("outline_size", 5)
	_hud_layer.add_child(_score_label)

	_callout_label = Label.new()
	_callout_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_callout_label.position = Vector2(-220.0, 72.0)
	_callout_label.custom_minimum_size = Vector2(440.0, 48.0)
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_label.add_theme_font_size_override("font_size", 32)
	_callout_label.add_theme_color_override("font_color", Color("#FACC15"))
	_callout_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_callout_label.add_theme_constant_override("outline_size", 6)
	_callout_label.visible = false
	_hud_layer.add_child(_callout_label)

func _show_callout(text: String) -> void:
	_callout_label.text = text
	_callout_label.visible = true
	_callout_timer = 1.4

func _reset_possession(team: int) -> void:
	ball["in_air"] = false
	ball["carrier"] = 0 if team == 0 else 2
	var starts := [
		Vector3(-6.0, 0.0, -2.5),
		Vector3(3.0, 0.0, 3.5),
		Vector3(6.0, 0.0, -2.5),
		Vector3(-3.0, 0.0, 3.5),
	]
	for i in range(players.size()):
		players[i]["pos"] = starts[i]
		players[i]["vel"] = Vector3.ZERO
		players[i]["stun"] = 0.0

func _process(delta: float) -> void:
	if _callout_timer > 0.0:
		_callout_timer -= delta
		if _callout_timer <= 0.0:
			_callout_label.visible = false
	if _hit_stop > 0.0:
		_hit_stop -= delta
		return

	quarter_clock = maxf(0.0, quarter_clock - delta)
	_step_input_and_ai(delta)
	_step_ball_flight(delta)
	_sync_visuals()

func _step_input_and_ai(delta: float) -> void:
	var move_2d := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var turbo := Input.is_action_pressed("action_turbo")
	var user_spd := 13.5 if turbo else 9.5

	for i in range(players.size()):
		var p: Dictionary = players[i]
		if float(p["stun"]) > 0.0:
			p["stun"] = maxf(0.0, float(p["stun"]) - delta)
			continue
		if i == user_idx:
			var vel := Vector3(move_2d.x, 0.0, move_2d.y) * user_spd
			p["vel"] = vel
			p["pos"] = _clamp_court(p["pos"] + vel * delta)
		else:
			var target := Vector3(ball["pos"].x, 0.0, ball["pos"].z)
			if int(p["team"]) == 0:
				target = Vector3(11.0, 0.0, -3.5 if i == 0 else 3.5)
			var dir: Vector3 = (target - p["pos"])
			dir.y = 0.0
			var vel := (dir.normalized() * 7.8) if dir.length() > 0.5 else Vector3.ZERO
			p["vel"] = vel
			p["pos"] = _clamp_court(p["pos"] + vel * delta)

	if not bool(ball["in_air"]):
		var c: int = int(ball["carrier"])
		if c == user_idx:
			if Input.is_action_just_pressed("action_primary"):
				pass_to_teammate()
			elif Input.is_action_just_pressed("action_special"):
				shoot_ball()
		if Input.is_action_just_pressed("action_secondary"):
			_shove_nearby()

func pass_to_teammate() -> void:
	var c: int = int(ball["carrier"])
	var team: int = int(players[c]["team"])
	for i in range(players.size()):
		if i != c and int(players[i]["team"]) == team:
			ball["carrier"] = i
			if team == 0:
				user_idx = i
			AudioManager.play_confirm()
			_show_callout("PASS!")
			return

func shoot_ball() -> void:
	var c: int = int(ball["carrier"])
	var team: int = int(players[c]["team"])
	var shooter_pos: Vector3 = players[c]["pos"]
	var hoop_x := HOOP_X_RIGHT if team == 0 else HOOP_X_LEFT
	var hoop_pos := Vector3(hoop_x, HOOP_Y, 0.0)
	var dist := Vector2(shooter_pos.x - hoop_x, shooter_pos.z).length()
	var is_dunk := dist <= 4.2
	var pts := 3 if dist >= THREE_PT_R else 2

	ball["in_air"] = true
	ball["flight_t"] = 0.0
	ball["flight_dur"] = 0.38 if is_dunk else 0.78
	ball["start_pos"] = shooter_pos + Vector3(0.0, 1.8, 0.0)
	ball["end_pos"] = hoop_pos
	ball["shot_pts"] = pts
	ball["shot_team"] = team
	ball["will_score"] = is_dunk or on_fire_active or randf() < (0.72 if pts == 2 else 0.52)
	if is_dunk:
		_show_callout("BOOMSHAKALAKA! DUNK!")
	elif pts == 3:
		_show_callout("FROM DOWNTOWN!")
	else:
		_show_callout("JUMPER!")

func _shove_nearby() -> void:
	var upos: Vector3 = players[user_idx]["pos"]
	var uteam: int = int(players[user_idx]["team"])
	for i in range(players.size()):
		if int(players[i]["team"]) != uteam and upos.distance_to(players[i]["pos"]) <= 2.6:
			players[i]["stun"] = 1.4
			_hit_stop = 0.06
			if int(ball["carrier"]) == i and not bool(ball["in_air"]):
				ball["carrier"] = user_idx
			_show_callout("SHOVED! STEAL!")
			return

func _step_ball_flight(delta: float) -> void:
	if not bool(ball["in_air"]):
		var c: int = int(ball["carrier"])
		var cp: Vector3 = players[c]["pos"]
		var bounce := absf(sin(Time.get_ticks_msec() * 0.012)) * 0.85
		ball["pos"] = cp + Vector3(0.6, 0.35 + bounce, 0.4)
		return

	ball["flight_t"] = float(ball["flight_t"]) + delta
	var frac := clampf(float(ball["flight_t"]) / maxf(0.1, float(ball["flight_dur"])), 0.0, 1.0)
	var sp: Vector3 = ball["start_pos"]
	var ep: Vector3 = ball["end_pos"]
	var pos := sp.lerp(ep, frac)
	pos.y += sin(frac * PI) * 4.2
	ball["pos"] = pos

	if frac >= 1.0:
		ball["in_air"] = false
		var team: int = int(ball["shot_team"])
		var pts: int = int(ball["shot_pts"])
		if bool(ball["will_score"]):
			if team == 0:
				player_score += pts
				GameState.add_score(pts)
				on_fire_streak += 1
				if on_fire_streak >= 3:
					on_fire_active = true
					_show_callout("HE'S ON FIRE! +%d" % pts)
				else:
					_show_callout("SWISH! +%d" % pts)
			else:
				cpu_score += pts
				on_fire_streak = 0
				on_fire_active = false
				_show_callout("CPU SCORES +%d" % pts)
			_reset_possession(1 - team)
		else:
			on_fire_streak = 0
			on_fire_active = false
			_show_callout("BRICK! REBOUND!")
			ball["carrier"] = 1 - team

func _clamp_court(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, -COURT_HALF_L + 0.8, COURT_HALF_L - 0.8),
		0.0,
		clampf(pos.z, -COURT_HALF_W + 0.8, COURT_HALF_W - 0.8)
	)

func _sync_visuals() -> void:
	for i in range(players.size()):
		var p: Dictionary = players[i]
		var n: Node3D = p["node"]
		n.position = p["pos"]
		p["ring"].visible = (i == user_idx)

	var bp: Vector3 = ball["pos"]
	_ball_mesh.position = bp
	_ball_shadow.position = Vector3(bp.x, 0.02, bp.z)
	var cam_target := Vector3(clampf(bp.x * 0.45, -8.0, 8.0), 1.2, 0.0)
	_camera.position = _camera.position.lerp(Vector3(cam_target.x, 13.5, 20.5), 0.12)
	_camera.look_at(cam_target)

	var mins := int(quarter_clock) / 60
	var secs := int(quarter_clock) % 60
	var fire_tag := "  [ON FIRE!]" if on_fire_active else ""
	_score_label.text = "YOU %d  -  %d CPU   |   %d:%02d%s" % [player_score, cpu_score, mins, secs, fire_tag]
