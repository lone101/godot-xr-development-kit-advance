#-------------------------------------------------------------------------------
# gxdk_cues.gd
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
class_name GXDKCues
extends Node3D

## Haptics, sound and highlight on interaction events, set up in the inspector.
##
## It goes as a child of what is interacted with and reacts by itself, without wiring signals:[br]
## - a grabbable [PhysicsBody3D] (also a [GXDKHandle]): [constant POINTED] when a [GXDKPointer]
##   points at it, [constant GRABBED] and [constant RELEASED] for each hand,
##   [constant HELD_ACTION] when a [GXDKHeldAction] presses while it is held, and
##   [constant SNAPPED] and [constant UNSNAPPED] when a [GXDKSnapZone] captures or releases it,
##   [constant PULL] while a hand pulls it out of a zone that keeps it, and
##   [constant PULL_NEEDS_HANDS] when one hand holds it but the zone needs both;[br]
## - a [GXDKSnapZone]: [constant SNAPPED], [constant UNSNAPPED], [constant PULL] and
##   [constant PULL_NEEDS_HANDS] of what it captures;[br]
## - a [GXDKHandle] or a [GXDKHandleJoint]: also [constant LIMIT] when the piece reaches a limit
##   and [constant DETENT] every [member detent_step] the piece moves;[br]
## - a [GXDKPressButton]: the named cues [code]button_pressed[/code] and
##   [code]button_released[/code];[br]
## - a [GXDKHandZone]: the named cues [code]hand_entered[/code], [code]hand_held[/code] and
##   [code]hand_exited[/code].[br][br]
## [b]Named cues[/b] ([constant CUSTOM]): [method play_named] plays a cue by name, for the game's
## own moments or the names above. Its haptic and sound come from [member custom_cues]; a name
## without an entry pulses with [member custom_amplitude]. They emit [signal cue_played] with
## [constant CUSTOM] and [signal custom_cue_played] with the name.[br][br]
## For each event it sends a haptic pulse to the hand that caused it (the [GXDKPickup] or the
## [GXDKPointer]; for a snap or a handle limit, the last hand that held it), plays its sound if it
## has one and emits [signal cue_played]. While pointed at or held, the meshes of the target can
## carry [member pointed_highlight] or [member held_highlight] as their
## [member GeometryInstance3D.material_overlay]. The haptic amplitudes are tuned for Quest
## controllers; on a hand without haptics (or without XR) the pulse does nothing.[br][br]
## [constant POINTED] needs a [GXDKPointer] that collides with the target: with bodies, set its
## [member GXDKPointer.collide_with_bodies].

## Emitted for each cue, with the node that caused it ([GXDKPickup], [GXDKPointer] or null).
signal cue_played(event: Event, by: Node)
## Emitted for each named cue ([method play_named]), with its name.
signal custom_cue_played(cue_name: StringName, by: Node)

## Interaction events.
enum Event {
	POINTED, ## A [GXDKPointer] starts pointing at the target.
	GRABBED, ## A hand grabs it.
	RELEASED, ## A hand releases it.
	HELD_ACTION, ## A [GXDKHeldAction] presses while it is held.
	SNAPPED, ## A [GXDKSnapZone] captures it (or, on a zone, captures something).
	UNSNAPPED, ## The zone releases it.
	LIMIT, ## The handle's piece reaches a limit.
	DETENT, ## The handle's piece passes a [member detent_step].
	CUSTOM, ## A named cue ([method play_named]).
	## A hand pulls it out of a [GXDKSnapZone] that keeps it
	## ([member GXDKSnapZone.pull_release_distance]): every [member pull_steps] of the pull, stronger
	## as it gets closer to coming free ([constant UNSNAPPED]).
	PULL,
	## A hand holds it in a [GXDKSnapZone] that needs more hands to pull it
	## ([signal GXDKSnapZone.pull_needs_more_hands]): a double pulse, unlike the rising
	## [constant PULL] ones.
	PULL_NEEDS_HANDS,
}

## Named cue of a [GXDKPressButton] when it goes down.
const BUTTON_PRESSED := &"button_pressed"
## Named cue of a [GXDKPressButton] when it comes back up.
const BUTTON_RELEASED := &"button_released"
## Named cue of a [GXDKHandZone] when a hand enters it.
const HAND_ENTERED := &"hand_entered"
## Named cue of a [GXDKHandZone] when a hand completes its hold.
const HAND_HELD := &"hand_held"
## Named cue of a [GXDKHandZone] when a hand leaves it.
const HAND_EXITED := &"hand_exited"

# Pointers in the tree, shared by every GXDKCues.
static var _pointers: Array[GXDKPointer] = []
static var _watching_tree := false

@export var enabled: bool = true

@export_group("Haptics")
## Sends haptic pulses.
@export var haptics: bool = true
## Haptic output action of the OpenXR action map.
@export var haptic_action: String = "haptic"
## Duration of the pulses (s); [constant POINTED] and [constant DETENT] use half.
@export_range(0.005, 0.5, 0.005, "suffix:s") var haptic_duration: float = 0.04
@export_range(0.0, 1.0, 0.01) var pointed_amplitude: float = 0.1
@export_range(0.0, 1.0, 0.01) var grabbed_amplitude: float = 0.5
@export_range(0.0, 1.0, 0.01) var released_amplitude: float = 0.2
@export_range(0.0, 1.0, 0.01) var held_action_amplitude: float = 0.4
@export_range(0.0, 1.0, 0.01) var snapped_amplitude: float = 0.6
@export_range(0.0, 1.0, 0.01) var unsnapped_amplitude: float = 0.3
@export_range(0.0, 1.0, 0.01) var limit_amplitude: float = 0.7
@export_range(0.0, 1.0, 0.01) var detent_amplitude: float = 0.15
## Amplitude of the last [constant PULL] pulse, just before it comes free; the first one is 30% of
## it.
@export_range(0.0, 1.0, 0.01) var pull_amplitude: float = 0.6
## Amplitude of the two pulses of [constant PULL_NEEDS_HANDS], each twice [member haptic_duration]
## long and [member pull_needs_hands_gap] apart.
@export_range(0.0, 1.0, 0.01) var pull_needs_hands_amplitude: float = 0.8
## Seconds from the first pulse of [constant PULL_NEEDS_HANDS] to the second.
@export_range(0.05, 1.0, 0.01, "suffix:s") var pull_needs_hands_gap: float = 0.15

@export_group("Sound")
@export var pointed_sound: AudioStream
@export var grabbed_sound: AudioStream
@export var released_sound: AudioStream
@export var held_action_sound: AudioStream
@export var snapped_sound: AudioStream
@export var unsnapped_sound: AudioStream
@export var limit_sound: AudioStream
@export var detent_sound: AudioStream
@export var pull_sound: AudioStream
@export var pull_needs_hands_sound: AudioStream
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var volume_db: float = 0.0
@export var bus: StringName = &"Master"

@export_group("Highlight")
## Overlay material of the target's meshes while a pointer points at it (null, none).
@export var pointed_highlight: Material
## Overlay material of the target's meshes while a hand holds it (null, none). It wins over
## [member pointed_highlight].
@export var held_highlight: Material

@export_group("Named cues")
## Haptic and sound of each named cue ([method play_named]), by name.
@export var custom_cues: Dictionary[StringName, GXDKCue] = {}
## Haptic amplitude of a named cue without an entry in [member custom_cues] (0, none).
@export_range(0.0, 1.0, 0.01) var custom_amplitude: float = 0.4

@export_group("Handle")
## Step of the piece (degrees for a hinge or a twist, metres for a slider) between
## [constant DETENT] cues. 0 turns them off.
@export_range(0.0, 90.0, 0.001, "or_greater") var detent_step: float = 0.0

@export_group("Pull")
## [constant PULL] cues over a pull out of a [GXDKSnapZone], from grabbing it to it coming free.
## 0 turns them off.
@export_range(0, 32) var pull_steps: int = 8

var _player: AudioStreamPlayer3D
var _joint: GXDKHandleJoint
var _zone: GXDKSnapZone
# Pickups that hold the target, and whether their held action was pressed.
var _holders: Dictionary = {}
var _pointed_by: Dictionary = {}
var _last_hand: Node
var _snapped_in: GXDKSnapZone
var _detent := 0
var _pull_step := 0
# The zone whose "more hands" count was seen last, and that count.
var _needs_zone: GXDKSnapZone
var _needs_seen := 0
var _highlight: Material


## Plays the cue of [param event] as if it had happened, caused by [param by]. [constant CUSTOM]
## plays the named cue [code]&""[/code]; use [method play_named]. [param strength] scales the
## haptic amplitude.
func play(event: Event, by: Node = null, strength: float = 1.0) -> void:
	if event == Event.CUSTOM:
		play_named(&"", by)
		return
	if not enabled:
		return
	if by is GXDKPickup:
		_last_hand = by
	if haptics and by:
		var amplitude := _amplitude(event) * strength
		var duration := haptic_duration * (0.5 if event in [Event.POINTED, Event.DETENT] else 1.0)
		if amplitude > 0.0:
			if event == Event.PULL_NEEDS_HANDS:
				_double_pulse(by, amplitude)
			else:
				_pulse(by, amplitude, duration)
	var stream := _sound(event)
	if stream and _player:
		_player.stream = stream
		_player.play()
	cue_played.emit(event, by)


## Plays the named cue [param cue_name] (see [member custom_cues]), caused by [param by] (a
## [GXDKPickup], a [GXDKPointer], a hand or a node under a hand, like a [GXDKFingertipTouch]).
func play_named(cue_name: StringName, by: Node = null) -> void:
	if not enabled:
		return
	if by is GXDKPickup:
		_last_hand = by
	var cue: GXDKCue = custom_cues.get(cue_name)
	var amplitude := cue.amplitude if cue else custom_amplitude
	if haptics and by and amplitude > 0.0:
		_pulse(by, amplitude, cue.duration if cue and cue.duration > 0.0 else haptic_duration)
	if cue and cue.sound and _player:
		_player.stream = cue.sound
		_player.play()
	cue_played.emit(Event.CUSTOM, by)
	custom_cue_played.emit(cue_name, by)


## What the cues follow: the parent (body, handle, zone, button or hand zone).
func get_target() -> Node:
	return get_parent()


## Overlay material the cues put now on the target's meshes (null, none).
func get_current_highlight() -> Material:
	return _highlight


func _ready() -> void:
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	_player = AudioStreamPlayer3D.new()
	_player.volume_db = volume_db
	_player.bus = bus
	add_child(_player, false, Node.INTERNAL_MODE_BACK)
	var target := get_target()
	_zone = target as GXDKSnapZone
	if _zone:
		_zone.captured.connect(_on_zone_captured)
		_zone.released.connect(_on_zone_released)
	_joint = target as GXDKHandleJoint
	if not _joint and target is GXDKHandle:
		_joint = (target as GXDKHandle).get_joint()
	if _joint:
		_joint.value_changed.connect(_on_value_changed)
		_joint.limit_reached.connect(_on_limit_reached)
		_detent = _detent_index(_joint.value)
	var button := target as GXDKPressButton
	if button:
		button.pressed.connect(func(by: Node3D) -> void: play_named(BUTTON_PRESSED, by))
		button.released.connect(func(by: Node3D) -> void: play_named(BUTTON_RELEASED, by))
	var hand_zone := target as GXDKHandZone
	if hand_zone:
		hand_zone.hand_entered.connect(func(hand: Node3D) -> void: play_named(HAND_ENTERED, hand))
		hand_zone.hand_held.connect(func(hand: Node3D) -> void: play_named(HAND_HELD, hand))
		hand_zone.hand_exited.connect(func(hand: Node3D) -> void: play_named(HAND_EXITED, hand))
	_watch_pointers(get_tree())


func _exit_tree() -> void:
	_set_highlight(null)


func _get_configuration_warnings() -> PackedStringArray:
	var target := get_parent()
	if not (target is PhysicsBody3D or target is GXDKSnapZone or target is GXDKHandleJoint
			or target is GXDKPressButton or target is GXDKHandZone) and custom_cues.is_empty():
		return PackedStringArray(["GXDKCues must be a child of a grabbable body, a GXDKHandle, "
			+ "a GXDKHandleJoint, a GXDKSnapZone, a GXDKPressButton or a GXDKHandZone (or only "
			+ "play named cues, set in Custom Cues)."])
	return PackedStringArray()


func _physics_process(_delta: float) -> void:
	if not enabled:
		return
	var body := get_parent() as PhysicsBody3D
	if body:
		# Nothing held, pointed at or snapped it, nor does now: nothing to play or highlight. Checked
		# inline (each call costs more than the check) so an idle body costs little per tick.
		if _holders.is_empty() and _pointed_by.is_empty() and not _snapped_in and not _highlight \
				and not GXDKSnapZone._captured_lookup.has(body):
			var touched := false
			for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
				if is_instance_valid(pickup) and pickup._picked_up == body:
					touched = true
					break
			if not touched:
				for pointer: GXDKPointer in _pointers:
					if is_instance_valid(pointer) and pointer._focus_on == body:
						touched = true
						break
			if not touched:
				return
		_update_holders(body)
		_update_pointers(body)
		_update_snap(body)
		_update_pull(GXDKSnapZone.captured_by(body))
	elif _zone:
		# Remember the last hand that held what the zone is going to capture. Bodies or hands that
		# are gone, and bodies a zone has captured since, are forgotten.
		if not _holders.is_empty():
			for held: Variant in _holders.keys():
				if not is_instance_valid(held) or not is_instance_valid(_holders[held]) \
						or GXDKSnapZone.captured_by(held):
					_holders.erase(held)
		for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
			if is_instance_valid(pickup) and pickup.get_picked_up():
				_holders[pickup.get_picked_up()] = pickup
		_update_pull(_zone)
	elif _joint:
		for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
			if is_instance_valid(pickup) and pickup.get_picked_up() is GXDKHandle \
					and (pickup.get_picked_up() as GXDKHandle).get_joint() == _joint:
				_last_hand = pickup
	_set_highlight(_wanted_highlight())


func _update_holders(body: PhysicsBody3D) -> void:
	# Nothing held it and nothing holds it: nothing to compare (and no Dictionary per tick).
	if _holders.is_empty() and not _is_held(body):
		return
	var now := {}
	for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
		if is_instance_valid(pickup) and pickup.get_picked_up() == body:
			now[pickup] = GXDKHeldAction.is_pressed_by(pickup)
	for pickup: Variant in _holders.keys():
		if not now.has(pickup):
			_holders.erase(pickup)
			play(Event.RELEASED, pickup if is_instance_valid(pickup) else null)
	for pickup: GXDKPickup in now:
		if not _holders.has(pickup):
			_holders[pickup] = now[pickup]
			play(Event.GRABBED, pickup)
		elif now[pickup] and not _holders[pickup]:
			play(Event.HELD_ACTION, pickup)
		_holders[pickup] = now[pickup]


func _is_held(body: PhysicsBody3D) -> bool:
	for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
		if is_instance_valid(pickup) and pickup.get_picked_up() == body:
			return true
	return false


func _update_pointers(body: PhysicsBody3D) -> void:
	for pointer: GXDKPointer in _pointers:
		if not is_instance_valid(pointer):
			continue
		var on: bool = pointer.enabled and pointer._focus_on == body
		if on and not _pointed_by.has(pointer):
			_pointed_by[pointer] = true
			play(Event.POINTED, pointer)
		elif not on:
			_pointed_by.erase(pointer)


func _update_snap(body: PhysicsBody3D) -> void:
	var zone := GXDKSnapZone.captured_by(body)
	if zone == _snapped_in:
		return
	if _snapped_in:
		play(Event.UNSNAPPED, _last_hand)
	_snapped_in = zone
	if zone and not (zone.is_initial_capture() and zone.get_captured_node() == body):
		play(Event.SNAPPED, _last_hand)


# A pulse every pull_steps of the pull out of [param zone] (null: none), stronger as it goes.
# GXDK Advance (P52): on every hand that pulls, and a double pulse when the zone needs more hands.
func _update_pull(zone: GXDKSnapZone) -> void:
	var fraction := zone.get_pull_fraction() if zone else 0.0
	var step := floori(fraction * pull_steps) if pull_steps > 0 else 0
	var hands: Array[GXDKPickup] = []
	if zone:
		hands = zone.get_pull_pickups()
	if not hands.is_empty():
		_last_hand = hands[0]
	# At 1 it comes free: UNSNAPPED plays instead.
	if step > _pull_step and fraction < 1.0:
		var strength := lerpf(0.3, 1.0, fraction)
		play(Event.PULL, _last_hand, strength)
		if enabled and haptics:
			for i in range(1, hands.size()):
				_pulse(hands[i], pull_amplitude * strength, haptic_duration)
	_pull_step = step
	var count := zone._pull_needs_count if zone else 0
	if zone != _needs_zone:
		_needs_zone = zone
	elif count > _needs_seen:
		play(Event.PULL_NEEDS_HANDS, _last_hand)
	_needs_seen = count


func _on_zone_captured(body: Node) -> void:
	var hand: Node = _holders.get(body, _last_hand)
	_holders.erase(body)
	if _zone.is_initial_capture():
		# Placed by initial_body when the scene loads, not snapped by the player.
		return
	play(Event.SNAPPED, hand if is_instance_valid(hand) else null)


func _on_zone_released(_body: Node) -> void:
	play(Event.UNSNAPPED, _last_hand if is_instance_valid(_last_hand) else null)


func _on_value_changed(value: float) -> void:
	var index := _detent_index(value)
	if index != _detent:
		_detent = index
		play(Event.DETENT, _holding_hand())


func _on_limit_reached(_is_max: bool) -> void:
	play(Event.LIMIT, _holding_hand())


func _detent_index(value: float) -> int:
	return roundi(value / detent_step) if detent_step > 0.0 else 0


func _holding_hand() -> Node:
	if _joint:
		for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
			if is_instance_valid(pickup) and pickup.get_picked_up() is GXDKHandle \
					and (pickup.get_picked_up() as GXDKHandle).get_joint() == _joint:
				return pickup
	return null


func _wanted_highlight() -> Material:
	if held_highlight and not _holders.is_empty() and get_target() is PhysicsBody3D:
		return held_highlight
	if pointed_highlight and not _pointed_by.is_empty():
		return pointed_highlight
	return null


func _set_highlight(material: Material) -> void:
	if material == _highlight:
		return
	GXDKHighlight.remove_all(self)
	_highlight = material
	var target := get_target() as Node3D
	if not material or not target:
		return
	for mesh in GXDKHighlight.get_meshes(target):
		GXDKHighlight.add(self, mesh, material)


func _amplitude(event: Event) -> float:
	return [pointed_amplitude, grabbed_amplitude, released_amplitude, held_action_amplitude,
		snapped_amplitude, unsnapped_amplitude, limit_amplitude, detent_amplitude, 0.0,
		pull_amplitude, pull_needs_hands_amplitude][event]


func _sound(event: Event) -> AudioStream:
	return [pointed_sound, grabbed_sound, released_sound, held_action_sound, snapped_sound,
		unsnapped_sound, limit_sound, detent_sound, null, pull_sound, pull_needs_hands_sound][event]


# Two pulses on the hand of [param by], pull_needs_hands_gap apart (OpenXR has no pulse delay).
func _double_pulse(by: Node, amplitude: float) -> void:
	_pulse(by, amplitude, haptic_duration * 2.0)
	if is_inside_tree():
		get_tree().create_timer(pull_needs_hands_gap, false).timeout.connect(func() -> void:
			if is_instance_valid(by):
				_pulse(by, amplitude, haptic_duration * 2.0))


# Haptic pulse on the hand of [param by] (a GXDKPickup, a GXDKPointer or a hand).
func _pulse(by: Node, amplitude: float, duration: float) -> void:
	if not is_instance_valid(by):
		return
	var hand: GXDKCollisionHand = by as GXDKCollisionHand
	if not hand and by is GXDKPickup:
		hand = (by as GXDKPickup).get_xr_collision_hand()
	if not hand:
		hand = GXDKCollisionHand.get_xr_collision_hand(by)
	if hand:
		hand.trigger_haptic_pulse(haptic_action, 0.0, amplitude, duration, 0.0)
		return
	var controller := GXDK.get_xr_controller(by)
	if controller:
		controller.trigger_haptic_pulse(haptic_action, 0.0, amplitude, duration, 0.0)


static func _watch_pointers(tree: SceneTree) -> void:
	if _watching_tree or not tree:
		return
	_watching_tree = true
	_pointers.clear()
	for n in tree.root.find_children("*", "", true, false):
		if n is GXDKPointer:
			_pointers.push_back(n)
	tree.node_added.connect(func(n: Node) -> void:
		if n is GXDKPointer and not _pointers.has(n):
			_pointers.push_back(n))
	tree.node_removed.connect(func(n: Node) -> void:
		if n is GXDKPointer:
			_pointers.erase(n))
