@tool
class_name PlayerModel
extends Resource
## The shared body: every clothing and equipment part, plus the measurements the rig needs.
## Built from the Blender model by tools/build_player.gd.

const KIT := {
	"fielder": "head,neck,arms,hands,eyes,shirt,trousers,shoes",
	"batter": "head,neck,arms,eyes,shirt,trousers,shoes,helmet,padsBat,glovesBat",
	"keeper": "head,neck,arms,eyes,shirt,trousers,shoes,padsKeep,glovesKeep",
	"far": "lo_head,lo_neck,lo_arms,lo_hands,lo_shirt,lo_trousers,lo_shoes",
}

@export var bones: Array = []        ## { name, parent, off, head }
@export var parts: Dictionary = {}   ## name -> packed arrays
@export var limb: Dictionary = {}    ## l / r -> lengths and rest rotations
@export var points: Dictionary = {}
@export var head_c := Vector3.ZERO

var bi := {}
var mirror := PackedInt32Array()
var parent := PackedInt32Array()
var off := PackedVector3Array()
var skin := Skin.new()
var _cache := {}

func prepare() -> void:
	if bi:
		return
	for i in bones.size():
		bi[bones[i].name] = i
		parent.append(bones[i].parent)
		off.append(bones[i].off)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -bones[i].head))
	for b in bones:
		var n: String = b.name
		mirror.append(bi[n.left(-1) + ("r" if n.ends_with("_l") else "l")] if n.ends_with("_l") or n.ends_with("_r") else bi[n])

## One mesh for a whole outfit. Everything solid is one draw call; loose hair, named after a "/", is a second one.
## build: 0 regular, 1 stocky, 2 slim. face: one of seven heads.
func mesh(kind: String, build := 0, face := 0) -> ArrayMesh:
	var key := "%s|%d|%d" % [kind, build, face]
	if _cache.has(key):
		return _cache[key]
	var out := ArrayMesh.new()
	for list in kind.split("/"):
		_surface(out, list.split(","), build, face)
	out.custom_aabb = AABB(Vector3(-2.2, -0.2, -2.2), Vector3(4.4, 3.2, 4.4))
	if _cache.size() > 120:
		_cache.erase(_cache.keys()[0])
	_cache[key] = out
	return out

func _surface(out: ArrayMesh, names: PackedStringArray, build: int, face: int) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var tan := PackedFloat32Array()
	var uv := PackedVector2Array()
	var rest := PackedFloat32Array()
	var shade := PackedFloat32Array()
	var bone := PackedInt32Array()
	var weight := PackedFloat32Array()
	var idx := PackedInt32Array()
	for name in names:
		var m: Dictionary = parts[name]
		var base := p.size()
		p.append_array(m["p%d" % build])
		n.append_array(m.n)
		if m.has("face"):
			var d: PackedVector3Array = m.face[face]
			for i in d.size():
				p[base + i] += d[i]
			if m.has("face_n"):
				var e: PackedVector3Array = m.face_n[face]
				for i in e.size():
					n[base + i] = (n[base + i] + e[i]).normalized()
		tan.append_array(m.tan)
		uv.append_array(m.uv)
		rest.append_array(m["rest%d" % build])
		shade.append_array(m.shade)
		bone.append_array(m.bones)
		weight.append_array(m.weights)
		var k := idx.size()
		idx.append_array(m.i)
		if base:
			for j in range(k, idx.size()):
				idx[j] += base
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TANGENT] = tan
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_CUSTOM0] = rest
	a[Mesh.ARRAY_CUSTOM1] = shade
	a[Mesh.ARRAY_BONES] = bone
	a[Mesh.ARRAY_WEIGHTS] = weight
	a[Mesh.ARRAY_INDEX] = idx
	var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
