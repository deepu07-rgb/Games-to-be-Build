class_name Talk
extends RefCounted
# Commentary lines. Each event has several phrasings so the same line does not come round every over.
static var last = {}

static func pick(k, L = null):
	var i = floori(randf() * L.size())
	if L.size() > 1 and i == last.get(k):
		i = (i + 1) % L.size()
	last[k] = i
	return L[i]

static func side(ang):
	var a = ang * 180 / float(PI)
	var x = abs(a)
	var off = a > 0
	if x < 12:
		return "back past the bowler"
	if x < 32:
		return "past mid-off" if off else "past mid-on"
	if x < 68:
		return "through the covers" if off else "through midwicket"
	if x < 104:
		return "behind point" if off else "square on the leg side"
	if x < 150:
		return "towards third" if off else "to fine leg"
	return "behind the keeper"

static func ball_line(p, ev, cx):
	# text for the ball-by-ball log and the caption
	var s = JS.at(Tactics.STROKE_NAME, ev.stroke) if JS.at(Tactics.STROKE_NAME, ev.stroke) else ""
	var B = cx.last(p.S.get("pid"))
	var W = cx.last(p.O.get("pid"))
	var o = JS.at(p.get("sw"), "out")
	var len_ = p.get("lenName").to_lower() if p.get("lenName") else "delivery"
	var d = side(ev.m.get("ang")) if JS.at(ev.m, "ang") != null else ""
	var K = cx.last(p.K.get("pid"))
	if ev.get("wkt"):
		var w = ev.get("wkt")
		var by = cx.last(w.get("by")) if w.get("by") else ""
		return JS.alt(JS.at({
			"bowled": func():
				return pick(
					"b",
					[
						str("Bowled! ", W, " goes through ", B), str("Timber! ", W, " knocks ", B, " over"),
						"Through the gate, and the stumps are down", str(B, " misses and ", W, " hits"),
					],
				),
			"caught": func():
				return pick("ck", [str("Edged and taken! ", K, " makes no mistake"), str("Thin edge, straight to ", K)]) if w.get("by") == p.K.get("pid") else str("Caught and bowled! ", W, " does it alone") if w.get("by") == p.O.get("pid") else pick(
					"c",
					[str("In the air, and ", by, " takes it"), str(by, " settles under it. Gone!"), str(B, " picks out ", by)],
				),
			"lbw": func(): return pick("l", [str("Given! ", B, " is trapped in front"), "Up goes the finger. Leg before"]),
			"stumped": func(): return str("Stumped! Quick work from ", K),
			"run out": func(): return pick("r", [str("Run out! ", by, " gets it in"), str("Short of the crease. ", by, " with the throw")]),
		}, w.how), func(): return "Out!").call()
	if ev.get("kind") == "wide":
		return str("Wide, and they pick up ", ev.get("byes"), " more") if ev.get("byes") else pick("w", ["Wide", "Too wide, says the umpire", str(W, " strays off line")])
	var nb = "No-ball. " if ev.get("kind") == "nb" else ""
	if ev.get("six"):
		return nb + pick(
			"6",
			[
				str(s, " for six! ", ev.m.get("six") if ev.m.get("six") else 80, " metres"),
				str("That is huge. ", ev.m.get("six") if ev.m.get("six") else 80, " metres"), "Up, up and over the rope",
				str(B, " clears the boundary with ease"),
			],
		)
	if ev.get("four"):
		return nb + (pick("4e", ["Edged, and it runs away for four", "Streaky. Four off the edge"]) if JS.at(o, "kind") == "edge" else pick(
			"4",
			[
				str(s, " ", d, ". Four!"), str("Beats the field ", d), str("Placed perfectly ", d),
				str(B, " finds the gap. Four"),
			],
		))
	if ev.get("byes"):
		return str(nb, "Four byes" if ev.get("byes") == 4 else str(ev.get("byes"), " bye", "s" if ev.get("byes") > 1 else ""))
	if ev.get("lb"):
		return str(nb, ev.get("lb"), " leg bye", "s" if ev.get("lb") > 1 else "")
	if ev.get("bat"):
		return str(nb, pick("1", [str(s, " ", d, ", one run"), str("Worked ", d, " for a single"), "Quick single taken"]) if ev.get("bat") == 1 else pick("2", [str(s, " ", d, ", back for two"), "Good running. Two"]) if ev.get("bat") == 2 else str("Three runs ", d))
	if nb:
		return str(nb, "Free hit coming up")
	if p.get("dropped"):
		return pick("dr", ["Put down! A chance goes begging", "Dropped!"])
	if not p.get("sw"):
		return pick("lv", ["Left alone", str(B, " lets it go"), str("Watches it through to ", K)])
	if JS.at(o, "kind") == "miss":
		return pick("m", [str("Beaten! Lovely ", len_), "Past the bat", str(B, " plays and misses")])
	if JS.at(o, "def"):
		return pick("d", ["Solid defence", "Blocked back down the pitch", str("Watchful from ", B)])
	if JS.at(o, "kind") == "edge":
		return "Off the edge, but safe"
	return pick(
		"0",
		[
			str(s, ", straight to the fielder"), "Well struck but no run",
			str("Fielded ", d.replace("through", "in").replace("past", "at")),
		],
	)

static var say = {
	"fifty": func(n, r, b): return str(n, " brings up ", r, " from ", b, " balls"),
	"hundred": func(n, r, b):
		return pick(
			"h",
			[str("A hundred for ", n, "! ", b, " balls of brilliance"), str("Take a bow, ", n, ". A magnificent century")],
		) if r == 100 else str(r, " for ", n, "! What an innings"),
	"hat": func(n): return str("A hat-trick for ", n, "! The ground is on its feet"),
	"five": func(n): return str("Five wickets for ", n),
	"ten": func(n): return str("Ten in the match for ", n),
}
