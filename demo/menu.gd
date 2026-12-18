extends Control
## Demo menu: pick the benchmark or the arena example.

const BG := Color("1b1825")
const YELLOW := Color("ffc940")
const CREAM := Color("f6f1e7")
const MUTED := Color("aaa4b9")
const FULL_URL := "https://spare-parts-studio.itch.io/horde"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	box.add_child(_label("HORDE LITE", 84, YELLOW))
	box.add_child(_label("Thousands of 2D enemies in plain GDScript", 26, CREAM))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	box.add_child(gap)
	box.add_child(_button("Benchmark: one node per enemy vs Horde", "res://demo/benchmark.tscn"))
	box.add_child(_button("Arena: a small survivors style example", "res://demo/arena.tscn"))
	var full := Button.new()
	full.text = "Get the full Horde: walls, bullets, pickups, ranged and path enemies"
	full.custom_minimum_size = Vector2(520, 56)
	full.add_theme_font_size_override("font_size", 18)
	full.add_theme_color_override("font_color", YELLOW)
	full.pressed.connect(func(): OS.shell_open(FULL_URL))
	box.add_child(full)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 18)
	box.add_child(gap2)
	box.add_child(_label("Spare Parts Studio", 18, MUTED))
	(box.get_child(3) as Button).grab_focus.call_deferred()


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, scene: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(520, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func(): get_tree().change_scene_to_file(scene))
	return b
