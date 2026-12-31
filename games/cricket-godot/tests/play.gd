extends SceneTree
## A simple bot plays whole matches through the real match screen.
## godot --headless --fixed-fps 60 --path . -s tests/play.gd -- fmt overs control seed [out_dir shot...]
## With an output folder it also saves a picture the first time each named moment comes up.

var app: App
var args: PackedStringArray
var want := []
var seen := {}
var balls := 0
var frames := 0
var limit := 200000
var busy := false
var rng := RandomNumberGenerator.new()
var worst := 0.0
var stuck := 0
var last_ball := 0

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	args = OS.get_cmdline_user_args()
	want = Array(args.slice(5))
	var pics := args.size() > 4
	Store.dir = "%s/bot_%d_" % [args[4] if pics else OS.get_cache_dir(), OS.get_process_id()]
	Store.put("settings", { "quality": OS.get_environment("Q") if OS.has_environment("Q") else "low", "sound": not pics, "control": args[2], "replays": true, "pace": "quick" })
	seed(int(args[3]))
	rng.seed = int(args[3])
	app = App.new()
	if pics:
		root.disable_3d = true # the 3D view is drawn only for the pictures; the bot needs --fixed-fps
	root.add_child(app)
	while app.view.stadium.loading() or app._cover:
		await process_frame
	var a: Dictionary = app.teams[0]
	var b: Dictionary = app.teams[2]
	var time := OS.get_environment("TIME") if OS.has_environment("TIME") else "day"
	var m = Rules.create_match({ "fmt": Data.make_format(args[0], int(args[1])), "teams": [a, b], "venue": "river", "pitch": "Balanced", "time": time, "toss": { "win": 0, "bat": true }, "first": int(OS.get_environment("FIRST")), "title": "" })
	app.menus.close()
	app.set_meta("steady", pics) # pictures at full resolution however slow this computer is
	app.start_match(m, { "user": [true, false] })
	var t0 := Time.get_ticks_msec()
	while app.flow and frames < limit:
		frames += 1
		_bot(app.flow)
		var u := Time.get_ticks_usec()
		await process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - u) / 1000.0)
		if pics:
			await _pictures(app.flow)
			if want.is_empty():
				break
	print("%s after %d balls, %d frames, %.1f s. Slowest frame %.0f ms" % [Rules.result_text(m, app.teams) if m.result else "unfinished", balls, frames, (Time.get_ticks_msec() - t0) / 1000.0, worst])
	print(m.inns.map(func(I): return "%d/%d (%s)" % [I.r, I.w, Rules.overs_str(I.b)]))
	if want:
		print("not seen: ", want)
	for i in 30:
		await process_frame
	Store.flush()
	quit()

func _bot(f: MatchFlow) -> void:
	if f == null or f.over:
		return
	if f.balls != balls:
		balls = f.balls
		last_ball = frames
	elif frames - last_ball > 6000:
		print("STUCK: play ", f.play.phase if f.play else "none", " busy ", f.busy, " scene ", app.view.scenes.active(), " replay ", app.view.rep != null, " dialog ", f._dlg != null)
		last_ball = frames
		stuck += 1
		if stuck > 2:
			limit = 0
	if f._dlg:
		if frames % 40 == 0:
			var L := f._dlg.find_children("*", "Button", true, false).filter(func(b): return b.theme_type_variation == "MainButton")
			if L:
				L[0].pressed.emit()
		return
	var p := f.play
	if p == null or f.busy:
		return
	if f.ub:
		if p.phase == "ready":
			f.aim = rng.randf_range(-150, 150) if rng.randf() < 0.5 else null
		elif p.phase == "flight" and not p.sw and not p.passed and not OS.has_environment("LEAVE"):
			f._timing_ring(p)
			if f._ring and f._ring.t - Play.TC - p.ft / float(p.fk) < rng.randf_range(-0.05, 0.03):
				f.shot(["ground", "ground", "loft", "loft", "block"][rng.randi() % 5])
		elif p.phase == "live" and rng.randf() < 0.02:
			f.run()
	if f.uw:
		if p.phase == "ready" and rng.randf() < 0.1:
			f.pick_ball(rng.randi() % 5)
			f._bw.L = rng.randf_range(1.0, 10.0)
			f._clamp_mark()
			f.bowl_press()
		elif p.phase == "runup" and p.time_to_release() < rng.randf_range(0.05, 0.3):
			f.bowl_press()

func _now(f: MatchFlow, name: String) -> bool:
	var p = f.play if f else null
	var g := app.view
	match name:
		"bat": return p != null and f.ub and p.phase == "flight" and p.ft > 0.32 and not p.sw
		"bowl": return p != null and f.uw and not f.busy and p.phase == "ready"
		"runup": return p != null and f.uw and p.phase == "runup" and p.time_to_release() < 0.5
		"live": return p != null and f.ub and p.phase == "live" and p.t > p.ht + 1.0
		"field": return p != null and f.uw and p.phase == "live" and p.t > p.ht + 1.0
		"four", "six": return p != null and p.done and p.res and p.res.get(name)
		"wicket": return g.scenes.active() and f.hud.third != null and g.scenes._t > 1.6
		"replay": return g.rep != null and g.rep.t > lerpf(g.rep.t0, g.rep.t1, 0.55)
		"fifty": return g.scenes.active() and f.hud.third == null and g.scenes._t > 1.5
		"drs": return f.frozen and f.hud.get_child(-1).get_child(0).get_child_count() > 5
		"edge": return f._fx.is_valid() and not f.frozen and g.rep != null and g.rep.t > g.rep.t0 + 0.4
		"sign": return p != null and g.mode == "close" and f.busy and not g.scenes.active() and g._ct > 0.5
		"over": return f._dlg != null and f._dlg.find_children("*", "Button", true, false).size() > 5
		"drop": return p != null and p.dropped
	return false

func _pictures(f: MatchFlow) -> void:
	for name in want.duplicate():
		if _now(f, name):
			want.erase(name)
			root.disable_3d = false
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/m_%s.png" % [args[4], name])
			print("saved ", name)
			root.disable_3d = true
