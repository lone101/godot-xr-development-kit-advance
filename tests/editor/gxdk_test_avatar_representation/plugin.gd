#-------------------------------------------------------------------------------
# plugin.gd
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
extends EditorPlugin

# Test of the player's representation inside the headless editor (KIT-41, fork issue #75): a
# scene with three rigs whose GXDKPlayerAvatar is in IK_ARMS (hands that are a subclass of
# GXDKAvatarCollisionHand, hands that are a subclass of the plain GXDKCollisionHand, and the
# instanced gxdk_avatar_character_body_3d.tscn). The editor shows what the game shows, the GXDK
# hands or the model and never both: when the scene opens, after the inspector writes the hand's
# properties (hand, alternative_hand_scene, show_hand_mesh, material_override), after the hand's
# script reloads, when the avatar's mode or model changes, when the avatar leaves the tree, with
# two avatars on the same hands, and after saving and reopening the scene, which must hold
# nothing of it. It prints OK or FAIL and closes the editor.

const SCENE := "res://avatar_representation_test.tscn"
const RIG := "res://addons/gxdk_advance/body/gxdk_avatar_character_body_3d.tscn"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"
const BODY_MODEL := "res://tests/models/gxdk_test_mannequin_body.glb"
const HAND_SCENE := "res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf"
const HAND_SCRIPTS := ["res://avatar_representation_test_avatar_hand.gd",
	"res://avatar_representation_test_plain_hand.gd"]
const HAND_SOURCES := ["@tool\nextends GXDKAvatarCollisionHand\n\n@export var extra := 0\n",
	"@tool\nextends GXDKCollisionHand\n\n@export var extra := 0\n"]
const RIGS := ["AvatarHands", "PlainHands", "Instanced/XROrigin3D"]
const HANDS := GXDKPlayerAvatar.Mode.GXDK_HANDS
const ARMS := GXDKPlayerAvatar.Mode.IK_ARMS
const BODY := GXDKPlayerAvatar.Mode.FULL_BODY

var _fails: Array[String] = []
var _scene: Node


func _enter_tree() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails.append(what)


# Opens the scene [param path] and waits until it is the edited one and stays so: the editor may
# still be opening the scenes of its last session (another editor test's), which come to the
# front later.
func _open_scene(path: String) -> void:
	for attempt in 20:
		EditorInterface.open_scene_from_path(path)
		for wait in 2:
			await _frames(10)
			var root := EditorInterface.get_edited_scene_root()
			if root == null or root.scene_file_path != path:
				break
			if wait == 1:
				return


func _run() -> void:
	await _frames(10)
	var scripts: Array[Script] = []
	for i in 2:
		var file := FileAccess.open(HAND_SCRIPTS[i], FileAccess.WRITE)
		file.store_string(HAND_SOURCES[i])
		file.close()
		EditorInterface.get_resource_filesystem().update_file(HAND_SCRIPTS[i])
		scripts.append(load(HAND_SCRIPTS[i]) as Script)
	_write_scene(scripts)
	await _open_scene(SCENE)
	_scene = EditorInterface.get_edited_scene_root()
	_check(_scene != null and _scene.name == "AvatarRepresentationTest", "scene open")
	if _scene == null:
		await _finish()
		return
	_check(_hands(RIGS[0])[0] is GXDKAvatarCollisionHand
		and not _hands(RIGS[1])[0] is GXDKAvatarCollisionHand
		and _hands(RIGS[1])[0] is GXDKCollisionHand, "the rigs have the two kinds of hand")
	_expect_all("scene just opened", ARMS)

	# What the inspector (or a property restore) does to a hand that is in the tree.
	for rig in RIGS:
		for hand in _hands(rig):
			hand.set("hand", hand.get("hand"))
	await _frames(3)
	_expect_all("after writing 'hand'", ARMS)
	for rig in RIGS:
		for hand in _hands(rig):
			hand.set("alternative_hand_scene", load(HAND_SCENE))
	await _frames(3)
	_expect_all("after writing 'alternative_hand_scene'", ARMS)
	for rig in RIGS:
		for hand in _hands(rig):
			hand.set("alternative_hand_scene", null)
			hand.set("show_hand_mesh", false)
			hand.set("show_hand_mesh", true)
			hand.set("material_override", StandardMaterial3D.new())
			hand.set("material_override", null)
	await _frames(3)
	_expect_all("after writing 'show_hand_mesh' and 'material_override'", ARMS)

	# The hand's script reloads: the hand forgets who draws it and builds its mesh again.
	for i in 2:
		scripts[i].source_code = HAND_SOURCES[i] + "@export var more := 1\n"
		scripts[i].reload(true)
	await _frames(5)
	_check("more" in _hands(RIGS[0])[0] and "more" in _hands(RIGS[1])[0],
		"the hands' scripts reloaded")
	_expect_all("after the hand's script reloads", ARMS)

	# The avatar's selector.
	for mode in [HANDS, BODY, ARMS, HANDS]:
		for rig in RIGS:
			_avatar(rig).mode = mode
		await _frames(4)
		_expect_all("mode set to %s" % GXDKPlayerAvatar.Mode.keys()[mode], mode)
	# A reload while the hands draw themselves, then the arms: no hand mesh is left behind.
	for i in 2:
		scripts[i].source_code = HAND_SOURCES[i] + "@export var other := 2\n"
		scripts[i].reload(true)
	await _frames(5)
	_expect_all("GXDK_HANDS after the hand's script reloads", HANDS)
	for rig in RIGS:
		_avatar(rig).mode = ARMS
	await _frames(4)
	_expect_all("mode set to IK_ARMS after a reload in GXDK_HANDS", ARMS)
	for rig in RIGS:
		_avatar(rig).arms_scene = null
	await _frames(4)
	_expect_all("IK_ARMS without a model", HANDS)
	for rig in RIGS:
		_check("arms_scene" in "".join(_avatar(rig)._get_configuration_warnings()),
			"%s: IK_ARMS without a model warns" % rig)
		_avatar(rig).arms_scene = load(ARMS_MODEL)
	await _frames(4)
	_expect_all("the model is back", ARMS)

	# The avatar leaves the tree and comes back (delete and undo).
	var parents := {}
	var owners := {}
	for rig in RIGS:
		var avatar := _avatar(rig)
		parents[rig] = avatar
		owners[rig] = avatar.owner
		avatar.get_parent().remove_child(avatar)
	await _frames(4)
	_expect_all("avatar out of the tree", HANDS, false)
	for rig in RIGS:
		_scene.get_node(rig).add_child(parents[rig])
		(parents[rig] as Node).owner = owners[rig]
	await _frames(4)
	_expect_all("avatar back in the tree", ARMS)

	# A second avatar on the same hands draws nothing and says so.
	var seconds: Array[GXDKPlayerAvatar] = []
	for rig in RIGS:
		var second := GXDKPlayerAvatar.new()
		second.name = "SecondAvatar"
		_scene.get_node(rig).add_child(second)
		seconds.append(second)
	await _frames(4)
	_expect_all("with a second avatar in GXDK_HANDS", ARMS)
	for second in seconds:
		_check("another GXDKPlayerAvatar" in "".join(second._get_configuration_warnings())
			and second.get_model() == null, "the second avatar warns and draws nothing")
		second.free()
	await _frames(4)
	_expect_all("second avatar gone", ARMS)
	_check("GXDKAvatarCollisionHand" in "".join(_avatar(RIGS[1])._get_configuration_warnings())
		and _avatar(RIGS[0])._get_configuration_warnings().is_empty(),
		"arms on plain GXDKCollisionHands warn; on GXDKAvatarCollisionHands they do not")

	# Nothing of the preview goes to the scene file, and it opens the same.
	_check(EditorInterface.save_scene() == OK, "scene saved")
	var text := FileAccess.get_file_as_string(SCENE)
	for word in ["show_hand_mesh", "enable_ghost_hand", "external_representation = true",
			"/GXDKPlayerAvatar", "visible = false"]:
		_check(not text.contains(word), "the saved scene has no '%s'" % word)
	EditorInterface.reload_scene_from_path(SCENE)
	await _frames(10)
	_scene = EditorInterface.get_edited_scene_root()
	_expect_all("scene saved and opened again", ARMS)
	for rig in RIGS:
		for hand in _hands(rig):
			_check(hand.get("show_hand_mesh") == true and hand.get("enable_ghost_hand") == true,
				"%s: the hand's own switches are untouched" % rig)
	await _finish()


func _write_scene(scripts: Array[Script]) -> void:
	var root := Node3D.new()
	root.name = "AvatarRepresentationTest"
	for plain in [false, true]:
		var origin := XROrigin3D.new()
		origin.name = "PlainHands" if plain else "AvatarHands"
		origin.position = Vector3(2.0 if plain else 0.0, 0, 0)
		root.add_child(origin)
		origin.owner = root
		var camera := XRCamera3D.new()
		camera.name = "XRCamera3D"
		camera.position = Vector3(0, 1.6, 0)
		origin.add_child(camera)
		camera.owner = root
		for side in 2:
			var hand := RigidBody3D.new()
			hand.set_script(scripts[1 if plain else 0])
			hand.name = "LeftCollisionHand" if side == 0 else "RightCollisionHand"
			hand.set("hand", side)
			hand.position = Vector3(-0.2 if side == 0 else 0.2, 1.2, -0.35)
			origin.add_child(hand)
			hand.owner = root
		var avatar := GXDKPlayerAvatar.new()
		avatar.name = "GXDKPlayerAvatar"
		origin.add_child(avatar)
		avatar.owner = root
	var player := (load(RIG) as PackedScene).instantiate() as Node3D
	player.name = "Instanced"
	player.position = Vector3(4, 0, 0)
	root.add_child(player)
	player.owner = root
	root.set_editable_instance(player, true)
	for rig in RIGS:
		var avatar := root.get_node(rig + "/GXDKPlayerAvatar") as GXDKPlayerAvatar
		avatar.arms_scene = load(ARMS_MODEL)
		avatar.body_scene = load(BODY_MODEL)
		avatar.mode = ARMS
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, SCENE)
	root.free()


func _avatar(rig: String) -> GXDKPlayerAvatar:
	return _scene.get_node(rig + "/GXDKPlayerAvatar") as GXDKPlayerAvatar


func _hands(rig: String) -> Array[Node]:
	return [_scene.get_node(rig + "/LeftCollisionHand"),
		_scene.get_node(rig + "/RightCollisionHand")]


# In [param mode] every rig draws the GXDK hands or the model, never both.
func _expect_all(where: String, mode: int, with_avatar := true) -> void:
	for rig in RIGS:
		if with_avatar:
			var avatar := _avatar(rig)
			_check(avatar.get_active_mode() == mode and (avatar.get_model() != null) == (mode != HANDS),
				"%s, %s: the avatar applies %s" % [where, rig, GXDKPlayerAvatar.Mode.keys()[mode]])
		var side := 0
		for hand in _hands(rig):
			var seen := _visuals(hand)
			if mode == HANDS:
				_check(seen.size() == 1, "%s, %s: hand %d draws its mesh once (%s)"
					% [where, rig, side, seen])
			else:
				_check(seen.is_empty(), "%s, %s: hand %d still draws %s" % [where, rig, side, seen])
			side += 1


func _visuals(hand: Node) -> Array:
	var out := []
	_collect(hand, hand, out)
	return out


func _collect(hand: Node, node: Node, out: Array) -> void:
	for c in node.get_children(true):
		if c is GeometryInstance3D and (c as GeometryInstance3D).is_visible_in_tree():
			out.append(String(hand.get_path_to(c)))
		_collect(hand, c, out)


func _finish() -> void:
	# Nothing is left for the next editor test: the editor would open this scene again.
	if EditorInterface.get_edited_scene_root() != null:
		EditorInterface.close_scene()
		await _frames(5)
	for file: String in [SCENE, HAND_SCRIPTS[0], HAND_SCRIPTS[0] + ".uid", HAND_SCRIPTS[1],
			HAND_SCRIPTS[1] + ".uid"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	if _fails.is_empty():
		print("OK editor_avatar_representation")
	else:
		print("FAIL editor_avatar_representation: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
