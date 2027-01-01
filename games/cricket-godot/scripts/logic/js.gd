class_name JS
extends RefCounted
## Small helpers for working with loosely shaped dictionaries and arrays in the match logic.

## Value at a key or index, or null when it is missing.
static func at(o, k):
	if o == null:
		return null
	if o is Dictionary:
		return o.get(k)
	if o is String:
		return o[k] if k is int and k >= 0 and k < o.length() else null
	if o is Array:
		if k is String:
			return null
		return o[k] if k >= 0 and k < o.size() else null
	return o.get(k)

## First value unless it is null.
static func nz(a, b):
	return b if a == null else a

## First value unless it is empty, zero or null.
static func alt(a, b):
	return a if a else b

static func or_default(o, k, d):
	var v = o.get(k) if o != null else null
	return d if v == null else v

static func merged(list: Array) -> Dictionary:
	var d := {}
	for x in list:
		if x:
			d.merge(x, true)
	return d

static func mapi(a: Array, f: Callable) -> Array:
	var o := []
	for i in a.size():
		o.append(f.call(a[i], i))
	return o

static func find(a: Array, f: Callable):
	for x in a:
		if f.call(x):
			return x
	return null

static func find_index(a: Array, f: Callable) -> int:
	for i in a.size():
		if f.call(a[i]):
			return i
	return -1

## Stable in-place sort. f(a, b) is negative when a comes first.
static func sort(a: Array, f: Callable) -> Array:
	for i in range(1, a.size()):
		var x = a[i]
		var j := i - 1
		while j >= 0 and f.call(a[j], x) > 0:
			a[j + 1] = a[j]
			j -= 1
		a[j + 1] = x
	return a

static func flat(a: Array) -> Array:
	var o := []
	for x in a:
		o.append_array(x)
	return o

static func join(a: Array, s: String) -> String:
	var o := PackedStringArray()
	for x in a:
		o.append(str(x))
	return s.join(o)

static func splice(a: Array, i: int, n: int, x = null) -> Array:
	var o := []
	for k in n:
		if i < a.size():
			o.append(a.pop_at(i))
	if x != null:
		a.insert(i, x)
	return o

static func entries(d: Dictionary) -> Array:
	var o := []
	for k in d:
		o.append([k, d[k]])
	return o

static func from_entries(a: Array) -> Dictionary:
	var d := {}
	for e in a:
		d[e[0]] = e[1]
	return d

static func maxa(a: Array):
	return a.max()

static func mina(a: Array):
	return a.min()

static var _rx := {}

static func rx(pattern: String, s) -> bool:
	if not _rx.has(pattern):
		_rx[pattern] = RegEx.create_from_string("(?i)" + pattern)
	return _rx[pattern].search(str(s)) != null

## Upper-case first letter.
static func cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

## Seeded random number generator returning 0..1. The same seed always gives the same sequence.
static func rng(seed_value: int) -> Callable:
	var st := [seed_value & 0xffffffff]
	if st[0] == 0:
		st[0] = 1
	return func() -> float:
		st[0] = (st[0] + 0x6D2B79F5) & 0xffffffff
		var s: int = st[0]
		var t: int = ((s ^ (s >> 15)) * (1 | s)) & 0xffffffff
		t = ((t + (((t ^ (t >> 7)) * (61 | t)) & 0xffffffff)) & 0xffffffff) ^ t
		return float((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0

static func text_hash(s: String) -> int:
	var h := 2166136261
	for i in s.length():
		h = ((h ^ s.unicode_at(i)) * 16777619) & 0xffffffff
	return h
