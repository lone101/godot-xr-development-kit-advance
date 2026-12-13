#-------------------------------------------------------------------------------
# test_physics_engine.gd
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

## Headless test of [method GXDKPhysicsMonitor.is_jolt] and its warning (fork issue #90, patch
## P13): which engine runs is read from the server Godot started, and that agrees with how the
## server behaves (Godot Physics reports its active bodies, Jolt always 0). With
## [code]DEFAULT[/code] (the test host's setting) the answer is the running engine: Godot Physics
## on Godot 4.8. Setting the value by hand gives Jolt only for [code]"Jolt Physics"[/code].
## Usage: [code]res://tests/test_physics_engine.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var setting: Variant = ProjectSettings.get_setting(GXDKPhysicsMonitor.PHYSICS_ENGINE_SETTING)
	var running := GXDKPhysicsMonitor.get_running_engine()
	print("setting %s, running %s, Godot %s" % [setting, running,
		Engine.get_version_info().string])
	_expect(running in GXDKPhysicsMonitor.SERVER_CLASSES, "the running engine is known (%s)" % running)

	# The server's own behaviour: an awake body is an active object for Godot Physics; Jolt
	# always says 0.
	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	add_child(body)
	await Bench.physics_frames(get_tree(), 3)
	var active := PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS)
	print("active objects reported with one awake body: %d" % active)
	_expect((active == 0) == (running == GXDKPhysicsMonitor.JOLT),
		"the server behaves as %s (%d active objects)" % [running, active])

	# DEFAULT: the running engine decides.
	var warning := GXDKPhysicsMonitor.get_engine_warning()
	if str(setting) == GXDKPhysicsMonitor.DEFAULT_ENGINE:
		_expect(GXDKPhysicsMonitor.is_jolt() == (running == GXDKPhysicsMonitor.JOLT),
			"with DEFAULT, is_jolt() follows the running engine (%s)" % GXDKPhysicsMonitor.is_jolt())
		if running == "GodotPhysics3D":
			_expect(warning.contains("\"DEFAULT\" (Godot Physics)"),
				"the warning says DEFAULT is Godot Physics: %s" % warning)
	print("warning: %s" % warning)
	_expect(warning.is_empty() == GXDKPhysicsMonitor.is_jolt(), "a warning only without Jolt")

	# Each value by hand.
	for value: String in [GXDKPhysicsMonitor.JOLT, "GodotPhysics3D", "Dummy"]:
		ProjectSettings.set_setting(GXDKPhysicsMonitor.PHYSICS_ENGINE_SETTING, value)
		_expect(GXDKPhysicsMonitor.is_jolt() == (value == GXDKPhysicsMonitor.JOLT),
			"\"%s\": is_jolt() %s" % [value, GXDKPhysicsMonitor.is_jolt()])
		_expect(GXDKPhysicsMonitor.get_engine_warning().is_empty() == (value == GXDKPhysicsMonitor.JOLT),
			"\"%s\": warning \"%s\"" % [value, GXDKPhysicsMonitor.get_engine_warning()])
	ProjectSettings.set_setting(GXDKPhysicsMonitor.PHYSICS_ENGINE_SETTING, setting)

	body.queue_free()
	Bench.finish(get_tree(), "physics_engine", _failures)


func _expect(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
