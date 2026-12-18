class_name HordePlaceholder
extends RefCounted
## Placeholder sprites drawn in code, so Horde works before you have any art.
## Used automatically when a HordeEnemy has no texture. Swap in your own textures whenever you like.

static var _cache: Dictionary = {}


## A filled shape with a dark outline and two eyes. shape: 0 circle, 1 square, 2 triangle, 3 diamond.
static func creature(color: Color, shape: int = 0, size: int = 64, eyes: bool = true) -> Texture2D:
	var key := "c_%s_%d_%d_%s" % [color.to_html(), shape, size, eyes]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_draw_creature(img, Vector2(size, size) * 0.5, size * 0.42, Vector2.ONE, color, shape, 1.0 if eyes else -1.0)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## The same creature as a horizontal strip of `frames` animation frames: a little hop, and a blink at the end.
## Handy for trying out HordeEnemy.frames before you have animated art.
static func creature_strip(color: Color, shape: int = 0, size: int = 64, frames: int = 4) -> Texture2D:
	var key := "s_%s_%d_%d_%d" % [color.to_html(), shape, size, frames]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size * frames, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for f in frames:
		var t := float(f) / frames
		var squash := 1.0 + sin(t * TAU) * 0.08
		var stretch := Vector2(1.0 / squash, squash)
		var c := Vector2(size * (f + 0.5), size * 0.5 + (1.0 - squash) * size * 0.3)
		var blink := 0.15 if f == frames - 1 else 1.0
		_draw_creature(img, c, size * 0.40, stretch, color, shape, blink)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## A soft round dot (bullets, pickups, particles). hard = a solid ball with a highlight.
static func dot(color: Color, size: int = 32, hard: bool = false) -> Texture2D:
	var key := "d_%s_%d_%s" % [color.to_html(), size, hard]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := (Vector2(x + 0.5, y + 0.5) - c).length() / (size * 0.5)
			var a := 0.0
			if hard:
				a = 1.0 if d < 0.85 else (clampf((1.0 - d) / 0.15, 0.0, 1.0))
			else:
				a = clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a)
			var col := color.lightened(clampf(0.6 - d, 0.0, 0.6)) if hard else color
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a * color.a))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# eyes: <0 none, otherwise how open they are (1 = fully open)
static func _draw_creature(img: Image, c: Vector2, r: float, stretch: Vector2, color: Color, shape: int, eyes: float) -> void:
	var outline := color.darkened(0.6)
	var x0 := maxi(int(c.x - r * 1.4), 0)
	var x1 := mini(int(c.x + r * 1.4) + 1, img.get_width())
	var y0 := maxi(int(c.y - r * 1.4), 0)
	var y1 := mini(int(c.y + r * 1.4) + 1, img.get_height())
	for y in range(y0, y1):
		for x in range(x0, x1):
			var p := (Vector2(x + 0.5, y + 0.5) - c) / stretch
			var d := _shape_dist(p, r, shape)       # < 0 inside
			if d < -2.5:
				var shade := clampf(0.15 - p.y / (r * 4.0), -0.1, 0.25)
				img.set_pixel(x, y, color.lightened(shade) if shade > 0.0 else color.darkened(-shade))
			elif d < 0.5:
				img.set_pixel(x, y, outline)
	if eyes < 0.0:
		return
	for s in [-1.0, 1.0]:
		var e := c + Vector2(s * r * 0.32, -r * 0.12) * stretch
		if eyes < 0.5:
			for x in range(int(e.x - r * 0.14), int(e.x + r * 0.14) + 1):
				for y in range(int(e.y - 1), int(e.y + 1)):
					if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
						img.set_pixel(x, y, Color(0.08, 0.06, 0.1))
		else:
			_disc(img, e, r * 0.16, Color(1, 1, 1))
			_disc(img, e + Vector2(0, r * 0.03), r * 0.08, Color(0.08, 0.06, 0.1))


static func _shape_dist(p: Vector2, r: float, shape: int) -> float:
	match shape:
		1:
			var q := p.abs()
			return maxf(q.x, q.y) - r * 0.86
		2:
			var k := sqrt(3.0)
			var q := Vector2(absf(p.x), -p.y - r * 0.15)
			var d1 := (k * q.x + q.y) * 0.5 - r * 0.62
			var d2 := -q.y - r * 0.55
			return maxf(d1, d2)
		3:
			return (absf(p.x) + absf(p.y)) - r * 1.05
		_:
			return p.length() - r


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r - 1), int(c.y + r + 2)):
		for x in range(int(c.x - r - 1), int(c.x + r + 2)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if (Vector2(x + 0.5, y + 0.5) - c).length() <= r:
				img.set_pixel(x, y, col)
