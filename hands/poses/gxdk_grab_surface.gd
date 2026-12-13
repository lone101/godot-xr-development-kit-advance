#-------------------------------------------------------------------------------
# gxdk_grab_surface.gd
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
class_name GXDKGrabSurface
extends RefCounted

## GXDK Grab Surface
##
## Surface of a grabbable object for [GXDKFingerPoseSolver]: the collision shapes
## ([CollisionShape3D]) of a [CollisionObject3D], with their global transform at the moment it is
## created. If the body moves, create another one with [method from_body].[br]
## Box, sphere, cylinder, capsule and convex shapes are measured with their signed distance
## (without physics, it works in the editor and headless; on a convex shape it is the distance to
## its farthest face plane, exact inside and on the faces and slightly short near the edges). The
## other shapes (triangles, height maps…) are queried from the physics engine with
## [method PhysicsDirectSpaceState3D.intersect_shape] and
## [method PhysicsDirectSpaceState3D.intersect_ray], filtering by this body: they only say whether
## a point touches or not, and need the body to be in a world.[br]
## [method from_meshes] measures the visible meshes instead of the collision shapes (what the "GXDK
## Grab Pose" dock does, KIT-35): each mesh is decomposed into convex pieces, measured like convex
## shapes. Nothing is added to the scene or to the physics world, and the game's collision shapes
## do not change.


#region Enums
## Shape kind.
enum ShapeKind { BOX, SPHERE, CYLINDER, CAPSULE, OTHER, CONVEX }
#endregion


#region Constants
## Distance [method get_distance] returns for a point far from the shapes that can only be
## queried through physics.
const FAR := 1.0
## Radius of the sphere a point is queried with through physics.
const PROBE_RADIUS := 0.001
#endregion


#region Static variables
# Convex pieces of each mesh already decomposed: Mesh instance id -> [[Shape3D, Transform3D]].
static var _hull_cache: Dictionary = {}
#endregion


#region Public variables
## Body the shapes come from.
var body: CollisionObject3D
#endregion


#region Private variables
# Each shape: [ShapeKind, global transform, inverse, sizes, scale, Shape3D]; a convex one adds
# [face planes, bounding sphere (centre, radius), AABB], all in its own space.
var _shapes: Array = []
var _probe: PhysicsShapeQueryParameters3D
var _probe_hits: PhysicsIntersectShapeResult3D
var _meshes := 0
#endregion


#region Public functions
## Creates the surface with the active [CollisionShape3D]s of [param p_body] (also those inside
## child nodes, except those of other [CollisionObject3D]s).
static func from_body(p_body: CollisionObject3D) -> GXDKGrabSurface:
	var s := GXDKGrabSurface.new()
	s.body = p_body
	if p_body:
		s._collect(p_body)
	return s


## Creates the surface with the visible meshes of [param p_body] instead of its collision shapes:
## every visible [MeshInstance3D] under it, except those inside other [CollisionObject3D]s and
## [GXDKGrabPoint]s (a hand preview). Each mesh is decomposed into convex pieces once (with
## [method MeshInstance3D.create_multiple_convex_collisions] on a temporary node outside the tree;
## a single convex hull if that gives nothing) and they are measured like convex shapes, without
## physics. Without visible meshes it is [method from_body].
static func from_meshes(p_body: CollisionObject3D) -> GXDKGrabSurface:
	var s := GXDKGrabSurface.new()
	s.body = p_body
	if p_body and p_body.is_inside_tree():
		s._collect_meshes(p_body)
	if s._shapes.is_empty():
		return from_body(p_body)
	return s


## Forgets the convex pieces [method from_meshes] keeps for each mesh (after editing a mesh, or
## when the editor plugin is disabled).
static func clear_mesh_cache() -> void:
	_hull_cache.clear()


## Number of meshes a [method from_meshes] surface was built from (0 with collision shapes).
func get_mesh_count() -> int:
	return _meshes


## Returns [code]true[/code] if there is no shape.
func is_empty() -> bool:
	return _shapes.is_empty()


## Returns [code]true[/code] if a shape can only be queried through physics.
func needs_physics() -> bool:
	for s: Array in _shapes:
		if s[0] == ShapeKind.OTHER:
			return true
	return false


## Signed distance (m) from [param point] (global) to the surface: negative inside. With shapes
## only queried through physics, it gives [code]-PROBE_RADIUS[/code] if it touches and
## [constant FAR] if not.
func get_distance(point: Vector3) -> float:
	var d := INF
	for s: Array in _shapes:
		var kind: int = s[0]
		if kind == ShapeKind.OTHER:
			if _probe_touches(point, PROBE_RADIUS):
				d = minf(d, -PROBE_RADIUS)
			else:
				d = minf(d, FAR)
			continue
		d = minf(d, _shape_sdf(s, (s[2] as Transform3D) * point) * float(s[4]))
	return d


## Returns [code]true[/code] if a point of [param points] (global) is closer than [param margin]
## to the surface (or inside).
func touches(points: PackedVector3Array, margin: float) -> bool:
	for s: Array in _shapes:
		var kind: int = s[0]
		if kind == ShapeKind.OTHER:
			for point in points:
				if _probe_touches(point, maxf(margin, PROBE_RADIUS)):
					return true
			continue
		var inv: Transform3D = s[2]
		var dims: Vector3 = s[3]
		var limit: float = margin / float(s[4])
		if kind == ShapeKind.CONVEX:
			for point in points:
				if _convex_below(s, inv * point, limit):
					return true
			continue
		for point in points:
			if _sdf(kind, inv * point, dims) < limit:
				return true
	return false


## Minimum signed distance from [param points] (global) to the surface.
func get_min_distance(points: PackedVector3Array) -> float:
	var d := INF
	for point in points:
		d = minf(d, get_distance(point))
	return d


## Outward normal at [param point] (global), near the surface. With shapes only queried through
## physics, it gives [constant Vector3.ZERO]: use [method intersect_ray]'s.
func get_normal(point: Vector3) -> Vector3:
	var h := 0.0001
	var g := Vector3(
		get_distance(point + Vector3(h, 0, 0)) - get_distance(point - Vector3(h, 0, 0)),
		get_distance(point + Vector3(0, h, 0)) - get_distance(point - Vector3(0, h, 0)),
		get_distance(point + Vector3(0, 0, h)) - get_distance(point - Vector3(0, 0, h)))
	if g.length_squared() < 1e-12 or absf(get_distance(point)) >= FAR:
		return Vector3.ZERO
	return g.normalized()


## First point of the surface on the segment from [param from] to [param to] (global):
## [code]{ "position": Vector3, "normal": Vector3 }[/code], or empty if it does not cross it.
func intersect_ray(from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var best_t := INF
	var length := from.distance_to(to)
	if length < 1e-6:
		return best
	var dir := (to - from) / length
	for s: Array in _shapes:
		var kind: int = s[0]
		if kind == ShapeKind.OTHER:
			continue
		var t := _trace(s, from, dir, length)
		if t < best_t:
			best_t = t
	if best_t < INF:
		var p := from + dir * best_t
		best = { "position": p, "normal": get_normal(p) }
	if needs_physics():
		var hit := _physics_ray(from, to)
		if not hit.is_empty() and from.distance_to(hit["position"]) < best_t:
			best = hit
	return best


## Box that wraps the shapes, in [member body]'s space.
func get_local_aabb() -> AABB:
	var aabb := AABB()
	var first := true
	if not body:
		return aabb
	var to_body := (body as Node3D).global_transform.affine_inverse()
	for s: Array in _shapes:
		var shape_aabb := _shape_aabb(s)
		for i in 8:
			var corner := to_body * ((s[1] as Transform3D) * shape_aabb.get_endpoint(i))
			if first:
				aabb = AABB(corner, Vector3.ZERO)
				first = false
			else:
				aabb = aabb.expand(corner)
	return aabb
#endregion


#region Private functions
func _collect_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionObject3D or child is GXDKGrabPoint:
			continue
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			if mi.mesh and mi.is_visible_in_tree():
				for piece: Array in _hulls(mi.mesh):
					_add_shape(piece[0], mi.global_transform * (piece[1] as Transform3D))
				_meshes += 1
		_collect_meshes(child)


# Convex pieces of [param mesh] ([Shape3D, transform in the mesh's space]), decomposed once.
static func _hulls(mesh: Mesh) -> Array:
	var key := mesh.get_instance_id()
	if _hull_cache.has(key):
		return _hull_cache[key]
	var out := []
	var settings := MeshConvexDecompositionSettings.new()
	settings.max_convex_hulls = 24
	settings.resolution = 100000
	settings.max_concavity = 0.0015
	settings.max_num_vertices_per_convex_hull = 64
	settings.min_volume_per_convex_hull = 0.000001
	var temp := MeshInstance3D.new()
	temp.mesh = mesh
	temp.create_multiple_convex_collisions(settings)
	for cs: CollisionShape3D in temp.find_children("*", "CollisionShape3D", true, false):
		if cs.shape:
			var xform := cs.transform
			var parent := cs.get_parent()
			while parent and parent != temp:
				xform = (parent as Node3D).transform * xform
				parent = parent.get_parent()
			out.append([cs.shape, xform])
	temp.free()
	if out.is_empty():
		var single := mesh.create_convex_shape(true, false)
		if single:
			out.append([single, Transform3D()])
	_hull_cache[key] = out
	return out


func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionObject3D:
			continue
		if child is CollisionShape3D:
			var cs: CollisionShape3D = child
			if not cs.disabled and cs.shape and cs.is_inside_tree():
				_add_shape(cs.shape, cs.global_transform)
		_collect(child)


func _add_shape(shape: Shape3D, xform: Transform3D) -> void:
	var kind := ShapeKind.OTHER
	var dims := Vector3.ZERO
	if shape is BoxShape3D:
		kind = ShapeKind.BOX
		dims = (shape as BoxShape3D).size * 0.5
	elif shape is SphereShape3D:
		kind = ShapeKind.SPHERE
		dims.x = (shape as SphereShape3D).radius
	elif shape is CylinderShape3D:
		kind = ShapeKind.CYLINDER
		dims = Vector3((shape as CylinderShape3D).radius, (shape as CylinderShape3D).height * 0.5, 0)
	elif shape is CapsuleShape3D:
		kind = ShapeKind.CAPSULE
		var r := (shape as CapsuleShape3D).radius
		dims = Vector3(r, maxf((shape as CapsuleShape3D).height * 0.5 - r, 0.0), 0)
	var extra := []
	if shape is ConvexPolygonShape3D:
		extra = _convex_data(shape as ConvexPolygonShape3D)
		if not extra.is_empty():
			kind = ShapeKind.CONVEX
	var scale := xform.basis.get_scale()
	var entry := [kind, xform, xform.affine_inverse(), dims, (scale.x + scale.y + scale.z) / 3.0,
		shape]
	entry.append_array(extra)
	_shapes.append(entry)


# Face planes (outwards), bounding sphere and AABB of a convex shape, from the triangles of its
# debug mesh; empty if it has none.
static func _convex_data(shape: ConvexPolygonShape3D) -> Array:
	var points := shape.points
	if points.size() < 4:
		return []
	var aabb := AABB(points[0], Vector3.ZERO)
	var centre := Vector3.ZERO
	for p in points:
		aabb = aabb.expand(p)
		centre += p
	centre /= points.size()
	var radius := 0.0
	for p in points:
		radius = maxf(radius, centre.distance_to(p))
	var planes: Array[Plane] = []
	var mesh := shape.get_debug_mesh()
	for i in (mesh.get_surface_count() if mesh else 0):
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] \
			else PackedInt32Array()
		var count := index.size() if not index.is_empty() else verts.size()
		for t in range(0, count - 2, 3):
			var a := verts[index[t] if not index.is_empty() else t]
			var b := verts[index[t + 1] if not index.is_empty() else t + 1]
			var c := verts[index[t + 2] if not index.is_empty() else t + 2]
			var n := (b - a).cross(c - a)
			if n.length_squared() < 1e-14:
				continue
			var plane := Plane(n.normalized(), a)
			if plane.distance_to(centre) > 0.0:
				plane = -plane
			var known := false
			for q in planes:
				if q.normal.dot(plane.normal) > 0.9999 and absf(q.d - plane.d) < 1e-5:
					known = true
					break
			if not known:
				planes.append(plane)
	if planes.size() < 4:
		return []
	return [planes, Vector4(centre.x, centre.y, centre.z, radius), aabb]


# Signed distance in the shape's own space (not scaled).
static func _shape_sdf(s: Array, p: Vector3) -> float:
	var kind: int = s[0]
	if kind != ShapeKind.CONVEX:
		return _sdf(kind, p, s[3])
	var d := -INF
	for plane: Plane in s[6]:
		d = maxf(d, plane.distance_to(p))
	return d


# true if the convex shape [param s] is closer than [param limit] to [param p] (its own space).
static func _convex_below(s: Array, p: Vector3, limit: float) -> bool:
	var sphere: Vector4 = s[7]
	if p.distance_to(Vector3(sphere.x, sphere.y, sphere.z)) - sphere.w >= limit:
		return false
	for plane: Plane in s[6]:
		if plane.distance_to(p) >= limit:
			return false
	return true


static func _sdf(kind: int, p: Vector3, dims: Vector3) -> float:
	match kind:
		ShapeKind.BOX:
			var q := p.abs() - dims
			return q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)
		ShapeKind.SPHERE:
			return p.length() - dims.x
		ShapeKind.CYLINDER:
			var d := Vector2(Vector2(p.x, p.z).length() - dims.x, absf(p.y) - dims.y)
			return minf(maxf(d.x, d.y), 0.0) + d.max(Vector2.ZERO).length()
		ShapeKind.CAPSULE:
			return Vector3(p.x, p.y - clampf(p.y, -dims.y, dims.y), p.z).length() - dims.x
	return INF


# March by the signed distance (sphere tracing) in a shape; INF if it does not cross it.
static func _trace(s: Array, from: Vector3, dir: Vector3, length: float) -> float:
	var inv: Transform3D = s[2]
	var scale: float = s[4]
	var t := 0.0
	for i in 512:
		var d := _shape_sdf(s, inv * (from + dir * t)) * scale
		if d < 0.00002:
			return t
		t += maxf(d, 0.00002)
		if t > length:
			break
	return INF


func _shape_aabb(s: Array) -> AABB:
	var dims: Vector3 = s[3]
	match int(s[0]):
		ShapeKind.BOX:
			return AABB(-dims, dims * 2.0)
		ShapeKind.SPHERE:
			return AABB(-Vector3.ONE * dims.x, Vector3.ONE * dims.x * 2.0)
		ShapeKind.CYLINDER:
			return AABB(Vector3(-dims.x, -dims.y, -dims.x), Vector3(dims.x, dims.y, dims.x) * 2.0)
		ShapeKind.CAPSULE:
			var e := Vector3(dims.x, dims.y + dims.x, dims.x)
			return AABB(-e, e * 2.0)
		ShapeKind.CONVEX:
			return s[8]
	var shape: Shape3D = s[5]
	var mesh := shape.get_debug_mesh()
	return mesh.get_aabb() if mesh else AABB()


func _space() -> PhysicsDirectSpaceState3D:
	if not body or not body.is_inside_tree():
		return null
	var world := (body as Node3D).get_world_3d()
	return world.direct_space_state if world else null


func _probe_touches(point: Vector3, radius: float) -> bool:
	var space := _space()
	if not space:
		return false
	if not _probe:
		_probe = PhysicsShapeQueryParameters3D.new()
		_probe.shape = SphereShape3D.new()
		_probe.collision_mask = body.collision_layer
		_probe.collide_with_areas = body is Area3D
	(_probe.shape as SphereShape3D).radius = radius
	_probe.transform = Transform3D(Basis(), point)
	if not _probe_hits:
		_probe_hits = PhysicsIntersectShapeResult3D.new()
		_probe_hits.max_intersections = 8
	# Looks for the body among the results; since Godot 4.8 Jolt gives one result per concave
	# shape (not per triangle), so a nearby mesh no longer fills the 8 slots.
	space.intersect_shape_into(_probe, _probe_hits)
	var rid := body.get_rid()
	for i in _probe_hits.get_intersection_count():
		if _probe_hits.get_collider_rid(i) == rid:
			return true
	return false


func _physics_ray(from: Vector3, to: Vector3) -> Dictionary:
	var space := _space()
	if not space:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, body.collision_layer)
	query.collide_with_areas = body is Area3D
	var exclude: Array[RID] = []
	var hit := PhysicsIntersectRayResult3D.new()
	for i in 8:
		query.exclude = exclude
		if not space.intersect_ray_into(query, hit):
			return {}
		if hit.collider_rid == body.get_rid():
			return { "position": hit.position, "normal": hit.normal }
		exclude.append(hit.collider_rid)
	return {}
#endregion
