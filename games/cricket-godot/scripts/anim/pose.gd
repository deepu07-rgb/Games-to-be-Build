class_name Pose
extends RefCounted
## A pose is a flat array of channels: hips, spine, head, hands, feet and bat. The rig turns it into bone rotations.

## channel name: [first index, count]
const CH := {
	"hip": [0, 3], "hipR": [3, 3], "sp": [6, 3], "hd": [9, 3], "lh": [12, 3], "rh": [15, 3], "le": [18, 3],
	"re": [21, 3], "lf": [24, 3], "rf": [27, 3], "lfr": [30, 2], "rfr": [32, 2], "bat": [34, 3], "bd": [37, 3],
	"bf": [40, 3], "gl": [43, 1], "gr": [44, 1], "lc": [45, 1], "rc": [46, 1], "hsl": [47, 1], "hsr": [48, 1],
	"kn": [49, 2], "lw": [51, 2], "rw": [53, 2], "ptl": [55, 1], "ptr": [56, 1],
}
const NCH := 57
static var REST := _rest()

static func set_pose(p: PackedFloat32Array, o: Dictionary) -> PackedFloat32Array:
	for k in o:
		var c: Array = CH[k]
		var v = o[k]
		if c[1] == 1:
			p[c[0]] = v
		else:
			for i in mini(c[1], v.size()):
				if v[i] != null:
					p[c[0] + i] = v[i]
	return p

static func pose(o: Dictionary) -> PackedFloat32Array:
	return set_pose(REST.duplicate(), o)

static func _rest() -> PackedFloat32Array:
	var p := PackedFloat32Array()
	p.resize(NCH)
	return set_pose(p, {
		"hip": [0, 0.912, 0], "hipR": [0, 0, 0], "sp": [0, 0.02, 0], "hd": [0, 0, 0], "lh": [0.27, 0.80, 0.06],
		"rh": [-0.27, 0.80, 0.06], "le": [0.5, -0.1, -1], "re": [-0.5, -0.1, -1], "lf": [0.11, 0, 0.08],
		"rf": [-0.11, 0, 0.08], "lfr": [0.12, 0], "rfr": [-0.12, 0], "bat": [-0.2, 0.8, 0.2], "bd": [0, -1, 0],
		"bf": [0, 0, 1], "lc": 0.35, "rc": 0.35,
	})
