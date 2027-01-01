class_name Actor
extends RefCounted
## A person on the field. It follows one agent of the live match, picks the animation and keeps the rig up to date.

const PARTS := ["skin", "lips", "eyew", "iris", "pupil", "hair", "shirt", "shtrim", "trouser", "shoe", "sole", "cap", "captrim", "helmet", "grille", "pad", "padtrim", "glove", "glovetrim"]
const WATCHERS := ["ready", "stand", "batLean", "umpStand", "umpBend", "keepRise"]

var g                                ## MatchView
var is_bat: bool
var i := 0
var p = null                         ## player record, null for umpires
var agent = null
var x := 0.0
var z := 0.0
var yaw := 0.0
var ty := 0.0
var v := 0.0
var s := 1.0
var vis := false
var hid := false
var mirror := false
var anim := Animator.new()
var mat := ShaderMaterial.new()
var hair_mat := ShaderMaterial.new()
var rig: Rig
var act := ""
var path = null                      ## scripted walk
var colours := {}
var watch := false
var _n := -1
var _snap := false
var _look := 0.0
var _key := ""
var _near: ArrayMesh
var _far: ArrayMesh
var _bare := ""
var _helmeted := ""
var _build := 0
var _face := 0
var _stroke = null
var _struck := false
var _frame := 0

func _init(view, index: int, bat: bool) -> void:
	g = view
	i = index
	is_bat = bat
	mat.shader = g.player_shader
	for n in ["skin_mask", "cloth", "knit", "bits"]:
		mat.set_shader_parameter(n, g.player_tex[n])
	hair_mat.shader = g.hair_shader
	hair_mat.set_shader_parameter("bits", g.player_tex.bits)
	rig = Rig.new(g.model)
	rig.visible = false
	g.add_child(rig)
	if bat:
		rig.bat = Shapes.make_bat(g)
		rig.add_child(rig.bat)

static func lin(c) -> Vector3:
	var k := Color(c).srgb_to_linear()
	return Vector3(k.r, k.g, k.b)

## Head shape, skin photograph, eyebrows and hair cut, always the same for the same person.
static func features(id: String, tone: int, style: int) -> Dictionary:
	var h := absi(hash(id)) / 7
	var o: Dictionary
	if tone < 2:
		o = { "face": 5 + h % 2, "photo": ["skin_eu", "skin_sb"][h / 2 % 2] }
	elif tone < 5:
		o = { "face": h % 3, "photo": ["skin_sa", "skin_sb"][h / 3 % 2] }
	else:
		o = { "face": 3 + h % 2, "photo": ["skin_af", "skin_ag"][h / 2 % 2] }
	o.brow = h / 6 % 3
	o.hair = [",hair0", ",hair1", "", ",hair2", ",hair3", ",hair1,tail0", ",hair5"][clampi(style, 0, 6)] # the third is cropped short: only the painted scalp
	o.tail = ",tail0" if style == 5 else ",tail1" if style == 6 else "" # what still shows under a cap
	o.blue = tone < 2 and h / 36 % 2 == 0
	return o

static func contrast(a, b) -> float:
	return lin(a).distance_to(lin(b))

## o: white (Test clothing), role, alt (clash kit), up (keeper standing up), n (umpire number)
func dress(who, team, o: Dictionary) -> void:
	var white: bool = o.get("white", false)
	var alt: bool = o.get("alt", false)
	var role: String = o.role
	var key := "%s|%s|%s|%s|%s|%s" % [who.id if who else "ump%d" % o.get("n", 0), role, white, who.get("rev", 0) if who else 0, alt, o.get("up", false)]
	if key == _key:
		return
	_key = key
	p = who
	var L: Dictionary
	var mods: String
	var far := ""
	_bare = ""
	var who_id: String = who.id if who else "ump%d" % o.get("n", 0)
	var tone: int = who.look.tone if who else (1 if o.get("n", 0) % 2 else 4)
	var F := features(who_id, tone, who.look.style if who else 0)
	_face = F.face
	var brow := "/brow%d,lashes" % F.brow
	if not who:
		var k: int = o.get("n", 0) % 2
		L = { "skin": Data.SKIN[tone], "hair": "8a8a88", "shirt": "f2f0e8" if white else "c9dbe6", "k2": "1c2430", "k3": "1c2430", "trouser": "1b2027", "cap": "efe8d6", "beard": 0.0 if k else 0.5, "shoe": "22252a" }
		mods = PlayerModel.KIT.fielder + ",collar,hat" + brow
		far = PlayerModel.KIT.far + ",hat"
		s = 0.99
		_build = 3 # the umpires have a body and faces of their own
		_face = 7 + k
		F.photo = "skin_sb" if k else "skin_sa"
		mirror = false
		mat.set_shader_parameter("decal", null)
	else:
		var K: Dictionary = team.kit.duplicate()
		var l: Dictionary = who.look
		if alt:
			var shirt = K.shirt
			K.shirt = K.k2
			K.k2 = shirt
			K.trouser = K.shirt
		L = {
			"skin": Data.SKIN[l.tone], "hair": l.hair, "shirt": "f3f0e4" if white else K.shirt, "k2": K.shirt if white else K.k2,
			"k3": "f3f0e4" if white else K.k3, "trouser": "f1eee2" if white else K.trouser, "cap": K.cap,
			"pat": 0 if white else K.pat, "beard": Data.BEARDS[Data.beard_of(l)][1], "bs": Data.BEARDS[Data.beard_of(l)][2], "stripe": not white, "pad": "f4f4f0" if white else K.shirt,
			"padtrim": "e2e2dc" if white else K.k2, "glove": "f4f4f0", "glovetrim": K.k2, "shoe": "f4f4f2",
		}
		var whiskers: Array = Data.BEARDS[Data.beard_of(l)]
		var fuzz := ",beard%d" % whiskers[3] if whiskers.size() > 3 else ""
		var hair: String = brow + F.hair + fuzz
		var under: String = brow + F.tail + fuzz
		var collar := ",collar" if white else ""
		var cov := int(who.num) % 5
		if role == "bat":
			mods = PlayerModel.KIT.batter + collar + under
			_helmeted = mods
			_bare = PlayerModel.KIT.batter.replace(",helmet", "") + collar + hair
		elif role == "keep":
			mods = PlayerModel.KIT.keeper + collar + (",helmet" if o.get("up") else ",cap") + under
		else:
			var hd := ""
			if role != "bowl":
				if white:
					hd = "hat" if cov < 3 else "cap"
				else:
					hd = "cap" if cov < 2 else "hat" if cov == 2 else ""
			mods = PlayerModel.KIT.fielder + collar + ("," + hd + under if hd else hair)
			far = PlayerModel.KIT.far + ("," + hd if hd else ",lo_hair" if F.hair else "")
		s = l.h
		_build = l.build
		mirror = who.hand == "L" if role == "bat" else who.throwArm == "L"
		var ink = K.shirt if white else (("14202b" if contrast(K.shirt, "ffffff") < 0.7 else "ffffff") if alt else K.ink)
		g.decal("%s|%s|%s|%s" % [who.id, who.get("rev", 0), white, alt], who.name.split(" ")[-1], who.num, String(team.name).replace("United Arab Emirates", "UAE"), Color(ink), Color("f3f0e4" if white else K.k2), Color("f3f0e4" if white else K.shirt), mat)
	_colour(L)
	mat.set_shader_parameter("skin_photo", g.player_tex[F.photo])
	mat.set_shader_parameter("blue_eyes", F.blue)
	_near = g.model.mesh(mods, _build, _face)
	_far = g.model.mesh(far, _build, _face) if far else null
	_wear(_near)
	rig.mirrored = mirror
	rig.scale = Vector3.ONE * s

func _wear(m: ArrayMesh) -> void:
	rig.body.mesh = m
	rig.body.set_surface_override_material(0, mat)
	if m.get_surface_count() > 1:
		rig.body.set_surface_override_material(1, hair_mat)

func _colour(L: Dictionary) -> void:
	colours = L
	var skin := lin(L.skin)
	var cap := lin(L.cap)
	var fixed := { "eyew": "d9d4cc", "iris": "3a2413", "pupil": "050505", "shtrim": L.k3, "sole": "e8e8e8", "helmet": L.cap, "grille": "c9ced6", "pad": "f3f3f0", "padtrim": "dcdcd8", "glove": "f5f5f2", "glovetrim": L.k2 }
	var cols := PackedVector3Array()
	for name in PARTS:
		match name:
			"skin": cols.append(skin)
			"lips": cols.append(skin * Vector3(0.92, 0.62, 0.60))
			"captrim": cols.append(cap * 0.78)
			_: cols.append(lin(L.get(name, fixed.get(name, "ffffff"))))
	mat.set_shader_parameter("cols", cols)
	mat.set_shader_parameter("k2", lin(L.k2))
	mat.set_shader_parameter("k3", lin(L.k3))
	mat.set_shader_parameter("hair_c", lin(L.hair))
	hair_mat.set_shader_parameter("hair_c", lin(L.hair))
	mat.set_shader_parameter("beard", L.beard)
	mat.set_shader_parameter("beard_style", int(L.get("bs", 0)))
	mat.set_shader_parameter("pattern", L.get("pat", 0))
	mat.set_shader_parameter("stripe", L.get("stripe", false))

func helmet(on: bool) -> void:
	if _bare:
		_near = g.model.mesh(_helmeted if on else _bare, _build, _face)
		_wear(_near)

func place(px: float, pz: float, y: float) -> void:
	x = px
	z = pz
	yaw = y
	ty = y

func play(name: String, o := {}) -> void:
	anim.play(name, o)
	act = name

func link(a: Dictionary, live) -> void:
	agent = a
	vis = true
	_snap = true
	_n = -1
	act = ""
	path = null
	_look = 0.0
	_stroke = null
	rig.mirrored = mirror
	follow(a, live)
	anim.update(randf() * 0.5)
	anim.finish_blend()

## Mirror one agent of the live match.
func follow(a: Dictionary, live) -> void:
	x = a.x
	z = a.z
	ty = a.yaw
	if _snap:
		yaw = a.yaw
		_snap = false
	if a.n != _n or a.act != act:
		_change(a, live)
	if a.act == "run" or a.act == "runBat":
		anim.move(maxf(0.6, a.v), { "bat": is_bat, "ball": is_same(live.ball.by, a) })
	elif a.act == "follow":
		anim.move(maxf(0.5, a.v))
		if a.v < 0.4:
			anim.play("stand")
			act = "follow"
	elif a.get("walk"):
		anim.move(1.0)
	elif a.act == "ready" and anim.gait:
		anim.play("ready", { "blend": 0.3 })
	if a.act == "stroke" and _stroke and anim.clip.tc:
		# play the clip so that the bat meets the ball exactly when the ball arrives
		var k: Dictionary = _stroke
		var u: float = live.t - k.tArr
		if k.out.kind != "miss" and u < 0.3:
			var now: bool = k.get("hit", false) and not _struck
			if k.get("hit"):
				_struck = true
			anim.rate = k.rate if u < 0.0 else 1.0
			anim.t = (Anims.TC if now else Anims.TC + u * anim.rate) - g.dt * anim.rate
			if now:
				g.snap_ball = Vector3(k.p.x, k.p.y, k.p.z)
	else:
		_struck = false
	watch = a.act in WATCHERS or a.act == "stroke" and anim.t > 0.3

func _change(a: Dictionary, live) -> void:
	var prev := act
	var A: String = a.act
	_n = a.n
	act = A
	if prev == "dive":
		var dx := 1.55 * (1.0 if rig.mirrored else -1.0) * s
		a.x += cos(a.yaw) * dx
		a.z -= sin(a.yaw) * dx
		x = a.x
		z = a.z
		anim.rebase(-1.55, 0)
		rig.mirrored = mirror
	match A:
		"bowl":
			anim.play(a.clip, { "blend": 0.12, "t": a.at })
			yaw = a.yaw
		"follow":
			anim.rebase(0, 1.75)
			anim.move(3.0)
		"stroke":
			var k: Dictionary = live.sw
			var off := Vector3(k.off[0], k.off[1], k.off[2])
			anim.play(a.clip, { "blend": 0.07, "rate": k.rate, "off": off * 0.4 if k.out.kind == "miss" else off })
			_stroke = k
		"run", "runBat":
			pass
		"dive":
			rig.mirrored = a.get("side", 0) > 0
			anim.play("dive", { "blend": 0.1 })
			yaw = a.yaw
		"ready":
			if a.role in ["field", "bowler"]:
				anim.play(["stand", "hips", "stand"][i % 3] if live.phase == "ready" or live.done else "ready", { "blend": 0.3 })
			else:
				anim.play("stand")
		"stand":
			anim.play("batWalk" if is_bat else "stand", { "blend": 0.3 })
		"pickup":
			anim.play("pickup", { "blend": 0.12 })
		_:
			if A.begins_with("catch") or A.begins_with("jump"):
				yaw += angle_difference(yaw, a.yaw) * 0.7
				anim.play(A, { "blend": 0.1 })
			elif Anims.CLIPS.has(A):
				anim.play(A, { "blend": 0.3 if A == "stance" else 0.1 if A == "lift" else 0.14 })

func update(dt: float) -> void:
	anim.update(dt)
	yaw += angle_difference(yaw, ty) * minf(1.0, dt * 11.0)
	rig.visible = vis
	if not vis:
		return
	rig.position = Vector3(x, 0, z)
	rig.rotation.y = yaw
	var want := 0.0
	if watch:
		want = clampf(angle_difference(yaw, atan2(g.ball.x - x, g.ball.z - z)), -1.1, 1.1) * (-1.0 if rig.mirrored else 1.0)
	_look += (want - _look) * minf(1.0, dt * 7.0)
	var h0 := anim.pose[9]
	if absf(_look) > 0.01:
		anim.pose[9] = clampf(h0 + _look * (0.5 if act == "stroke" else 1.0), -2.0, 2.0)
	draw()
	anim.pose[9] = h0

func draw(always := false) -> void:
	var D: float = Vector2(g.cam.position.x - x, g.cam.position.z - z).length() * g.cam.fov / 40.0
	var m := _far if _far and D > [12.0, 18.0, 26.0][g.quality] else _near
	if rig.body.mesh != m:
		_wear(m)
	_frame += 1
	if D > 45.0 and _frame % 2 and not always:
		return
	rig.solve(anim.pose)

func to_world(q: Vector3) -> Vector3:
	return (q * s).rotated(Vector3.UP, yaw) + Vector3(x, 0, z)

func hand(right := true) -> Vector3:
	return to_world(rig.palm_r if right else rig.palm_l)

## Where the middle of a ball in the hand is.
func held(right := true) -> Vector3:
	return to_world(rig.hold_r if right else rig.hold_l)

func head() -> Vector3:
	return to_world(rig.head_pos + Vector3(0, 0.1, 0))
