class_name DemoArt
## Example art for the demos. Each picture in demo/art is picked up by file name.
## Delete the folder (or one file) and the demos fall back to the placeholders drawn in code.
## To try your own art, save a PNG with the same name: square frames, facing right. A picture wider than it is
## tall is read as a strip of square animation frames (grunt.png is 4 frames).
## Your own game doesn't need this file: set HordeEnemy.texture to any Texture2D.

static var _cache := {}


static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var path := "res://demo/art/%s.png" % name
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_cache[name] = t
	return t


## Gives an enemy type its picture if there is one. The number of frames comes from the picture's shape.
static func dress(e: HordeEnemy, name: String, size_mult := 3.4) -> void:
	var t := tex(name)
	if t == null:
		return
	e.texture = t
	e.frames = maxi(1, roundi(float(t.get_width()) / float(t.get_height())))
	e.draw_size = Vector2.ONE * e.radius * size_mult
