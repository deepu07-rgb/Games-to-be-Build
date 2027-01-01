extends SceneTree
## Walks through every screen and saves a picture of each: godot --path . -s tests/tour.gd -- out_dir name...

var app: App
var out: String

func _init() -> void:
	_go.call_deferred()

func _settle(n := 6) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw

func _shot(name: String) -> void:
	await _settle()
	root.get_texture().get_image().save_png("%s/ui_%s.png" % [out, name])
	print("saved ", name)

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	Store.dir = "%s/save_%d_" % [out, OS.get_process_id()]
	Store.put("settings", { "quality": "low", "sound": false })
	seed(4)
	app = load("res://scripts/game/app.gd").new()
	RenderingServer.render_loop_enabled = false
	root.add_child(app)
	while app.view.stadium.loading() or app._cover:
		await process_frame
	var M := app.menus
	for name in args.slice(1):
		match name:
			"home": M.home()
			"quick": M.quick()
			"xi": M.pick_xi(app.teams[0], M.quick, M.quick, "Go to the toss")
			"toss":
				M.quick()
				M.toss(M._quick)
			"tours": M.tours()
			"hub", "table", "leaders", "present":
				app.tour = Comp.create("wct20", app.teams, { "user": "IND", "overs": 2 })
				if name == "present":
					while not app.tour.done:
						Comp.sim_fixture(app.tour, Comp.next(app.tour), app.teams)
					M.present()
					for i in 70:
						app.view.step(0.03)
				else:
					for i in 8:
						Comp.sim_fixture(app.tour, Comp.next(app.tour), app.teams)
					M.hub()
					var tab := ["hub", "table", "leaders"].find(name)
					var bar: Node = M._scr.find_children("*", "HFlowContainer", true, false)[0]
					bar.get_child(tab).button_pressed = true
					bar.get_child(tab).pressed.emit()
			"squads": M.squad_list()
			"team": M.team_page(app.teams[2])
			"edit": M.edit(app.teams[0], app.teams[0].players[1])
			"look":
				M.edit(app.teams[0], app.teams[0].players[1])
				var bar: Node = M._scr.find_children("*", "HFlowContainer", true, false)[0]
				bar.get_child(3).button_pressed = true
				bar.get_child(3).pressed.emit()
			"settings": M.settings()
			"help": M.help()
			"player": app.player_card(app.teams[0].players[4].id)
			"result", "card", "overs", "worm", "wagon", "stands":
				var a: Dictionary = app.teams[0]
				var b: Dictionary = app.teams[1]
				var m = Rules.create_match({ "fmt": Data.make_format("T20", 0), "teams": [a, b], "venue": "river", "pitch": "Balanced", "time": "night", "toss": { "win": 0, "bat": true }, "first": 0, "title": "" })
				var cx := Ctx.new(app.teams, m)
				Sim.sim_match(cx)
				if name == "result":
					M._last = M._quick
					M.result(cx, Data.VENUES[0], null)
					for i in 60:
						app.view.step(0.03)
				else:
					M.close()
					var c: Callable = { "card": Cards.full, "overs": Cards.overs, "worm": Cards.worm, "wagon": Cards.wagon, "stands": Cards.stands }[name]
					UI.sheet(app.root, "Scorecard", c.call(cx, app.player_card) if name == "card" else c.call(cx), { "wide": true, "close": func(): pass })
		await _shot(name)
		for c in app.root.get_children():
			if c is ColorRect:
				c.queue_free()
	Store.flush()
	quit()
