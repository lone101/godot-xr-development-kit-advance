#-------------------------------------------------------------------------------
# gxdk_finger_pose_session.gd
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
extends VBoxContainer

## Editor only: what the "GXDK Finger Poses" dock edits, and how (the dock,
## [code]gxdk_finger_pose_dock.gd[/code], extends it with its panel): the edit mode on a hand,
## the draft and the applied [GXDKHandProfile], the final poses, the preview, the check and the
## files. Its functions are what the panel, the gizmo ([code]gxdk_finger_pose_gizmo.gd[/code])
## and the tests use.


#region Constants
const RIG := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_rig.gd"
const PREVIEW := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_preview.gd"
## The kit's own files are never written.
const KIT_FOLDER := "res://addons/gxdk_advance/"
const SIDE_NAMES: Array[String] = ["Left", "Right", "Both (mirrored)"]
const FINGER_LABELS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]
## Limits (degrees) of the sliders, the same as [GXDKFingerPoses]': spread and the three curls.
const PARAM_RANGES: Array[Vector2] = [Vector2(-20, 20), Vector2(-10, 90), Vector2(0, 90),
	Vector2(0, 90)]
const ROLL_RANGE := Vector2(-90, 90)
## Limits (degrees) of the thumb's twist slider, the same as [GXDKFingerPoses]'.
const TWIST_RANGE := Vector2(-45, 45)
## In-between states of the free preview: name, trigger, grip, index on the trigger, thumb on the
## controller (as [method GXDKControllerFingersModifier3D.compute_closures] takes them; -1 =
## only near, with the modifier's weight). The first one uses the closure sliders.
const STATES: Array = [
	["Closure sliders", 0.0, 0.0, 0.0, 0.0],
	["Thumb near the controller", 0.0, 0.0, 0.0, -1.0],
	["Index near the trigger", 0.0, 0.0, -1.0, 0.0],
	["Trigger half pressed", 0.5, 0.0, 1.0, 0.0],
	["Grip a quarter pressed", 0.0, 0.25, 0.0, 0.0],
	["Grip pressed, thumb on", 0.0, 1.0, 0.0, 1.0],
	["Everything pressed", 1.0, 1.0, 1.0, 1.0],
]
## How often (s) the check runs again after a change.
const CHECK_TIME := 0.3
#endregion


#region Public variables
## true while in the edit mode.
var editing: bool:
	get:
		return _editing
## The node whose hand is edited (null outside the edit mode).
var target: Node3D:
	get:
		return _target if _editing else null
## The rig that poses the hand ([code]gxdk_finger_pose_rig.gd[/code]; null outside the edit mode).
var rig: RefCounted:
	get:
		return _rig
## The applied profile (what the game uses once saved).
var profile: GXDKHandProfile:
	get:
		return _profile
## The draft being edited and shown.
var draft: GXDKHandProfile:
	get:
		return _draft
## The final pose being edited (a dictionary of the rig's [code]FINAL_POSES[/code]).
var final_pose: Dictionary:
	get:
		return load(RIG).find_final_pose(_final)
## Where each finger (0 thumb … 4 little) takes its values from in the edited final pose, so
## that every finger is editable in every final pose: per finger, the rig's
## [code]finger_source()[/code] ([code]final[/code], [code]pose[/code], [code]weight[/code]) and
## [code]edited[/code], the draft's pose that holds it. In a final pose that is a controller state
## (the rig's [code]state_of()[/code]) a finger that is not of it is either [code]own[/code] (set
## apart in that state: [code]edited[/code] is the draft's state pose) or [code]inherited[/code]
## (it shows the pose its closure is at, from [code]final[/code]): editing it sets it apart in this
## state only (the dock's [code]own_finger()[/code]; its [code]inherit_finger()[/code] makes it
## inherit again); both have [code]state[/code]. In "Thumb at rest" the other fingers are those
## of "Hand at rest" (the same controller state): editing them edits that one. Empty
## dictionaries outside the edit mode.
var finger_sources: Array:
	get:
		var out := []
		var state: String = load(RIG).state_of(final_pose)
		for f in 5:
			var src: Dictionary = {}
			if _rig and _editing and _draft:
				if state != "" and not f in final_pose["fingers"] \
						and _draft.has_state_finger(state, f):
					src = {"final": final_pose, "pose": final_pose["pose"], "weight": 1.0,
						"edited": _draft.get_state_pose(state), "state": state, "own": true}
				else:
					src = _rig.finger_source(final_pose, f).duplicate()
					if not src.is_empty():
						src["edited"] = _draft.get_pose(src["pose"])
						if state != "" and not f in final_pose["fingers"]:
							src["state"] = state
							src["inherited"] = true
			out.append(src)
		return out
## The draft's pose that holds the final pose being edited.
var pose: GXDKFingerPoses:
	get:
		return _draft.get_pose(final_pose["pose"]) if _draft else null
## true while the preview shows the edited final pose (not the free preview).
var showing_final: bool:
	get:
		return not _free
## Names of the final poses whose draft is not applied yet.
var unapplied: Array[String]:
	get:
		var out: Array[String] = []
		if _draft == null:
			return out
		var rig_script: GDScript = load(RIG)
		var applied := _profile if _profile else GXDKHandProfile.new()
		for fp: Dictionary in rig_script.FINAL_POSES:
			if rig_script.final_differs(fp, _draft, applied):
				out.append(fp["name"])
		return out
## The proposal's notes (what it changed from the kit's poses).
var proposal_notes: Array[String]:
	get:
		return _proposal_notes
## Sides shown and edited (0 left, 1 right).
var sides: Array[int]:
	get:
		var out: Array[int] = []
		if _rig == null:
			return out
		for s: int in _rig.get_sides():
			if _side == 2 or _side == s:
				out.append(s)
		return out
## Closures (finger -> 0..1) and grab weight the preview shows now: [code][closures, held][/code].
var preview: Array:
	get:
		if _rig == null:
			return [{}, 0.0]
		if not _free:
			return _rig.final_closures(final_pose)
		if _state == 0:
			return [_rig.uniform(_closure), _held]
		var st: Array = STATES[_state]
		var c: GXDKControllerFingersModifier3D = _rig.controller
		var trigger_on: float = c.trigger_proximity_weight if st[3] < 0.0 else st[3]
		var thumb_on: float = c.thumb_proximity_weight if st[4] < 0.0 else st[4]
		return [c.compute_closures(st[1], st[2], trigger_on, thumb_on), 0.0]
## The problems of the last check ([method check_now]).
var problems: Array[Dictionary]:
	get:
		return _problems
## The last check, as plain text.
var report_text: String:
	get:
		return _report_text
## The editor's undo history (null before [code]setup()[/code]).
var undo_redo: EditorUndoRedoManager:
	get:
		return _plugin.get_undo_redo() if _plugin else null
#endregion



#region Private variables
var _plugin: EditorPlugin
var _rig: RefCounted
var _target: Node3D
var _closed_target: Node
var _editing := false
var _previews: Array[Node] = []       # GXDK hands put under the target for the preview
var _modifiers: Array[Node] = []      # preview modifiers on the shown skeletons
var _profile: GXDKHandProfile         # the applied profile
var _draft: GXDKHandProfile           # what is edited and shown
var _profile_owner: Object            # where the profile goes when applied (or null)
var _profile_property := ""
var _last_profile: GXDKHandProfile
var _final := "rest"
var _side := 2
var _free := false                    # free preview (sliders or an in-between state)
var _state := 0
var _closure := 0.0
var _held := 0.0
var _syncing := false
var _dirty := true
var _revision := 0                    # edit count: the preview modifiers evaluate again on change
var _check_timer := 0.0
var _problems: Array[Dictionary] = []
var _report_text := ""
var _proposal_notes: Array[String] = []
var _report_bbcode := ""
var _dialog: EditorFileDialog
var _merge_backup := ""               # copy made by save_profile() with merge, for the next status
#endregion


#region Public functions
## Edits the final pose [param final_name]; the preview shows it as the game does.
func select_final_pose(final_name: String) -> void:
	if (load(RIG).find_final_pose(final_name) as Dictionary).is_empty():
		return
	_final = final_name
	_free = false
	_changed()
	_sync()

## Shows the left (0), right (1) or both (2) hands.
func set_side(side: int) -> void:
	_side = side
	_update_previews()
	_changed()
	_sync()


## Free preview: every finger at [param closure] (0 relaxed, 0.5 on the controller, 1 closed).
func set_closure(closure: float) -> void:
	_free = true
	_state = 0
	_closure = clampf(closure, 0.0, 1.0)
	_changed()
	_sync()


## Free preview: weight of the grab pose.
func set_held(held: float) -> void:
	_free = true
	_state = 0
	_held = clampf(held, 0.0, 1.0)
	_changed()
	_sync()


## Free preview: one of [constant STATES] (0 = the closure sliders).
func set_state(state: int) -> void:
	_free = true
	_state = state
	_changed()
	_sync()


## Sets [param property] of the draft's pose that holds its finger in the edited final pose
## ([member finger_sources]) to [param value], with undo. A property of the draft itself (a
## finger's copy from rest, [constant GXDKHandProfile.REST_RELATIVE_PROPERTIES]) is set on the
## draft.
func set_pose_value(property: String, value: Variant) -> void:
	var finger := _finger_of_property(property)
	if finger >= 0 and not property in GXDKHandProfile.REST_RELATIVE_PROPERTIES \
			and (finger_sources[finger] as Dictionary).get("inherited", false):
		_own(finger, {property: value}, "GXDK: Finger pose " + property)
		return
	var edited: Object = _draft if property in GXDKHandProfile.REST_RELATIVE_PROPERTIES \
		else _pose_of_property(property)
	if edited == null or edited.get(property) == value:
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Finger pose " + property, UndoRedo.MERGE_ENDS, edited)
	undo.add_do_property(edited, property, value)
	undo.add_undo_property(edited, property, edited.get(property))
	undo.commit_action()
	_changed()


## Sets the draft's roll of joint [param joint] (0..2) of finger [param finger] (0 thumb … 4
## little) to [param radians], with undo.
func set_roll(finger: int, joint: int, radians: float) -> void:
	if _draft == null:
		return
	var prop: String = GXDKHandProfile.ROLL_PROPERTIES[finger]
	var r: Vector3 = _draft.get(prop)
	var before := r
	r[joint] = radians
	if r.is_equal_approx(before):
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Finger roll", UndoRedo.MERGE_ENDS, _draft)
	undo.add_do_property(_draft, prop, r)
	undo.add_undo_property(_draft, prop, before)
	undo.commit_action()
	_changed()


## Makes the proposal for every pose of this hand again (see the class description), in the
## draft, with undo (without it, [param with_undo] false: the edit mode's first proposal).
func propose(with_undo := true) -> Array[String]:
	if _rig == null:
		return []
	var rig_script: GDScript = load(RIG)
	var proposal: GXDKHandProfile = rig_script.draft_of(null)
	_rig.profile = proposal
	_proposal_notes = _rig.propose()
	_rig.profile = _draft
	if with_undo:
		_copy_into_draft(proposal, rig_script.FINAL_POSES, "GXDK: Propose finger poses")
	else:
		_set_draft(proposal)
	_set_status("Proposal for this hand: %s. Check each pose and apply it." % (
		"; ".join(_proposal_notes) if not _proposal_notes.is_empty()
		else "the kit's poses fit as they are"), false)
	_sync()
	return _proposal_notes


## The edited final pose back to the kit's values in the draft (its fingers; their roll to 0),
## with undo.
func kit_pose() -> void:
	var rig_script: GDScript = load(RIG)
	_copy_into_draft(rig_script.draft_of(null), [final_pose], "GXDK: Kit finger pose")
	_set_status("%s: the kit's values (not applied yet)." % final_pose["label"], false)


## The edited final pose back to what is applied (its unapplied changes are dropped), with undo.
func revert_pose() -> void:
	_copy_into_draft(_applied_or_new(), [final_pose], "GXDK: Revert finger pose")
	_set_status("%s: back to the applied one." % final_pose["label"], false)


## Drops every unapplied change: the draft is the applied profile again, in one undo step.
func reset() -> void:
	if not _editing:
		return
	_copy_into_draft(_applied_or_new(), load(RIG).FINAL_POSES, "GXDK: Reset finger poses")
	_set_status("Reset: the draft is the applied profile again.", false)
	_sync()


## Applies the final pose [param final_name] (empty = the edited one): its fingers (and their
## roll) go from the draft to the profile, which is saved and given to the avatar or hand it came
## from. A profile without a file asks where to save it first.
func apply_pose(final_name := "") -> Error:
	if not _editing:
		return ERR_UNCONFIGURED
	var rig_script: GDScript = load(RIG)
	var fp: Dictionary = rig_script.find_final_pose(final_name if final_name != "" else _final)
	if fp.is_empty():
		return ERR_INVALID_PARAMETER
	if _needs_file(func() -> void: apply_pose(fp["name"])):
		return ERR_FILE_BAD_PATH
	_copy_into_profile([fp])
	var err := _commit()
	if err == OK:
		var backup := _take_merge_backup()
		_set_status("Applied: %s (saved in %s%s).%s" % [fp["label"], _profile.resource_path,
			_owner_text(", used by "), (" Its other poses were kept; the file before: %s."
			% backup) if backup != "" else ""], false)
	_sync()
	return err


## Applies every final pose, saves the profile and leaves the edit mode. "Thumb up" only if the
## profile has one or the draft's differs from the kit's: applying it turns the thumb up on in
## game.
func apply() -> Error:
	if not _editing:
		return ERR_UNCONFIGURED
	if _needs_file(func() -> void: apply()):
		return ERR_FILE_BAD_PATH
	var rig_script: GDScript = load(RIG)
	var finals: Array = []
	for fp: Dictionary in rig_script.FINAL_POSES:
		if fp["pose"] != "thumb_up" or (_profile and _profile.thumb_up_pose) \
				or rig_script.final_differs(fp, _draft, GXDKHandProfile.new()):
			finals.append(fp)
	var replaced: Array[String] = []
	if _merge_backup != "":
		for fp: Dictionary in finals:
			if rig_script.final_differs(fp, _draft, _profile):
				replaced.append(fp["label"])
	_copy_into_profile(finals)
	var err := _commit()
	if err != OK:
		_sync()
		return err
	_closed_target = _target
	_end_session()
	var backup := _take_merge_backup()
	var note := (" It was already a hand profile; replaced in it: %s (the file before: %s)."
		% [", ".join(replaced) if not replaced.is_empty() else "nothing", backup]) \
		if backup != "" else ""
	_set_status("Applied: %s is saved%s. Press 'Edit' to change it again.%s" % [
		_profile.resource_path, _owner_text(" and used by "), note], false)
	_sync()
	return OK


## Saves the profile as [param path] (a [code].tres[/code]; not in the kit's folder): the poses
## without a file of their own go inside it. What is applied is saved; the draft is not.[br]
## A file that is already another [GXDKHandProfile] is first copied as
## [code]<path>.<date>.bak[/code] (rename it back to recover it). With [param merge] (applying a
## profile that has no file yet) that profile is not overwritten: it becomes the one edited, and
## applying changes only what is applied in it (the rest of its poses stay). A file that is
## another kind of resource is refused.
func save_profile(path: String, merge := false) -> Error:
	if path.begins_with(KIT_FOLDER):
		_set_status("The kit's folder is not written: choose a folder of the game.", true)
		return ERR_FILE_NO_PERMISSION
	var existing: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if existing != null and not existing is GXDKHandProfile:
		_set_status("%s is a %s, not a GXDKHandProfile: choose another file." % [path,
			existing.get_class()], true)
		return ERR_INVALID_DATA
	var backup := ""
	if existing != null and existing != _profile:
		backup = _backup(path)
		if backup == "":
			return ERR_CANT_CREATE
		if merge:
			_profile = existing as GXDKHandProfile
			_last_profile = _profile
			_merge_backup = backup
			_set_status(("%s is already a hand profile: it is edited from now on, and applying "
				+ "changes only what is applied in it (the file before: %s).") % [path, backup],
				false)
			_sync()
			return OK
	if _profile == null:
		_profile = GXDKHandProfile.new()
	var err := ResourceSaver.save(_profile, path)
	if err == OK:
		_profile.take_over_path(path)
		_last_profile = _profile
		_set_status("Profile saved: " + path + ((" (the file before: %s)" % backup)
			if backup != "" else ""), false)
	else:
		_set_status("The profile could not be saved (error %d)." % err, true)
	_sync()
	return err


## Edits the profile in [param path] instead: the draft becomes it.
func load_profile(path: String) -> Error:
	var p := ResourceLoader.load(path) as GXDKHandProfile
	if p == null:
		_set_status("%s is not a GXDKHandProfile." % path, true)
		return ERR_INVALID_DATA
	_use_profile(p)
	_set_status("Editing the profile " + path, false)
	return OK


## Edits a new profile, starting from a proposal for this hand.
func new_profile() -> void:
	_use_profile(null)
	propose()


## Saves the draft's pose that holds the edited final pose as a file of its own, [param path]
## (not in the kit's folder), and the profile uses that file for it from then on: other
## profiles can use it too.
func save_pose(path: String) -> Error:
	if path.begins_with(KIT_FOLDER):
		_set_status("The kit's folder is not written: choose a folder of the game.", true)
		return ERR_FILE_NO_PERMISSION
	var pose_name: String = final_pose["pose"]
	var copy := pose.duplicate() as GXDKFingerPoses
	var err := ResourceSaver.save(copy, path)
	if err != OK:
		_set_status("The pose could not be saved (error %d)." % err, true)
		return err
	copy.take_over_path(path)
	if _profile == null:
		_profile = GXDKHandProfile.new()
	# A file is saved: no undo, as when applying.
	_profile.set_pose(pose_name, copy)
	_set_status("The %s pose is saved as %s and applied." % [pose_name, path], false)
	_sync()
	return OK


## The draft's pose that holds the edited final pose takes the values of the
## [GXDKFingerPoses] in [param path] (every finger), with undo.
func load_pose(path: String) -> Error:
	var loaded := ResourceLoader.load(path) as GXDKFingerPoses
	if loaded == null or _draft == null:
		_set_status("%s is not a GXDKFingerPoses." % path, true)
		return ERR_INVALID_DATA
	var values := {}
	for f in 5:
		for p: String in load(RIG).finger_properties(f):
			values[p] = loaded.get(p)
	_set_values(pose, values, "GXDK: Load finger pose")
	_set_status("%s has the values of %s (not applied yet)." % [final_pose["pose"], path],
		false)
	return OK


## Runs the check now on the edited final pose, the fist and holding, on the sides shown;
## returns the problems (see the rig's [code]check()[/code]), each with its [code]final[/code].
func check_now() -> Array[Dictionary]:
	_problems.clear()
	var lines: Array[String] = []
	if _rig == null:
		return _problems
	var finals: Array[String] = [_final]
	for f: String in ["fist", "holding"]:
		if not f in finals:
			finals.append(f)
	for final_name in finals:
		var fp: Dictionary = _rig.find_final_pose(final_name)
		var c: Array = _rig.final_closures(fp)
		var found: Array[Dictionary] = []
		for s in sides:
			found.append_array(_rig.check(s, _rig.evaluate(s, c[0], c[1])))
		for f in found:
			f["final"] = final_name
		_problems.append_array(found)
		if found.is_empty():
			lines.append("[color=green]%s: ok[/color]" % fp["label"])
		else:
			for f in found:
				lines.append("[color=orange]%s: %s[/color]" % [fp["label"], _rig.describe(f)])
	_report_bbcode = "\n".join(lines)
	_report_text = RegEx.create_from_string("\\[/?color[^\\]]*\\]").sub(_report_bbcode, "", true)
	_check_timer = 0.0
	_on_checked()
	return _problems


## Shows the changes made to the draft from outside the panel (the gizmo's drags).
func refresh() -> void:
	_changed()
	_sync()
#endregion


#region Private functions
# The panel shows the state again (the dock does it).
func _sync() -> void:
	pass


# A line of the panel's status (the dock shows it).
func _set_status(_text: String, _error: bool) -> void:
	pass


# The check ran (the dock shows its report).
func _on_checked() -> void:
	pass


# Something changed: the gizmo now, the check in a moment.
func _changed() -> void:
	_dirty = true
	_revision += 1
	_check_timer = 0.0
	if _editing and is_instance_valid(_target):
		_target.update_gizmos()


# Starts the edit mode on the hand [param node] shows (see the class description). With
# [param keep], it goes on with that draft.
func _begin_session(node: Node3D, keep: GXDKHandProfile = null) -> void:
	var r: RefCounted = load(RIG).new()
	_profile_owner = null
	_profile_property = ""
	var found: GXDKHandProfile = null
	var skel: Skeleton3D = null
	var bones := {}
	var only_side := -1
	if node is GXDKPlayerAvatar:
		var avatar := node as GXDKPlayerAvatar
		skel = avatar.get_skeleton()
		bones = avatar.get_bones()
		if skel:
			_profile_owner = avatar
			_profile_property = "body_hand_profile" \
				if avatar.get_active_mode() == GXDKPlayerAvatar.Mode.FULL_BODY \
				else "arms_hand_profile"
			found = avatar.get(_profile_property)
	else:
		if node is GXDKAvatarCollisionHand:
			_profile_owner = node
			_profile_property = "finger_profile"
			found = (node as GXDKAvatarCollisionHand).finger_profile
			only_side = (node as GXDKAvatarCollisionHand).hand
		skel = _find_skeleton(node)
	if found == null and _profile_owner == null:
		found = _last_profile
	var ok := false
	var avatar_side: bool = skel != null and (r.detect(skel, 0, bones) == r.AVATAR
		or r.detect(skel, 1, bones) == r.AVATAR)
	if avatar_side:
		ok = r.setup_avatar(skel, GXDKHandProfile.new(), bones)
	elif skel and (r.detect(skel, 0) == r.GXDK or r.detect(skel, 1) == r.GXDK):
		r.setup_gxdk(skel if r.detect(skel, 0) == r.GXDK else null,
			skel if r.detect(skel, 1) == r.GXDK else null, GXDKHandProfile.new())
		ok = true
	else:
		# Nothing to pose: the GXDK hands, under the node, only while editing.
		var hands: Array[Skeleton3D] = [null, null]
		for s in 2:
			if only_side >= 0 and s != only_side:
				continue
			var hand := (load(GXDKPlayerAvatar.GXDK_HAND_SCENES[s]) as PackedScene) \
				.instantiate() as Node3D
			hand.name = "GXDKFingerPosePreview" + SIDE_NAMES[s]
			hand.position = Vector3(-0.1 if s == 0 else 0.1, 0.0, 0.0) if only_side < 0 \
				else Vector3.ZERO
			node.add_child(hand, false, Node.INTERNAL_MODE_BACK)
			_previews.append(hand)
			hands[s] = r._find_skeleton(hand)
		r.setup_gxdk(hands[0], hands[1], GXDKHandProfile.new())
		ok = true
	if not ok or not r.is_valid():
		r.dispose()
		_end_session()
		_set_status(("%s has no hand to pose: select a GXDKPlayerAvatar with a model, a model "
			+ "with a humanoid skeleton or any other 3D node (for the GXDK hands).") % node.name,
			true)
		return
	_rig = r
	_target = node
	_profile = found
	_editing = true
	var shown := {}
	for s: int in _rig.get_sides():
		var sk: Skeleton3D = _rig.get_skeleton(s)
		if shown.has(sk):
			continue
		shown[sk] = true
		var mod: SkeletonModifier3D = load(PREVIEW).new()
		mod.name = "GXDKFingerPosePreviewModifier"
		mod.set("rig", _rig)
		sk.add_child(mod, false, Node.INTERNAL_MODE_BACK)
		_modifiers.append(mod)
	if only_side >= 0 or _rig.get_sides().size() == 1:
		_side = _rig.get_sides()[0]
	_update_previews()
	_free = false
	if keep:
		_set_draft(keep)
	else:
		_set_draft(load(RIG).draft_of(_profile))
		_proposal_notes.clear()
		if not _has_file(_profile):
			# A profile that is not saved yet starts from a proposal for this hand.
			propose(false)
	_set_status("Editing the fingers of %s (%s)%s" % [node.name, "avatar model"
		if _rig.kind == _rig.AVATAR else "GXDK hand", (". Proposal: " + "; ".join(
			_proposal_notes) + ".") if not _proposal_notes.is_empty() else "."], false)
	check_now()
	node.update_gizmos()


func _end_session() -> void:
	var was := _target
	for m: Node in _modifiers:
		if is_instance_valid(m):
			m.get_parent().remove_child(m)
			m.queue_free()
	_modifiers.clear()
	for p: Node in _previews:
		if is_instance_valid(p):
			p.get_parent().remove_child(p)
			p.queue_free()
	_previews.clear()
	if _rig:
		_rig.dispose()
	_rig = null
	_target = null
	_editing = false
	_problems.clear()
	if was and is_instance_valid(was):
		was.update_gizmos()


func _set_draft(d: GXDKHandProfile) -> void:
	_draft = d
	if _rig:
		_rig.profile = d
	_changed()


# Edits [param p] from now on (null = a new profile); the draft becomes it.
func _use_profile(p: GXDKHandProfile) -> void:
	_profile = p
	if p:
		_last_profile = p
	_set_draft(load(RIG).draft_of(p))
	_sync()


# Copies [param path] as [code]<path>.<date>.bak[/code] (Godot does not import it): the path of
# the copy, or "" (with the status) if it could not be made.
func _backup(path: String) -> String:
	var stamp := Time.get_datetime_string_from_system(false).replace("-", "").replace(":", "")
	var backup := "%s.%s.bak" % [path, stamp]
	var n := 1
	while FileAccess.file_exists(backup):
		n += 1
		backup = "%s.%s-%d.bak" % [path, stamp, n]
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(path),
		ProjectSettings.globalize_path(backup))
	if err != OK:
		_set_status("%s could not be copied before writing it (error %d): nothing was saved."
			% [path, err], true)
		return ""
	return backup


# The copy of the profile file just taken over (save_profile() with merge), once.
func _take_merge_backup() -> String:
	var backup := _merge_backup
	_merge_backup = ""
	return backup


func _applied_or_new() -> GXDKHandProfile:
	return _profile if _profile else GXDKHandProfile.new()


static func _has_file(p: GXDKHandProfile) -> bool:
	return p != null and not p.resource_path.is_empty() and not "::" in p.resource_path


# true if the profile has no file yet: it asks for one and calls [param then] once saved.
func _needs_file(then: Callable) -> bool:
	if _has_file(_profile):
		return false
	_ask_path(true, "Save the hand profile", func(path: String) -> void:
		if save_profile(path, true) == OK:
			then.call())
	return true


# The fingers (and roll) of [param finals] from [param from] into the draft, in one undo step.
func _copy_into_draft(from: GXDKHandProfile, finals: Array, action: String) -> void:
	if _draft == null:
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action(action, UndoRedo.MERGE_DISABLE, _draft)
	_add_copy(undo, from, _draft, finals)
	undo.commit_action()
	_changed()
	_sync()


# Finger (0 thumb … 4 little) whose pose property is [param property], or -1.
static func _finger_of_property(property: String) -> int:
	var rig_script: GDScript = load(RIG)
	for f in 5:
		if property in rig_script.finger_properties(f):
			return f
	return -1


# Sets inherited finger [param f] apart in the edited final pose, starting from the values it
# shows now and then [param values] (property -> value), in one undo step [param action].
func _own(f: int, values: Dictionary, action: String) -> void:
	var state: String = load(RIG).state_of(final_pose)
	var p := _draft.get_state_pose(state)
	if p == null:
		return
	var props: Array[String] = load(RIG).finger_properties(f)
	var c: Array = _rig.final_closures(final_pose)
	_rig.controller.use_profile(_draft)
	var shown: PackedFloat32Array = _rig.controller.get_finger_values(f, c[0], c[1])
	var undo := _plugin.get_undo_redo()
	undo.create_action(action, UndoRedo.MERGE_DISABLE, _draft)
	for i in props.size():
		var v: Variant = true if i == 0 else shown[i - 1]
		v = values.get(props[i], v)
		undo.add_do_property(p, props[i], v)
		undo.add_undo_property(p, props[i], p.get(props[i]))
	undo.commit_action()
	_changed()
	_sync()


# The draft's pose that holds the finger of the pose property [param property] in the edited
# final pose (that of the final pose itself if no finger has it).
func _pose_of_property(property: String) -> GXDKFingerPoses:
	var rig_script: GDScript = load(RIG)
	for f in 5:
		if property in rig_script.finger_properties(f):
			var src: Dictionary = finger_sources[f]
			return src["edited"] if not src.is_empty() else pose
	return pose


# The fingers (and roll) of [param finals] from the draft into the profile: a pose the profile
# does not have, or one of the kit's files, becomes its own copy first. Applying is saving files,
# so it has no undo (the profile, with a file, and its new poses, without one, would also fall
# in two different histories): what is applied is changed by editing and applying again.
func _copy_into_profile(finals: Array) -> void:
	if _profile == null:
		_profile = GXDKHandProfile.new()
	var rig_script: GDScript = load(RIG)
	for fp: Dictionary in finals:
		var pose_name: String = fp["pose"]
		var mine := _profile.get_pose(pose_name)
		if mine == null or mine.resource_path.begins_with(KIT_FOLDER):
			mine = _profile.get_pose_or_default(pose_name).duplicate() as GXDKFingerPoses
			_profile.set_pose(pose_name, mine)
		var src := _draft.get_pose_or_default(pose_name)
		for f: int in fp["fingers"]:
			for p: String in rig_script.finger_properties(f):
				mine.set(p, src.get(p))
			for r: String in rig_script.profile_properties(f):
				_profile.set(r, _draft.get(r))
		rig_script.copy_state(fp, _draft, _profile)
	_changed()


func _add_copy(undo: EditorUndoRedoManager, from: GXDKHandProfile, to: GXDKHandProfile,
		finals: Array) -> void:
	var rig_script: GDScript = load(RIG)
	for fp: Dictionary in finals:
		var src := from.get_pose_or_default(fp["pose"])
		var dst := to.get_pose(fp["pose"])
		for f: int in fp["fingers"]:
			for p: String in rig_script.finger_properties(f):
				if dst.get(p) != src.get(p):
					undo.add_do_property(dst, p, src.get(p))
					undo.add_undo_property(dst, p, dst.get(p))
			for r: String in rig_script.profile_properties(f):
				if to.get(r) != from.get(r):
					undo.add_do_property(to, r, from.get(r))
					undo.add_undo_property(to, r, to.get(r))
		var dst_state := to.get_state_pose(rig_script.state_of(fp))
		if dst_state:
			var values: Dictionary = rig_script.state_values(fp, from, dst_state)
			for p: String in values:
				undo.add_do_property(dst_state, p, values[p])
				undo.add_undo_property(dst_state, p, dst_state.get(p))


# Saves the profile's pose files (not the kit's) and the profile, and gives it to the avatar or
# hand it came from (saving the scene then).
func _commit() -> Error:
	for pose_name: String in GXDKHandProfile.POSE_NAMES:
		var pose := _profile.get_pose(pose_name)
		if pose and not pose.resource_path.is_empty() and not "::" in pose.resource_path \
				and not pose.resource_path.begins_with(KIT_FOLDER):
			var e := ResourceSaver.save(pose, pose.resource_path)
			if e != OK:
				_set_status("%s could not be saved (error %d)." % [pose.resource_path, e], true)
				return e
	var err := ResourceSaver.save(_profile, _profile.resource_path)
	if err != OK:
		_set_status("The profile could not be saved (error %d)." % err, true)
		return err
	_last_profile = _profile
	if _profile_owner and is_instance_valid(_profile_owner) \
			and _profile_owner.get(_profile_property) != _profile:
		var undo := _plugin.get_undo_redo()
		undo.create_action("GXDK: Use hand profile", UndoRedo.MERGE_DISABLE, _profile_owner)
		undo.add_do_property(_profile_owner, _profile_property, _profile)
		undo.add_undo_property(_profile_owner, _profile_property,
			_profile_owner.get(_profile_property))
		undo.commit_action()
		err = EditorInterface.save_scene()
		if err != OK:
			_set_status("The profile is saved, but the scene could not be (error %d): save it "
				% err + "with Ctrl+S.", true)
	return err


# Shows the preview GXDK hands of the sides shown.
func _update_previews() -> void:
	for p: Node in _previews:
		if is_instance_valid(p):
			(p as Node3D).visible = _side == 2 or p.name.ends_with(SIDE_NAMES[_side])


func _set_values(obj: Object, values: Dictionary, action: String) -> void:
	var undo := _plugin.get_undo_redo()
	undo.create_action(action, UndoRedo.MERGE_DISABLE, obj)
	for p: String in values:
		undo.add_do_property(obj, p, values[p])
		undo.add_undo_property(obj, p, obj.get(p))
	undo.commit_action()
	_changed()


func _owner_text(prefix: String) -> String:
	if _profile_owner == null or not is_instance_valid(_profile_owner):
		return ""
	var n := _profile_owner as Node
	return "%s%s.%s" % [prefix, n.name if n else "?", _profile_property]


func _ask_path(save: bool, title: String, callback: Callable) -> void:
	if _dialog == null:
		_dialog = EditorFileDialog.new()
		_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_dialog.add_filter("*.tres", "Resource")
		EditorInterface.get_base_control().add_child(_dialog)
	for c in _dialog.file_selected.get_connections():
		_dialog.file_selected.disconnect(c["callable"])
	_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE if save \
		else EditorFileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = title
	_dialog.file_selected.connect(callback, CONNECT_ONE_SHOT)
	_dialog.popup_file_dialog()


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null

#endregion
