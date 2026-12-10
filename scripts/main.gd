extends Node2D

## Basket Shooter: flick free-throw arcade. Godot 4.3, art digambar via kode.

const W := 720.0
const H := 1280.0
const BALL_R := 34.0
const LAUNCH := Vector2(360.0, 1140.0)
const RIM_Y := 240.0
const RIM_HALF := 70.0
const KICK := 4.2
const MAX_SPEED := 2400.0
const GRAV := 980.0 * 1.4
const COLOR_BG_TOP := Color("#2b4a7a")
const COLOR_BG_BOT := Color("#0c1220")
const COLOR_FLOOR := Color("#2b2036")
const COLOR_ACCENT := Color("#e05c3a")
const COLOR_RIM := Color("#ff5a2e")
const COLOR_BALL := Color("#f07f2e")
const COLOR_SEAM := Color("#7a3410")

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
var stars: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var ui_score: Label
var ui_best: Label
var ui_combo: Label
var ui_popup: Label
var ui_hint: Label
var run_time := 0.0

func _ready() -> void:
	randomize()
	_make_stars()
	_build_walls()
	_build_ball()
	_build_hoop()
	_build_ui()
	_load_best()
	_respawn(false)

func _make_stars() -> void:
	for i in range(42):
		stars.append({
			"p": Vector2(randf_range(0.0, W), randf_range(30.0, 700.0)),
			"s": randf_range(1.2, 3.0),
			"t": randf_range(0.0, TAU),
		})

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
	outline.color = COLOR_SEAM
	ball.add_child(outline)
	var body := Polygon2D.new()
	var pts2 := PackedVector2Array()
	for i in range(40):
		var a := TAU * i / 40.0
		pts2.append(Vector2(BALL_R, 0.0).rotated(a))
	body.polygon = pts2
	body.color = COLOR_BALL
	ball.add_child(body)
	# seam khatulistiwa
	var seam := Line2D.new()
	seam.points = PackedVector2Array([Vector2(-BALL_R, 0), Vector2(BALL_R, 0)])
	seam.width = 4.0
	seam.default_color = COLOR_SEAM
	ball.add_child(seam)
	# dua seam lengkung samping
	for side in [1.0, -1.0]:
		var arc := Line2D.new()
		var arc_pts := PackedVector2Array()
		for i in range(21):
			var t := -PI / 2.0 + PI * float(i) / 20.0
			arc_pts.append(Vector2(side * sin(t) * BALL_R * 0.52, -cos(t) * BALL_R * 0.96))
		arc.points = arc_pts
		arc.width = 4.0
		arc.default_color = COLOR_SEAM
		ball.add_child(arc)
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
		peg.add_to_group("rimpeg")
		add_child(peg)
		peg.position = Vector2(360.0 + x_off, RIM_Y)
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
	ui_score = _mk_label(layer, 84, Color.WHITE, Vector2(0, 36), Vector2(W, 100), HORIZONTAL_ALIGNMENT_CENTER)
	ui_best = _mk_label(layer, 30, Color(1, 1, 1, 0.75), Vector2(16, 16), Vector2(240, 40), HORIZONTAL_ALIGNMENT_LEFT)
	ui_combo = _mk_label(layer, 34, Color("#ffd76a"), Vector2(0, 140), Vector2(W, 44), HORIZONTAL_ALIGNMENT_CENTER)
	ui_popup = _mk_label(layer, 58, Color("#9ff2a0"), Vector2(0, 420), Vector2(W, 70), HORIZONTAL_ALIGNMENT_CENTER)
	ui_hint = _mk_label(layer, 26, Color(1, 1, 1, 0.6), Vector2(0, H - 200.0), Vector2(W, 40), HORIZONTAL_ALIGNMENT_CENTER)
	ui_hint.text = "Tarik lalu lepas buat nembak"
	_update_ui()

func _mk_label(layer: CanvasLayer, size: int, col: Color, pos: Vector2, sz: Vector2, align: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.09, 0.85))
	l.add_theme_constant_override("outline_size", int(maxf(4.0, float(size) * 0.12)))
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
	_spawn_particles()
	_update_ui()
	await get_tree().create_timer(0.55).timeout
	_respawn(true)

func _show_popup(t: String) -> void:
	popup_text = t
	popup_alpha = 1.0

func _spawn_particles() -> void:
	for i in range(18):
		var ang := randf_range(-PI, 0.0)
		var spd := randf_range(180.0, 480.0)
		particles.append({
			"p": Vector2(hoop_x, RIM_Y + 6.0),
			"v": Vector2(cos(ang), sin(ang)) * spd,
			"life": randf_range(0.4, 0.7),
			"max": 0.7,
			"c": (Color("#ffd76a") if i % 2 == 0 else Color("#9ff2a0")),
		})

func _update_ui() -> void:
	ui_score.text = str(score)
	ui_best.text = "Best %d" % best
	ui_combo.text = "Combo %d" % combo if combo >= 2 else ""

func _process(delta: float) -> void:
	run_time += delta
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
	for p in particles:
		p["p"] = Vector2(p["p"]) + Vector2(p["v"]) * delta
		p["v"] = Vector2(p["v"]) + Vector2(0.0, 1200.0) * delta
		p["life"] = float(p["life"]) - delta
	particles = particles.filter(func(p): return float(p["life"]) > 0.0)
	if popup_alpha > 0.0:
		popup_alpha = maxf(popup_alpha - delta * 1.6, 0.0)
	ui_popup.text = popup_text
	ui_popup.modulate.a = popup_alpha
	ui_popup.position.y = 420.0 - (1.0 - popup_alpha) * 46.0
	queue_redraw()

func _draw() -> void:
	_draw_background()
	_draw_floor()
	_draw_launch_pad()
	_draw_trail()
	_draw_particles()
	_draw_hoop()
	_draw_aim_preview()

func _draw_background() -> void:
	for i in range(24):
		var y0 := H * float(i) / 24.0
		var c := COLOR_BG_TOP.lerp(COLOR_BG_BOT, float(i) / 23.0)
		draw_rect(Rect2(0, y0, W, H / 24.0 + 1.0), c)
	for s in stars:
		var tw: float = 0.5 + 0.5 * sin(run_time * 1.6 + float(s["t"]))
		draw_circle(Vector2(s["p"]), float(s["s"]), Color(1, 1, 1, 0.10 + 0.16 * tw))
	# sorot di belakang ring
	var hx := rim_area.position.x
	draw_set_transform(Vector2(hx, RIM_Y - 40.0), 0.0, Vector2(2.6, 1.5))
	draw_circle(Vector2.ZERO, 170.0, Color(1.0, 0.95, 0.75, 0.06))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_floor() -> void:
	draw_rect(Rect2(0, H - 90.0, W, 90.0), COLOR_FLOOR)
	draw_rect(Rect2(0, H - 90.0, W, 6.0), COLOR_ACCENT)
	draw_rect(Rect2(0, H - 84.0, W, 14.0), Color(1, 1, 1, 0.03))

func _draw_launch_pad() -> void:
	var pulse: float = 0.07 + 0.05 * sin(run_time * 2.4)
	draw_circle(LAUNCH, 52.0, Color(1, 1, 1, pulse))
	draw_arc(LAUNCH, 46.0, 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0)

func _draw_trail() -> void:
	for t in trail:
		var a: float = clampf(t["life"] / 0.3, 0.0, 1.0)
		draw_circle(t["p"], BALL_R * 0.55 * a, Color(1.0, 0.55, 0.2, a * 0.35))

func _draw_particles() -> void:
	for p in particles:
		var a: float = clampf(float(p["life"]) / float(p["max"]), 0.0, 1.0)
		draw_circle(Vector2(p["p"]), 5.0 + 4.0 * a, Color(Color(p["c"]), a))

func _draw_hoop() -> void:
	var hx := rim_area.position.x
	# backboard + target box
	draw_rect(Rect2(hx + RIM_HALF - 4.0, RIM_Y - 170.0, 16.0, 175.0), Color("#e8ecf5"))
	draw_rect(Rect2(hx + RIM_HALF - 4.0, RIM_Y - 170.0, 16.0, 175.0), Color("#9aa7bd"), false, 3.0)
	draw_rect(Rect2(hx + RIM_HALF + 2.0, RIM_Y - 84.0, 8.0, 44.0), Color(COLOR_ACCENT, 0.85))
	# net: mesh silang
	var top_y := RIM_Y + 4.0
	var bot_y := RIM_Y + 78.0
	var top_l := hx - RIM_HALF
	var top_r := hx + RIM_HALF
	var bot_l := hx - 30.0
	var bot_r := hx + 30.0
	var net_col := Color(1, 1, 1, 0.55)
	for i in range(6):
		var f: float = float(i) / 5.0
		var fx: float = lerpf(top_l, top_r, f)
		var bx: float = lerpf(bot_l, bot_r, f)
		draw_line(Vector2(fx, top_y), Vector2(bx - 22.0, bot_y), net_col, 3.0)
		draw_line(Vector2(fx, top_y), Vector2(bx + 22.0, bot_y), net_col, 3.0)
	draw_arc(Vector2(hx, bot_y - 14.0), 34.0, 0, PI, 14, Color(1, 1, 1, 0.4), 3.0)
	# rim + dua knob
	draw_line(Vector2(hx - RIM_HALF, RIM_Y), Vector2(hx + RIM_HALF, RIM_Y), COLOR_RIM, 9.0)
	for knob_x in [hx - RIM_HALF, hx + RIM_HALF]:
		draw_circle(Vector2(knob_x, RIM_Y), 8.0, COLOR_RIM)
		draw_circle(Vector2(knob_x, RIM_Y), 4.0, Color("#b23314"))

func _draw_aim_preview() -> void:
	if aiming:
		var v := _launch_vel()
		if v != Vector2.ZERO:
			var pts: Array[Vector2] = []
			var step := 0.055
			for i in range(16):
				var t := step * (i + 1)
				pts.append(ball.position + Vector2(v.x * t, v.y * t + 0.5 * GRAV * t * t))
			for i in range(pts.size()):
				var a := 1.0 - float(i) / pts.size()
				draw_circle(pts[i], 9.0 - float(i) * 0.3, Color(1, 1, 1, 0.5 * a))
			draw_line(drag_start, drag_cur, Color(1, 1, 1, 0.3), 4.0)
