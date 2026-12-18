@tool
class_name HordeEnemy
extends Resource
## One kind of enemy. Create one with: FileSystem > right-click > New Resource > HordeEnemy.
## Then spawn it with  horde.spawn(my_enemy, position).

## Horde Lite has three behaviors. The full Horde adds KEEP_DISTANCE (ranged enemies that hold a range and attack)
## and FOLLOW_PATH (tower defense lanes), plus walls that the whole crowd routes around.
enum Behavior {
	CHASE = 0,        ## walk straight at the target
	WANDER = 2,       ## drift around randomly, ignoring the target (critters, ambient swarms)
	STAND_STILL = 3,  ## never moves on its own (nests, spawners, obstacles); can still be pushed
}

@export var id: StringName = &"enemy"

@export_group("Stats")
@export var max_hp: float = 10.0
@export var speed: float = 70.0             ## pixels per second
@export var radius: float = 12.0            ## collision radius in pixels
@export var mass: float = 1.0               ## heavier enemies get pushed less by knockback and by the crowd
@export var contact_damage: float = 5.0     ## used by HordeManager.contact_damage(); your game decides what it means

@export_group("Behavior")
@export var behavior: Behavior = Behavior.CHASE

@export_group("Look")
@export var texture: Texture2D              ## leave empty for a placeholder drawn in code
@export var frames: int = 1                 ## texture is a horizontal strip of this many animation frames
@export var fps: float = 8.0                ## animation speed (frames > 1 only)
@export var draw_size: Vector2 = Vector2.ZERO  ## drawn size of one frame (zero = radius * 2.6, square)
@export var face_target: bool = true        ## mirror the sprite so it faces the target
@export var wobble: float = 0.05            ## little squash-and-stretch bounce (0 = none)
@export var color: Color = Color(0.85, 0.3, 0.3)  ## placeholder color (only used when texture is empty)
@export_enum("Circle", "Square", "Triangle", "Diamond") var shape: int = 0  ## placeholder shape
