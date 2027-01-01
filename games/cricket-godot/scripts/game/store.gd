class_name Store
extends RefCounted
## Saved data in user://, one file for each kind of thing so that saving after every ball stays quick.

const DEFAULTS := {
	"diff": "Medium", "assist": true, "autoRun": true, "quality": "auto", "replays": true, "scenes": true, "sfx": 90,
	"crowd": 70, "sound": true, "voice": false, "control": "both", "pace": "normal", "cam": "std",
}
static var dir := "user://"
static var _mem := {}
static var _jobs := {}

static func _path(k: String) -> String:
	return dir + k + ".save"

static func fetch(k: String, or_else = null):
	if not _mem.has(k):
		_mem[k] = null
		if FileAccess.file_exists(_path(k)):
			var v = bytes_to_var(FileAccess.get_file_as_bytes(_path(k))) # plain data only, never objects
			_mem[k] = v
	return or_else if _mem[k] == null else _mem[k]

static func put(k: String, v) -> void:
	_mem[k] = v
	var bytes := var_to_bytes(v)
	_finish(k)
	_jobs[k] = WorkerThreadPool.add_task(_write.bind(_path(k), bytes))

## Written beside the old file and swapped in, so a crash part-way cannot spoil a save.
static func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(bytes)
	f.close()
	DirAccess.rename_absolute(path + ".new", path)

static func _finish(k: String) -> void:
	if _jobs.has(k):
		WorkerThreadPool.wait_for_task_completion(_jobs[k])
		_jobs.erase(k)

static func flush() -> void:
	for k in _jobs.keys():
		_finish(k)
