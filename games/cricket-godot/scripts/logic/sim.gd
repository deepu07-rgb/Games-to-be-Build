class_name Sim
extends RefCounted
# Fast ball-by-ball simulation used for other fixtures, skipping ahead, and AI captaincy.
static func cl(v, a = null, b = null):
	return a if v < a else b if v > b else v

# surface: how much help there is right now
static func surface(m):
	var p = JS.at(Data.PITCHES, m.pitch)
	var wear = 0
	if m.fmt.id == "TEST":
		wear = cl((m.day - 1 + m.get("dayBalls") / float(m.fmt.dayOvers * 6)) / 5, 0, 1) * p.wear
	else:
		wear = (0.12 if m.inns.size() > 1 else 0) * p.wear
	return JS.merged([
		p,
		{ "seam": p.get("seam") * (1 - 0.35 * wear) + 0.25 * wear, "turn": p.turn * (1 + 1.1 * wear), "wear": wear },
	])

static func swing_left(m):
	var a = Rules.innings(m).ballAge / 6.0
	var k = 28 if m.fmt.id == "TEST" else 14 if m.fmt.id == "ODI" else 5
	return max(0.12, exp(-a / float(k)))

# effective batting and bowling strength for this contest, skills included
static func duel(cx, bat, bowl):
	var m = cx.m
	var I = Rules.innings(m)
	var B = JS.at(cx.P, bat)
	var W = JS.at(cx.P, bowl)
	var s = surface(m)
	var spin = Data.is_spin(W.bowl)
	var over = Rules.cur_over(I)
	var left = I.get("maxB") - I.b if I.get("maxB") else 1000000000
	var tot = I.get("maxB") if I.get("maxB") else 1
	var bs = JS.at(I.bats, bat)
	var set_ = cl((JS.at(bs, "b") if JS.at(bs, "b") else 0) / float(18 if "Anchor" in B.skills else 32), 0, 1)
	var b = (B.vsSpin if spin else B.vsPace) * 0.75 + B.get("bat") * 0.25 - 7 + 10 * set_
	var w = W.bw
	var has = func(p, k): return k in p.skills
	if has.call(B, "Spin Basher") and spin:
		b += 5
	if has.call(B, "Pace Ace") and not spin:
		b += 5
	if has.call(B, "Finisher") and I.get("maxB") and left < tot * 0.2:
		b += 6
	if has.call(B, "Chaser") and I.get("target"):
		b += 5
	if has.call(B, "Gap Finder") and m.fmt.pp.size() and over <= m.fmt.pp[0][1]:
		b += 4
	if spin:
		w += (s.turn - 1) * 7
	else:
		w += (s.get("seam") - 1) * 6 + (swing_left(m) - 0.3) * 7
	if has.call(W, "New Ball") and I.ballAge < 60:
		w += 5
	if has.call(W, "Death Expert") and I.get("maxB") and left < tot * 0.2:
		w += 6
	if has.call(W, "Partnership Breaker") and I.ps.r >= 50:
		w += 5
	if has.call(W, "Miser"):
		w += 2
	var f = JS.at(I.bowls, bowl)
	if f and m.fmt.id == "TEST":
		w -= cl((f.b / 6.0 - 14 * W.stam / 75.0) * 0.5, 0, 9)
	b += s.get("bat") * 0.5
	return { "b": b, "w": w, "spin": spin, "set": set_ }

# how hard the batting side should be going, 0 = block, 1 = all-out attack
static func intent(cx):
	var m = cx.m
	var I = Rules.innings(m)
	var F = m.fmt
	var wl = I.get("maxW") - I.w
	if F.id == "TEST" and not I.get("so"):
		var a = 0.12 + (0.02 if wl > 6 else 0)
		if I.get("target"):
			var left = Rules.test_balls_left(m)
			var rq = Rules.rr(I.get("target") - I.r, left)
			if wl > 3 and rq < 6:
				a = cl(rq / 6.0 * 0.5, 0.08, 0.55)
			else:
				a = 0.03
		else:
			var ld = Rules.lead(m)
			var left = Rules.test_balls_left(m)
			if m.inns.size() == 3 and ld > 220:
				a = 0.42
			if I.w >= 8:
				a += 0.15
			if left < F.dayOvers * 6 and ld < 0:
				a = 0.04
		return a
	var left = I.get("maxB") - I.b
	var p = I.b / float(I.get("maxB"))
	var a
	if I.get("target"):
		var rq = Rules.rr(I.get("target") - I.r, left)
		a = cl((rq - 2.4) / 9.2, 0.1, 1)
		if wl <= 3:
			a -= 0.12 * (1 if rq < 9 else 0.2)
		a += 0.03
	else:
		a = F.intent + (0.06 if p < (JS.at(JS.at(F.pp, 0), 1) if JS.at(JS.at(F.pp, 0), 1) else 0) / float(F.get("overs")) else 0) + (0.3 * (p - 0.8) / 0.2 + 0.06 if p > 0.8 else 0.06 if p > 0.6 else 0) - (0.05 * (I.w - 2) if I.w > 2 and p < 0.5 else 0)
		if wl <= 2:
			a -= 0.06
	if I.get("so"):
		a = 0.95
	return cl(a, 0.05, 1)

static func exp_rate(a):
	return 2.55 + 9.2 * a

static func exp_wkt(a):
	return 0.0088 + 0.034 * a + 0.04 * a * a * a

static func sim_ball(cx, a_override):
	var m = cx.m
	var I = Rules.innings(m)
	var r = cx.get("rand")
	var d10 = duel(cx, I.get("st"), I.get("bowler"))
	var b = d10.b
	var w = d10.w
	var spin = d10.get("spin")
	var B = JS.at(cx.P, I.get("st"))
	var W = JS.at(cx.P, I.get("bowler"))
	var d = (b - w + 2) / 100.0
	var a = JS.nz(a_override, intent(cx))
	var T = m.fmt.id == "TEST"
	var acc = W.acc / 100.0
	if r.call() < (0.007 if T else 0.036) * (1.6 - acc) * (1 if T else 1):
		return { "kind": "wide", "byes": 4 if r.call() < 0.04 else 0 }
	var nb = r.call() < 0.0045 * (0.3 if spin else 1)
	var pw = exp_wkt(a) * exp(-2.35 * d) * (0.86 if T else 1)
	pw = min(pw, 0.28)
	var rate = exp_rate(a) * exp(0.85 * d) * (0.92 if T else 1)
	if r.call() < pw:
		return { "kind": "nb" if nb else "ok", "wkt": wicket(cx, spin, a) }
	var e = rate / 6.0 / (1 - pw)
	var pwr = (B.pow - 70) / 100.0
	var p6 = cl((0.002 + 0.068 * pow(a, 1.7)) * (1 + 1.6 * pwr) * (0.5 if T else 1), 0.0005, 0.25)
	var p4 = cl(0.04 + 0.088 * a + 0.05 * d, 0.012, 0.2)
	var p3 = 0.006
	var p2 = 0.055 + 0.02 * a
	var p1 = e - p6 * 6 - p4 * 4 - p3 * 3 - p2 * 2
	if p1 < 0.1:
		var k = cl((e - 0.1) / (p6 * 6 + p4 * 4 + p3 * 3 + p2 * 2), 0.15, 1)
		p6 *= k
		p4 *= k
		p3 *= k
		p2 *= k
		p1 = 0.1
	p1 = min(p1, 0.62)
	var x = r.call()
	var q = p6
	var mk = func(o):
		return JS.merged([
			{ "kind": "nb" if nb else "ok", "m": { "ang": (r.call() * 2 - 1) * PI, "dist": 30 + r.call() * 40 } }, o,
		])
	if x < q:
		return mk.call({ "bat": 6, "six": true })
	q += p4
	if x < q:
		return mk.call({ "bat": 4, "four": true })
	q += p3
	if x < q:
		return mk.call({ "bat": 3, "ran": 3 })
	q += p2
	if x < q:
		return mk.call({ "bat": 2, "ran": 2 })
	q += p1
	if x < q:
		return mk.call({ "bat": 1, "ran": 1 })
	var y = r.call()
	if y < 0.012:
		return mk.call({ "lb": 1, "ran": 1 })
	if y < 0.016:
		return mk.call({ "byes": 1, "ran": 1 })
	if y < 0.018:
		return mk.call({ "byes": 4 })
	return mk.call({})

static func wicket(cx, spin, a):
	var I = Rules.innings(cx.m)
	var r = cx.get("rand")
	var xi = JS.at(cx.m.xi, I.bowl)
	var kp = cx.keeper(I.bowl)
	var x = r.call()
	var f = func():
		var p
		while true:
			p = JS.at(xi, floori(r.call() * 11))
			if not (p == kp):
				break
		return p
	if x < 0.17:
		return { "how": "bowled" }
	if x < 0.17 + (0.18 if cx.m.fmt.id == "TEST" else 0.1):
		return { "how": "lbw" }
	if x > 0.955 and a > 0.2:
		return {
			"how": "run out", "who": I.get("st") if r.call() < 0.5 else I.get("ns"), "by": f.call(),
			"end": "st" if r.call() < 0.5 else "bw",
		}
	if spin and x > 0.9:
		return { "how": "stumped", "by": kp }
	return { "how": "caught", "by": kp if r.call() < (0.12 if spin else 0.3) else f.call() }

# ---------------------------------------------------------------- captaincy
static func pick_bowler(cx):
	var m = cx.m
	var I = Rules.innings(m)
	var o = Rules.cur_over(I)
	var F = m.fmt
	var ok = Rules.legal_bowlers(m).filter(func(p): return JS.at(cx.P, p).bowl != "-")
	if not ok.size():
		ok = Rules.legal_bowlers(m).filter(func(p): return p != cx.keeper(I.bowl))
	var s = surface(m)
	var pp1 = JS.at(JS.at(F.pp, 0), 1) if JS.at(JS.at(F.pp, 0), 1) else 0
	var tot = F.get("overs") if F.get("overs") else 0
	# limited overs: make sure enough overs remain among front-line bowlers
	var best = null
	var bs = -1000000000
	var ob = tot - o + 1 if F.get("per") else 99
	for p in ok:
		var P = JS.at(cx.P, p)
		var w = JS.at(I.bowls, p)
		var used = w.b / 6.0 if w else 0
		var spin = Data.is_spin(P.bowl)
		var new_b = I.ballAge < (90 if F.id == "TEST" else 36)
		var v = P.bw + cx.get("rand").call() * 7
		var has = func(k): return k in P.skills
		if new_b:
			v += -12 if spin else 7 + (7 if has.call("New Ball") else 0) + (5 if has.call("Swing King") else 0)
		elif spin:
			v += (s.turn - 1) * 9 + 4
		if spin and has.call("New Ball") and new_b:
			v += 14
		if F.get("per"):
			var left = F.get("per") - used
			var death = o > tot * 0.8 if tot else null
			if death:
				v += 14 if has.call("Death Expert") else -8 if spin else 2
			elif has.call("Death Expert") and left <= ceili(F.get("per") / 2.0) and ob > F.get("per"):
				v -= 14
			if not new_b and not death and not spin and P.bw > 84 and left <= F.get("per") / 2.0:
				v -= 7
			if w and w.b >= 6:
				v -= cl((Rules.rr(w.r, w.b) - (5.6 if tot > 30 else 8.4)) * 1.6, -9, 12)
		else:
			var sp = I.get("overs").slice(-14).filter(func(x): return x.get("by") == p).size()
			if sp >= 6:
				v -= (sp - 5) * 7 * (70.0 / P.stam)
			elif sp > 0 and sp < 5:
				v += 8
			v -= used * 0.35
			if o % 9 == 0:
				v += cx.get("rand").call() * 10
		if P.role == "BAT":
			v -= 14
		if v > bs:
			bs = v
			best = p
	return best

static func should_declare(cx):
	var m = cx.m
	var I = Rules.innings(m)
	if m.fmt.id != "TEST" or I.get("target") or I.get("so"):
		return false
	var left = Rules.test_balls_left(m)
	var k = m.fmt.dayOvers / 90.0
	var ld = Rules.lead(m)
	var n = m.inns.size()
	if n == 1:
		return I.r > 580 * max(0.45, k) and I.b > 900 * k
	if n == 2:
		return JS.alt(ld > 330 * max(0.5, k), false)
	if n == 3:
		return ld > max(280 * max(0.4, k), left / 6.0 * 3.7) and left < 250 * 6 * k
	return false

static func enforce_follow_on(cx):
	return Rules.test_balls_left(cx.m) < cx.m.fmt.dayOvers * 6 * 3.2 or cx.get("rand").call() < 0.55

static func lineup_so(cx, side):
	return JS.sort(Array(JS.at(cx.m.xi, side)).duplicate(), func(a, b): return JS.at(cx.P, b).get("bat") + JS.at(cx.P, b).pow - (JS.at(cx.P, a).get("bat") + JS.at(cx.P, a).pow)).slice(0, 3)

# advance one delivery, making any captaincy decision needed first. returns the events
static func step(cx, a = null):
	var m = cx.m
	if m.status == "done":
		return []
	if m.get("pending"):
		var p = m.get("pending")
		Rules.proceed(
			m,
			{
				"enforce": enforce_follow_on(cx) if p.get("t") == "followOn" else false,
				"order": lineup_so(cx, p.get("bat")) if p.get("t").begins_with("so") else null,
			},
		)
		return [{ "t": "start" }]
	var I = Rules.innings(m)
	if not I.get("bowler"):
		if should_declare(cx):
			return Rules.declare(m)
		if Rules.new_ball_due(m):
			Rules.take_new_ball(m)
		Rules.set_bowler(
			m,
			JS.sort(Array(JS.at(m.xi, I.bowl)).duplicate(), func(x, y): return JS.at(cx.P, y).bw - JS.at(cx.P, x).bw)[0] if I.get("so") else pick_bowler(cx),
		)
	return Rules.apply_ball(m, sim_ball(cx, a))

static func sim_match(cx, stop = null):
	for n in range(6000):
		if cx.m.status == "done":
			break
		var ev = step(cx)
		if stop and stop.call(ev, cx.m):
			return ev
	return null

