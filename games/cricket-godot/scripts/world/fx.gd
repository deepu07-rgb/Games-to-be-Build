class_name Fx
extends Node3D
## Ball trail, contact shadows, markers on the pitch, fireworks, confetti and dust.

const TRAIL := 18
var trail := MeshInstance3D.new()
var trail_c := Color.WHITE
var blob := MultiMeshInstance3D.new()
var mark: MeshInstance3D
var mark_c: MeshInstance3D
var timing: MeshInstance3D
var sweet: MeshInstance3D
var arrow: MeshInstance3D
var _pts := PackedVector3Array()
var _op := 0.0
var _k := 0

func _init() -> void:
	trail.mesh = ImmediateMesh.new()
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.disable_fog = true
	trail.material_override = tm
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)
	# soft shadows under feet and ball
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.28), Color(0, 0, 0, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = gt
	bm.render_priority = 2
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	pm.material = bm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pm
	mm.instance_count = 80
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-100, -1, -100), Vector3(200, 3, 200))
	blob.multimesh = mm
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	mark = _ring(0.10, 0.165, "ffd447")
	mark_c = _ring(0.0, 0.05, "ffd447")
	timing = _ring(0.92, 1.0, "ffffff", 0.8)
	sweet = _ring(0.17, 0.20, "7dff9a")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [[-0.10, 1.5], [0.10, 1.5], [0.13, 3.1], [-0.10, 1.5], [0.13, 3.1], [-0.13, 3.1], [-0.36, 3.1], [0.36, 3.1], [0, 3.75]]:
		st.add_vertex(Vector3(v[0], 0, -v[1]))
	arrow = _flat(st.commit(), "ffd447", 0.85)
	arrow.position.y = 0.016

func _flat(m: Mesh, col: String, o: float) -> MeshInstance3D:
	var k := StandardMaterial3D.new()
	k.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	k.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	k.albedo_color = Color(Color(col), o)
	k.cull_mode = BaseMaterial3D.CULL_DISABLED
	k.disable_fog = true
	k.render_priority = 3
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = k
	n.position.y = 0.014
	n.visible = false
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func _ring(a: float, b: float, col: String, o := 0.9) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var p := Vector3(cos(i * TAU / 48), 0, sin(i * TAU / 48))
		var q := Vector3(cos((i + 1) * TAU / 48), 0, sin((i + 1) * TAU / 48))
		for v in [p * a, p * b, q * b, p * a, q * b, q * a]:
			st.add_vertex(v)
	return _flat(st.commit(), col, o)

static func tint(n: MeshInstance3D, c: Color, a: float) -> void:
	n.material_override.albedo_color = Color(c, a)

func hide_marks() -> void:
	for n in [mark, mark_c, timing, sweet, arrow]:
		n.visible = false

func clear_trail() -> void:
	_pts.clear()
	_op = 0.0
	trail.visible = false

func step_trail(at: Vector3, speed: float, D: float, cam: Camera3D) -> void:
	if speed > 5.0:
		_pts.insert(0, at)
		if _pts.size() > TRAIL:
			_pts.resize(TRAIL)
	elif _pts.size():
		_pts.resize(_pts.size() - 1)
	_op += ((0.42 if speed > 12.0 else 0.0) - _op) * 0.2
	trail.visible = _pts.size() > 1 and _op > 0.01
	var im: ImmediateMesh = trail.mesh
	im.clear_surfaces()
	if not trail.visible:
		return
	var w := Flight.BR * clampf(D / 11.0, 1.0, 5.0) * 0.8
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _pts.size():
		var d := _pts[maxi(i - 1, 0)] - _pts[mini(i + 1, _pts.size() - 1)]
		var o := d.cross(_pts[i] - cam.position).normalized() * w * (1.0 - float(i) / TRAIL)
		var a := 1.0 - float(i) / (TRAIL - 1)
		for k in [1.0, -1.0]:
			im.surface_set_color(Color(trail_c, a * a * _op))
			im.surface_add_vertex(_pts[i] + o * k)
	im.surface_end()

func blobs_begin() -> void:
	_k = 0

func put_blob(at: Vector3, sx: float, sz: float, turn := 0.0) -> void:
	if _k < blob.multimesh.instance_count:
		blob.multimesh.set_instance_transform(_k, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(sx, 1, sz)), at))
		_k += 1

func blobs_end() -> void:
	blob.multimesh.visible_instance_count = _k

func _burst(at: Vector3, n: int, life: float, size: Vector2, col: Color, set_up: Callable, emissive := 1.0) -> void:
	var p := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	var q := QuadMesh.new()
	var k := StandardMaterial3D.new()
	k.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	k.vertex_color_use_as_albedo = true
	k.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	k.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	k.disable_fog = true
	k.albedo_color = Color(col.r * emissive, col.g * emissive, col.b * emissive, col.a)
	q.size = size
	q.material = k
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	m.color_ramp = ft
	set_up.call(m, k, p)
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.process_material = m
	p.draw_pass_1 = q
	p.position = at
	p.visibility_aabb = AABB(Vector3.ONE * -40, Vector3.ONE * 80)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

static func _dot() -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.width = 32
	t.height = 32
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t

func dust(at: Vector3, k: float) -> void:
	_burst(at + Vector3(0, 0.03, 0), int(10 * k), 0.7, Vector2.ONE * 0.16, Color(0.72, 0.58, 0.38, 0.4), func(m, mat, _p):
		mat.albedo_texture = _dot()
		m.direction = Vector3(0, 1, 0.6)
		m.spread = 65.0
		m.initial_velocity_min = 0.3
		m.initial_velocity_max = 1.5
		m.gravity = Vector3(0, -1.5, 0)
		m.damping_min = 1.0
		m.damping_max = 2.0
		m.scale_min = 0.5
		m.scale_max = 1.4
	)

func firework(radius: float, rich: bool) -> void:
	var a := randf() * TAU
	var at := Vector3(sin(a) * radius, randf_range(34, 56), cos(a) * radius)
	_burst(at, 160 if rich else 60, 2.1, Vector2.ONE * 0.8, Color.from_hsv(randf(), 0.75, 1.0), func(m, mat, _p):
		mat.albedo_texture = _dot()
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.direction = Vector3.UP
		m.spread = 180.0
		m.initial_velocity_min = 13.0
		m.initial_velocity_max = 17.0
		m.gravity = Vector3(0, -4, 0)
		m.damping_min = 5.0
		m.damping_max = 7.0
		m.scale_min = 0.5
		m.scale_max = 1.2
	, 3.0)

func confetti(kit: Dictionary) -> void:
	for c in [kit.shirt, kit.k2, kit.k3, "f4c23c"]:
		_burst(Vector3(0, 5.4, 0), 110, 6.5, Vector2(0.05, 0.09), Color(c), func(m, mat, p):
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			m.emission_box_extents = Vector3(4.5, 1.8, 3)
			m.direction = Vector3.UP
			m.spread = 90.0
			m.initial_velocity_min = 0.1
			m.initial_velocity_max = 0.9
			m.gravity = Vector3(0, -0.75, 0)
			m.particle_flag_rotate_y = true
			m.angle_min = -180.0
			m.angle_max = 180.0
			m.angular_velocity_min = -220.0
			m.angular_velocity_max = 220.0
			m.turbulence_enabled = true
			m.turbulence_noise_strength = 0.6
			m.turbulence_influence_min = 0.05
			m.turbulence_influence_max = 0.12
			p.explosiveness = 0.9
		)
