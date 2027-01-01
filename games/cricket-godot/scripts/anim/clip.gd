class_name Clip
extends RefCounted
## One animation: keyed channels over a base pose, sampled with smooth curves that never overshoot a key.

class Track:
	var o: int                       ## first channel
	var n: int                       ## channels
	var k: int                       ## keys
	var ts := PackedFloat32Array()
	var vs := PackedFloat32Array()

var name: String
var dur: float
var base: PackedFloat32Array
var loop: bool
var tc: float                        ## time of contact, for strokes
var o: Dictionary
var tracks: Array[Track] = []

func _init(name_: String, dur_: float, base_: PackedFloat32Array, keys: Array, opt: Dictionary) -> void:
	name = name_
	dur = dur_
	base = base_
	o = opt
	loop = opt.get("loop", false)
	tc = opt.get("tc", 0.0)
	var by := {}
	for key in keys:
		for g in key[1]:
			if not Pose.CH.has(g):
				push_error("%s: unknown channel %s" % [name_, g])
				continue
			if not by.has(g):
				by[g] = []
			var v = key[1][g]
			by[g].append([key[0], [v] if Pose.CH[g][1] == 1 else v])
	for g in by:
		var a: Array = by[g]
		var t := Track.new()
		t.o = Pose.CH[g][0]
		t.n = Pose.CH[g][1]
		if loop and a[-1][0] < dur:
			a.append([dur, a[0][1]])
		t.k = a.size()
		for x in a:
			t.ts.append(x[0])
			for j in t.n:
				t.vs.append(x[1][j] if j < x[1].size() and x[1][j] != null else 0.0)
		tracks.append(t)
	# the turn of the bat face was worked out beforehand, every 0.02 s
	var grip: Dictionary = Grip.DATA.get(name_, {})
	for g in grip:
		var t := Track.new()
		t.o = Pose.CH[g][0]
		t.n = 3
		t.vs = PackedFloat32Array(grip[g])
		t.k = t.vs.size() / 3
		for i in t.k:
			t.ts.append(i * 0.02)
		tracks = tracks.filter(func(q): return q.o != t.o)
		tracks.append(t)

func sample(t: float, p: PackedFloat32Array) -> void:
	for i in Pose.NCH:
		p[i] = base[i]
	t = fposmod(t, dur) if loop else clampf(t, 0.0, dur)
	for tr in tracks:
		var ts := tr.ts
		var vs := tr.vs
		var n := tr.n
		var k := tr.k
		var at := tr.o
		if k == 1 or t <= ts[0]:
			for j in n:
				p[at + j] = vs[j]
			continue
		if t >= ts[k - 1]:
			for j in n:
				p[at + j] = vs[(k - 1) * n + j]
			continue
		var i := 0
		while ts[i + 1] < t:
			i += 1
		var t1 := ts[i]
		var t2 := ts[i + 1]
		var h := t2 - t1
		var u := (t - t1) / h
		var u2 := u * u
		var u3 := u2 * u
		var h1 := 2.0 * u3 - 3.0 * u2 + 1.0
		var h2 := (u3 - 2.0 * u2 + u) * h
		var h3 := 3.0 * u2 - 2.0 * u3
		var h4 := (u3 - u2) * h
		for j in n:
			var a := vs[i * n + j]
			var b := vs[(i + 1) * n + j]
			var s := (b - a) / h
			var m1 := 0.0
			var m2 := 0.0
			if i > 0:
				var sp := (a - vs[(i - 1) * n + j]) / (t1 - ts[i - 1])
				if sp * s > 0.0:
					m1 = 2.0 * sp * s / (sp + s)
			if i + 2 < k:
				var sn := (vs[(i + 2) * n + j] - b) / (ts[i + 2] - t2)
				if sn * s > 0.0:
					m2 = 2.0 * sn * s / (sn + s)
			p[at + j] = h1 * a + h2 * m1 + h3 * b + h4 * m2
