extends SceneTree
## Renders still pictures of the match view: godot --path . -s tests/shot.gd -- out_dir venue time shot...

var view: MatchView
var args: PackedStringArray

func _init() -> void:
	args = OS.get_cmdline_user_args()
	_go.call_deferred()

func _go() -> void:
	seed(5)
	view = MatchView.new()
	view.quality = int(args[3])
	root.add_child(view)
	await process_frame
	var teams: Array = Data.build_teams()
	var venue = JS.find(Data.VENUES, func(v): return v.id == args[1])
	view.venue(venue, args[2], venue.pitch)
	view.clock = 10.0
	RenderingServer.render_loop_enabled = false # nothing worth drawing while it loads
	while view.stadium.loading():
		view.step(0.02)
		await process_frame
	for name in args.slice(4):
		RenderingServer.render_loop_enabled = false
		_pose(name, teams)
		for i in 12:
			view.step(0.03)
		RenderingServer.render_loop_enabled = true # shirts, boards and particles are painted on drawn frames
		for i in 4:
			view.step(0.02)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], args[2], name])
	quit()

func _pose(name: String, teams: Array) -> void:
	var t = teams[0]
	match name:
		"face":
			var a := view.scenes.lineup(t, [t.xi[0]], false, 0.0)
			view.cut("close", { "a": a[0], "ang": 0.5, "r": 1.6, "y": 1.6, "f": 26.0, "dn": 0.12 })
		"heads": # faces of players from different teams, without caps
			view.scenes.lineup(t, t.xi.slice(0, 6), false, 0.0, 0.42, ["bowl", "bowl", "bowl", "bowl", "bowl", "bowl"])
			for i in 6:
				var k = teams[[0, 1, 2, 4, 5, 6][i]]
				view.fielders[i].dress(k.players[i], k, { "white": i == 5, "role": "bowl" })
			view.cut("fixed", { "p": Vector3(0.5, 1.66, 4.6), "l": Vector3(0, 1.58, 0), "f": 17.0 })
		"row":
			view.scenes.lineup(t, t.xi.slice(0, 5), false, 0.0, 0.85, ["field", "bat", "field", "keep", "field"])
			view.cut("fixed", { "p": Vector3(0.8, 1.45, 6.5), "l": Vector3(0, 0.95, 0), "f": 28.0 })
		"trophy":
			view.scenes.trophy_lift(t, t.xi, t.xi[0], false)
			for i in 70:
				view.step(0.03)
		"joy":
			var a := view.scenes.lineup(t, t.xi.slice(0, 3), false, 0.0, 1.0, ["bowl", "bowl", "field"])
			for q in a:
				q.play("jumpJoy", { "t": q.i * 0.2 })
			view.cut("fixed", { "p": Vector3(0.5, 1.7, 5.0), "l": Vector3(0, 1.5, 0), "f": 26.0 })
		"arms":
			var a := view.scenes.lineup(t, [t.xi[3]], false, 0.0)
			view.cut("close", { "a": a[0], "ang": 0.9, "r": 1.9, "y": 1.2, "f": 26.0, "dn": 0.75 })
		_:
			_live(name, teams)

## A real delivery, stopped at the moment named.
func _live(name: String, teams: Array) -> void:
	var v = view.stadium.venue
	var m = Rules.create_match({ "fmt": Data.make_format("T20", 0), "teams": [teams[0], teams[2]], "venue": v.id, "pitch": v.pitch, "toss": { "win": 0 }, "first": 0 })
	var cx := Ctx.new(teams, m, JS.rng(9))
	var I = Rules.innings(m)
	Rules.set_bowler(m, Sim.pick_bowler(cx))
	var p := Play.new(cx, { "field": Tactics.field_for(Tactics.auto_field(cx).L, Tactics.hs(cx.P[I.st]), v.size), "R": v.size })
	view.bind(p, cx)
	view.cut("bowl" if name == "bowl" else "bat")
	p.start()
	var stop := func() -> bool:
		match name:
			"run": return p.phase == "runup" and p.time_to_release() < 0.5
			"bowl": return p.phase == "flight" and p.ft > 0.15
			"bat": return p.phase == "flight" and p.ft > 0.3
			"hit": return p.sw != null and p.t > p.sw.tArr + 0.01
			"field": return p.phase == "live" and p.t > p.ht + 1.5
		return p.done
	for i in 900:
		p.update(1 / 60.0)
		if p.phase == "live" and name == "field":
			view.to("follow", { "from": "bat" })
		view.step(1 / 60.0)
		if stop.call():
			break
	if name == "hit":
		view.cut("fixed", { "p": Vector3(5.2, 1.4, 5.6), "l": Vector3(0, 0.95, 8.7), "f": 28.0 })
	view.live.done = true
