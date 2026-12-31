extends SceneTree
## Turns the exported player parts into assets/player/player_model.res.
## godot --headless --path . -s tools/build_player.gd -- player_export.json

func _init() -> void:
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var m := PlayerModel.new()
	for b in src.bones:
		m.bones.append({ "name": b.name, "parent": int(b.parent), "off": v3(b.off), "head": v3(b.head) })
	m.head_c = v3(src.headC)
	for k in src.points:
		m.points[k] = v3(src.points[k])
	for s in src.limb:
		var o := {}
		for k in src.limb[s]:
			var v = src.limb[s][k]
			o[k] = v if v is float else null if v == null else v3(v) if v.size() == 3 else Quaternion(v[0], v[1], v[2], v[3])
		m.limb[s] = o
	for name in src.parts:
		var p: Dictionary = src.parts[name]
		var part := Marshalls.base64_to_raw(p.Q).to_float32_array()
		var pos := Marshalls.base64_to_raw(p.P).to_float32_array()
		var nrm := Marshalls.base64_to_raw(p.N).to_float32_array()
		var uvs := Marshalls.base64_to_raw(p.U).to_float32_array()
		var o := { "tan": Marshalls.base64_to_raw(p.T).to_float32_array(), "weights": Marshalls.base64_to_raw(p.W).to_float32_array(), "bones": Marshalls.base64_to_raw(p.J).to_int32_array(), "i": Marshalls.base64_to_raw(p.I).to_int32_array() }
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		for i in part.size():
			n.append(Vector3(nrm[i * 3], nrm[i * 3 + 1], nrm[i * 3 + 2]).normalized())
			uv.append(Vector2(uvs[i * 2], uvs[i * 2 + 1]))
		o.n = n
		o.uv = uv
		var taper := part[0] == 8.0 and part[-1] == 8.0 # trousers hang straighter than the scanned legs
		for b in 3:
			var d := Marshalls.base64_to_raw(p.D[b - 1]).to_float32_array() if b else PackedFloat32Array()
			var vs := PackedVector3Array()
			var rest := PackedFloat32Array()
			for i in part.size():
				var v := Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])
				if b:
					v += Vector3(d[i * 3], d[i * 3 + 1], d[i * 3 + 2])
				if taper:
					var k := smoothstep(0.0, 1.0, (0.80 - v.y) / 0.45) * 0.24
					var cx := (1.0 if v.x >= 0.0 else -1.0) * (0.108 + 0.087 * clampf((0.913 - v.y) / 0.85, 0.0, 1.0))
					v.x += (cx - v.x) * k
					v.z += (0.028 - v.z) * k * 0.9
				vs.append(v)
				rest.append_array([v.x, v.y, v.z, part[i] + 0.25 * clampf(n[i].z * 0.5 + 0.5, 0.0, 1.0)])
			o["p%d" % b] = vs
			o["rest%d" % b] = rest
		m.parts[name] = o
	print(ResourceSaver.save(m, "res://assets/player/player_model.res", ResourceSaver.FLAG_COMPRESS), " ", m.parts.size(), " parts")
	quit()

func v3(a) -> Vector3:
	return Vector3(a[0], a[1], a[2])
