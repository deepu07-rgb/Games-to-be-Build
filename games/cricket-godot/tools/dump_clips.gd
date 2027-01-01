extends SceneTree
## Writes every clip as plain numbers, for ../cricket/tools/bake_grip.mjs, which works out how the bat face turns in them:
##   godot --headless --path . -s tools/dump_clips.gd -- clips.json
##   node ../cricket/tools/bake_grip.mjs clips.json scripts/anim/grip.gd

func _init() -> void:
	Grip.DATA.clear() # the clips as they were written
	Anims.define()
	var out := {}
	for name in Anims.CLIPS:
		var c: Clip = Anims.CLIPS[name]
		if c.loop:
			continue
		var n := roundi(c.dur / 0.005) + 1
		var l := []
		for i in n:
			var p := PackedFloat32Array()
			p.resize(Pose.NCH)
			c.sample(minf(c.dur, i * 0.005), p)
			for v in p:
				l.append(snappedf(v, 0.00001))
		out[name] = { "dur": c.dur, "tc": c.tc, "v": l }
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(out))
	quit()
