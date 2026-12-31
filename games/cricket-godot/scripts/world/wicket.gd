class_name Wicket
extends Node3D
## Three stumps and two bails. hit() knocks them over; the LED stumps flash.

class Stump:
	var node: Node3D
	var a := 0.0
	var w := 0.0
	var wx := 0.0
	var top := 1.45
	var on := false
	var fly := false

class Bail:
	var node: Node3D
	var home: Vector3
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var on := false

var stumps: Array[Stump] = []
var bails: Array[Bail] = []
var lit := 0.0
var led := StandardMaterial3D.new()
var tops := StandardMaterial3D.new()

func _init(z: float) -> void:
	position.z = z
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("e9c98d")
	wood.roughness = 0.45
	led.albedo_color = Color("d9d9d9")
	led.roughness = 0.3
	tops.albedo_color = Color("c62832")
	tops.roughness = 0.5
	for m in [led, tops]:
		m.emission_enabled = true
		m.emission = Color("ff2a1a")
		m.emission_energy_multiplier = 0.0
	for x in [-0.0953, 0.0, 0.0953]:
		var s := Stump.new()
		s.node = Node3D.new()
		s.node.position.x = x
		s.node.add_child(_rod(0.0185, 0.60, wood, 0.30))
		s.node.add_child(_rod(0.0185, 0.11, tops, 0.655))
		add_child(s.node)
		stumps.append(s)
	for x in [-0.048, 0.048]:
		var b := Bail.new()
		b.node = _rod(0.011, 0.1, led, 0.0)
		b.home = Vector3(x, 0.722, 0)
		add_child(b.node)
		bails.append(b)
	reset()

func _rod(r: float, h: float, m: Material, y: float) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 1
	c.material = m
	var n := MeshInstance3D.new()
	n.mesh = c
	n.position.y = y
	return n

func reset() -> void:
	for s in stumps:
		s.on = false
		s.fly = false
		s.a = 0.0
		s.top = 1.45
		s.node.rotation = Vector3.ZERO
		s.node.position.y = 0.0
		s.node.position.z = 0.0
	for b in bails:
		b.on = false
		b.node.position = b.home
		b.node.rotation = Vector3(0, 0, PI / 2)
	lit = 0.0
	_glow(0.0)

func _glow(k: float) -> void:
	led.emission_energy_multiplier = k
	tops.emission_energy_multiplier = k

## x: where across the stumps, dir: +1 towards the keeper, sp: metres a second, light: only the bails come off
func hit(x: float, dir: float, sp: float, light := false) -> void:
	lit = 3.0
	for b in bails:
		b.on = true
		b.v = Vector3(randf_range(-1.2, 1.2), randf_range(1.8, 3.6), dir * (1.0 + sp * 0.10) * randf_range(0.6, 1.4))
		b.w = Vector3(randf() * 16.0, randf() * 12.0, randf() * 16.0)
	if light:
		return
	for s in stumps:
		var d := absf(s.node.position.x - x)
		if d < 0.075:
			s.on = true
			s.w = dir * (3.0 + sp * 0.16) * (1.0 - d * 7.0)
			s.wx = (s.node.position.x - x) * 16.0
			s.fly = d < 0.03 and sp > 33.0
		elif d < 0.15:
			s.on = true
			s.w = dir
			s.top = 0.22
			s.wx = 0.0

func step(dt: float) -> void:
	if lit > 0.0:
		lit -= dt
		_glow(3.0 * (0.6 + 0.4 * sin(lit * 30.0)) if lit > 0.0 else 0.0)
	for b in bails:
		if not b.on:
			continue
		b.v.y -= 9.81 * dt
		b.node.position += b.v * dt
		b.node.rotation += Vector3(b.w.x, b.w.y, 0) * dt
		if b.node.position.y < 0.012:
			b.node.position.y = 0.012
			b.v = Vector3(b.v.x * 0.3, absf(b.v.y) * 0.09, b.v.z * 0.3)
			b.w *= 0.3
			if b.v.length() < 0.2:
				b.on = false
	for s in stumps:
		if not s.on:
			continue
		s.a += s.w * dt
		s.w += signf(s.w) * 5.0 * dt * absf(sin(s.a))
		if absf(s.a) > s.top:
			s.a = signf(s.a) * s.top
			s.w = 0.0
			s.on = false
		s.node.rotation = Vector3(s.a, 0, -s.wx * 0.12 * absf(s.a))
		if s.fly:
			s.node.position.z += signf(s.a) * dt * 2.6
			s.node.position.y = sin(minf(1.0, absf(s.a) / 1.45) * PI) * 0.25
