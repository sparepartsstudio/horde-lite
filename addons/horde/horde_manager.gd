class_name HordeManager
extends Node2D
## Thousands of 2D enemies in plain GDScript. (Horde Lite: the full Horde adds walls, bullets, pickups,
## ranged and path enemies.)
##
## Enemies are not nodes. Each one is a slot in a set of flat arrays (pos[i], hp[i], ...), they find their
## neighbors through a spatial grid rebuilt every frame, and each enemy type is drawn in a single batched
## draw call. That is what lets you have 1,000+ enemies where one node per enemy would crawl.
##
## Quick start:
##   1. Add a HordeManager to your scene and set `target_node` (usually the player).
##   2. Make a HordeEnemy resource (or build one in code).
##   3. horde.spawn(my_enemy, position)        - it walks at the target on its own
##   4. horde.damage_circle(center, 60, 5)     - hurt everything in a circle (an aura, an explosion)
##   5. connect `enemy_killed` to drop loot, add score, play a sound...
##
## Indices vs uids: index i (0 .. count-1) is fast but CHANGES when enemies die (the last enemy moves into
## the gap). Use an index only within the same frame. To keep hold of one enemy across frames (a boss, a
## homing missile's target), keep its uid and look it up each frame with index_of(uid).
##
## Positions are global coordinates. Keep the HordeManager itself at the origin with no rotation or scale.

## An enemy died (from damage or kill()). It disappears this frame and is removed from the arrays next step.
signal enemy_killed(uid: int, type: HordeEnemy, position: Vector2)
## An enemy took damage (only if emit_damage_signal is on). Handy for damage numbers and hit sounds.
signal enemy_damaged(uid: int, amount: float, position: Vector2)

## The node enemies chase (usually the player). Leave empty and set `target` yourself instead.
@export var target_node: Node2D
## Run step() and render() automatically every frame. Turn off to call them yourself (pausing, fixed steps...).
@export var auto_update := true

@export_group("Crowd")
## How hard enemies push each other apart. 0 lets them stack on top of each other (fastest).
@export var separation := 6.0
## Hard cap on living enemies (0 = no cap). spawn() returns -1 when full.
@export var max_enemies := 0
## Enemies farther than this from the target are moved back closer to it, on the same side (0 = never).
## Survivors-style games use this so the crowd never thins out behind the player.
@export var recycle_distance := 0.0

@export_group("Grid")
## Size of one grid cell. Roughly twice your typical enemy radius works well.
@export var cell_size := 64.0
## The grid is grid_cells x grid_cells cells. Enemies outside it still work, but share the edge cells (slower).
@export var grid_cells := 72
## Center the grid on the target every frame (best for a moving player). Off: it stays at grid_center.
@export var grid_follows_target := true
@export var grid_center := Vector2.ZERO

@export_group("Signals")
## Emit enemy_damaged on every hit. Turn off if you don't use it and hit thousands of enemies per frame.
@export var emit_damage_signal := true

## Where enemies walk to. Updated from target_node every step when that is set.
var target := Vector2.ZERO
## Multiplies every enemy's speed (slow-motion, a "frost" power-up...).
var speed_scale := 1.0

# ---- per-enemy data (index i). Read freely; change through the functions below.
var count := 0
var pos := PackedVector2Array()
var push := PackedVector2Array()       # knockback velocity, fades out
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
var kind := PackedInt32Array()         # index into `types`
var uid := PackedInt32Array()
var radius := PackedFloat32Array()
var size := PackedFloat32Array()       # draw scale (1 = normal)
var tint := PackedColorArray()
var flash := PackedFloat32Array()      # > 0 while flashing white after a hit
var aux := PackedFloat32Array()        # wander heading
var controlled := PackedByteArray()    # 1 = your code moves it, Horde leaves it alone

var types: Array[HordeEnemy] = []

var _type_index := {}
var _batches: Array[HordeBatch] = []
var _index := {}                       # uid -> index
var _next_uid := 1
var _dead := PackedInt32Array()
var _freeze := 0.0
var _time := 0.0

# spatial grid, rebuilt every frame with a counting sort
var _origin := Vector2.ZERO
var _cell_start := PackedInt32Array()
var _cell_count := PackedInt32Array()
var _cell_items := PackedInt32Array()
var _cell_of := PackedInt32Array()
var _fill := PackedInt32Array()


func _ready() -> void:
	_alloc_grid()


func _alloc_grid() -> void:
	var cells := grid_cells * grid_cells
	_cell_start.resize(cells + 1)
	_cell_count.resize(cells)
	_fill.resize(cells)


func _physics_process(delta: float) -> void:
	if auto_update:
		step(delta)


func _process(_delta: float) -> void:
	if auto_update:
		render()


# ---------------------------------------------------------------- spawning

## Spawn an enemy. Returns its uid (keep it if you need to find this enemy later), or -1 if max_enemies is hit.
## hp_multiplier scales its health (difficulty ramps), size_multiplier scales both its look and its radius
## (elites, minibosses), tint colors its sprite.
func spawn(type: HordeEnemy, at: Vector2, hp_multiplier: float = 1.0, size_multiplier: float = 1.0, color: Color = Color.WHITE) -> int:
	if max_enemies > 0 and living() >= max_enemies:
		return -1
	var t := register(type)
	var i := count
	if pos.size() <= i:
		_grow(maxi(64, pos.size() * 2))
	var h := type.max_hp * hp_multiplier
	pos[i] = at
	push[i] = Vector2.ZERO
	hp[i] = h
	max_hp[i] = h
	kind[i] = t
	uid[i] = _next_uid
	radius[i] = type.radius * size_multiplier
	size[i] = size_multiplier
	tint[i] = color
	flash[i] = 0.0
	aux[i] = randf() * TAU
	controlled[i] = 0
	_cell_of[i] = -1
	_index[_next_uid] = i
	_next_uid += 1
	count += 1
	return uid[i]


## Spawn `amount` enemies evenly around a circle (a closing ring, a wave from all sides).
func spawn_ring(type: HordeEnemy, center: Vector2, ring_radius: float, amount: int, hp_multiplier: float = 1.0) -> void:
	for k in amount:
		spawn(type, center + Vector2.from_angle(TAU * k / maxf(amount, 1)) * ring_radius, hp_multiplier)


## Spawn `amount` enemies at random points between min_radius and max_radius from center.
func spawn_scattered(type: HordeEnemy, center: Vector2, min_radius: float, max_radius: float, amount: int, hp_multiplier: float = 1.0) -> void:
	for k in amount:
		spawn(type, center + Vector2.from_angle(randf() * TAU) * randf_range(min_radius, max_radius), hp_multiplier)


## Make sure a type has a draw batch. spawn() does this for you; call it early to avoid a hitch on first spawn.
func register(type: HordeEnemy) -> int:
	if _type_index.has(type):
		return _type_index[type]
	var t := types.size()
	types.append(type)
	_type_index[type] = t
	var b := HordeBatch.new()
	b.top_level = true    # draw in global coordinates whatever the manager's parent does
	var frames := maxi(type.frames, 1)
	var tex := type.texture
	if tex == null:
		tex = HordePlaceholder.creature_strip(type.color, type.shape, 64, frames) if frames > 1 else HordePlaceholder.creature(type.color, type.shape, 64)
	var draw := type.draw_size if type.draw_size != Vector2.ZERO else Vector2.ONE * type.radius * 2.6
	b.setup(tex, draw, frames)
	add_child(b)
	_batches.append(b)
	return t


func _grow(n: int) -> void:
	# packed arrays are values, not references, so each one is resized by name
	pos.resize(n); push.resize(n); hp.resize(n); max_hp.resize(n); kind.resize(n); uid.resize(n)
	radius.resize(n); size.resize(n); tint.resize(n); flash.resize(n); aux.resize(n)
	controlled.resize(n); _cell_of.resize(n)


# ---------------------------------------------------------------- lookups

## Is index i a living enemy?
func is_alive(i: int) -> bool:
	return i >= 0 and i < count and hp[i] > 0.0


## Current index of the enemy with this uid, or -1 if it is dead or gone.
func index_of(enemy_uid: int) -> int:
	var i: int = _index.get(enemy_uid, -1)
	return i if is_alive(i) else -1


## Number of living enemies (count also includes enemies killed this frame, until the next step).
func living() -> int:
	return count - _dead.size()


func type_at(i: int) -> HordeEnemy:
	return types[kind[i]]


# ---------------------------------------------------------------- update

## Move everyone and rebuild the grid. Called automatically when auto_update is on.
func step(delta: float) -> void:
	flush_deaths()
	if is_instance_valid(target_node):
		target = target_node.global_position
	_time += delta
	_freeze = maxf(_freeze - delta, 0.0)
	var slow := 0.0 if _freeze > 0.0 else speed_scale
	var fade := maxf(1.0 - delta * 8.0, 0.0)
	_cache_types()
	# local copies of per-type settings: reading Resource properties per enemy is the slow part of GDScript
	var t_speed := _t_speed
	var t_behavior := _t_behavior
	var t_inv_mass := _t_inv_mass
	var tgt := target
	var sep := separation
	var recycle := recycle_distance
	var cells := _cell_items
	var cstart := _cell_start
	var ccount := _cell_count
	for i in count:
		if hp[i] <= 0.0:
			continue
		var t := kind[i]
		var p := pos[i]
		var to := tgt - p
		var dist := to.length()
		var dir := to / dist if dist > 0.001 else Vector2.ZERO
		if controlled[i] == 0:
			var v := Vector2.ZERO
			var b := t_behavior[t]
			if b == 0:                                        # CHASE
				v = dir * (t_speed[t] * slow)
			elif b == 2:                                      # WANDER
				aux[i] += randf_range(-2.5, 2.5) * delta
				v = Vector2.from_angle(aux[i]) * (t_speed[t] * slow)
			if sep > 0.0:
				# cheap crowd spacing: push away from up to 8 others in the same cell
				var c := _cell_of[i]
				if c >= 0:
					var s0 := cstart[c]
					var e0 := mini(s0 + ccount[c], s0 + 8)
					var r := radius[i]
					var k := sep * t_inv_mass[t]
					for n in range(s0, e0):
						var j := cells[n]
						if j == i or j >= count:
							continue
						var off := p - pos[j]
						var l2 := off.length_squared()
						var rr := r + radius[j]
						if l2 < rr * rr and l2 > 0.0001:
							var l := sqrt(l2)
							v += off * ((rr - l) * k / l)
			if recycle > 0.0 and dist > recycle:
				p = tgt - dir * recycle * 0.6 + Vector2(randf_range(-120, 120), randf_range(-120, 120))
			var pv := push[i]
			if pv != Vector2.ZERO:
				p += (v + pv) * delta
				push[i] = pv * fade if pv.length_squared() > 1.0 else Vector2.ZERO
			else:
				p += v * delta
			pos[i] = p
		elif push[i] != Vector2.ZERO:
			push[i] = Vector2.ZERO
		if flash[i] > 0.0:
			flash[i] -= delta
	_rebuild_grid()


# per-type settings copied into packed arrays once per frame (types are few; enemies are many)
var _t_speed := PackedFloat32Array()
var _t_behavior := PackedInt32Array()
var _t_inv_mass := PackedFloat32Array()
var _t_face := PackedByteArray()
var _t_wobble := PackedFloat32Array()
var _t_frames := PackedInt32Array()
var _t_fps := PackedFloat32Array()


func _cache_types() -> void:
	var n := types.size()
	if _t_speed.size() != n:
		_t_speed.resize(n); _t_behavior.resize(n); _t_inv_mass.resize(n)
		_t_face.resize(n); _t_wobble.resize(n); _t_frames.resize(n); _t_fps.resize(n)
	for t in n:
		var d := types[t]
		_t_speed[t] = d.speed
		_t_behavior[t] = d.behavior
		_t_inv_mass[t] = 1.0 / maxf(d.mass, 0.01)
		_t_face[t] = 1 if d.face_target else 0
		_t_wobble[t] = d.wobble
		_t_frames[t] = maxi(d.frames, 1)
		_t_fps[t] = d.fps


func _rebuild_grid() -> void:
	if _cell_count.size() != grid_cells * grid_cells:
		_alloc_grid()
	var center := target if grid_follows_target else grid_center
	_origin = center - Vector2(grid_cells, grid_cells) * cell_size * 0.5
	_cell_count.fill(0)
	if _cell_items.size() < count:
		_cell_items.resize(maxi(count, 64) * 2)
	var inv := 1.0 / cell_size
	var last := grid_cells - 1
	for i in count:
		if hp[i] <= 0.0:
			_cell_of[i] = -1
			continue
		var p := pos[i] - _origin
		var c := clampi(int(p.y * inv), 0, last) * grid_cells + clampi(int(p.x * inv), 0, last)
		_cell_of[i] = c
		_cell_count[c] += 1
	var run := 0
	var cells := grid_cells * grid_cells
	for c in cells:
		_cell_start[c] = run
		run += _cell_count[c]
	_cell_start[cells] = run
	_fill.fill(0)
	for i in count:
		var c := _cell_of[i]
		if c < 0:
			continue
		_cell_items[_cell_start[c] + _fill[c]] = i
		_fill[c] += 1


## Remove enemies that died since the last step. step() calls this for you.
func flush_deaths() -> void:
	if _dead.is_empty():
		return
	_dead.sort()
	var last := -1
	for k in range(_dead.size() - 1, -1, -1):
		var i := _dead[k]
		if i != last:
			_remove(i)
			last = i
	_dead.clear()


func _remove(i: int) -> void:
	_index.erase(uid[i])
	var j := count - 1
	if i != j:
		pos[i] = pos[j]; push[i] = push[j]; hp[i] = hp[j]; max_hp[i] = max_hp[j]; kind[i] = kind[j]
		uid[i] = uid[j]; radius[i] = radius[j]; size[i] = size[j]; tint[i] = tint[j]; flash[i] = flash[j]
		aux[i] = aux[j]; controlled[i] = controlled[j]
		_cell_of[i] = _cell_of[j]
		_index[uid[i]] = i
	count -= 1
	# the grid still points at the old slot until the next rebuild; queries check i < count and hp > 0


# ---------------------------------------------------------------- queries

## Indices of living enemies whose bodies touch the circle.
func query_circle(center: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var pad := r + cell_size
	var a := center - _origin - Vector2(pad, pad)
	var b := center - _origin + Vector2(pad, pad)
	var last := grid_cells - 1
	var x0 := clampi(int(a.x / cell_size), 0, last)
	var y0 := clampi(int(a.y / cell_size), 0, last)
	var x1 := clampi(int(b.x / cell_size), 0, last)
	var y1 := clampi(int(b.y / cell_size), 0, last)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var c := cy * grid_cells + cx
			var s := _cell_start[c]
			for k in range(s, s + _cell_count[c]):
				var i := _cell_items[k]
				if i >= count or hp[i] <= 0.0:
					continue
				var rr := r + radius[i]
				if pos[i].distance_squared_to(center) <= rr * rr:
					out.append(i)
	return out


## Indices of living enemies whose centers are inside the rectangle (box selection, lasers, screen-wide bombs).
func query_rect(rect: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	var a := rect.position - _origin - Vector2(cell_size, cell_size)
	var b := rect.end - _origin + Vector2(cell_size, cell_size)
	var last := grid_cells - 1
	var x0 := clampi(int(a.x / cell_size), 0, last)
	var y0 := clampi(int(a.y / cell_size), 0, last)
	var x1 := clampi(int(b.x / cell_size), 0, last)
	var y1 := clampi(int(b.y / cell_size), 0, last)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var c := cy * grid_cells + cx
			var s := _cell_start[c]
			for k in range(s, s + _cell_count[c]):
				var i := _cell_items[k]
				if i < count and hp[i] > 0.0 and rect.has_point(pos[i]):
					out.append(i)
	return out


## Index of the closest living enemy within max_dist of point, or -1. exclude_uids: skip these (chain lightning).
func nearest(point: Vector2, max_dist: float = 1000.0, exclude_uids: PackedInt32Array = PackedInt32Array()) -> int:
	var best := -1
	var best_d := max_dist * max_dist
	var r := cell_size * 1.5
	while true:
		for i in query_circle(point, minf(r, max_dist)):
			if not exclude_uids.is_empty() and exclude_uids.has(uid[i]):
				continue
			var d := pos[i].distance_squared_to(point)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0 or r >= max_dist:
			return best
		r *= 2.0
	return best


## A random living enemy within r of point, or -1 (lightning strikes, random targeting).
func random_near(point: Vector2, r: float) -> int:
	var hits := query_circle(point, r)
	return -1 if hits.is_empty() else hits[randi() % hits.size()]


## Total contact_damage of every enemy touching the circle. Call it with your player's position and radius.
func contact_damage(center: Vector2, r: float) -> float:
	var total := 0.0
	for i in query_circle(center, r):
		total += types[kind[i]].contact_damage
	return total


# ---------------------------------------------------------------- changing enemies

## Hurt enemy i. knockback is a velocity (pixels/second) added to its push, divided by its mass.
## Returns true if this hit killed it.
func damage(i: int, amount: float, knockback: Vector2 = Vector2.ZERO) -> bool:
	if not is_alive(i):
		return false
	hp[i] -= amount
	flash[i] = 0.1
	if controlled[i] == 0 and knockback != Vector2.ZERO:
		push[i] += knockback / maxf(types[kind[i]].mass * size[i], 0.1)
	if emit_damage_signal:
		enemy_damaged.emit(uid[i], amount, pos[i])
	if hp[i] <= 0.0:
		_die(i)
		return true
	return false


## Hurt the enemy with this uid. Returns true if it died.
func damage_uid(enemy_uid: int, amount: float, knockback: Vector2 = Vector2.ZERO) -> bool:
	return damage(index_of(enemy_uid), amount, knockback)


## Hurt every enemy touching a circle, pushing them away from its center. Returns how many died.
func damage_circle(center: Vector2, r: float, amount: float, knockback: float = 0.0) -> int:
	var kills := 0
	for i in query_circle(center, r):
		var away := (pos[i] - center).normalized() * knockback if knockback != 0.0 else Vector2.ZERO
		if damage(i, amount, away):
			kills += 1
	return kills


## Kill enemy i outright (emits enemy_killed unless silent).
func kill(i: int, silent: bool = false) -> void:
	if not is_alive(i):
		return
	hp[i] = 0.0
	if silent:
		_dead.append(i)
	else:
		_die(i)


## Remove every enemy, without signals (new level, game over).
func clear() -> void:
	count = 0
	_dead.clear()
	_index.clear()
	_rebuild_grid()


## Stop all movement for a while (a freeze bomb). Knockback still applies.
func freeze(seconds: float) -> void:
	_freeze = maxf(_freeze, seconds)


## Take over (or hand back) an enemy's movement. Controlled enemies keep taking damage and being drawn,
## but Horde no longer moves them: set pos[i] yourself (a boss with its own pattern, an enemy being carried).
func set_controlled(i: int, on: bool) -> void:
	if is_alive(i):
		controlled[i] = 1 if on else 0


func _die(i: int) -> void:
	hp[i] = 0.0
	_dead.append(i)
	enemy_killed.emit(uid[i], types[kind[i]], pos[i])


# ---------------------------------------------------------------- drawing

## Fill the draw batches. Called automatically when auto_update is on.
func render() -> void:
	_cache_types()
	for b in _batches:
		b.begin(count)
	var t_face := _t_face
	var t_wobble := _t_wobble
	var t_frames := _t_frames
	var t_fps := _t_fps
	var tx := target.x
	var time := _time
	for i in count:
		if hp[i] <= 0.0:
			continue
		var t := kind[i]
		var sc := size[i]
		var sx := -sc if t_face[t] == 1 and pos[i].x > tx else sc
		var sy := sc
		var w := t_wobble[t]
		if w > 0.0:
			sy = sc * (1.0 + sin(time * 7.5 + uid[i]) * w)
		var frame := 0
		var fr := t_frames[t]
		if fr > 1:
			frame = int(time * t_fps[t] + uid[i] * 0.618 * fr)
		_batches[t].put_scaled(pos[i], sx, sy, tint[i], frame, 1.0 if flash[i] > 0.0 else 0.0)
	for b in _batches:
		b.end()


## How many enemies were drawn last frame (all types).
func drawn() -> int:
	var n := 0
	for b in _batches:
		n += b.drawn()
	return n
