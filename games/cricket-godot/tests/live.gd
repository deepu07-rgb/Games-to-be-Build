extends SceneTree
## Balance check: plays matches ball by ball through the live engine and prints scoring rates.
## godot --headless --path . -s tests/live.gd -- T20 4 1

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var fmt := args[0] if args.size() > 0 else "T20"
	var games := int(args[1]) if args.size() > 1 else 4
	var r := JS.rng(int(args[2]) if args.size() > 2 else 1)
	var teams: Array = Data.build_teams()
	var a := { "b": 0, "r": 0, "w": 0, "f": 0, "s": 0, "wd": 0, "inn": 0, "how": {}, "drop": 0 }
	var t0 := Time.get_ticks_msec()
	var worst := 0
	for g in games:
		var i := floori(r.call() * 10)
		var j := i
		while j == i:
			j = floori(r.call() * 10)
		var v = Data.VENUES[floori(r.call() * 7)]
		var m = Rules.create_match({ "fmt": Data.make_format(fmt, 0), "teams": [teams[i], teams[j]], "venue": v.id, "pitch": v.pitch, "toss": { "win": 0 }, "first": 0 })
		var cx := Ctx.new(teams, m, r)
		for guard in 4000:
			if m.status == "done" or (fmt == "TEST" and m.inns.size() > 2):
				break
			if m.pending:
				Rules.proceed(m, { "enforce": false, "order": Sim.lineup_so(cx, m.pending.bat) if m.pending.t.begins_with("so") else null })
				continue
			var I = Rules.innings(m)
			if not I.bowler:
				if Sim.should_declare(cx):
					Rules.declare(m)
					continue
				Rules.set_bowler(m, m.xi[I.bowl][10] if I.so else Sim.pick_bowler(cx))
			var h = Tactics.hs(cx.P[I.st])
			var fl = Tactics.auto_field(cx)
			var u := Time.get_ticks_usec()
			var p = Play.play_out(cx, { "field": Tactics.field_for(fl.L, h, v.size), "R": v.size })
			worst = maxi(worst, Time.get_ticks_usec() - u)
			for x in p.ev:
				if x.t == "drop":
					a.drop += 1
			var e = p.res
			var r0 = I.r
			var w0 = I.w
			Rules.apply_ball(m, e)
			a.b += 1 if e.kind == "ok" else 0
			a.r += I.r - r0
			a.f += 1 if e.get("four") else 0
			a.s += 1 if e.get("six") else 0
			a.wd += 1 if e.kind == "wide" else 0
			if I.w > w0:
				a.w += 1
				a.how[e.wkt.how] = a.how.get(e.wkt.how, 0) + 1
		a.inn += m.inns.size()
		print(" v ".join(PackedStringArray(m.ids)), "  ", ", ".join(PackedStringArray(m.inns.map(func(x): return "%d/%d (%s)" % [x.r, x.w, Rules.overs_str(x.b)]))), "  ", Rules.result_text(m, teams))
	print("%s  run rate %.2f  balls per wicket %.1f  fours %.1f%%  sixes %.1f%%  wides %.1f%%  drops %d" % [fmt, a.r * 6.0 / a.b, a.b / float(maxi(1, a.w)), 100.0 * a.f / a.b, 100.0 * a.s / a.b, 100.0 * a.wd / a.b, a.drop])
	print(a.how, "  %.1f ms per ball, worst %.1f ms" % [(Time.get_ticks_msec() - t0) / float(a.b), worst / 1000.0])
	quit()
