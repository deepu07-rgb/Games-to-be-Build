class_name Comp
extends RefCounted
# World Cups, Champions Trophy, Test Championship and bilateral series: fixtures, tables, knockouts and awards.
static var COMPS = {
	"wct20": {
		"name": "T20 World Cup", "fmt": "T20", "teams": 10, "groups": 2,
		"desc": "Ten teams, two groups, semi-finals and a final", "award": "Player of the Tournament",
	},
	"wcodi": {
		"name": "ODI World Cup", "fmt": "ODI", "teams": 10, "groups": 1,
		"desc": "Ten teams, everyone plays everyone, top four to the semi-finals",
		"award": "Player of the Tournament",
	},
	"ct": {
		"name": "Champions Trophy", "fmt": "ODI", "teams": 8, "groups": 2,
		"desc": "The top eight sides, two groups, semi-finals and a final", "award": "Player of the Tournament",
	},
	"wtc": {
		"name": "Test Championship", "fmt": "TEST", "teams": 6, "groups": 1,
		"desc": "Six Test nations, one league, top two meet in the final", "award": "Player of the Championship",
	},
	"series": {
		"name": "Series", "fmt": "T20", "teams": 2, "groups": 0, "desc": "Two teams, one to five matches",
		"award": "Man of the Series",
	},
}

static func shuffle(a, r):
	a = Array(a).duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j = floori(r.call() * (i + 1))
		var n17 = JS.at(a, j)
		var n18 = a[i]
		a[i] = n17
		a[j] = n18
	return a

static func round_robin(ids):
	var a = Array(ids).duplicate()
	if a.size() % 2:
		a.append(null)
	var n = a.size()
	var out = []
	for k in range(n - 1):
		for i in range(ceili(n / 2.0)):
			var x = a[i]
			var y = a[n - 1 - i]
			if x and y:
				out.append({ "round": k, "a": y if k % 2 else x, "b": x if k % 2 else y })
		a.insert(1, a.pop_back())
	return out

static func create(kind, teams, _p19):
	var user = _p19.get("user")
	var fmt = _p19.get("fmt")
	var overs = JS.or_default(_p19, "overs", 0)
	var n = JS.or_default(_p19, "n", 3)
	var opp = _p19.get("opp")
	var seed_ = JS.or_default(_p19, "seed", int(Time.get_unix_time_from_system() * 1000))
	var C = JS.at(COMPS, kind)
	var r = JS.rng(seed_)
	var ranked = JS.sort(Array(teams).duplicate(), func(a, b): return a.rank - b.rank).map(func(t): return t.id)
	var f = fmt if kind == "series" else C.fmt
	var t = {
		"v": 1, "kind": kind,
		"name": str(JS.find(teams, func(x): return x.id == user).get("name"), " v ", JS.find(teams, func(x): return x.id == opp).get("name")) if kind == "series" else C.get("name"),
		"fmt": f, "overs": overs, "user": user, "seed": seed_, "fixtures": [], "groups": [], "book": {},
		"done": false, "champion": null, "award": null, "stage": "group",
	}
	var ids
	if kind == "series":
		ids = [user, opp]
	else:
		ids = ranked.slice(0, C.get("teams"))
		if not user in ids:
			ids[ids.size() - 1] = user
	t.teams = ids
	if kind == "series":
		for i in range(n):
			t.fixtures.append(fix(
				t, str(ordinal(i + 1), " ", Data.FORMATS[f].get("name")), opp if i % 2 else user, user if i % 2 else opp,
				r,
			))
	elif C.groups == 2:
		t.groups = [[], []]
		for i in ids.size():
			var id = ids[i]
			JS.at(t.groups, JS.at([0, 1, 1, 0], i % 4)).append(id)
		var g = JS.mapi(t.groups, func(G, k): return round_robin(shuffle(G, r)).map(func(x): return JS.merged([x, { "g": k }])))
		var mx = JS.maxa(JS.flat(g).map(func(x): return x.round))
		for k in range(mx + 1):
			for G in g:
				for x in G.filter(func(y): return y.round == k):
					t.fixtures.append(fix(t, str("Group ", JS.at("AB", x.g)), x.get("a"), x.b, r, x.g))
	else:
		t.groups = [ids]
		for x in round_robin(shuffle(ids, r)):
			t.fixtures.append(fix(t, "League", x.get("a"), x.b, r, 0))
	return t

static func ordinal(n):
	return str(n, JS.alt(JS.at(["th", "st", "nd", "rd"], 0 if n % 100 > 10 and n % 100 < 14 else n % 10), "th"))

static func fix(t, stage, a, b, r, g = null):
	var v = JS.at(Data.VENUES, floori(r.call() * Data.VENUES.size()))
	var time = "day" if t.fmt == "TEST" else ("night" if r.call() < 0.75 else "dusk") if t.fmt == "T20" else "dusk" if r.call() < 0.55 else "day"
	return {
		"n": t.fixtures.size() + 1, "stage": stage, "a": a, "b": b, "g": g, "venue": v.id, "pitch": v.pitch,
		"time": time, "res": null,
	}

static func next(t):
	return JS.alt(JS.find(t.fixtures, func(f): return not f.get("res")), null)

static func next_user(t):
	return JS.alt(JS.find(t.fixtures, func(f): return not f.get("res") and (f.get("a") == t.user or f.b == t.user)), null)

static func record(t, f, m, teams):
	f.res = {
		"type": m.result.get("type"),
		"win": JS.at(m.ids, m.result.get("win")) if m.result.get("win") != null else null,
		"text": Rules.result_text(m, teams), "mom": m.awards.get("mom"), "so": m.result.get("by") == "Super Over",
		"sc": m.inns.filter(func(i): return not i.get("so")).map(func(i): return { "t": JS.at(m.ids, i.get("bat")), "r": i.r, "w": i.w, "b": i.b, "d": i.dec, "ao": i.w >= 10 }),
	}
	Rules.add_stats(t.book, m)
	advance(t)
	return f.get("res")

static func table(t, g = 0):
	var rows = JS.from_entries((JS.at(t.groups, g) if JS.at(t.groups, g) else t.get("teams")).map(func(id): return [id, { "id": id, "p": 0, "w": 0, "l": 0, "d": 0, "pts": 0, "rf": 0, "bf": 0, "ra": 0, "ba": 0, "nrr": 0 }]))
	var F = Data.make_format(t.fmt, t.get("overs"))
	var q = F.get("overs") * 6
	for f in t.fixtures:
		if not f.get("res") or t.get("kind") != "series" and f.g != g:
			continue
		var A = JS.at(rows, f.get("a"))
		var B = JS.at(rows, f.b)
		if not A or not B:
			continue
		A.p += 1
		B.p += 1
		if f.get("res").get("win"):
			JS.at(rows, f.get("res").get("win")).w += 1
			JS.at(rows, f.get("res").get("win")).pts += 12 if t.fmt == "TEST" else 2
			JS.at(rows, f.b if f.get("res").get("win") == f.get("a") else f.get("a")).l += 1
		else:
			for x in [A, B]:
				x.d += 1
				x.pts += (6 if f.get("res").get("type") == "tie" else 4) if t.fmt == "TEST" else 1
		for s in f.get("res").sc:
			var o = f.b if s.get("t") == f.get("a") else f.get("a")
			var b = q if s.get("ao") and q else s.b
			JS.at(rows, s.get("t")).rf += s.r
			JS.at(rows, s.get("t")).bf += b
			JS.at(rows, o).ra += s.r
			JS.at(rows, o).ba += b
	var L = rows.values()
	for x in L:
		x.nrr = (x.rf * 6 / float(x.get("bf")) if x.get("bf") else 0) - (x.ra * 6 / float(x.get("ba")) if x.get("ba") else 0)
	return JS.sort(L, func(a, b): return JS.alt(JS.alt(b.pts - a.pts, b.w - a.w), b.nrr - a.nrr))

static func advance(t):
	if t.get("done") or next(t):
		if t.get("kind") == "series":
			return
	var r = JS.rng(t.seed + t.fixtures.size() * 77)
	if t.get("kind") == "series":
		if not next(t):
			finish(t)
		return
	if next(t):
		return
	if t.stage == "group":
		if t.get("kind") == "wtc":
			var T = table(t)
			t.stage = "final"
			t.fixtures.append(fix(t, "Final", T[0].id, T[1].id, r))
			return
		var s
		if t.groups.size() == 2:
			var A = table(t, 0)
			var B = table(t, 1)
			s = [[A[0].id, B[1].id], [B[0].id, A[1].id]]
		else:
			var T = table(t)
			s = [[T[0].id, T[3].id], [T[1].id, T[2].id]]
		t.stage = "semi"
		for i in s.size():
			var x = s[i]
			t.fixtures.append(fix(t, str("Semi-final ", i + 1), x[0], x[1], r))
	elif t.stage == "semi":
		var w = t.fixtures.slice(-2).map(func(f): return f.get("res").get("win") if f.get("res").get("win") else f.get("a"))
		t.stage = "final"
		t.fixtures.append(fix(t, "Final", w[0], w[1], r))
	else:
		finish(t)

static func finish(t = null):
	t.done = true
	if t.get("kind") == "series":
		var w = t.fixtures.filter(func(f): return f.get("res").get("win"))
		var a = w.filter(func(f): return f.get("res").get("win") == t.get("teams")[0]).size()
		var b = w.size() - a
		t.champion = t.get("teams")[0] if a > b else t.get("teams")[1] if b > a else null
		t.score = [a, b]
	else:
		var f = JS.at(t.fixtures, t.fixtures.size() - 1)
		t.champion = f.get("res").get("win") if f.get("res").get("win") else JS.find(table(t), func(x): return x.id == f.get("a") or x.id == f.b).id
	var best = null
	for it20 in JS.entries(t.book):
		var pid = it20[0]
		var s = it20[1]
		var p = s.pts
		if t.get("champion") and pid.begins_with(t.get("champion")):
			p *= 1.08
		if not best or p > best.get("p"):
			best = { "pid": pid, "p": p }
	t.award = JS.at(best, "pid") if JS.at(best, "pid") else null

static func is_knockout(f):
	return JS.rx("final", f.stage)

static func match_for(t, f, teams, toss, first):
	var A = JS.find(teams, func(x): return x.id == f.get("a"))
	var B = JS.find(teams, func(x): return x.id == f.b)
	return Rules.create_match(
		{
			"fmt": Data.make_format(t.fmt, t.get("overs")), "teams": [A, B], "venue": f.venue, "pitch": f.pitch,
			"time": f.time, "toss": toss, "first": first, "knockout": is_knockout(f),
			"title": f.stage if t.get("kind") == "series" else str(t.get("name"), " · ", f.stage),
		},
	)

static func sim_fixture(t, f, teams, rand = randf):
	var w = 0 if rand.call() < 0.5 else 1
	var m = match_for(t, f, teams, { "win": w }, 0 if rand.call() < 0.5 else 1)
	Sim.sim_match(Ctx.new(teams, m, rand))
	return record(t, f, m, teams)

# play every other fixture that comes before the user's next one. returns those results
static func catch_up(t, teams, rand):
	var out = []
	for g in range(200):
		if t.get("done"):
			break
		var f = next(t)
		if not f or f.get("a") == t.user or f.b == t.user:
			break
		sim_fixture(t, f, teams, rand)
		out.append(f)
	return out

static func leaders(t, key, n = 5):
	var v = JS.at({
		"runs": func(s): return s.r, "wkts": func(s): return s.w * 1000 - s.wr / 10.0,
		"sixes": func(s): return s.get("s"), "pts": func(s): return s.pts,
	}, key)
	return JS.sort(JS.entries(t.book).map(func(_p21):
		var pid = _p21[0]
		var s = _p21[1]
		return { "pid": pid, "s": s, "v": v.call(s) }).filter(func(x): return x.v > 0), func(a, b): return b.v - a.v).slice(0, n)

static func series_score(t):
	return t.get("teams").map(func(id): return t.fixtures.filter(func(f): return JS.at(f.get("res"), "win") == id).size())

