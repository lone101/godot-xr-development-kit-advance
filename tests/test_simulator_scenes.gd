#-------------------------------------------------------------------------------
# test_simulator_scenes.gd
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

extends Node

## Headless test of [GXDKDesktopSimulator] as an autoload across scene changes, and of
## [GXDKStageBase] without staging (patch P19): the simulator claims the stage's [XRCamera3D] but
## leaves a scene's own [Camera3D] current (#43), its status line hides while another camera is
## current (#44), it turns off in a scene marked with [constant GXDKDesktopSimulator.DISABLE_MARK]
## and on again in the next one (#45), and a stage run on its own changes and reloads scenes with
## [method GXDKStageBase.load_scene] and [method GXDKStageBase.reset_scene] (#46). An explicit
## [method GXDKDesktopSimulator.activate] from a new scene that keeps it off (its path in
## [member GXDKDesktopSimulator.disabled_path_prefixes]) stays, so does a
## [method GXDKDesktopSimulator.deactivate] from one that does not, and the next scene change
## applies its rule again (#109).
## A driver hangs from the root (like an autoload) so it survives the scene changes.
## Usage: [code]res://tests/test_simulator_scenes.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const STAGE := "res://tests/gxdk_test_stage.tscn"
const MARKED_STAGE := "res://tests/gxdk_test_stage_no_simulator.tscn"


func _ready() -> void:
	var driver := Driver.new()
	driver.name = "SimulatorScenesDriver"
	get_tree().root.add_child.call_deferred(driver)


## Runs the checks from the root, where scene changes do not free it.
class Driver:
	extends Node

	var _sim: GXDKDesktopSimulator
	var _failures: Array[String] = []

	func _ready() -> void:
		_sim = GXDKDesktopSimulator.new()
		_sim.name = "DesktopSimulator"
		get_parent().add_child(_sim)
		await Bench.process_frames(get_tree(), 3)
		if not _sim.is_active():
			_failures.append("it does not activate as an autoload without XR")
		await _check_cameras()
		await _check_unstaged_and_marked()
		await _check_explicit()
		Bench.finish(get_tree(), "simulator_scenes", _failures)

	func _check_cameras() -> void:
		get_tree().change_scene_to_file(STAGE)
		await Bench.process_frames(get_tree(), 5)
		var cam := _sim.get_xr_camera()
		if cam == null or not cam.current:
			_failures.append("the stage's XRCamera3D is not made current")
			return
		var hud := _sim.get_node("GXDKDesktopSimulatorHUD") as CanvasLayer
		if not hud.visible:
			_failures.append("the status line is hidden with the simulator's camera current")
		# A scene's own camera (a cutscene, a capture camera) stays current.
		var own := Camera3D.new()
		own.name = "OwnCamera"
		get_tree().current_scene.add_child(own)
		own.current = true
		await Bench.process_frames(get_tree(), 5)
		print("own camera current after 5 frames: %s; status line visible: %s" % [own.current,
			hud.visible])
		if not own.current:
			_failures.append("the simulator takes the current camera from the scene's Camera3D")
		if hud.visible:
			_failures.append("the status line shows while another camera is current")
		# Without that camera, the simulator takes the camera back.
		own.queue_free()
		await Bench.process_frames(get_tree(), 5)
		if not cam.current:
			_failures.append("the XRCamera3D is not current again when the other camera goes")
		if not hud.visible:
			_failures.append("the status line does not come back with the simulator's camera")

	func _check_unstaged_and_marked() -> void:
		var stage := get_tree().current_scene as GXDKStageBase
		if stage == null:
			_failures.append("the current scene is not a GXDKStageBase")
			return
		if stage.is_staged():
			_failures.append("is_staged() is true without a GXDKStaging")
		stage.load_scene(MARKED_STAGE)
		await Bench.process_frames(get_tree(), 5)
		var marked := get_tree().current_scene as GXDKStageBase
		print("after load_scene(): %s; simulator active: %s" % [
			marked.scene_file_path if marked else "none", _sim.is_active()])
		if marked == null or marked.scene_file_path != MARKED_STAGE:
			_failures.append("load_scene() without staging does not change scene")
			return
		if _sim.is_active():
			_failures.append("the simulator stays on in a scene with %s" %
				GXDKDesktopSimulator.DISABLE_MARK)
		marked.reset_scene()
		await Bench.process_frames(get_tree(), 5)
		var reloaded := get_tree().current_scene
		if reloaded == marked or reloaded == null or reloaded.scene_file_path != MARKED_STAGE:
			_failures.append("reset_scene() without staging does not reload the scene")
			return
		if _sim.is_active():
			_failures.append("the simulator turns on again in the reloaded marked scene")
		(reloaded as GXDKStageBase).load_scene(STAGE)
		await Bench.process_frames(get_tree(), 5)
		print("back on an unmarked stage; simulator active: %s" % _sim.is_active())
		if not _sim.is_active():
			_failures.append("the simulator does not turn on again in an unmarked scene")

	# Changes to [param path] calling [param call] on the simulator as the new scene's _ready()
	# would: after it is added and before the simulator's next _process().
	func _change_calling(path: String, call: StringName) -> void:
		if not call.is_empty():
			get_tree().scene_changed.connect(Callable(_sim, call), CONNECT_ONE_SHOT)
		get_tree().change_scene_to_file(path)
		await Bench.process_frames(get_tree(), 5)

	func _check_explicit() -> void:
		_sim.disabled_path_prefixes = PackedStringArray([STAGE])
		await _change_calling(STAGE, &"activate")
		print("activate() from a disabled scene's _ready(): active %s" % _sim.is_active())
		if not _sim.is_active():
			_failures.append("activate() from a disabled scene's _ready() is undone")
		_sim.disabled_path_prefixes = PackedStringArray()
		await _change_calling(STAGE, &"deactivate")
		print("deactivate() from an enabled scene's _ready(): active %s" % _sim.is_active())
		if _sim.is_active():
			_failures.append("deactivate() from an enabled scene's _ready() is undone")
		await _change_calling(MARKED_STAGE, &"")
		await _change_calling(STAGE, &"")
		print("the next scene changes apply their rules: active %s" % _sim.is_active())
		if not _sim.is_active():
			_failures.append("after an explicit call, the next scene change does not apply its rule")
