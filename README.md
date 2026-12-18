# Horde Lite

![Horde Lite arena demo](screenshots/arena.png)

**Thousands of 2D enemies in plain GDScript, for Godot 4.3+. Free and MIT licensed.**

Also on itch.io: https://spare-parts-studio.itch.io/horde-lite

Horde Lite is the free version of [Horde](https://spare-parts-studio.itch.io/horde). Same crowd engine, fewer extras.

The usual way to make an enemy in Godot is a node: a CharacterBody2D with a sprite and a collision shape.
That's great for a dozen enemies and painful for a thousand. Horde Lite keeps every enemy in flat arrays,
finds neighbors through a spatial grid, and draws each enemy type in one batched draw call.

Measured with the full Horde (Horde Lite runs the same crowd code) in Godot 4.3, whole frame on the CPU (scripts + physics + scene tree, drawing excluded),
on a 2.1 GHz server CPU, against the leanest node setup (CharacterBody2D + Sprite2D + CollisionShape2D):

| Enemies | Horde | One node per enemy |
|---|---|---|
| 1,000 | 3.2 ms | 6.9 ms |
| 2,000 | 6.5 ms | 25.3 ms |
| 4,000 | 12.5 ms | 91.3 ms |

A 60 FPS frame is 16.7 ms. Run `demo/benchmark.tscn` to see it on your own machine.

- Pure GDScript. No C++, no GDExtension, nothing to compile. Works in web exports.
- Three behaviors: chase, wander, stand still.
- Area queries, nearest enemy, contact damage, knockback, crowd spacing, freeze, slow-motion.
- Animated sprite strips, hit flash, per-enemy size and tint.
- Signals for kills and hits.
- Two demos with example pixel art (delete `demo/art` to see the placeholders) and 61 automated tests.

## The full Horde

The full [Horde](https://spare-parts-studio.itch.io/horde) adds:

- **Walls:** a flow field routes the whole crowd around obstacles, from rectangles or a TileMapLayer, and walls stop
  everything the horde moves.
- **Bullets:** pooled projectiles with pierce, homing, spreads and knockback that hit the horde and stop at walls.
- **Pickups:** XP gems and loot that fly to the player, in flat arrays and drawn in batches.
- **Two more behaviors:** keep distance (ranged enemies that hold a range and attack through a signal) and
  follow a path (tower defense lanes).
- **Four demos**, including a small tower defense and a walled top-down shooter, plus 138 tests and the guides
  `HOW_IT_WORKS.md` and `RECIPES.md`.

It uses the same folder and the same class names, so upgrading is a drop-in: replace `addons/horde` and your code
keeps working.

## Install

1. Copy the `addons/horde` folder into your project's `addons` folder.
2. Optional: Project > Project Settings > Plugins > enable Horde (only shows it in the list; nothing else needed).

## Quick start

```gdscript
extends Node2D

@onready var horde := HordeManager.new()
var bat := HordeEnemy.new()

func _ready() -> void:
	horde.target_node = $Player          # enemies chase this
	add_child(horde)
	bat.speed = 90.0
	bat.max_hp = 5.0
	horde.enemy_killed.connect(func(uid, type, pos): print("got one at ", pos))
	horde.spawn_ring(bat, $Player.global_position, 600.0, 300)   # 300 bats in a circle

func _physics_process(_delta: float) -> void:
	# an aura: hurt everything within 80 px of the player, pushing it back
	horde.damage_circle($Player.global_position, 80.0, 1.0, 200.0)
	# hurt the player when enemies touch them
	var hurt := horde.contact_damage($Player.global_position, 14.0)   # damage to apply to the player this frame
```

You can also make enemy types as resources: FileSystem > right-click > New Resource > HordeEnemy, fill in the
Inspector, and `preload()` it. Leave `texture` empty and Horde draws a placeholder shape in your chosen color.

## Indices and uids

Each enemy has an **index** `i` (0 to `count - 1`) and a **uid**.

- Indices are fast but change when enemies die (the last enemy moves into the gap). Use them within one frame:
  `for i in horde.query_circle(p, 50): horde.damage(i, 3)`.
- A uid never changes. Keep a uid to follow one enemy across frames (a homing missile's target, a boss),
  and turn it back into an index each frame with `horde.index_of(uid)` (-1 if it's dead).

Per-enemy data is in public arrays you can read: `pos`, `hp`, `max_hp`, `kind`, `uid`, `radius`, `size`, `tint`,
`push`. Change enemies through the functions below so everything stays consistent.

## HordeManager reference

### Settings (Inspector)

| Property | Default | What it does |
|---|---|---|
| `target_node` | empty | Enemies chase this node. Or leave empty and set `target` (a Vector2) yourself. |
| `auto_update` | on | Moves and draws everything each frame. Turn off to call `step(delta)` and `render()` yourself. |
| `separation` | 6.0 | How hard enemies push each other apart. 0 = they can stack (fastest). |
| `max_enemies` | 0 | Cap on living enemies (0 = none). `spawn()` returns -1 when full. |
| `recycle_distance` | 0 | Enemies farther than this from the target are moved back closer to it, on the same side (survivors style). |
| `cell_size` | 64 | Grid cell size. About twice your usual enemy radius. |
| `grid_cells` | 72 | The grid is this many cells square (72 x 64 px = 4,608 px). Enemies outside still work, just slower. |
| `grid_follows_target` | on | Keep the grid centered on the target. Turn off for fixed maps and set `grid_center`. |
| `emit_damage_signal` | on | Emit `enemy_damaged` on every hit. Turn off if unused and you hit thousands per frame. |

Also in code: `target` (Vector2), `speed_scale` (1.0 = normal), `count`, `types`.

### Spawning

| Function | Returns |
|---|---|
| `spawn(type, position, hp_multiplier = 1, size_multiplier = 1, tint = WHITE)` | uid, or -1 if at `max_enemies` |
| `spawn_ring(type, center, radius, amount, hp_multiplier = 1)` | |
| `spawn_scattered(type, center, min_radius, max_radius, amount, hp_multiplier = 1)` | |
| `register(type)` | Prepares a type's draw batch. Optional: avoids a tiny hitch on its first spawn. |

`size_multiplier` scales both the look and the collision radius, so elites and minibosses are one line:
`horde.spawn(grunt, p, 5.0, 1.8, Color(1.3, 1.1, 0.6))`.

### Finding enemies

| Function | Returns |
|---|---|
| `query_circle(center, radius)` | Indices of living enemies whose bodies touch the circle |
| `query_rect(rect)` | Indices of living enemies whose centers are inside the rectangle |
| `nearest(point, max_dist = 1000, exclude_uids = PackedInt32Array())` | Index of the closest enemy, or -1 |
| `random_near(point, radius)` | Index of a random enemy in range, or -1 |
| `contact_damage(center, radius)` | Sum of `contact_damage` of every enemy touching the circle |
| `index_of(uid)` | Index, or -1 if that enemy is dead or gone |
| `is_alive(i)`, `living()`, `type_at(i)`, `drawn()` | |

### Changing enemies

| Function | What it does |
|---|---|
| `damage(i, amount, knockback = Vector2.ZERO)` | Returns true if it died. Knockback is a velocity, divided by mass times size. |
| `damage_uid(uid, amount, knockback = Vector2.ZERO)` | Same, by uid |
| `damage_circle(center, radius, amount, knockback = 0)` | Hurts everything touching, pushed away from the center. Returns kills. |
| `kill(i, silent = false)` | Kills outright (`enemy_killed` unless silent) |
| `clear()` | Removes everyone, no signals |
| `freeze(seconds)` | Stops movement for a while |
| `set_controlled(i, true)` | Horde stops moving it; you set `pos[i]` yourself (bosses, carried enemies) |

### Signals

| Signal | When |
|---|---|
| `enemy_killed(uid, type, position)` | An enemy died. It vanishes now and leaves the arrays on the next step. |
| `enemy_damaged(uid, amount, position)` | An enemy was hit (if `emit_damage_signal`). Damage numbers, hit sounds. |

## HordeEnemy reference

| Property | Default | What it does |
|---|---|---|
| `max_hp`, `speed`, `radius`, `mass` | 10, 70, 12, 1 | Health, pixels per second, collision radius, resistance to pushes |
| `contact_damage` | 5 | Used by `contact_damage()` |
| `behavior` | CHASE | CHASE, WANDER, STAND_STILL |
| `texture` | empty | Your sprite. Empty = placeholder drawn in code. |
| `frames`, `fps` | 1, 8 | The texture is a horizontal strip of this many animation frames |
| `draw_size` | zero | Drawn size of one frame (zero = `radius` x 2.6, square) |
| `face_target` | on | Mirror the sprite to face the target |
| `wobble` | 0.05 | A little squash-and-stretch bounce |
| `color`, `shape` | | Placeholder color and shape (circle, square, triangle, diamond) |

## HordeBatch

The batched drawing Horde uses, available for your own things: particles, markers, anything drawn in bulk.

```gdscript
var bullets := HordeBatch.new()
bullets.setup(preload("res://bullet.png"), Vector2(12, 12))
add_child(bullets)
# every frame:
bullets.begin(bullet_positions.size())
for p in bullet_positions:
	bullets.put(p)
bullets.end()
```

`put(pos, scale_xy = ONE, angle = 0, tint = WHITE, frame = 0, flash = 0)`.

## Demos

Open `demo/menu.tscn` (it's the main scene) and press F5.

- **Benchmark:** the same crowd as one node per enemy and as Horde. +100, +1000, auto-ramp, switch mode.
- **Arena:** a small survivors style game: three enemy types (one animated) and golden elites, an aura,
  orbiting orbs and bolts. About 300 lines, most of it comments and HUD.

The demo code is written to be read: it's the best place to see how the pieces fit together.

## Tests

`godot --headless --path . res://tests/run_tests.tscn` runs 61 checks (including brute-force comparisons of
the area queries and nearest) and prints two performance lines. It exits with code 1 if anything fails.

## Good to know

- Keep the HordeManager at the origin with no rotation or scale: positions are global coordinates.
- Draw your sprites facing right. With `face_target` on, Horde mirrors them when the target is to the left.
- Enemies don't collide with CollisionShapes or StaticBodies (the full Horde has walls as a grid of solid cells).
  For a few enemies that need full physics, use normal nodes alongside it.
- Crowd spacing is approximate (each enemy checks up to 8 others in its grid cell). That's what keeps it fast.

Questions or bugs: sparepartsstudiohq@gmail.com

If this saved you time, a rating on its itch.io page helps other developers find it.

Get an email when a new kit or a sale goes live: https://spare-parts-studio.kit.com/profile

License: MIT (see `LICENSE.txt`). Free for any project, commercial or not.
