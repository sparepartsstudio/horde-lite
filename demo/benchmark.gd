extends Node2D
## Benchmark: the same crowd built two ways.
##   NODES - the usual approach: one CharacterBody2D (with a sprite and a collision shape) per enemy.
##   HORDE - one HordeManager holding every enemy in arrays and drawing each type in one batch.
## Keys: 1 = +100 enemies, 2 = +1000, R = auto-ramp, Tab = switch mode, C = clear, Esc = menu.

enum Mode { HORDE, NODES }

const YELLOW := Color("ffc940")
const CREAM := Color("f6f1e7")
const MUTED := Color("aaa4b9")
const ORANGE := Color("ff7a59")
const COLORS := [Color("e8555f"), Color("8a63d2"), Color("f0a03c"), Color("57c08a")]

var mode := Mode.HORDE
var horde: HordeManager
var types: Array[HordeEnemy] = []
var node_enemies: Array[CharacterBody2D] = []
var node_tex: Array[Texture2D] = []
var player: Node2D
var ramping := false
var _ramp_timer := 0.0
var _t := 0.0
var _fps_acc := 0.0
var _fps_frames := 0
var _fps := 60.0
var _low_fps_time := 0.0
var _cost_acc := 0.0
var _cost_frames := 0
var _cost_ms := 0.0

var _title: Label
var _count: Label
var _fps_label: Label
var _hint: Label
var _ramp_btn: Button
var _cost_label: Label
var _cost_bar: ProgressBar


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("16131f"))
	var cam := Camera2D.new()
	add_child(cam)
	player = Node2D.new()
	add_child(player)
	var ps := Sprite2D.new()
	ps.texture = HordePlaceholder.creature(Color("5aa9e6"), 0, 64)
	ps.scale = Vector2.ONE * 0.6
	if DemoArt.tex("player") != null:
		ps.texture = DemoArt.tex("player")
		ps.scale = Vector2.ONE * 0.8
	player.add_child(ps)
	horde = HordeManager.new()
	horde.target_node = player
	horde.auto_update = false      # stepped by hand below, alongside the node version
	add_child(horde)
	for k in 4:
		var e := HordeEnemy.new()
		e.speed = 55.0 + k * 12.0
		e.radius = 9.0
		e.color = COLORS[k]
		e.shape = k
		DemoArt.dress(e, ["archer", "runner", "swarmling", "wisp"][k])   # both versions draw the same picture
		types.append(e)
		horde.register(e)
		node_tex.append(e.texture if e.texture != null else HordePlaceholder.creature(COLORS[k], k, 64))
	_build_ui()
	_set_mode(Mode.HORDE)


func _physics_process(delta: float) -> void:
	_t += delta
	player.position = Vector2(cos(_t * 0.6), sin(_t * 0.9)) * Vector2(220, 120)
	if mode == Mode.HORDE:
		horde.step(delta)
		horde.render()
	else:
		for b in node_enemies:
			var to := player.position - b.position
			b.velocity = to.normalized() * float(b.get_meta("speed")) if to.length() > 1.0 else Vector2.ZERO
			b.move_and_slide()
			b.get_child(0).flip_h = to.x < 0.0


func _process(delta: float) -> void:
	# Godot's own timers for one game update (60 a second): scripts, physics engine, scene tree. Drawing is not included,
	# so on a fast screen the FPS can be higher than 1000 / this number.
	_cost_acc += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	_cost_frames += 1
	_fps_acc += delta
	_fps_frames += 1
	if _fps_acc >= 0.5:
		_fps = _fps_frames / _fps_acc
		_fps_acc = 0.0
		_fps_frames = 0
		if _cost_frames > 0:
			_cost_ms = _cost_acc / _cost_frames
		_cost_acc = 0.0
		_cost_frames = 0
	if ramping:
		_ramp_timer -= delta
		_low_fps_time = _low_fps_time + delta if _fps < 25.0 else 0.0
		if _low_fps_time > 1.5 or _count_now() >= (6000 if mode == Mode.HORDE else 3000):
			_set_ramp(false)
		elif _ramp_timer <= 0.0:
			_ramp_timer = 0.25
			_add(50 if mode == Mode.HORDE else 25)
	_count.text = "%d enemies" % _count_now()
	_fps_label.text = "%d FPS" % roundi(_fps)
	_fps_label.add_theme_color_override("font_color", Color("57c08a") if _fps >= 55.0 else (YELLOW if _fps >= 30.0 else ORANGE))
	_cost_label.text = "CPU: %.1f ms per update" % _cost_ms
	_cost_bar.value = _cost_ms
	_cost_label.add_theme_color_override("font_color", Color("57c08a") if _cost_ms < 8.0 else (YELLOW if _cost_ms < 16.7 else ORANGE))


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1: _add(100)
		KEY_2: _add(1000)
		KEY_R: _set_ramp(not ramping)
		KEY_TAB: _set_mode(Mode.NODES if mode == Mode.HORDE else Mode.HORDE)
		KEY_C: _clear()
		KEY_ESCAPE: get_tree().change_scene_to_file("res://demo/menu.tscn")


func _count_now() -> int:
	return horde.living() if mode == Mode.HORDE else node_enemies.size()


func _add(n: int) -> void:
	for k in n:
		var t := randi() % 4
		var at := player.position + Vector2.from_angle(randf() * TAU) * randf_range(380.0, 760.0)
		if mode == Mode.HORDE:
			horde.spawn(types[t], at)
		else:
			_spawn_node(t, at)


func _spawn_node(t: int, at: Vector2) -> void:
	var b := CharacterBody2D.new()
	b.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	b.position = at
	b.set_meta("speed", types[t].speed)
	var s := Sprite2D.new()
	s.texture = node_tex[t]
	s.hframes = types[t].frames                       # a strip shows its first frame, the same size as in Horde mode
	s.scale = Vector2.ONE * (types[t].radius * (3.4 if types[t].texture != null else 2.6) / float(node_tex[t].get_height()))
	b.add_child(s)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = types[t].radius
	shape.shape = circle
	b.add_child(shape)
	add_child(b)
	node_enemies.append(b)


func _clear() -> void:
	horde.clear()
	for b in node_enemies:
		b.queue_free()
	node_enemies.clear()


func _set_mode(m: Mode) -> void:
	_clear()
	_set_ramp(false)
	mode = m
	horde.visible = m == Mode.HORDE
	_title.text = "HORDE" if m == Mode.HORDE else "ONE NODE PER ENEMY"
	_title.add_theme_color_override("font_color", YELLOW if m == Mode.HORDE else ORANGE)
	_add(300)


func _set_ramp(on: bool) -> void:
	ramping = on
	_low_fps_time = 0.0
	if _ramp_btn != null:
		_ramp_btn.text = "Stop ramp [R]" if on else "Auto-ramp [R]"


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.12, 0.85)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	ui.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	_title = _label("", 34, YELLOW)
	v.add_child(_title)
	_count = _label("", 44, CREAM)
	v.add_child(_count)
	_fps_label = _label("", 30, CREAM)
	v.add_child(_fps_label)
	_cost_label = _label("", 24, CREAM)
	v.add_child(_cost_label)
	_cost_bar = ProgressBar.new()
	_cost_bar.max_value = 33.3
	_cost_bar.show_percentage = false
	_cost_bar.custom_minimum_size = Vector2(0, 12)
	v.add_child(_cost_bar)
	v.add_child(_label("60 updates a second: each one has to fit in 16.7 ms", 15, MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	row.add_child(_button("+100 [1]", func(): _add(100)))
	row.add_child(_button("+1000 [2]", func(): _add(1000)))
	_ramp_btn = _button("Auto-ramp [R]", func(): _set_ramp(not ramping))
	row.add_child(_ramp_btn)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	v.add_child(row2)
	row2.add_child(_button("Switch mode [Tab]", func(): _set_mode(Mode.NODES if mode == Mode.HORDE else Mode.HORDE)))
	row2.add_child(_button("Clear [C]", _clear))
	row2.add_child(_button("Menu [Esc]", func(): get_tree().change_scene_to_file("res://demo/menu.tscn")))
	_hint = _label("Same enemies, same movement. Switch modes and compare.", 18, MUTED)
	v.add_child(_hint)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(on_press)
	return b
