class_name HordeBatch
extends MultiMeshInstance2D
## Draws many copies of one texture in a single draw call. Fill it every frame:
##   batch.begin(n)  then  batch.put(...) up to n times  then  batch.end()
## HordeManager uses one per enemy type. You can also use it yourself for bullets, pickups or particles.
##
## The texture can be a horizontal strip of animation frames (set `frames` in setup()); each instance picks
## its own frame. Each instance also has its own tint and a 0..1 white "hit flash".

const STRIDE := 16   # floats per instance: 8 for the 2D transform, 4 for the color, 4 for custom data

const _SHADER := preload("res://addons/horde/horde_sprite.gdshader")

var _buf := PackedFloat32Array()
var _n := 0
var _cap := 0
var _frames := 1


## tex: the image (or strip of frames). size: drawn size of one frame in pixels (zero = the frame's own size).
func setup(tex: Texture2D, size: Vector2 = Vector2.ZERO, frames: int = 1) -> void:
	texture = tex
	_frames = maxi(frames, 1)
	var frame_size := Vector2(tex.get_width() / float(_frames), tex.get_height())
	var half := (size if size != Vector2.ZERO else frame_size) * 0.5
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	# Instances move every frame. A fixed, huge bounds box stops the renderer from culling the whole batch
	# with stale bounds (which, in web exports, makes everything vanish and pop back in).
	multimesh.custom_aabb = AABB(Vector3(-1.0e6, -1.0e6, -1.0), Vector3(2.0e6, 2.0e6, 2.0))
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER
	mat.set_shader_parameter("frames", float(_frames))
	material = mat
	_grow(64)


func _grow(cap: int) -> void:
	_cap = cap
	multimesh.instance_count = cap
	multimesh.visible_instance_count = 0
	_buf.resize(cap * STRIDE)


## Start a frame. `expected` is the most instances you will put this frame (the buffer grows to fit).
func begin(expected: int) -> void:
	if expected > _cap:
		_grow(maxi(expected, _cap * 2))
	_n = 0


## Add one instance. scale_xy can be negative to mirror. frame: which frame of the strip. flash: 0..1 white.
func put(pos: Vector2, scale_xy: Vector2 = Vector2.ONE, angle: float = 0.0, tint: Color = Color.WHITE, frame: int = 0, flash: float = 0.0) -> void:
	if _n >= _cap:
		return
	var c := cos(angle)
	var s := sin(angle)
	var o := _n * STRIDE
	# 2D transform rows: (x.x, y.x, 0, origin.x), (x.y, y.y, 0, origin.y)
	_buf[o] = c * scale_xy.x
	_buf[o + 1] = -s * scale_xy.y
	_buf[o + 2] = 0.0
	_buf[o + 3] = pos.x
	_buf[o + 4] = s * scale_xy.x
	_buf[o + 5] = c * scale_xy.y
	_buf[o + 6] = 0.0
	_buf[o + 7] = pos.y
	_buf[o + 8] = tint.r
	_buf[o + 9] = tint.g
	_buf[o + 10] = tint.b
	_buf[o + 11] = tint.a
	_buf[o + 12] = float(frame % _frames)
	_buf[o + 13] = flash
	_buf[o + 14] = 0.0
	_buf[o + 15] = 0.0
	_n += 1


## Faster put() for the common case: no rotation. sx/sy are the x/y scale (negative mirrors).
func put_scaled(pos: Vector2, sx: float, sy: float, tint: Color, frame: int, flash: float) -> void:
	if _n >= _cap:
		return
	var o := _n * STRIDE
	_buf[o] = sx
	_buf[o + 1] = 0.0
	_buf[o + 3] = pos.x
	_buf[o + 4] = 0.0
	_buf[o + 5] = sy
	_buf[o + 7] = pos.y
	_buf[o + 8] = tint.r
	_buf[o + 9] = tint.g
	_buf[o + 10] = tint.b
	_buf[o + 11] = tint.a
	_buf[o + 12] = frame % _frames
	_buf[o + 13] = flash
	_n += 1


## Finish the frame and upload everything in one go.
func end() -> void:
	multimesh.buffer = _buf
	multimesh.visible_instance_count = _n


## How many instances were drawn last frame.
func drawn() -> int:
	return _n
