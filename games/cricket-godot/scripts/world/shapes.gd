class_name Shapes
extends RefCounted
## Meshes made in code: the bat, tubes and the trophy.

static var _bat: ArrayMesh

## Skin a list of rings (each the same length) into a closed surface.
static func _loft(rings: Array, cols: Array, cap := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = rings[0].size()
	for i in rings.size():
		for p in rings[i]:
			if cols:
				st.set_color(cols[i])
			st.set_uv(Vector2(float(i) / (rings.size() - 1), 0))
			st.add_vertex(p)
	for i in rings.size() - 1:
		for j in n:
			var a := i * n + j
			var b := i * n + (j + 1) % n
			for k in [a, a + n, b + n, a, b + n, b]:
				st.add_index(k)
	if cap:
		var last := (rings.size() - 1) * n
		for j in range(1, n - 1):
			for k in [last, last + j + 1, last + j]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()

## Handle top at y = 0, toe at y = -0.86, face along +z.
static func bat_mesh() -> ArrayMesh:
	if _bat:
		return _bat
	var grip := Color(0.07, 0.10, 0.35)
	var wood := Color(0.80, 0.62, 0.40)
	var dark := Color(0.62, 0.45, 0.26)
	var rings := []
	var cols := []
	var n := 18
	var circle := func(y: float, r: float, c: Color):
		var a := []
		for i in n:
			var t := i * TAU / n
			a.append(Vector3(cos(t) * r, y, sin(t) * r))
		rings.append(a)
		cols.append(c)
	circle.call(0.002, 0.012, grip)
	circle.call(0.0, 0.0185, grip)
	for i in range(1, 10):
		circle.call(-i * 0.0305, 0.0165 + (i % 2) * 0.0011, grip)
	circle.call(-0.276, 0.0165, grip)
	circle.call(-0.277, 0.0155, wood)
	for q in [[-0.295, 0.020, 0.02, 0.010, wood], [-0.325, 0.042, 0.022, 0.012, wood], [-0.355, 0.0525, 0.024, 0.016, wood], [-0.45, 0.054, 0.032, 0.022, wood], [-0.62, 0.054, 0.038, 0.030, wood], [-0.74, 0.054, 0.036, 0.026, wood], [-0.83, 0.053, 0.024, 0.012, wood], [-0.855, 0.046, 0.016, 0.004, dark], [-0.862, 0.03, 0.008, 0.001, dark]]:
		var a := []
		for i in n:
			var t := i * TAU / n
			var x := cos(t)
			var z := sin(t)
			var u := signf(x) * pow(absf(x), 0.42)
			if z >= 0.0:
				a.append(Vector3(u * q[1], q[0], 0.010 + 0.004 * (1.0 - u * u)))
			else:
				a.append(Vector3(u * q[1], q[0], -(q[2] * 0.55 + q[3] * pow(maxf(0.0, 1.0 - absf(u)), 1.1)) * pow(absf(z), 0.35)))
		rings.append(a)
		cols.append(q[4])
	_bat = _loft(rings, cols)
	return _bat

static func make_bat(host: Node) -> Node3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var b := MeshInstance3D.new()
	b.mesh = bat_mesh()
	b.material_override = m
	var q := QuadMesh.new()
	q.size = Vector2(0.098, 0.40)
	var s := MeshInstance3D.new()
	s.mesh = q
	s.position = Vector3(0, -0.60, 0.0152)
	s.visible = false
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(s)
	var c1 := Color("c0392b")
	Painter.paint(host, Vector2i(128, 512), func(c: Control):
		c.draw_rect(Rect2(16, 40, 96, 184), c1)
		c.draw_colored_polygon(PackedVector2Array([Vector2(16, 120), Vector2(112, 56), Vector2(112, 104), Vector2(16, 168)]), Color("f4d03f"))
		c.draw_set_transform(Vector2(66, 480), -PI / 2)
		Painter.text(c, "VAJRA", 0, 0, 78, c1, 900)
	, func(t):
		var k := StandardMaterial3D.new()
		k.albedo_texture = t
		k.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		k.roughness = 0.4
		s.material_override = k
		s.visible = true
	)
	return b

static func tube(pts: PackedVector3Array, r: float, n := 10) -> ArrayMesh:
	var rings := []
	var side := Vector3.UP
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		side = (side - d * side.dot(d))
		side = side.normalized() if side.length() > 0.01 else d.cross(Vector3.RIGHT).normalized()
		var up := d.cross(side)
		var a := []
		for j in n:
			var t := j * TAU / n
			a.append(pts[i] + (side * cos(t) + up * sin(t)) * r)
		rings.append(a)
	return _loft(rings, [], false)

static func trophy() -> Node3D:
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("f2bd45")
	gold.metallic = 0.85
	gold.roughness = 0.2
	gold.emission_enabled = true
	gold.emission = Color("7a4c08")
	gold.emission_energy_multiplier = 0.35
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	var g := Node3D.new()
	var rings := []
	for p in [[0.001, 0], [0.13, 0], [0.13, 0.035], [0.10, 0.05], [0.045, 0.075], [0.03, 0.14], [0.045, 0.18], [0.03, 0.20], [0.055, 0.25], [0.115, 0.32], [0.145, 0.42], [0.15, 0.52], [0.135, 0.52], [0.13, 0.43], [0.10, 0.335], [0.03, 0.27], [0.001, 0.265]]:
		var a := []
		for i in 40:
			a.append(Vector3(cos(i * TAU / 40) * p[0], p[1], sin(i * TAU / 40) * p[0]))
		rings.append(a)
	_add(g, _loft(rings, [], false), gold)
	for s in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		for i in 21:
			var t := lerpf(-0.70, 0.62, i / 20.0) * PI
			pts.append(Vector3(s * (0.125 + cos(t) * 0.085), 0.405 + sin(t) * 0.085, 0))
		_add(g, tube(pts, 0.011, 8), gold)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("2a1712")
	wood.roughness = 0.4
	var c := CylinderMesh.new()
	c.top_radius = 0.14
	c.bottom_radius = 0.15
	c.height = 0.07
	_add(g, c, wood).position.y = -0.035
	return g

static func _add(g: Node3D, m: Mesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = mat
	g.add_child(n)
	return n
