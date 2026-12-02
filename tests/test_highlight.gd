#-------------------------------------------------------------------------------
# test_highlight.gd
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

extends Node3D

## Headless test of [GXDKHighlight], the one owner of the highlight overlay of meshes, alone and
## through [GXDKPickup], [GXDKLongReach] and [GXDKCues] interleaved on the same body:
## [br]1. Requests stack per mesh (the last one wins), a withdrawn one gives way to the one below,
## the last one gives back the original overlay, a freed owner's request is dropped and an overlay
## changed by someone else is what goes back at the end.
## [br]2. The long reach highlights a box, the hand comes near and the pickup highlights it, the
## long reach drops it: the pickup's highlight stays; the pickup drops it: no highlight is left.
## [br]3. A [GXDKCues] pointed highlight and the pickup's on the same box: whichever order they
## leave in, no highlight is left.
## Usage: [code]res://tests/test_highlight.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []


func _ready() -> void:
	_check_registry()
	_check_long_reach_and_pickup()
	await _check_cues_and_pickup()
	Bench.finish(get_tree(), "highlight", _failures)


func _check_registry() -> void:
	var mesh := MeshInstance3D.new()
	add_child(mesh)
	var original := StandardMaterial3D.new()
	var a := StandardMaterial3D.new()
	var b := StandardMaterial3D.new()
	mesh.material_overlay = original
	GXDKHighlight.add(&"a", mesh, a)
	GXDKHighlight.add(&"b", mesh, b)
	_expect(mesh, b, "a then b")
	GXDKHighlight.remove(&"b", mesh)
	_expect(mesh, a, "b withdrawn")
	GXDKHighlight.add(&"b", mesh, b)
	GXDKHighlight.remove(&"a", mesh)
	_expect(mesh, b, "a withdrawn under b")
	GXDKHighlight.remove(&"b", mesh)
	_expect(mesh, original, "both withdrawn")
	# A freed owner's request is dropped on the next change.
	var gone := Node.new()
	GXDKHighlight.add(gone, mesh, a)
	GXDKHighlight.add(&"b", mesh, b)
	gone.free()
	GXDKHighlight.remove(&"b", mesh)
	_expect(mesh, original, "freed owner")
	# Changed by someone else while highlighted: that goes back at the end.
	var other := StandardMaterial3D.new()
	GXDKHighlight.add(&"a", mesh, a)
	mesh.material_overlay = other
	GXDKHighlight.add(&"b", mesh, b)
	GXDKHighlight.remove_all(&"b")
	GXDKHighlight.remove_all(&"a")
	_expect(mesh, other, "changed while highlighted")
	mesh.queue_free()


func _check_long_reach_and_pickup() -> void:
	var box := _make_box(Vector3(0, 1, -1))
	var mesh := box.get_child(0) as MeshInstance3D
	var reach := GXDKLongReach.new()
	reach.highlight_material = StandardMaterial3D.new()
	var pickup := GXDKPickup.new()
	reach._add_highlight(box)
	_expect(mesh, reach.highlight_material, "long reach candidate")
	pickup._add_highlight(box)
	var pickup_material := mesh.material_overlay
	if pickup_material == reach.highlight_material or not pickup_material:
		_failures.append("the pickup's highlight does not show over the long reach's")
	reach._remove_highlight()
	_expect(mesh, pickup_material, "long reach drops the candidate inside grab range")
	pickup._remove_highlight(box)
	_expect(mesh, null, "the hand moves away")
	# The other order: the pickup first, then the long reach, leaving in the same order.
	pickup._add_highlight(box)
	reach._add_highlight(box)
	pickup._remove_highlight(box)
	_expect(mesh, reach.highlight_material, "pickup leaves under the long reach")
	reach._remove_highlight()
	_expect(mesh, null, "long reach leaves last")
	reach.free()
	pickup.free()
	box.queue_free()


func _check_cues_and_pickup() -> void:
	var box := _make_box(Vector3(1, 1, -1))
	var mesh := box.get_child(0) as MeshInstance3D
	var cues := GXDKCues.new()
	cues.enabled = false
	cues.pointed_highlight = StandardMaterial3D.new()
	box.add_child(cues)
	await get_tree().physics_frame
	var pickup := GXDKPickup.new()
	for order in 2:
		cues._set_highlight(cues.pointed_highlight)
		pickup._add_highlight(box)
		if order == 0:
			cues._set_highlight(null)
			pickup._remove_highlight(box)
		else:
			pickup._remove_highlight(box)
			_expect(mesh, cues.pointed_highlight, "pickup leaves under the pointed highlight")
			cues._set_highlight(null)
		_expect(mesh, null, "cues and pickup leave (order %d)" % order)
	pickup.free()
	box.queue_free()


func _make_box(pos: Vector3) -> RigidBody3D:
	var box := RigidBody3D.new()
	box.freeze = true
	box.position = pos
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	box.add_child(mesh)
	add_child(box)
	return box


func _expect(mesh: MeshInstance3D, material: Material, what: String) -> void:
	print("%s: %s" % [what, mesh.material_overlay])
	if mesh.material_overlay != material:
		_failures.append("%s: overlay %s, expected %s" % [what, mesh.material_overlay, material])
