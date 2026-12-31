class_name Wait
extends RefCounted
## A one-shot promise: `await w.done_or_wait()` returns once finish() has been called, even if that came first.

signal finished
var ok := false
var value = null
var left := INF                      ## seconds, counted down by the match clock
var skippable := true

func finish(v = null) -> void:
	if ok:
		return
	ok = true
	value = v
	finished.emit()

func result():
	if not ok:
		await finished
	return value
