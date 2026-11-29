#-------------------------------------------------------------------------------
# bench_physics_zones.gd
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

## Measurement (not a test): turning the physics of grabbables on and off by zones (KIT-09).
##
## Spreads [code]n[/code] boxes over [code]zones[/code] zones, each with an [Area3D] that detects
## the
## player. When the player enters, the zone moves its objects from the variant's inactive state to
## the active one; when it leaves, the other way round. With its own stopwatch it measures the full
## frame at rest, the peak of the activation and deactivation frames, how many bodies stay awake and
## whether a real [GXDKPickup] finds and lifts the object in the same frame. It appends a JSON line
## to [code]out[/code] and exits.
##
## Variants (far → on entering): [code]A[/code] asleep, [code]A0[/code] not asleep,
## [code]B1[/code] static freeze, [code]B1s[/code] B1 and asleep on unfreezing, [code]B2[/code]
## kinematic freeze, [code]C1[/code] process_mode disabled, [code]C2[/code] shape disabled,
## [code]C3[/code] out of the tree, [code]C4[/code] layer and mask at 0, [code]D[/code]
## StaticBody3D swapped for a RigidBody3D.
## Usage (launched by [code]tests/bench/measure_physics_zones.py[/code]):
## [code]--headless --fixed-fps 90 res://tests/bench/bench_physics_zones.tscn -- variant=A n=200
## zones=10 layout=loose seed=1 rest_frames=300 cycles=5 out=res.jsonl[/code]

## Inner node that timestamps the start and the end of the physics frame and the start of process.
class Clock:
	extends Node
	var bench: Node
	var first := true

	func _physics_process(_delta: float) -> void:
		if first:
			bench.on_physics_start()
		else:
			bench.on_physics_end()

	func _process(_delta: float) -> void:
		if first:
			bench.on_process_start()


const LAYER_FLOOR := GXDKPhysicsLayers.WORLD
const LAYER_OBJECT := GXDKPhysicsLayers.PICKABLE
const LAYER_ZONE := GXDKPhysicsLayers.ZONE
const LAYER_PLAYER := GXDKPhysicsLayers.PLAYER_PROBE
const BOX_SIZE := 0.15
const ZONE_SPACING := 12.0
const ZONE_RADIUS := 4.0
const FRAMES_AFTER := 150
const FAR_AWAY := Vector3(-50, 0, -50)

var variant := "A"
var n := 200
var zones := 10
var layout := "loose"
var out_path := "res.jsonl"
var bench_seed := 1
var rest_frames := 300
var cycles := 5

var _shape := BoxShape3D.new()
var _mesh := BoxMesh.new()
var _zone_nodes: Array[Node3D] = []
var _zone_objects: Array = []
var _zone_rest: Array = []
var _zone_active: Array[bool] = []
var _pending: Array = []
var _player: CharacterBody3D
var _controller: XRController3D
var _pickup: GXDKPickup

var _t_physics := 0
var _t_physics_prev := 0
var _t_physics_end := 0
var _code_us := 0.0
var _frame_us := PackedFloat64Array()
var _step_us := PackedFloat64Array()
var _code_log := PackedFloat64Array()
var _query_us := PackedFloat64Array()
var _last_closest = null
var _closest_before_step = null
var _result := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"variant": variant = kv[1]
			"n": n = int(kv[1])
			"zones": zones = int(kv[1])
			"layout": layout = kv[1]
			"out": out_path = kv[1]
			"seed": bench_seed = int(kv[1])
			"rest_frames": rest_frames = int(kv[1])
			"cycles": cycles = int(kv[1])
	seed(bench_seed)
	_shape.size = Vector3.ONE * BOX_SIZE
	_mesh.size = Vector3.ONE * BOX_SIZE
	var start := Clock.new()
	start.bench = self
	start.process_physics_priority = -1000
	start.process_priority = -1000
	add_child(start)
	var end := Clock.new()
	end.bench = self
	end.first = false
	end.process_physics_priority = 1000
	add_child(end)
	_build()
	_run.call_deferred()


static func engine_name() -> String:
	return "jolt" if ClassDB.class_exists("JoltPhysicsServer3D") else "godot"


#region Scene
func _build() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = LAYER_FLOOR
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000, 1, 1000)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)

	# Player: kinematic body that does not collide with the objects, with a real GXDKPickup.
	_player = CharacterBody3D.new()
	_player.collision_layer = LAYER_PLAYER
	_player.collision_mask = 0
	var capsule_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	capsule_shape.shape = capsule
	capsule_shape.position.y = 0.9
	_player.add_child(capsule_shape)
	_player.position = FAR_AWAY
	add_child(_player)
	var origin := XROrigin3D.new()
	_player.add_child(origin)
	_controller = XRController3D.new()
	_controller.tracker = &"right_hand"
	origin.add_child(_controller)
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = LAYER_FLOOR | LAYER_OBJECT
	_controller.add_child(_pickup)
	# The right hand's normal is +X: it is turned so that it points upwards.
	_controller.rotation = Vector3(0, 0, PI / 2)

	var per_zone := n / zones
	for z in range(zones):
		var zone := Node3D.new()
		zone.name = "Zone%d" % z
		zone.position = Vector3((z % 10) * ZONE_SPACING, 0, (z / 10) * ZONE_SPACING)
		add_child(zone)
		var area := Area3D.new()
		area.collision_layer = LAYER_ZONE
		area.collision_mask = LAYER_PLAYER
		area.monitorable = false
		var area_shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = ZONE_RADIUS
		area_shape.shape = sphere
		area.add_child(area_shape)
		zone.add_child(area)
		area.body_entered.connect(_on_zone_body.bind(z, true))
		area.body_exited.connect(_on_zone_body.bind(z, false))
		_zone_nodes.append(zone)
		_zone_active.append(false)
		var objects := []
		var rest := []
		for i in range(per_zone):
			var p: Vector3
			if layout == "stacks":
				var column := i / 4
				p = Vector3((column % 6) * 0.3 - 0.9, BOX_SIZE * 0.5 + (i % 4) * BOX_SIZE,
						(column / 6) * 0.3 - 0.9)
			else:
				p = Vector3((i % 10) * 0.35 - 1.6, BOX_SIZE * 0.5, (i / 10) * 0.35 - 1.6)
			rest.append(p)
			objects.append(_make_inactive(zone, p))
		_zone_objects.append(objects)
		_zone_rest.append(rest)


func _add_children(body: Node3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = _shape
	body.add_child(collision)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = _mesh
	body.add_child(mesh_instance)


func _make_rigid(p: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = LAYER_OBJECT
	body.collision_mask = LAYER_FLOOR | LAYER_OBJECT
	body.mass = 0.5
	body.position = p
	_add_children(body)
	return body


func _make_static(t: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_OBJECT
	body.transform = t
	_add_children(body)
	return body


func _make_inactive(zone: Node3D, p: Vector3) -> Node3D:
	if variant == "D":
		var static_body := _make_static(Transform3D(Basis(), p))
		zone.add_child(static_body)
		return static_body
	var body := _make_rigid(p)
	match variant:
		"A0":
			body.can_sleep = false
		"B1", "B1s", "C2", "C4":
			body.freeze = true
			body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		"B2":
			body.freeze = true
			body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		"C1":
			body.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
			body.process_mode = Node.PROCESS_MODE_DISABLED
		"C3":
			# Out of the tree: it is kept without adding it.
			return body
	zone.add_child(body)
	if variant == "C2":
		body.get_child(0).disabled = true
	elif variant == "C4":
		body.collision_layer = 0
		body.collision_mask = 0
	return body
#endregion


#region Activation
func _on_zone_body(body: Node3D, zone: int, entered: bool) -> void:
	# The signals arrive during flush_queries: the change is made in the next _physics_process,
	# in the same frame and before the physics step.
	if body == _player:
		_pending.append([zone, entered])


func _activate(zone: int) -> void:
	var objects: Array = _zone_objects[zone]
	for i in range(objects.size()):
		var body = objects[i]
		match variant:
			"B1", "B2":
				body.freeze = false
			"B1s":
				body.freeze = false
				body.sleeping = true
			"C2":
				body.get_child(0).disabled = false
				body.freeze = false
			"C4":
				body.collision_layer = LAYER_OBJECT
				body.collision_mask = LAYER_FLOOR | LAYER_OBJECT
				body.freeze = false
			"C1":
				body.process_mode = Node.PROCESS_MODE_INHERIT
			"C3":
				_zone_nodes[zone].add_child(body)
			"D":
				var rigid := _make_rigid(body.position)
				rigid.transform = body.transform
				_zone_nodes[zone].remove_child(body)
				body.free()
				_zone_nodes[zone].add_child(rigid)
				objects[i] = rigid
	_zone_active[zone] = true


func _deactivate(zone: int) -> void:
	var objects: Array = _zone_objects[zone]
	for i in range(objects.size()):
		var body = objects[i]
		match variant:
			"B1", "B1s", "B2":
				body.freeze = true
			"C2":
				body.freeze = true
				body.get_child(0).disabled = true
			"C4":
				body.freeze = true
				body.collision_layer = 0
				body.collision_mask = 0
			"C1":
				body.process_mode = Node.PROCESS_MODE_DISABLED
			"C3":
				_zone_nodes[zone].remove_child(body)
			"D":
				var static_body := _make_static(body.transform)
				_zone_nodes[zone].remove_child(body)
				body.free()
				_zone_nodes[zone].add_child(static_body)
				objects[i] = static_body
	_zone_active[zone] = false
#endregion


#region Clock
## First physics node of the frame: stores the duration of the previous frame and applies the zones.
func on_physics_start() -> void:
	_t_physics = Time.get_ticks_usec()
	if _t_physics_prev != 0:
		_frame_us.append(_t_physics - _t_physics_prev)
	_t_physics_prev = _t_physics
	_code_us = 0.0
	if _pending.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for change in _pending:
		if change[1]:
			_activate(change[0])
		else:
			_deactivate(change[0])
	_pending.clear()
	_code_us = Time.get_ticks_usec() - t0
	# Does the pickup's query see the body just activated before the physics step?
	_closest_before_step = _pickup._get_closest()


## Last physics node of the frame.
func on_physics_end() -> void:
	_t_physics_end = Time.get_ticks_usec()


## First _process node: what goes from the last physics node is mostly the engine's step. It makes
## two queries like those of [method GXDKPickup._get_closest] (two hands).
func on_process_start() -> void:
	var t := Time.get_ticks_usec()
	_step_us.append(t - _t_physics_end)
	_code_log.append(_code_us)
	_last_closest = _pickup._get_closest()
	_pickup._get_closest()
	_query_us.append((Time.get_ticks_usec() - t) * 0.5)
#endregion


#region Helpers
func _wait(frames: int) -> void:
	for i in range(frames):
		await get_tree().process_frame


static func _stats(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for v in sorted:
		total += v
	return {
		"mean": total / sorted.size(),
		"p50": sorted[sorted.size() / 2],
		"p95": sorted[int(sorted.size() * 0.95)],
		"max": sorted[sorted.size() - 1],
	}


## Awake bodies of a zone. With Jolt, PhysicsServer3D.INFO_ACTIVE_OBJECTS always gives 0.
func _awake(zone: int) -> int:
	var count := 0
	for body in _zone_objects[zone]:
		if body is RigidBody3D and body.is_inside_tree() and body.can_process() \
				and not body.freeze and not body.sleeping:
			count += 1
	return count


func _awake_all() -> int:
	var count := 0
	for z in range(zones):
		count += _awake(z)
	return count


func _closest_info(closest, zone: int) -> Dictionary:
	if closest == null or not is_instance_valid(closest.body):
		return {"found": false}
	var body = closest.body
	return {
		"found": body.get_parent() == _zone_nodes[zone],
		"class": body.get_class(),
		"frozen": body is RigidBody3D and body.freeze,
		"dynamic": body is RigidBody3D and not body.freeze,
	}


## Puts the hand just above the first object of the zone.
func _hand_over(zone: int) -> void:
	_controller.global_position = _zone_nodes[zone].position + _zone_rest[zone][0] \
			+ Vector3(0, BOX_SIZE * 0.5 + 0.05, 0)
#endregion


#region Script
func _run() -> void:
	await _wait(5)
	var settle := 0
	for i in range(270):
		await get_tree().process_frame
		settle += 1
		if i > 10 and _awake_all() == 0:
			break
	_result["settle_frames"] = settle
	await _wait(30)

	var first := _frame_us.size()
	var first_step := _step_us.size()
	await _wait(rest_frames)
	_result["rest_frame"] = _stats(_frame_us.slice(first))
	_result["rest_step"] = _stats(_step_us.slice(first_step))
	_result["rest_query"] = _stats(_query_us.slice(first_step))
	_result["rest_awake"] = _awake_all()

	var base: float = _result["rest_frame"]["p50"]
	var results := []
	for c in range(cycles):
		results.append(await _cycle(c % zones, base))
	_result["cycles"] = results

	# Grab with the zone inactive and in the frame where it activates (zones that do not use the
	# cycles).
	_result["grab_inactive"] = await _grab_test(zones - 1, false)
	_result["grab_activated"] = await _grab_test(zones - 2, true)

	_result["engine"] = engine_name()
	_result["variant"] = variant
	_result["n"] = n
	_result["zones"] = zones
	_result["layout"] = layout
	_result["seed"] = bench_seed
	var file := FileAccess.open(out_path,
			FileAccess.READ_WRITE if FileAccess.file_exists(out_path) else FileAccess.WRITE)
	file.seek_end()
	file.store_line(JSON.stringify(_result))
	file.close()
	print("DONE ", variant, " ", n, " ", engine_name())
	get_tree().quit()


func _cycle(zone: int, base: float) -> Dictionary:
	var start_pos := []
	for body in _zone_objects[zone]:
		start_pos.append(body.global_position if body.is_inside_tree()
				else _zone_nodes[zone].position + body.position)
	_closest_before_step = null
	_player.global_position = _zone_nodes[zone].position
	_hand_over(zone)

	# The Area3D reports in the flush_queries of the frame after the step that detects the entry.
	var k_act := -1
	var found_same = null
	var found_next = null
	var awake := []
	for f in range(FRAMES_AFTER):
		await get_tree().process_frame
		var k := _code_log.size() - 1
		if k_act < 0 and _code_log[k] > 0.0:
			k_act = k
			found_same = _closest_info(_last_closest, zone)
		elif k_act >= 0 and found_next == null:
			found_next = _closest_info(_last_closest, zone)
		if k_act >= 0:
			awake.append(_awake(zone))

	var act_frames := []
	for d in [0, 1, 2, 3]:
		if k_act + d < _frame_us.size():
			act_frames.append(_frame_us[k_act + d])
	var total_120 := 0.0
	var count_120 := 0
	for k in range(k_act, mini(k_act + 120, _frame_us.size())):
		total_120 += _frame_us[k]
		count_120 += 1
	var awake_samples := []
	for d in [0, 1, 10, 30, 60, 119]:
		if d < awake.size():
			awake_samples.append(awake[d])
	var frames_to_sleep := -1
	for d in range(awake.size()):
		if awake[d] == 0:
			frames_to_sleep = d
			break
	var max_move := 0.0
	for i in range(_zone_objects[zone].size()):
		max_move = maxf(max_move, _zone_objects[zone][i].global_position.distance_to(start_pos[i]))

	var cycle := {
		"zone": zone,
		"act_code_us": _code_log[k_act],
		"act_frames_us": act_frames,
		"act_step_us": _step_us[k_act],
		"act_peak_over_rest_us": (act_frames.max() if act_frames.size() > 0 else 0.0) - base,
		"mean_120_us": total_120 / maxi(1, count_120),
		"awake": awake_samples,
		"frames_to_sleep": frames_to_sleep,
		"max_move_m": max_move,
		"found_before_step": _closest_info(_closest_before_step, zone),
		"found_act_frame": found_same,
		"found_next_frame": found_next,
	}

	_player.global_position = FAR_AWAY
	var k_deact := -1
	for f in range(FRAMES_AFTER):
		await get_tree().process_frame
		var k := _code_log.size() - 1
		if k_deact < 0 and _code_log[k] > 0.0:
			k_deact = k
	if k_deact >= 0:
		var deact_frames := []
		for d in [0, 1, 2]:
			if k_deact + d < _frame_us.size():
				deact_frames.append(_frame_us[k_deact + d])
		cycle["deact_code_us"] = _code_log[k_deact]
		cycle["deact_frames_us"] = deact_frames
		cycle["deact_peak_over_rest_us"] = \
				(deact_frames.max() if deact_frames.size() > 0 else 0.0) - base
	return cycle


func _grab_test(zone: int, activate: bool) -> Dictionary:
	var r := {}
	if activate:
		_player.global_position = _zone_nodes[zone].position
		_hand_over(zone)
		# Waits for the frame where it activates and queries in that same frame, after the step.
		for f in range(10):
			await get_tree().process_frame
			if _zone_active[zone]:
				r["frames_to_activate"] = f
				break
	else:
		_hand_over(zone)
		await get_tree().process_frame
	var closest = _pickup._get_closest()
	r["closest"] = _closest_info(closest, zone)
	if closest == null or not r["closest"]["found"]:
		r["grabbed"] = false
		return r
	var body = closest.body
	var y0: float = body.global_position.y
	var player_start := _player.global_position
	_pickup.pickup_object(closest)
	r["grabbed"] = _pickup.has_picked_up()
	r["as_static"] = _pickup._grab_as_static_body
	r["asleep_on_grab"] = body is RigidBody3D and body.sleeping
	# Lifts the hand 0.3 m in 10 frames.
	var hand_start := _controller.global_position
	for f in range(10):
		_controller.global_position = hand_start + Vector3(0, 0.03 * (f + 1), 0)
		await get_tree().physics_frame
	for f in range(10):
		await get_tree().physics_frame
	r["lift_m"] = body.global_position.y - y0
	r["player_moved_m"] = _player.global_position.distance_to(player_start)
	# With a static grab GXDK moves the player (gives it velocity): it is noted and cleared, so that
	# it does not affect the next test.
	r["player_speed"] = snappedf(_player.velocity.length(), 0.01)
	_pickup.drop_held_object()
	_player.velocity = Vector3.ZERO
	for f in range(30):
		await get_tree().physics_frame
	return r
#endregion
