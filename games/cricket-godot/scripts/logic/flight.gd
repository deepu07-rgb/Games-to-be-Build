class_name Flight
extends RefCounted
## Ball flight: gravity, drag, swing, drift and dip in the air, seam or turn off the pitch, then skid and roll on the outfield.

const G := 9.81
const BR := 0.036                 ## ball radius
const KD := 0.0060                ## drag constant, 1/m
const STZ := 10.06                ## stumps, metres from the middle of the pitch
const CRZ := 8.84                 ## popping crease
const SW2 := 0.1143 + BR * 0.9    ## half width of the stumps, allowing for the ball
const SH := 0.711 + BR * 0.8      ## height of the stumps, allowing for the ball
const DT := 1.0 / 240.0

## A cricket ball swings most at about 115 km/h. Above 140 the airflow turns turbulent on both sides and swing fades.
static func swing_at(v: float) -> float:
	return 1.12 - minf(0.42, pow((v - 32.0) / 14.0, 2.0) * 0.42)

## Path of a delivery from the hand. d holds the movement: sw swing, dip, dev seam or turn, e bounce, mu grip.
static func flight(p0: Array, v0: Array, d: Dictionary, z_end := 30.0, t_max := 2.6) -> FlightPath:
	var path := FlightPath.new()
	path.step = DT
	var pos := Vector3(p0[0], p0[1], p0[2])
	var vel := Vector3(v0[0], v0[1], v0[2])
	var sw: float = JS.or_default(d, "sw", 0.0) * 1.35
	var dip: float = JS.or_default(d, "dip", 0.0)
	var dev: float = JS.or_default(d, "dev", 0.0)
	var bounce: float = JS.alt(d.get("e"), 0.56)
	var mu: float = JS.alt(d.get("mu"), 0.87)
	var t := 0.0
	var n := 0
	path.add(pos, vel, t, n)
	while t < t_max and pos.z < z_end:
		var sp := vel.length()
		var acc := -KD * sp * vel
		acc.y -= G
		if n == 0: # swing builds late in the flight
			var f := minf(1.0, t / 0.28)
			acc.x += sw * f * f * swing_at(sp)
			acc.y -= dip
		vel += acc * DT
		pos += vel * DT
		t += DT
		if pos.y < BR and vel.y < 0.0:
			pos.y = BR
			n += 1
			if n == 1: # the steeper it comes down, the more pace the pitch takes out of it; a full ball skids on
				var e := bounce - 0.06 * minf(1.0, -vel.y / 9.0)
				var push := -vel.y * (1.0 + e)
				var g := minf((1.0 - mu) * 3.04 * push, vel.z * 2.0 / 7.0)
				vel.z -= g
				vel.x = vel.x * (1.0 - g / maxf(8.0, vel.z + g)) + dev
				vel.y = -vel.y * e
				path.bx = pos.x
				path.bz = pos.z
				path.bt = t
			else:
				vel = Vector3(vel.x * 0.82, -vel.y * 0.42, vel.z * 0.82)
		path.add(pos, vel, t, n)
	return path

static func at_time(path: FlightPath, t: float) -> Dictionary:
	var i := t / path.step
	var a := clampi(int(i), 0, path.count - 1)
	var b := mini(path.count - 1, a + 1)
	var q := path.p[a].lerp(path.p[b], clampf(i - a, 0.0, 1.0))
	var v := path.v[a]
	return { "x": q.x, "y": q.y, "z": q.z, "vx": v.x, "vy": v.y, "vz": v.z, "n": path.n[a], "t": t }

static func at_z(path: FlightPath, z: float):
	var a := 0
	var b := path.count - 1
	if path.p[b].z < z:
		return null
	while b - a > 1:
		var m := (a + b) >> 1
		if path.p[m].z < z:
			a = m
		else:
			b = m
	var span := path.p[b].z - path.p[a].z
	return at_time(path, (a + (z - path.p[a].z) / (span if span != 0.0 else 1.0)) * path.step)

## Launch velocity that lands the ball on (tx, tz) at a given release speed.
static func aim_delivery(p0: Array, speed: float, tx: float, tz: float, d: Dictionary) -> Array:
	var from := Vector3(p0[0], p0[1], p0[2])
	var sw: float = JS.or_default(d, "sw", 0.0) * 1.35
	var dip: float = JS.or_default(d, "dip", 0.0)
	var el := -0.06
	var az := atan2(tx - from.x, tz - from.z)
	for i in 14:
		var hit := _land(from, _dir(speed, el, az), sw, dip)
		var ex := tx - hit.x
		var ez := tz - hit.y
		if absf(ez) < 0.01 and absf(ex) < 0.004:
			break
		var g := maxf(8.0, (_land(from, _dir(speed, el + 0.002, az), sw, dip).y - hit.y) / 0.002)
		el += clampf(ez / g, -0.06, 0.06)
		az += ex / (tz - from.z)
	var v := _dir(speed, el, az)
	return [v.x, v.y, v.z]

static func _dir(speed: float, el: float, az: float) -> Vector3:
	return Vector3(cos(el) * sin(az), sin(el), cos(el) * cos(az)) * speed

static func _land(pos: Vector3, vel: Vector3, sw: float, dip: float) -> Vector2:
	var t := 0.0
	var h := 1.0 / 160.0
	while t < 2.5:
		var last := pos
		var sp := vel.length()
		var f := minf(1.0, t / 0.28)
		var acc := -KD * sp * vel
		acc.x += sw * f * f * swing_at(sp)
		acc.y -= G + dip
		vel += acc * h
		pos += vel * h
		t += h
		if pos.y < BR:
			var u := (last.y - BR) / (last.y - pos.y)
			return Vector2(lerpf(last.x, pos.x, u), lerpf(last.z, pos.z, u))
	return Vector2(pos.x, pos.z)

## A batted ball on the field, sampled every 1/60 s until it stops or crosses the rope at radius rope.
static func batted(p: Array, v: Array, rope: float, wet: float = 0.0) -> FlightPath:
	var path := FlightPath.new()
	path.step = 1.0 / 60.0
	var pos := Vector3(p[0], p[1], p[2])
	var vel := Vector3(v[0], v[1], v[2])
	var h := 1.0 / 120.0
	var t := 0.0
	var n := 0
	var roll := false
	var v0 := maxf(vel.length(), 0.001)
	# side spin off the face bends a lofted ball away from straight
	var slice := sin(atan2(vel.x, -vel.z)) * 0.034 if vel.y / v0 > 0.25 else 0.0
	for i in range(1, 1680):
		var k := KD * vel.length()
		if roll:
			var g := Vector2(vel.x, vel.z).length()
			var f := maxf(0.0, 1.0 - (1.55 + 0.058 * g + wet) * h / maxf(g, 0.001))
			vel.x *= f
			vel.z *= f
		else:
			var sp := k / KD
			vel -= k * h * vel
			vel.y -= G * h
			if slice != 0.0 and n == 0:
				var a := slice * sp * h / 30.0
				vel.x -= vel.z * a
				vel.z += vel.x * a
		pos += vel * h
		t += h
		if not roll and pos.y < BR and vel.y < 0.0:
			pos.y = BR
			if n == 0:
				path.first = path.count
			n += 1
			var vy := -vel.y
			var keep := 1.0 - minf(0.24, 0.05 + vy * 0.018)
			var on_pitch := absf(pos.x) < 1.5 and absf(pos.z) < 11.0
			vel = Vector3(vel.x * keep, vy * (0.54 if on_pitch else 0.40), vel.z * keep)
			if vel.y < 0.75:
				roll = true
				vel.y = 0.0
		if i % 2 == 0:
			path.add(pos, vel, t, n)
			if pos.x * pos.x + pos.z * pos.z >= rope * rope:
				path.end = "four" if n else "six"
				if not n: # carry on into the stand
					for j in 150:
						vel -= k * h * 2.0 * vel
						vel.y -= G * h * 2.0
						pos += vel * h * 2.0
						t += h * 2.0
						if pos.y < 0.3 or Vector2(pos.x, pos.z).length() > rope + 34.0:
							break
						path.add(pos, vel, t, 0, 1)
				break
			if roll and Vector2(vel.x, vel.z).length() < 0.15:
				break
	if path.end == null: # it has stopped: keep it there while the fielders arrive
		for j in 480:
			t += 1.0 / 60.0
			path.add(pos, Vector3.ZERO, t, n)
	return path

static func sample_at(path: FlightPath, t: float) -> Dictionary:
	var i := clampf(t * 60.0, 0.0, path.count - 1.001)
	var a := int(i)
	var q := path.p[a].lerp(path.p[mini(path.count - 1, a + 1)], i - a)
	var v := path.v[a]
	return { "x": q.x, "y": q.y, "z": q.z, "vx": v.x, "vy": v.y, "vz": v.z, "n": path.n[a], "t": t }

## A throw that arrives at the given height. Returns [velocity, time].
static func throw_to(p: Array, q: Array, speed: float) -> Array:
	var dx: float = q[0] - p[0]
	var dy: float = q[1] - p[1]
	var dz: float = q[2] - p[2]
	var d := Vector2(dx, dz).length()
	var t := maxf(0.12, d / speed * (1.0 + d * 0.0022))
	return [[dx / t, dy / t + 0.5 * G * t, dz / t], t]
