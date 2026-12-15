extends Node3D

# My Football Career 3D — first playable foundation
const FIELD_LENGTH := 42.0
const FIELD_WIDTH := 26.0
const MOVE_SPEED := 7.0
const SPRINT_SPEED := 10.2
const KICK_POWER := 12.5
const MATCH_REAL_SECONDS := 360.0 # six real minutes represent a full 90-minute match
const GAME_MINUTES_PER_REAL_SECOND := 90.0 / MATCH_REAL_SECONDS

var player: CharacterBody3D
var ball: RigidBody3D
var camera_pivot: Node3D
var held := {"up": false, "down": false, "left": false, "right": false}
var move_input: Vector2 = Vector2.ZERO
var joystick_base: Panel
var joystick_knob: Panel
var joystick_touch_id: int = -1
var joystick_radius: float = 58.0
var match_time := MATCH_REAL_SECONDS
var score := 0
var conceded := 0
var goal_message_time := 0.0
var stamina := 100.0
var sprint_held := false
var camera_yaw_offset := 0.0
var shot_charging := false
var shot_charge := 0.0
var skill_cooldown := 0.0
var skill_active_time := 0.0
var dribble_cooldown := 0.0
var dribble_active_time := 0.0
var kick_animation := 0.0
var last_ball_touch_time := 0.0
var last_touch_team := "home"
var boundary_restart_cooldown := 0.0
var goalkeeper_dive_cooldown := 0.0
var home_goalkeeper_dive_cooldown := 0.0
var player_kick_cooldown := 0.0
var run_cycle := 0.0
var leg_pivots: Array[Node3D] = []
var arm_pivots: Array[Node3D] = []
var opponents: Array[CharacterBody3D] = []
var teammates: Array[CharacterBody3D] = []
var teammate_home_positions: Array[Vector3] = []
var opponent_home_positions: Array[Vector3] = []
var home_goalkeeper: CharacterBody3D
var opponent_tackle_timers: Array[float] = []
var goalkeeper: CharacterBody3D
var player_model: Node3D
var player_anim: AnimationPlayer
var player_skeleton: Skeleton3D
var action_bone_data: Array[Dictionary] = []
var crowd_arm_pivots: Array[Node3D] = []
var crowd_torso_nodes: Array[Node3D] = []
var crowd_torso_base_y: Array[float] = []
var crowd_arm_base_z: Array[float] = []
var crowd_clock := 0.0
var player_action_animation := ""
var player_action_timer := 0.0
var player_action_side := 1.0
var next_kick_side := 1.0
var ball_touch_anim_cooldown := 0.0
var player_action_pose_active := false
var match_over := false
var match_paused := false
var halftime_done := false
var halftime_break_time := 0.0
var career_goals := 0
var career_matches := 0
var career_xp := 0
var player_rating := 40
var match_shots := 0
var match_passes := 0
var match_dribbles := 0
var match_tackles := 0
var match_saves := 0
var match_offsides := 0

func _ready() -> void:
	_load_career()
	_build_world()
	_build_player()
	_build_opponents()
	_build_ball()
	_build_camera()
	_build_hud()
	_refresh_career_stats()

func _process(delta: float) -> void:
	_animate_crowd(delta)
	player_action_timer = maxf(0.0, player_action_timer - delta)
	if not match_over and not match_paused:
		if halftime_break_time > 0.0:
			halftime_break_time = maxf(0.0, halftime_break_time - delta)
			if halftime_break_time == 0.0:
				_show_action_message("انطلاق الشوط الثاني")
		else:
			match_time = maxf(0.0, match_time - delta)
			if not halftime_done and match_time <= MATCH_REAL_SECONDS * 0.5:
				halftime_done = true
				halftime_break_time = 2.5
				_show_action_message("نهاية الشوط الأول")
			if match_time <= 0.0:
				_finish_match()
	goal_message_time = maxf(0.0, goal_message_time - delta)
	if shot_charging:
		shot_charge = minf(1.0, shot_charge + delta * 0.72)
	var shot_bar := get_node_or_null("HUD/Bottom/ShotPower")
	if shot_bar:
		shot_bar.value = shot_charge * 100.0
	var shot_label := get_node_or_null("HUD/Bottom/ShotLabel")
	if shot_label:
		shot_label.text = "قوة التسديد %d%%" % int(shot_charge * 100.0)
	skill_cooldown = maxf(0.0, skill_cooldown - delta)
	skill_active_time = maxf(0.0, skill_active_time - delta)
	dribble_cooldown = maxf(0.0, dribble_cooldown - delta)
	dribble_active_time = maxf(0.0, dribble_active_time - delta)
	last_ball_touch_time = maxf(0.0, last_ball_touch_time - delta)
	boundary_restart_cooldown = maxf(0.0, boundary_restart_cooldown - delta)
	goalkeeper_dive_cooldown = maxf(0.0, goalkeeper_dive_cooldown - delta)
	home_goalkeeper_dive_cooldown = maxf(0.0, home_goalkeeper_dive_cooldown - delta)
	player_kick_cooldown = maxf(0.0, player_kick_cooldown - delta)
	kick_animation = maxf(0.0, kick_animation - delta * 2.8)
	var clock := get_node_or_null("HUD/Top/Clock")
	if clock:
		var game_seconds := int((MATCH_REAL_SECONDS - match_time) * GAME_MINUTES_PER_REAL_SECOND * 60.0)
		clock.text = "%02d:%02d" % [mini(90, game_seconds / 60), game_seconds % 60]
	var message := get_node_or_null("HUD/GoalMessage")
	if message:
		message.visible = goal_message_time > 0.0

func _physics_process(delta: float) -> void:
	if match_over or match_paused or halftime_break_time > 0.0 or not player:
		return
	var input_vector := move_input
	if input_vector.length() < 0.08:
		input_vector = Vector2(float(held["right"]) - float(held["left"]), float(held["down"]) - float(held["up"]))
	input_vector = input_vector.limit_length(1.0)
	var move_strength := clampf(input_vector.length(), 0.0, 1.0)
	# Map the touch stick to the camera's horizontal view so "up" always
	# means move into the space the player is looking at, even after orbiting.
	var camera_heading := (camera_pivot.rotation.y - PI) if camera_pivot else 0.0
	var direction := (Basis(Vector3.UP, camera_heading) * Vector3(input_vector.x, 0.0, input_vector.y)).normalized()
	var sprinting := sprint_held and direction.length() > 0.1 and stamina > 1.0
	var current_speed := SPRINT_SPEED if sprinting else MOVE_SPEED
	if skill_active_time > 0.0:
		current_speed = SPRINT_SPEED * 1.35
	if sprinting:
		stamina = maxf(0.0, stamina - 24.0 * delta)
	else:
		stamina = minf(100.0, stamina + 13.0 * delta)
	# Smooth acceleration and braking make touch movement feel less abrupt.
	var target_velocity := direction * current_speed * move_strength
	var horizontal_acceleration := 19.0 if move_strength > 0.08 else 23.0
	player.velocity.x = move_toward(player.velocity.x, target_velocity.x, horizontal_acceleration * delta)
	player.velocity.z = move_toward(player.velocity.z, target_velocity.z, horizontal_acceleration * delta)
	var stamina_label := get_node_or_null("HUD/Bottom/Stamina")
	if stamina_label:
		stamina_label.text = "اللياقة  %d%%" % int(stamina)
	var stamina_bar := get_node_or_null("HUD/Bottom/StaminaBar") as ProgressBar
	if stamina_bar:
		stamina_bar.value = stamina
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.24, 0.82, 0.42) if stamina > 55.0 else (Color(0.96, 0.72, 0.18) if stamina > 25.0 else Color(0.92, 0.24, 0.20))
		fill.set_corner_radius_all(6)
		stamina_bar.add_theme_stylebox_override("fill", fill)
	if not player.is_on_floor():
		player.velocity.y -= 22.0 * delta
	else:
		player.velocity.y = -0.2
	player.move_and_slide()
	_update_dribble_assist(delta, direction)
	_update_opponents(delta)
	ball_touch_anim_cooldown = maxf(0.0, ball_touch_anim_cooldown - delta)
	if direction.length() > 0.1:
		var facing_before_turn := -player.global_transform.basis.z
		var turn_angle := atan2(facing_before_turn.cross(direction).y, facing_before_turn.dot(direction))
		if absf(turn_angle) > 0.72 and player_action_timer <= 0.0:
			player_action_animation = "TurnLeft" if turn_angle > 0.0 else "TurnRight"
			player_action_side = -1.0 if turn_angle > 0.0 else 1.0
			player_action_timer = 0.30
		var target_rotation := atan2(-direction.x, -direction.z)
		player.rotation.y = lerp_angle(player.rotation.y, target_rotation, clampf(delta * 11.0, 0.0, 1.0))
		if ball and move_strength > 0.22 and player_action_timer <= 0.0 and ball_touch_anim_cooldown <= 0.0 and player.global_position.distance_to(ball.global_position) < 1.55:
			player_action_animation = "Touch"
			player_action_side = next_kick_side
			next_kick_side *= -1.0
			player_action_timer = 0.26
			ball_touch_anim_cooldown = 0.38
	var moving := move_strength > 0.12
	if moving:
		run_cycle += delta * 10.5
	else:
		run_cycle = lerpf(run_cycle, 0.0, delta * 5.0)
	if player_model == null:
		for i in range(leg_pivots.size()):
			var run_angle := sin(run_cycle + (PI if i == 1 else 0.0)) * (0.72 if moving else 0.035)
			var kick_angle := sin((1.0 - kick_animation) * PI) * 1.05 * kick_animation if i == 1 else 0.0
			leg_pivots[i].rotation.x = run_angle + kick_angle
		for i in range(arm_pivots.size()):
			arm_pivots[i].rotation.x = sin(run_cycle + (0.0 if i == 1 else PI)) * (0.48 if moving else 0.025)
	else:
		_update_real_player_animation(moving, sprinting)
	if camera_pivot:
		var camera_follow_weight := clampf(8.5 * delta, 0.0, 1.0)
		var camera_turn_weight := clampf(5.0 * delta, 0.0, 1.0)
		camera_pivot.global_position = camera_pivot.global_position.lerp(player.global_position + Vector3(0, 1.35, 0), camera_follow_weight)
		camera_pivot.rotation.y = lerp_angle(camera_pivot.rotation.y, player.rotation.y + PI + camera_yaw_offset, camera_turn_weight)
	_check_goal()

func _unhandled_input(event: InputEvent) -> void:
	# Drag anywhere on the gameplay view to orbit the follow camera on touch devices.
	if event is InputEventScreenDrag:
		camera_yaw_offset = wrapf(camera_yaw_offset - event.relative.x * 0.006, -PI, PI)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_yaw_offset = wrapf(camera_yaw_offset - event.relative.x * 0.006, -PI, PI)

func _mat(color: Color, roughness := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

func _box(parent: Node3D, name: String, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	parent.add_child(node)
	return node

func _make_grass_material() -> ShaderMaterial:
	# Fine procedural turf variation: avoids a flat plastic-looking pitch without
	# requiring a large external texture, and remains inexpensive on mobile GPUs.
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 turf_world_pos;
void vertex() {
	turf_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 cell = floor(turf_world_pos.xz * 3.2);
	float grain = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float fine_grain = fract(sin(dot(floor(turf_world_pos.xz * 19.0), vec2(269.5, 183.3))) * 24634.6345);
	float variation = (grain - 0.5) * 0.10 + (fine_grain - 0.5) * 0.045;
	vec3 deep = vec3(0.025, 0.19, 0.075);
	vec3 bright = vec3(0.075, 0.39, 0.15);
	ALBEDO = mix(deep, bright, clamp(0.55 + variation, 0.0, 1.0));
	ROUGHNESS = 0.94;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.69, 0.79)
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = environment
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.18
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 65.0
	add_child(sun)

	var grass := _make_grass_material()
	var stripe := _mat(Color(0.09, 0.39, 0.19))
	var white := _mat(Color(0.92, 0.95, 0.88))
	var dark := _mat(Color(0.025, 0.055, 0.075))
	_box(self, "Pitch", Vector3(FIELD_LENGTH, 0.25, FIELD_WIDTH), Vector3(0, -0.18, 0), grass)
	# Physical pitch collider: without this, the player and ball fall through the visual grass.
	var pitch_body := StaticBody3D.new()
	pitch_body.name = "PitchCollision"
	pitch_body.position = Vector3(0, -0.18, 0)
	var pitch_shape := CollisionShape3D.new()
	var pitch_box := BoxShape3D.new()
	pitch_box.size = Vector3(FIELD_LENGTH, 0.25, FIELD_WIDTH)
	pitch_shape.shape = pitch_box
	pitch_body.add_child(pitch_shape)
	add_child(pitch_body)
	for i in range(8):
		var x := -FIELD_LENGTH / 2.0 + (i + 0.5) * FIELD_LENGTH / 8.0
		_box(self, "MowingStripe", Vector3(FIELD_LENGTH / 8.0, 0.012, FIELD_WIDTH), Vector3(x, -0.045, 0), stripe if i % 2 == 0 else grass)
	# Touchlines and halfway line
	_box(self, "NearLine", Vector3(FIELD_LENGTH, 0.025, 0.12), Vector3(0, -0.035, FIELD_WIDTH/2), white)
	_box(self, "FarLine", Vector3(FIELD_LENGTH, 0.025, 0.12), Vector3(0, -0.035, -FIELD_WIDTH/2), white)
	_box(self, "LeftLine", Vector3(0.12, 0.025, FIELD_WIDTH), Vector3(-FIELD_LENGTH/2, -0.035, 0), white)
	_box(self, "RightLine", Vector3(0.12, 0.025, FIELD_WIDTH), Vector3(FIELD_LENGTH/2, -0.035, 0), white)
	_box(self, "Halfway", Vector3(0.10, 0.025, FIELD_WIDTH), Vector3(0, -0.035, 0), white)
	# Centre circle
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 3.8
	torus.outer_radius = 3.9
	ring.mesh = torus
	ring.rotation.x = PI / 2
	ring.position.y = -0.025
	ring.material_override = white
	add_child(ring)
	# Penalty boxes and goals
	for side in [-1.0, 1.0]:
		var gx: float = side * (FIELD_LENGTH / 2.0 - 0.25)
		_box(self, "PenaltyFront", Vector3(0.10, 0.025, 14.0), Vector3(side * (FIELD_LENGTH/2.0 - 5.5), -0.03, 0), white)
		_box(self, "PenaltyTop", Vector3(11.0, 0.025, 0.10), Vector3(side * (FIELD_LENGTH/2.0 - 5.5), -0.03, -7), white)
		_box(self, "PenaltyBottom", Vector3(11.0, 0.025, 0.10), Vector3(side * (FIELD_LENGTH/2.0 - 5.5), -0.03, 7), white)
		_build_goal(gx, white)
	# Stadium stands
	for side in [-1.0, 1.0]:
		var stand := _box(self, "Grandstand", Vector3(FIELD_LENGTH + 9, 5.5, 4.5), Vector3(0, 2.3, side * 16.2), dark)
		for row in range(4):
			_box(self, "StandTier", Vector3(FIELD_LENGTH + 9, 0.18, 4.5), Vector3(0, 0.4 + row * 1.25, side * 16.2), _mat(Color(0.07 + row*0.012, 0.12 + row*0.012, 0.18 + row*0.015)))
	_build_crowd()
	_build_stadium_details()
	# Floodlight towers
	for x in [-23.0, 23.0]:
		for z in [-15.0, 15.0]:
			var pole := _box(self, "FloodlightPole", Vector3(0.25, 13, 0.25), Vector3(x, 6.5, z), _mat(Color(0.24,0.27,0.3)))
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x, 13.0, z)
			lamp.light_color = Color(0.78, 0.88, 1.0)
			lamp.light_energy = 1.2
			lamp.omni_range = 22
			add_child(lamp)

	# Load the supplied stadium GLB as the architectural stadium shell.
	_try_load_stadium()

func _try_load_stadium() -> void:
	var stadium_path := "res://assets/environment/football-stadium.glb"
	if not ResourceLoader.exists(stadium_path):
		push_warning("Stadium GLB not found: " + stadium_path)
		return
	var packed := load(stadium_path) as PackedScene
	if packed == null:
		push_error("Stadium GLB could not be imported as a PackedScene: " + stadium_path)
		return
	var stadium := packed.instantiate() as Node3D
	if stadium == null:
		push_error("Stadium GLB root is not Node3D.")
		return
	stadium.name = "ImportedFootballStadium"
	stadium.scale = Vector3(0.35, 0.35, 0.35)
	stadium.position = Vector3(0.0, -0.18, 0.0)
	add_child(stadium)
	print("Imported stadium model loaded: ", stadium_path)

func _build_crowd() -> void:
	# Spectator silhouettes distributed across both long stands.
	var palette := [_mat(Color(0.78, 0.18, 0.12)), _mat(Color(0.92, 0.92, 0.86)), _mat(Color(0.12, 0.35, 0.72)), _mat(Color(0.95, 0.66, 0.12)), _mat(Color(0.12, 0.58, 0.38)), _mat(Color(0.16, 0.18, 0.24))]
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.12
	head_mesh.height = 0.24
	for side in [-1.0, 1.0]:
		for row in range(4):
			for col in range(45):
				var seat_x := -21.0 + col * 0.96
				var seat_y := 0.76 + row * 1.18
				var seat_z: float = side * (14.8 + float(row) * 0.12)
				var shirt_material: Material = palette[(col * 7 + row * 3 + int(side + 1.0)) % palette.size()]
				var torso := MeshInstance3D.new()
				var torso_mesh := CapsuleMesh.new()
				torso_mesh.radius = 0.17
				torso_mesh.height = 0.62
				torso.mesh = torso_mesh
				torso.position = Vector3(seat_x, seat_y, seat_z)
				torso.material_override = shirt_material
				add_child(torso)
				crowd_torso_nodes.append(torso)
				crowd_torso_base_y.append(seat_y)
				var spectator := MeshInstance3D.new()
				spectator.mesh = head_mesh
				spectator.position = Vector3(seat_x, seat_y + 0.43, seat_z)
				spectator.material_override = _mat(Color(0.62, 0.43, 0.31))
				add_child(spectator)
				# Raised arms give the stands a readable cheering silhouette.
				if (col + row * 3) % 7 == 0:
					for arm_side in [-1.0, 1.0]:
						var arm_pivot := Node3D.new()
						arm_pivot.position = Vector3(seat_x + arm_side * 0.23, seat_y + 0.66, seat_z)
						arm_pivot.rotation.z = arm_side * -0.48
						add_child(arm_pivot)
						var arm := MeshInstance3D.new()
						var arm_mesh := CapsuleMesh.new()
						arm_mesh.radius = 0.055
						arm_mesh.height = 0.52
						arm.mesh = arm_mesh
						arm.position.y = -0.24
						arm.material_override = shirt_material
						arm_pivot.add_child(arm)
						crowd_arm_pivots.append(arm_pivot)
						crowd_arm_base_z.append(arm_pivot.rotation.z)


func _animate_crowd(delta: float) -> void:
	crowd_clock += delta
	for i in range(crowd_arm_pivots.size()):
		var pivot := crowd_arm_pivots[i]
		var wave := sin(crowd_clock * 4.0 + float(i) * 0.37)
		pivot.rotation.x = wave * 0.28
		pivot.rotation.z = crowd_arm_base_z[i] + sin(crowd_clock * 2.2 + float(i) * 0.19) * 0.12
	for i in range(crowd_torso_nodes.size()):
		var torso := crowd_torso_nodes[i]
		var phase := crowd_clock * 2.4 + float(i) * 0.23
		torso.position.y = crowd_torso_base_y[i] + sin(phase) * 0.045

func _build_stadium_details() -> void:
	# Stadium architecture: roof canopy, steel trusses, LED advertising and a central scoreboard.
	var steel := _mat(Color(0.12, 0.16, 0.21), 0.48)
	var roof := _mat(Color(0.045, 0.075, 0.11), 0.62)
	var led := _mat(Color(0.02, 0.42, 0.62), 0.35)
	var board_red := _mat(Color(0.78, 0.08, 0.055), 0.42)
	for side in [-1.0, 1.0]:
		_box(self, "RoofCanopy", Vector3(FIELD_LENGTH + 13.0, 0.42, 7.2), Vector3(0, 7.15, side * 17.4), roof)
		for x in range(-22, 24, 4):
			_box(self, "RoofRib", Vector3(0.16, 3.0, 7.5), Vector3(float(x), 5.6, side * 17.4), steel)
		_box(self, "LEDPerimeterBoard", Vector3(FIELD_LENGTH + 1.0, 0.62, 0.22), Vector3(0, 0.42, side * 13.55), led)
		_box(self, "LowerSafetyBarrier", Vector3(FIELD_LENGTH + 1.0, 0.72, 0.18), Vector3(0, 0.05, side * 13.85), steel)
	# End-stand roof sections and a large stadium screen.
	for side in [-1.0, 1.0]:
		_box(self, "EndRoof", Vector3(7.0, 0.4, FIELD_WIDTH + 10.0), Vector3(side * 24.0, 7.0, 0), roof)
		_box(self, "EndRoofSupport", Vector3(0.3, 5.5, 0.3), Vector3(side * 24.0, 3.7, 0), steel)
	var screen_frame := _mat(Color(0.012, 0.025, 0.04), 0.3)
	_box(self, "ScoreboardFrame", Vector3(0.22, 3.2, 8.0), Vector3(0, 8.7, -19.2), screen_frame)
	_box(self, "ScoreboardScreen", Vector3(0.08, 2.65, 7.35), Vector3(0.14, 8.7, -19.2), led)
	# Team benches and technical area outside the near touchline.
	_box(self, "TechnicalArea", Vector3(12.0, 0.08, 2.0), Vector3(0, -0.02, 14.8), _mat(Color(0.18, 0.22, 0.25)))
	for x in [-4.5, -3.0, -1.5, 0.0, 1.5, 3.0, 4.5]:
		_box(self, "BenchSeat", Vector3(1.25, 0.12, 0.5), Vector3(x, 0.45, 15.1), _mat(Color(0.08, 0.14, 0.2)))
	# Corner flags.
	for x in [-FIELD_LENGTH / 2.0, FIELD_LENGTH / 2.0]:
		for z in [-FIELD_WIDTH / 2.0, FIELD_WIDTH / 2.0]:
			_box(self, "CornerFlagPole", Vector3(0.045, 1.45, 0.045), Vector3(x, 0.72, z), _mat(Color(0.9, 0.9, 0.86)))
			_box(self, "CornerFlagCloth", Vector3(0.48, 0.28, 0.035), Vector3(x + (0.22 if x < 0 else -0.22), 1.28, z), board_red)

func _build_goal(x: float, material: Material) -> void:
	for z in [-3.2, 3.2]:
		_box(self, "GoalPost", Vector3(0.18, 2.5, 0.18), Vector3(x, 1.15, z), material)
	_box(self, "GoalCrossbar", Vector3(0.18, 0.18, 6.4), Vector3(x, 2.4, 0), material)
	# Visible goal net lattice behind the goal line.
	var net_material := _mat(Color(0.78, 0.84, 0.88, 0.72), 0.9)
	var back_x := x + (1.25 if x > 0.0 else -1.25)
	for y_step in range(1, 9):
		var y := float(y_step) * 0.27
		_box(self, "GoalNetVertical", Vector3(0.035, 0.025, 6.35), Vector3(back_x, y, 0), net_material)
	for z_step in range(-11, 12):
		var z := float(z_step) * 0.27
		_box(self, "GoalNetHorizontal", Vector3(0.035, 2.25, 0.025), Vector3(back_x, 1.15, z), net_material)
	_box(self, "GoalNetRoof", Vector3(1.25, 0.035, 6.35), Vector3(x + (0.62 if x > 0.0 else -0.62), 2.42, 0), net_material)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(-7, 0.15, 0)
	add_child(player)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.88
	player.add_child(shape)
	var shirt := _mat(Color(0.94, 0.95, 0.91))
	var shorts := _mat(Color(0.06, 0.10, 0.18))
	var skin := _mat(Color(0.72, 0.48, 0.32))
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.40
	body_mesh.height = 1.18
	body.mesh = body_mesh
	body.position.y = 1.05
	body.material_override = shirt
	player.add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.23
	head_mesh.height = 0.46
	head.mesh = head_mesh
	head.position.y = 1.82
	head.material_override = skin
	player.add_child(head)
	# Articulated limbs with a procedural running cycle.
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.13
	leg_mesh.height = 0.76
	var sock_mat := _mat(Color(0.94, 0.95, 0.91))
	var boot_mat := _mat(Color(0.035, 0.045, 0.06), 0.38)
	for side in [-1.0, 1.0]:
		var leg_pivot := Node3D.new()
		leg_pivot.position = Vector3(side * 0.18, 0.73, 0)
		player.add_child(leg_pivot)
		leg_pivots.append(leg_pivot)
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.position.y = -0.28
		leg.material_override = shorts
		leg_pivot.add_child(leg)
		var sock := MeshInstance3D.new()
		var sock_mesh := CylinderMesh.new()
		sock_mesh.top_radius = 0.115
		sock_mesh.bottom_radius = 0.105
		sock_mesh.height = 0.36
		sock.mesh = sock_mesh
		sock.position.y = -0.61
		sock.material_override = sock_mat
		leg_pivot.add_child(sock)
		var boot := MeshInstance3D.new()
		var boot_mesh := BoxMesh.new()
		boot_mesh.size = Vector3(0.22, 0.13, 0.34)
		boot.mesh = boot_mesh
		boot.position = Vector3(0, -0.82, -0.06)
		boot.material_override = boot_mat
		leg_pivot.add_child(boot)
		var arm_pivot := Node3D.new()
		arm_pivot.position = Vector3(side * 0.43, 1.42, 0)
		arm_pivot.rotation.z = side * -0.18
		player.add_child(arm_pivot)
		arm_pivots.append(arm_pivot)
		var arm := MeshInstance3D.new()
		arm.mesh = leg_mesh
		arm.position.y = -0.31
		arm.material_override = skin
		arm_pivot.add_child(arm)
	_box(player, "ShirtNumberBacking", Vector3(0.27, 0.34, 0.025), Vector3(0, 1.12, -0.405), _mat(Color(0.10, 0.16, 0.24)))

	# Load the licensed rigged GLB shipped in the repository; keep the mannequin only as a fallback.
	_try_load_real_player()

func _try_load_real_player() -> void:
	# Prefer the rigged footballer (Idle/Walk/Run clips). Keep the realistic static
	# Mint model as a visual fallback only; it has no skeleton or animation data.
	var model_paths := [
		"res://assets/characters/footballer.glb",
		"res://assets/footballer_rigged.glb",
		"res://assets/mint_footballer.glb"
	]
	var model_path := ""
	for candidate in model_paths:
		if ResourceLoader.exists(candidate):
			model_path = candidate
			break
	if model_path == "":
		push_warning("No external footballer GLB found. Using the temporary placeholder.")
		return

	var packed := load(model_path) as PackedScene
	if packed == null:
		push_error("Player GLB could not be imported as a PackedScene: " + model_path)
		return
	player_model = packed.instantiate() as Node3D
	if player_model == null:
		push_error("Player GLB root is not Node3D: " + model_path)
		return

	player_model.name = "RealFootballer"
	player_model.position = Vector3.ZERO
	# The Vinish footballer is authored at real scale (1.8 m) facing +Z.
	# Rotate it so its chest faces the match direction (-Z) without distorting proportions.
	player_model.rotation.y = PI
	player_model.scale = Vector3.ONE
	player.add_child(player_model)
	_prepare_real_player_visuals(player_model)

	# Add the career shirt number to the back of the real skinned jersey.
	# This is a 3D label parented to the rigged character, so it follows the torso.
	var shirt_number := Label3D.new()
	shirt_number.name = "CareerShirtNumber"
	shirt_number.text = "10"
	shirt_number.font_size = 72
	shirt_number.pixel_size = 0.0025
	shirt_number.position = Vector3(0.0, 1.12, -0.185)
	shirt_number.rotation.y = PI
	shirt_number.modulate = Color(0.98, 0.98, 0.94)
	shirt_number.outline_size = 8
	shirt_number.outline_modulate = Color(0.08, 0.08, 0.08)
	player_model.add_child(shirt_number)

	# Keep the physics capsule, remove only the procedural visual placeholder.
	for child in player.get_children():
		if child != player_model and not (child is CollisionShape3D):
			child.queue_free()

	player_anim = player_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_cache_player_action_bones()
	if player_anim:
		print("Footballer animations: ", player_anim.get_animation_list())
		if not _play_player_clip("Idle"):
			_play_player_clip("Walk")
	else:
		push_warning("Player model loaded without AnimationPlayer. It will remain in its authored pose.")

func _prepare_real_player_visuals(model_root: Node3D) -> void:
	# Keep the original high-resolution albedo/normal maps and tune each PBR
	# surface for believable cloth, skin and footwear under the stadium lights.
	# Duplicate materials so team variants and shared GLB resources stay untouched.
	var mesh_nodes: Array[Node] = [model_root]
	while not mesh_nodes.is_empty():
		var current: Node = mesh_nodes.pop_back()
		if current is MeshInstance3D:
			var mesh_instance := current as MeshInstance3D
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if mesh_instance.mesh:
				for surface in range(mesh_instance.mesh.get_surface_count()):
					var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
					if source == null:
						continue
					var tuned := source.duplicate() as StandardMaterial3D
					var surface_name := (source.resource_name + " " + mesh_instance.name).to_lower()
					if surface_name.contains("skin") or surface_name.contains("face") or surface_name.contains("body"):
						tuned.roughness = 0.72
						tuned.metallic = 0.0
					elif surface_name.contains("boot") or surface_name.contains("shoe"):
						tuned.roughness = 0.48
						tuned.metallic = 0.04
					else:
						tuned.roughness = 0.84
						tuned.metallic = 0.0
					mesh_instance.set_surface_override_material(surface, tuned)
		for child in current.get_children():
			mesh_nodes.append(child)

func _find_player_clip(clip_name: String) -> StringName:
	if player_anim == null:
		return &""
	var wanted := clip_name.to_lower()
	var aliases := {
		"idle": ["idle", "stand", "breath"],
		"walk": ["walk", "walking"],
		"run": ["run", "running", "jog"],
		"kick": ["kick", "shoot", "shot"],
		"pass": ["pass", "kick", "walk"],
		"dribble": ["dribble", "run", "jog"],
		"tackle": ["tackle", "defend", "run"],
		"celebrate": ["celebrat", "victory", "goal", "cheer"]
	}
	var candidates: Array = aliases.get(wanted, [wanted])
	for animation_name in player_anim.get_animation_list():
		var normalized := String(animation_name).to_lower().get_file()
		for alias_name in candidates:
			if normalized.contains(String(alias_name)):
				return StringName(animation_name)
	return &""

func _find_action_clip(action_name: String) -> StringName:
	if player_anim == null:
		return &""
	var candidates: Array[String] = []
	match action_name:
		"KickRight":
			candidates = ["soccerkickright", "rightfootkick", "rightkick", "kickright", "soccerkick", "kick"]
		"KickLeft":
			candidates = ["soccerkickleft", "leftfootkick", "leftkick", "kickleft", "soccerkick", "kick"]
		"Dribble":
			candidates = ["soccerdribble", "dribble", "ballcontrol", "closecontrol"]
		"Touch":
			candidates = ["firsttouch", "balltouch", "soccertouch", "soccerdribble", "dribble"]
		"TurnLeft":
			candidates = ["turnleft", "leftturn", "pivotleft", "cutleft", "turn"]
		"TurnRight":
			candidates = ["turnright", "rightturn", "pivotright", "cutright", "turn"]
	for animation_name in player_anim.get_animation_list():
		var normalized := String(animation_name).to_lower().replace("_", "").replace("-", "").replace(" ", "")
		for candidate in candidates:
			if normalized.contains(candidate):
				return StringName(animation_name)
	return &""

func _play_player_clip(clip_name: String) -> bool:
	if player_anim == null:
		return false
	var clip := _find_player_clip(clip_name)
	if clip != &"":
		if player_anim.current_animation != clip or not player_anim.is_playing():
			player_anim.speed_scale = 1.0
			player_anim.play(clip, 0.16)
		return true
	# Keep locomotion graceful until real football action clips are supplied.
	if clip_name.to_lower() == "kick" or clip_name.to_lower() == "dribble" or clip_name.to_lower() == "tackle":
		return _play_player_clip("Run")
	if clip_name.to_lower() == "pass":
		return _play_player_clip("Walk")
	if clip_name.to_lower() == "celebrate":
		return _play_player_clip("Idle")
	return false

func _play_player_action_clip(action_name: String) -> bool:
	var clip := _find_action_clip(action_name)
	if clip == &"":
		return false
	var animation := player_anim.get_animation(clip)
	var target_duration := 0.78 if action_name.begins_with("Kick") else (0.58 if action_name == "Dribble" else 0.30)
	if player_anim.current_animation != clip or not player_anim.is_playing():
		player_anim.speed_scale = maxf(0.1, animation.length / target_duration)
		player_anim.play(clip, 0.06)
	return true

func _cache_player_action_bones() -> void:
	player_skeleton = player_model.find_child("Skeleton3D", true, false) as Skeleton3D
	if player_skeleton == null:
		push_warning("Rigged footballer has no Skeleton3D; procedural football actions are unavailable.")
		return
	action_bone_data.clear()
	for bone_index in range(player_skeleton.get_bone_count()):
		var bone_name := player_skeleton.get_bone_name(bone_index).to_lower().replace(" ", "").replace("_", "").replace("-", "")
		var side := 0.0
		if bone_name.contains("left") or bone_name.ends_with("l"):
			side = -1.0
		elif bone_name.contains("right") or bone_name.ends_with("r"):
			side = 1.0
		var kind := ""
		# Match common Mixamo, Rigify and generic humanoid naming conventions.
		if bone_name.contains("upleg") or bone_name.contains("upperleg") or bone_name.contains("thigh"):
			kind = "thigh"
		elif bone_name.contains("lowerleg") or bone_name.contains("calf") or bone_name.contains("shin") or bone_name.contains("leg"):
			kind = "calf"
		elif bone_name.contains("foot") or bone_name.contains("ankle"):
			kind = "foot"
		elif bone_name.contains("hips") or bone_name.contains("pelvis") or bone_name.contains("spine") or bone_name.contains("chest"):
			kind = "torso"
		elif bone_name.contains("upperarm") or bone_name.contains("shoulder") or bone_name.contains("arm"):
			kind = "arm"
		if kind != "":
			action_bone_data.append({"index": bone_index, "kind": kind, "side": side, "rest": player_skeleton.get_bone_pose_rotation(bone_index)})
	if action_bone_data.is_empty():
		push_warning("No recognizable humanoid leg/arm bones found for action animation.")

func _animate_player_action_skeleton() -> void:
	if player_skeleton == null or action_bone_data.is_empty():
		return
	var duration := 0.78 if player_action_animation.begins_with("Kick") else (0.58 if player_action_animation == "Dribble" else 0.30)
	var phase := clampf(1.0 - player_action_timer / duration, 0.0, 1.0)
	var swing := sin(phase * PI)
	for bone_data in action_bone_data:
		var index: int = bone_data["index"]
		var kind: String = bone_data["kind"]
		var side: float = bone_data["side"]
		var angle := 0.0
		var yaw := 0.0
		if player_action_animation.begins_with("Kick"):
			var kicking_leg := side == player_action_side
			if kind == "thigh" and kicking_leg:
				angle = -1.22 * swing
			elif kind == "calf" and kicking_leg:
				angle = 0.92 * swing
			elif kind == "foot" and kicking_leg:
				angle = -0.34 * swing
			elif kind == "thigh" and not kicking_leg:
				angle = 0.24 * swing
			elif kind == "calf" and not kicking_leg:
				angle = -0.12 * swing
			elif kind == "arm":
				angle = side * -0.30 * swing
			elif kind == "torso":
				yaw = -0.18 * swing
		elif player_action_animation == "Dribble":
			if kind == "thigh":
				angle = sin(phase * TAU * 1.65 + (PI if side < 0.0 else 0.0)) * 0.40
			elif kind == "calf":
				angle = maxf(0.0, sin(phase * TAU * 1.65 + (PI if side < 0.0 else 0.0))) * 0.48
			elif kind == "foot":
				angle = sin(phase * TAU * 1.65 + (PI if side < 0.0 else 0.0)) * 0.18
			elif kind == "arm":
				angle = sin(phase * TAU * 1.65 + (0.0 if side < 0.0 else PI)) * 0.24
		elif player_action_animation == "Touch":
			if side == player_action_side and kind == "thigh":
				angle = -0.42 * swing
			elif side == player_action_side and kind == "foot":
				angle = 0.32 * swing
			elif side != player_action_side and kind == "thigh":
				angle = 0.16 * swing
			elif kind == "arm":
				angle = side * -0.12 * swing
		elif player_action_animation == "TurnLeft" or player_action_animation == "TurnRight":
			if kind == "torso":
				yaw = player_action_side * 0.28 * swing
			elif kind == "thigh":
				angle = (0.30 if side == player_action_side else -0.20) * swing
			elif kind == "arm":
				angle = (0.22 if side == player_action_side else -0.22) * swing
		var rest: Quaternion = bone_data["rest"]
		var action_rotation := Quaternion(Vector3.RIGHT, angle) * Quaternion(Vector3.UP, yaw)
		player_skeleton.set_bone_pose_rotation(index, rest * action_rotation)

func _restore_player_action_pose() -> void:
	if player_skeleton == null:
		return
	for bone_data in action_bone_data:
		player_skeleton.set_bone_pose_rotation(bone_data["index"], bone_data["rest"])

func _update_real_player_animation(moving: bool, sprinting: bool) -> void:
	if player_anim == null:
		return
	if player_action_timer > 0.0 and player_action_animation != "":
		# Prefer imported football mocap clips when present on this exact rig.
		# The procedural pose remains a safe fallback for the current 17-bone GLB.
		if _play_player_action_clip(player_action_animation):
			player_action_pose_active = false
			return
		player_anim.stop()
		_animate_player_action_skeleton()
		player_action_pose_active = true
		return
	# Restore the cached bind pose even though AnimationPlayer was stopped during
	# the procedural action; checking is_playing() here would skip restoration.
	if player_action_pose_active:
		_restore_player_action_pose()
		player_action_pose_active = false
	# Clear imported-clip actions too; they do not set the procedural-pose flag.
	if player_action_animation != "":
		player_action_animation = ""
	if not moving:
		player_anim.speed_scale = 1.0
		_play_player_clip("Idle")
	elif sprinting:
		player_anim.speed_scale = lerpf(0.98, 1.28, clampf(move_input.length(), 0.0, 1.0))
		_play_player_clip("Run")
	else:
		player_anim.speed_scale = lerpf(0.78, 1.02, clampf(move_input.length(), 0.0, 1.0))
		_play_player_clip("Walk")

func _build_ball() -> void:
	ball = RigidBody3D.new()
	ball.name = "Football"
	ball.position = Vector3(-3.5, 0.55, 0)
	ball.mass = 0.45
	ball.linear_damp = 0.55
	ball.angular_damp = 0.4
	add_child(ball)
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.32
	collision.shape = sphere
	ball.add_child(collision)
	var visual := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.32
	sphere_mesh.height = 0.64
	visual.mesh = sphere_mesh
	visual.material_override = _mat(Color(0.96, 0.96, 0.9), 0.42)
	ball.add_child(visual)
	# Dark inset-style panels make the ball read as a football instead of a plain sphere.
	var panel_material := _mat(Color(0.035, 0.045, 0.055), 0.38)
	var panel_positions := [
		Vector3(0.0, 0.0, -0.305), Vector3(0.0, 0.0, 0.305),
		Vector3(0.29, 0.0, 0.0), Vector3(-0.29, 0.0, 0.0),
		Vector3(0.0, 0.29, 0.0), Vector3(0.0, -0.29, 0.0),
		Vector3(0.19, 0.19, 0.17), Vector3(-0.19, 0.19, -0.17),
		Vector3(0.19, -0.19, -0.17), Vector3(-0.19, -0.19, 0.17)
	]
	for panel_pos in panel_positions:
		var panel := MeshInstance3D.new()
		var panel_mesh := SphereMesh.new()
		panel_mesh.radius = 0.075
		panel_mesh.height = 0.045
		panel.mesh = panel_mesh
		panel.scale = Vector3(1.0, 0.55, 0.35)
		panel.position = panel_pos
		panel.rotation.y = atan2(panel_pos.x, panel_pos.z)
		panel.material_override = panel_material
		ball.add_child(panel)

func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.position = Vector3(-7, 1.35, 0)
	camera_pivot.rotation.y = PI
	add_child(camera_pivot)
	var spring := SpringArm3D.new()
	# A tighter, lower broadcast-follow view keeps the full controlled player
	# readable while showing more of the attacking lanes ahead.
	spring.spring_length = 6.0
	spring.margin = 0.16
	spring.rotation_degrees = Vector3(-13, 0, 0)
	camera_pivot.add_child(spring)
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 56
	cam.near = 0.06
	cam.far = 220.0
	spring.add_child(cam)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	# Compact broadcast scoreboard, matching the reference game's upper-left HUD.
	var top := HBoxContainer.new()
	top.name = "Top"
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.position = Vector2(18, 14)
	top.custom_minimum_size = Vector2(330, 48)
	top.add_theme_constant_override("separation", 10)
	var top_panel := PanelContainer.new()
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.015, 0.035, 0.075, 0.88)
	top_style.set_corner_radius_all(7)
	top_panel.add_theme_stylebox_override("panel", top_style)
	top.add_child(top_panel)
	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 9)
	top_panel.add_child(score_row)
	var home := Label.new()
	home.text = "  BLU  "
	home.add_theme_font_size_override("font_size", 17)
	home.add_theme_color_override("font_color", Color(0.55, 0.78, 1.0))
	score_row.add_child(home)
	var score_label := Label.new()
	score_label.name = "Score"
	score_label.text = "0  :  0"
	score_label.add_theme_font_size_override("font_size", 22)
	score_label.add_theme_color_override("font_color", Color.WHITE)
	score_row.add_child(score_label)
	var away := Label.new()
	away.text = "  RED  "
	away.add_theme_font_size_override("font_size", 17)
	away.add_theme_color_override("font_color", Color(1.0, 0.48, 0.42))
	score_row.add_child(away)
	var clock := Label.new()
	clock.name = "Clock"
	clock.text = "00:00"
	clock.add_theme_font_size_override("font_size", 20)
	clock.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(clock)
	layer.add_child(top)

	var pause_button := Button.new()
	pause_button.name = "PauseButton"
	pause_button.text = "Ⅱ"
	pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_button.position = Vector2(-68, 14)
	pause_button.custom_minimum_size = Vector2(52, 48)
	pause_button.add_theme_font_size_override("font_size", 23)
	pause_button.pressed.connect(_toggle_pause)
	layer.add_child(pause_button)

	var goal_message := Label.new()
	goal_message.name = "GoalMessage"
	goal_message.text = "GOAL!"
	goal_message.visible = false
	goal_message.set_anchors_preset(Control.PRESET_CENTER)
	goal_message.position = Vector2(-120, -65)
	goal_message.add_theme_font_size_override("font_size", 52)
	goal_message.add_theme_color_override("font_color", Color(1.0, 0.82, 0.18))
	layer.add_child(goal_message)

	# Large analog touch control replaces the tiny four-button D-pad.
	_build_virtual_joystick(layer)

	# Large round action controls on the right.
	var actions := GridContainer.new()
	actions.name = "ActionPad"
	actions.columns = 2
	actions.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.position = Vector2(-232, -350)
	actions.add_theme_constant_override("h_separation", 9)
	actions.add_theme_constant_override("v_separation", 9)
	layer.add_child(actions)
	var shoot := _make_action_button("تسديد", "◉", Vector2(104, 104))
	shoot.button_down.connect(_start_shot_charge)
	shoot.button_up.connect(_release_shot)
	actions.add_child(shoot)
	var sprint := _make_action_button("انطلاق", "➤", Vector2(104, 104))
	sprint.button_down.connect(func(): sprint_held = true)
	sprint.button_up.connect(func(): sprint_held = false)
	actions.add_child(sprint)
	var dribble := _make_action_button("مراوغة", "↝", Vector2(104, 104))
	dribble.pressed.connect(_dribble_move)
	actions.add_child(dribble)
	var defend := _make_action_button("دفاع", "🛡", Vector2(104, 104))
	defend.pressed.connect(_defend)
	actions.add_child(defend)
	var pass_button := _make_action_button("تمرير", "➜", Vector2(104, 104))
	pass_button.pressed.connect(_pass_ball)
	actions.add_child(pass_button)

	var bottom := HBoxContainer.new()
	bottom.name = "Bottom"
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 24
	bottom.offset_top = -30
	bottom.offset_right = -24
	bottom.offset_bottom = -8
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	layer.add_child(bottom)
	var stamina_label := Label.new()
	stamina_label.name = "Stamina"
	stamina_label.text = "اللياقة 100%"
	stamina_label.add_theme_font_size_override("font_size", 15)
	stamina_label.add_theme_color_override("font_color", Color.WHITE)
	bottom.add_child(stamina_label)
	var stamina_bar := ProgressBar.new()
	stamina_bar.name = "StaminaBar"
	stamina_bar.custom_minimum_size = Vector2(150, 12)
	stamina_bar.max_value = 100.0
	stamina_bar.value = 100.0
	stamina_bar.show_percentage = false
	var stamina_fill := StyleBoxFlat.new()
	stamina_fill.bg_color = Color(0.24, 0.82, 0.42)
	stamina_fill.set_corner_radius_all(6)
	stamina_bar.add_theme_stylebox_override("fill", stamina_fill)
	var stamina_track := StyleBoxFlat.new()
	stamina_track.bg_color = Color(0.035, 0.06, 0.09, 0.88)
	stamina_track.set_corner_radius_all(6)
	stamina_bar.add_theme_stylebox_override("background", stamina_track)
	bottom.add_child(stamina_bar)
	var shot_label := Label.new()
	shot_label.name = "ShotLabel"
	shot_label.text = "قوة التسديد 0%"
	shot_label.add_theme_font_size_override("font_size", 14)
	shot_label.add_theme_color_override("font_color", Color.WHITE)
	bottom.add_child(shot_label)
	var shot_bar := ProgressBar.new()
	shot_bar.name = "ShotPower"
	shot_bar.custom_minimum_size = Vector2(110, 12)
	shot_bar.max_value = 100.0
	shot_bar.show_percentage = false
	bottom.add_child(shot_bar)

	var result_panel := PanelContainer.new()
	result_panel.name = "MatchResult"
	result_panel.set_anchors_preset(Control.PRESET_CENTER)
	result_panel.position = Vector2(-230, -155)
	result_panel.custom_minimum_size = Vector2(460, 310)
	result_panel.visible = false
	layer.add_child(result_panel)
	var result_layout := VBoxContainer.new()
	result_layout.add_theme_constant_override("separation", 14)
	result_panel.add_child(result_layout)
	var result_title := Label.new()
	result_title.name = "ResultTitle"
	result_title.text = "انتهت المباراة"
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_title.add_theme_font_size_override("font_size", 30)
	result_layout.add_child(result_title)
	var result_score := Label.new()
	result_score.name = "ResultScore"
	result_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_score.add_theme_font_size_override("font_size", 26)
	result_layout.add_child(result_score)
	var result_stats := Label.new()
	result_stats.name = "ResultStats"
	result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_stats.add_theme_font_size_override("font_size", 18)
	result_layout.add_child(result_stats)
	var continue_button := Button.new()
	continue_button.text = "مباراة جديدة"
	continue_button.custom_minimum_size = Vector2(0, 54)
	continue_button.pressed.connect(_restart_match)
	result_layout.add_child(continue_button)

	var pause_panel := PanelContainer.new()
	pause_panel.name = "PauseMenu"
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.position = Vector2(-190, -150)
	pause_panel.custom_minimum_size = Vector2(380, 300)
	pause_panel.visible = false
	layer.add_child(pause_panel)
	var pause_layout := VBoxContainer.new()
	pause_layout.add_theme_constant_override("separation", 16)
	pause_panel.add_child(pause_layout)
	var pause_title := Label.new()
	pause_title.text = "المباراة متوقفة"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 28)
	pause_layout.add_child(pause_title)
	var career_stats := Label.new()
	career_stats.name = "CareerStats"
	career_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	career_stats.add_theme_font_size_override("font_size", 17)
	career_stats.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	pause_layout.add_child(career_stats)
	var resume_button := Button.new()
	resume_button.text = "متابعة المباراة"
	resume_button.custom_minimum_size = Vector2(0, 54)
	resume_button.pressed.connect(_toggle_pause)
	pause_layout.add_child(resume_button)
	var pause_restart := Button.new()
	pause_restart.text = "إعادة المباراة"
	pause_restart.custom_minimum_size = Vector2(0, 54)
	pause_restart.pressed.connect(_restart_match)
	pause_layout.add_child(pause_restart)

func _toggle_pause() -> void:
	if match_over:
		return
	match_paused = not match_paused
	var panel := get_node_or_null("HUD/PauseMenu")
	if panel:
		panel.visible = match_paused
	var pause_button := get_node_or_null("HUD/PauseButton")
	if pause_button:
		pause_button.text = "▶" if match_paused else "Ⅱ"

func _build_virtual_joystick(layer: CanvasLayer) -> void:
	# Large analog touch stick: drag anywhere inside the left pad to steer.
	joystick_base = Panel.new()
	joystick_base.name = "MoveJoystick"
	joystick_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick_base.position = Vector2(26, -220)
	joystick_base.custom_minimum_size = Vector2(196, 196)
	joystick_base.size = Vector2(196, 196)
	joystick_base.mouse_filter = Control.MOUSE_FILTER_STOP
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = Color(0.015, 0.045, 0.075, 0.54)
	base_style.border_color = Color(0.25, 0.72, 0.92, 0.92)
	base_style.set_border_width_all(3)
	base_style.set_corner_radius_all(98)
	joystick_base.add_theme_stylebox_override("panel", base_style)
	joystick_base.gui_input.connect(_on_joystick_gui_input)
	layer.add_child(joystick_base)
	joystick_knob = Panel.new()
	joystick_knob.name = "Stick"
	joystick_knob.position = Vector2(60, 60)
	joystick_knob.size = Vector2(76, 76)
	joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(0.08, 0.52, 0.72, 0.98)
	knob_style.border_color = Color(0.72, 0.94, 1.0, 1.0)
	knob_style.set_border_width_all(3)
	knob_style.set_corner_radius_all(38)
	joystick_knob.add_theme_stylebox_override("panel", knob_style)
	joystick_base.add_child(joystick_knob)

func _on_joystick_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			joystick_touch_id = event.index
			_set_joystick_from_global(event.position)
		elif joystick_touch_id == event.index:
			_reset_joystick()
	elif event is InputEventScreenDrag:
		if joystick_touch_id == event.index:
			_set_joystick_from_global(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			joystick_touch_id = -2
			_set_joystick_from_global(event.position)
		elif joystick_touch_id == -2:
			_reset_joystick()
	elif event is InputEventMouseMotion and joystick_touch_id == -2:
		_set_joystick_from_global(event.position)

func _set_joystick_from_global(global_point: Vector2) -> void:
	if joystick_base == null or joystick_knob == null:
		return
	var local_point: Vector2 = joystick_base.get_global_transform().affine_inverse() * global_point
	var center := joystick_base.size * 0.5
	var offset := (local_point - center).limit_length(joystick_radius)
	move_input = offset / joystick_radius
	joystick_knob.position = center - joystick_knob.size * 0.5 + offset
	held["left"] = move_input.x < -0.18
	held["right"] = move_input.x > 0.18
	held["up"] = move_input.y < -0.18
	held["down"] = move_input.y > 0.18

func _reset_joystick() -> void:
	joystick_touch_id = -1
	move_input = Vector2.ZERO
	for key in ["up", "down", "left", "right"]:
		held[key] = false
	if joystick_knob != null and joystick_base != null:
		joystick_knob.position = joystick_base.size * 0.5 - joystick_knob.size * 0.5

func _make_action_button(caption: String, symbol: String, button_size: Vector2) -> Button:
	var b := Button.new()
	b.text = symbol + "\n" + caption
	b.custom_minimum_size = button_size
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.025, 0.075, 0.12, 0.76)
	normal.border_color = Color(0.20, 0.78, 0.94, 0.95)
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(48)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.04, 0.30, 0.42, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", pressed)
	b.add_theme_stylebox_override("pressed", pressed)
	return b

func _add_pad_button(parent: GridContainer, caption: String, action: String) -> void:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(58, 58)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.035, 0.09, 0.15, 0.72) if caption != "" else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_color = Color(0.32, 0.78, 0.96, 0.88) if caption != "" else Color(0.0, 0.0, 0.0, 0.0)
	normal.set_border_width_all(2 if caption != "" else 0)
	normal.set_corner_radius_all(30)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.08, 0.32, 0.48, 0.96)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", pressed)
	b.add_theme_stylebox_override("pressed", pressed)
	if action != "":
		b.button_down.connect(func(): held[action] = true)
		b.button_up.connect(func(): held[action] = false)
	parent.add_child(b)


func _make_opponent(name: String, at: Vector3, keeper := false, kit_color: Color = Color(0.10, 0.28, 0.82)) -> CharacterBody3D:
	var actor := CharacterBody3D.new()
	actor.name = name
	actor.position = at
	add_child(actor)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.72
	collision.shape = capsule
	collision.position.y = 0.86
	actor.add_child(collision)
	# Use the same licensed, rigged human footballer for every outfield player and keeper.
	# Recolor only the kit surfaces so the two teams remain visually distinct.
	var rigged_scene := load("res://assets/characters/footballer.glb") as PackedScene
	if rigged_scene:
		var model := rigged_scene.instantiate() as Node3D
		if model:
			model.name = "RiggedFootballer"
			model.rotation.y = PI
			var height_variation := 0.90 + float(abs(name.hash()) % 9) * 0.01
			model.scale = Vector3.ONE * height_variation
			actor.add_child(model)
			_prepare_real_player_visuals(model)
			_apply_actor_kit(model, Color(0.95, 0.58, 0.08) if keeper else kit_color)
			var shirt_number := Label3D.new()
			shirt_number.name = "SquadNumber"
			shirt_number.text = str(1 + abs(name.hash()) % 99)
			shirt_number.font_size = 56
			shirt_number.pixel_size = 0.0025
			shirt_number.position = Vector3(0.0, 1.12, -0.185)
			shirt_number.rotation.y = PI
			shirt_number.modulate = Color(0.98, 0.98, 0.94)
			shirt_number.outline_size = 7
			shirt_number.outline_modulate = Color(0.08, 0.08, 0.08)
			model.add_child(shirt_number)
			var actor_anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if actor_anim:
				actor.set_meta("rigged_animation", actor_anim)
				if actor_anim.has_animation("Idle"):
					actor_anim.play("Idle")
			return actor
	# Procedural fallback if the rigged GLB cannot be imported.
	var kit := _mat(Color(0.95, 0.58, 0.08) if keeper else kit_color)
	var skin := _mat(Color(0.66, 0.43, 0.29))
	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.37
	torso_mesh.height = 1.05
	torso.mesh = torso_mesh
	torso.position.y = 1.02
	torso.material_override = kit
	actor.add_child(torso)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.21
	head_mesh.height = 0.42
	head.mesh = head_mesh
	head.position.y = 1.78
	head.material_override = skin
	actor.add_child(head)
	for side in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var leg_mesh := CapsuleMesh.new()
		leg_mesh.radius = 0.12
		leg_mesh.height = 0.72
		leg.mesh = leg_mesh
		leg.position = Vector3(side * 0.17, 0.34, 0.0)
		leg.material_override = _mat(Color(0.035, 0.055, 0.12))
		actor.add_child(leg)
		var arm := MeshInstance3D.new()
		arm.mesh = leg_mesh
		arm.position = Vector3(side * 0.43, 1.12, 0.0)
		arm.material_override = skin
		actor.add_child(arm)
	return actor

func _apply_actor_kit(model: Node3D, kit_color: Color) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source_material := mesh_instance.mesh.surface_get_material(surface) as StandardMaterial3D
			if source_material == null:
				continue
			var material_name := source_material.resource_name
			if material_name == "Kit_Red" or material_name == "Sock_Red" or surface == 4 or surface == 6:
				var team_material := source_material.duplicate() as StandardMaterial3D
				team_material.albedo_color = kit_color
				mesh_instance.set_surface_override_material(surface, team_material)

func _update_rigged_actor(actor: CharacterBody3D) -> void:
	if actor == null or not actor.has_meta("rigged_animation"):
		return
	var actor_anim := actor.get_meta("rigged_animation") as AnimationPlayer
	if actor_anim == null:
		return
	var desired_clip := "Run" if Vector2(actor.velocity.x, actor.velocity.z).length() > 0.45 else "Idle"
	if actor_anim.has_animation(desired_clip) and (not actor_anim.is_playing() or actor_anim.current_animation != desired_clip):
		actor_anim.play(desired_clip, 0.16)

func _build_opponents() -> void:
	# Full 11-v-11 formations: the career player plus ten teammates against ten rivals and a goalkeeper.
	var home_zones := [
		Vector3(-15.0, 0.15, 0.0),
		Vector3(-9.0, 0.15, -9.0), Vector3(-10.0, 0.15, -3.0), Vector3(-10.0, 0.15, 3.0), Vector3(-9.0, 0.15, 9.0),
		Vector3(-3.0, 0.15, -8.0), Vector3(-2.0, 0.15, -2.5), Vector3(-2.0, 0.15, 2.5), Vector3(-3.0, 0.15, 8.0),
		Vector3(5.0, 0.15, -3.5), Vector3(5.0, 0.15, 3.5)
	]
	var away_zones := [
		Vector3(15.0, 0.15, 0.0),
		Vector3(9.0, 0.15, -9.0), Vector3(10.0, 0.15, -3.0), Vector3(10.0, 0.15, 3.0), Vector3(9.0, 0.15, 9.0),
		Vector3(3.0, 0.15, -8.0), Vector3(2.0, 0.15, -2.5), Vector3(2.0, 0.15, 2.5), Vector3(3.0, 0.15, 8.0),
		Vector3(-5.0, 0.15, -3.5), Vector3(-5.0, 0.15, 3.5)
	]
	# Eleven per side including the controlled player and each goalkeeper:
	# nine AI teammates + the controlled player + home keeper against ten rivals + away keeper.
	for i in range(1, home_zones.size() - 1):
		teammate_home_positions.append(home_zones[i])
		teammates.append(_make_opponent("Teammate_%02d" % i, home_zones[i], false, Color(0.82, 0.055, 0.045)))
	for i in range(1, away_zones.size()):
		opponent_home_positions.append(away_zones[i])
		opponents.append(_make_opponent("Opponent_%02d" % i, away_zones[i], false, Color(0.10, 0.28, 0.82)))
		opponent_tackle_timers.append(0.0)
	home_goalkeeper = _make_opponent("Home_Goalkeeper", Vector3(-FIELD_LENGTH / 2.0 + 1.1, 0.15, 0.0), true)
	goalkeeper = _make_opponent("Opponent_Goalkeeper", Vector3(FIELD_LENGTH / 2.0 - 1.1, 0.15, 0.0), true)

func _update_opponents(delta: float) -> void:
	if not ball or not player:
		return
	var ball_pos := ball.global_position
	# Identify the closest rival so only one defender contests the loose ball.
	var closest_rival_index := -1
	var closest_rival_distance := INF
	for candidate_index in range(opponents.size()):
		var candidate_distance := Vector2(opponents[candidate_index].global_position.x - ball_pos.x, opponents[candidate_index].global_position.z - ball_pos.z).length()
		if candidate_distance < closest_rival_distance:
			closest_rival_distance = candidate_distance
			closest_rival_index = candidate_index
	for i in range(opponents.size()):
		var rival := opponents[i]
		opponent_tackle_timers[i] = maxf(0.0, opponent_tackle_timers[i] - delta)
		var home := opponent_home_positions[i]
		var home_z := home.z
		var home_x := home.x
		var target := Vector3(home_x, rival.global_position.y, home_z)
		# The nearest two defenders press; the rest keep their tactical shape.
		var press_radius := 9.5 if i < 3 else 4.8
		if rival.global_position.distance_to(ball_pos) < press_radius:
			target = Vector3(clampf(ball_pos.x - 1.25, 1.0, FIELD_LENGTH / 2.0 - 2.0), rival.global_position.y, clampf(ball_pos.z + (home_z * 0.12), -10.0, 10.0))
		var to_target := target - rival.global_position
		to_target.y = 0.0
		var speed := 4.7 if target.distance_to(Vector3(home_x, rival.global_position.y, home_z)) > 1.0 else 3.2
		if to_target.length() > 0.25:
			var move_dir := to_target.normalized()
			rival.velocity.x = move_dir.x * speed
			rival.velocity.z = move_dir.z * speed
			rival.rotation.y = atan2(-move_dir.x, -move_dir.z)
		else:
			rival.velocity.x = move_toward(rival.velocity.x, 0.0, 12.0 * delta)
			rival.velocity.z = move_toward(rival.velocity.z, 0.0, 12.0 * delta)
		rival.velocity.y = -0.2
		rival.move_and_slide()
		_update_rigged_actor(rival)
		# The closest defender chooses a shot, forward pass or controlled carry.
		var rival_ball_distance := Vector2(rival.global_position.x - ball_pos.x, rival.global_position.z - ball_pos.z).length()
		if i == closest_rival_index and opponent_tackle_timers[i] <= 0.0 and rival_ball_distance < 1.55:
			last_touch_team = "away"
			var target_goal := Vector3(-FIELD_LENGTH / 2.0 - 1.0, 0.48, clampf(ball_pos.z * 0.12, -2.0, 2.0))
			if ball_pos.x < -10.0:
				# Attempt a shot after entering the attacking third.
				var shot_dir := (target_goal - ball.global_position).normalized()
				ball.apply_central_impulse((shot_dir + Vector3.UP * 0.10).normalized() * 8.6)
			else:
				var receiver: CharacterBody3D = null
				var receiver_score := INF
				for teammate_index in range(opponents.size()):
					if teammate_index == i:
						continue
					var candidate := opponents[teammate_index]
					var forward_gap := rival.global_position.x - candidate.global_position.x
					var lane_distance := rival.global_position.distance_to(candidate.global_position)
					if forward_gap > 1.4 and lane_distance < 11.0 and lane_distance < receiver_score:
						receiver = candidate
						receiver_score = lane_distance
				if receiver != null and i % 3 == 0:
					var pass_dir := (receiver.global_position + receiver.velocity * 0.25 - ball.global_position).normalized()
					ball.apply_central_impulse((pass_dir + Vector3.UP * 0.045).normalized() * 6.4)
				else:
					var carry_dir := (target_goal - ball.global_position).normalized()
					ball.apply_central_impulse((carry_dir + Vector3.UP * 0.025).normalized() * 3.4)
			opponent_tackle_timers[i] = 1.05
	# Teammates support the attack, spread into passing lanes, and recover when possession is lost.
	for i in range(teammates.size()):
		var mate := teammates[i]
		var home := teammate_home_positions[i]
		var support_target := home
		if ball_pos.x < 5.0:
			support_target = Vector3(home.x + clampf(ball_pos.x * 0.22, -2.0, 2.0), home.y, home.z + clampf(ball_pos.z * 0.18, -1.8, 1.8))
		else:
			support_target = Vector3(home.x + 3.0, home.y, home.z * 0.78)
		var mate_delta := support_target - mate.global_position
		mate_delta.y = 0.0
		if mate_delta.length() > 0.3:
			var mate_dir := mate_delta.normalized()
			mate.velocity.x = mate_dir.x * 4.0
			mate.velocity.z = mate_dir.z * 4.0
			mate.rotation.y = atan2(-mate_dir.x, -mate_dir.z)
		else:
			mate.velocity.x = move_toward(mate.velocity.x, 0.0, 10.0 * delta)
			mate.velocity.z = move_toward(mate.velocity.z, 0.0, 10.0 * delta)
		mate.velocity.y = -0.2
		mate.move_and_slide()
		_update_rigged_actor(mate)
	# Home goalkeeper tracks the ball and guards the opposite goal.
	if home_goalkeeper:
		var home_target := Vector3(-FIELD_LENGTH / 2.0 + 1.1, home_goalkeeper.global_position.y, clampf(ball_pos.z * 0.65, -2.4, 2.4))
		var home_delta := home_target - home_goalkeeper.global_position
		home_delta.y = 0.0
		if home_delta.length() > 0.12:
			var home_dir := home_delta.normalized()
			home_goalkeeper.velocity.x = home_dir.x * 3.8
			home_goalkeeper.velocity.z = home_dir.z * 3.8
		else:
			home_goalkeeper.velocity.x = 0.0
			home_goalkeeper.velocity.z = 0.0
		# React to shots travelling toward the home goal, then parry away from danger.
		if home_goalkeeper_dive_cooldown <= 0.0 and ball_pos.x < -FIELD_LENGTH / 2.0 + 7.0 and ball.linear_velocity.x < -5.0 and absf(ball_pos.z - home_goalkeeper.global_position.z) < 3.8:
			var home_dive_side := signf(ball_pos.z - home_goalkeeper.global_position.z)
			if home_dive_side == 0.0:
				home_dive_side = 1.0
			home_goalkeeper.velocity.z += home_dive_side * 6.2
			home_goalkeeper.velocity.x += 1.6
			home_goalkeeper_dive_cooldown = 0.85
		home_goalkeeper.velocity.y = -0.2
		home_goalkeeper.move_and_slide()
		_update_rigged_actor(home_goalkeeper)
		if home_goalkeeper_dive_cooldown <= 0.0 and ball_pos.x < -FIELD_LENGTH / 2.0 + 4.0 and home_goalkeeper.global_position.distance_to(ball_pos) < 1.55 and ball.linear_velocity.length() > 2.0:
			ball.linear_velocity = Vector3(7.0, 2.0, 0.0)
			last_touch_team = "home"
			match_saves += 1
			home_goalkeeper_dive_cooldown = 0.7
	# Goalkeeper tracks the ball laterally and steps forward for close danger.
	if goalkeeper:
		var keeper_target := Vector3(FIELD_LENGTH / 2.0 - 1.1, goalkeeper.global_position.y, clampf(ball_pos.z * 0.72, -2.5, 2.5))
		if ball_pos.x > FIELD_LENGTH / 2.0 - 10.0:
			keeper_target.x = FIELD_LENGTH / 2.0 - 2.0
		var keeper_delta := keeper_target - goalkeeper.global_position
		keeper_delta.y = 0.0
		if keeper_delta.length() > 0.12:
			var keeper_dir := keeper_delta.normalized()
			goalkeeper.velocity.x = keeper_dir.x * 4.2
			goalkeeper.velocity.z = keeper_dir.z * 4.2
			goalkeeper.rotation.y = atan2(-keeper_dir.x, -keeper_dir.z)
		else:
			goalkeeper.velocity.x = 0.0
			goalkeeper.velocity.z = 0.0
		# React to a fast shot entering the six-yard area with a lateral dive.
		var ball_velocity := ball.linear_velocity
		if goalkeeper_dive_cooldown <= 0.0 and ball_pos.x > FIELD_LENGTH / 2.0 - 7.0 and ball_velocity.x > 5.0 and absf(ball_pos.z - goalkeeper.global_position.z) < 3.8:
			var dive_side := signf(ball_pos.z - goalkeeper.global_position.z)
			if dive_side == 0.0:
				dive_side = 1.0 if int(Time.get_ticks_msec() / 250) % 2 == 0 else -1.0
			goalkeeper.velocity.z += dive_side * 6.8
			goalkeeper.velocity.x -= 1.8
			goalkeeper_dive_cooldown = 0.85
		goalkeeper.velocity.y = -0.2
		goalkeeper.move_and_slide()
		_update_rigged_actor(goalkeeper)
		if goalkeeper_dive_cooldown <= 0.0 and ball_pos.x > FIELD_LENGTH / 2.0 - 4.0 and goalkeeper.global_position.distance_to(ball_pos) < 1.55 and ball.linear_velocity.length() > 2.0:
			ball.linear_velocity = Vector3(-7.0, 2.0, 0.0)
			last_touch_team = "away"
			match_saves += 1
			goalkeeper_dive_cooldown = 0.7

func _update_dribble_assist(delta: float, direction: Vector3) -> void:
	# Soft first-touch assistance: keep the ball playable in front of a moving player.
	if not ball or direction.length() < 0.1:
		return
	var offset := ball.global_position - player.global_position
	var horizontal_offset := Vector3(offset.x, 0.0, offset.z)
	var distance := horizontal_offset.length()
	if distance > 2.0 or offset.y > 1.15:
		return
	var forward := direction.normalized()
	if horizontal_offset.length() > 0.01 and horizontal_offset.normalized().dot(forward) < -0.15:
		return
	var desired_velocity := forward * (3.0 if sprint_held and stamina > 1.0 else 2.35)
	var blend := clampf(delta * 3.8, 0.0, 0.22)
	ball.linear_velocity.x = lerpf(ball.linear_velocity.x, desired_velocity.x, blend)
	ball.linear_velocity.z = lerpf(ball.linear_velocity.z, desired_velocity.z, blend)


func _start_shot_charge() -> void:
	if match_over or match_paused or halftime_break_time > 0.0:
		return
	shot_charging = true
	shot_charge = 0.12

func _release_shot() -> void:
	if not shot_charging:
		return
	shot_charging = false
	if match_over or match_paused or halftime_break_time > 0.0:
		shot_charge = 0.0
		return
	if not ball or not player:
		shot_charge = 0.0
		return
	if player.global_position.distance_to(ball.global_position) < 3.2 and player_kick_cooldown <= 0.0:
		# Aim toward the attacking goal, while retaining a little of the player's facing direction.
		var goal_point := Vector3(FIELD_LENGTH / 2.0 + 1.0, 0.55, clampf(ball.global_position.z * 0.12, -2.1, 2.1))
		var goal_direction := (goal_point - ball.global_position).normalized()
		var facing := -player.global_transform.basis.z
		var shot_direction := (goal_direction * 0.78 + facing * 0.22).normalized()
		kick_animation = 1.0
		player_action_side = next_kick_side
		next_kick_side *= -1.0
		player_action_animation = "KickRight" if player_action_side > 0.0 else "KickLeft"
		player_action_timer = 0.78
		var power := lerpf(7.0, KICK_POWER * 1.85, shot_charge)
		var lift := lerpf(0.08, 0.42, shot_charge)
		ball.apply_central_impulse((shot_direction + Vector3.UP * lift).normalized() * power)
		last_touch_team = "home"
		player_kick_cooldown = 0.42
		last_ball_touch_time = 0.3
		match_shots += 1
	else:
		_show_action_message("اقترب من الكرة للتسديد")
	shot_charge = 0.0

func _skill_move() -> void:
	if match_over or match_paused or halftime_break_time > 0.0 or skill_cooldown > 0.0 or not player:
		return
	var forward := -player.global_transform.basis.z
	var lateral := Vector3.ZERO
	if held["left"]:
		lateral = -player.global_transform.basis.x
	elif held["right"]:
		lateral = player.global_transform.basis.x
	else:
		lateral = player.global_transform.basis.x * (1.0 if int(Time.get_ticks_msec() / 500) % 2 == 0 else -1.0)
	player.velocity += (forward * 3.0 + lateral * 2.4)
	player_action_animation = "Dribble"
	player_action_side = next_kick_side
	player_action_timer = 0.58
	skill_active_time = 0.42
	skill_cooldown = 2.2
	if ball and player.global_position.distance_to(ball.global_position) < 2.4:
		ball.apply_central_impulse((forward + lateral * 0.55 + Vector3.UP * 0.08).normalized() * 4.2)
		last_touch_team = "home"
	var message := get_node_or_null("HUD/GoalMessage")
	if message:
		message.text = "مراوغة مهارية!"
		goal_message_time = 0.55

func _dribble_move() -> void:
	if match_over or match_paused or halftime_break_time > 0.0 or dribble_cooldown > 0.0 or not player or not ball:
		return
	var forward := -player.global_transform.basis.z
	var distance := player.global_position.distance_to(ball.global_position)
	if distance > 2.7:
		_show_action_message("اقترب من الكرة للمراوغة")
		return
	dribble_active_time = 0.55
	dribble_cooldown = 1.15
	match_dribbles += 1
	player_action_animation = "Dribble"
	player_action_side = next_kick_side
	player_action_timer = 0.58
	# A controlled close touch keeps the ball ahead of the player's stride.
	var touch_direction := (forward + Vector3.UP * 0.035).normalized()
	ball.apply_central_impulse(touch_direction * 2.7)
	last_touch_team = "home"
	last_ball_touch_time = 0.35
	_show_action_message("مراوغة بالكرة!")

func _show_action_message(message_text: String) -> void:
	var message := get_node_or_null("HUD/GoalMessage")
	if message:
		message.text = message_text
		goal_message_time = 0.7

func _defend() -> void:
	if match_over or match_paused or halftime_break_time > 0.0 or not player or not ball:
		return
	var nearest: CharacterBody3D = null
	var nearest_distance := 999.0
	for rival in opponents:
		var distance := player.global_position.distance_to(rival.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = rival
	if nearest != null and nearest_distance < 2.8:
		var tackle_direction := (player.global_position - nearest.global_position + Vector3(0, 0.12, 0)).normalized()
		ball.apply_central_impulse(tackle_direction * 7.2)
		last_touch_team = "home"
		nearest.velocity += tackle_direction * 2.0
		match_tackles += 1
		var message := get_node_or_null("HUD/GoalMessage")
		if message:
			message.text = "افتكاك الكرة!"
			goal_message_time = 0.65
	else:
		var message := get_node_or_null("HUD/GoalMessage")
		if message:
			message.text = "اقترب من الخصم للدفاع"
			goal_message_time = 0.65

func _is_offside(receiver: CharacterBody3D) -> bool:
	# The career team attacks toward +X. Check the receiver against the ball
	# and the second-last opponent at the instant the pass is released.
	if receiver.global_position.x <= 0.0 or receiver.global_position.x <= ball.global_position.x:
		return false
	var defender_positions: Array[float] = []
	for rival in opponents:
		defender_positions.append(rival.global_position.x)
	if goalkeeper:
		defender_positions.append(goalkeeper.global_position.x)
	if defender_positions.size() < 2:
		return false
	defender_positions.sort()
	var second_last_defender_x: float = defender_positions[defender_positions.size() - 2]
	return receiver.global_position.x > second_last_defender_x + 0.15

func _pass_ball() -> void:
	if match_over or match_paused or halftime_break_time > 0.0 or not ball or not player:
		return
	if player.global_position.distance_to(ball.global_position) < 3.2:
		var forward := -player.global_transform.basis.z
		var receiver: CharacterBody3D = null
		var best_distance := 999.0
		for mate in teammates:
			var to_mate := mate.global_position - player.global_position
			if to_mate.x > 0.5 and to_mate.length() < best_distance:
				best_distance = to_mate.length()
				receiver = mate
		var pass_direction := forward
		if receiver != null:
			if _is_offside(receiver):
				match_offsides += 1
				ball.global_position = receiver.global_position + Vector3(0.0, 0.45, 0.0)
				ball.linear_velocity = Vector3.ZERO
				ball.angular_velocity = Vector3.ZERO
				last_touch_team = "away"
				_show_action_message("تسلل! ركلة حرة للفريق الأزرق")
				return
			pass_direction = (receiver.global_position + receiver.velocity * 0.22 - ball.global_position).normalized()
		player_action_animation = "Pass"
		player_action_timer = 0.42
		_play_player_clip("Pass")
		ball.apply_central_impulse((pass_direction + Vector3(0, 0.10, 0)).normalized() * 6.2)
		last_touch_team = "home"
		last_ball_touch_time = 0.3
		match_passes += 1
	else:
		_show_action_message("اقترب من الكرة للتمرير")

func _check_goal() -> void:
	if not ball or goal_message_time > 0.0 or boundary_restart_cooldown > 0.0:
		return
	var p := ball.global_position
	if absf(p.z) <= 3.2 and p.y <= 2.6:
		if p.x > FIELD_LENGTH / 2.0 + 0.35:
			score += 1
			_register_goal("GOAL!  هدف رائع")
			return
		elif p.x < -FIELD_LENGTH / 2.0 - 0.35:
			conceded += 1
			_register_goal("GOAL!  هدف للفريق المنافس")
			return
	if absf(p.z) > FIELD_WIDTH / 2.0 + 0.55:
		var home_restart := last_touch_team == "away"
		var restart := Vector3(clampf(p.x, -FIELD_LENGTH / 2.0 + 1.0, FIELD_LENGTH / 2.0 - 1.0), 0.48, signf(p.z) * (FIELD_WIDTH / 2.0 - 0.65))
		_restart_from_boundary(restart, "رمية تماس للفريق %s" % ("الأحمر" if home_restart else "الأزرق"), home_restart)
	elif absf(p.x) > FIELD_LENGTH / 2.0 + 0.55:
		var attacking_right := p.x > 0.0
		var home_restart := (attacking_right and last_touch_team == "away") or (not attacking_right and last_touch_team == "home")
		var is_corner := (attacking_right and last_touch_team == "away") or (not attacking_right and last_touch_team == "home")
		var corner_z := signf(p.z)
		if corner_z == 0.0:
			corner_z = 1.0
		var restart_x := FIELD_LENGTH / 2.0 - 0.85 if attacking_right else -FIELD_LENGTH / 2.0 + 0.85
		var restart_z := corner_z * (FIELD_WIDTH / 2.0 - 0.85) if is_corner else clampf(p.z, -2.2, 2.2)
		var restart := Vector3(restart_x, 0.48, restart_z)
		var restart_text := "ركلة ركنية" if is_corner else "ركلة مرمى"
		_restart_from_boundary(restart, "%s للفريق %s" % [restart_text, "الأحمر" if home_restart else "الأزرق"], home_restart)

func _restart_from_boundary(at: Vector3, message_text: String, home_restart: bool) -> void:
	if not ball:
		return
	ball.global_position = at
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	boundary_restart_cooldown = 1.0
	if home_restart and player:
		player.global_position = at + Vector3(-1.15, 0.15, 0.0)
		player.velocity = Vector3.ZERO
		last_touch_team = "home"
	elif not home_restart and not opponents.is_empty():
		var nearest: CharacterBody3D = opponents[0]
		var nearest_distance := INF
		for rival in opponents:
			var distance := rival.global_position.distance_to(at)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = rival
		nearest.global_position = at + Vector3(1.15, 0.15, 0.0)
		nearest.velocity = Vector3.ZERO
		var restart_direction := Vector3(-signf(at.x), 0.12, 0.0)
		if restart_direction.x == 0.0:
			restart_direction = Vector3.LEFT
		ball.apply_central_impulse(restart_direction.normalized() * 5.2)
		last_touch_team = "away"
	_show_action_message(message_text)

func _register_goal(message_text: String) -> void:
	goal_message_time = 1.8
	player_action_animation = "Celebrate"
	player_action_timer = 1.8
	_play_player_clip("Celebrate")
	var message := get_node_or_null("HUD/GoalMessage")
	if message:
		message.text = message_text
	var score_label := get_node_or_null("HUD/Top/Score")
	if score_label:
		score_label.text = "   %d  -  %d   " % [score, conceded]
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.global_position = Vector3(-3.5, 0.55, 0)
	player.global_position = Vector3(-7.0, 0.15, 0)
	player.velocity = Vector3.ZERO

func _refresh_career_stats() -> void:
	var label := get_node_or_null("HUD/PauseMenu/CareerStats")
	if label:
		label.text = "ملف اللاعب  |  التقييم %d/99\nالمباريات %d  |  الأهداف %d\nنقاط الخبرة %d XP" % [player_rating, career_matches, career_goals, career_xp]

func _load_career() -> void:
	var save := ConfigFile.new()
	if save.load("user://career_save.cfg") != OK:
		return
	career_goals = int(save.get_value("career", "goals", 0))
	career_matches = int(save.get_value("career", "matches", 0))
	career_xp = int(save.get_value("career", "xp", 0))
	player_rating = int(save.get_value("career", "rating", 40))

func _save_career() -> void:
	var save := ConfigFile.new()
	save.set_value("career", "goals", career_goals)
	save.set_value("career", "matches", career_matches)
	save.set_value("career", "xp", career_xp)
	save.set_value("career", "rating", player_rating)
	var error := save.save("user://career_save.cfg")
	if error != OK:
		push_warning("Career save failed: %s" % error)

func _finish_match() -> void:
	if match_over:
		return
	match_over = true
	career_matches += 1
	career_goals += score
	var match_xp := 40 + score * 25
	if score > conceded:
		match_xp += 35
	elif score == conceded:
		match_xp += 15
	career_xp += match_xp
	player_rating = mini(99, 40 + int(career_xp / 120))
	_save_career()
	_refresh_career_stats()
	var panel := get_node_or_null("HUD/MatchResult")
	if panel:
		panel.visible = true
		panel.get_node("ResultScore").text = "%d  -  %d" % [score, conceded]
		panel.get_node("ResultStats").text = "تقييم اللاعب: %d/99\nالتسديدات: %d  |  التصديات: %d  |  التمريرات: %d\nالمراوغات: %d  |  الافتكاكات: %d  |  التسلل: %d\nخبرة المباراة: +%d XP\nإجمالي الخبرة: %d XP  |  أهداف المسيرة: %d" % [player_rating, match_shots, match_saves, match_passes, match_dribbles, match_tackles, match_offsides, match_xp, career_xp, career_goals]
	var title := panel.get_node_or_null("ResultTitle") if panel else null
	if title:
		title.text = "فوز مستحق!" if score > conceded else ("تعادل" if score == conceded else "انتهت المباراة")

func _restart_match() -> void:
	stamina = 100.0
	sprint_held = false
	score = 0
	conceded = 0
	match_time = MATCH_REAL_SECONDS
	match_over = false
	match_paused = false
	var pause_panel := get_node_or_null("HUD/PauseMenu")
	if pause_panel:
		pause_panel.visible = false
	var pause_button := get_node_or_null("HUD/PauseButton")
	if pause_button:
		pause_button.text = "Ⅱ"
	halftime_done = false
	halftime_break_time = 0.0
	stamina = 100.0
	match_shots = 0
	match_passes = 0
	match_dribbles = 0
	match_tackles = 0
	match_saves = 0
	match_offsides = 0
	last_touch_team = "home"
	boundary_restart_cooldown = 0.0
	shot_charge = 0.0
	shot_charging = false
	goal_message_time = 0.0
	player.global_position = Vector3(-7.0, 0.15, 0.0)
	player.velocity = Vector3.ZERO
	ball.global_position = Vector3(-3.5, 0.55, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	for i in range(opponents.size()):
		opponents[i].global_position = opponent_home_positions[i]
		opponents[i].velocity = Vector3.ZERO
	if goalkeeper:
		goalkeeper.global_position = Vector3(FIELD_LENGTH / 2.0 - 1.1, 0.15, 0.0)
		goalkeeper.velocity = Vector3.ZERO
	for i in range(teammates.size()):
		teammates[i].global_position = teammate_home_positions[i]
		teammates[i].velocity = Vector3.ZERO
	if home_goalkeeper:
		home_goalkeeper.global_position = Vector3(-FIELD_LENGTH / 2.0 + 1.1, 0.15, 0.0)
		home_goalkeeper.velocity = Vector3.ZERO
	var panel := get_node_or_null("HUD/MatchResult")
	if panel:
		panel.visible = false
	var score_label := get_node_or_null("HUD/Top/Score")
	if score_label:
		score_label.text = "   0  -  0   "
