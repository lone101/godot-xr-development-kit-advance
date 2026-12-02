#-------------------------------------------------------------------------------
# gxdk_highlight.gd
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

class_name GXDKHighlight
extends Object

## One owner for the highlight overlay of meshes.
##
## [GXDKPickup], [GXDKLongReach] and [GXDKCues] highlight meshes through their
## [member GeometryInstance3D.material_overlay]. Each one asks for its material here instead of
## writing the overlay: per mesh, the last request still active wins, and when the last one is
## withdrawn the mesh gets back the overlay it had before. So one highlight never restores another
## one's material, or wipes it, when they overlap on the same mesh.
##
## [codeblock]
## for mesh in GXDKHighlight.get_meshes(body):
##     GXDKHighlight.add(self, mesh, my_material)
## ...
## GXDKHighlight.remove_all(self)
## [/codeblock]
##
## If something else changes the overlay while it is highlighted, that becomes the overlay to give
## back at the end.


# Per mesh (instance id): the mesh, the overlay to give back, the material set by this class and
# the requests in order, each [owner key, material, owner instance id or 0].
class Entry extends RefCounted:
	var mesh: MeshInstance3D
	var original: Material
	var applied: Material
	var requests: Array = []


static var _entries: Dictionary[int, Entry] = {}


#region Public functions
## Asks for [param material] on [param mesh] on behalf of [param owner] (any node or key). A new
## request of the same owner replaces its previous one and goes on top.
static func add(owner: Variant, mesh: MeshInstance3D, material: Material) -> void:
	if not is_instance_valid(mesh) or not material:
		return
	var id := mesh.get_instance_id()
	var entry: Entry = _entries.get(id)
	if not entry:
		entry = Entry.new()
		entry.mesh = mesh
		entry.original = mesh.material_overlay
		entry.applied = mesh.material_overlay
		_entries[id] = entry
	var key: Variant = _key(owner)
	_erase_request(entry, key)
	entry.requests.append([key, material, owner.get_instance_id() if owner is Object else 0])
	_apply(id, entry)


## Withdraws the request of [param owner] on [param mesh].
static func remove(owner: Variant, mesh: Object) -> void:
	if not is_instance_valid(mesh):
		_prune()
		return
	var id := mesh.get_instance_id()
	var entry: Entry = _entries.get(id)
	if entry and _erase_request(entry, _key(owner)):
		_apply(id, entry)


## Withdraws every request of [param owner].
static func remove_all(owner: Variant) -> void:
	var key: Variant = _key(owner)
	for id: int in _entries.keys():
		var entry: Entry = _entries[id]
		if _erase_request(entry, key):
			_apply(id, entry)
	_prune()


## The material [param owner] asked for on [param mesh] (null, none).
static func get_request(owner: Variant, mesh: MeshInstance3D) -> Material:
	if not is_instance_valid(mesh):
		return null
	var entry: Entry = _entries.get(mesh.get_instance_id())
	if entry:
		var key: Variant = _key(owner)
		for r: Array in entry.requests:
			if _same(r[0], key):
				return r[1]
	return null


## The meshes a highlight of [param node] covers: [code]get_highlight_meshes()[/code] if it has
## that method, otherwise the visible [MeshInstance3D] below it, without going into other physics
## bodies or nodes in the [code]gxdk_no_highlight[/code] group.
static func get_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node.has_method("get_highlight_meshes"):
		out.assign(node.get_highlight_meshes())
	else:
		_collect(node, out)
	return out
#endregion


#region Private functions
static func _key(owner: Variant) -> Variant:
	return owner.get_instance_id() if owner is Object else owner


# Keys of different types (an instance id and a StringName) cannot be compared with ==.
static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


static func _erase_request(entry: Entry, key: Variant) -> bool:
	for i in entry.requests.size():
		if _same(entry.requests[i][0], key):
			entry.requests.remove_at(i)
			return true
	return false


# Sets the top request's material, or gives back the original one when none is left. Requests of
# freed owners are dropped.
static func _apply(id: int, entry: Entry) -> void:
	if not is_instance_valid(entry.mesh):
		_entries.erase(id)
		return
	entry.requests = entry.requests.filter(func(r: Array) -> bool:
		return r[2] == 0 or is_instance_id_valid(r[2]))
	if entry.mesh.material_overlay != entry.applied:
		# Changed by someone else while highlighted: that is what goes back at the end.
		entry.original = entry.mesh.material_overlay
	if entry.requests.is_empty():
		entry.mesh.material_overlay = entry.original
		_entries.erase(id)
		return
	entry.applied = entry.requests.back()[1]
	entry.mesh.material_overlay = entry.applied


# Forgets the meshes that no longer exist.
static func _prune() -> void:
	for id: int in _entries.keys():
		if not is_instance_valid(_entries[id].mesh):
			_entries.erase(id)


static func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child.is_in_group("gxdk_no_highlight") or child is PhysicsBody3D:
			continue
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			out.push_back(child)
		if child is Node3D:
			_collect(child, out)
#endregion
