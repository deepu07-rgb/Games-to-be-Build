class_name App
extends Node
## The whole game: owns the 3D view, sound, settings and teams, and moves between menus and matches.

var view := MatchView.new()
var sound := Sound.new()
var layer := CanvasLayer.new()
var root := Control.new()
var cfg: Dictionary
var teams: Array
var fav := "IND"
var tour = null
var flow: MatchFlow = null
var menus: Menus
var _auto := -1
var _cover: Control = null

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	cfg = Store.DEFAULTS.duplicate()
	cfg.merge(Store.fetch("settings", {}), true)
	teams = Store.fetch("teams", [])
	for t in teams: # saves made before this was fixed had right-arm leg-spinners bowling left-handed
		for p in t.players:
			if p.bowl == "LB":
				p.throwArm = "R"
	Data.fresh_looks(teams)
	if teams.is_empty():
		teams = Data.build_teams()
	fav = Store.fetch("fav", "IND")
	tour = Store.fetch("tour")
	add_child(sound)
	view.quality = _want()
	add_child(view)
	add_child(layer)
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UI.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_window().theme = UI.theme() # for the lists that drop down from a button
	UI.click = sound.ui
	menus = Menus.new(self)
	apply_settings()
	menus.home()
	wait_for_ground("Opening the gates")

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if flow:
		flow.frame(dt)
	else:
		view.step(dt)
	sound.excite(view.stadium.cheer)
	if _cover == null and not get_meta("steady", false):
		view.governor(delta * 1000.0)
	if view.too_slow:
		view.too_slow = false
		if cfg.quality == "auto" and view.quality > 0 and not (flow and flow.play and flow.play.phase in ["flight", "live"]):
			_auto = view.quality - 1
			apply_settings()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			quit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			if flow:
				flow.pause()
			if what == NOTIFICATION_APPLICATION_PAUSED:
				Store.flush()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if flow:
				flow.pause()
			elif menus:
				menus.go_back()

func quit() -> void:
	Store.flush()
	get_tree().quit()

# ------------------------------------------------------------ settings
func _want() -> int:
	if cfg.quality != "auto":
		return { "low": 0, "medium": 1, "high": 2 }[cfg.quality]
	if _auto < 0: # a first guess, corrected later if the game does not keep up
		var strong := OS.get_processor_count() >= 8
		if OS.has_feature("mobile"):
			_auto = 1 if strong else 0
		else:
			_auto = 2 if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU or OS.has_feature("macos") else 1
	return _auto

func save_settings() -> void:
	Store.put("settings", cfg)
	apply_settings()

func apply_settings() -> void:
	sound.voice = cfg.voice
	sound.levels(cfg.sfx / 100.0, cfg.crowd / 100.0, cfg.sound)
	if view.quality != _want():
		view.set_quality(_want())
		view.refresh()

func save_teams() -> void:
	Store.put("teams", teams)

func save_tour() -> void:
	Store.put("tour", tour)

func team(id) -> Dictionary:
	return JS.find(teams, func(t): return t.id == id)

func team_of(pid) -> Dictionary:
	return JS.nz(JS.find(teams, func(t): return t.players.any(func(p): return p.id == pid)), teams[0])

func player(pid) -> Dictionary:
	return JS.nz(JS.find(team_of(pid).players, func(p): return p.id == pid), { "id": pid, "name": "?", "num": 0 })

# ------------------------------------------------------------ the ground's big pictures load in the background
func wait_for_ground(msg: String) -> void:
	await get_tree().process_frame
	if not view.stadium.loading():
		return
	if _cover:
		_cover.queue_free()
	var c := ColorRect.new()
	c.color = UI.GREEN
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := UI.label(msg + "…", 34, Color.WHITE, UI.title_font())
	c.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(c)
	_cover = c
	var steady: bool = get_meta("steady", false)
	get_tree().root.disable_3d = true # nothing to see yet, so leave the time to the loading
	var t0 := Time.get_ticks_msec()
	while view.stadium.loading() and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	if not steady:
		get_tree().root.disable_3d = false
	for i in 2:
		await get_tree().process_frame
	if _cover == c:
		_cover = null
	c.queue_free()

# ------------------------------------------------------------ matches
func start_match(m: Dictionary, o: Dictionary) -> void:
	menus.close()
	flow = MatchFlow.new(self, m, o)
	add_child(flow)
	flow.start()

func resume_match(sv: Dictionary) -> void:
	var t = tour if sv.tour else null
	start_match(sv.m, { "user": sv.user, "tour": t, "fix": JS.find(t.fixtures, func(f): return f.n == sv.fix) if t else null, "fset": sv.fset, "plan": sv.plan, "resumed": true })

func leave_match() -> void:
	flow.leave()
	flow = null
	menus.home()

func player_card(pid) -> void:
	var w := [null]
	w[0] = UI.sheet(root, player(pid).name, Cards.player(player(pid), team_of(pid)), { "close": func(): w[0].queue_free() })

func match_over(f: MatchFlow) -> void:
	var m := f.m
	if f.tour:
		Comp.record(f.tour, f.fix, m, teams)
		Comp.catch_up(f.tour, teams, randf)
		save_tour()
	Store.flush()
	f.leave()
	flow = null
	sound.big()
	menus.result(f.cx, f.V, f.tour)
