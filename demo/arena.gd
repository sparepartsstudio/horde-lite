extends Node2D
## A small survivors style example showing how a game uses Horde:
##   - spawning waves of three enemy types (one animated) plus golden elites
##   - three weapons: an aura (damage_circle), orbiting orbs (damage_circle), magic bolts (nearest + query_circle)
##   - contact_damage -> hurting the player; enemy_killed -> score
## Bolts are drawn with HordeBatch too, so hundreds of projectiles stay cheap.
## (The full Horde's arena adds ranged archers that shoot back.)
## Keys: WASD / arrows to move, R to restart after dying, Esc for the menu.

const CREAM := Color("f6f1e7")
const YELLOW := Color("ffc940")
const MUTED := Color("aaa4b9")
const ORANGE := Color("ff7a59")

const PLAYER_SPEED := 230.0
const PLAYER_RADIUS := 14.0
const MAX_HP := 100.0

var horde: HordeManager
var player: Node2D
var player_sprite: Sprite2D
var hp := MAX_HP
var hurt_cooldown := 0.0
var kills := 0
var time_alive := 0.0
var dead := false

var grunt: HordeEnemy
var runner: HordeEnemy
var brute: HordeEnemy

var _spawn_timer := 0.0

# weapons
var _aura_timer := 0.0
var _orb_timer := 0.0
var _orb_angle := 0.0
var _bolt_timer := 0.0
var _aura_sprite: Sprite2D
var _orb_batch: HordeBatch

# projectiles kept in flat arrays, like the horde itself
var _bolt_pos := PackedVector2Array()
var _bolt_vel := PackedVector2Array()
var _bolt_life := PackedFloat32Array()
var _bolt_batch: HordeBatch

var _hud: Label
var _hp_bar: ProgressBar
var _over: Label


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1d2a22"))
	add_child(_ground())
	player = Node2D.new()
	add_child(player)
	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	player.add_child(cam)
	_aura_sprite = Sprite2D.new()
	_aura_sprite.texture = HordePlaceholder.dot(Color(0.55, 0.9, 1.0, 0.22), 128)
	_aura_sprite.scale = Vector2.ONE * (2.0 * 75.0 / 128.0) * 1.3
	player.add_child(_aura_sprite)
	player_sprite = Sprite2D.new()
	player_sprite.texture = HordePlaceholder.creature(Color("5aa9e6"), 0, 64)
	player_sprite.scale = Vector2.ONE * 0.55
	if DemoArt.tex("player") != null:      # example art, if demo/art is there
		player_sprite.texture = DemoArt.tex("player")
		player_sprite.scale = Vector2.ONE * 0.8
	player.add_child(player_sprite)

	horde = HordeManager.new()
	horde.target_node = player
	horde.recycle_distance = 1100.0        # enemies left far behind come back round in front
	horde.max_enemies = 1500
	add_child(horde)
	horde.enemy_killed.connect(_on_enemy_killed)

	grunt = _type(&"grunt", 14.0, 70.0, 10.0, Color("e8555f"), 0, 1.0)
	grunt.frames = 4                       # animated: a 4-frame hopping strip (the picture, or the placeholder)
	grunt.fps = 7.0
	runner = _type(&"runner", 6.0, 125.0, 8.0, Color("f0a03c"), 2, 0.6)
	brute = _type(&"brute", 70.0, 45.0, 18.0, Color("8a63d2"), 1, 4.0)
	# These are built in code. You can also make a HordeEnemy as a resource file in the Inspector
	# (FileSystem > right click > New Resource > HordeEnemy) and load() it: both ways give you the same thing.
	DemoArt.dress(grunt, "grunt")
	DemoArt.dress(runner, "runner")
	DemoArt.dress(brute, "brute")
	for t in [grunt, runner, brute]:
		horde.register(t)

	_bolt_batch = _batch(HordePlaceholder.dot(Color("bfe9ff"), 32, true), 14.0)
	_orb_batch = _batch(HordePlaceholder.dot(YELLOW, 32, true), 22.0)
	_build_hud()
	horde.spawn_scattered(grunt, Vector2.ZERO, 400.0, 700.0, 60)


func _type(id: StringName, max_hp: float, speed: float, radius: float, color: Color, shape: int, mass: float) -> HordeEnemy:
	var e := HordeEnemy.new()
	e.id = id
	e.max_hp = max_hp
	e.speed = speed
	e.radius = radius
	e.color = color
	e.shape = shape
	e.mass = mass
	e.contact_damage = 8.0 if id != &"brute" else 18.0
	return e


func _batch(tex: Texture2D, size: float) -> HordeBatch:
	var b := HordeBatch.new()
	b.setup(tex, Vector2(size, size))
	add_child(b)
	return b


func _physics_process(delta: float) -> void:
	if dead:
		_draw_projectiles()
		return
	time_alive += delta
	_move_player(delta)
	_spawn(delta)
	_weapons(delta)
	_projectiles(delta)
	_contact(delta)
	_update_hud()


func _move_player(delta: float) -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	player.position += dir * PLAYER_SPEED * delta
	if dir.x != 0.0:
		player_sprite.flip_h = dir.x < 0.0


# More enemies, and tougher ones, as time goes on.
func _spawn(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	_spawn_timer = 0.5
	var minute := time_alive / 60.0
	var hp_mult := 1.0 + minute * 0.6
	var batch := 4 + int(time_alive * 0.12)
	for k in batch:
		var roll := randf()
		var t := grunt
		if roll < 0.25:
			t = runner
		elif roll < 0.32 and time_alive > 20.0:
			t = brute
		var at := player.position + Vector2.from_angle(randf() * TAU) * randf_range(700.0, 900.0)
		if randf() < 0.02 and time_alive > 30.0:
			horde.spawn(brute, at, hp_mult * 3.0, 1.8, Color(1.25, 1.1, 0.7))   # an elite: bigger, tougher, golden
		else:
			horde.spawn(t, at, hp_mult)


func _weapons(delta: float) -> void:
	var p := player.position
	# Aura: hurt everything close, every 0.3 s.
	_aura_timer -= delta
	if _aura_timer <= 0.0:
		_aura_timer = 0.3
		horde.damage_circle(p, 75.0, 4.0, 120.0)
	# Orbs: three orbs circling the player, each hitting what it touches.
	_orb_angle += delta * 3.2
	_orb_timer -= delta
	var hit_now := _orb_timer <= 0.0
	if hit_now:
		_orb_timer = 0.12
	_orb_batch.begin(3)
	for k in 3:
		var op := p + Vector2.from_angle(_orb_angle + TAU * k / 3.0) * 130.0
		_orb_batch.put(op)
		if hit_now:
			horde.damage_circle(op, 16.0, 6.0, 260.0)
	_orb_batch.end()
	# Bolts: fire at the nearest enemy, twice a second.
	_bolt_timer -= delta
	if _bolt_timer <= 0.0:
		_bolt_timer = 0.5
		var i := horde.nearest(p, 600.0)
		if i >= 0:
			for spread in [-0.12, 0.0, 0.12]:
				_bolt_pos.append(p)
				_bolt_vel.append((horde.pos[i] - p).normalized().rotated(spread) * 520.0)
				_bolt_life.append(1.4)


func _projectiles(delta: float) -> void:
	# Player bolts: move, hit the first enemy they touch, then vanish.
	var k := 0
	while k < _bolt_pos.size():
		_bolt_pos[k] += _bolt_vel[k] * delta
		_bolt_life[k] -= delta
		var hits := horde.query_circle(_bolt_pos[k], 6.0)
		if not hits.is_empty():
			horde.damage(hits[0], 9.0, _bolt_vel[k].normalized() * 220.0)
			_bolt_life[k] = 0.0
		if _bolt_life[k] <= 0.0:
			_remove(_bolt_pos, _bolt_vel, _bolt_life, k)
		else:
			k += 1
	_draw_projectiles()


func _draw_projectiles() -> void:
	_bolt_batch.begin(_bolt_pos.size())
	for k in _bolt_pos.size():
		_bolt_batch.put(_bolt_pos[k])
	_bolt_batch.end()


# swap-remove from three parallel arrays (order doesn't matter for projectiles)
func _remove(p: PackedVector2Array, v: PackedVector2Array, life: PackedFloat32Array, k: int) -> void:
	var last := p.size() - 1
	p[k] = p[last]; v[k] = v[last]; life[k] = life[last]
	p.resize(last); v.resize(last); life.resize(last)


func _contact(delta: float) -> void:
	hurt_cooldown -= delta
	player_sprite.modulate = Color(1, 0.5, 0.5) if hurt_cooldown > 0.3 else Color.WHITE
	var dmg := horde.contact_damage(player.position, PLAYER_RADIUS)
	if dmg > 0.0:
		_hurt(minf(dmg, 20.0))


func _hurt(amount: float) -> void:
	if hurt_cooldown > 0.0:
		return
	hurt_cooldown = 0.5
	hp -= amount
	if hp <= 0.0:
		_die()


func _die() -> void:
	dead = true
	hp = 0.0
	horde.freeze(9999.0)
	_over.text = "You survived %d:%02d and defeated %d enemies\nR to try again   Esc for the menu" % [int(time_alive) / 60, int(time_alive) % 60, kills]
	_over.visible = true
	_update_hud()


func _on_enemy_killed(_uid: int, _type: HordeEnemy, _position: Vector2) -> void:
	kills += 1


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://demo/menu.tscn")
	elif event.keycode == KEY_R and dead:
		get_tree().reload_current_scene()


# ---------------------------------------------------------------- scenery and HUD

func _ground() -> Node2D:
	var g := Node2D.new()
	g.draw.connect(func():
		var c := Color(1, 1, 1, 0.035)
		for x in range(-6000, 6001, 128):
			g.draw_line(Vector2(x, -6000), Vector2(x, 6000), c, 2.0)
		for y in range(-6000, 6001, 128):
			g.draw_line(Vector2(-6000, y), Vector2(6000, y), c, 2.0))
	return g


func _build_hud() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = MAX_HP
	_hp_bar.show_percentage = false
	_hp_bar.position = Vector2(20, 20)
	_hp_bar.size = Vector2(260, 18)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("e8555f")
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	back.set_corner_radius_all(6)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	_hp_bar.add_theme_stylebox_override("background", back)
	ui.add_child(_hp_bar)
	_hud = Label.new()
	_hud.position = Vector2(20, 44)
	_hud.add_theme_font_size_override("font_size", 20)
	_hud.add_theme_color_override("font_color", CREAM)
	_hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_hud.add_theme_constant_override("outline_size", 6)
	ui.add_child(_hud)
	var keys := Label.new()
	keys.text = "WASD / arrows to move    Esc: menu"
	keys.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	keys.position = Vector2(20, -40)
	keys.add_theme_font_size_override("font_size", 16)
	keys.add_theme_color_override("font_color", MUTED)
	ui.add_child(keys)
	_over = Label.new()
	_over.visible = false
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_over.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_over.add_theme_font_size_override("font_size", 34)
	_over.add_theme_color_override("font_color", YELLOW)
	_over.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_over.add_theme_constant_override("outline_size", 10)
	ui.add_child(_over)


func _update_hud() -> void:
	_hp_bar.value = hp
	_hud.text = "%d:%02d    %d defeated    %d enemies    %d FPS" % [int(time_alive) / 60, int(time_alive) % 60, kills, horde.living(), Engine.get_frames_per_second()]
