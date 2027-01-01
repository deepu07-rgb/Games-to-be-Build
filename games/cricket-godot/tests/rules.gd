extends SceneTree
## Laws and scoring tests. godot --headless --path . -s tests/rules.gd

const DOT := { "kind": "ok" }
const ONE := { "kind": "ok", "bat": 1, "ran": 1 }
const FOUR := { "kind": "ok", "bat": 4, "four": true }
const SIX := { "kind": "ok", "bat": 6, "six": true }
const OUT := { "kind": "ok", "wkt": { "how": "bowled" } }
var teams: Array
var passed := 0
var failed := 0
var label := ""

func eq(a, b, note := "") -> void:
	if a == b:
		passed += 1
	else:
		failed += 1
		print("FAIL  %s: got %s, wanted %s %s" % [label, a, b, note])

func mk(f := "T20", overs := 0) -> Dictionary:
	return Rules.create_match({ "fmt": Data.make_format(f, overs), "teams": [teams[0], teams[2]], "venue": "river", "pitch": "Flat", "first": 0 })

func bw(m) -> Array:
	return m.xi[Rules.innings(m).bowl]

func go(m, ev: Dictionary, k := 1) -> Array:
	var e := []
	for i in k:
		if not Rules.innings(m).bowler:
			Rules.set_bowler(m, Rules.legal_bowlers(m)[-1])
		e = Rules.apply_ball(m, ev.duplicate(true))
	return e

func has(e: Array, t: String) -> bool:
	return e.any(func(x): return x.t == t)

func _init() -> void:
	teams = Data.build_teams()
	label = "teams"
	eq(teams.size(), 10)
	var names := {}
	for t in teams:
		eq(t.players.size(), 15)
		eq(t.xi.size(), 11)
		var xi = t.xi.map(func(i): return JS.find(t.players, func(p): return p.id == i))
		eq(xi.filter(func(p): return p.cap).size(), 1, t.name)
		eq(xi.any(func(p): return p.role == "WK"), true, t.name)
		eq(xi.filter(func(p): return p.bowl != "-").size() >= 5, true, t.name)
		for p in t.players:
			eq(names.has(p.name), false, p.name)
			names[p.name] = 1
			for s in p.skills:
				eq(Data.SKILLS.has(s), true, s)
	label = "strike"
	var m := mk()
	var I = Rules.innings(m)
	var b = I.ns
	go(m, ONE)
	eq(I.st, b)
	go(m, DOT, 4)
	go(m, ONE)
	eq(I.st, b, "a single off the last ball keeps strike")
	label = "extras"
	m = mk()
	I = Rules.innings(m)
	go(m, { "kind": "wide", "byes": 4 })
	eq([I.r, I.b, I.bats[I.st].b, I.bowls[I.bowler].r, I.x.w], [5, 0, 0, 5, 5])
	m = mk()
	I = Rules.innings(m)
	go(m, { "kind": "ok", "byes": 4 })
	go(m, { "kind": "ok", "lb": 1, "ran": 1 })
	eq([I.r, I.bowls[I.bowler].r], [5, 0])
	label = "free hit"
	m = mk()
	I = Rules.innings(m)
	go(m, { "kind": "nb", "bat": 4, "four": true })
	eq([I.r, I.b, I.bats[I.st].b, bool(I.fh)], [5, 0, 1, true])
	go(m, { "kind": "wide" })
	eq(bool(I.fh), true)
	go(m, OUT)
	eq([I.w, bool(I.fh)], [0, false])
	go(m, OUT)
	eq(I.w, 1)
	m = mk("TEST")
	go(m, { "kind": "nb", "wkt": { "how": "caught" } })
	eq([Rules.innings(m).w, true if Rules.innings(m).fh else false], [0, false])
	label = "new batter"
	m = mk()
	I = Rules.innings(m)
	go(m, { "kind": "ok", "wkt": { "how": "caught", "by": bw(m)[3] } })
	eq([I.st, m.catches[bw(m)[3]]], [m.xi[0][2], 1])
	m = mk()
	I = Rules.innings(m)
	var a = I.st
	b = I.ns
	go(m, { "kind": "ok", "bat": 1, "ran": 1, "wkt": { "how": "run out", "who": a, "end": "bw", "by": bw(m)[1] } })
	eq([I.r, I.ns, I.st], [1, m.xi[0][2], b])
	label = "bowling limits"
	m = mk()
	I = Rules.innings(m)
	var x := bw(m)
	Rules.set_bowler(m, x[9])
	go(m, DOT, 6)
	eq(Rules.can_bowl(m, x[9]), false)
	for i in 7:
		Rules.set_bowler(m, x[9 if i % 2 else 8])
		go(m, DOT, 6)
	I.last = null
	eq(Rules.can_bowl(m, x[8]), false)
	label = "bowling feats"
	m = mk("ODI")
	eq(has(go(m, DOT, 6), "maiden"), true)
	Rules.set_bowler(m, bw(m)[7])
	go(m, OUT, 2)
	eq(has(go(m, OUT), "hattrick"), true)
	go(m, OUT)
	eq(has(go(m, OUT), "five"), true)
	label = "milestones"
	m = mk("TEST")
	var seen := []
	var st = Rules.innings(m).st
	for i in 110:
		I = Rules.innings(m)
		if not I.bowler:
			Rules.set_bowler(m, Rules.legal_bowlers(m)[0])
		for e in Rules.apply_ball(m, (FOUR if I.st == st else DOT).duplicate()):
			if e.t == "bat" and (e.n % 100 == 0 or e.n == 50):
				seen.append(e.n)
		if I.st != st:
			var k = I.st
			I.st = I.ns
			I.ns = k
	eq(seen, [50, 100, 200, 300, 400])
	label = "results"
	m = mk("T20", 1)
	go(m, ONE, 6)
	eq(m.pending.t, "next")
	Rules.proceed(m)
	eq(Rules.innings(m).target, 7)
	go(m, FOUR)
	eq(has(go(m, FOUR), "match"), true)
	eq(Rules.result_text(m, teams), "Australia won by 10 wickets")
	eq(m.awards.mom != null, true)
	m = mk("T20", 1)
	go(m, FOUR, 6)
	Rules.proceed(m)
	go(m, ONE, 6)
	eq(Rules.result_text(m, teams), "India won by 18 runs")
	label = "super over"
	m = mk("T20", 1)
	go(m, ONE, 6)
	Rules.proceed(m)
	go(m, ONE, 6)
	eq([m.pending.t, m.pending.bat], ["so1", 1])
	Rules.proceed(m)
	go(m, ONE, 6)
	Rules.proceed(m)
	eq(Rules.innings(m).target, 7)
	go(m, ONE, 6)
	eq(m.pending.t, "so1")
	Rules.proceed(m)
	go(m, OUT, 2)
	eq(Rules.innings(m).end, "all out")
	Rules.proceed(m)
	go(m, ONE)
	eq([m.status, "Super Over" in Rules.result_text(m, teams)], ["done", true])
	label = "Test"
	m = mk("TEST")
	go(m, SIX, 60)
	Rules.declare(m)
	Rules.proceed(m)
	go(m, OUT, 10)
	eq([m.pending.t, m.pending.lead], ["followOn", 360])
	Rules.proceed(m, { "enforce": true })
	eq([Rules.innings(m).bat, bool(Rules.innings(m).fo)], [1, true])
	go(m, OUT, 10)
	eq(Rules.result_text(m, teams), "India won by an innings and 360 runs")
	m = mk("TEST")
	go(m, SIX, 60)
	Rules.declare(m)
	Rules.proceed(m)
	go(m, OUT, 10)
	Rules.proceed(m, { "enforce": false })
	eq(Rules.innings(m).bat, 0)
	go(m, SIX, 5)
	Rules.declare(m)
	Rules.proceed(m)
	eq(Rules.innings(m).target, 391)
	go(m, OUT, 10)
	eq(Rules.result_text(m, teams), "India won by 390 runs")
	m = mk("TEST", 10)
	var lunches := 0
	for k in 400:
		if m.status != "live":
			break
		lunches += 1 if has(go(m, DOT), "lunch") else 0
	eq([m.result.type, m.totalBalls, lunches], ["draw", 300, 5])
	label = "powerplay"
	m = mk("ODI")
	eq(Rules.restriction(m).out, 2)
	Rules.innings(m).b = 60
	eq(Rules.restriction(m).out, 4)
	Rules.innings(m).b = 245
	eq(Rules.restriction(m).out, 5)
	var f = Data.make_format("T20", 5)
	eq([f.per, f.pp[0]], [1, [1, 2, 2]])
	label = "simulation"
	for q in [["T20", 40, 145, 195], ["ODI", 16, 225, 310], ["TEST", 8, 220, 380]]:
		var runs := 0
		var inns := 0
		for k in q[1]:
			var t1 = teams[k % 10]
			var t2 = teams[(k * 3 + 1 + (1 if k % 10 == (k * 3 + 1) % 10 else 0)) % 10]
			m = Rules.create_match({ "fmt": Data.make_format(q[0], 0), "teams": [t1, t2], "venue": "river", "pitch": ["Flat", "Balanced", "Green", "Dry"][k % 4], "first": k % 2 })
			Sim.sim_match(Ctx.new(teams, m, JS.rng(k + 7)))
			eq(m.status, "done")
			for i in m.inns.size():
				var n = m.inns[i]
				if n.so or (q[0] != "TEST" and i > 0):
					continue
				var tot = n.x.w + n.x.nb + n.x.b + n.x.lb + n.x.p
				for y in n.bats.values():
					tot += y.r
				eq(n.r, tot, "innings adds up")
				runs += n.r
				inns += 1
		var avg := runs / float(inns)
		print("  %s simulated average %.0f" % [q[0], avg])
		eq(avg > q[2] and avg < q[3], true, "%s average %.0f" % [q[0], avg])
	label = "tournaments"
	for kind in Comp.COMPS:
		var t = Comp.create(kind, teams, { "user": "IND", "fmt": "T20", "n": 3, "opp": "AUS", "seed": 5 })
		for g in 80:
			if t.done:
				break
			var fx = Comp.next(t)
			if kind == "wtc" or kind == "wcodi" or kind == "ct": # shorten the long formats
				t.overs = 5 if kind != "wtc" else 10
			Comp.sim_fixture(t, fx, teams, JS.rng(g + 3))
		eq([t.done, t.champion != null or kind == "series", t.award != null], [true, true, true], kind)
		print("  %s: %d fixtures, winner %s" % [kind, t.fixtures.size(), t.champion])
	print("%d checks passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
