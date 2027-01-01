class_name Rig
extends Node3D
## One player's skeleton. solve() turns a pose into bone rotations with two-bone IK for arms and legs.
## Every bone rests at identity, so a bone's world rotation maps rest space straight to posed space.

class Limb:
	var clav_i: int
	var uarm: int
	var farm: int
	var hand: int
	var fingers: Array = []          ## per finger: b = its three bones, ax = the axis it bends about, sp = how far it stands off the middle finger
	var thumb: PackedInt32Array
	var dorsal: Vector3
	var aim := {}                    ## hand shape -> turns of the three thumb bones
	var thigh: int
	var calf: int
	var foot: int
	var toe: int
	var la: float
	var lb: float
	var lt: float
	var lc: float
	var clav: Vector3
	var df: Vector3
	var fd: Vector3
	var palm: Vector3
	var curl: Vector3
	var wc: Vector3
	var ankle: Vector3
	var q_u: Quaternion
	var q_f: Quaternion
	var q_h: Quaternion
	var q_t: Quaternion
	var q_c: Quaternion
	var wr: Quaternion
	var hold: Vector3                ## middle of a ball held in the palm

## Hand shapes, the same as HAND in the browser version's js/rig.js. bend: radians for index, middle, ring and little finger, knuckle first.
## close: how far the fingers come together. thumb: where its bones point, as [along the fingers, to the palm, to the index side].
const HAND := {
	"open": {
		"bend": [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], "close": 0,
		"thumb": [],
	},
	"loose": {
		"bend": [[0.10, 0.22, 0.12], [0.17, 0.29, 0.16], [0.23, 0.35, 0.20], [0.28, 0.38, 0.22]], "close": 0.60,
		"thumb": [[0.74, 0.30, 0.60], [0.90, 0.30, 0.32], [0.94, 0.32, 0.10]],
	},
	"ball": {
		"bend": [[0.34, 0.48, 0.30], [0.34, 0.50, 0.30], [0.50, 0.78, 0.45], [0.62, 0.90, 0.50]], "close": 0.45,
		"thumb": [[0.66, 0.62, 0.42], [0.72, 0.66, 0.16], [0.84, 0.52, -0.10]],
	},
	"fist": {
		"bend": [[1.22, 1.62, 0.90], [1.28, 1.66, 0.95], [1.32, 1.66, 0.95], [1.34, 1.62, 0.95]], "close": 0.95,
		"thumb": [[0.84, 0.50, 0.26], [0.60, 0.34, -0.72], [0.16, -0.04, -0.98]],
	},
	"bat": {
		"bend": [[0.78, 1.10, 0.60], [0.88, 1.18, 0.65], [0.95, 1.20, 0.65], [1.0, 1.15, 0.65]], "close": 0.80,
		"thumb": [[0.72, 0.62, 0.32], [0.56, 0.52, -0.64], [0.22, 0.06, -0.97]],
	},
	"point": {
		"bend": [[-0.05, -0.12, -0.10], [1.28, 1.66, 0.95], [1.32, 1.66, 0.95], [1.34, 1.62, 0.95]], "close": 0.80,
		"thumb": [[0.84, 0.52, 0.20], [0.58, 0.36, -0.72], [0.16, -0.02, -0.98]],
	},
}

static var limbs: Array[Limb] = []
static var spine: PackedInt32Array

var model: PlayerModel
var skeleton := Skeleton3D.new()
var body := MeshInstance3D.new()
var mirrored := false                ## left-handers are the same pose reflected
var bat: Node3D = null
var bat_pos := Vector3.ZERO
var bat_rot := Quaternion.IDENTITY
var palm_l := Vector3.ZERO
var palm_r := Vector3.ZERO
var hold_l := Vector3.ZERO
var hold_r := Vector3.ZERO
var _is_finger := PackedByteArray()
var _shape := [Vector3(-1, 0, 0), Vector3(-1, 0, 0)]
var head_pos := Vector3(0, 1.6, 0)
var _r: Array[Quaternion] = []       ## posed world rotation of each bone
var _x := PackedVector3Array()       ## posed head position of each bone
var _l: Array[Quaternion] = []

## Batting grip: how much the hands roll round the handle and slant along it, step of the elbow search, weight of a bent wrist and
## of a moved elbow, give of the shoulder at full stretch. The same as Rig.G in the browser version's js/rig.js.
const GRIP := [1.2, 0.9, 0.2, 4.0, 0.5, 0.16]
var miss := Vector3.ZERO             ## how far the worst placed hand is from the handle

func _init(m: PlayerModel) -> void:
	model = m
	m.prepare()
	if limbs.is_empty():
		_measure(m)
	add_child(skeleton)
	for b in m.bones:
		skeleton.add_bone(b.name)
	for i in m.bones.size():
		if m.parent[i] >= 0:
			skeleton.set_bone_parent(i, m.parent[i])
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, m.off[i]))
		skeleton.set_bone_pose_position(i, m.off[i])
	skeleton.add_child(body)
	body.skin = m.skin
	body.skeleton = NodePath("..")
	_r.resize(m.bones.size())
	_l.resize(m.bones.size())
	_x.resize(m.bones.size())
	_is_finger.resize(m.bones.size())
	for l in limbs:
		for i in l.thumb:
			_is_finger[i] = 1
		for f in l.fingers:
			for i in f.b:
				_is_finger[i] = 1

static func _measure(m: PlayerModel) -> void:
	spine = PackedInt32Array([m.bi.pelvis, m.bi.spine1, m.bi.spine2, m.bi.spine3, m.bi.neck, m.bi.head])
	for s in ["l", "r"]:
		var d: Dictionary = m.limb[s]
		var l := Limb.new()
		l.clav_i = m.bi["clav_" + s]
		for k in ["uarm", "farm", "hand", "thigh", "calf", "foot", "toe"]:
			l.set(k, m.bi[k + "_" + s])
		for k in ["la", "lb", "lt", "lc", "clav", "df", "fd", "palm", "curl", "wc", "wr"]:
			l.set(k, d[k])
		l.ankle = d.ankle - d.ball
		l.q_u = d.qU
		l.q_f = d.qF
		l.q_h = d.qH
		l.q_t = d.qT
		l.q_c = d.qC
		_measure_hand(l, s, m)
		limbs.append(l)

static func _measure_hand(l: Limb, s: String, m: PlayerModel) -> void:
	var at := func(f: int, k: int) -> Vector3:
		var q = m.points["f%d%d_%s" % [f, k, s]]
		return q if q is Vector3 else Vector3(q[0], q[1], q[2])
	var d = m.points["dorsal_" + s]
	var dn: Vector3 = (d if d is Vector3 else Vector3(d[0], d[1], d[2])).normalized()
	var fd := (l.fd - dn * l.fd.dot(dn)).normalized()
	var side: Vector3 = at.call(2, 1) - at.call(5, 1)
	side -= dn * side.dot(dn)
	side = (side - fd * side.dot(fd)).normalized()
	var mid: Vector3 = at.call(3, 4) - at.call(3, 1)
	mid = (mid - dn * mid.dot(dn)).normalized()
	l.dorsal = dn
	l.hold = l.palm - dn * 0.017 + fd * 0.010
	for i in 4:
		var n: String = ["index", "middle", "ring", "little"][i]
		var dir: Vector3 = (at.call(i + 2, 4) - at.call(i + 2, 1)).normalized()
		var flat := (dir - dn * dir.dot(dn)).normalized()
		l.fingers.append({ "b": [1, 2, 3].map(func(k): return m.bi["%s%d_%s" % [n, k, s]]), "ax": dir.cross(-dn).normalized(),
			"sp": atan2(mid.cross(flat).dot(dn), mid.dot(flat)) })
	for k in [1, 2, 3]:
		l.thumb.append(m.bi["thumb%d_%s" % [k, s]])
	for k in HAND:
		var turns: Array[Quaternion] = []
		for i in 3:
			var t: Array = HAND[k].thumb
			turns.append(Quaternion((at.call(1, i + 2) - at.call(1, i + 1)).normalized(), (fd * t[i][0] - dn * t[i][1] + side * t[i][2]).normalized()) if t else Quaternion.IDENTITY)
		l.aim[k] = turns

## Turns of the finger bones inside the hand. They depend on the shape only, so they are kept until it changes.
## c: 0 open, .35 hanging loose, .8 holding a ball, 1 fist. w: on the bat. pt: index finger pointing.
func _fingers(h: int, l: Limb, c: float, w: float, pt: float) -> void:
	c = clampf(c, 0.0, 1.0)
	var now := Vector3(c, w, pt)
	if (now - _shape[h]).abs().dot(Vector3.ONE) < 0.002:
		return
	_shape[h] = now
	var a := "open" if c < 0.35 else "loose" if c < 0.8 else "ball"
	var b := "loose" if c < 0.35 else "ball" if c < 0.8 else "fist"
	var t := smoothstep(0.0, 1.0, c / 0.35 if c < 0.35 else (c - 0.35) / 0.45 if c < 0.8 else (c - 0.8) / 0.2)
	var mix := func(f: Callable) -> float: return lerpf(lerpf(lerpf(f.call(HAND[a]), f.call(HAND[b]), t), f.call(HAND.bat), w), f.call(HAND.point), pt)
	var close: float = mix.call(func(s): return s.close)
	for i in 4:
		var f: Dictionary = l.fingers[i]
		for j in 3:
			_l[f.b[j]] = Quaternion(f.ax, mix.call(func(s): return s.bend[i][j]))
		_l[f.b[0]] = Quaternion(l.dorsal, -f.sp * close) * _l[f.b[0]]
	var before := Quaternion.IDENTITY
	for j in 3:
		var q: Quaternion = l.aim[a][j].slerp(l.aim[b][j], t).slerp(l.aim.bat[j], w).slerp(l.aim.point[j], pt)
		_l[l.thumb[j]] = before.inverse() * q
		before = q

## Orthonormal frame with x along a and z along a x b.
static func _frame(a: Vector3, b: Vector3) -> Quaternion:
	var x := a.normalized()
	var z := x.cross(b)
	if z.length_squared() < 1e-8:
		z = Vector3(x.y, -x.x, 0.01).cross(x)
	z = z.normalized()
	return Basis(x, z.cross(x), z).get_rotation_quaternion()

func _child(i: int) -> void:
	var p := model.parent[i]
	_x[i] = _r[p] * model.off[i] + _x[p]

func solve(p: PackedFloat32Array) -> void:
	# pelvis and spine
	var pel := spine[0]
	_x[pel] = Vector3(p[0], p[1], p[2])
	_r[pel] = Quaternion.from_euler(Vector3(p[4], p[3], p[5]))
	var bend := Quaternion.from_euler(Vector3(p[7] / 3.0, p[6] / 3.0, p[8] / 3.0))
	for k in range(1, 4):
		_child(spine[k])
		_r[spine[k]] = _r[spine[k - 1]] * bend
	var chest := _r[spine[3]]
	# the head is given in character space, but the neck only turns so far
	var e := (chest.inverse() * Quaternion.from_euler(Vector3(p[10], p[9], p[11]))).get_euler()
	e = Vector3(0.62 * tanh(e.x / 0.62), 1.15 * tanh(e.y / 1.15), 0.16 * tanh(e.z / 0.16))
	e = (chest * Quaternion.from_euler(e)).get_euler()
	e.z *= 0.35
	var hq := Quaternion.from_euler(e)
	_child(spine[4])
	_r[spine[4]] = chest.slerp(hq, 0.45)
	_child(spine[5])
	_r[spine[5]] = hq
	head_pos = _x[spine[5]]
	# bat: d runs from handle to toe, n is the face
	var d := Vector3(p[37], p[38], p[39]).normalized()
	var n := Vector3(p[40], p[41], p[42])
	var bx := d.cross(n)
	if bx.length_squared() < 1e-6:
		bx = Vector3.RIGHT
	bx = bx.normalized()
	var bz := bx.cross(d).normalized()
	bx = (-d).cross(bz)
	bat_rot = Basis(bx, -d, bz).get_rotation_quaternion()
	bat_pos = Vector3(p[34], p[35], p[36])
	# if a hand cannot quite reach the handle the bat gives way to it, and the arms are done once more
	for k in 4:
		miss = Vector3.ZERO
		_arm(p, limbs[0], true, chest, bx, -d, bz)
		_arm(p, limbs[1], false, chest, bx, -d, bz)
		if miss.length_squared() < 2e-5 or k == 3:
			break
		bat_pos += miss
	_leg(p, limbs[0], true)
	_leg(p, limbs[1], false)
	_write()

func _arm(p: PackedFloat32Array, l: Limb, left: bool, chest: Quaternion, bx: Vector3, by: Vector3, bz: Vector3) -> void:
	var o := 12 if left else 15
	var po := 18 if left else 21
	var w := p[43] if left else p[44]
	var hs := p[47] if left else p[48]
	var side := 1.0 if left else -1.0
	_child(l.clav_i)
	var root := _x[l.clav_i]
	var goal := Vector3(p[o], p[o + 1], p[o + 2])
	var pole := Vector3(p[po], p[po + 1], p[po + 2])
	if hs > 0.0: # target given relative to the shoulder
		goal = goal.lerp(chest * goal + root, hs)
		pole = pole.lerp(chest * pole, hs)
	var hq := Quaternion.IDENTITY
	var free := goal
	var rf := Quaternion.IDENTITY
	# The palm wraps the handle, top hand near the end. The second pass turns the hand round the handle and slants the fingers
	# along it, so that the wrist follows the forearm instead of folding back.
	for turn in (2 if w > 0.0 else 1):
		if w > 0.0:
			var roll := 0.0
			var slant := -0.22
			if turn:
				var along := rf * l.df
				var up := along.dot(by)
				along -= by * up
				var knuckles := hq * l.fd
				knuckles = (knuckles - by * knuckles.dot(by)).normalized()
				roll = GRIP[0] * sin(atan2(knuckles.cross(along).dot(by), knuckles.dot(along))) * minf(1.0, along.length() * 1.6)
				slant += GRIP[1] * clampf(up + 0.22, -1.0, 1.0)
			var dors := (bz * side).rotated(by, roll) # the top hand's knuckles face down the pitch, the bottom hand's back
			var fdir := (by.cross(dors) * -side + by * slant).normalized()
			hq = _frame(fdir, dors) * l.q_h
			goal = free.lerp(bat_pos - by * (0.055 if left else 0.165) - hq * l.palm, w)
		# the shoulder lifts and swings towards the target, and goes with it at full stretch
		var c := goal - (chest * l.clav + root)
		var dist := c.length()
		c = c.normalized()
		var cn := (chest * l.clav).normalized()
		var reach := minf(1.0, dist / (l.la + l.lb))
		var k := (0.16 + 0.16 * maxf(0.0, c.y) * reach + GRIP[5] * clampf((dist / (l.la + l.lb) - 0.84) / 0.26, 0.0, 1.0)) * reach
		_r[l.clav_i] = Quaternion(cn, cn.lerp(c, k).normalized()) * chest
		_child(l.uarm)
		c = goal - _x[l.uarm]
		var len := clampf(c.length(), 0.12, (l.la + l.lb) * 0.998)
		c = c.normalized()
		var ca := (l.la * l.la + len * len - l.lb * l.lb) / (2.0 * l.la * len)
		var sa := sqrt(maxf(0.0, 1.0 - ca * ca))
		var n := pole - c * pole.dot(c)
		if n.length_squared() < 1e-6:
			n = Vector3(0, -1, 0) + c * c.y
		n = n.normalized()
		if turn:
			n = _elbow(l, c, n, ca, sa, len, w, bx, by, bz)
		var du := c * ca + n * sa
		var df := (c * len - du * l.la).normalized()
		var hinge := n.cross(c)
		_r[l.uarm] = _frame(du, hinge.cross(du)) * l.q_u
		_child(l.farm)
		rf = _frame(df, hinge.cross(df)) * l.q_f
	if w > 0.6:
		var gap := rf * model.off[l.hand] + _x[l.farm] - goal
		if gap.length_squared() > maxf(1e-5, miss.length_squared()):
			miss = gap
	# free hand follows the forearm, plus any wrist flex and twist
	var q := rf * l.wr
	var wo := 51 if left else 53
	if p[wo] != 0.0 or p[wo + 1] != 0.0:
		q = q * Quaternion(l.wc, p[wo] * side) * Quaternion(l.df, p[wo + 1])
	if w > 0.0: # share the twist with the forearm so the wrist does not wring
		q = q.slerp(hq, w)
		var rel := rf.inverse() * q
		var tw := 2.0 * atan2(rel.x * l.df.x + rel.y * l.df.y + rel.z * l.df.z, rel.w)
		rf = rf * Quaternion(l.df, wrapf(tw, -PI, PI) * 0.6)
	_r[l.farm] = rf
	_x[l.hand] = rf * model.off[l.hand] + _x[l.farm]
	_r[l.hand] = q
	_fingers(0 if left else 1, l, p[45] if left else p[46], w, p[55] if left else p[56])
	if left:
		palm_l = q * l.palm + _x[l.hand]
		hold_l = q * l.hold + _x[l.hand]
	else:
		palm_r = q * l.palm + _x[l.hand]
		hold_r = q * l.hold + _x[l.hand]

## Swings the elbow round the line from shoulder to hand to where the wrist is straightest, without straying far from where the clip wants it.
func _elbow(l: Limb, c: Vector3, n: Vector3, ca: float, sa: float, len: float, w: float, bx: Vector3, by: Vector3, bz: Vector3) -> Vector3:
	var m := c.cross(n)
	var sum := 0.0
	var mean := 0.0
	for i in range(-6, 7):
		var th := i * GRIP[2]
		var f := (c * (len - ca * l.la) - (n * cos(th) + m * sin(th)) * sa * l.la).normalized()
		var y := f.dot(by)
		var flat := Vector2(f.dot(bx), f.dot(bz)).length()
		var de := atan2(f.dot(bz), -f.dot(bx))
		var roll := GRIP[0] * sin(de) * minf(1.0, flat * 1.6)
		var slant := -0.22 + GRIP[1] * clampf(y + 0.22, -1.0, 1.0)
		var bend := acos(clampf((flat * cos(de - roll) + y * slant) / sqrt(1.0 + slant * slant), -1.0, 1.0))
		var k := exp(-(bend * bend * GRIP[3] + th * th * GRIP[4]))
		sum += k
		mean += k * th
	mean *= w / sum
	return n * cos(mean) + m * sin(mean)

func _leg(p: PackedFloat32Array, l: Limb, left: bool) -> void:
	var o := 24 if left else 27
	var ro := 30 if left else 32
	var yaw := p[ro]
	var pit := p[ro + 1]
	var foot := Quaternion.from_euler(Vector3(pit, yaw, 0))
	var goal := foot * l.ankle + Vector3(p[o], p[o + 1], p[o + 2])
	_child(l.thigh)
	var c := goal - _x[l.thigh]
	var len := clampf(c.length(), 0.2, (l.lt + l.lc) * 0.9985)
	c = c.normalized()
	var ky := yaw * 0.7 + p[3] * 0.3 + (p[49] if left else p[50])
	var n := Vector3(sin(ky), 0.6 if absf(c.y) < 0.7 else 0.0, cos(ky))
	n = (n - c * n.dot(c)).normalized()
	var ca := (l.lt * l.lt + len * len - l.lc * l.lc) / (2.0 * l.lt * len)
	var dt := c * ca + n * sqrt(maxf(0.0, 1.0 - ca * ca))
	var dc := (c * len - dt * l.lt).normalized()
	var hinge := c.cross(n)
	_r[l.thigh] = _frame(dt, hinge.cross(dt)) * l.q_t
	_child(l.calf)
	_r[l.calf] = _frame(dc, hinge.cross(dc)) * l.q_c
	_child(l.foot)
	_r[l.foot] = foot
	_child(l.toe)
	_r[l.toe] = Quaternion.from_euler(Vector3(pit * 0.25 if pit > 0.0 and p[o + 1] < 0.06 else pit, yaw, 0))

func _write() -> void:
	var count := _r.size()
	for i in count:
		if _is_finger[i]:
			continue
		var pa := model.parent[i]
		_l[i] = _r[i] if pa < 0 else _r[pa].inverse() * _r[i]
	if mirrored:
		for i in count:
			var q := _l[model.mirror[i]]
			skeleton.set_bone_pose_rotation(i, Quaternion(q.x, -q.y, -q.z, q.w))
		var pel := _x[0]
		skeleton.set_bone_pose_position(0, Vector3(-pel.x, pel.y, pel.z))
		var u := hold_l
		hold_l = Vector3(-hold_r.x, hold_r.y, hold_r.z)
		hold_r = Vector3(-u.x, u.y, u.z)
		var t := palm_l
		palm_l = Vector3(-palm_r.x, palm_r.y, palm_r.z)
		palm_r = Vector3(-t.x, t.y, t.z)
		head_pos.x = -head_pos.x
		bat_pos.x = -bat_pos.x
		bat_rot = Quaternion(bat_rot.x, -bat_rot.y, -bat_rot.z, bat_rot.w)
	else:
		for i in count:
			skeleton.set_bone_pose_rotation(i, _l[i])
		skeleton.set_bone_pose_position(0, _x[0])
	if bat:
		bat.position = bat_pos
		bat.quaternion = bat_rot
