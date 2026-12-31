class_name Ctx
extends RefCounted

var teams
var m
var rand
var P
var side
var conf
# player lookup and ground conditions for one match
func _init(teams_, m_, rand_ = randf):
	teams = teams_
	m = m_
	rand = rand_
	P = {}
	for t in teams_:
		for p in t.players:
			P[p.id] = p
	side = m_.ids.map(func(id): return JS.find(teams_, func(t): return t.id == id))
	conf = {}

func name_(pid):
	return JS.at(JS.at(P, pid), "name") if JS.at(JS.at(P, pid), "name") else "?"

func short(pid):
	var n = Array(name_(pid).split(" "))
	return str(n[0][0], " ", JS.join(n.slice(1), " ")) if n.size() > 1 else n[0]

func last(pid):
	return Array(name_(pid).split(" ")).slice(-1)[0]

func keeper(side_):
	var xi = JS.at(m.xi, side_)
	return JS.alt(JS.find(xi, func(p): return JS.at(P, p).role == "WK"), xi[0])

func captain(side_):
	var xi = JS.at(m.xi, side_)
	return JS.alt(JS.find(xi, func(p): return JS.at(P, p).cap), xi[0])
