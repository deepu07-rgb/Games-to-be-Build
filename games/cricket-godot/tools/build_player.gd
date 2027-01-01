extends SceneTree
## Puts the exported body, faces, hair and clothes into assets/player/player_model.res.
## The measurements already in that file are kept, so every animation still fits.
## godot --headless --path . -s tools/build_player.gd -- player_export.json

func _init() -> void:
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var old: PlayerModel = load("res://assets/player/player_model.res")
	var m := PlayerModel.new()
	m.bones = old.bones
	if src.has("bones"):
		m.bones = []
		for b in src.bones:
			var off := Vector3(b[2][0], b[2][1], b[2][2])
			var par := int(b[1])
			m.bones.append({ "name": b[0], "parent": par, "off": off, "head": off + (m.bones[par].head if par >= 0 else Vector3.ZERO) })
	m.limb = old.limb
	m.points = old.points
	m.head_c = Vector3(src.headC[0], src.headC[1], src.headC[2])
	for name in src.parts:
		var p: Dictionary = src.parts[name]
		var part := floats(p.Q)
		var n := vectors(p.N)
		var uvs := floats(p.U)
		var o := { "tan": floats(p.T), "weights": floats(p.W), "bones": Marshalls.base64_to_raw(p.J).to_int32_array(),
			"i": Marshalls.base64_to_raw(p.I).to_int32_array(), "n": n, "shade": floats(p.A) }
		var tri: PackedInt32Array = o.i # this engine wants clockwise faces
		for i in range(0, tri.size(), 3):
			var t := tri[i + 1]
			tri[i + 1] = tri[i + 2]
			tri[i + 2] = t
		o.i = tri
		var uv := PackedVector2Array()
		for i in part.size():
			uv.append(Vector2(uvs[i * 2], uvs[i * 2 + 1]))
		o.uv = uv
		var base := vectors(p.P)
		for b in 1 + p.D.size():
			var vs := base.duplicate()
			if b:
				var d := vectors(p.D[b - 1])
				for i in vs.size():
					vs[i] += d[i]
			var rest := PackedFloat32Array()
			for i in part.size():
				rest.append_array([vs[i].x, vs[i].y, vs[i].z, part[i] + 0.25 * clampf(n[i].z * 0.5 + 0.5, 0.0, 1.0)])
			o["p%d" % b] = vs
			o["rest%d" % b] = rest
		if p.has("F"):
			o.face = p.F.map(vectors)
			if p.has("FN"):
				o.face_n = p.FN.map(vectors)
		m.parts[name] = o
	print(ResourceSaver.save(m, "res://assets/player/player_model.res", ResourceSaver.FLAG_COMPRESS), " ", m.parts.size(), " parts")
	quit()

func floats(b: String) -> PackedFloat32Array:
	return Marshalls.base64_to_raw(b).to_float32_array()

func vectors(b: String) -> PackedVector3Array:
	var f := floats(b)
	var o := PackedVector3Array()
	for i in range(0, f.size(), 3):
		o.append(Vector3(f[i], f[i + 1], f[i + 2]))
	return o
