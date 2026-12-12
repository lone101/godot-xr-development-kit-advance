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

# Test of a GXDKPlayerAvatar whose script reloads inside the headless editor (fork issue #78):
# a reload makes a new script instance that forgets the model it built (it has no owner and is
# not saved), and the setters the editor restores rebuild it. Two rigs in IK_ARMS, one with the
# kit's GXDKPlayerAvatar and one with a subclass of it: after reloading the kit's script, the
# subclass's script, both several times, and then changing the mode, each avatar holds exactly
# the one model it reports with get_model() (or none with the GXDK hands). It prints OK or FAIL
# and closes the editor.

const SCENE := "res://avatar_reload_test.tscn"
const AVATAR_SCRIPT := "res://addons/gxdk_advance/body/gxdk_player_avatar.gd"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"
const BODY_MODEL := "res://tests/models/gxdk_test_mannequin_body.glb"
const SUB_SCRIPT := "res://avatar_reload_test_avatar.gd"
const SUB_SOURCE := "@tool\nextends GXDKPlayerAvatar\n\n@export var extra := 0\n"
const RIGS := ["KitAvatar", "SubclassAvatar"]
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
	var file := FileAccess.open(SUB_SCRIPT, FileAccess.WRITE)
	file.store_string(SUB_SOURCE)
	file.close()
	EditorInterface.get_resource_filesystem().update_file(SUB_SCRIPT)
	var sub := load(SUB_SCRIPT) as GDScript
	_write_scene(sub)
	await _open_scene(SCENE)
	_scene = EditorInterface.get_edited_scene_root()
	_check(_scene != null and _scene.name == "AvatarReloadTest", "scene open")
	if _scene == null:
		await _finish()
		return
	_expect_all("scene just opened", ARMS)

	# The kit's script reloads as the editor reloads a tool script, several times.
	var kit := load(AVATAR_SCRIPT) as GDScript
	for i in 3:
		_reload_like_editor(kit)
		await _frames(5)
		_expect_all("after reloading the kit's script (%d)" % (i + 1), ARMS)

	# The subclass's script changes and reloads.
	for i in 3:
		sub.source_code = SUB_SOURCE + "@export var more_%d := %d\n" % [i, i]
		_reload_like_editor(sub)
		await _frames(5)
		_check(("more_%d" % i) in _avatar(RIGS[1]), "the subclass's script reloaded (%d)" % (i + 1))
		_expect_all("after reloading the subclass's script (%d)" % (i + 1), ARMS)

	# Two reloads in the same frame, before any rebuild ran.
	_reload_like_editor(kit)
	_reload_like_editor(sub)
	await _frames(5)
	_expect_all("after two reloads in one frame", ARMS)

	# After the reloads the avatar still changes its model, and drops it with the GXDK hands.
	for mode in [BODY, HANDS, ARMS]:
		for rig in RIGS:
			_avatar(rig).mode = mode
		await _frames(4)
		_expect_all("mode set to %s after the reloads" % GXDKPlayerAvatar.Mode.keys()[mode], mode)

	# Nothing of the model goes to the scene file.
	_check(EditorInterface.save_scene() == OK, "scene saved")
	var text := FileAccess.get_file_as_string(SCENE)
	for rig in RIGS:
		_check(not text.contains("parent=\"%s/GXDKPlayerAvatar" % rig),
			"%s: the saved scene holds no model" % rig)
	await _finish()


func _write_scene(sub: GDScript) -> void:
	var root := Node3D.new()
	root.name = "AvatarReloadTest"
	for i in RIGS.size():
		var origin := XROrigin3D.new()
		origin.name = RIGS[i]
		origin.position = Vector3(2.0 * i, 0, 0)
		root.add_child(origin)
		origin.owner = root
		var camera := XRCamera3D.new()
		camera.name = "XRCamera3D"
		camera.position = Vector3(0, 1.6, 0)
		origin.add_child(camera)
		camera.owner = root
		for side in 2:
			var hand := GXDKAvatarCollisionHand.new()
			hand.name = "LeftCollisionHand" if side == 0 else "RightCollisionHand"
			hand.hand = side
			hand.position = Vector3(-0.2 if side == 0 else 0.2, 1.2, -0.35)
			origin.add_child(hand)
			hand.owner = root
		var avatar := GXDKPlayerAvatar.new()
		if i == 1:
			avatar.set_script(sub)
		avatar.name = "GXDKPlayerAvatar"
		avatar.arms_scene = load(ARMS_MODEL)
		avatar.body_scene = load(BODY_MODEL)
		avatar.mode = ARMS
		origin.add_child(avatar)
		avatar.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, SCENE)
	root.free()


# What the editor does when a tool script is saved: it keeps the stored properties of each node
# that uses it, takes the script off, reloads it, puts it back (a new script instance, whose
# private variables start empty) and writes the properties again, which runs their setters.
func _reload_like_editor(script: GDScript) -> void:
	var states := {}
	for rig in RIGS:
		var avatar := _avatar(rig)
		var uses := false
		var s: Script = avatar.get_script()
		while s != null:
			uses = uses or s == script
			s = s.get_base_script()
		if not uses:
			continue
		var state := {}
		for p in avatar.get_property_list():
			if p.usage & PROPERTY_USAGE_STORAGE and p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				state[p.name] = avatar.get(p.name)
		states[avatar] = [avatar.get_script(), state]
		avatar.set_script(null)
	script.reload(true)
	for node: Node in states:
		node.set_script(states[node][0])
		var state: Dictionary = states[node][1]
		for key: String in state:
			node.set(key, state[key])


func _avatar(rig: String) -> GXDKPlayerAvatar:
	return _scene.get_node(rig + "/GXDKPlayerAvatar") as GXDKPlayerAvatar


# Each avatar holds exactly the model it reports (none with the GXDK hands).
func _expect_all(where: String, mode: int) -> void:
	for rig in RIGS:
		var avatar := _avatar(rig)
		var children := avatar.get_children(true)
		var model := avatar.get_model()
		_check(avatar.get_active_mode() == mode,
			"%s, %s: the avatar applies %s" % [where, rig, GXDKPlayerAvatar.Mode.keys()[mode]])
		if mode == HANDS:
			_check(children.is_empty() and model == null,
				"%s, %s: no model left (children %s)" % [where, rig, _names(children)])
		else:
			_check(children.size() == 1 and model != null and children[0] == model,
				"%s, %s: one model, the reported one (children %s)" % [where, rig,
				_names(children)])


func _names(nodes: Array[Node]) -> String:
	var out := PackedStringArray()
	for n in nodes:
		out.append(String(n.name))
	return ", ".join(out)


func _finish() -> void:
	# Nothing is left for the next editor test: the editor would open this scene again.
	if EditorInterface.get_edited_scene_root() != null:
		EditorInterface.close_scene()
		await _frames(5)
	for path: String in [SCENE, SUB_SCRIPT, SUB_SCRIPT + ".uid"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _fails.is_empty():
		print("OK editor_avatar_reload")
	else:
		print("FAIL editor_avatar_reload: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
