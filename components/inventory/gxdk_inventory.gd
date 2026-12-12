#-------------------------------------------------------------------------------
# gxdk_inventory.gd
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
class_name GXDKInventory
extends Node

## An inventory split into sections: what the player carries, how many of each and where.
##
## Holds the state and the API: [method add], [method remove], [method count], [method has],
## [method is_full], [method get_entries], [method move], [method take_out], [method store],
## [method to_dict] and [method from_dict]. It knows nothing about the body: a
## [GXDKBodyInventory] gives it slots on the player's body and a view, but it can be used on its
## own (a chest, a shop, a test).[br][br]
## Each section ([GXDKInventorySection]) has [member GXDKInventorySection.capacity] tiles; a tile
## holds one item, or a stack of a [member GXDKItemDefinition.stackable] one. An item taken out
## ([method take_out]) leaves the count at once; the inventory follows the body until it is
## stored again, placed in a [GXDKSnapZone] ([signal item_placed]), taken back because its section
## is [member GXDKInventorySection.keep_until_placed] ([signal item_returned]) or left in the world
## ([signal item_dropped]).

## Emitted when [param count] copies of [param item] enter [param section].
signal item_added(item: GXDKItemDefinition, count: int, section: StringName)
## Emitted when [param count] copies of [param item] leave [param section].
signal item_removed(item: GXDKItemDefinition, count: int, section: StringName)
## Emitted when [param section] becomes full.
signal section_full(section: StringName)
## Emitted when [param item] does not fit or is not accepted ([param section] empty when no section
## was asked for and none accepts it). [param reason] is a [enum Reject].
signal item_rejected(item: GXDKItemDefinition, section: StringName, reason: Reject)
## Emitted when [param body] is taken out to [param pickup] (null when it was not handed to one).
signal item_taken(item: GXDKItemDefinition, body: PhysicsBody3D, pickup: GXDKPickup)
## Emitted when [param body] is stored in [param section] (just before it is freed).
signal item_stored(item: GXDKItemDefinition, body: PhysicsBody3D, section: StringName)
## Emitted when a [GXDKSnapZone] captures a body taken out of the inventory. It is the game's to
## decide what that means; the inventory forgets the body.
signal item_placed(item: GXDKItemDefinition, body: PhysicsBody3D, snap_zone: GXDKSnapZone)
## Emitted when a body of a [member GXDKInventorySection.keep_until_placed] section is dropped out
## of a snap zone and comes back (just before the body is freed).
signal item_returned(item: GXDKItemDefinition, body: PhysicsBody3D)
## Emitted when a body taken out is left in the world. The inventory forgets it.
signal item_dropped(item: GXDKItemDefinition, body: PhysicsBody3D)
## Emitted after any change of the contents (for views).
signal changed

## Why an item was not added.
enum Reject {
	NONE, ## It fits.
	FULL, ## The section accepts it but has no free tile.
	NOT_ACCEPTED, ## No section (or not the one asked for) accepts it.
	STACK_FULL, ## Only part of the copies fit.
	UNKNOWN_ITEM, ## No item, or an id not in [member item_library].
	NOT_ENOUGH, ## Not enough copies to remove or move.
}

## Version written by [method to_dict].
const SAVE_VERSION := 1

## The sections, in order.
@export var sections: Array[GXDKInventorySection] = []:
	set(value):
		sections = value
		update_configuration_warnings()
		if is_inside_tree() or not Engine.is_editor_hint():
			_sync_sections()

## Every item that can be restored by id ([method from_dict], [method find_item]). Items added at
## run time are found too.
@export var item_library: Array[GXDKItemDefinition] = []

## Where taken out bodies are added. Empty: the [GXDKStageBase] above this node, else the current
## scene.
@export var spawn_parent: NodePath

## Seconds after a body taken out is let go during which a [GXDKSnapZone] may still capture it,
## before it is taken back or left in the world.
@export_range(0.0, 2.0, 0.05, "suffix:s") var settle_time: float = 0.3

# Section id -> Array of {item, count, state}.
var _entries: Dictionary = {}
# Body taken out -> {item, section, held, wait}.
var _out: Dictionary = {}
# Every item that has been in the inventory, by id (from_dict finds them after a clear()).
var _known: Dictionary = {}
# Bodies being stored now (store() lets go of them, which emits the pickups' dropped).
var _storing: Dictionary = {}
# Section of the last tile filled by _add_to() (for item_stored).
var _section_of_last_add: StringName = &""


func _ready() -> void:
	_sync_sections()
	set_physics_process(false)


#region Queries
## The section with [param id], or null.
func get_section(id: StringName) -> GXDKInventorySection:
	for section in sections:
		if section and section.id == id:
			return section
	return null


## The ids of the sections, in order.
func get_section_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for section in sections:
		if section:
			out.push_back(section.id)
	return out


## The item of [member item_library] (or one that has been in the inventory) with [param id], or
## null.
func find_item(id: StringName) -> GXDKItemDefinition:
	for item in item_library:
		if item and item.id == id:
			return item
	return _known.get(id)


## Copies of [param item] in [param section] (in every section if empty).
func count(item: GXDKItemDefinition, section: StringName = &"") -> int:
	var total := 0
	for id: StringName in _section_list(section):
		for entry: Dictionary in _entries[id]:
			if entry.item == item:
				total += entry.count
	return total


## True if there are at least [param amount] copies of [param item] (in any section).
func has(item: GXDKItemDefinition, amount: int = 1) -> bool:
	return count(item) >= amount


## Tiles in use in [param section].
func get_used(section: StringName) -> int:
	return (_entries.get(section, []) as Array).size()


## True if [param section] has no free tile.
func is_full(section: StringName) -> bool:
	var s := get_section(section)
	return s != null and get_used(section) >= s.capacity


## The tiles of [param section], in order: [code]{item, count, state}[/code] (copies).
func get_entries(section: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _entries.get(section, []):
		out.push_back({item = entry.item, count = entry.count, state = entry.state.duplicate(true)})
	return out


## Every tile of every section in [param section_ids] (all if empty), as
## [code]{section, index, item, count}[/code].
func get_all_entries(section_ids: Array[StringName] = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in (section_ids if not section_ids.is_empty() else get_section_ids()):
		var i := 0
		for entry: Dictionary in _entries.get(id, []):
			out.push_back({section = id, index = i, item = entry.item, count = entry.count})
			i += 1
	return out


## Whether [param amount] copies of [param item] fit in [param section] (any section if empty);
## [param body] is the body being stored, for [member GXDKInventorySection.accept_groups].
func can_accept(item: GXDKItemDefinition, section: StringName = &"", amount: int = 1,
		body: Node = null, state: Dictionary = {}) -> Reject:
	if not item:
		return Reject.UNKNOWN_ITEM
	var best := Reject.NOT_ACCEPTED
	for id in _candidates(item, section, body):
		var room := _room(item, id, state)
		if room >= amount:
			return Reject.NONE
		best = Reject.STACK_FULL if room > 0 else Reject.FULL
	return best


## True while [param body] is being stored (its hands let go of it meanwhile).
func is_storing(body: Node) -> bool:
	return _storing.has(body)


## The body taken out of the inventory that [param body] is, as [code]{item, section}[/code], or an
## empty dictionary.
func get_out_item(body: PhysicsBody3D) -> Dictionary:
	if not _out.has(body):
		return {}
	return {item = _out[body].item, section = _out[body].section}
#endregion


#region Changes
## Adds [param amount] copies of [param item] to [param section] (empty: its
## [member GXDKItemDefinition.default_section], then the first section that accepts it and has
## room). An item with [param state] takes a tile of its own. Returns how many were added; the rest
## is rejected ([signal item_rejected]).
func add(item: GXDKItemDefinition, amount: int = 1, section: StringName = &"",
		state: Dictionary = {}, body: Node = null) -> int:
	if not item:
		item_rejected.emit(item, section, Reject.UNKNOWN_ITEM)
		return 0
	if amount <= 0:
		return 0
	var left := amount
	var candidates := _candidates(item, section, body)
	for id in candidates:
		if left <= 0:
			break
		var added := _add_to(item, left, id, state)
		if added > 0:
			left -= added
			item_added.emit(item, added, id)
			if is_full(id):
				section_full.emit(id)
	if left > 0:
		var reason := Reject.NOT_ACCEPTED
		if not candidates.is_empty():
			reason = Reject.STACK_FULL if left < amount else Reject.FULL
		item_rejected.emit(item, section if section != &"" or candidates.is_empty() \
			else candidates[0], reason)
	if left < amount:
		changed.emit()
	return amount - left


## Removes up to [param amount] copies of [param item] from [param section] (every section if
## empty, last tiles first). Returns how many were removed.
func remove(item: GXDKItemDefinition, amount: int = 1, section: StringName = &"") -> int:
	if not item or amount <= 0:
		return 0
	var left := amount
	var ids := _section_list(section)
	ids.reverse()
	for id in ids:
		var list: Array = _entries[id]
		var removed := 0
		for i in range(list.size() - 1, -1, -1):
			if left <= 0:
				break
			var entry: Dictionary = list[i]
			if entry.item != item:
				continue
			var n := mini(left, entry.count)
			entry.count -= n
			left -= n
			removed += n
			if entry.count <= 0:
				list.remove_at(i)
		if removed > 0:
			item_removed.emit(item, removed, id)
	if left < amount:
		changed.emit()
	return amount - left


## Moves up to [param amount] copies of [param item] from section [param from] to [param to].
## Returns how many moved (0 with [signal item_rejected] if [param to] does not accept them).
func move(item: GXDKItemDefinition, from: StringName, to: StringName, amount: int = 1) -> int:
	var available := count(item, from)
	if available <= 0 or not get_section(to):
		item_rejected.emit(item, to, Reject.NOT_ENOUGH if available <= 0 else Reject.NOT_ACCEPTED)
		return 0
	var n := mini(amount, available)
	var reason := can_accept(item, to, 1)
	if reason != Reject.NONE:
		item_rejected.emit(item, to, reason)
		return 0
	n = mini(n, _room(item, to, {}))
	remove(item, n, from)
	return add(item, n, to)


## Empties every section.
func clear() -> void:
	for id: StringName in _entries:
		(_entries[id] as Array).clear()
	changed.emit()


## Takes one copy out of tile [param index] of [param section]: instances the item's scene
## ([method GXDKItemDefinition.get_scene]) at [param where] (in the world), gives it its state
## and, with [param pickup], puts it in that hand ([method GXDKInventoryHand.hand_to_pickup]).
## Returns the body, or null.
func take_out(section: StringName, index: int, pickup: GXDKPickup = null,
		where: Transform3D = Transform3D()) -> PhysicsBody3D:
	var list: Array = _entries.get(section, [])
	if index < 0 or index >= list.size():
		return null
	var entry: Dictionary = list[index]
	var item: GXDKItemDefinition = entry.item
	var packed := item.get_scene()
	if not packed:
		push_warning("GXDKInventory: %s has no scene to take out" % item.id)
		return null
	var body := packed.instantiate() as PhysicsBody3D
	if not body:
		push_warning("GXDKInventory: the scene of %s must have a PhysicsBody3D root" % item.id)
		return null
	var parent := _get_spawn_parent()
	if not parent:
		body.free()
		return null
	var state: Dictionary = entry.state
	entry.count -= 1
	if entry.count <= 0:
		list.remove_at(index)
	parent.add_child(body)
	body.global_transform = where
	if not state.is_empty() and body.has_method("_xr_inventory_load"):
		body.call("_xr_inventory_load", state.duplicate(true))
	_out[body] = {item = item, section = section, held = false, wait = -1.0}
	body.tree_exiting.connect(_forget.bind(body), CONNECT_ONE_SHOT)
	set_physics_process(true)
	item_removed.emit(item, 1, section)
	if pickup:
		GXDKInventoryHand.hand_to_pickup(pickup, body)
	item_taken.emit(item, body, pickup)
	changed.emit()
	return body


## Stores [param body] (with a [GXDKInventoryItem]) in [param section] (empty: the first that
## accepts it), with its [code]_xr_inventory_save()[/code] state. The hands holding it let go and
## the body is freed. Returns false (with [signal item_rejected]) if it does not fit.
func store(body: PhysicsBody3D, section: StringName = &"") -> bool:
	var node := GXDKInventoryItem.get_item_node(body)
	var item := node.get_definition(self) if node else null
	if not item:
		item_rejected.emit(null, section, Reject.UNKNOWN_ITEM)
		return false
	var state: Dictionary = {}
	if body.has_method("_xr_inventory_save"):
		state = body.call("_xr_inventory_save")
	var target := section
	if target == &"" and _out.has(body):
		var home: StringName = _out[body].section
		if can_accept(item, home, 1, body, state) == Reject.NONE:
			target = home
	if _storing.has(body):
		return false
	var reason := can_accept(item, target, 1, body, state)
	if reason != Reject.NONE:
		item_rejected.emit(item, target, reason)
		return false
	_storing[body] = true
	_release(body)
	_forget(body)
	var added := add(item, 1, target, state, body)
	_storing.erase(body)
	if added != 1:
		return false
	item_stored.emit(item, body, _section_of_last_add)
	body.queue_free()
	return true
#endregion


#region Saving
## The contents as a [Dictionary] that [method from_dict] restores:
## [code]{version, sections: {id: [{item: id, count, state}]}}[/code]. Bodies taken out are not
## included (store them first if they must be kept).
func to_dict() -> Dictionary:
	var out_sections := {}
	for id: StringName in _entries:
		var list: Array = []
		for entry: Dictionary in _entries[id]:
			list.push_back({item = String((entry.item as GXDKItemDefinition).id),
				count = entry.count, state = entry.state.duplicate(true)})
		out_sections[String(id)] = list
	return {version = SAVE_VERSION, sections = out_sections}


## Replaces the contents with [param data] from [method to_dict]. Items not found by
## [method find_item] and sections that no longer exist are skipped with a warning.
func from_dict(data: Dictionary) -> void:
	for id: StringName in _entries:
		(_entries[id] as Array).clear()
	var saved: Dictionary = data.get("sections", {})
	for key: Variant in saved:
		var id := StringName(str(key))
		if not _entries.has(id):
			push_warning("GXDKInventory: section %s no longer exists" % id)
			continue
		for raw: Variant in saved[key]:
			var e: Dictionary = raw
			var item_id := StringName(str(e.get("item", "")))
			var item := find_item(item_id)
			if not item:
				push_warning("GXDKInventory: unknown item %s" % item_id)
				continue
			(_entries[id] as Array).push_back({item = item, count = maxi(int(e.get("count", 1)), 1),
				state = (e.get("state", {}) as Dictionary).duplicate(true)})
	changed.emit()
#endregion


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var ids := {}
	for section in sections:
		if not section:
			continue
		if section.id == &"":
			warnings.append("A section has no id.")
		elif ids.has(section.id):
			warnings.append("Two sections share the id %s." % section.id)
		ids[section.id] = true
	return warnings


# Follows the bodies taken out: held, then let go, then placed, taken back or left.
func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	for body: Variant in _out.keys():
		if not is_instance_valid(body):
			_out.erase(body)
			continue
		var info: Dictionary = _out[body]
		var zone := GXDKSnapZone.captured_by(body)
		if zone:
			_out.erase(body)
			item_placed.emit(info.item, body, zone)
			continue
		var held := GXDKPickup.picked_up_by(body) != null or GXDKLongReach.reached_by(body) != null
		if held:
			info.held = true
			info.wait = -1.0
			continue
		if not info.held:
			continue
		if info.wait < 0.0:
			info.wait = settle_time
		info.wait -= delta
		if info.wait > 0.0:
			continue
		_out.erase(body)
		var section := get_section(info.section)
		if section and section.keep_until_placed:
			var state: Dictionary = {}
			if body.has_method("_xr_inventory_save"):
				state = body.call("_xr_inventory_save")
			add(info.item, 1, info.section, state, body)
			item_returned.emit(info.item, body)
			body.queue_free()
		else:
			item_dropped.emit(info.item, body)
	if _out.is_empty():
		set_physics_process(false)


func _add_to(item: GXDKItemDefinition, amount: int, id: StringName, state: Dictionary) -> int:
	var section := get_section(id)
	if not section:
		return 0
	_known[item.id] = item
	var list: Array = _entries[id]
	var left := amount
	var size := item.get_stack_size()
	if state.is_empty() and size > 1:
		for entry: Dictionary in list:
			if left <= 0:
				break
			if entry.item == item and entry.state.is_empty() and entry.count < size:
				var n := mini(left, size - entry.count)
				entry.count += n
				left -= n
	while left > 0 and list.size() < section.capacity:
		var n := mini(left, size)
		list.push_back({item = item, count = n, state = state.duplicate(true)})
		left -= n
	if left < amount:
		_section_of_last_add = id
	return amount - left


func _room(item: GXDKItemDefinition, id: StringName, state: Dictionary) -> int:
	var section := get_section(id)
	if not section:
		return 0
	var size := item.get_stack_size()
	var list: Array = _entries.get(id, [])
	var room := (section.capacity - list.size()) * size
	if state.is_empty() and size > 1:
		for entry: Dictionary in list:
			if entry.item == item and entry.state.is_empty():
				room += size - int(entry.count)
	return room


func _candidates(item: GXDKItemDefinition, section: StringName, body: Node) -> Array[StringName]:
	var out: Array[StringName] = []
	if section != &"":
		var s := get_section(section)
		if s and s.accepts(item, body):
			out.push_back(section)
		return out
	if item.default_section != &"":
		var d := get_section(item.default_section)
		if d and d.accepts(item, body):
			out.push_back(d.id)
	for s in sections:
		if s and not out.has(s.id) and s.accepts(item, body):
			out.push_back(s.id)
	return out


func _section_list(section: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if section != &"":
		if _entries.has(section):
			out.push_back(section)
		return out
	for id: StringName in _entries:
		out.push_back(id)
	return out


func _sync_sections() -> void:
	for section in sections:
		if section and not _entries.has(section.id):
			_entries[section.id] = []
	for id: StringName in _entries.keys():
		if not get_section(id):
			_entries.erase(id)


func _get_spawn_parent() -> Node:
	if not spawn_parent.is_empty():
		var n := get_node_or_null(spawn_parent)
		if n:
			return n
	var p := get_parent()
	while p:
		if p is GXDKStageBase:
			return p
		p = p.get_parent()
	return get_tree().current_scene if get_tree() else null


func _release(body: PhysicsBody3D) -> void:
	var by := GXDKPickup.picked_up_by(body)
	while by:
		by.drop_held_object()
		by = GXDKPickup.picked_up_by(body)
	var zone := GXDKSnapZone.captured_by(body)
	if zone:
		zone.release_captured_body()


func _forget(body: Variant) -> void:
	_out.erase(body)
