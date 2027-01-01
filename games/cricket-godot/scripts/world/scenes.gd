class_name Scenes
extends Node3D
## Scripted scenes: wicket celebrations, batting milestones, line-ups, trophy and star awards.

var g                                ## MatchView
var trophy := Shapes.trophy()
var helmet := MeshInstance3D.new()
var _list = null
var _t := 0.0
var _dur := 0.0
var _done = null
var _trophy_by: Actor
var _helmet_by: Actor

func _init(view) -> void:
	g = view

func _ready() -> void:
	add_child(trophy)
	trophy.visible = false
	add_child(helmet)
	helmet.visible = false
	var h: Dictionary = g.model.parts.helmet
	var p: PackedVector3Array = h.p0.duplicate()
	for i in p.size():
		p[i] -= g.model.head_c
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = h.n
	a[Mesh.ARRAY_INDEX] = h.i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	helmet.mesh = m
	var k := StandardMaterial3D.new()
	k.roughness = 0.35
	k.cull_mode = BaseMaterial3D.CULL_DISABLED
	helmet.material_override = k

func active() -> bool:
	return _list != null

func clear() -> void:
	_list = null
	_done = null
	helmet.visible = false
	trophy.visible = false
	_trophy_by = null

func _run(list: Array, dur: float, done = null) -> void:
	_list = list
	_t = 0.0
	_dur = dur
	_done = done
	for a in g.actors:
		a.watch = false
		a.act = "scene"
		a.path = null

func end() -> void:
	if _list == null:
		return
	_list = null
	helmet.visible = false
	g.no_ball = false
	if _done:
		_done.call()

func step(dt: float) -> void:
	_t += dt
	for e in _list:
		if e.size() == 2 and _t >= e[0]:
			e.append(true)
			e[1].call()
	for a: Actor in g.actors:
		if a.path:
			_walk(a, dt)
	if helmet.visible:
		helmet.position = _helmet_by.hand(_helmet_by.rig.mirrored) - Vector3(0, 0.125, 0)
		helmet.rotation.y = _helmet_by.yaw
	if _trophy_by:
		trophy.position = _trophy_by.hand(true).lerp(_trophy_by.hand(false), 0.5) - Vector3(0, 0.16 * trophy.scale.x, 0)
		trophy.rotation.y = _trophy_by.yaw
	if _t >= _dur:
		end()

func _walk(a: Actor, dt: float) -> void:
	var p: Dictionary = a.path
	a.v = minf(p.v, a.v + 7.0 * dt)
	if p.has("curve"): # run in a curve for a while
		a.ty += p.curve * dt
		a.yaw = a.ty
		a.x += sin(a.yaw) * a.v * dt
		a.z += cos(a.yaw) * a.v * dt
		p.T -= dt
		a.anim.move(a.v, { "plane": p.get("plane", false) })
		if p.T <= 0.0:
			a.path = null
			p.then.call(a)
		return
	var d := Vector2(p.x - a.x, p.z - a.z)
	var l := d.length()
	if l < p.get("r", 0.1):
		a.path = null
		a.v = 0.0
		if p.get("then"):
			p.then.call(a)
		return
	var st := minf(l, a.v * dt)
	a.x += d.x / l * st
	a.z += d.y / l * st
	a.ty = atan2(d.x, d.y)
	a.anim.move(a.v, { "bat": a.is_bat })

func send(a: Actor, x: float, z: float, v: float, r: float, then = null) -> void:
	a.path = { "x": x, "z": z, "v": v, "r": r, "then": then }

func face(a: Actor, b: Actor) -> void:
	a.ty = atan2(b.x - a.x, b.z - a.z)

func face_camera(a: Actor) -> void:
	a.ty = atan2(g.cam.position.x - a.x, g.cam.position.z - a.z)

func firework() -> void:
	g.fx.firework(g.stadium.top_r + 4.0, g.quality > 0)
	g.event.emit({ "t": "firework" })

## The bowler or catcher celebrates in their own style, then the team arrives.
func wicket(star: Actor, batter: Actor, big: bool, done: Callable) -> void:
	var L := []
	var name: String = Anims.WICKET_CELEBS[int(star.p.look.celeb) % 10]
	var mates := []
	for a in g.fielders:
		if a != star and a.vis:
			mates.append(a)
	mates.sort_custom(func(a, b): return Vector2(a.x - star.x, a.z - star.z).length() < Vector2(b.x - star.x, b.z - star.z).length())
	var dur := 8.5 if big else 7.0
	var plane := name == "aeroplane"
	var slide := name == "kneeSlide"
	star.rig.mirrored = star.mirror
	L.append([0.0, func():
		star.v = 0.0
		if plane:
			star.path = { "curve": 0.55, "T": 2.7, "v": 5.6, "plane": true, "then": func(s): s.play("armsWide", { "blend": 0.25 }) }
		elif slide:
			star.path = { "curve": 0.01, "T": 0.9, "v": 5.6, "then": func(s): s.play("kneeSlide", { "blend": 0.15 }) }
		else:
			star.play(name, { "blend": 0.2 })
			face_camera(star)
		g.cut("close", { "a": star, "ang": 0.15 if plane or slide else 0.1, "r": 5.2 if plane else 4.0, "y": 1.35, "f": 34.0, "k": 7.0 })
	])
	var meet := 2.3 + (0.9 if plane else 1.0 if slide else 0.0)
	var count := mini(mates.size(), 9 if big else 5)
	var gather := func(i: int):
		var m: Actor = mates[i]
		var row: bool = i > 4
		var n: int = count - 5 if row else mini(5, count)
		var a: float = star.yaw + 2.0 + (i - 4.5 if row else float(i)) / maxf(1.0, n if row else n - 1) * 3.9 # round the far side, so the camera keeps its view of the star
		var r := 1.75 if row else 1.05
		send(m, star.x + sin(a) * r, star.z + cos(a) * r, 7.4, 0.12, func(q):
			face(q, star)
			q.play("highFive" if i == 0 else "huddle" if i % 3 else "clap", { "blend": 0.25, "next": "huddle" })
		)
	for i in count:
		var m: Actor = mates[i]
		L.append([0.15 + i * 0.14, func(): m.play("fistPump" if i % 2 else "leap", { "blend": 0.2, "t": 0.1 })])
		L.append([maxf(0.6, meet - 0.15 - Vector2(m.x - star.x, m.z - star.z).length() / 7.4) + i * 0.05, func(): gather.call(i)])
	for i in range(count, mates.size()):
		var m: Actor = mates[i]
		L.append([0.3 + (i - count) * 0.2, func(): m.play("clap", { "blend": 0.3 })])
	L.append([meet, func():
		for i in count:
			if mates[i].path:
				gather.call(i)
		if not star.path:
			star.play("highFive", { "blend": 0.25, "next": "huddle" })
		g.cut("close", { "a": star, "ang": 0.7, "r": 5.6, "y": 2.0, "f": 36.0, "k": 2.2, "spin": 0.10 })
	])
	if batter:
		L.append([0.2, func(): batter.play("batLean", { "blend": 0.4 })])
		L.append([1.6, func(): send(batter, batter.x + 26.0, batter.z + 8.0, 1.35, 0.1)])
		if not big:
			L.append([dur - 1.9, func(): g.cut("close", { "a": batter, "ang": 0.45, "r": 3.6, "y": 1.5, "f": 30.0, "k": 3.0 })])
	_run(L, dur, done)

## 50, 100, 150, 200, 300 and 400 each get their own, longer, celebration.
func milestone(a: Actor, other: Actor, n: int, done: Callable) -> void:
	var ton := n % 100 == 0
	var big := n >= 200
	var L := []
	var main: String = Anims.HUNDRED_CELEBS[int(a.p.look.ton) % 5] if ton else "fifty"
	var put := func(name: String):
		var off: bool = ton and (Anims.CLIPS[name].o.get("helmet", false) or big)
		a.helmet(not off)
		helmet.visible = off
		_helmet_by = a
		helmet.material_override.albedo_color = Color(a.colours.cap)
		a.play(name, { "blend": 0.25 })
	L.append([0.0, func():
		a.path = null
		put.call(main)
		g.cut("close", { "a": a, "ang": 0.15, "r": 3.9 if ton else 3.4, "y": 1.45, "f": 32.0, "k": 5.0, "spin": 0.06 })
		face_camera(a)
	])
	var t: float = Anims.CLIPS[main].dur + 0.1
	if big:
		var second := "hundredBow" if n >= 400 else "hundredArms" if n >= 300 else "hundredKneel"
		if second == main:
			second = "hundredLeap"
		L.append([t, func():
			put.call(second)
			g.cut("close", { "a": a, "ang": -0.35, "r": 4.6, "y": 1.1, "f": 36.0, "k": 2.5, "spin": -0.08 })
		])
		t += Anims.CLIPS[second].dur
		if n >= 300:
			L.append([t, func():
				put.call("hundredLeap")
				g.cut("fixed", { "p": Vector3(a.x + 9, 3.5, a.z - 12), "l": Vector3(a.x, 1.6, a.z), "f": 38.0, "pan": Vector3(-0.6, 0.5, 0) })
			])
			t += 3.4
	if other:
		L.append([0.8 if ton else 1.2, func(): send(other, a.x + 0.9, a.z + 0.5, 3.2, 0.15, func(o):
			face(o, a)
			o.play("gloveBump", { "blend": 0.3, "next": "batLean" })
		)])
		L.append([t, func():
			a.path = null
			face(a, other)
			a.play("gloveBump", { "blend": 0.3 })
			g.cut("pair", { "a": a, "b": other, "dx": 3.4, "dz": -3.2 })
		])
		t += 1.7
	for f: Actor in g.fielders:
		if f.vis and f.i % 2 == 0:
			L.append([0.9 + f.i * 0.1, func(): f.play("clap", { "blend": 0.3 })])
	if ton:
		for i in 2 + n / 50:
			L.append([0.4 + i * 0.55, firework])
	_run(L, t, done)

## Five wickets or a hat-trick.
func bowler(a: Actor, hat_trick: bool, done: Callable) -> void:
	var L := [[0.0, func():
		a.path = null
		a.play("kneeSlide" if hat_trick else "skyPoint", { "blend": 0.2, "next": "fistPump" })
		face_camera(a)
		g.cut("close", { "a": a, "ang": 0.1, "r": 3.8, "y": 1.4, "f": 32.0, "spin": 0.08 })
	]]
	var i := 0
	for m: Actor in g.fielders:
		if m == a or not m.vis:
			continue
		var n := i
		L.append([0.5 + n * 0.06, func():
			if hat_trick and n < 8:
				var an := n / 8.0 * TAU
				send(m, a.x + sin(an) * 1.6, a.z + 1.0 + cos(an) * 1.6, 6.5, 0.15, func(q):
					face(q, a)
					q.play("jumpJoy", { "blend": 0.2 })
				)
			else:
				m.play("clap", { "blend": 0.3 })
		])
		i += 1
	if hat_trick:
		for k in 7:
			L.append([0.4 + k * 0.5, firework])
	_run(L, 6.5 if hat_trick else 4.2, done)

## Players standing in a row for menus, the toss and presentations.
func lineup(team: Dictionary, ids: Array, white := false, z0 := -14.0, gap := 0.78, roles := []) -> Array[Actor]:
	clear()
	g.live = null
	g.rep = null
	g.no_ball = true
	g.ball_node.visible = false
	g.fx.clear_trail()
	g.fx.hide_marks()
	g.clear_guide()
	g.wk.reset()
	g.wb.reset()
	for a in g.actors:
		a.vis = false
		a.hid = false
	var out: Array[Actor] = []
	for i in ids.size():
		var who = JS.find(team.players, func(q): return q.id == ids[i])
		var r: String = roles[i] if i < roles.size() else "field"
		var a: Actor = null
		for q in (g.batters if r == "bat" else g.fielders):
			if not q.vis:
				a = q
				break
		if a == null or who == null:
			continue
		a.dress(who, team, { "white": white, "role": r })
		if a.is_bat:
			a.helmet(true)
		a.vis = true
		a.agent = null
		a.path = null
		a.watch = false
		a.rig.mirrored = a.mirror
		a.place((i - (ids.size() - 1) / 2.0) * gap, z0, 0.0)
		a.play("batLean" if a.is_bat else ["stand", "hips"][i % 2], { "blend": 0.0, "t": i * 0.7 })
		out.append(a)
	return out

func _hold_trophy(a: Actor, size: float) -> void:
	trophy.visible = true
	trophy.scale = Vector3.ONE * size
	_trophy_by = a

func trophy_lift(team: Dictionary, ids: Array, cap, white: bool, big := true) -> void:
	var A := lineup(team, ids, white, -2.0, 0.74)
	var c: Actor = A[0]
	for a in A:
		if a.p.id == cap:
			c = a
	var rest := A.filter(func(a): return a != c)
	for i in rest.size():
		rest[i].place((i - 4.5) * 0.62, -2.35 - (i % 2) * 0.75, 0.0)
		rest[i].play("clap", { "blend": 0.0, "t": i * 0.13 })
	c.place(0, -1.4, 0)
	c.play("trophyHold", { "blend": 0.0 })
	g.cut("fixed", { "p": Vector3(0, 1.5, 6.2), "l": Vector3(0, 1.35, -2), "f": 34.0, "k": 2.0, "pan": Vector3(0, 0, -0.12) })
	var L := [[1.6, func():
		c.play("trophyLift", { "blend": 0.25, "next": "trophyHold" })
		for i in rest.size():
			rest[i].play("jumpJoy", { "blend": 0.2, "t": i * 0.17 })
		g.excite(1.0, 12.0)
		g.fx.confetti(team.kit)
	]]
	for i in 14:
		L.append([1.8 + i * 0.7, firework])
	L.append([4.6, func():
		c.play("trophyLift", { "blend": 0.25, "next": "trophyHold" })
		g.fx.confetti(team.kit)
	])
	L.append([6.2, func(): g.cut("fixed", { "p": Vector3(5.4, 1.0, 3.6), "l": Vector3(0, 1.5, -2), "f": 38.0, "k": 1.2 })])
	_run(L, INF)
	_hold_trophy(c, 1.0 if big else 0.8)

## An ordinary win: the same party without the cup.
func no_trophy(kit: Dictionary) -> void:
	trophy.visible = false
	_trophy_by.play("jumpJoy", { "blend": 0.0 })
	_trophy_by = null
	_list = _list.filter(func(e): return e[0] != 1.6 and e[0] != 4.6)
	g.excite(1.0, 12.0)
	g.fx.confetti(kit)

## Player of the match or series, alone with a smaller trophy.
func star(team: Dictionary, pid, white: bool) -> void:
	var a := lineup(team, [pid], white, 0.0)[0]
	a.play("trophyHold", { "blend": 0.0 })
	g.cut("fixed", { "p": Vector3(0.75, 1.42, 3.1), "l": Vector3(0.42, 1.32, 0), "f": 30.0, "k": 2.0, "pan": Vector3(-0.03, 0, 0) })
	_run([[2.4, func(): a.play("trophyLift", { "blend": 0.3, "next": "trophyHold" })]], INF)
	_hold_trophy(a, 0.62)
