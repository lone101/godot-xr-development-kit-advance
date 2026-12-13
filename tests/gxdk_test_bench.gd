#-------------------------------------------------------------------------------
# gxdk_test_bench.gd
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

extends RefCounted

## Utilities of the kit's headless test bench (KIT-05).
##
## The tests live in [code]tests/[/code] (with [code].gdignore[/code], out of the addon) and run in
## a host project where the kit is in [code]res://addons/gxdk_advance/[/code] and the
## tests in [code]res://tests/[/code] ([code]check.py --tests[/code]). Each test prints
## [code]OK[/code] or [code]FAIL <reason>[/code] and exits with code 0 or 1.[br]
## Without a headset there is no tracking: the controllers are simulated with fake
## [XRControllerTracker]s and the player's camera is placed by hand. For screenshots,
## [method desktop_camera] gives a [GXDKFreeCamera] without keyboard and [method capture] uses
## [method GXDKDesktopSimulator.capture_viewport] (the whole desktop simulator is tested in
## [code]test_desktop_simulator[/code]).[br]
## The bench runs on simulated time ([code]check.py[/code] passes [code]--fixed-fps 60[/code]):
## every frame advances 1/60 s whatever the machine's load. A test waits frames
## ([method physics_frames], [method seconds_to_frames]), never the wall clock.


const AVATAR_SCENE := \
	"res://addons/gxdk_advance/body/gxdk_avatar_character_body_3d.tscn"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"
const BODY_MODEL := "res://tests/models/gxdk_test_mannequin_body.glb"
const MODE_NAMES := ["GXDK_HANDS", "IK_ARMS", "FULL_BODY"]


## Test arguments (what comes after [code]--[/code] on the command line).
static func args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


## Argument [param i] as an integer, or [param default] if missing.
static func arg_int(i: int, default: int) -> int:
	var a := args()
	return int(a[i]) if a.size() > i and a[i] != "" else default


## Argument [param i] as text, or [param default] if missing.
static func arg_str(i: int, default: String) -> String:
	var a := args()
	return a[i] if a.size() > i and a[i] != "" else default


## True if there is a window (screenshots can be taken).
static func can_capture() -> bool:
	return DisplayServer.get_name() != "headless"


## Player of [code]body/gxdk_avatar_character_body_3d.tscn[/code] with the sample mannequin, in
## mode [param mode] (0 GXDK hands, 1 IK arms, 2 full body). Not added to the tree.
static func make_player(mode: int) -> Node3D:
	var player := (load(AVATAR_SCENE) as PackedScene).instantiate() as Node3D
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar")
	avatar.set("arms_scene", load(ARMS_MODEL))
	avatar.set("body_scene", load(BODY_MODEL))
	avatar.set("mode", mode)
	return player


## Fake tracker of controller [param side] (0 left, 1 right), registered in the [XRServer].
static func add_controller_tracker(side: int) -> XRControllerTracker:
	var t := new_controller_tracker(side)
	XRServer.add_tracker(t)
	return t


## Fake tracker of controller [param side] (0 left, 1 right), not yet registered. The first value
## of a button emits its release: give the inputs first, then [method XRServer.add_tracker].
static func new_controller_tracker(side: int) -> XRControllerTracker:
	var t := XRControllerTracker.new()
	t.name = &"left_hand" if side == 0 else &"right_hand"
	t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
		else XRPositionalTracker.TRACKER_HAND_RIGHT
	return t


## Removes [param trackers] from the [XRServer] and empties the array.
static func remove_trackers(trackers: Array) -> void:
	for t: XRTracker in trackers:
		if t:
			XRServer.remove_tracker(t)
	trackers.clear()


## Puts the controller at [param pose] (in the world; converted to [param origin]'s space).
static func set_grip_pose(tracker: XRControllerTracker, origin: Node3D, pose: Transform3D) -> void:
	tracker.set_pose(&"grip", origin.global_transform.affine_inverse() * pose, Vector3(),
		Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## Basis of controller [param side] (0 left, 1 right) with its palm facing [param dir] (-X on the
## right hand, +X on the left) and its Y axis as close to [param up] as possible.
static func palm_toward(dir: Vector3, up: Vector3, side := 1) -> Basis:
	var x := -dir.normalized() if side == 1 else dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


## Waits [param n] physics frames. [param before_each], if given, is called before each one
## (to keep the simulated controllers' poses and inputs).
static func physics_frames(tree: SceneTree, n: int, before_each := Callable()) -> void:
	for i in n:
		if before_each.is_valid():
			before_each.call()
		await tree.physics_frame


## Waits [param n] process (rendered) frames.
static func process_frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame


## Physics frames that make [param seconds] of simulated time (at least 1).
static func seconds_to_frames(seconds: float) -> int:
	return maxi(1, ceili(seconds * Engine.physics_ticks_per_second))


## Static box (with a mesh if [param color] is not transparent).
static func add_box(parent: Node, pos: Vector3, size: Vector3,
		color := Color.TRANSPARENT) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	if color.a > 0.0:
		body.add_child(box_mesh(size, color))
	body.position = pos
	parent.add_child(body)
	return body


## Box mesh of a flat colour.
static func box_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	return mi


## Neutral light and background for the screenshots.
static func add_environment(parent: Node) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	light.shadow_enabled = true
	parent.add_child(light)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.55, 0.6, 0.65)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	parent.add_child(we)


## Desktop camera for the screenshots: without an XR session nobody makes the [XRCamera3D]
## current and the window is black. It is a [GXDKFreeCamera] without keyboard or mouse, made
## current and placed with [method look_from].
static func desktop_camera(parent: Node) -> GXDKFreeCamera:
	var cam := GXDKFreeCamera.new()
	cam.name = "DesktopCamera"
	cam.near = 0.01
	cam.input_enabled = false
	parent.add_child(cam)
	cam.current = true
	return cam


## Places [param cam] at [param from] looking at [param to].
static func look_from(cam: GXDKFreeCamera, from: Vector3, to: Vector3) -> void:
	cam.look_from(from, to)


## Saves a screenshot of the window to [param folder]/[param file_name].png (if there is a window).
static func capture(tree: SceneTree, folder: String, file_name: String) -> void:
	if folder == "" or not can_capture():
		return
	for i in 4:
		await tree.process_frame
	await GXDKDesktopSimulator.capture_viewport(tree.root.get_viewport(),
		folder.path_join(file_name + ".png"))


## Palm of the physical hand [param hand] in the world.
static func palm(hand: Node3D) -> Transform3D:
	return hand.global_transform * (hand.call("get_palm_frame") as Transform3D)


## World position of the bones [param bones] of [param skel] as they end up after the modifiers
## (index -> [Vector3]). Outside the modifiers' pass the skeleton gives the pose without IK, so
## they are read when [signal Skeleton3D.skeleton_updated] is emitted.
static func read_bones(tree: SceneTree, skel: Skeleton3D, bones: Array) -> Dictionary:
	var out := {}
	var read := func() -> void:
		if out.is_empty():
			for b: int in bones:
				out[b] = skel.global_transform * skel.get_bone_global_pose(b).origin
	skel.skeleton_updated.connect(read)
	await tree.process_frame
	await tree.process_frame
	skel.skeleton_updated.disconnect(read)
	return out


## What the renderer skins the vertices of [param bone] with, before the bind pose: the bone's
## global pose scaled along the bone's own axes by its skin scale
## ([method Skeleton3D.set_bone_skin_scale], which the bone's children do not inherit; checked
## against the rendering server in [code]test_bone_stretch[/code]). Read it when
## [signal Skeleton3D.skeleton_updated] is emitted to get the pose after the modifiers.
static func skinning_pose(skel: Skeleton3D, bone: int) -> Transform3D:
	return skel.get_bone_global_pose(bone).scaled_local(skel.get_bone_skin_scale(bone))


## Prints the result and exits: [code]OK <name>[/code] without failures, otherwise
## [code]FAIL <name>: ...[/code].
static func finish(tree: SceneTree, test_name: String, failures: Array[String]) -> void:
	if failures.is_empty():
		print("OK %s" % test_name)
		tree.quit(0)
	else:
		print("FAIL %s: %s" % [test_name, "; ".join(failures)])
		tree.quit(1)
