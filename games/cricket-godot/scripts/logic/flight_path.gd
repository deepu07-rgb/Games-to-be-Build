class_name FlightPath
extends RefCounted
## A sampled path of the ball. Kept in packed arrays because fielders search it every time the ball is hit.

var step := 1.0 / 240.0
var count := 0
var p := PackedVector3Array()
var v := PackedVector3Array()
var t := PackedFloat32Array()
var n := PackedInt32Array()      ## bounces so far
var over := PackedByteArray()    ## 1 once it has cleared the rope
var bt = null                    ## time and place of the first bounce
var bx = 0.0
var bz = 0.0
var first := -1                  ## sample index of the first bounce of a hit ball
var end = null                   ## "four", "six" or null

func add(pos: Vector3, vel: Vector3, time: float, bounces: int, cleared := 0) -> void:
	p.append(pos)
	v.append(vel)
	t.append(time)
	n.append(bounces)
	over.append(cleared)
	count += 1

func size() -> int:
	return count

func at(i) -> Dictionary:
	var k := clampi(int(i), 0, count - 1)
	var a := p[k]
	var b := v[k]
	return { "x": a.x, "y": a.y, "z": a.z, "vx": b.x, "vy": b.y, "vz": b.z, "t": t[k], "n": n[k], "over": over[k] }

func last_t() -> float:
	return t[count - 1]

func apex() -> float:
	var m := 0.0
	for q in p:
		m = maxf(m, q.y)
	return m

## Treat the ball as already grounded: it can no longer be caught or carry for six.
func grounded() -> void:
	for i in count:
		n[i] = maxi(n[i], 1)
	first = 0
	if end:
		end = "four"

## Time at which the path first reaches a distance from the middle.
func rope(r: float) -> float:
	for i in count:
		var q := p[i]
		if q.x * q.x + q.z * q.z >= r * r:
			return t[i]
	return last_t()

## Closest a runner with top speed vm can get to the ball, in metres short of it.
func reach(x: float, z: float, vm: float, acc: float) -> float:
	var b := 99.0
	var i := 0
	while i < count and not over[i]:
		b = minf(b, Vector2(p[i].x - x, p[i].z - z).length() - run(t[i], vm, acc))
		i += 3
	return b

## Distance covered from a standing start.
static func run(time: float, vm: float, acc: float) -> float:
	if time <= 0.0:
		return 0.0
	return 0.5 * acc * time * time if time < vm / acc else vm * vm / (2.0 * acc) + vm * (time - vm / acc)

## Where could this fielder catch (C), dive for (D), field (L) or dive and stop (E) the ball?
func scan(f: Dictionary, react: float, from: float, v0: float, first_ground: int, keeper: bool, edge: bool, athlete: bool) -> Dictionary:
	var acc := Play.ACC as float
	var vm := f.vm as float
	var fx := f.x as float
	var fz := f.z as float
	var catch_gap := 0.62 if keeper else 0.55
	var dive_gap := 2.1 if athlete else 1.8 if keeper else 1.7
	var up: bool = keeper and f.up
	var c = null
	var d = null
	var l = null
	var e = null
	var i := maxi(1, int(from * 60.0))
	while i < count:
		var q := p[i]
		if over[i] and (q.y > 2.6 or i > first_ground):
			break
		var time := t[i]
		var dist := Vector2(q.x - fx, q.z - fz).length()
		var gap := dist - maxf(run(time - react, vm, acc), minf(vm, v0) * maxf(0.0, time - react) * 0.9)
		if gap > 6.0: # too far away to matter yet: jump ahead by the least time it could take to close
			i += maxi(1, int((gap - 3.0) / (v[i].length() + vm + 4.0) * 60.0))
			continue
		var air := n[i] == 0 and not over[i] and i < first_ground and not (not edge and (up or time < 0.32))
		if air and q.y < 2.25 and q.y > 0.14:
			if gap < catch_gap:
				if c == null or (v[i].y < 0.0 and absf(q.y - 1.55) < absf(c.y - 1.55) and gap < 0.0):
					c = _spot(f, i, gap, dist)
			elif c == null and d == null and gap < dive_gap and q.y < 1.75:
				d = _spot(f, i, gap, dist)
				d.dive = true
		elif air and c == null and d == null and q.y < 2.85 and gap < 0.35:
			d = _spot(f, i, gap, dist)
			d.jump = true
		if l == null and q.y < 1.25 and gap < 0.5:
			l = _spot(f, i, gap, dist)
			if c != null or not air:
				break
		if l == null and e == null and not air and q.y < 0.7 and gap < 1.6 and time > 0.2:
			e = _spot(f, i, gap, dist)
			e.t += 0.08
			e.dive = true
		i += 1 if i < 90 else 2
	return { "C": c, "D": d, "L": l, "E": e }

func _spot(f: Dictionary, i: int, gap: float, dist: float) -> Dictionary:
	return { "f": f, "t": t[i], "y": p[i].y, "gap": gap, "d": dist, "s": at(i), "dive": false, "jump": false }
