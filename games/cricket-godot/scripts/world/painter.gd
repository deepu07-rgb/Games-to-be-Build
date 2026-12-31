class_name Painter
extends RefCounted
## Draws text and shapes into a texture: shirt names, sponsor boards, the rope and LED messages.

const COND := "res://assets/fonts/BarlowCondensed-%d.woff2"
static var _fonts := {}

static func font(weight := 800) -> Font:
	if not _fonts.has(weight):
		_fonts[weight] = load(COND % weight)
	return _fonts[weight]

class Sheet extends Control:
	var job: Callable
	func _draw() -> void:
		job.call(self)

static func sheet(size: Vector2i, job: Callable) -> SubViewport:
	var v := SubViewport.new()
	v.size = size
	v.transparent_bg = true
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var s := Sheet.new()
	s.size = size
	s.job = job
	v.add_child(s)
	return v

## Renders once and hands the finished texture to done.
static func paint(host: Node, size: Vector2i, job: Callable, done: Callable) -> void:
	var v := sheet(size, job)
	host.add_child(v)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(v):
		return
	var img := v.get_texture().get_image()
	v.queue_free()
	if img == null:
		return
	img.generate_mipmaps()
	done.call(ImageTexture.create_from_image(img))

## Text whose baseline box is centred on y. Returns its width.
static func text(c: Control, s: String, x: float, y: float, size: int, col: Color, weight := 800, align := 0, max_w := 0.0, outline := 0, out_col := Color.BLACK) -> float:
	var f := font(weight)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	while max_w > 0.0 and w > max_w and size > 12:
		size -= 2
		w = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(x - w * align * 0.5, y + (f.get_ascent(size) - f.get_descent(size)) * 0.5)
	if outline:
		c.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, out_col)
	c.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w
