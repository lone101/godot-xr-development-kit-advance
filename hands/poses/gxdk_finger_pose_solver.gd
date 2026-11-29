#-------------------------------------------------------------------------------
# gxdk_finger_pose_solver.gd
#-------------------------------------------------------------------------------
# MIT License
#
# Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#-------------------------------------------------------------------------------

@tool
class_name GXDKFingerPoseSolver
extends RefCounted

## GXDK Finger Pose Solver
##
## Calculador de la pose de agarre de una mano de GXDK (los glTF de [code]hands/gltf/[/code])
## sobre un objeto ([GXDKGrabSurface]). Trabaja en el espacio de un [GXDKGrabPoint]: el del hueso
## [code]MiddleMetacarpal[/code] orientado a Godot, que es donde [GXDKPickup] pone la mano al coger.
## Ahí la palma mira a +X en la mano izquierda y a -X en la derecha, y los dedos van hacia -Z.[br]
## - [method place_on_surface]: coloca la palma sobre un punto de la superficie, alineada con su
##   normal y con los nudillos a lo largo de lo más largo del objeto, sin que la palma lo atraviese.
## - [method solve]: cierra cada dedo desde abierto, falange a falange, hasta que su piel toca la
##   superficie (a [member contact_margin]); la falange que toca se para y las siguientes siguen
##   cerrando. Devuelve un [GXDKFingerPoses] con los cinco dedos activos, que aplica tal cual
##   [GXDKFingerPosesModifier3D] (misma cuenta de giros).[br]
## Las testing usan la piel de la malla de la mano (vértices con sus pesos), así que «tocar» es que
## la malla visible llega a la superficie, no una cápsula aproximada.


#region Enums
## Dedo.
enum Finger { THUMB, INDEX, MIDDLE, RING, LITTLE }
#endregion


#region Constants
## Escena de la mano izquierda de GXDK.
const LEFT_HAND_SCENE := "res://addons/godot-xr-development-kit/hands/gltf/LeftHandHumanoid.gltf"
## Escena de la mano derecha de GXDK.
const RIGHT_HAND_SCENE := \
	"res://addons/godot-xr-development-kit/hands/gltf/RightHandHumanoid.gltf"
## Nombre de cada dedo en los huesos.
const FINGER_NAMES: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]
## Huesos de cada dedo que se giran, de la base a la punta.
const CHAIN_BONES: Array = [
	["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"],
	["IndexProximal", "IndexIntermediate", "IndexDistal"],
	["MiddleProximal", "MiddleIntermediate", "MiddleDistal"],
	["RingProximal", "RingIntermediate", "RingDistal"],
	["LittleProximal", "LittleIntermediate", "LittleDistal"],
]
## Propiedades de [GXDKFingerPoses] con el cierre de cada falange (de la base a la punta).
const CURL_PROPERTIES: Array = [
	["thumb_metacarpal_curl", "thumb_proximal_curl", "thumb_distal_curl"],
	["index_proximal_curl", "index_intermediate_curl", "index_distal_curl"],
	["middle_proximal_curl", "middle_intermediate_curl", "middle_distal_curl"],
	["ring_proximal_curl", "ring_intermediate_curl", "ring_distal_curl"],
	["little_proximal_curl", "little_intermediate_curl", "little_distal_curl"],
]
## Propiedades de [GXDKFingerPoses] con la separación de cada dedo.
const SPREAD_PROPERTIES: Array[String] = [
	"thumb_spread", "index_spread", "middle_spread", "ring_spread", "little_spread"]
## Propiedades de [GXDKFingerPoses] que activan cada dedo.
const ENABLED_PROPERTIES: Array[String] = [
	"thumb_enabled", "index_enabled", "middle_enabled", "ring_enabled", "little_enabled"]
## Distancia (m) del metacarpiano a la parte de la palma que se apoya en el objeto, hacia los
## dedos.
const GRIP_DEPTH := 0.055
## Huesos de la palma (no se giran).
const PALM_BONES: Array[String] = [
	"Hand", "IndexMetacarpal", "MiddleMetacarpal", "RingMetacarpal", "LittleMetacarpal"]
#endregion


#region Static variables
# Datos de la malla de cada mano, leídos una vez.
static var _cache: Dictionary = {}
#endregion


#region Public variables
## Mano: 0 izquierda, 1 derecha.
var hand: int = 0
## Hueco (m) que queda entre la piel de cada falange y la superficie al pararse. Negativo, se hunde
## (objetos blandos).
var contact_margin: float = 0.001
## Hueco (m) entre la palma y la superficie al colocarla con [method place_on_surface].
var palm_clearance: float = 0.004
## Paso (radianes) con el que se cierra cada articulación antes de afinar el contacto.
var step: float = deg_to_rad(2.0)
## Cierre mínimo (abierto) de cada articulación, en radianes. Índice 0 para el pulgar y 1 para
## los demás dedos. En los dedos: x base, y medio, z punta. En el pulgar: x su separación
## ([code]thumb_spread[/code], que en las manos de GXDK lo dobla hacia la palma), y base
## ([code]thumb_proximal_curl[/code]) y z punta ([code]thumb_distal_curl[/code]); su
## [code]thumb_metacarpal_curl[/code] (lo lleva hacia los dedos) no se calcula: ver
## [member thumb_opposition].
var min_curl: Array[Vector3] = [Vector3(deg_to_rad(-20.0), 0.0, 0.0),
	Vector3(deg_to_rad(-10.0), 0.0, 0.0)]
## Cierre máximo de cada articulación (como [member min_curl]).
var max_curl: Array[Vector3] = [
	Vector3(deg_to_rad(20.0), deg_to_rad(60.0), deg_to_rad(80.0)),
	Vector3(deg_to_rad(90.0), deg_to_rad(90.0), deg_to_rad(80.0))]
## Desde dónde empieza a cerrar cada dedo (como [member min_curl]): el pulgar, del todo abierto.
var start_curl: Array[Vector3] = [Vector3(deg_to_rad(-20.0), 0.0, 0.0), Vector3.ZERO]
## Cuánto cierra cada articulación por paso, relativo (como [member min_curl]).
var curl_rate: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.0, 0.75)]
## Giro del pulgar hacia los dedos ([code]thumb_metacarpal_curl[/code]) con el que cierra, si las
## poses de partida de [method solve] no traen el pulgar.
var thumb_opposition: float = deg_to_rad(20.0)
#endregion


#region Private variables
var _names: PackedStringArray = []
var _parents: PackedInt32Array = []
var _rests: Array[Transform3D] = []
# Poses globales actuales (espacio del punto de agarre) de cada hueso.
var _globals: Array[Transform3D] = []
var _rest_globals: Array[Transform3D] = []
var _chains: Array = []
# Piel: por vértice, 4 influencias (hueso, peso y vértice en el espacio del hueso).
var _skin_bones: PackedInt32Array = []
var _skin_weights: PackedFloat32Array = []
var _skin_points: PackedVector3Array = []
# Vértices de cada falange (dedo * 3 + falange) y de la palma.
var _segments: Array[PackedInt32Array] = []
var _palm: PackedInt32Array = []
var _palm_point: Vector3
var _report: Array[Dictionary] = []
#endregion


#region Public functions
## Crea un calculador para la mano [param p_hand] (0 izquierda, 1 derecha). Los datos de la malla
## se leen una vez por mano.
static func create(p_hand: int) -> GXDKFingerPoseSolver:
	var s := GXDKFingerPoseSolver.new()
	s.hand = p_hand
	if not _cache.has(p_hand):
		_cache[p_hand] = s._read_hand(LEFT_HAND_SCENE if p_hand == 0 else RIGHT_HAND_SCENE)
	s._apply_data(_cache[p_hand])
	return s


## Devuelve [code]true[/code] si se pudo leer la malla de la mano.
func is_valid() -> bool:
	return not _skin_points.is_empty()


## Dirección hacia la que mira la palma, en el espacio del punto de agarre.
func get_palm_normal() -> Vector3:
	return Vector3(1.0 if hand == 0 else -1.0, 0.0, 0.0)


## Centro de la piel de la palma, en el espacio del punto de agarre.
func get_palm_point() -> Vector3:
	return _palm_point


## Transform global del punto de agarre que apoya la palma en [param point] (global) de
## [param surface], mirando contra [param normal]. Los nudillos van a lo largo de lo más largo del
## objeto en ese plano; si no hay un lado claramente más largo, se conserva el giro de
## [param reference] (por ejemplo, el del punto de agarre actual). El pulgar queda hacia donde
## apunta la Y de [param reference]. Si la palma atraviesa el objeto, se aparta por la normal.
func place_on_surface(surface: GXDKGrabSurface, point: Vector3, normal: Vector3,
		reference: Basis) -> Transform3D:
	var n := normal.normalized()
	var ref := reference.orthonormalized()
	var y := _knuckle_axis(surface, n, ref)
	var x := -n * get_palm_normal().x
	var b := Basis(x, y, x.cross(y)).orthonormalized()
	var t := Transform3D(b, point + n * palm_clearance - b * _palm_point)
	_reset_pose()
	for i in 50:
		if not surface.touches(_points(_palm, t), palm_clearance * 0.5):
			break
		t.origin += n * 0.002
	return t


## Cierra los dedos sobre [param surface] con la mano en [param hand_transform] (global, el del
## punto de agarre). Conserva la separación de [param base] (si hay) y devuelve unas poses nuevas
## con los cinco dedos activos. [method get_report] dice qué tocó cada dedo.
func solve(surface: GXDKGrabSurface, hand_transform: Transform3D,
		base: GXDKFingerPoses = null) -> GXDKFingerPoses:
	var poses := GXDKFingerPoses.new()
	_report.clear()
	_reset_pose()
	for f in 5:
		var fixed := 0.0
		if f == Finger.THUMB:
			fixed = base.thumb_metacarpal_curl if base and base.thumb_enabled else thumb_opposition
		elif base and base.get(ENABLED_PROPERTIES[f]):
			fixed = base.get(SPREAD_PROPERTIES[f])
		var r := _close_finger(f, surface, hand_transform, fixed)
		_store(poses, f, r["curl"], fixed)
		_report.append(r)
	return poses


## Resultado del último [method solve], un diccionario por dedo: [code]curl[/code] (Vector3, como
## [member min_curl]),
## [code]touching[/code] (falanges que tocan, de la base a la punta),
## [code]penetrating[/code] ([code]true[/code] si ya atravesaba el objeto abierto) y
## [code]distance[/code] (hueco mínimo final, m).
func get_report() -> Array[Dictionary]:
	return _report


## Hueco mínimo (m, negativo si atraviesa) de cada dedo y de la palma (índice 5) con la mano en
## [param hand_transform] y las poses [param poses] (sin poses, en reposo). Con formas que solo
## consulta a la física, [constant GXDKGrabSurface.FAR] o [code]-PROBE_RADIUS[/code].
func get_distances(surface: GXDKGrabSurface, hand_transform: Transform3D,
		poses: GXDKFingerPoses = null) -> PackedFloat32Array:
	_set_pose(poses)
	var out := PackedFloat32Array()
	for f in 5:
		var idx := PackedInt32Array()
		for j in 3:
			idx.append_array(_segments[f * 3 + j])
		out.append(surface.get_min_distance(_points(idx, hand_transform)))
	out.append(surface.get_min_distance(_points(_palm, hand_transform)))
	return out


## Piel de la mano entera (vértices globales) con la mano en [param hand_transform] y las poses
## [param poses].
func get_skin(hand_transform: Transform3D, poses: GXDKFingerPoses = null) -> PackedVector3Array:
	_set_pose(poses)
	var idx := PackedInt32Array()
	idx.resize(_skin_points.size() / 4)
	for i in idx.size():
		idx[i] = i
	return _points(idx, hand_transform)


## Posición global de un hueso (por ejemplo [code]"IndexTip"[/code], sin el prefijo de la mano)
## con la mano en [param hand_transform] y las poses [param poses].
func get_bone_position(bone: String, hand_transform: Transform3D,
		poses: GXDKFingerPoses = null) -> Vector3:
	_set_pose(poses)
	var i := _names.find(("Left" if hand == 0 else "Right") + bone)
	return hand_transform * _globals[i].origin if i >= 0 else hand_transform.origin


## Transform del punto de agarre de la otra mano que coge el objeto en espejo: refleja
## [param grab_transform] (en el espacio del objeto) en el plano X = 0 del objeto. Las manos de
## GXDK son simétricas en la X del punto de agarre, así que las mismas poses valen.
static func mirror_transform(grab_transform: Transform3D) -> Transform3D:
	var s := Basis.from_scale(Vector3(-1, 1, 1))
	return Transform3D(s * grab_transform.basis * s, s * grab_transform.origin)
#endregion


#region Private functions
func _read_hand(path: String) -> Dictionary:
	var data := {}
	var scene := load(path) as PackedScene
	if not scene:
		push_error("GXDKFingerPoseSolver: can't load %s" % path)
		return data
	var root := scene.instantiate() as Node3D
	var skels := root.find_children("*", "Skeleton3D", true, false)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if skels.is_empty() or meshes.is_empty():
		root.free()
		return data
	var sk := skels[0] as Skeleton3D
	var prefix := "Left" if path == LEFT_HAND_SCENE else "Right"
	var orient := Basis.from_euler(Vector3(0.5 * PI, 0.5 * -PI, 0.0)) if prefix == "Left" \
		else Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))
	var mm := sk.find_bone(prefix + "MiddleMetacarpal")
	var to_frame := (sk.get_bone_global_rest(mm) * Transform3D(orient, Vector3())).affine_inverse()
	var names := PackedStringArray()
	var parents := PackedInt32Array()
	var rests: Array[Transform3D] = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
		parents.append(sk.get_bone_parent(i))
		rests.append(sk.get_bone_rest(i))
	data["names"] = names
	data["parents"] = parents
	data["rests"] = rests
	data["to_frame"] = to_frame
	var mi := meshes[0] as MeshInstance3D
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(verts.size(), 1)
	var skin := mi.skin
	var bind_bone := PackedInt32Array()
	var bind_pose: Array[Transform3D] = []
	for k in skin.get_bind_count():
		var b := skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(k))
		bind_bone.append(b)
		bind_pose.append(skin.get_bind_pose(k))
	var sb := PackedInt32Array()
	var sw := PackedFloat32Array()
	var sp := PackedVector3Array()
	for v in verts.size():
		# Las 4 influencias de más peso.
		for k in 4:
			if k < per:
				var bind := bones[v * per + k]
				sb.append(bind_bone[bind])
				sw.append(weights[v * per + k])
				sp.append(bind_pose[bind] * verts[v])
			else:
				sb.append(0)
				sw.append(0.0)
				sp.append(Vector3.ZERO)
	data["skin_bones"] = sb
	data["skin_weights"] = sw
	data["skin_points"] = sp
	root.free()
	return data


func _apply_data(data: Dictionary) -> void:
	if data.is_empty():
		return
	_names = data["names"]
	_parents = data["parents"]
	_rests = data["rests"]
	_skin_bones = data["skin_bones"]
	_skin_weights = data["skin_weights"]
	_skin_points = data["skin_points"]
	var to_frame: Transform3D = data["to_frame"]
	var prefix := "Left" if hand == 0 else "Right"
	# Poses globales de reposo, ya en el espacio del punto de agarre.
	_rest_globals.clear()
	for i in _rests.size():
		var p := _parents[i]
		_rest_globals.append((_rest_globals[p] if p >= 0 else to_frame) * _rests[i])
	_globals = _rest_globals.duplicate()
	_chains.clear()
	for f in 5:
		var chain := PackedInt32Array()
		for b: String in CHAIN_BONES[f]:
			chain.append(_names.find(prefix + b))
		_chains.append(chain)
	# Cada vértice va con el hueso que más pesa en él; la punta, con la última falange.
	var owner_of := {}
	for f in 5:
		for j in 3:
			owner_of[_chains[f][j]] = f * 3 + j
		var tip := _names.find(prefix + FINGER_NAMES[f] + "Tip")
		if tip >= 0:
			owner_of[tip] = f * 3 + 2
	var palm_bones := []
	for b: String in PALM_BONES:
		palm_bones.append(_names.find(prefix + b))
	_segments.clear()
	for i in 15:
		_segments.append(PackedInt32Array())
	_palm = PackedInt32Array()
	for v in _skin_points.size() / 4:
		var best := 0
		for k in 4:
			if _skin_weights[v * 4 + k] > _skin_weights[v * 4 + best]:
				best = k
		var bone := _skin_bones[v * 4 + best]
		if owner_of.has(bone):
			_segments[owner_of[bone]].append(v)
		elif bone in palm_bones:
			_palm.append(v)
	_palm_point = _find_palm_point()


# Punto de la palma que se apoya en el objeto: en la línea del corazón, a [constant GRIP_DEPTH]
# del metacarpiano (cerca de la base de los dedos, como el detection_offset de GXDKPickup), sobre
# la piel que más sale hacia donde mira la palma en esa franja.
func _find_palm_point() -> Vector3:
	var side := get_palm_normal().x
	var top := -INF
	for p in _points(_palm, Transform3D()):
		if absf(p.z + GRIP_DEPTH) < 0.02 and absf(p.y) < 0.03:
			top = maxf(top, p.x * side)
	if top == -INF:
		return Vector3(0.0, 0.0, -GRIP_DEPTH)
	return Vector3(top * side, 0.0, -GRIP_DEPTH)


func _knuckle_axis(surface: GXDKGrabSurface, n: Vector3, ref: Basis) -> Vector3:
	var ref_y := (ref.y - n * n.dot(ref.y))
	if ref_y.length_squared() < 1e-6:
		ref_y = ref.z - n * n.dot(ref.z)
	ref_y = ref_y.normalized()
	var axis := Vector3.ZERO
	if surface.body:
		var aabb := surface.get_local_aabb()
		var b := (surface.body as Node3D).global_basis.orthonormalized()
		# Medida de cada eje del objeto en el plano de la palma.
		var best := -1.0
		var second := -1.0
		var best_axis := Vector3.ZERO
		for a in 3:
			var dir: Vector3 = b[a]
			var proj := dir - n * n.dot(dir)
			var extent := aabb.size[a] * proj.length()
			if extent > best:
				second = best
				best = extent
				best_axis = proj
			elif extent > second:
				second = extent
		if best > 1.25 * maxf(second, 0.0) and best_axis.length_squared() > 1e-6:
			axis = best_axis.normalized()
	if axis == Vector3.ZERO:
		axis = ref_y
	if axis.dot(ref_y) < 0.0:
		axis = -axis
	return axis


func _reset_pose() -> void:
	for i in _globals.size():
		_globals[i] = _rest_globals[i]


func _set_pose(poses: GXDKFingerPoses) -> void:
	_reset_pose()
	if not poses:
		return
	for f in 5:
		if not poses.get(ENABLED_PROPERTIES[f]):
			continue
		var c := Vector3(poses.get(CURL_PROPERTIES[f][0]), poses.get(CURL_PROPERTIES[f][1]),
			poses.get(CURL_PROPERTIES[f][2]))
		var spread: float = poses.get(SPREAD_PROPERTIES[f])
		if f == Finger.THUMB:
			_pose_finger(f, Vector3(spread, c.y, c.z), c.x)
		else:
			_pose_finger(f, c, spread)


# Guarda en poses los grados de libertad a de un dedo (ver min_curl) y su valor fijo.
func _store(poses: GXDKFingerPoses, f: int, a: Vector3, fixed: float) -> void:
	poses.set(ENABLED_PROPERTIES[f], true)
	if f == Finger.THUMB:
		poses.thumb_spread = a.x
		poses.thumb_metacarpal_curl = fixed
		poses.thumb_proximal_curl = a.y
		poses.thumb_distal_curl = a.z
		return
	poses.set(SPREAD_PROPERTIES[f], fixed)
	for j in 3:
		poses.set(CURL_PROPERTIES[f][j], a[j])


# Gira las falanges de un dedo como GXDKFingerPosesModifier3D y recalcula sus poses globales
# (y las de su punta). a son sus grados de libertad (ver min_curl) y fixed, la separación en los
# dedos o el giro hacia los dedos en el pulgar.
func _pose_finger(f: int, a: Vector3, fixed: float) -> void:
	var side := 1.0 if hand == 1 else -1.0
	var chain: PackedInt32Array = _chains[f]
	var spread := a.x if f == Finger.THUMB else fixed
	var curl := Vector3(fixed, a.y, a.z) if f == Finger.THUMB else a
	for j in 3:
		var bone := chain[j]
		var rest := _rests[bone]
		var basis := rest.basis
		if f == Finger.THUMB and j == 0:
			basis = basis.rotated(Vector3(1.0, 0.0, 0.0), spread)
			basis = basis.rotated(Vector3(0.0, 0.0, 1.0), curl[j] * side)
		elif j == 0:
			basis = basis.rotated(Vector3(0.0, 0.0, 1.0), spread * side)
			basis = basis.rotated(Vector3(1.0, 0.0, 0.0), curl[j])
		else:
			basis = basis.rotated(Vector3(1.0, 0.0, 0.0), curl[j])
		_globals[bone] = _globals[_parents[bone]] * Transform3D(basis, rest.origin)
	# Hijos de la última falange (la punta).
	for i in _globals.size():
		if _parents[i] == chain[2]:
			_globals[i] = _globals[chain[2]] * _rests[i]


func _points(idx: PackedInt32Array, xform: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(idx.size())
	for n in idx.size():
		var v := idx[n] * 4
		var p := Vector3.ZERO
		for k in 4:
			var w := _skin_weights[v + k]
			if w > 0.0:
				p += w * (_globals[_skin_bones[v + k]] * _skin_points[v + k])
		out[n] = xform * p
	return out


# Primera falange (desde from_segment) que toca la superficie, o -1.
func _first_hit(f: int, surface: GXDKGrabSurface, xform: Transform3D, a: Vector3,
		fixed: float, from_segment: int) -> int:
	_pose_finger(f, a, fixed)
	for j in range(from_segment, 3):
		if surface.touches(_points(_segments[f * 3 + j], xform), contact_margin):
			return j
	return -1


func _close_finger(f: int, surface: GXDKGrabSurface, xform: Transform3D,
		fixed: float) -> Dictionary:
	var row := 0 if f == Finger.THUMB else 1
	var lo := min_curl[row]
	var hi := max_curl[row]
	var rate := curl_rate[row]
	var a := start_curl[row].clamp(lo, hi)
	var r := { "curl": a, "touching": [false, false, false], "penetrating": false }
	if _first_hit(f, surface, xform, a, fixed, 0) >= 0:
		a = lo
		if _first_hit(f, surface, xform, a, fixed, 0) >= 0:
			r["penetrating"] = true
			r["curl"] = a
			r["distance"] = _finger_distance(f, surface, xform, a, fixed)
			return r
	var active := [true, true, true]
	for guard in 400:
		var first := active.find(true)
		if first < 0:
			break
		var cand := a
		for j in 3:
			if active[j]:
				cand[j] = minf(a[j] + step * rate[j], hi[j])
		if cand.is_equal_approx(a):
			break
		var hit := _first_hit(f, surface, xform, cand, fixed, first)
		if hit < 0:
			a = cand
			for j in 3:
				if active[j] and a[j] >= hi[j] - 1e-6:
					active[j] = false
			continue
		# Afina el contacto entre la pose libre y la que toca.
		var t0 := 0.0
		var t1 := 1.0
		for i in 8:
			var tm := (t0 + t1) * 0.5
			if _first_hit(f, surface, xform, a.lerp(cand, tm), fixed, first) < 0:
				t0 = tm
			else:
				t1 = tm
		a = a.lerp(cand, t0)
		for j in hit + 1:
			active[j] = false
		r["touching"][hit] = true
	r["curl"] = a
	r["distance"] = _finger_distance(f, surface, xform, a, fixed)
	return r


func _finger_distance(f: int, surface: GXDKGrabSurface, xform: Transform3D, a: Vector3,
		fixed: float) -> float:
	_pose_finger(f, a, fixed)
	var idx := PackedInt32Array()
	for j in 3:
		idx.append_array(_segments[f * 3 + j])
	return surface.get_min_distance(_points(idx, xform))
#endregion
