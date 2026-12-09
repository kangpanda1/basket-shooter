extends Node2D

const W := 720.0
const H := 1280.0
const BALL_R := 34.0
const LAUNCH := Vector2(360.0, 1140.0)
const RIM_Y := 240.0
const RIM_HALF := 70.0
const KICK := 4.2
const MAX_SPEED := 2400.0
const GRAV := 980.0 * 1.4

var ball: RigidBody2D
var hoop_x := 360.0
var rim_area: Area2D
var score := 0
var best := 0
var combo := 0
var aiming := false
var flying := false
var flight_time := 0.0
var rim_touched := false
var scored_flight := false
var drag_start := Vector2.ZERO
var drag_cur := Vector2.ZERO
var popup_text := ""
var popup_alpha := 0.0
var trail: Array = []
var ui_score: Label
var ui_best: Label
var ui_combo: Label
var ui_popup: Label
var ui_hint: Label

func _ready() -> void:
	randomize()
	_build_walls()
	_build_ball()
	_build_hoop()
	_build_ui()
	_load_best()
	_respawn(false)

func _build_ball() -> void:
	ball = RigidBody2D.new()
	ball.name = "Ball"
	ball.collision_layer = 1
	ball.collision_mask = 2 | 4
	ball.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
	ball.can_sleep = false
	ball.contact_monitor = true
	ball.max_contacts_reported = 4
	ball.body_entered.connect(_on_ball_hit)
	var outline := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(40):
		var a := TAU * i / 40.0
		pts.append(Vector2(BALL_R + 3.0, 0.0).rotated(a))
	outline.polygon = pts
	outline.color = Color("#7a3410")
	ball.add_child(outline)
	var body := Polygon2D.new()
	var pts2 := PackedVector2Array()
	for i in range(40):
		var a := TAU * i / 40.0
		pts2.append(Vector2(BALL_R, 0.0).rotated(a))
	body.polygon = pts2
	body.color = Color("#f07f2e")
	ball.add_child(body)
	var seam := Line2D.new()
	seam.points = PackedVector2Array([Vector2(-BALL_R, 0), Vector2(BALL_R, 0)])
	seam.width = 4.0
	seam.default_color = Color("#7a3410")
	ball.add_child(seam)
	var seam2 := Line2D.new()
	seam2.points = PackedVector2Array([Vector2(0, -BALL_R), Vector2(0, BALL_R)])
	seam2.width = 4.0
	seam2.default_color = Color("#7a3410")
	ball.add_child(seam2)
	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = BALL_R
	shape.shape = c
	ball.add_child(shape)
	add_child(ball)

func _build_walls() -> void:
	for side in [[-20.0, H / 2.0], [W + 20.0, H / 2.0]]:
		var w := StaticBody2D.new()
		w.collision_layer = 4
		w.collision_mask = 0
		var cs := CollisionShape2D.new()
		var r := RectangleShape2D.new()
		r.size = Vector2(40.0, H * 2.0)
		cs.shape = r
		w.add_child(cs)
		w.position = Vector2(side[0], side[1])
		add_child(w)

func _build_hoop() -> void:
	hoop_x = 360.0
	for x_off in [-RIM_HALF, RIM_HALF]:
		var peg := StaticBody2D.new()
		peg.collision_layer = 2
		peg.collision_mask = 0
		var cs := CollisionShape2D.new()
		var c := CircleShape2D.new()
		c.radius = 9.0
		cs.shape = c
		peg.add_child(cs)
		peg.position = Vector2(x_off, 0)
		peg.add_to_group("rimpeg")
		peg.set_meta("hx", 0.0)
		add_child(peg)
		peg.position = Vector2(360.0 + x_off, RIM_Y)
	# keep pegs parented for easy moving
	for p in get_tree().get_nodes_in_group("rimpeg"):
		pass
	rim_area = Area2D.new()
	rim_area.collision_layer = 0
	rim_area.collision_mask = 1
	rim_area.monitoring = true
	var acs := CollisionShape2D.new()
	var ar := RectangleShape2D.new()
	ar.size = Vector2(RIM_HALF * 2.0 - 18.0, 10.0)
	acs.shape = ar
	acs.position = Vector2(0, 4)
	rim_area.add_child(acs)
	rim_area.position = Vector2(360.0, RIM_Y)
	rim_area.body_entered.connect(_on_score_body)
	add_child(rim_area)

func _move_hoop() -> void:
	hoop_x = randf_range(130.0, 590.0)
	rim_area.position = Vector2(hoop_x, RIM_Y)
	var i := 0
	for p in get_tree().get_nodes_in_group("rimpeg"):
		p.position = Vector2(hoop_x + (RIM_HALF if i == 1 else -RIM_HALF), RIM_Y)
		i += 1

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui_score = _mk_label(layer, 72, Color.WHITE, Vector2(0, 40), Vector2(W, 90), HORIZONTAL_ALIGNMENT_CENTER)
	ui_best = _mk_label(layer, 30, Color(1, 1, 1, 0.65), Vector2(16, 16), Vector2(240, 40), HORIZONTAL_ALIGNMENT_LEFT)
	ui_combo = _mk_label(layer, 34, Color("#ffd76a"), Vector2(0, 130), Vector2(W, 44), HORIZONTAL_ALIGNMENT_CENTER)
	ui_popup = _mk_label(layer, 58, Color("#9ff2a0"), Vector2(0, 420), Vector2(W, 70), HORIZONTAL_ALIGNMENT_CENTER)
	ui_hint = _mk_label(layer, 26, Color(1, 1, 1, 0.5), Vector2(0, H - 200.0), Vector2(W, 40), HORIZONTAL_ALIGNMENT_CENTER)
	ui_hint.text = "Tarik lalu lepas buat nembak"
	_update_ui()

func _mk_label(layer: CanvasLayer, size: int, col: Color, pos: Vector2, sz: Vector2, align: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	layer.add_child(l)
	return l

func _load_best() -> void:
	var f := FileAccess.open("user://best.save", FileAccess.READ)
	if f:
		best = f.get_32()

func _save_best() -> void:
	var f := FileAccess.open("user://best.save", FileAccess.WRITE)
	if f:
		f.store_32(best)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not flying and not aiming:
			aiming = true
			drag_start = event.position
			drag_cur = drag_start
		elif not event.pressed and aiming:
			_launch()
	elif event is InputEventScreenDrag and aiming:
		drag_cur = event.position

func _launch_vel() -> Vector2:
	var drag := drag_start - drag_cur
	if drag.length() < 40.0:
		return Vector2.ZERO
	var v := drag * KICK
	return v.limit_length(MAX_SPEED)

func _launch() -> void:
	aiming = false
	var v := _launch_vel()
	if v == Vector2.ZERO:
		return
	ball.freeze = false
	ball.linear_velocity = v
	ball.angular_velocity = clampf(v.x * 0.006, -8.0, 8.0)
	flying = true
	flight_time = 0.0
	rim_touched = false
	scored_flight = false
	ui_hint.text = ""

func _respawn(move_hoop: bool) -> void:
	if move_hoop:
		_move_hoop()
	ball.freeze = true
	ball.linear_velocity = Vector2.ZERO
	ball.rotation = 0.0
	ball.position = LAUNCH
	flying = false
	trail.clear()

func _on_ball_hit(body: Node) -> void:
	if body.is_in_group("rimpeg"):
		rim_touched = true

func _on_score_body(body: Node2D) -> void:
	if body != ball or scored_flight or not flying:
		return
	if ball.linear_velocity.y <= 30.0:
		return
	scored_flight = true
	var pts := 1
	if not rim_touched:
		pts += 1
		_show_popup("SWISH! +2")
	else:
		_show_popup("+1")
	combo += 1
	score += pts
	if score > best:
		best = score
		_save_best()
	_update_ui()
	await get_tree().create_timer(0.55).timeout
	_respawn(true)

func _show_popup(t: String) -> void:
	popup_text = t
	popup_alpha = 1.0

func _update_ui() -> void:
	ui_score.text = str(score)
	ui_best.text = "Best %d" % best
	ui_combo.text = "Combo %d" % combo if combo >= 2 else ""

func _process(delta: float) -> void:
	if flying:
		flight_time += delta
		if flight_time > 0.03:
			trail.append({"p": ball.position, "life": 0.3})
			flight_time = 0.0
		if ball.position.y > H + 160.0:
			combo = 0
			_show_popup("MISS")
			_update_ui()
			_respawn(true)
	for t in trail:
		t["life"] -= delta
	trail = trail.filter(func(t): return t["life"] > 0.0)
	if popup_alpha > 0.0:
		popup_alpha = maxf(popup_alpha - delta * 1.6, 0.0)
	ui_popup.text = popup_text
	ui_popup.modulate.a = popup_alpha
	queue_redraw()

func _draw() -> void:
	# background gradient
	var top := Color("#22355e")
	var bottom := Color("#0c1220")
	for i in range(24):
		var y0 := H * i / 24.0
		var c := top.lerp(bottom, float(i) / 23.0)
		draw_rect(Rect2(0, y0, W, H / 24.0 + 1.0), c)
	# floor band
	draw_rect(Rect2(0, H - 90.0, W, 90.0), Color("#2b2036"))
	draw_rect(Rect2(0, H - 90.0, W, 6.0), Color("#e05c3a"))
	# launch pad
	draw_circle(LAUNCH, 46.0, Color(1, 1, 1, 0.07))
	draw_arc(LAUNCH, 46.0, 0, TAU, 40, Color(1, 1, 1, 0.25), 2.0)
	# trail
	for t in trail:
		var a: float = clampf(t["life"] / 0.3, 0.0, 1.0)
		draw_circle(t["p"], BALL_R * 0.55 * a, Color(1.0, 0.55, 0.2, a * 0.35))
	# hoop visuals
	var hx := rim_area.position.x
	# backboard
	draw_rect(Rect2(hx + RIM_HALF - 4.0, RIM_Y - 170.0, 16.0, 175.0), Color("#e8ecf5"))
	draw_rect(Rect2(hx + RIM_HALF - 4.0, RIM_Y - 170.0, 16.0, 175.0), Color("#9aa7bd"), false, 3.0)
	# net
	for i in range(6):
		var fx := hx - RIM_HALF + (RIM_HALF * 2.0) * i / 5.0
		var tx := hx - 34.0 + 68.0 * i / 5.0
		draw_line(Vector2(fx, RIM_Y + 4.0), Vector2(tx, RIM_Y + 78.0), Color(1, 1, 1, 0.55), 3.0)
	draw_line(Vector2(hx - 34.0, RIM_Y + 78.0), Vector2(hx + 34.0, RIM_Y + 78.0), Color(1, 1, 1, 0.4), 3.0)
	# rim
	draw_line(Vector2(hx - RIM_HALF, RIM_Y), Vector2(hx + RIM_HALF, RIM_Y), Color("#ff5a2e"), 9.0)
	# aim preview
	if aiming:
		var v := _launch_vel()
		if v != Vector2.ZERO:
			var pts: Array[Vector2] = []
			var p := ball.position
			var step := 0.055
			for i in range(16):
				var t := step * (i + 1)
				pts.append(ball.position + Vector2(v.x * t, v.y * t + 0.5 * GRAV * t * t))
			for i in range(pts.size()):
				var a := 1.0 - float(i) / pts.size()
				draw_circle(pts[i], 9.0 - i * 0.3, Color(1, 1, 1, 0.5 * a))
			draw_line(drag_start, drag_cur, Color(1, 1, 1, 0.3), 4.0)
