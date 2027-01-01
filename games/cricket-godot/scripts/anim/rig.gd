class_name Rig
extends Node3D
## One player's skeleton. solve() turns a pose into bone rotations with two-bone IK for arms and legs.
## Every bone rests at identity, so a bone's world rotation maps rest space straight to posed space.

class Limb:
	var clav_i: int
	var uarm: int
	var farm: int
	var hand: int
	var fing1: int
	var fing2: int
	var thumb: int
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
	var tuck: Quaternion             ## lays the thumb across closed fingers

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
var head_pos := Vector3(0, 1.6, 0)
var _r: Array[Quaternion] = []       ## posed world rotation of each bone
var _x := PackedVector3Array()       ## posed head position of each bone
var _l: Array[Quaternion] = []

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

static func _measure(m: PlayerModel) -> void:
	spine = PackedInt32Array([m.bi.pelvis, m.bi.spine1, m.bi.spine2, m.bi.spine3, m.bi.neck, m.bi.head])
	for s in ["l", "r"]:
		var d: Dictionary = m.limb[s]
		var l := Limb.new()
		l.clav_i = m.bi["clav_" + s]
		for k in ["uarm", "farm", "hand", "fing1", "fing2", "thumb", "thigh", "calf", "foot", "toe"]:
			l.set(k, m.bi[k + "_" + s])
		for k in ["la", "lb", "lt", "lc", "clav", "df", "fd", "palm", "curl", "wc", "wr"]:
			l.set(k, d[k])
		l.ankle = d.ankle - d.ball
		l.q_u = d.qU
		l.q_f = d.qF
		l.q_h = d.qH
		l.q_t = d.qT
		l.q_c = d.qC
		# the thumb's own direction, from the middle of its skin
		var h: Dictionary = m.parts.hands
		var mid := Vector3.ZERO
		var n := 0.0
		for v in h.p0.size():
			for j in 4:
				if h.bones[v * 4 + j] == l.thumb:
					mid += h.p0[v] * h.weights[v * 4 + j]
					n += h.weights[v * 4 + j]
		var td: Vector3 = (mid / n - m.bones[l.thumb].head).normalized()
		var palmward := (l.palm - l.fd * l.palm.dot(l.fd)).normalized()
		var out := (td - l.fd * td.dot(l.fd) - palmward * td.dot(palmward)).normalized()
		l.tuck = Quaternion(td, (l.fd * 0.25 - out * 0.7 + palmward * 0.65).normalized())
		limbs.append(l)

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
	_arm(p, limbs[0], true, chest, bx, -d, bz)
	_arm(p, limbs[1], false, chest, bx, -d, bz)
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
	if w > 0.0: # the palm wraps the handle: top hand near the end, bottom hand below it
		var dors := (bx * (0.86 if left else 0.80) + bz * (0.50 if left else -0.35)).normalized()
		var fdir := (by.cross(dors) * -side - by * 0.22).normalized()
		hq = _frame(fdir, dors) * l.q_h
		goal = goal.lerp(bat_pos - by * (0.055 if left else 0.165) - hq * l.palm, w)
	# the shoulder lifts and swings towards the target
	var c := goal - (chest * l.clav + root)
	var dist := c.length()
	c = c.normalized()
	var cn := (chest * l.clav).normalized()
	var reach := minf(1.0, dist / (l.la + l.lb))
	var k := (0.16 + 0.16 * maxf(0.0, c.y) * reach) * reach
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
	var du := c * ca + n * sa
	var df := (c * len - du * l.la).normalized()
	var hinge := n.cross(c)
	_r[l.uarm] = _frame(du, hinge.cross(du)) * l.q_u
	_child(l.farm)
	var rf := _frame(df, hinge.cross(df)) * l.q_f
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
	var c0 := clampf(p[45] if left else p[46], 0.0, 1.15) # 0 open hand, .35 hanging loose, .8 holding a ball, 1 fist
	var curl := (0.02 + 0.74 * pow(c0 / 0.7, 2.2) if c0 < 0.7 else 0.20 + 0.80 * c0) * (1.0 - w) + 1.05 * w
	var fist := smoothstep(0.6, 1.0, p[45] if left else p[46]) * (1.0 - w) # closes fully, thumb over the fingers
	_child(l.fing1)
	_r[l.fing1] = q * Quaternion(l.curl, side * (curl * 1.02 + fist * 0.42))
	_child(l.fing2)
	_r[l.fing2] = _r[l.fing1] * Quaternion(l.curl, side * (curl * 1.5 + fist * 0.45))
	_child(l.thumb)
	_r[l.thumb] = q * Quaternion(l.fd, -side * curl * 0.55).slerp(l.tuck, fist)
	if left:
		palm_l = q * l.palm + _x[l.hand]
	else:
		palm_r = q * l.palm + _x[l.hand]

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
		var pa := model.parent[i]
		_l[i] = _r[i] if pa < 0 else _r[pa].inverse() * _r[i]
	if mirrored:
		for i in count:
			var q := _l[model.mirror[i]]
			skeleton.set_bone_pose_rotation(i, Quaternion(q.x, -q.y, -q.z, q.w))
		var pel := _x[0]
		skeleton.set_bone_pose_position(0, Vector3(-pel.x, pel.y, pel.z))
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
