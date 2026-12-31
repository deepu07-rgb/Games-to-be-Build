class_name Rules
extends RefCounted
# Cricket laws and scoring for all formats. No rendering, no randomness: feed it one delivery at a time.
static func other(i):
	return 1 - i

static func new_bat(pid, pos):
	return { "pid": pid, "pos": pos, "r": 0, "b": 0, "f": 0, "s": 0, "out": null, "in": true, "at": 0 }

static func new_bowl(pid):
	return { "pid": pid, "b": 0, "r": 0, "w": 0, "m": 0, "wd": 0, "nb": 0, "over": 0, "dots": 0, "spell": 0 }

static func create_match(_p2):
	var fmt = _p2.get("fmt")
	var teams = _p2.get("teams")
	var venue = _p2.get("venue")
	var pitch = _p2.get("pitch")
	var time = JS.or_default(_p2, "time", "day")
	var toss = _p2.get("toss")
	var first = _p2.get("first")
	var title = JS.or_default(_p2, "title", "")
	var knockout = JS.or_default(_p2, "knockout", false)
	# teams: two team objects with xi in batting order. first: index of the side batting first
	var m = {
		"fmt": fmt, "venue": venue, "pitch": pitch, "time": time, "title": title, "knockout": knockout,
		"toss": toss, "ids": teams.map(func(t): return t.id),
		"xi": teams.map(func(t): return Array(t.xi).duplicate()), "inns": [], "cur": -1, "status": "live",
		"result": null, "day": 1, "dayBalls": 0, "totalBalls": 0, "reviews": [fmt.reviews, fmt.reviews],
		"first": first, "pending": null, "so": 0, "log": [], "catches": {}, "runouts": {}, "stumpings": {},
		"hat": {}, "ms": [],
	}
	start_innings(m, first)
	return m

static func start_innings(m, bat, o = {}):
	var xi = JS.at(m.xi, bat)
	var I = {
		"n": m.inns.size() + 1, "bat": bat, "bowl": other(bat), "r": 0, "w": 0, "b": 0,
		"x": { "w": 0, "nb": 0, "b": 0, "lb": 0, "p": 0 }, "bats": {}, "bowls": {}, "order": [], "next": 2,
		"st": null, "ns": null, "bowler": null, "last": null, "over": [], "overs": [], "fh": false, "bn": 0,
		"fow": [], "ps": { "r": 0, "b": 0, "w": 1 }, "pss": [], "target": null,
		"maxB": JS.nz(o.get("maxB"), m.fmt.get("overs") * 6 if m.fmt.get("overs") else 0),
		"maxW": JS.nz(o.get("maxW"), 10), "so": true if o.get("so") else false,
		"fo": true if o.get("fo") else false, "dec": false, "end": null, "ballAge": 0, "wagon": [], "man": [],
		"reviews": 0,
	}
	if m.fmt.id != "TEST":
		m.reviews = [m.fmt.reviews, m.fmt.reviews]
	else:
		m.reviews = [m.fmt.reviews, m.fmt.reviews]
	m.inns.append(I)
	m.cur = m.inns.size() - 1
	var ord_ = o.get("order") if o.get("order") else xi
	I.lineup = Array(ord_).duplicate()
	for it3 in [["st", ord_[0]], ["ns", ord_[1]]]:
		var k = it3[0]
		var p = it3[1]
		I[k] = p
		I.bats[p] = new_bat(p, I.get("order").size() + 1)
		I.get("order").append(p)
	I.target = target(m)
	return I

static func innings(m):
	return JS.at(m.inns, m.cur)

static func total(m, side, upto = m.inns.size()):
	return m.inns.slice(0, upto).filter(func(i): return i.get("bat") == side and not i.get("so")).reduce(func(a, i): return a + i.r, 0)

static func target(m):
	# runs needed to win in the current innings, or null when setting a total
	var I = innings(m)
	var n = m.inns.filter(func(i): return not i.get("so")).size()
	if I.get("so"):
		var so = m.inns.filter(func(i): return i.get("so"))
		return JS.at(so, so.size() - 2).r + 1 if so.size() % 2 == 0 else null
	if m.fmt.inns == 2:
		return m.inns[0].r + 1 if n == 2 else null
	if n < 4:
		return null
	return total(m, I.bowl) - total(m, I.get("bat"), m.inns.size() - 1) + 1

static func lead(m):
	var I = innings(m)
	return total(m, I.get("bat")) - total(m, I.bowl)

static func overs_str(b):
	return str(floori(b / 6.0), str(".", b % 6) if b % 6 else "")

static func rr(r, b):
	return r * 6 / float(b) if b else 0

static func need(I):
	return { "r": max(0, I.get("target") - I.r), "b": I.get("maxB") - I.b if I.get("maxB") else null } if I.get("target") else null

static func cur_over(I):
	return floori(I.b / 6.0) + 1

static func restriction(m):
	var I = innings(m)
	if not m.fmt.pp.size():
		return { "out": 9, "name": "" }
	if I.get("so"):
		return { "out": 2, "name": "Super Over" }
	var o = cur_over(I)
	for i in range(m.fmt.pp.size()):
		var p = m.fmt.pp[i]
		if o >= p[0] and o <= p[1]:
			return { "out": p[2], "name": "Powerplay" if i == 0 else str("Powerplay ", i + 1) if m.fmt.pp.size() > 2 else "" }
	return { "out": 5, "name": "" }

static func can_bowl(m, pid):
	var I = innings(m)
	if pid == I.last:
		return false
	var w = JS.at(I.bowls, pid)
	if I.get("so"):
		return true
	if m.fmt.get("per") and w and w.b >= m.fmt.get("per") * 6:
		return false
	return true

static func legal_bowlers(m):
	return JS.at(m.xi, innings(m).bowl).filter(func(p): return can_bowl(m, p))

static func set_bowler(m, pid):
	var I = innings(m)
	if not can_bowl(m, pid):
		push_error("bowler not allowed")
		return null
	I.bowler = pid
	if not JS.at(I.bowls, pid):
		I.bowls[pid] = new_bowl(pid)
	var w = I.bowls[pid]
	w.over = 0
	w.spell += 1
	return w

static func new_ball_due(m):
	var I = innings(m)
	return m.fmt.id == "TEST" and I.ballAge >= m.fmt.newBall * 6

static func take_new_ball(m):
	innings(m).ballAge = 0

static var BOWLER_W = ["bowled", "caught", "lbw", "stumped", "hit wicket"]
# ev: { kind: 'ok'|'wide'|'nb', bat, four, six, ran, byes, lb, wkt: { how, who, by, end: 'st'|'bw' }, m: {...} }
# bat  = runs credited to the batter; ran = completed runs that swap ends; end = where a run-out wicket was broken
static func apply_ball(m, ev):
	var I = innings(m)
	var out = []
	var S = JS.at(I.bats, I.get("st"))
	var W = JS.at(I.bowls, I.get("bowler"))
	if not W:
		push_error("no bowler set")
		return null
	if I.get("end"):
		push_error("innings over")
		return null
	var wide = ev.get("kind") == "wide"
	var nb = ev.get("kind") == "nb"
	var legal = not wide and not nb
	var br = 0 if wide else ev.get("bat") if ev.get("bat") else 0
	var byes = ev.get("byes") if ev.get("byes") else 0
	var lb = ev.get("lb") if ev.get("lb") else 0
	var w = ev.get("wkt") if ev.get("wkt") else null
	var was_fh = I.get("fh")
	var st0 = I.get("st")
	var ns0 = I.get("ns")
	if w and (nb or was_fh) and w.how != "run out":
		w = null
	if w and wide and not w.how in ["run out", "stumped", "hit wicket"]:
		w = null
	var tot = br + byes + lb
	var chg = br
	if wide:
		var x = 1 + byes
		tot = x
		chg = x
		I.get("x").w += x
		W.wd += 1
	else:
		I.get("x").b += byes
		I.get("x").lb += lb
	if nb:
		I.get("x").nb += 1
		tot += 1
		chg += 1
		W.nb += 1
	var r0 = S.r
	var team0 = I.r
	I.r += tot
	W.r += chg
	W.over += chg
	if not wide:
		S.b += 1
		S.r += br
		if ev.get("four"):
			S.f += 1
		if ev.get("six"):
			S.s += 1
	if legal:
		I.b += 1
		W.b += 1
		m.totalBalls += 1
		m.dayBalls += 1
		I.ballAge += 1
		I.ps.b += 1
		if chg == 0:
			W.dots += 1
	I.ps.r += tot
	if not I.ps.get("by"):
		I.ps.by = {}
	I.ps.get("by")[I.get("st")] = (JS.at(I.ps.get("by"), I.get("st")) if JS.at(I.ps.get("by"), I.get("st")) else 0) + br
	var code = "W" if w else (str(tot, "wd") if tot > 1 else "wd") if wide else (str(tot, "nb") if tot > 1 else "nb") if nb else str(byes, "b") if byes else str(lb, "lb") if lb else str(br)
	I.over.append({
		"c": code, "r": tot, "w": true if w else false, "four": true if ev.get("four") else false,
		"six": true if ev.get("six") else false,
	})
	if not wide and JS.at(ev.get("m"), "ang") != null and br:
		I.wagon.append({ "p": st0, "a": ev.m.get("ang"), "d": ev.m.get("dist") if ev.m.get("dist") else 30, "r": br })
	m.log.append({
		"i": m.cur, "o": floori((I.b - (1 if legal else 0)) / 6.0), "b": (I.b - (1 if legal else 0)) % 6 + 1,
		"bat": st0, "bowl": I.get("bowler"), "c": code, "r": tot, "t": ev.get("text") if ev.get("text") else "",
	})
	if m.log.size() > 700:
		JS.splice(m.log, 0, 100)
	if m.fmt.get("freeHit"):
		I.fh = nb if nb else wide if was_fh else null
	if JS.at(ev.get("m"), "bouncer"):
		I.bn += 1
	# milestones
	for k in range(50, 1000 + 1, 50):
		if r0 < k and S.r >= k:
			out.append({ "t": "bat", "pid": st0, "n": k, "balls": S.b })
	for k in range(50, 1000 + 1, 50):
		if team0 < k and I.r >= k:
			out.append({ "t": "team", "n": k })
	var p0 = I.ps.r - tot
	for k in range(50, 600 + 1, 50):
		if p0 < k and I.ps.r >= k:
			out.append({ "t": "stand", "n": k, "b": I.ps.b })
	# ends
	var swap = (ev.get("ran") if ev.get("ran") else 0) % 2 == 1
	if swap:
		var n4 = I.get("ns")
		var n5 = I.get("st")
		I.st = n4
		I.ns = n5
	if w:
		var who = w.get("who") if w.get("who") else st0
		var B = JS.at(I.bats, who)
		I.w += 1
		B.out = {
			"how": w.how, "by": w.get("by") if w.get("by") else null,
			"bowler": I.get("bowler") if w.how in BOWLER_W else null,
		}
		B["in"] = false
		if w.how in BOWLER_W:
			W.w += 1
		if w.get("by"):
			var T = m.catches if w.how == "caught" else m.stumpings if w.how == "stumped" else m.runouts if w.how == "run out" else null
			if T != null:
				T[w.get("by")] = (JS.at(T, w.get("by")) if JS.at(T, w.get("by")) else 0) + 1
		I.fow.append({ "w": I.w, "r": I.r, "b": I.b, "pid": who })
		I.pss.append(JS.merged([I.ps, { "end": who }]))
		I.ps = { "r": 0, "b": 0, "w": I.w + 1 }
		out.append({ "t": "wicket", "pid": who, "how": w.how, "by": w.get("by"), "bowler": I.get("bowler"), "r": B.r, "b": B.b })
		if not JS.at(m.hat, I.get("bowler")):
			m.hat[I.get("bowler")] = []
		var h = m.hat[I.get("bowler")]
		if w.how in BOWLER_W:
			h.append(1)
			if h.size() >= 3 and h.slice(-3).all(func(x): return x):
				out.append({ "t": "hattrick", "pid": I.get("bowler") })
			if W.w == 5:
				out.append({ "t": "five", "pid": I.get("bowler") })
			var mw = m.inns.reduce(func(a, i): return a + (JS.at(JS.at(i.bowls, I.get("bowler")), "w") if JS.at(JS.at(i.bowls, I.get("bowler")), "w") else 0), 0)
			if mw == 10 and W.w != 10:
				out.append({ "t": "ten", "pid": I.get("bowler") })
		elif legal:
			h.append(0)
		if I.w < I.get("maxW") and I.get("next") < I.lineup.size():
			# next batter: at the broken end for a run out, on strike otherwise
			var nx = JS.at(I.lineup, I.get("next"))
			I.next += 1
			I.bats[nx] = new_bat(nx, I.get("order").size() + 1)
			JS.at(I.bats, nx).at = I.b
			I.get("order").append(nx)
			var surv = ns0 if who == st0 else st0
			if w.how == "run out":
				if w.get("end") == "bw":
					I.ns = nx
					I.st = surv
				else:
					I.st = nx
					I.ns = surv
			else:
				I.st = nx
				I.ns = surv
			out.append({ "t": "newbat", "pid": nx })
		elif I.get("st") == who:
			I.st = null
		elif I.get("ns") == who:
			I.ns = null
	elif legal:
		if not JS.at(m.hat, I.get("bowler")):
			m.hat[I.get("bowler")] = []
		JS.at(m.hat, I.get("bowler")).append(0)
	# end of innings / over
	var all_out = I.w >= I.get("maxW")
	var chased = I.get("target") != null and I.r >= I.get("target")
	var over_end = false
	if legal and I.b % 6 == 0:
		over_end = true
		if W.over == 0:
			W.m += 1
			out.append({ "t": "maiden", "pid": I.get("bowler") })
		I.get("overs").append({
			"balls": I.over, "r": I.over.reduce(func(a, x): return a + x.r, 0),
			"w": I.over.filter(func(x): return x.w).size(), "by": I.get("bowler"), "tot": I.r,
		})
		I.over = []
		I.last = I.get("bowler")
		I.bn = 0
		if I.get("st") != null or I.get("ns") != null:
			var n6 = I.get("ns")
			var n7 = I.get("st")
			I.st = n6
			I.ns = n7
		out.append({ "t": "over" })
	if all_out:
		end_innings(m, "all out", out)
	elif chased:
		end_innings(m, "target", out)
	elif I.get("maxB") and I.b >= I.get("maxB"):
		end_innings(m, "overs", out)
	elif over_end:
		I.bowler = null
		if m.fmt.id == "TEST":
			day_check(m, out)
	I.man = I.get("overs").map(func(o): return o.r)
	return out

static func day_check(m, out):
	if m.status != "live":
		return
	var per = m.fmt.dayOvers * 6
	var s = floori(m.get("dayBalls") / (per / 3.0))
	if m.get("dayBalls") >= per:
		m.day += 1
		m.dayBalls = 0
		out.append({ "t": "stumps", "day": m.day - 1 })
		if m.day > m.fmt.days:
			innings(m).end = "time"
			finish(m, { "type": "draw" })
			out.append({ "t": "match" })
	elif s != (m.get("sess") if m.get("sess") else 0) and s > 0:
		out.append({ "t": "lunch" if s == 1 else "tea" })
	m.sess = s if m.get("dayBalls") else 0

static func test_balls_left(m):
	return (m.fmt.days - m.day + 1) * m.fmt.dayOvers * 6 - m.get("dayBalls")

static func declare(m):
	var I = innings(m)
	var out = []
	I.dec = true
	end_innings(m, "declared", out)
	return out

static func end_innings(m, why, out):
	var I = innings(m)
	I.end = why
	if I.over.size():
		I.get("overs").append({
			"balls": I.over, "r": I.over.reduce(func(a, x): return a + x.r, 0),
			"w": I.over.filter(func(x): return x.w).size(), "by": I.get("bowler"), "tot": I.r,
		})
		I.over = []
	I.pss.append(JS.merged([I.ps, { "open": true }]))
	out.append({ "t": "innings", "why": why })
	if I.get("so"):
		var so = m.inns.filter(func(i): return i.get("so"))
		if so.size() % 2:
			m.pending = { "t": "so2", "bat": other(I.get("bat")) }
			return
		var d8 = so.slice(-2)
		var a = d8[0]
		var b = d8[1]
		if a.r == b.r:
			m.pending = { "t": "so1", "bat": b.get("bat") }
			out.append({ "t": "tie" })
		else:
			var win = a.get("bat") if a.r > b.r else b.get("bat")
			finish(m, { "type": "win", "win": win, "by": "Super Over" })
			out.append({ "t": "match" })
		return
	var n = m.inns.filter(func(i): return not i.get("so")).size()
	if m.fmt.inns == 2:
		if n == 1:
			m.pending = { "t": "next", "bat": other(I.get("bat")) }
			return
		if I.r >= I.get("target"):
			finish(
				m,
				{
					"type": "win", "win": I.get("bat"),
					"by": str(I.get("maxW") - I.w, " wicket", "" if I.get("maxW") - I.w == 1 else "s"),
				},
			)
		elif I.r == I.get("target") - 1:
			out.append({ "t": "tie" })
			if m.fmt.get("superOver"):
				m.pending = { "t": "so1", "bat": I.get("bat") }
				return
			finish(m, { "type": "tie" })
		else:
			finish(m, { "type": "win", "win": I.bowl, "by": runs(I.get("target") - 1 - I.r) })
		out.append({ "t": "match" })
		return
	m.dayBalls += 12
	# ten minutes lost between innings
	if m.get("dayBalls") >= m.fmt.dayOvers * 6:
		m.day += 1
		m.dayBalls = 0
		m.sess = 0
		out.append({ "t": "stumps", "day": m.day - 1 })
		if m.day > m.fmt.days and not (n == 4 or n == 3 and total(m, I.get("bat")) < total(m, I.bowl)):
			finish(m, { "type": "draw" })
			out.append({ "t": "match" })
			return
	var A = total(m, I.get("bat"))
	var B = total(m, I.bowl)
	if n == 1:
		m.pending = { "t": "next", "bat": other(I.get("bat")) }
	elif n == 2:
		var d = B - A
		m.pending = { "t": "followOn", "by": I.bowl, "bat": I.get("bat"), "lead": d } if d >= m.fmt.followOn else { "t": "next", "bat": I.bowl }
	elif n == 3:
		if A < B:
			finish(m, { "type": "win", "win": I.bowl, "by": str("an innings and ", runs(B - A)) })
			out.append({ "t": "match" })
		else:
			m.pending = { "t": "next", "bat": other(I.get("bat")) }
	else:
		if I.r >= I.get("target"):
			finish(
				m,
				{
					"type": "win", "win": I.get("bat"),
					"by": str(I.get("maxW") - I.w, " wicket", "" if I.get("maxW") - I.w == 1 else "s"),
				},
			)
		elif I.get("end") == "all out":
			finish(
				m,
				{ "type": "tie" } if I.r == I.get("target") - 1 else { "type": "win", "win": I.bowl, "by": runs(I.get("target") - 1 - I.r) },
			)
		else:
			finish(m, { "type": "draw" })
		out.append({ "t": "match" })

static func runs(n):
	return str(n, " run", "" if n == 1 else "s")

# start whatever comes after a finished innings. opt.enforce answers the follow-on question; opt.so gives the two or three super-over batters and the bowler
static func proceed(m, opt = {}):
	var p = m.get("pending")
	if not p:
		return null
	m.pending = null
	if p.get("t") == "followOn":
		return start_innings(m, p.get("bat"), { "fo": true, "order": opt.get("order") }) if opt.get("enforce") else start_innings(m, p.get("by"), { "order": opt.get("order") })
	if p.get("t") == "so1" or p.get("t") == "so2":
		if p.get("t") == "so1":
			m.so += 1
		var xi = JS.at(m.xi, p.get("bat"))
		return start_innings(
			m, p.get("bat"),
			{ "so": true, "maxB": 6, "maxW": 2, "order": opt.get("order") if opt.get("order") else xi.slice(0, 3) },
		)
	return start_innings(m, p.get("bat"), { "order": opt.get("order") })

static func finish(m = null, r = null):
	m.status = "done"
	m.result = r
	m.pending = null
	m.awards = awards(m)

static func result_text(m, teams):
	var r = m.result
	if not r:
		return ""
	var n = func(i): return JS.find(teams, func(t): return t.id == m.ids[i]).get("name")
	return str(n.call(r.get("win")), " won ", "in the Super Over" if r.get("by") == "Super Over" else str("by ", r.get("by"))) if r.get("type") == "win" else "Match tied" if r.get("type") == "tie" else "Match drawn" if r.get("type") == "draw" else "No result"

# ---------------------------------------------------------------- awards
static func points(m, pid):
	# impact score behind the man of the match award
	var side = 0 if pid in m.xi[0] else 1
	var T = m.fmt.id == "TEST"
	var p = 0
	var par = 0
	var pb = 0
	for i in m.inns:
		if not i.get("so"):
			par += i.r
			pb += i.b
	var rpb = par / float(pb) if pb else 1
	for i in m.inns:
		var b = JS.at(i.bats, pid)
		if b and i.get("bat") == side:
			p += b.r + b.get("f") * 0.5 + b.get("s") * 1.2
			if not T and b.b >= 6:
				p += max(-15, min(35, (b.r - b.b * rpb) * 0.7))
			p += floori(b.r / 50.0) * 9
			if not b.get("out") and i.get("target") and i.r >= i.get("target"):
				p += 10
		var w = JS.at(i.bowls, pid)
		if w:
			p += w.w * (17 if T else 23) + w.m * (0.6 if T else 5) + (22 if w.w >= 5 else 10 if w.w >= 3 else 0)
			if not T and w.b >= 6:
				p += max(-18, min(30, (w.b * rpb - w.r) * 0.9))
	p += (JS.at(m.catches, pid) if JS.at(m.catches, pid) else 0) * 7 + (JS.at(m.stumpings, pid) if JS.at(m.stumpings, pid) else 0) * 9 + (JS.at(m.runouts, pid) if JS.at(m.runouts, pid) else 0) * 9
	if JS.at(m.result, "type") == "win" and m.result.get("win") == side:
		p = p * 1.22 if p > 0 else p
	return p

static func awards(m):
	var L = JS.sort((m.xi[0] + m.xi[1]).map(func(pid): return { "pid": pid, "p": points(m, pid) }), func(a, b): return b.get("p") - a.get("p"))
	return {
		"mom": L[0].get("pid"), "list": L.slice(0, 5),
		"all": JS.from_entries(L.map(func(x): return [x.get("pid"), float("%.1f" % x.get("p"))])),
	}

static func player_line(m, pid):
	var s = []
	for i in m.inns:
		if i.get("so"):
			continue
		var b = JS.at(i.bats, pid)
		if b and (b.b or b.get("out")):
			s.append(str(b.r, "" if b.get("out") else "*", " (", b.b, ")"))
	for i in m.inns:
		if i.get("so"):
			continue
		var w = JS.at(i.bowls, pid)
		if w and w.b:
			s.append(str(w.w, "/", w.r))
	var c = JS.at(m.catches, pid)
	if c:
		s.append(str(c, " catches" if c > 1 else " catch"))
	return JS.join(s, "  ·  ")

# ---------------------------------------------------------------- career / tournament aggregates
static func blank_stat():
	return {
		"m": 0, "inn": 0, "no": 0, "r": 0, "b": 0, "hs": 0, "hsn": 0, "f": 0, "s": 0, "h": 0, "fi": 0, "wb": 0,
		"wr": 0, "w": 0, "bw": 0, "br": 999, "fw": 0, "c": 0, "st": 0, "ro": 0, "pts": 0, "mom": 0,
	}

static func add_stats(book, m):
	for side in [0, 1]:
		for pid in JS.at(m.xi, side):
			if not JS.at(book, pid):
				book[pid] = blank_stat()
			var s = book[pid]
			s.m += 1
			for i in m.inns:
				if i.get("so"):
					continue
				var b = JS.at(i.bats, pid)
				if b and i.get("bat") == side:
					s.inn += 1
					if not b.get("out"):
						s.no += 1
					s.r += b.r
					s.b += b.b
					s.f += b.get("f")
					s.s += b.get("s")
					if b.r >= 100:
						s.h += 1
					elif b.r >= 50:
						s.fi += 1
					if b.r > s.hs or b.r == s.hs and not b.get("out"):
						s.hs = b.r
						s.hsn = 0 if b.get("out") else 1
				var w = JS.at(i.bowls, pid)
				if w:
					s.wb += w.b
					s.wr += w.r
					s.w += w.w
					if w.w >= 5:
						s.fw += 1
					if w.w > s.bw or w.w == s.bw and w.r < s.br:
						s.bw = w.w
						s.br = w.r
			s.c += JS.at(m.catches, pid) if JS.at(m.catches, pid) else 0
			s.st += JS.at(m.stumpings, pid) if JS.at(m.stumpings, pid) else 0
			s.ro += JS.at(m.runouts, pid) if JS.at(m.runouts, pid) else 0
			s.pts += JS.at(JS.at(m.awards, "all"), pid) if JS.at(JS.at(m.awards, "all"), pid) else 0
			if JS.at(m.awards, "mom") == pid:
				s.mom += 1

static func how_out(b, name_):
	if not b.get("out"):
		return "not out"
	var d9 = b.get("out")
	var how = d9.how
	var by = d9.get("by")
	var bowler = d9.get("bowler")
	var B = name_.call(bowler) if bowler else ""
	if how == "bowled":
		return str("b ", B)
	if how == "lbw":
		return str("lbw b ", B)
	if how == "caught":
		return str("c & b ", B) if by == bowler else str("c ", name_.call(by), " b ", B)
	if how == "stumped":
		return str("st ", name_.call(by), " b ", B)
	if how == "run out":
		return str("run out", str(" (", name_.call(by), ")") if by else "")
	return str(how, " b ", B)

