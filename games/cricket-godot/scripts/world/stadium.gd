class_name Stadium
extends Node3D
## The ground: turf, pitch, rope, boards, stands with crowd, sight screens, scoreboard, sky and light.

const LIGHTS := { # sun, ambient strength, exposure, and how bright the photographed sky and rendered stands are
	"day": { "sun": "fff1da", "sun_e": 1.40, "pos": Vector3(-38, 62, -34), "fog": "c3d3e2", "exp": 1.35, "night": 0.0, "env": 1.8, "sky": "sky_day", "level": 0.80, "gain": 1.12, "ground": "56702c" },
	"dusk": { "sun": "ffb47a", "sun_e": 1.27, "pos": Vector3(-62, 24, 30), "fog": "a99aa8", "exp": 1.2, "night": 0.55, "env": 1.9, "sky": "sky_dusk", "level": 0.75, "gain": 1.0, "ground": "3c4a22" },
	"night": { "sun": "f1f5ff", "sun_e": 1.34, "pos": Vector3(-34, 58, 30), "fog": "141b28", "exp": 1.15, "night": 1.0, "env": 1.45, "sky": "", "level": 1.0, "gain": 0.82, "ground": "30431a" },
}
# fictional sponsors only
const SPONSORS := [
	["VAJRA BATS", "8f1d2c", "fff4dd"], ["Monsoon Tea", "0f5b46", "f6e7b8"], ["KITE MOBILE", "1b4fa0", "ffffff"],
	["Saffron Bank", "d9701a", "fff6e6"], ["LONGLEG AIR", "0b2f4f", "ffd36b"], ["Gully Cola", "b3161f", "ffffff"],
	["MAIDAN PAINTS", "f1ece0", "1d2a24"], ["Tenth Over Tyres", "1b1c1f", "f3c43c"],
]
const SOIL := { "Flat": ["d9bd90", 0.04], "Balanced": ["cfb487", 0.14], "Green": ["b9b77c", 0.62], "Bouncy": ["d2b892", 0.10], "Dry": ["d8b07d", 0.0], "Turning": ["c99f70", 0.0] }
# height profile of each bowl: runs of [radius, height] for a 70 m ground
const PROFILE := {
	"bowl": [[[79.4, -3], [79.4, 2.5]], [[79.5, 2.4], [94.6, 9.7]], [[94.6, 9.7], [94.6, 10.3], [92.7, 10.3], [92.7, 13], [90.9, 13], [90.9, 15.4]], [[91.2, 15.3], [107.4, 26.5]], [[107.4, 26.5], [107.4, 29.4]], [[109, 30.2], [100, 31.7], [92, 31.7], [82.4, 29.8]], [[82.4, 29.8], [82.4, 34.5]]],
	"oval": [[[79.4, -3], [79.4, 2.4]], [[79.5, 2.3], [93.3, 9]], [[93.3, 9], [98.5, 11]], [[99, 10.8], [99, 60]]],
}

signal lit                           ## a sky or stand picture has arrived

var light: Dictionary
var venue: Dictionary
var rope := 70.0
var time_of_day := "day"
var kind := "bowl"
var top_r := 100.0
var clock := 0.0
var cheer := 0.0
var environment := Environment.new()
var sky_mat := ShaderMaterial.new()
var stands_mat: ShaderMaterial
var led_mat: ShaderMaterial
var pitch_mat: ShaderMaterial
var screen: SubViewport
var screen_data := { "t": "PAVILION END", "s": "", "l": [] }
var _led_t := 0.0
var _ads: Texture2D
var _wanted := {}                    ## picture path -> what to do with it
var _build := 0

func _init() -> void:
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

func build(v: Dictionary, time: String, soil: String, quality: int, white: bool) -> void:
	for c in get_children():
		c.queue_free()
	_build += 1
	venue = v
	time_of_day = time
	light = LIGHTS[time]
	rope = v.size
	kind = "bowl" if v.tiers > 1 else "oval"
	_sky()
	_turf(soil)
	_pitch(soil)
	_rope()
	_boards()
	_stands(quality)
	_sight_screens(white)
	_scoreboard()

func _want(path: String, then: Callable) -> void:
	if ResourceLoader.has_cached(path):
		then.call(load(path))
		return
	ResourceLoader.load_threaded_request(path)
	_wanted[path] = then

func loading() -> bool:
	return not _wanted.is_empty()

func _sky() -> void:
	sky_mat.set_shader_parameter("has_photo", 0.0)
	sky_mat.set_shader_parameter("has_stands", 0.0)
	sky_mat.set_shader_parameter("night", light.night)
	sky_mat.set_shader_parameter("level", light.level)
	sky_mat.set_shader_parameter("gain", light.gain)
	sky_mat.set_shader_parameter("haze", Color(light.fog))
	sky_mat.set_shader_parameter("ground", Color(light.ground))
	sky_mat.set_shader_parameter("sun_az", atan2(light.pos.x, -light.pos.z))
	sky_mat.set_shader_parameter("turn", venue.hills * 0.131)
	if light.sky:
		_want("res://assets/stadium/%s.webp" % light.sky, func(t):
			sky_mat.set_shader_parameter("photo", t)
			sky_mat.set_shader_parameter("has_photo", 1.0)
			lit.emit()
		)

func _mesh(m: Mesh, mat: Material, y := 0.0, shadows := false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = mat
	n.position.y = y
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func _plain(col: String, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.roughness = rough
	m.metallic = metal
	return m

func _shader(name: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

func _turf(soil: String) -> void:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * (rope + 10.5) * 2.0
	var dry: float = { "Dry": 0.55, "Turning": 0.4, "Flat": 0.2, "Bouncy": 0.15 }.get(soil, 0.0)
	_mesh(p, _shader("turf", { "grass": load("res://assets/ground/grass.webp"), "grass_n": load("res://assets/ground/grass_n.webp"), "rope": rope, "dry": dry, "bands": int(venue.hills) % 2 == 1 }))
	var o := PlaneMesh.new()
	o.size = Vector2.ONE * 230.0
	_mesh(o, _plain("33452c"), -0.06)

func _pitch(soil: String) -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(3.5, 25)
	var k: Array = SOIL.get(soil, SOIL.Balanced)
	pitch_mat = _shader("pitch", { "soil": load("res://assets/ground/pitch.webp"), "soil_n": load("res://assets/ground/pitch_n.webp"), "tint": Color(k[0]), "green": k[1], "cracks": 1.0 if soil in ["Dry", "Turning"] else 0.25, "wear": 0.0 })
	pitch_mat.render_priority = 1
	_mesh(p, pitch_mat, 0.006)

func _rope() -> void:
	var t := TorusMesh.new()
	t.inner_radius = rope - 0.12
	t.outer_radius = rope + 0.12
	t.rings = 180
	t.ring_segments = 8
	var m := _plain("f5f3ec", 0.8)
	m.uv1_scale = Vector3(110, 1, 1)
	_mesh(t, m, 0.08)
	Painter.paint(self, Vector2i(256, 32), func(c: Control):
		c.draw_rect(Rect2(0, 0, 256, 32), Color("f5f3ec"))
		c.draw_rect(Rect2(128, 0, 128, 32), Color("a81f2d"))
		Painter.text(c, "PAVILION END", 12, 16, 20, Color("a81f2d"), 700)
		Painter.text(c, "PAVILION END", 140, 16, 20, Color.WHITE, 700)
	, func(tex): m.albedo_color = Color.WHITE; m.albedo_texture = tex)

func _ring(r0: float, r1: float, h: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg + 1:
		var a := float(i) / seg * TAU
		for j in 2:
			st.set_uv(Vector2(1.0 - float(i) / seg, 1.0 - j))
			var r := r1 if j else r0
			st.set_normal(Vector3(-sin(a), 0, -cos(a)))
			st.add_vertex(Vector3(sin(a) * r, h * (j - 0.5), cos(a) * r))
	for i in seg:
		var b := i * 2
		for k in [0, 1, 3, 0, 3, 2]:
			st.add_index(b + k)
	return st.commit()

func _boards() -> void:
	led_mat = _shader("boards", { "bright": 0.62 + 0.5 * light.night, "show": 0.0 })
	_mesh(_ring(rope + 4.32, rope + 4.2, 1.0, 144), led_mat, 0.55)
	var back := _plain("20262b")
	back.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(_ring(rope + 4.7, rope + 4.45, 1.05, 72), back, 0.52)
	if _ads:
		led_mat.set_shader_parameter("ads", _ads)
		return
	Painter.paint(self, Vector2i(2048, 512), func(c: Control):
		for i in SPONSORS.size():
			var s: Array = SPONSORS[i]
			var x := i / 4 * 1024.0
			var y := i % 4 * 128.0
			c.draw_rect(Rect2(x, y, 1024, 128), Color(s[1]))
			var w: float = Painter.text(c, s[0], x + 60, y + 66, 92 if s[0] == s[0].to_upper() else 98, Color(s[2]), 800)
			c.draw_rect(Rect2(x + 90 + w, y + 60, maxf(0, 860 - w), 10), Color(s[2]))
	, func(tex): _ads = tex; led_mat.set_shader_parameter("ads", tex))

## Show a message on the boards for a few seconds.
func flash(text: String, bg: Color, fg: Color) -> void:
	Painter.paint(self, Vector2i(1024, 128), func(c: Control):
		c.draw_rect(Rect2(0, 0, 1024, 128), bg)
		Painter.text(c, text + "   " + text, 40, 66, 108, fg, 900, 0, 960)
	, func(tex): led_mat.set_shader_parameter("message", tex); _led_t = 5.0)

func _stands(quality: int) -> void:
	var k := rope / 70.0
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var seg := 96
	for run in PROFILE[kind]:
		for j in run.size():
			var b := pos.size()
			for i in seg + 1:
				var a := float(i) / seg * TAU
				pos.append(Vector3(sin(a) * run[j][0] * k, 8.0 + (run[j][1] - 8.0) * k, cos(a) * run[j][0] * k))
				uv.append(Vector2(1.0 - float(i) / seg, 0))
			if j:
				for i in seg:
					var p := b - seg - 1 + i
					var q := b + i
					idx.append_array([p, q, q + 1, p, q + 1, p + 1])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	top_r = 100.0 * k
	stands_mat = _shader("stands", { "gain": light.gain, "night": light.night, "turn": venue.hills * 0.131, "ready": 0.0, "ready_loud": 0.0, "suites": 1.0 if kind == "bowl" else 0.0 })
	stands_mat.render_priority = -4
	_mesh(m, stands_mat)
	var small := quality < 1 or OS.has_feature("mobile") or not ResourceLoader.exists("res://assets/stadium/st_%s_%s_calm.webp" % [kind, time_of_day])
	var path := "res://assets/stadium/st_%s_%s_%%s%s.webp" % [kind, time_of_day, "_s" if small else ""]
	var mat := stands_mat
	_want(path % "calm", func(t):
		mat.set_shader_parameter("calm", t)
		mat.set_shader_parameter("ready", 1.0)
		sky_mat.set_shader_parameter("stands", t)
		sky_mat.set_shader_parameter("has_stands", 1.0)
		lit.emit()
	)
	_want(path % "loud", func(t):
		mat.set_shader_parameter("loud", t)
		mat.set_shader_parameter("ready_loud", 1.0)
	)

func _sight_screens(white: bool) -> void:
	var w := 10.5
	var h := 5.0
	var face := _plain("12171b" if white else "e9ebe6", 0.7)
	var frame := _plain("8d9499", 0.45, 0.5)
	for s in [1, -1]:
		var g := Node3D.new()
		g.position.z = s * (rope + 5.6)
		if s > 0:
			g.rotation.y = PI
		add_child(g)
		var q := QuadMesh.new()
		q.size = Vector2(w, h)
		var n := MeshInstance3D.new()
		n.mesh = q
		n.material_override = face
		n.position.y = h / 2 + 0.5
		g.add_child(n)
		var bars := [[0, 0.45, w + 0.2, 0.1], [0, h + 0.55, w + 0.2, 0.1], [-w / 2, h / 2 + 0.5, 0.1, h], [w / 2, h / 2 + 0.5, 0.1, h]]
		for i in range(1, 11):
			bars.append([-w / 2 + i * w / 11.0, h / 2 + 0.5, 0.025, h])
		for b in bars:
			var bm := BoxMesh.new()
			bm.size = Vector3(b[2], b[3], 0.16 if b[2] > 0.05 and b[3] > 0.05 else 0.02)
			var bn := MeshInstance3D.new()
			bn.mesh = bm
			bn.material_override = frame if bm.size.z > 0.1 else _plain("1a2025" if white else "dcdfda")
			bn.position = Vector3(b[0], b[1], 0)
			g.add_child(bn)

func _scoreboard() -> void:
	screen = Painter.sheet(Vector2i(768, 432), _draw_screen)
	add_child(screen)
	var k := rope / 70.0
	var a := -2.35
	var bowl := kind == "bowl"
	var r := (83.0 if bowl else 97.0) * k
	var y := 23.4 if bowl else 17.0
	var g := Node3D.new()
	add_child(g)
	g.position = Vector3(sin(a) * r, y, cos(a) * r)
	g.look_at_from_position(g.position, Vector3(0, 6, 0), Vector3.UP, true)
	if bowl:
		g.scale = Vector3.ONE * 0.62
	var q := QuadMesh.new()
	q.size = Vector2(22, 12.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	m.albedo_texture = screen.get_texture()
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = m
	g.add_child(n)
	var box := _plain("1b2024")
	var bm := BoxMesh.new()
	bm.size = Vector3(23.4, 13.8, 0.8)
	var bn := MeshInstance3D.new()
	bn.mesh = bm
	bn.material_override = box
	bn.position.z = -0.5
	g.add_child(bn)
	if not bowl:
		for x in [-8, 8]:
			var leg := BoxMesh.new()
			leg.size = Vector3(1, y, 1)
			var ln := MeshInstance3D.new()
			ln.mesh = leg
			ln.material_override = box
			ln.position = Vector3(x, -y / 2 - 3, -1)
			g.add_child(ln)

func board(d: Dictionary) -> void:
	screen_data = d
	if screen:
		screen.get_child(0).queue_redraw()
		screen.render_target_update_mode = SubViewport.UPDATE_ONCE

func _draw_screen(c: Control) -> void:
	var d := screen_data
	c.draw_rect(Rect2(0, 0, 768, 432), Color("10201a"))
	c.draw_rect(Rect2(0, 0, 768, 74), Color("1b352b"))
	Painter.text(c, d.t, 28, 38, 44, Color("f4ead2"), 800, 0, 710)
	if d.get("big"):
		Painter.text(c, d.big, 384, 252, 230, Color("f4c23c"), 900, 1, 700)
		return
	Painter.text(c, d.s, 28, 160, 150, Color.WHITE, 900, 0, 710)
	for i in d.l.size():
		var col := Color("f4ead2") if i < 2 else Color("f4c23c")
		Painter.text(c, d.l[i][0], 28, 270 + i * 54, 42, col, 700)
		Painter.text(c, str(d.l[i][1]), 740, 270 + i * 54, 42, col, 700, 2)

func step(dt: float) -> void:
	clock += dt
	for path in _wanted.keys():
		var s := ResourceLoader.load_threaded_get_status(path)
		if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var then: Callable = _wanted[path]
		_wanted.erase(path)
		if s == ResourceLoader.THREAD_LOAD_LOADED:
			then.call(ResourceLoader.load_threaded_get(path))
	if stands_mat:
		stands_mat.set_shader_parameter("time", fmod(clock, 3600.0))
		stands_mat.set_shader_parameter("cheer", cheer)
		led_mat.set_shader_parameter("time", fmod(clock, 3600.0))
		if _led_t > 0.0:
			_led_t -= dt
			led_mat.set_shader_parameter("show", clampf(_led_t * 3.0, 0.0, 1.0))
