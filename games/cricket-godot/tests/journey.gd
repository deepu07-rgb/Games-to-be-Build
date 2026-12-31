extends SceneTree
## Clicks through the real menus and dialogs like a person would.
## godot --headless --fixed-fps 60 --path . -s tests/journey.gd -- resume|test|follow|super|field|touch|editor|tour:wct20|tour:ct|tour:series ...

var app: App
var fails := 0
var log_ := []

func _init() -> void:
	_go.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n := 1) -> void:
	for i in n:
		await process_frame

func buttons() -> Array:
	return root.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion())

func words(b: Node) -> String:
	var t: String = b.text if b is Button else ""
	for l in b.find_children("*", "Label", true, false):
		t += " " + l.text
	return t.strip_edges()

func find(text: String):
	var L := buttons().filter(func(b): return words(b).begins_with(text))
	return L[-1] if L else null

## Waits for a button and presses it.
func click(text: String, wait := 1200) -> bool:
	for i in wait:
		var b = find(text)
		if b:
			b.pressed.emit()
			await frames(3)
			return true
		await process_frame
	check(false, "button '%s' never came. On screen: %s" % [text, buttons().map(words)])
	return false

func ready_() -> void:
	while app.view.stadium.loading() or app._cover:
		await process_frame

## Answers whatever dialog is open with its main button, until the condition holds.
func until(cond: Callable, limit := 20000) -> bool:
	for i in limit:
		if cond.call():
			return true
		if app.flow and app.flow._dlg and i % 10 == 0:
			var L := app.flow._dlg.find_children("*", "Button", true, false).filter(func(b): return b.theme_type_variation == "MainButton")
			if L:
				L[0].pressed.emit()
		await process_frame
	return false

func playing() -> bool:
	return app.flow != null and app.flow.play != null and app.flow.play.phase == "ready" and not app.flow.busy and app.flow._dlg == null

func match_(fmt: String, overs: int, first := 0) -> Dictionary:
	return Rules.create_match({ "fmt": Data.make_format(fmt, overs), "teams": [app.teams[0], app.teams[2]], "venue": "river", "pitch": "Balanced", "time": "day", "toss": { "win": 0, "bat": true }, "first": first, "title": "" })

func skip_to(what: String) -> void:
	await until(playing)
	app.flow.skip_menu()
	await frames(2)
	await click(what)

func finish_match(tour := false) -> void:
	for i in 30:
		if app.flow == null:
			break
		if not await until(func(): return app.flow == null or playing(), 6000):
			break
		if app.flow == null:
			break
		app.flow.skip_menu()
		await frames(2)
		if find("To the end of the match"):
			await click("To the end of the match")
	check(app.flow == null, "match reached its result")
	if app.flow:
		_where()

func _where() -> void:
	var f := app.flow
	print("at: play ", f.play.phase if f.play else "none", " busy ", f.busy, " sim ", f._sim, " pending ", f.m.pending, " paused ", f.paused, " dialog ", f._dlg != null, " waits ", f._waits.size(), " rep ", app.view.rep != null, " scene ", app.view.scenes.active(), " inns ", f.m.inns.map(func(I): return [I.r, I.w, I.b, I.end, I.dec]), " day ", f.m.day, buttons().map(words))

func _go() -> void:
	Store.dir = "%s/journey_%d_" % [OS.get_cache_dir(), OS.get_process_id()]
	Store.put("settings", { "quality": "low", "sound": true, "control": "both", "replays": true, "pace": "quick" })
	app = App.new()
	root.add_child(app)
	await ready_()
	for a in OS.get_cmdline_user_args():
		print("== ", a)
		seed(7)
		if a.begins_with("tour:"):
			await _tour(a.substr(5))
		else:
			await call("_" + a)
	print("journey: %d failed" % fails)
	await frames(30)
	Store.flush()
	quit(1 if fails else 0)

func _resume() -> void:
	await click("Play a match")
	await click("Pick your eleven")
	await click("Go to the toss")
	await click("Heads")
	for i in 900:
		if find("Bat first") or find("Take the field"):
			break
		await process_frame
	await click("Bat first" if find("Bat first") else "Take the field")
	await ready_()
	check(await until(playing), "match from the menus starts")
	await skip_to("This over")
	await until(playing)
	await skip_to("To the next wicket")
	await until(playing)
	var m = app.flow.m
	var was := [m.inns[0].r, m.inns[0].w, m.inns[0].b, m.cur]
	app.flow.pause()
	await frames(2)
	await click("Save and leave")
	check(app.flow == null, "left the match")
	Store.flush()
	Store._mem.clear() if "_mem" in Store else null
	await click("Continue match")
	await ready_()
	await until(playing)
	m = app.flow.m
	check([m.inns[0].r, m.inns[0].w, m.inns[0].b, m.cur] == was, "resumed at the same score %s" % [was])
	await finish_match()
	check(Store.fetch("match") == null, "finished match is not offered again")
	await click("Scorecard")
	await click("Close") if find("Close") else await click("Done") if find("Done") else null
	await click("Continue")
	check(find("Play a match") != null and find("Continue match") == null, "back at the first screen")

func _test() -> void:
	app.start_match(match_("TEST", 15), { "user": [true, false] })
	await ready_()
	await skip_to("To the end of the day")
	await until(playing)
	check(app.flow.m.day >= 2 or app.flow.m.cur > 0, "a day has gone, day %d" % app.flow.m.day)
	await finish_match()

func _declare() -> void:
	app.start_match(match_("TEST", 15), { "user": [true, false] })
	await ready_()
	await skip_to("To the next wicket")
	await until(playing)
	var m = app.flow.m
	app.flow.pause()
	await frames(2)
	await click("Declare the innings")
	var done := await until(func(): return m.cur == 1 and playing(), 3000)
	check(done and m.inns[0].dec, "declared at %d/%d, other side batting" % [m.inns[0].r, m.inns[0].w])
	if not done:
		_where()

func _follow() -> void:
	for s in 400:
		var m := match_("TEST", 30, 0)
		var cx := Ctx.new(app.teams, m)
		var n := 0
		while m.status != "done" and not (m.pending and m.pending.t == "followOn") and m.inns.size() < 3 and n < 9000:
			Sim.step(cx)
			n += 1
			if m.pending and m.pending.t == "followOn":
				break
		if m.pending and m.pending.t == "followOn" and m.pending.by == 0:
			app.start_match(m, { "user": [true, false] })
			await ready_()
			check(await click("Enforce follow-on"), "asked about the follow-on")
			await until(playing)
			check(app.flow.m.inns.size() == 3 and app.flow.m.inns[2].bat == app.flow.m.inns[1].bat, "same side bats again")
			await finish_match()
			return
		if s % 5 == 0:
			await process_frame
	check(false, "no follow-on came up")

func _super() -> void:
	for s in 3000:
		var m := match_("T20", 1, 0)
		var cx := Ctx.new(app.teams, m)
		while m.status != "done" and not (m.pending and m.pending.t == "so1"):
			Sim.step(cx)
			if m.pending and m.pending.t == "so1":
				break
		if m.pending:
			app.start_match(m, { "user": [true, false] })
			await ready_()
			check(await until(func(): return app.flow and Rules.innings(app.flow.m).so and playing()), "super over under way")
			await finish_match()
			check(m.result != null and m.inns.size() >= 4, Rules.result_text(m, app.teams))
			return
		if s % 50 == 0:
			await process_frame
	check(false, "no tie came up")

func _field() -> void:
	app.start_match(match_("T20", 5, 1), { "user": [true, false] })
	await ready_()
	await until(playing)
	var f := app.flow
	check(f.uw, "user is bowling")
	f.field_editor()
	await frames(3)
	var map: FieldMap = f._dlg.find_children("*", "FieldMap", true, false)[0]
	var i: int = 5
	map.edit[i].x += 4.0
	map.edit[i].z += 3.0
	map.moved.emit()
	var want := Vector2(map.edit[i].x, map.edit[i].z)
	await click("Use this field")
	await frames(5)
	var got = f.play.fieldPos.map(func(q): return Vector2(q.x, q.z).distance_to(want))
	check(got.min() < 0.1, "moved fielder stands where they were put")
	f.field_editor()
	await frames(3)
	f._dlg.find_children("*", "LineEdit", true, false)[0].text = "Mine"
	await click("Save")
	await frames(5)
	check(Store.fetch("fields", {}).has("Mine"), "field saved by name")
	await finish_match()

func _tap(at: Vector2, down := true, id := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.position = root.get_final_transform() * at
	e.pressed = down
	e.index = id
	Input.parse_input_event(e)

func _touch() -> void:
	app.start_match(match_("T20", 5, 0), { "user": [true, false] })
	await ready_()
	await until(playing)
	var f := app.flow
	for i in 2000:
		if f.play and f.play.phase == "flight" and f.play.ft > 0.3:
			break
		await process_frame
	var b: Control = f.hud.find_children("*", "Control", true, false).filter(func(c): return c is Tap and c.is_visible_in_tree())[-1]
	_tap(b.get_global_rect().get_center())
	await frames(3)
	check(f.play.sw != null, "a finger on the last button plays a shot")
	_tap(b.get_global_rect().get_center(), false)
	await until(playing)
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.physical_keycode = KEY_ESCAPE
	e.pressed = true
	Input.parse_input_event(e)
	await frames(4)
	check(find("Back to the match") != null, "Escape pauses")
	await click("Back to the match")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(4)
	check(find("Save and leave") != null, "Android back pauses")
	await click("Save and leave")

func _editor() -> void:
	var p: Dictionary = app.teams[0].players[0]
	var old: String = p.name
	app.menus.edit(app.teams[0], p)
	await frames(4)
	var L := root.find_children("*", "LineEdit", true, false).filter(func(l): return l.is_visible_in_tree() and l.text == old)
	check(L.size() == 1, "name box shows " + old)
	if L:
		L[0].text = "Test Player"
		L[0].text_changed.emit("Test Player")
		L[0].text_submitted.emit("Test Player")
		L[0].focus_exited.emit()
	await frames(3)
	print("buttons: ", buttons().map(words).slice(-4))
	await click("Save") if find("Save") else await click("Done")
	await frames(3)
	Store.flush()
	check(app.player(p.id).name == "Test Player", "name changed")
	check(Store.fetch("teams", [])[0].players.any(func(q): return q.name == "Test Player"), "and saved")

func _tour(kind: String) -> void:
	app.menus.tours()
	await frames(2)
	await click(Comp.COMPS[kind].name)
	await click("Start")
	var played := 0
	for n in 40:
		while app.menus.working:
			await process_frame
		for i in 6000:
			if find("Play match") or find("Play out the rest") or find("New tournament"):
				break
			await process_frame
		if find("New tournament"):
			break
		if find("Play out the rest"):
			await click("Play out the rest")
			for i in 6000:
				if find("New tournament"):
					break
				await process_frame
			break
		if played >= 2 and kind != "series":
			await click("Skip this match")
			continue
		await click("Play match")
		await click("Go to the toss")
		await click("Tails")
		for i in 900:
			if find("Bat first") or find("Take the field"):
				break
			await process_frame
		await click("Bowl first" if find("Bowl first") else "Take the field")
		await ready_()
		await finish_match(true)
		played += 1
		if find("Presentation"):
			await click("Presentation")
			await frames(30)
			print("presentation: ", buttons().map(words))
		await click("Continue")
	check(app.tour.done, "%s finished after %d played: %s won, award %s" % [app.tour.name, played, app.tour.champion, app.player(app.tour.award).name if app.tour.award else "none"])
	if find("Watch the presentation"):
		await click("Watch the presentation")
		await frames(60)
		await click("Continue")
	check(app.tour.fixtures.all(func(f): return f.res != null), "every fixture has a result")
	app.menus.home()
