#-------------------------------------------------------------------------------
# test_avatar_representation.gd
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

## Headless test of the player's representation (KIT-41, fork issue #75): with [GXDKPlayerAvatar]
## exactly one of the GXDK hands, the IK arms or the full body is drawn. For each kind of hand
## ([GXDKAvatarCollisionHand] and a plain [GXDKCollisionHand]) it counts what the hand nodes draw
## (hand mesh, ghost hand) in each representation, with controllers and with hand tracking, with
## the hand held back by a wall (the ghost hand's case), after the hand rebuilds its meshes
## ([code]alternative_hand_scene[/code]), after game code writes [code]show_hand_mesh[/code] or
## [code]enable_ghost_hand[/code], when [member GXDKPlayerAvatar.mode] changes in game, without a
## model (it falls back to the GXDK hands) and when the avatar node is added or removed.
## Usage: [code]res://tests/test_avatar_representation.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAIN_RIG := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const HAND_SCENE := "res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf"
const HANDS := GXDKPlayerAvatar.Mode.GXDK_HANDS
const ARMS := GXDKPlayerAvatar.Mode.IK_ARMS
const BODY := GXDKPlayerAvatar.Mode.FULL_BODY
## z of the wall's face: the controllers go 0.25 m past it, so the ghost hand would show.
const WALL_FACE := -0.6

var _failures: Array[String] = []
var _trackers: Array[XRControllerTracker] = []
var _hand_trackers: Array[XRHandTracker] = []
var _player: Node3D
var _origin: Node3D
var _avatar: GXDKPlayerAvatar
var _hands: Array[Node3D] = []
var _reach := -0.35


func _ready() -> void:
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6))
	Bench.add_box(self, Vector3(0, 1.5, WALL_FACE - 0.1), Vector3(3, 3, 0.2))
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	for plain in [false, true]:
		await _test_representations(plain)
		await _test_hand_rebuild(plain)
		await _test_game_writes(plain)
		await _test_runtime_switch(plain)
		await _test_missing_model(plain)
		await _test_avatar_removed(plain)
		await _test_hand_tracking(plain)
	await _test_avatar_added()
	await _test_hand_added()
	await _test_two_avatars()
	await _test_warnings()
	Bench.finish(get_tree(), "avatar_representation", _failures)


# In each representation only its own thing is drawn, at rest and with the hand held by a wall.
func _test_representations(plain: bool) -> void:
	for mode in 3:
		await _setup(mode, plain)
		var where := "%s/%s" % [_kind(plain), Bench.MODE_NAMES[mode]]
		await _settle(-0.35)
		_expect(where + " at rest", mode)
		await _settle(WALL_FACE - 0.25)
		_expect(where + " against the wall", mode, true)
		await _teardown()


# The hand builds its meshes again (a new hand scene): the new ones follow the representation.
func _test_hand_rebuild(plain: bool) -> void:
	for mode in [ARMS, BODY]:
		await _setup(mode, plain)
		for h in _hands:
			h.set("alternative_hand_scene", load(HAND_SCENE))
		await _settle(WALL_FACE - 0.25)
		_expect("%s/%s after alternative_hand_scene" % [_kind(plain), Bench.MODE_NAMES[mode]],
			mode, true)
		await _teardown()


# Game code (or the remote inspector) writes the hand's own switches while the avatar draws.
func _test_game_writes(plain: bool) -> void:
	await _setup(ARMS, plain)
	for h in _hands:
		h.set("show_hand_mesh", true)
		h.set("enable_ghost_hand", true)
	await _settle(WALL_FACE - 0.25)
	_expect("%s/IK_ARMS after show_hand_mesh = true" % _kind(plain), ARMS, true)
	_avatar.mode = HANDS
	await _settle(WALL_FACE - 0.25)
	_expect("%s/GXDK_HANDS after show_hand_mesh = true" % _kind(plain), HANDS, true)
	for h in _hands:
		_check(h.get("show_hand_mesh") == true and h.get("enable_ghost_hand") == true,
			"%s: the hand keeps what the game wrote" % _kind(plain))
	await _teardown()
	# A hand the game hides stays hidden in every representation.
	await _setup(HANDS, plain)
	for h in _hands:
		h.set("show_hand_mesh", false)
		h.set("enable_ghost_hand", false)
	for mode in [ARMS, HANDS]:
		_avatar.mode = mode
		await _settle(WALL_FACE - 0.25)
		for side in 2:
			_check(_visuals(_hands[side]).is_empty(), "%s/%s: a hand hidden by the game stays hidden (%s)"
				% [_kind(plain), Bench.MODE_NAMES[mode], _visuals(_hands[side])])
	for h in _hands:
		_check(h.get("show_hand_mesh") == false and h.get("enable_ghost_hand") == false,
			"%s: the avatar does not write the hand's switches" % _kind(plain))
	await _teardown()


# The mode changes in game, also twice in a frame.
func _test_runtime_switch(plain: bool) -> void:
	await _setup(HANDS, plain)
	var changes: Array[int] = []
	_avatar.mode_changed.connect(func(m: int) -> void: changes.append(m))
	for mode in [ARMS, BODY, HANDS, BODY, ARMS, HANDS]:
		_avatar.mode = mode
		await _settle(WALL_FACE - 0.25)
		_expect("%s: switched to %s" % [_kind(plain), Bench.MODE_NAMES[mode]], mode, true)
	_check(changes == [ARMS, BODY, HANDS, BODY, ARMS, HANDS],
		"%s: mode_changed once per switch (%s)" % [_kind(plain), changes])
	_avatar.mode = ARMS
	_avatar.mode = HANDS
	await _settle(-0.35)
	_expect("%s: two switches in a frame" % _kind(plain), HANDS)
	_avatar.mode = HANDS
	_avatar.mode = BODY
	await _settle(-0.35)
	_expect("%s: two switches in a frame, to the body" % _kind(plain), BODY)
	await _teardown()


# Without a model, or with one without a skeleton, the GXDK hands are the representation.
func _test_missing_model(plain: bool) -> void:
	await _setup(ARMS, plain)
	_avatar.arms_scene = null
	await _settle(WALL_FACE - 0.25)
	_check(_avatar.get_active_mode() == HANDS, "%s: no arms model, the hands apply" % _kind(plain))
	_expect("%s: IK_ARMS without a model" % _kind(plain), HANDS, true)
	var no_skeleton := PackedScene.new()
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = BoxMesh.new()
	root.add_child(mesh)
	mesh.owner = root
	no_skeleton.pack(root)
	root.free()
	_avatar.arms_scene = no_skeleton
	await _settle(-0.35)
	_check(_avatar.get_active_mode() == HANDS,
		"%s: a model without a skeleton, the hands apply" % _kind(plain))
	_expect("%s: IK_ARMS with a model without a skeleton" % _kind(plain), HANDS)
	_avatar.arms_scene = load(Bench.ARMS_MODEL)
	await _settle(-0.35)
	_expect("%s: the arms model is back" % _kind(plain), ARMS)
	await _teardown()


# The avatar leaves (removed from the tree or freed): the hands show again; back in, it rules.
func _test_avatar_removed(plain: bool) -> void:
	await _setup(BODY, plain)
	_origin.remove_child(_avatar)
	await _settle(WALL_FACE - 0.25)
	_expect_hands("%s: avatar out of the tree" % _kind(plain), true)
	_origin.add_child(_avatar)
	await _settle(WALL_FACE - 0.25)
	_expect("%s: avatar back in the tree" % _kind(plain), BODY, true)
	_avatar.queue_free()
	await _settle(WALL_FACE - 0.25)
	_expect_hands("%s: avatar freed" % _kind(plain), true)
	_avatar = null
	await _teardown()


# With hand tracking the same rule holds.
func _test_hand_tracking(plain: bool) -> void:
	for mode in 3:
		await _setup(mode, plain)
		_add_hand_trackers()
		await _settle(-0.35)
		_expect("%s/%s with hand tracking" % [_kind(plain), Bench.MODE_NAMES[mode]], mode)
		await _settle(WALL_FACE - 0.25)
		_expect("%s/%s with hand tracking against the wall" % [_kind(plain),
			Bench.MODE_NAMES[mode]], mode, true)
		_remove_hand_trackers()
		await _teardown()


# An avatar added in game to a rig that had none.
func _test_avatar_added() -> void:
	_player = (load(PLAIN_RIG) as PackedScene).instantiate()
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	_hands = [_origin.get_node("LeftCollisionHand"), _origin.get_node("RightCollisionHand")]
	_avatar = null
	await _settle(-0.35)
	_expect_hands("rig without an avatar")
	_avatar = _new_avatar(ARMS)
	_origin.add_child(_avatar)
	await _settle(WALL_FACE - 0.25)
	_expect("avatar added in game", ARMS, true)
	await _teardown()


# A hand that arrives after the avatar was built (the rig adds it later) is drawn by it too.
func _test_hand_added() -> void:
	_player = Bench.make_player(ARMS)
	_origin = _player.get_node("XROrigin3D")
	for node_name in ["RightCollisionHand", "RightForearmCollision"]:
		var node := _origin.get_node(node_name)
		_origin.remove_child(node)
		node.free()
	add_child(_player)
	_avatar = _origin.get_node("GXDKPlayerAvatar")
	_hands = [_origin.get_node("LeftCollisionHand")]
	(_origin.get_node("XRCamera3D") as Node3D).position = Vector3(0, 1.6, 0)
	await _settle(-0.35)
	_check(_avatar.get_active_mode() == ARMS and _visuals(_hands[0]).is_empty(),
		"one hand missing: the arms are drawn and the left hand is hidden")
	_check(_has_warning(_avatar, "right_hand_path"), "one hand missing: the avatar warns")
	var new_hand := GXDKAvatarCollisionHand.new()
	new_hand.name = "RightCollisionHand"
	new_hand.hand = 1
	_origin.add_child(new_hand)
	_hands.append(new_hand)
	await _settle(WALL_FACE - 0.25)
	_expect("hand added after the avatar", ARMS, true)
	_check(not _has_warning(_avatar, "right_hand_path"), "hand added: no warning left")
	await _teardown()


# Two avatars on the same hands: the first one in the tree rules and the other warns.
func _test_two_avatars() -> void:
	await _setup(ARMS, false)
	var second := _new_avatar(HANDS)
	second.name = "SecondAvatar"
	_origin.add_child(second)
	await _settle(-0.35)
	_expect("two avatars, the first one rules", ARMS)
	_check(second.get_active_mode() == HANDS and second.get_model() == null,
		"the second avatar builds nothing")
	_check(_has_warning(second, "another GXDKPlayerAvatar"),
		"the second avatar warns (%s)" % [second._get_configuration_warnings()])
	_check(not _has_warning(_avatar, "another GXDKPlayerAvatar"), "the first avatar does not warn")
	await _teardown()


# Configuration warnings of an inconsistent set-up.
func _test_warnings() -> void:
	await _setup(ARMS, false)
	_check(_avatar._get_configuration_warnings().is_empty(),
		"a complete set-up has no warnings (%s)" % [_avatar._get_configuration_warnings()])
	_avatar.arms_scene = null
	_check(_has_warning(_avatar, "arms_scene"), "IK_ARMS without arms_scene warns")
	_avatar.mode = BODY
	_check(not _has_warning(_avatar, "arms_scene") and not _has_warning(_avatar, "body_scene"),
		"FULL_BODY with body_scene does not warn about the model")
	_avatar.body_scene = null
	_check(_has_warning(_avatar, "body_scene"), "FULL_BODY without body_scene warns")
	_avatar.mode = HANDS
	_check(_avatar._get_configuration_warnings().is_empty(), "GXDK_HANDS needs no model")
	_avatar.left_hand_path = ^"../Nothing"
	_check(_has_warning(_avatar, "left_hand_path"), "a hand path that finds nothing warns")
	_avatar.left_hand_path = ^"../XRCamera3D"
	_check(_has_warning(_avatar, "left_hand_path"), "a hand path to another kind of node warns")
	_avatar.left_hand_path = ^"../RightCollisionHand"
	_check(_has_warning(_avatar, "same"), "both paths to the same hand warn")
	_avatar.left_hand_path = ^"../LeftCollisionHand"
	_avatar.camera_path = ^"../Nothing"
	_check(_has_warning(_avatar, "camera_path"), "a camera path that finds nothing warns")
	await _teardown()
	await _setup(ARMS, true)
	_check(_has_warning(_avatar, "GXDKAvatarCollisionHand"),
		"arms on plain GXDKCollisionHands warn about what is missing")
	_avatar.mode = HANDS
	_check(not _has_warning(_avatar, "GXDKAvatarCollisionHand"),
		"GXDK_HANDS on plain hands does not warn")
	await _teardown()


func _setup(mode: int, plain: bool) -> void:
	if plain:
		_player = (load(PLAIN_RIG) as PackedScene).instantiate()
		_player.get_node("XROrigin3D").add_child(_new_avatar(mode))
	else:
		_player = Bench.make_player(mode)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	_avatar = _origin.get_node("GXDKPlayerAvatar")
	_hands = [_origin.get_node("LeftCollisionHand"), _origin.get_node("RightCollisionHand")]
	(_origin.get_node("XRCamera3D") as Node3D).position = Vector3(0, 1.6, 0)
	await _settle(-0.35)


func _new_avatar(mode: int) -> GXDKPlayerAvatar:
	var avatar := GXDKPlayerAvatar.new()
	avatar.name = "GXDKPlayerAvatar"
	avatar.arms_scene = load(Bench.ARMS_MODEL)
	avatar.body_scene = load(Bench.BODY_MODEL)
	avatar.mode = mode
	return avatar


func _teardown() -> void:
	_player.queue_free()
	await get_tree().physics_frame
	await get_tree().process_frame


# Moves both controllers to [param z] in front of the player and waits for the hands.
func _settle(z: float) -> void:
	for i in 40:
		var now := lerpf(_reach, z, minf((i + 1) / 20.0, 1.0))
		for side in 2:
			var pose := Transform3D(Basis(), Vector3(-0.2 if side == 0 else 0.2, 1.2, now))
			Bench.set_grip_pose(_trackers[side], _origin, pose)
			if not _hand_trackers.is_empty():
				_hand_trackers[side].set_pose(&"default",
					_origin.global_transform.affine_inverse() * pose, Vector3(), Vector3(),
					XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		await get_tree().physics_frame
	_reach = z
	await get_tree().process_frame
	await get_tree().process_frame


func _add_hand_trackers() -> void:
	for side in 2:
		var t := XRHandTracker.new()
		t.name = &"/user/hand_tracker/left" if side == 0 else &"/user/hand_tracker/right"
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
			else XRPositionalTracker.TRACKER_HAND_RIGHT
		t.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
		t.has_tracking_data = true
		XRServer.add_tracker(t)
		_hand_trackers.append(t)


func _remove_hand_trackers() -> void:
	for t in _hand_trackers:
		XRServer.remove_tracker(t)
	_hand_trackers.clear()


# What the representation [param mode] must draw: the GXDK hands or the model, never both.
# With [param held] the hand is held back by the wall and the GXDK hands show their ghost.
func _expect(where: String, mode: int, held := false) -> void:
	if mode == HANDS:
		_expect_hands(where, held)
		_check(_avatar == null or _avatar.get_model() == null, "%s: no model" % where)
		return
	_check(_avatar.get_active_mode() == mode and _avatar.get_model() != null
		and _model_drawn(), "%s: the model is drawn" % where)
	for side in 2:
		var seen := _visuals(_hands[side])
		_check(seen.is_empty(), "%s: hand %d still draws %s" % [where, side, seen])


func _expect_hands(where: String, held := false) -> void:
	for side in 2:
		var seen := _visuals(_hands[side])
		var meshes := seen.filter(func(p: String) -> bool: return not p.begins_with("ghost:"))
		var ghosts := seen.size() - meshes.size()
		_check(meshes.size() == 1, "%s: hand %d draws its mesh once (%s)" % [where, side, seen])
		if held:
			_check(ghosts == 1, "%s: hand %d draws its ghost (%s)" % [where, side, seen])


func _model_drawn() -> bool:
	for n in _avatar.get_model().find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).is_visible_in_tree():
			return true
	return false


# Everything the hand node draws: its visible geometry (the ghost hand's with "ghost:").
func _visuals(hand: Node) -> Array:
	var out := []
	_collect(hand, hand, false, out)
	return out


func _collect(hand: Node, node: Node, ghost: bool, out: Array) -> void:
	for c in node.get_children(true):
		var is_ghost := ghost or (c is Node3D and (c as Node3D).top_level and node == hand)
		if c is GeometryInstance3D and (c as GeometryInstance3D).is_visible_in_tree():
			out.append(("ghost:" if is_ghost else "") + String(hand.get_path_to(c)))
		_collect(hand, c, is_ghost, out)


func _has_warning(avatar: GXDKPlayerAvatar, text: String) -> bool:
	for w in avatar._get_configuration_warnings():
		if w.contains(text):
			return true
	return false


func _kind(plain: bool) -> String:
	return "plain hand" if plain else "avatar hand"


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
