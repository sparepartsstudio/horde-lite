extends Node
## Headless tests for Horde Lite. Run:  godot --headless --path . res://tests/run_tests.tscn
## Prints PASS/FAIL per check, a performance line, and exits with code 1 if anything failed.

var _fails := 0
var _passes := 0


func _ready() -> void:
	_main.call_deferred()


func check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("PASS  ", what)
	else:
		_fails += 1
		print("FAIL  ", what)


func _enemy(behavior := HordeEnemy.Behavior.CHASE, speed := 100.0, hp := 10.0, r := 10.0) -> HordeEnemy:
	var e := HordeEnemy.new()
	e.behavior = behavior
	e.speed = speed
	e.max_hp = hp
	e.radius = r
	return e


func _horde() -> HordeManager:
	var h := HordeManager.new()
	h.auto_update = false
	add_child(h)
	return h


func _main() -> void:
	seed(7)
	_test_spawn_and_uids()
	_test_queries_match_brute_force()
	_test_rect_query()
	_test_nearest()
	_test_damage_and_kill()
	_test_knockback_frame_rates()
	_test_uids_survive_removals()
	_test_damage_circle_and_contact()
	_test_behaviors()
	_test_freeze_and_speed_scale()
	_test_recycle_and_cap()
	_test_controlled()
	_test_far_from_grid()
	_test_rendering()
	_test_scripts_load()
	_test_demo_art()
	await _test_demos_run()
	_test_performance()
	print("\n%d passed, %d failed" % [_passes, _fails])
	print("TESTS_DONE")
	get_tree().quit(1 if _fails > 0 else 0)


func _test_spawn_and_uids() -> void:
	var h := _horde()
	var e := _enemy()
	var a := h.spawn(e, Vector2(10, 0))
	var b := h.spawn(e, Vector2(20, 0), 2.0, 1.5, Color.RED)
	check(h.count == 2 and h.living() == 2, "spawn adds enemies")
	check(a != b and a > 0 and b > 0, "uids are unique and positive")
	check(h.index_of(a) == 0 and h.index_of(b) == 1, "index_of finds spawned enemies")
	check(is_equal_approx(h.hp[1], 20.0) and is_equal_approx(h.radius[1], 15.0), "hp and size multipliers apply")
	check(h.tint[1] == Color.RED, "tint is stored")
	check(h.types.size() == 1, "a type is registered once however many spawn")
	h.spawn_ring(e, Vector2.ZERO, 100.0, 12)
	h.spawn_scattered(e, Vector2.ZERO, 50.0, 80.0, 10)
	check(h.count == 24, "spawn_ring and spawn_scattered add the right amount")
	var ring_ok := true
	for i in range(2, 14):
		ring_ok = ring_ok and absf(h.pos[i].length() - 100.0) < 0.01
	check(ring_ok, "spawn_ring places enemies on the circle")
	h.queue_free()


func _test_queries_match_brute_force() -> void:
	var h := _horde()
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL)
	h.separation = 0.0
	for k in 600:
		h.spawn(e, Vector2(randf_range(-1500, 1500), randf_range(-1500, 1500)))
	h.step(0.016)
	var ok := true
	for t in 40:
		var c := Vector2(randf_range(-1400, 1400), randf_range(-1400, 1400))
		var r := randf_range(10, 400)
		var got := h.query_circle(c, r)
		got.sort()
		var want := PackedInt32Array()
		for i in h.count:
			if h.pos[i].distance_to(c) <= r + h.radius[i]:
				want.append(i)
		if got != want:
			ok = false
	check(ok, "query_circle matches a brute-force search (40 random circles, 600 enemies)")
	h.queue_free()


func _test_rect_query() -> void:
	var h := _horde()
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL)
	for k in 300:
		h.spawn(e, Vector2(randf_range(-800, 800), randf_range(-800, 800)))
	h.step(0.016)
	var rect := Rect2(-200, -150, 500, 260)
	var got := h.query_rect(rect)
	got.sort()
	var want := PackedInt32Array()
	for i in h.count:
		if rect.has_point(h.pos[i]):
			want.append(i)
	check(got == want, "query_rect matches a brute-force search")
	h.queue_free()


func _test_nearest() -> void:
	var h := _horde()
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL)
	h.separation = 0.0
	for k in 400:
		h.spawn(e, Vector2(randf_range(-2000, 2000), randf_range(-2000, 2000)))
	h.step(0.016)
	var ok := true
	for t in 30:
		var p := Vector2(randf_range(-1800, 1800), randf_range(-1800, 1800))
		var best := -1
		var bd := INF
		for i in h.count:
			var d := h.pos[i].distance_to(p)
			if d < bd and d <= 3000.0:
				bd = d
				best = i
		var got := h.nearest(p, 3000.0)
		if got != best and not (got >= 0 and is_equal_approx(h.pos[got].distance_to(p), bd)):
			ok = false
	check(ok, "nearest returns the closest enemy (30 random points)")
	check(h.nearest(Vector2(99999, 99999), 100.0) == -1, "nearest returns -1 when nothing is in range")
	var i0 := h.nearest(Vector2.ZERO, 3000.0)
	var ex := PackedInt32Array([h.uid[i0]])
	var i1 := h.nearest(Vector2.ZERO, 3000.0, ex)
	check(i1 >= 0 and i1 != i0, "nearest skips excluded uids")
	h.queue_free()


func _test_damage_and_kill() -> void:
	var h := _horde()
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL, 0.0, 10.0)
	var killed := []
	var damaged := []
	h.enemy_killed.connect(func(u, t, p): killed.append([u, t, p]))
	h.enemy_damaged.connect(func(u, a, p): damaged.append(a))
	var u := h.spawn(e, Vector2(5, 5))
	h.step(0.016)
	check(not h.damage(0, 4.0), "a non-lethal hit returns false")
	check(is_equal_approx(h.hp[0], 6.0) and h.flash[0] > 0.0, "damage lowers hp and flashes")
	check(h.damage(0, 6.0), "a lethal hit returns true")
	check(killed.size() == 1 and killed[0][0] == u and killed[0][1] == e and killed[0][2] == Vector2(5, 5), "enemy_killed carries uid, type and position")
	check(damaged == [4.0, 6.0], "enemy_damaged fires on every hit")
	check(not h.damage(0, 5.0) and killed.size() == 1, "a dead enemy can't be hit or killed twice")
	check(h.index_of(u) == -1 and h.living() == 0, "a dead enemy can't be found any more")
	h.render()
	check(h.drawn() == 0, "a dead enemy is not drawn")
	h.step(0.016)
	check(h.count == 0, "dead enemies are removed on the next step")
	var u2 := h.spawn(e, Vector2.ZERO)
	h.kill(h.index_of(u2))
	check(killed.size() == 2, "kill() emits enemy_killed")
	var u3 := h.spawn(e, Vector2.ZERO)
	h.kill(h.index_of(u3), true)
	check(killed.size() == 2 and h.index_of(u3) == -1, "kill(i, true) is silent")
	h.emit_damage_signal = false
	h.step(0.016)
	h.spawn(e, Vector2.ZERO)
	h.damage(0, 1.0)
	check(damaged.size() == 2, "emit_damage_signal = false silences enemy_damaged")
	h.queue_free()


## A knockback pushes an enemy the same distance whatever the frame rate.
func _test_knockback_frame_rates() -> void:
	var dists := []
	for fps in [30, 60, 120, 240]:
		var h := _horde()
		var e := _enemy(HordeEnemy.Behavior.STAND_STILL, 0.0, 100.0)
		var u := h.spawn(e, Vector2.ZERO)
		h.step(1.0 / fps)
		h.damage(h.index_of(u), 1.0, Vector2(800, 0))
		for i in fps * 2:              # two seconds: long after the push has faded
			h.step(1.0 / fps)
		dists.append(h.pos[h.index_of(u)].x)
	var lo: float = dists.min()
	var hi: float = dists.max()
	check(lo > 50.0 and (hi - lo) / hi < 0.02, "an 800 px/s knockback moves an enemy the same distance at 30, 60, 120 and 240 frames a second (%s px)" % ", ".join(dists.map(func(d): return "%.1f" % d)))


func _test_uids_survive_removals() -> void:
	var h := _horde()
	h.separation = 0.0
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL, 0.0)
	var where := {}
	for k in 200:
		var p := Vector2(k * 7, -k * 3)
		where[h.spawn(e, p)] = p
	h.step(0.016)
	var victims := where.keys().filter(func(u): return u % 3 == 0)
	for u in victims:
		h.damage_uid(u, 999.0)
		where.erase(u)
	h.step(0.016)
	var ok := h.count == where.size()
	for u in where:
		var i := h.index_of(u)
		ok = ok and i >= 0 and h.pos[i] == where[u] and h.uid[i] == u
	check(ok, "after removals every survivor's uid still finds its own data")
	h.queue_free()


func _test_damage_circle_and_contact() -> void:
	var h := _horde()
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL, 0.0, 5.0, 8.0)
	e.contact_damage = 3.0
	for k in 10:
		h.spawn(e, Vector2(k * 30, 0))     # 0, 30 ... 270
	h.step(0.016)
	check(is_equal_approx(h.contact_damage(Vector2(0, 0), 25.0), 6.0), "contact_damage sums the touching enemies (2 x 3)")
	var kills := h.damage_circle(Vector2(0, 0), 60.0, 10.0, 300.0)
	check(kills == 3, "damage_circle kills everything inside (3 of 10)")
	h.step(0.016)
	h.damage_circle(Vector2(30, 0), 80.0, 1.0, 500.0)
	var pushed := true
	for i in h.count:
		if h.pos[i].x < 120.0:
			pushed = pushed and h.push[i].x > 0.0
	check(pushed, "damage_circle pushes enemies away from the center")
	h.queue_free()


func _test_behaviors() -> void:
	var h := _horde()
	h.separation = 0.0
	h.target = Vector2.ZERO
	var chase := h.spawn(_enemy(HordeEnemy.Behavior.CHASE, 100.0), Vector2(500, 0))
	var still := h.spawn(_enemy(HordeEnemy.Behavior.STAND_STILL, 100.0), Vector2(300, 300))
	var wander := h.spawn(_enemy(HordeEnemy.Behavior.WANDER, 100.0), Vector2(-400, 0))
	for k in 60:
		h.step(1.0 / 60.0)
	check(h.pos[h.index_of(chase)].x < 420.0, "CHASE walks toward the target")
	check(h.pos[h.index_of(still)] == Vector2(300, 300), "STAND_STILL doesn't move")
	check(h.pos[h.index_of(wander)].distance_to(Vector2(-400, 0)) > 40.0, "WANDER moves on its own")
	var node := Node2D.new()
	add_child(node)
	node.global_position = Vector2(1000, 1000)
	h.target_node = node
	h.step(0.016)
	check(h.target == Vector2(1000, 1000), "target follows target_node")
	node.queue_free()
	h.queue_free()


func _test_freeze_and_speed_scale() -> void:
	var h := _horde()
	h.separation = 0.0
	var u := h.spawn(_enemy(HordeEnemy.Behavior.CHASE, 100.0), Vector2(500, 0))
	h.freeze(0.5)
	for k in 20:
		h.step(1.0 / 60.0)
	check(h.pos[h.index_of(u)] == Vector2(500, 0), "freeze stops movement")
	for k in 30:
		h.step(1.0 / 60.0)
	var x1 := h.pos[h.index_of(u)].x
	check(x1 < 500.0, "movement resumes after the freeze")
	h.speed_scale = 0.5
	for k in 60:
		h.step(1.0 / 60.0)
	check(absf((x1 - h.pos[h.index_of(u)].x) - 50.0) < 2.0, "speed_scale 0.5 halves speed")
	h.queue_free()


func _test_recycle_and_cap() -> void:
	var h := _horde()
	h.recycle_distance = 1000.0
	var u := h.spawn(_enemy(HordeEnemy.Behavior.STAND_STILL, 0.0), Vector2(3000, 0))
	h.step(0.016)
	check(h.pos[h.index_of(u)].length() < 900.0, "enemies beyond recycle_distance come back round near the target")
	h.max_enemies = 5
	var got := 0
	for k in 10:
		if h.spawn(_enemy(), Vector2.ZERO) > 0:
			got += 1
	check(h.living() == 5 and got == 4, "max_enemies caps spawning (spawn returns -1 when full)")
	h.clear()
	check(h.count == 0 and h.living() == 0, "clear removes everyone")
	h.queue_free()


func _test_controlled() -> void:
	var h := _horde()
	var u := h.spawn(_enemy(HordeEnemy.Behavior.CHASE, 100.0), Vector2(400, 0))
	h.set_controlled(h.index_of(u), true)
	h.pos[h.index_of(u)] = Vector2(123, 456)
	for k in 30:
		h.step(1.0 / 60.0)
	check(h.pos[h.index_of(u)] == Vector2(123, 456), "a controlled enemy stays where your code puts it")
	check(not h.damage(h.index_of(u), 1.0) and h.hp[h.index_of(u)] < 10.0, "a controlled enemy can still be damaged")
	h.queue_free()


func _test_far_from_grid() -> void:
	var h := _horde()
	h.grid_follows_target = false
	h.grid_center = Vector2.ZERO
	h.grid_cells = 8
	var e := _enemy(HordeEnemy.Behavior.STAND_STILL, 0.0)
	var far := h.spawn(e, Vector2(20000, -15000))
	h.spawn(e, Vector2(0, 0))
	h.step(0.016)
	var hits := h.query_circle(Vector2(20000, -15000), 30.0)
	check(hits.size() == 1 and h.uid[hits[0]] == far, "enemies outside the grid can still be found")
	check(h.nearest(Vector2(19990, -15000), 100.0) == h.index_of(far), "nearest works outside the grid")
	h.queue_free()


func _test_rendering() -> void:
	var h := _horde()
	var a := _enemy()
	var b := _enemy()
	b.frames = 4
	for k in 50:
		h.spawn(a, Vector2(k, 0))
	for k in 30:
		h.spawn(b, Vector2(0, k))
	h.step(0.016)
	h.render()
	check(h.drawn() == 80 and h._batches.size() == 2, "each type draws in its own batch (80 enemies, 2 batches)")
	check(h._batches[0].multimesh.custom_aabb.size.x > 100000.0, "batches use fixed bounds (never culled)")
	check(h._batches[1].texture.get_width() == h._batches[1].texture.get_height() * 4, "an animated type without art gets a 4-frame placeholder strip")
	var mat := h._batches[1].material as ShaderMaterial
	check(mat != null and is_equal_approx(mat.get_shader_parameter("frames"), 4.0), "the sprite shader knows the frame count")
	for b2 in h._batches:
		check(b2.top_level, "batches draw in global coordinates")
		break
	h.queue_free()


# ------------------------------------------------------------ scripts, demos and speed

func _test_scripts_load() -> void:
	var ok := true
	for p in ["res://addons/horde/horde_manager.gd", "res://addons/horde/horde_enemy.gd", "res://addons/horde/horde_batch.gd",
			"res://addons/horde/horde_placeholder.gd", "res://demo/menu.gd", "res://demo/benchmark.gd", "res://demo/arena.gd", "res://demo/demo_art.gd"]:
		if p.begins_with("res://demo/") and not ResourceLoader.exists(p):
			continue                  # you deleted the demos: fine
		var s = load(p)
		if s == null:
			ok = false
			print("      could not load ", p)
	check(ok, "every script loads")


func _test_demo_art() -> void:
	# Loaded by path, so the tests still run if you delete the demo folder. Missing pictures are fine too:
	# the demos fall back to placeholders. Every picture that is there must load.
	if not ResourceLoader.exists("res://demo/demo_art.gd"):
		check(true, "no demo folder, so no demo art to check")
		return
	var art: Script = load("res://demo/demo_art.gd")
	var broken := []
	var found := 0
	for n in ["player", "grunt", "runner", "brute", "archer", "swarmling", "wisp"]:
		if FileAccess.file_exists("res://demo/art/%s.png" % n):
			found += 1
			if art.tex(n) == null:
				broken.append(n)
	check(broken.is_empty(), "every demo picture that is there loads (%d found)%s" % [found, "" if broken.is_empty() else ", broken: " + ", ".join(broken)])
	var e := _enemy()
	art.dress(e, "runner")
	check(found == 0 or e.texture == null or (e.frames == 1 and e.draw_size.x > e.radius * 2.0), "dress gives a type its picture and a draw size")
	var g := _enemy()
	art.dress(g, "grunt")
	check(g.texture == null or g.frames == 4, "a wide picture is read as a strip of square frames")
	var f := _enemy()
	f.frames = 4
	art.dress(f, "no_such_picture")
	check(f.texture == null and f.frames == 4 and art.tex("no_such_picture") == null, "a missing picture leaves the placeholder untouched")


func _test_performance() -> void:
	var h := _horde()
	var types: Array[HordeEnemy] = []
	for k in 4:
		var e := _enemy(HordeEnemy.Behavior.CHASE, 60.0 + k * 15.0, 1000.0, 9.0 + k * 2.0)
		types.append(e)
		h.register(e)
	for n in [1000, 2000]:
		h.clear()
		for k in n:
			h.spawn(types[k % 4], Vector2.from_angle(randf() * TAU) * randf_range(150, 1100))
		for k in 30:                  # warm up
			h.step(1.0 / 60.0)
			h.render()
		var t0 := Time.get_ticks_usec()
		var frames := 120
		for k in frames:
			h.step(1.0 / 60.0)
			h.damage_circle(h.target, 80.0, 0.0001, 100.0)    # a weapon hitting every frame
			h.render()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
		print("      %d enemies: %.2f ms per frame (move + crowd + grid + one area hit + drawing)" % [n, ms])
		check(h.count == n, "all %d enemies are still alive and drawn" % n)
	h.queue_free()


## The demo scenes open and run for a moment without errors (skipped if you deleted the demo folder).
func _test_demos_run() -> void:
	for scene in ["res://demo/menu.tscn", "res://demo/arena.tscn", "res://demo/benchmark.tscn"]:
		if not ResourceLoader.exists(scene):
			continue
		var n: Node = load(scene).instantiate()
		add_child(n)
		for k in 30:
			await get_tree().physics_frame
		check(is_instance_valid(n) and n.is_inside_tree(), "demo runs: %s" % scene.get_file())
		if scene.ends_with("arena.tscn"):
			check(n.horde.living() > 0, "the arena spawns enemies (%d alive)" % n.horde.living())
			check(n.horde.drawn() > 0, "the arena draws enemies (%d)" % n.horde.drawn())
		n.queue_free()
		await get_tree().process_frame
