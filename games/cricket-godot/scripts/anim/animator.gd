class_name Animator
extends RefCounted
## Plays clips and the running gait, and crossfades between them in pose space.

var pose := Pose.REST.duplicate()    ## the blended result
var from := Pose.REST.duplicate()
var goal := Pose.REST.duplicate()
var clip: Clip
var t := randf() * 3.0
var rate := 1.0
var bl := 1.0                        ## blend progress
var bl_t := 0.2
var gait := false
var phase := randf()
var speed := 0.0
var go := {}
var off = null                       ## Vector3 that moves the bat on to the real ball
var done := false
var queue := ""

func _init() -> void:
	Anims.define()
	clip = Anims.CLIPS.stand

func play(name: String, o := {}) -> void:
	var c: Clip = Anims.CLIPS.get(name)
	if c == null:
		push_error("no clip " + name)
		return
	_snapshot()
	bl_t = maxf(o.get("blend", 0.18), 0.0001)
	clip = c
	t = o.get("t", 0.0)
	rate = o.get("rate", 1.0)
	gait = false
	done = false
	queue = o.get("next", "")
	off = o.get("off")

func move(v: float, o := {}) -> void:
	if not gait:
		_snapshot()
		bl_t = 0.2
		gait = true
	speed = v
	go = o

func _snapshot() -> void:
	for i in Pose.NCH:
		from[i] = pose[i]
	bl = 0.0

## Shift the origin of the current pose, used when a clip has carried the hips away from it.
func rebase(dx: float, dz: float) -> void:
	for a: PackedFloat32Array in [pose, from]:
		for i in [0, 24, 27, 34]:
			a[i] -= dx
			a[i + 2] -= dz
		if a[47] < 0.5:
			a[12] -= dx
			a[14] -= dz
		if a[48] < 0.5:
			a[15] -= dx
			a[17] -= dz

func finish_blend() -> void:
	bl = 1.0
	for i in Pose.NCH:
		pose[i] = goal[i]

func update(dt: float) -> void:
	if gait:
		phase += dt / gait_period(speed)
		_gait(goal, phase, speed, go)
	else:
		t += dt * rate
		clip.sample(t, goal)
		if off != null:
			_contact()
		if not clip.loop and t >= clip.dur and not done:
			done = true
			if queue != "":
				play(queue, { "blend": 0.3 })
				update(0.0)
				return
	if bl < 1.0:
		bl = minf(1.0, bl + dt / bl_t)
		var k := smoothstep(0.0, 1.0, bl)
		for i in Pose.NCH:
			pose[i] = lerpf(from[i], goal[i], k)
	else:
		for i in Pose.NCH:
			pose[i] = goal[i]

## Pull the blade on to the real ball around the moment of contact.
func _contact() -> void:
	var d := t - clip.tc
	var w := smoothstep(0.0, 1.0, 1.0 + d / 0.15) if d < 0.0 else smoothstep(0.0, 1.0, 1.0 - d / 0.22)
	if w <= 0.0:
		return
	goal[34] += off[0] * w
	goal[35] += off[1] * w
	goal[36] += off[2] * w
	goal[0] += off[0] * 0.45 * w
	goal[1] += clampf(off[1], -0.12, 0.05) * 0.5 * w
	goal[2] += off[2] * 0.45 * w

static func gait_period(v: float) -> float:
	return lerpf(1.30, 1.02, clampf(v / 1.6, 0.0, 1.0)) if v < 1.7 else lerpf(0.80, 0.60, clampf((v - 2.0) / 5.5, 0.0, 1.0))

## Walking and running. Each foot is planted for as long as the ground passes under it, so feet never skate.
static func _gait(p: PackedFloat32Array, ph: float, v: float, o: Dictionary) -> void:
	for i in Pose.NCH:
		p[i] = Pose.REST[i]
	var run := clampf((v - 1.6) / 1.6, 0.0, 1.0)
	var fast := clampf((v - 3.0) / 4.0, 0.0, 1.0)
	var stance := lerpf(0.62, 0.34, run) - 0.06 * fast
	var a := minf(0.62, v * gait_period(v) * stance / 2.0)
	_foot(p, ph, 24, 30, 1.0, run, fast, stance, a)
	_foot(p, ph + 0.5, 27, 32, -1.0, run, fast, stance, a)
	var w := ph * TAU
	var c := cos(w)
	p[0] = c * lerpf(0.018, 0.01, run)
	p[1] = lerpf(0.893, 0.855 - 0.02 * fast, run) + cos(2.0 * w - lerpf(0.6, 2.2, run)) * lerpf(0.012, 0.032, run)
	p[2] = 0.0
	p[3] = -c * lerpf(0.10, 0.20, run)
	p[4] = lerpf(0.02, 0.14 + 0.05 * fast, run)
	p[6] = c * lerpf(0.16, 0.42, run)
	p[7] = lerpf(0.02, 0.12, run)
	p[9] = 0.0
	p[10] = lerpf(0.05, 0.04, run)
	# arms swing opposite to the legs, relative to the chest
	for side in 2:
		var i := 12 if side == 0 else 15
		var s := 1.0 if side == 0 else -1.0
		var k := -c if side == 0 else c
		var th := lerpf(0.02, -0.05, run) + k * lerpf(0.38, 0.85 + 0.1 * fast, run)
		var el := lerpf(0.35, 1.55, run) + k * 0.15 * run
		p[i] = s * (0.17 + lerpf(0.05, -0.02 - 0.04 * maxf(0.0, k), run))
		p[i + 1] = -cos(th) * 0.25 - cos(th + el) * 0.26
		p[i + 2] = sin(th) * 0.25 + sin(th + el) * 0.26
	p[18] = 0.35
	p[19] = -0.2
	p[20] = -1.0
	p[21] = -0.35
	p[22] = -0.2
	p[23] = -1.0
	p[45] = lerpf(0.35, 0.7, run)
	p[46] = p[45]
	p[47] = 1.0
	p[48] = 1.0
	if o.get("bat"): # carried in the right hand; the rig mirrors it for left-handers
		p[44] = 1.0
		p[34] = -0.30
		p[35] = lerpf(0.86, 0.98, run)
		p[36] = 0.12 + c * lerpf(0.10, 0.26, run)
		p[37] = -0.12
		p[38] = lerpf(-0.88, -0.50, run)
		p[39] = lerpf(0.32, 0.80, run)
		p[40] = 1.0
		p[41] = 0.0
		p[42] = 0.0
		p[46] = 1.0
		p[21] = -0.6
		p[22] = -0.3
	if o.get("plane"): # arms out, banking
		var s2 := sin(w * 0.5) * 0.15
		var set_to := [0.74, 1.40 + s2, 0.0, -0.74, 1.40 - s2, 0.0, 0.0, -0.6, -0.6, 0.0, -0.6, -0.6]
		for i in 12:
			p[12 + i] = set_to[i]
		p[45] = 0.05
		p[46] = 0.05
		p[47] = 0.0
		p[48] = 0.0
		p[10] = -0.15
		p[8] = -s2
	if o.get("ball"):
		p[46] = 0.8

static func _foot(p: PackedFloat32Array, ph: float, at: int, rot: int, s: float, run: float, fast: float, st: float, a: float) -> void:
	ph -= floorf(ph)
	var y := 0.0
	var z: float
	var pit: float
	if ph < st:
		var u := ph / st
		z = lerpf(a, -a, u)
		pit = (u - 0.55) / 0.45 * lerpf(0.55, 0.8, run) if u > 0.55 else lerpf(lerpf(-0.28, -0.05, run), 0.0, minf(1.0, u / 0.25))
	else:
		var u := (ph - st) / (1.0 - st)
		var e := smoothstep(0.0, 1.0, u)
		z = lerpf(-a, a, e) + sin(u * PI) * 0.05 * run
		y = sin(pow(u, 0.8) * PI) * lerpf(0.10, 0.30, run) * (1.0 + 0.35 * fast * (1.0 - u))
		pit = lerpf(lerpf(0.55, 0.8, run), lerpf(-0.28, -0.05, run), e) + sin(minf(1.0, u * 1.6) * PI) * lerpf(0.15, 0.75, run)
	p[at] = s * lerpf(0.10, 0.07, run)
	p[at + 1] = y
	p[at + 2] = z + lerpf(0.03, 0.02, run)
	p[rot] = s * 0.08
	p[rot + 1] = pit
