#-------------------------------------------------------------------------------
# gxdk_hand_zone.gd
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
class_name GXDKHandZone
extends Node3D

## A spot that reacts to a hand within reach: entering, resting or holding there, and leaving.
##
## Place it where the hand has to go (a palm reader, a scanner, a fire to warm the hands, a spot to
## lean on). A hand whose point ([GXDKCollisionHand] origin, plus [member hand_offset] in the hand's
## space) comes within [member radius] of this node emits [signal hand_entered]; after
## [member hold_time] inside (and, with [member max_speed], without moving faster than it; with
## [member min_speed], counting only the time it moves at least that fast) it
## emits [signal hand_held] once; when it leaves (beyond [member radius] plus
## [member exit_margin]) it emits [signal hand_exited]. [method get_progress] goes from 0 to 1
## while the hold lasts.[br][br]
## It follows every [GXDKCollisionHand] in the tree (the GXDK hands and the [code]body/[/code]
## avatar's) and any [Node3D] in the group [constant HAND_GROUP] (for tests or custom hands). With
## a [GXDKCues] child it plays the named cues [code]hand_entered[/code], [code]hand_held[/code] and
## [code]hand_exited[/code] on that hand.

## Emitted when a hand comes within [member radius].
signal hand_entered(hand: Node3D)
## Emitted once when a hand has stayed [member hold_time] inside.
signal hand_held(hand: Node3D)
## Emitted when a hand leaves.
signal hand_exited(hand: Node3D)

## Group of extra nodes that count as hands.
const HAND_GROUP := &"gxdk_hand"

# Every GXDKCollisionHand in the tree, shared by every zone.
static var _hands: Array[GXDKCollisionHand] = []
static var _watching_tree := false

## If disabled, the hands inside leave (with [signal hand_exited]) and nothing is detected.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			_clear()
## Radius of the zone (m).
@export_range(0.01, 2.0, 0.005, "suffix:m") var radius: float = 0.12
## Extra distance a hand has to go beyond [member radius] to leave, so it does not flicker on the
## edge (m).
@export_range(0.0, 0.2, 0.005, "suffix:m") var exit_margin: float = 0.02
## Time a hand has to stay inside for [signal hand_held] (s); 0, as soon as it enters.
@export_range(0.0, 10.0, 0.05, "suffix:s") var hold_time: float = 1.0
## With a value above 0, a hand moving faster than this (m/s) starts the hold again: it has to rest.
@export_range(0.0, 2.0, 0.01, "suffix:m/s") var max_speed: float = 0.0
## With a value above 0, only the time the hand moves at least this fast (m/s) counts towards
## [member hold_time]: a gesture over the zone (stroking, rubbing, polishing). A slower hand pauses
## the hold, it does not start it again (fork issue #102).
@export_range(0.0, 2.0, 0.01, "suffix:m/s") var min_speed: float = 0.0
## Point of the hand that counts, in the hand's space (m).
@export var hand_offset: Vector3 = Vector3.ZERO
## Reacts to the left hand.
@export var left_hand: bool = true
## Reacts to the right hand.
@export var right_hand: bool = true

# Hand -> seconds inside (or -1 once held).
var _inside: Dictionary = {}
var _last_position: Dictionary = {}
# Hand inside -> its last measured speed (m/s).
var _speed: Dictionary = {}
# Hand inside -> the tick it was last seen in, to tell the hands that left.
var _seen: Dictionary = {}
var _tick: int = 0


## Hands inside now.
func get_hands() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for hand: Variant in _inside:
		if is_instance_valid(hand):
			out.push_back(hand)
	return out


## [code]true[/code] if [param hand] (any hand if null) is inside.
func has_hand(hand: Node3D = null) -> bool:
	return not _inside.is_empty() if hand == null else _inside.has(hand)


## Speed of [param hand] inside the zone (the fastest hand inside if null), in m/s; 0 if none.
func get_hand_speed(hand: Node3D = null) -> float:
	var best := 0.0
	for h: Variant in _speed:
		if hand == null or h == hand:
			best = maxf(best, _speed[h])
	return best


## Progress of the hold of [param hand] (the most advanced hand if null), from 0 to 1.
func get_progress(hand: Node3D = null) -> float:
	var best := 0.0
	for h: Variant in _inside:
		if hand == null or h == hand:
			var t: float = _inside[h]
			best = maxf(best, 1.0 if t < 0.0 or hold_time <= 0.0 else clampf(t / hold_time, 0.0,
				1.0))
	return best


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		_watch_hands(get_tree())


func _exit_tree() -> void:
	_clear()


func _physics_process(delta: float) -> void:
	if not enabled:
		return
	# No Array or Dictionary per tick: the hands are visited where they are listed, and a hand
	# inside carries the tick it was last seen in.
	_tick += 1
	for hand in _hands:
		if is_instance_valid(hand) and hand.is_inside_tree() \
				and (left_hand if hand.hand == 0 else right_hand):
			_check_hand(hand, delta)
	var tree := get_tree()
	if tree.get_node_count_in_group(HAND_GROUP) > 0:
		for n in tree.get_nodes_in_group(HAND_GROUP):
			if n is Node3D and not _was_checked(n):
				_check_hand(n, delta)
	if _inside.is_empty():
		return
	for hand: Variant in _inside.keys():
		if _seen.get(hand, -1) != _tick:
			_inside.erase(hand)
			_last_position.erase(hand)
			_speed.erase(hand)
			_seen.erase(hand)
			if is_instance_valid(hand):
				hand_exited.emit(hand)


# True if [param n] (a node of the group) was already checked as one of the GXDKCollisionHands.
func _was_checked(n: Node) -> bool:
	var hand := n as GXDKCollisionHand
	return hand != null and hand.is_inside_tree() \
		and (left_hand if hand.hand == 0 else right_hand) and _hands.has(hand)


func _check_hand(hand: Node3D, delta: float) -> void:
	var point := hand.global_transform * hand_offset
	var d2 := global_position.distance_squared_to(point)
	var inside := _inside.has(hand)
	var r := radius + exit_margin if inside else radius
	if d2 > r * r:
		return
	_seen[hand] = _tick
	if not inside:
		_inside[hand] = 0.0
		_last_position[hand] = point
		hand_entered.emit(hand)
		if hold_time <= 0.0:
			_inside[hand] = -1.0
			hand_held.emit(hand)
		return
	var speed := (point - (_last_position[hand] as Vector3)).length() / maxf(delta, 0.0001)
	_last_position[hand] = point
	_speed[hand] = speed
	var t: float = _inside[hand]
	if t < 0.0:
		return
	if max_speed > 0.0 and speed > max_speed:
		t = 0.0
	elif min_speed <= 0.0 or speed >= min_speed:
		t += delta
	_inside[hand] = t
	if t >= hold_time:
		_inside[hand] = -1.0
		hand_held.emit(hand)


func _clear() -> void:
	var hands := _inside.keys()
	_inside.clear()
	_last_position.clear()
	_speed.clear()
	_seen.clear()
	for hand: Variant in hands:
		if is_instance_valid(hand):
			hand_exited.emit(hand)


static func _watch_hands(tree: SceneTree) -> void:
	if _watching_tree or not tree:
		return
	_watching_tree = true
	_hands.clear()
	for n in tree.root.find_children("*", "", true, false):
		if n is GXDKCollisionHand:
			_hands.push_back(n)
	tree.node_added.connect(func(n: Node) -> void:
		if n is GXDKCollisionHand and not _hands.has(n):
			_hands.push_back(n))
	tree.node_removed.connect(func(n: Node) -> void:
		if n is GXDKCollisionHand:
			_hands.erase(n))
