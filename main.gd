extends Node2D

const W: float = 720.0
const H: float = 1280.0
const TOP: float = 70.0
const BOT: float = 1210.0
const LEFT: float = 40.0
const RIGHT: float = 680.0
const GOAL_L: float = 250.0
const GOAL_R: float = 470.0
const SPEED: float = 360.0
const MATCH_TIME: float = 90.0
const MATE_BASE = [Vector2(170, 820), Vector2(550, 820), Vector2(260, 1000), Vector2(460, 1000)]
const OPP_BASE = [Vector2(360, 110), Vector2(180, 250), Vector2(540, 250), Vector2(260, 420), Vector2(460, 420)]

var font: Font
var player: Vector2 = Vector2(360, 900)
var ball: Vector2 = Vector2(360, 800)
var ball_vel: Vector2 = Vector2.ZERO
var own: int = 0
var mates: Array = []
var opps: Array = []
var score: Array = [0, 0]
var time_left: float = MATCH_TIME
var touch_id: int = -1
var target: Vector2 = Vector2.ZERO
var has_target: bool = false
var cooldown: float = 0.0
var msg: String = ""
var msg_t: float = 0.0
var pass_btn: Rect2 = Rect2(W - 250.0, H - 190.0, 210.0, 110.0)
var shoot_btn: Rect2 = Rect2(40.0, H - 190.0, 210.0, 110.0)


func _ready() -> void:
	if FileAccess.file_exists("res://arabic.ttf"):
		font = load("res://arabic.ttf") as Font
	else:
		font = ThemeDB.fallback_font
	reset_kickoff()


func reset_kickoff() -> void:
	player = Vector2(W * 0.5, 900.0)
	ball = Vector2(W * 0.5, 800.0)
	ball_vel = Vector2.ZERO
	own = 0
	mates = MATE_BASE.duplicate()
	opps = OPP_BASE.duplicate()


func score_goal(team: int) -> void:
	score[team] = int(score[team]) + 1
	msg = "هدف!" if team == 0 else "هدف للخصم"
	msg_t = 3.0
	reset_kickoff()


func _physics_process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		msg = "انتهت المباراة %d - %d" % [int(score[0]), int(score[1])]
		msg_t = 4.0
		time_left = MATCH_TIME
		score = [0, 0]
		reset_kickoff()
	cooldown = max(0.0, cooldown - delta)
	msg_t = max(0.0, msg_t - delta)
	move_player(delta)
	update_ai(delta)
	update_ball(delta)
	queue_redraw()


func move_player(delta: float) -> void:
	var dir: Vector2 = Vector2.ZERO
	if has_target:
		dir = target - player
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if dir.length() > 4.0:
		player += dir.normalized() * min(SPEED * delta, dir.length())
	player.x = clamp(player.x, LEFT + 15.0, RIGHT - 15.0)
	player.y = clamp(player.y, TOP + 15.0, BOT - 15.0)


func update_ai(delta: float) -> void:
	var mchase: int = nearest(mates, ball)
	for i in mates.size():
		var mp: Vector2 = mates[i]
		if own == i + 1:
			mates[i] = mp.move_toward(Vector2(W * 0.5, TOP), SPEED * 0.8 * delta)
			if mp.y < 420.0 and randf() < 0.012:
				kick_from(own, Vector2(randf_range(GOAL_L + 25.0, GOAL_R - 25.0), TOP), 880.0)
			elif randf() < 0.004:
				kick_from(own, player, 480.0)
			continue
		var base: Vector2 = MATE_BASE[i]
		var goal: Vector2 = base + (ball - base) * 0.3
		if own == -1 and i == mchase:
			goal = ball
		mates[i] = mp.move_toward(goal, SPEED * 0.85 * delta)

	var ochase: int = nearest(opps, ball)
	for i in opps.size():
		var id: int = i + 10
		var op: Vector2 = opps[i]
		if i == 0:
			if own == id and randf() < 0.02:
				kick_from(id, Vector2(W * 0.5, BOT), 700.0)
			var keeper_x: float = clamp(ball.x, W * 0.5 - 120.0, W * 0.5 + 120.0)
			opps[0] = op.move_toward(Vector2(keeper_x, TOP + 30.0), SPEED * 0.9 * delta)
			continue
		if own == id:
			opps[i] = op.move_toward(Vector2(W * 0.5, BOT), SPEED * 0.8 * delta)
			if op.y > 800.0 and randf() < 0.012:
				kick_from(id, Vector2(randf_range(GOAL_L + 25.0, GOAL_R - 25.0), BOT), 880.0)
			elif randf() < 0.004:
				kick_from(id, opps[0], 480.0)
			continue
		var obase: Vector2 = OPP_BASE[i]
		var og: Vector2 = obase + (ball - obase) * 0.25
		if i == ochase:
			og = ball if own == -1 else player
		opps[i] = op.move_toward(og, SPEED * 0.85 * delta)


func update_ball(delta: float) -> void:
	if own == 0:
		ball = player + Vector2(0, -22)
		for i in opps.size():
			var op: Vector2 = opps[i]
			if op.distance_to(player) < 26.0 and randf() < 0.004:
				own = i + 10
				break
	elif own >= 10:
		var oc: Vector2 = opps[own - 10]
		ball = oc + Vector2(0, -18)
	elif own >= 1:
		var mc: Vector2 = mates[own - 1]
		ball = mc + Vector2(0, -18)
	else:
		ball += ball_vel * delta
		ball_vel *= max(0.0, 1.0 - 1.4 * delta)
		if ball_vel.length() < 8.0:
			ball_vel = Vector2.ZERO
		if ball.y <= TOP and ball.x > GOAL_L and ball.x < GOAL_R:
			score_goal(0)
			return
		if ball.y >= BOT and ball.x > GOAL_L and ball.x < GOAL_R:
			score_goal(1)
			return
		if ball.x < LEFT or ball.x > RIGHT or ball.y < TOP or ball.y > BOT:
			ball.x = clamp(ball.x, LEFT, RIGHT)
			ball.y = clamp(ball.y, TOP, BOT)
			ball_vel = Vector2.ZERO
		if cooldown <= 0.0:
			try_pickup()


func try_pickup() -> void:
	if player.distance_to(ball) < 30.0:
		own = 0
		return
	for i in mates.size():
		var mp: Vector2 = mates[i]
		if mp.distance_to(ball) < 26.0:
			own = i + 1
			return
	for i in opps.size():
		var op: Vector2 = opps[i]
		if op.distance_to(ball) < 26.0:
			own = i + 10
			return


func pos_of(id: int) -> Vector2:
	if id == 0:
		return player
	if id >= 10:
		var oc: Vector2 = opps[id - 10]
		return oc
	var mc: Vector2 = mates[id - 1]
	return mc


func kick_from(id: int, to: Vector2, power: float) -> void:
	var from: Vector2 = pos_of(id)
	var dir: Vector2 = (to - from).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(0, -1)
	ball = from + dir * 30.0
	ball_vel = dir * power
	own = -1
	cooldown = 0.3


func kick_pass() -> void:
	if own != 0:
		return
	var best: int = -1
	var bd: float = 99999.0
	for i in mates.size():
		var mp: Vector2 = mates[i]
		var d: float = mp.distance_to(player)
		if d > 60.0 and d < bd:
			bd = d
			best = i
	if best == -1:
		kick_from(0, player + Vector2(0, -300), 480.0)
	else:
		var bt: Vector2 = mates[best]
		kick_from(0, bt, 520.0)


func kick_shoot() -> void:
	if own != 0:
		return
	kick_from(0, Vector2(randf_range(GOAL_L + 25.0, GOAL_R - 25.0), TOP), 980.0)


func nearest(arr: Array, p: Vector2) -> int:
	var best: int = -1
	var bd: float = 99999.0
	for i in arr.size():
		var q: Vector2 = arr[i]
		var d: float = q.distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if pass_btn.has_point(e.position):
				kick_pass()
				return
			if shoot_btn.has_point(e.position):
				kick_shoot()
				return
			touch_id = e.index
			target = e.position
			has_target = true
		elif e.index == touch_id:
			has_target = false
			touch_id = -1
	elif e is InputEventScreenDrag and e.index == touch_id:
		target = e.position
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_X:
			kick_pass()
		elif e.keycode == KEY_Z:
			kick_shoot()


func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("#1b7a3a"))
	for i in 12:
		if i % 2 == 0:
			draw_rect(Rect2(0, TOP + i * (BOT - TOP) / 12.0, W, (BOT - TOP) / 12.0), Color("#218c41"))
	var line: Color = Color(1, 1, 1, 0.9)
	draw_rect(Rect2(LEFT, TOP, RIGHT - LEFT, BOT - TOP), line, false, 4.0)
	draw_line(Vector2(LEFT, H * 0.5), Vector2(RIGHT, H * 0.5), line, 4.0)
	draw_arc(Vector2(W * 0.5, H * 0.5), 90.0, 0.0, TAU, 64, line, 4.0)
	draw_rect(Rect2(GOAL_L - 120.0, TOP, 340.0, 150.0), line, false, 4.0)
	draw_rect(Rect2(GOAL_L - 120.0, BOT - 150.0, 340.0, 150.0), line, false, 4.0)
	draw_rect(Rect2(GOAL_L, TOP - 16.0, GOAL_R - GOAL_L, 16.0), Color.WHITE)
	draw_rect(Rect2(GOAL_L, BOT, GOAL_R - GOAL_L, 16.0), Color.WHITE)
	for m in mates:
		var mp: Vector2 = m
		player_dot(mp, Color("#2ecc71"), false)
	for o in opps:
		var op: Vector2 = o
		player_dot(op, Color("#e74c3c"), false)
	player_dot(player, Color("#f5c542"), true)
	draw_circle(ball, 12.0, Color.WHITE)
	draw_arc(ball, 12.0, 0.0, TAU, 20, Color.BLACK, 2.0)
	button(pass_btn, "تمرير")
	button(shoot_btn, "تسديد")
	draw_rect(Rect2(W * 0.5 - 150.0, 8.0, 300.0, 56.0), Color(0, 0, 0, 0.6))
	var clock: String = "%d - %d    %02d:%02d" % [int(score[0]), int(score[1]), int(time_left) / 60, int(time_left) % 60]
	draw_string(font, Vector2(W * 0.5 - 140.0, 48.0), clock, HORIZONTAL_ALIGNMENT_CENTER, 280.0, 34, Color.WHITE)
	if msg_t > 0.0:
		draw_string(font, Vector2(0, H * 0.5 - 40.0), msg, HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color.YELLOW)


func player_dot(p: Vector2, col: Color, hl: bool) -> void:
	draw_circle(p + Vector2(0, 6), 20.0, Color(0, 0, 0, 0.3))
	draw_circle(p, 20.0, col)
	var border: Color = Color.WHITE if hl else Color(0, 0, 0, 0.6)
	draw_arc(p, 20.0, 0.0, TAU, 24, border, 2.5)


func button(r: Rect2, label: String) -> void:
	draw_rect(r, Color(0.96, 0.76, 0.26, 0.9))
	draw_string(font, r.position + Vector2(0, r.size.y * 0.62), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 38, Color.BLACK)
