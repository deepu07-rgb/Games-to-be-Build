class_name MatchView
extends Node3D
## The 3D match: actors driven by the live engine, ball, cameras, light and lens, instant replays.
## Celebration and presentation scenes are in scenes.gd.

signal event(e: Dictionary)          ## match events, passed on to the referee, commentary and sound

const REC := 720                     ## frames of replay memory

var model: PlayerModel = load("res://assets/player/player_model.res")
var player_shader: Shader = load("res://shaders/player.gdshader")
var hair_shader: Shader = load("res://shaders/hair.gdshader")
var player_tex := {}                 ## skin_mask, cloth, knit, bits and the skin photographs

var cam := Camera3D.new()
var lens := CameraAttributesPractical.new()
var sun := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()
var stadium := Stadium.new()
var fx := Fx.new()
var scenes := Scenes.new(self)
var wk := Wicket.new(Flight.STZ)     ## striker's end
var wb := Wicket.new(-Flight.STZ)    ## bowler's end
var actors: Array[Actor] = []
var fielders: Array[Actor] = []
var batters: Array[Actor] = []
var umpires: Array[Actor] = []
var linked: Array[Actor] = []
var quality := 2                     ## 0 light, 1 medium, 2 full
var live = null                      ## the Play being shown
var ball := Vector3(0, 0.04, 0)
var ball_node := Node3D.new()
var no_ball := false
var snap_ball = null
var dt := 0.0
var clock := 0.0
var shake := 0.0
var keeper: Actor
var mood := 0.12
var rep = null                       ## replay in progress
var guide := Node3D.new()

var mode := "orbit"
var focus := Vector3.ZERO
var _co := {}
var _ct := 0.0
var _snap := true
var _cp := Vector3(20, 9, 40)
var _cl := Vector3.ZERO
var _cf := 36.0
var _mood_t := 0.0
var _venue_key := ""
var _decals := {}
var _hand = null
var _ball_mat := StandardMaterial3D.new()
var _seam_mat := StandardMaterial3D.new()
var _rec := []
var _rn := 0
var _rt := -1.0
var _hits := []                      ## times the stumps were hit, for replays
var _track = null
var _ft := PackedFloat32Array()
var _good := 0
var too_slow := false               ## even the lowest resolution is not smooth: the app may lower the detail
var _venue_args := []
var _res := 1.0

func _ready() -> void:
	for n in ["skin_mask", "cloth", "knit", "bits", "skin_sa", "skin_sb", "skin_af", "skin_ag", "skin_eu"]:
		player_tex[n] = load("res://assets/player/%s.webp" % n)
	add_child(stadium)
	add_child(cam)
	cam.near = 0.12
	cam.far = 900.0
	cam.attributes = lens
	cam.environment = stadium.environment
	cam.position = _cp
	cam.current = true
	for l in [sun, fill]:
		add_child(l)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_fade_start = 0.95
	fill.light_color = Color("fff4e6")
	fill.light_specular = 0.3
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fx)
	add_child(wk)
	add_child(wb)
	add_child(guide)
	add_child(scenes)
	_make_ball()
	for i in 15:
		var a := Actor.new(self, i, i == 11 or i == 12)
		actors.append(a)
		(fielders if i < 11 else batters if i < 13 else umpires).append(a)
	set_quality(quality)

func _make_ball() -> void:
	var s := SphereMesh.new()
	s.radius = Flight.BR
	s.height = Flight.BR * 2
	s.radial_segments = 24
	s.rings = 14
	_ball_mat.roughness = 0.35
	var n := MeshInstance3D.new()
	n.mesh = s
	n.material_override = _ball_mat
	ball_node.add_child(n)
	for off in [-0.0035, 0.0, 0.0035]:
		var t := TorusMesh.new()
		t.inner_radius = Flight.BR * 0.955
		t.outer_radius = Flight.BR * 1.02
		t.rings = 32
		t.ring_segments = 6
		var k := MeshInstance3D.new()
		k.mesh = t
		k.material_override = _seam_mat
		k.position.y = off
		k.scale.y = 0.6
		ball_node.add_child(k)
	_seam_mat.roughness = 0.8
	add_child(ball_node)
	ball_node.visible = false
	ball_colour("white")

func ball_colour(kind: String) -> void:
	_ball_mat.albedo_color = Color("8e1620" if kind == "red" else "f0508c" if kind == "pink" else "f7f5ee")
	_seam_mat.albedo_color = Color("e9e2d0" if kind == "red" else "2f4f3a")
	fx.trail_c = Color("ffb0a0" if kind == "red" else "ffffff")

## Name and number for one shirt, painted once and kept.
func decal(key: String, name: String, num, code: String, ink: Color, edge: Color, mat: ShaderMaterial) -> void:
	if _decals.has(key):
		mat.set_shader_parameter("decal", _decals[key])
		return
	mat.set_shader_parameter("decal", null)
	mat.set_meta("decal", key)
	Painter.paint(self, Vector2i(512, 256), func(c: Control):
		Painter.text(c, name.to_upper(), 128, 46, 40, ink, 800, 1, 210)
		Painter.text(c, str(num), 128, 134, 150, ink, 800, 1, 0, 10, edge)
		Painter.text(c, code.to_upper(), 384, 116, 42, ink, 800, 1, 190)
		Painter.text(c, str(num), 324, 66, 28, ink, 800, 1)
	, func(t):
		if _decals.size() > 80:
			_decals.erase(_decals.keys()[0])
		_decals[key] = t
		if mat.get_meta("decal") == key:
			mat.set_shader_parameter("decal", t)
	)

# ------------------------------------------------------------ setup
func set_quality(q: int) -> void:
	quality = q
	var vp := get_viewport()
	var env := stadium.environment
	var mobile := RenderingServer.get_current_rendering_method() != "forward_plus"
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if mobile else Viewport.SCALING_3D_MODE_FSR
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_8X if q else Viewport.ANISOTROPY_4X
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])
	sun.light_angular_distance = 0.0
	sun.shadow_enabled = q > 0
	env.ssao_enabled = q > 1 and not mobile
	env.ssao_radius = 0.5
	env.ssao_intensity = 2.2
	env.ssao_light_affect = 0.15
	env.glow_enabled = q > 0 and not mobile # the phone renderer has too little range: white clothes would shine
	env.glow_intensity = 0.25
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 3.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.14
	_res = 1.0
	vp.scaling_3d_scale = 1.0
	_venue_key = ""

func venue(v: Dictionary, time: String, soil: String, white_ball := true) -> void:
	var k := "%s|%s|%s|%d|%s" % [v.id, time, soil, quality, white_ball]
	if k == _venue_key:
		return
	_venue_key = k
	_venue_args = [v, time, soil, white_ball]
	stadium.build(v, time, soil, quality, white_ball)
	var L := stadium.light
	sun.light_color = Color(L.sun)
	sun.light_energy = L.sun_e
	sun.look_at_from_position(L.pos, Vector3.ZERO)
	stadium.environment.ambient_light_sky_contribution = 1.0
	stadium.environment.background_energy_multiplier = 1.0
	stadium.environment.ambient_light_energy = L.env
	stadium.environment.tonemap_exposure = L.exp

## Build the ground again after a change of quality.
func refresh() -> void:
	if _venue_args:
		venue.callv(_venue_args)

## Attach a new delivery to the pooled actors. A player keeps the same actor from ball to ball.
func bind(play, cx) -> void:
	live = play
	var white: bool = cx.m.fmt.id == "TEST"
	var I = play.I
	var teams: Array = cx.side
	var ft: Dictionary = teams[I.bowl]
	var bt: Dictionary = teams[I.bat]
	var clash := not white and Actor.contrast(teams[0].kit.shirt, teams[1].kit.shirt) < 0.42
	var order: Array = play.A.filter(func(a): return a.role in ["field", "keeper", "bowler"])
	var pool := fielders.duplicate()
	var take := {}
	for k in order.size():
		for q in pool:
			if q.p and q.p.id == order[k].pid:
				take[k] = q
				pool.erase(q)
				break
	linked.clear()
	for k in order.size():
		var a: Dictionary = order[k]
		var q: Actor = take[k] if take.has(k) else pool.pop_front()
		q.dress(a.p, ft, { "white": white, "role": "keep" if a.role == "keeper" else "bowl" if a.role == "bowler" else "field", "alt": clash and I.bowl == 1, "up": a.get("up", false) })
		_link(q, a)
		if a.role == "keeper":
			keeper = q
	var b0 := batters[0]
	var b1 := batters[1]
	if b1.p and b1.p.id == play.S.pid or b0.p and b0.p.id == play.N.pid:
		b0 = batters[1]
		b1 = batters[0]
	b0.dress(play.S.p, bt, { "white": white, "role": "bat", "alt": clash and I.bat == 1 })
	b1.dress(play.N.p, bt, { "white": white, "role": "bat", "alt": clash and I.bat == 1 })
	b0.helmet(true)
	b1.helmet(true)
	_link(b0, play.S)
	_link(b1, play.N)
	for k in 2:
		umpires[k].dress(null, null, { "white": white, "role": "ump", "n": k })
		_link(umpires[k], play.U2 if k else play.U)
	scenes.clear()
	clear_guide()
	wk.reset()
	wb.reset()
	_rn = 0
	_rt = -1.0
	_hits.clear()
	fx.clear_trail()
	_hand = null
	no_ball = false

func _link(q: Actor, a: Dictionary) -> void:
	linked.append(q)
	q.link(a, live)

func actor(pid) -> Actor:
	for a in actors:
		if a.vis and a.p and a.p.id == pid:
			return a
	return null

# ------------------------------------------------------------ frame
func step(delta: float) -> void:
	dt = delta
	clock += dt
	if rep:
		_replay_step()
	else:
		var acting := scenes.active()
		if live and not acting:
			var list: Array = live.ev
			live.ev = []
			for e in list:
				_event(e)
			for q in linked:
				q.follow(q.agent, live)
		if acting:
			scenes.step(dt)
		for a in actors:
			a.update(dt)
		_ball_step()
		if live and not scenes.active():
			_record()
	wk.step(dt * (rep.rate if rep else 1.0))
	wb.step(dt)
	stadium.cheer += (mood - stadium.cheer) * minf(1.0, dt * (4.0 if mood > stadium.cheer else 0.6))
	if _mood_t > 0.0:
		_mood_t -= dt
		if _mood_t <= 0.0:
			mood = 0.12
	stadium.step(dt)
	_camera()
	_shade()
	# a keeper standing up to the stumps would block the batter's view of the ball
	if keeper and keeper.vis:
		keeper.rig.visible = not (mode == "bat" and keeper.agent and keeper.agent.get("up", false) and not rep and not scenes.active())

func excite(k: float, t: float) -> void:
	mood = maxf(mood, k)
	_mood_t = maxf(_mood_t, t)

func _event(e: Dictionary) -> void:
	match e.t:
		"bowled":
			_stumps(wk, [e.x, 1.0, e.sp / 3.6, false])
			live.S.act = "bowledOut"
			live.S.at = 0
			live.S.n += 1
		"bails":
			_stumps(wk if e.end == "k" else wb, [randf_range(-0.075, 0.075), -1.0 if e.end == "k" else 1.0, 6.0, true])
		"bounce":
			fx.dust(Vector3(e.x, 0, e.z), 0.5 if live.m.pitch == "Green" else 1.0)
		"contact":
			shake = 0.05 if JS.nz(e.get("sp"), 0) > 26 else 0.015
		"appeal":
			for q in linked:
				var a: Dictionary = q.agent
				if a.role in ["bowler", "keeper"] or a.role == "field" and a.get("close"):
					a.act = "appeal"
					a.n += 1
					a.tx = null
					a.yaw = atan2(live.U.x - a.x, live.U.z - a.z)
	event.emit(e)

func _stumps(w: Wicket, a: Array) -> void:
	w.hit(a[0], a[1], a[2], a[3])
	_hits.append({ "t": clock, "w": w, "a": a, "f": false })

func _ball_step() -> void:
	if live == null:
		ball_node.visible = false
		return
	var b: Dictionary = live.ball
	var speed := 0.0
	ball_node.visible = not no_ball
	if b.mode == "held" and b.by:
		for q in linked:
			if is_same(q.agent, b.by):
				var left := q.rig.mirrored
				ball = q.hand(not left)
				if q.act in ["keepTake", "dive", "stump"] or q.act.begins_with("catch") or q.act.begins_with("jump"):
					ball = ball.lerp(q.hand(left), 0.5)
				_hand = { "p": ball, "t": clock, "o": null }
				break
		fx.clear_trail()
	else:
		var at: Vector3 = snap_ball if snap_ball != null else Vector3(b.x, b.y, b.z)
		snap_ball = null
		if _hand:
			# leave the hand smoothly rather than jumping to the computed flight
			var k: float = 1.0 - (clock - _hand.t) / 0.13
			if k > 0.0 and (live.phase != "live" or b.mode == "throw"):
				if _hand.o == null:
					_hand.o = _hand.p - at
				at += _hand.o * k * k
		speed = Vector3(b.vx, b.vy, b.vz).length()
		ball = Vector3(at.x, maxf(Flight.BR, at.y), at.z)
	_show_ball(speed, 26.0 if live.spin else 40.0, b.mode == "held")

func _show_ball(speed: float, turn: float, held: bool) -> void:
	ball_node.position = ball
	var D := ball.distance_to(cam.position) * cam.fov / 36.0
	ball_node.scale = Vector3.ONE * (1.0 if held else clampf(D / 11.0, 1.0, 5.0)) # keep it visible from far away
	ball_node.rotation.x = fmod(ball_node.rotation.x + dt * turn, TAU)
	fx.step_trail(ball, speed, D, cam)

func _shade() -> void:
	fx.blobs_begin()
	var night: float = stadium.light.night if stadium.light else 0.0
	for a in actors:
		if not a.vis:
			continue
		var P := a.anim.pose
		var at := Vector3(P[0] * (-1.0 if a.rig.mirrored else 1.0), 0, P[2]).rotated(Vector3.UP, a.yaw) + Vector3(a.x, 0.02, a.z)
		var w := (0.75 if quality else 1.0) * (1.5 if P[1] < 0.4 else 1.0)
		fx.put_blob(at, w, w)
		if night > 0.4: # four faint shadows, one from each floodlight
			for i in 4:
				var an := i * PI / 2 + 0.55
				fx.put_blob(at + Vector3(sin(an) * 0.62, -0.002, cos(an) * 0.62), 0.42, 1.5, an)
	if ball_node.visible and ball.y > 0.1:
		var w := 0.2 + ball.y * 0.04 + maxf(0.0, cam.position.distance_to(ball) - 20.0) * 0.012
		fx.put_blob(Vector3(ball.x, 0.021, ball.z), w, w)
	fx.blobs_end()

# ------------------------------------------------------------ cameras
func cut(m: String, o := {}) -> void:
	mode = m
	_co = o
	_ct = 0.0
	_snap = true

func to(m: String, o := {}) -> void:
	if mode != m:
		mode = m
		_co = o
		_ct = 0.0

func portrait() -> bool:
	var s := get_viewport().get_visible_rect().size
	return s.x < s.y

func _camera() -> void:
	_ct += dt
	var o := _co
	var size := get_viewport().get_visible_rect().size
	var asp := size.x / maxf(1.0, size.y)
	var por := 1.65 if asp < 1.0 else 1.18 if asp < 1.45 else 1.0
	var P := Vector3.ZERO
	var L := Vector3.ZERO
	var f := 36.0
	var k := 6.0
	focus = Vector3.ZERO
	match mode:
		"bat":
			P = Vector3(live.h * 0.62, 2.45, 17.3)
			L = Vector3(live.h * 0.10, 0.82, -4)
			f = 33.0 * por
			focus.z = 4
			if o.get("high"):
				P = Vector3(0, 4.6, 19.5)
				L = Vector3(0, 0.3, -2)
				f = 32.0 * por
		"bowl":
			P = Vector3(-signf(live.side) * 0.7, 6.4, -41)
			L = Vector3(0, -1.1 if asp < 1.0 else 0.55, 3.5)
			f = 15.5 * por
			focus.z = 2
		"bowlLow":
			P = Vector3(live.side, 2.9, -20.5)
			L = Vector3(live.side * 0.1, 0.7, 8)
			f = 30.0 * por
		"follow":
			var from_bat: bool = o.get("from", "bat") == "bat"
			if not o.has("front"):
				o.front = ball.z < 7.0 or not from_bat
			var sz := (17.0 if o.front else -6.0) if from_bat else (-24.0 if o.front else -6.0)
			var d := Vector2(ball.x, ball.z - sz).length()
			var u := clampf(0.18 + d * 0.0045, 0.18, 0.52)
			P = Vector3(ball.x * u, 3.2 + d * 0.115 + ball.y * 0.16, lerpf(sz, ball.z, u))
			L = Vector3(ball.x + live.ball.vx * 0.10, maxf(0.6, ball.y * 0.82), ball.z + live.ball.vz * 0.10)
			f = clampf(56.0 - d * 0.38, 26.0, 50.0) * (1.35 if asp < 1.0 else 1.0)
			k = 3.6
			focus = Vector3(ball.x, 0, ball.z)
		"close":
			var a: Actor = o.a
			var hd := a.head()
			var an: float = o.get("ang", 0.0) + a.yaw + sin(_ct * 0.25) * 0.12 + o.get("spin", 0.0) * _ct
			var r: float = o.get("r", 3.4) * (1.2 if asp < 1.0 else 1.0)
			P = Vector3(hd.x + sin(an) * r, maxf(0.4, o.get("y", 1.55) + (hd.y - 1.65) * 0.3), hd.z + cos(an) * r)
			L = Vector3(hd.x, hd.y - o.get("dn", 0.28), hd.z)
			f = o.get("f", 30.0)
			k = o.get("k", 5.0)
			focus = Vector3(a.x, 0, a.z)
		"pair":
			var m := Vector3(o.a.x + o.b.x, 0, o.a.z + o.b.z) / 2.0
			P = m + Vector3(o.get("dx", 5.0), 1.7, o.get("dz", -5.0))
			L = m + Vector3(0, 1.15, 0)
			f = 34.0
			k = 4.0
			focus = m
		"fixed":
			P = o.p + o.get("pan", Vector3.ZERO) * _ct
			L = o.l
			f = o.get("f", 34.0) * (1.35 if asp < 1.0 else 1.0)
			k = o.get("k", 5.0)
			focus = Vector3(L.x, 0, L.z)
		_:
			var a: float = clock * 0.035 + o.get("a0", 0.0)
			var R: float = o.get("R", 34.0)
			P = Vector3(sin(a) * R, o.get("y", 9.0), cos(a) * R)
			L = Vector3(0, o.get("ly", 5.0), 0)
			f = 46.0 * (1.2 if asp < 1.0 else 1.0)
			k = 2.0
	var s := 1.0 if _snap else 1.0 - exp(-dt * k)
	var first := _snap
	_snap = false
	_cp = _cp.lerp(P, s)
	_cl = _cl.lerp(L, (1.0 if first else 1.0 - exp(-dt * 11.0)) if mode == "follow" else minf(1.0, s * 1.5))
	_cf += (f - _cf) * s
	cam.position = _cp
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 0.25)
		cam.position += Vector3(randf() - 0.5, randf() - 0.5, 0) * shake
	cam.look_at(_cl)
	cam.fov = _cf
	_lens(first)

func _lens(first: bool) -> void:
	var near := mode in ["close", "fixed", "pair"]
	var d := maxf(1.5, Vector2(cam.position.x - focus.x, cam.position.z - focus.z).length())
	fill.look_at_from_position(cam.position + Vector3(0, 2.2, 0), _cl)
	fill.light_energy = (0.30 + 0.12 * stadium.light.get("night", 0.0)) * (1.0 if near else 0.6)
	sun.directional_shadow_max_distance = d + (12.0 if near else 26.0)
	sun.directional_shadow_split_1 = 0.55 if near else 0.6
	# only the far background goes soft; the players in front always stay sharp
	var blur := 0.045 if near else 0.0 if mode == "follow" else 0.008
	# with smoothed edges the blur only reads depth correctly when ambient occlusion is on, so they go together
	lens.dof_blur_far_enabled = stadium.environment.ssao_enabled and blur > 0.0
	lens.dof_blur_far_distance = 38.0 if mode == "bat" else 56.0 if mode == "bowl" else d * 1.5 + 2.0
	lens.dof_blur_far_transition = lens.dof_blur_far_distance * 0.8
	lens.dof_blur_amount = blur if first else lerpf(lens.dof_blur_amount, blur, 0.1)

## Where a point on screen lands on the ground, or null above the horizon.
func ground_at(at: Vector2):
	var d := cam.project_ray_normal(at)
	if d.y > -0.001:
		return null
	return cam.position + d * (-cam.position.y / d.y)

# ------------------------------------------------------------ replay
func now() -> float:
	return clock

func _record() -> void:
	if clock - _rt < 0.0155:
		return
	_rt = clock
	var a := []
	for q in actors:
		a.append([q.x, q.z, q.yaw, q.rig.mirrored, q.vis, q.anim.pose.duplicate()])
	var f := [clock, ball, ball_node.visible, a]
	if _rec.size() < REC:
		_rec.append(f)
	_rec[_rn % REC] = f
	_rn += 1

## Show part of the last ball again. shot is a fixed camera: { p, l, f }.
func replay(t0: float, t1: float, rate: float, shot: Dictionary, done: Callable) -> void:
	rep = { "t": t0, "t0": t0, "t1": t1, "rate": rate, "done": done, "i": maxi(0, _rn - REC) }
	for h in _hits:
		h.f = h.t < t0
	wk.reset()
	wb.reset()
	fx.clear_trail()
	cut("fixed", shot)

func stop_replay() -> void:
	if not rep:
		return
	var r: Dictionary = rep
	rep = null
	fx.clear_trail()
	for a in actors:
		a.rig.mirrored = a.mirror
	r.done.call()

func _replay_step() -> void:
	var r: Dictionary = rep
	r.t += dt * r.rate
	if r.t >= r.t1 or _rn < 2:
		stop_replay()
		return
	var i: int = maxi(r.i, maxi(0, _rn - REC))
	while i < _rn - 2 and _rec[(i + 1) % REC][0] < r.t:
		i += 1
	r.i = i
	var A: Array = _rec[i % REC]
	var B: Array = _rec[(i + 1) % REC]
	var u := clampf((r.t - A[0]) / maxf(0.0001, B[0] - A[0]), 0.0, 1.0)
	ball = A[1].lerp(B[1], u)
	ball_node.visible = A[2]
	_show_ball(20.0, 9.0, false)
	for j in actors.size():
		var q := actors[j]
		var a: Array = A[3][j]
		var b: Array = B[3][j]
		q.rig.visible = a[4]
		if not a[4]:
			continue
		q.x = lerpf(a[0], b[0], u)
		q.z = lerpf(a[1], b[1], u)
		q.yaw = lerp_angle(a[2], b[2], u)
		q.rig.mirrored = a[3]
		var pa: PackedFloat32Array = a[5]
		var pb: PackedFloat32Array = b[5]
		for c in Pose.NCH:
			q.anim.pose[c] = lerpf(pa[c], pb[c], u)
		q.rig.position = Vector3(q.x, 0, q.z)
		q.rig.rotation.y = q.yaw
		q.draw(true)
	for h in _hits:
		if not h.f and r.t >= h.t:
			h.f = true
			h.w.hit(h.a[0], h.a[1], h.a[2], h.a[3])

func hide_actors(f: Callable) -> void:
	for a in actors:
		if a.vis and f.call(a):
			a.vis = false
			a.hid = true

func show_actors() -> void:
	for a in actors:
		if a.hid:
			a.vis = true
			a.hid = false

# ------------------------------------------------------------ review graphics: ball path, pitching point, impact, projected path
func clear_guide() -> void:
	for c in guide.get_children():
		c.queue_free()
	_track = null

func track(play) -> void:
	clear_guide()
	var v = play.review
	if not v:
		return
	var hit := Vector3(v.at.x, v.at.y, v.at.z)
	var before := PackedVector3Array()
	var after := PackedVector3Array([hit])
	for q in play.path.p:
		if q.z < hit.z:
			before.append(q)
		elif q.z < Flight.STZ + 0.25:
			after.append(q)
	_track = { "a": _tube(before, "e23b3b", 1.0), "b": null, "im": null }
	if v.kind == "lbw":
		_track.b = _tube(after, "4aa3ff", 0.75)
		var p := PlaneMesh.new()
		p.size = Vector2(0.2286, 2 * Flight.STZ)
		_guide(p, "4aa3ff", 0.28).position.y = 0.013
	if play.path.bz != null and play.path.bz < hit.z:
		var c := CylinderMesh.new()
		c.top_radius = 0.07
		c.bottom_radius = 0.07
		c.height = 0.004
		_guide(c, "ffd447", 1.0).position = Vector3(play.path.bx, 0.018, play.path.bz)
	var s := SphereMesh.new()
	s.radius = Flight.BR * 1.25
	s.height = s.radius * 2
	_track.im = _guide(s, "ffffff", 1.0)
	_track.im.position = hit
	track_at(0.0)

func _guide(m: Mesh, col: String, a: float) -> MeshInstance3D:
	var k := StandardMaterial3D.new()
	k.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	k.albedo_color = Color(Color(col), a)
	k.disable_fog = true
	if a < 1.0:
		k.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		k.render_priority = 4
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = k
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guide.add_child(n)
	return n

func _tube(p: PackedVector3Array, col: String, a: float) -> MeshInstance3D:
	if p.size() < 4:
		return null
	var k := maxi(1, p.size() / 60)
	var s := PackedVector3Array()
	for i in p.size():
		if i % k == 0 or i == p.size() - 1:
			s.append(p[i])
	var n := _guide(Shapes.tube(s, Flight.BR * 0.95), col, a)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tube.gdshader")
	m.set_shader_parameter("col", Color(Color(col), a))
	n.material_override = m
	return n

## u runs 0 to 1 up to the impact and 1 to 2 along the projected path.
func track_at(u: float) -> void:
	if not _track:
		return
	if _track.a:
		_track.a.material_override.set_shader_parameter("u", u)
	_track.im.visible = u >= 1.0
	if _track.b:
		_track.b.material_override.set_shader_parameter("u", u - 1.0)

# ------------------------------------------------------------ keep it smooth: trade resolution before anything else
func governor(ms: float) -> void:
	if ms > 250.0:
		return
	_ft.append(ms)
	if _ft.size() < 50:
		return
	_ft.sort()
	var m := _ft[30]
	_ft.clear()
	if m > 19.5 and _res > 0.6:
		_res = maxf(0.6, _res - (0.16 if m > 28.0 else 0.08))
		_good = 0
	elif m > 21.0 and _res <= 0.6:
		too_slow = true
	elif m < 17.2 and _res < 1.0:
		_good += 1
		if _good < 6:
			return
		_good = 0
		_res = minf(1.0, _res + 0.06)
	get_viewport().scaling_3d_scale = _res
