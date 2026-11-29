#-------------------------------------------------------------------------------
# test_handles.gd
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

## Prueba sin casco de [GXDKHandle] y [GXDKHandleJoint] con [GXDKDesktopSimulator]: una puerta
## (bisagra), un cajón (raíl), una palanca con muelle y un pomo giratorio, hechos con primitivas.
## En cada uno, la mano derecha se acerca al asa, la coge, mueve la pieza hasta su límite (o el
## pomo con la muñeca) y la suelta. Comprueba que la pieza llega al límite y no lo pasa, que la mano
## se queda en el asa mientras la pieza se mueve, que se suelta sola al alejarse
## ([member GXDKHandle.release_distance]), que la palanca vuelve a su sitio y que el jugador no se
## mueve: ni al tirar de un cajón bloqueado (GXDK lo cogería como agarradera para trepar) ni con
## el resto. Se repite con el jugador de GXDK (manos de GXDK) y con el del avatar en
## [code]IK_ARMS[/code] (encaje con [method GXDKAvatarCollisionHand.attach_palm_to]).
## La puerta tiene además una manilla ([member GXDKHandle.turn_node]) que gira al cogerla y vuelve
## al soltarla, y se abre y se cierra con el gatillo con la mano junto al asa
## ([member GXDKHandle.press_action]); llegar con el gatillo apretado no cuenta.
## Al final, como control, coge un [StaticBody3D] normal y mide cuánto mueve GXDK al jugador.
## Uso: [code]res://tests/test_handles.tscn -- [modo -1|0|1] [carpeta][/code]
## (modo 0: jugador de GXDK; 1: avatar con brazos; -1: los dos).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
const RIGHT := GXDKDesktopSimulator.RIGHT
## Capas 2 y 19 en el pickup, como un juego con asas.
const PICKUP_MASK := GXDKPhysicsLayers.PICKUP_MASK
## Del centro del asa (esfera de 4 cm) a donde se pone el mando para cogerla.
const GRAB_GAP := 0.085
## Error máximo de la palma respecto a su sitio sobre el asa.
const MAX_PALM_ERROR := 0.02
## Lo más que puede moverse el jugador al tirar de las asas.
const MAX_PLAYER_SHIFT := 0.03

var _sim: GXDKDesktopSimulator
var _player: Node3D
var _pickup: GXDKPickup
var _hand: GXDKCollisionHand
var _label := ""
var _folder := ""
var _door: GXDKHandleJoint
var _drawer: GXDKHandleJoint
var _lever: GXDKHandleJoint
var _knob: GXDKHandleJoint
var _limits: Array = []
var _released: Array = []
var _failures: Array[String] = []


func _ready() -> void:
	var mode := Bench.arg_int(0, -1)
	_folder = Bench.arg_str(1, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	_build_props()
	var modes := [0, 1] if mode < 0 else [mode]
	for m: int in modes:
		await _run_with_player(m)
	await _check_static_control()
	Bench.finish(get_tree(), "handles", _failures)


#region Escenario
func _build_props() -> void:
	# Puerta de 0,8 m con la bisagra a la izquierda; abre 90° hacia fuera (empujando).
	_door = _make_joint("Door", Vector3(-0.6, 0, -0.7), GXDKHandleJoint.Motion.HINGE,
		Vector3.UP, 0.0, 90.0)
	_add_panel(_door, Vector3(0.4, 1.0, 0), Vector3(0.8, 2.0, 0.04), Color(0.75, 0.7, 0.6))
	var door_handle := _add_handle(_door, Vector3(0.72, 1.0, 0.05), Vector3.BACK, Vector3.UP)
	# Manilla: la malla del asa gira 40° sobre Z al cogerla.
	door_handle.turn_node = door_handle.find_children("*", "MeshInstance3D", false, false)[0]
	door_handle.turn_axis = Vector3.BACK
	door_handle.turn_degrees = -40.0
	door_handle.press_radius = 0.15
	# Cajón que sale 35 cm hacia el jugador, con tirador de barra horizontal.
	_drawer = _make_joint("Drawer", Vector3(0.7, 0.8, -0.55), GXDKHandleJoint.Motion.SLIDER,
		Vector3.BACK, 0.0, 0.35)
	_add_panel(_drawer, Vector3(0, 0, -0.2), Vector3(0.4, 0.15, 0.4), Color(0.55, 0.42, 0.3))
	_add_handle(_drawer, Vector3(0, 0, 0.05), Vector3.BACK, Vector3.RIGHT)
	# Palanca de 30 cm que gira ±45° hacia el jugador y vuelve sola a 0.
	_lever = _make_joint("Lever", Vector3(-0.5, 0.9, -0.45), GXDKHandleJoint.Motion.HINGE,
		Vector3.RIGHT, -45.0, 45.0)
	_lever.return_speed = 120.0
	_add_panel(_lever, Vector3(0, 0.15, 0), Vector3(0.03, 0.3, 0.03), Color(0.3, 0.3, 0.32))
	_add_handle(_lever, Vector3(0, 0.3, 0), Vector3.BACK, Vector3.ZERO)
	# Pomo giratorio en una pared, de 0 a 180° girando la muñeca.
	_knob = _make_joint("Knob", Vector3(0.75, 1.3, -0.6), GXDKHandleJoint.Motion.TWIST,
		Vector3.BACK, 0.0, 180.0)
	_add_handle(_knob, Vector3(0, 0, 0.04), Vector3.BACK, Vector3.ZERO)
	for j: GXDKHandleJoint in [_door, _drawer, _lever, _knob]:
		j.limit_reached.connect(func(is_max: bool) -> void: _limits.append([j, is_max]))
		j.released.connect(func(_h: GXDKHandle, _p: GXDKPickup) -> void: _released.append(j))


func _make_joint(joint_name: String, pos: Vector3, motion: GXDKHandleJoint.Motion,
		axis: Vector3, lo: float, hi: float) -> GXDKHandleJoint:
	var j := GXDKHandleJoint.new()
	j.name = joint_name
	j.motion = motion
	j.axis = axis
	j.min_value = lo
	j.max_value = hi
	j.position = pos
	add_child(j)
	return j


# Hoja, caja o brazo: un AnimatableBody3D en la capa 1 (no se coge) con su malla.
func _add_panel(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(size, color))
	body.position = pos
	parent.add_child(body)


func _add_handle(parent: Node3D, pos: Vector3, normal: Vector3, bar: Vector3) -> GXDKHandle:
	var h := GXDKHandle.new()
	h.name = "Handle"
	h.palm_normal = normal
	h.bar_axis = bar
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	h.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.025
	mesh.height = 0.05
	mi.mesh = mesh
	h.add_child(mi)
	h.position = pos
	parent.add_child(h)
	return h
#endregion


#region Jugador
func _run_with_player(mode: int) -> void:
	_label = "gxdk" if mode == 0 else "avatar"
	if mode == 0:
		_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Node3D
	else:
		_player = Bench.make_player(1)
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	_pickup = GXDKPickup.new()
	_pickup.name = "GXDKPickup"
	_pickup.collision_mask = PICKUP_MASK
	_hand.add_child(_pickup)
	add_child(_player)
	_sim.reset_hands()
	await _physics(30)
	print("== %s (%s)" % [_label, _hand.get_script().get_global_name()])
	var start := _player.global_position
	await _check_locked_drawer()
	await _check_door()
	await _check_door_press()
	await _check_drawer()
	await _check_lever()
	await _check_knob()
	var shift := _player.global_position.distance_to(start)
	print("%s: el jugador se ha movido %.3f m en total" % [_label, shift])
	if shift > MAX_PLAYER_SHIFT:
		_fail("el jugador se mueve %.3f m al usar las asas" % shift)
	await _check_climb_locked()
	for j: GXDKHandleJoint in [_door, _drawer, _lever, _knob]:
		j.value = 0.0
	_player.queue_free()
	await _physics(30)
#endregion


#region Comprobaciones
func _check_locked_drawer() -> void:
	_drawer.locked = true
	var handle := _handle_of(_drawer)
	var pose := await _grab(handle)
	if pose == Transform3D():
		_drawer.locked = false
		return
	var p0 := _player.global_position
	await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2)), 25)
	var shift := _player.global_position.distance_to(p0)
	print("%s cajón bloqueado: valor %.3f, jugador movido %.3f m" % [_label, _drawer.value,
		shift])
	if not is_zero_approx(_drawer.value):
		_fail("el cajón bloqueado se mueve (%.3f)" % _drawer.value)
	if shift > 0.01:
		_fail("tirar del cajón bloqueado mueve al jugador %.3f m (trepa)" % shift)
	# Desbloqueado con la mano aún en el asa: no salta a donde está la mano.
	_drawer.locked = false
	await _physics(5)
	if not is_zero_approx(_drawer.value):
		_fail("el cajón salta a %.3f m al desbloquearlo con la mano en el asa" % _drawer.value)
	await _release()
	_drawer.value = 0.0


func _check_door() -> void:
	var handle := _handle_of(_door)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	_limits.clear()
	var lever := absf(handle.turn_node.rotation_degrees.z)
	if absf(lever - 40.0) > 1.0:
		_fail("la manilla no gira 40° al coger la puerta (%.1f°)" % lever)
	var hinge := _door.global_position
	# Empuja la puerta en arco alrededor de la bisagra hasta 105° (15° más que el límite).
	var worst := 0.0
	for i in 60:
		var a := deg_to_rad(105.0 * (i + 1) / 60.0)
		var rot := Basis(Vector3.UP, a)
		_sim.set_hand_global_transform(RIGHT,
			Transform3D(rot * pose.basis, hinge + rot * (pose.origin - hinge)))
		await _physics(1)
		worst = maxf(worst, _palm_error(handle))
		if i == 25:
			await _capture("door", handle.global_position)
	await _physics(10)
	print("%s puerta: %.1f° (máx. 90), palma a %.3f m de su sitio como mucho" % [_label,
		_door.value, worst])
	if not is_equal_approx(_door.value, 90.0):
		_fail("la puerta no llega a 90° (%.1f)" % _door.value)
	if not _limits.has([_door, true]):
		_fail("la puerta no avisa del límite")
	if worst > MAX_PALM_ERROR:
		_fail("la mano se separa %.3f m del asa de la puerta" % worst)
	await _release()
	await _physics(20)
	if not is_equal_approx(_door.value, 90.0):
		_fail("la puerta no se queda abierta al soltarla (%.1f)" % _door.value)


# Cajón bloqueado con climb_when_locked: el asa es una agarradera y GXDK mueve al jugador al tirar
# (parche P15). Al desbloquearlo con la mano en el asa, vuelve a moverse la pieza, no el jugador.
func _check_climb_locked() -> void:
	var handle := _handle_of(_drawer)
	_drawer.value = 0.0
	_drawer.locked = true
	handle.climb_when_locked = true
	var pose := await _grab(handle)
	if pose != Transform3D():
		var p0 := _player.global_position
		await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2)), 25)
		var shift := _player.global_position.distance_to(p0)
		await _physics(30)
		var drift := _player.global_position.distance_to(p0) - shift
		print("  desplazamiento ", _player.global_position - p0)
		print("%s después de parar la mano, el jugador sigue %.3f m" % [_label, drift])
		print("%s cajón bloqueado para trepar: jugador movido %.3f m, valor %.3f" % [_label, shift,
			_drawer.value])
		if shift < 0.1:
			_fail("con climb_when_locked el jugador no trepa (%.3f m)" % shift)
		if not is_zero_approx(_drawer.value):
			_fail("con climb_when_locked el cajón bloqueado se mueve (%.3f)" % _drawer.value)
		await _release()
	_drawer.locked = false
	handle.climb_when_locked = false
	_drawer.value = 0.0


# Manilla al coger y soltar (ver _check_door) y puerta con el gatillo, sin cogerla.
func _check_door_press() -> void:
	var handle := _handle_of(_door)
	if not is_equal_approx(handle.turn_node.rotation_degrees.z, 0.0):
		_fail("la manilla no vuelve al soltar (%.1f°)" % handle.turn_node.rotation_degrees.z)
	handle.press_action = "trigger"
	var pressed: Array = []
	var on_pressed := func(_p: GXDKPickup, opening: bool) -> void: pressed.append(opening)
	handle.pressed.connect(on_pressed)
	# Llega con el gatillo apretado: no cuenta.
	_sim.set_hand_input(RIGHT, &"trigger", 1.0)
	var pose := _approach_pose(handle.global_position, handle.global_basis * handle.palm_normal)
	await _approach(pose)
	await _physics(10)
	if not pressed.is_empty():
		_fail("llegar con el gatillo apretado cuenta como pulsar")
	_sim.set_hand_input(RIGHT, &"trigger", 0.0)
	await _physics(5)
	# Pulsar: la puerta (abierta) se cierra y la manilla gira y vuelve.
	_sim.set_hand_input(RIGHT, &"trigger", 1.0)
	await _physics(5)
	var turned := absf(handle.turn_node.rotation_degrees.z)
	await _physics(45)
	_sim.set_hand_input(RIGHT, &"trigger", 0.0)
	await _physics(5)
	print("%s puerta con el gatillo: %s, %.1f° (manilla %.1f°)" % [_label, pressed, _door.value,
		turned])
	if pressed != [false] or not is_zero_approx(_door.value):
		_fail("el gatillo no cierra la puerta (%s, %.1f°)" % [pressed, _door.value])
	if turned < 5.0:
		_fail("la manilla no gira al pulsar (%.1f°)" % turned)
	# Otra vez, con la mano junto al asa en su sitio nuevo (la puerta se ha cerrado): se abre.
	_sim.reset_hands()
	await _physics(10)
	await _approach(_approach_pose(handle.global_position,
		handle.global_basis * handle.palm_normal))
	_sim.set_hand_input(RIGHT, &"trigger", 1.0)
	await _physics(45)
	_sim.set_hand_input(RIGHT, &"trigger", 0.0)
	await _physics(5)
	if pressed != [false, true] or not is_equal_approx(_door.value, 90.0):
		_fail("el gatillo no vuelve a abrir la puerta (%s, %.1f°)" % [pressed, _door.value])
	handle.pressed.disconnect(on_pressed)
	handle.press_action = ""
	_sim.clear_hand_inputs(RIGHT)
	_sim.reset_hands()
	await _physics(20)


func _check_drawer() -> void:
	var handle := _handle_of(_drawer)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	_limits.clear()
	_released.clear()
	await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.45)), 40)
	await _capture("drawer", handle.global_position)
	var held := handle.is_held()
	print("%s cajón: %.3f m (máx. 0,35), cogido %s, palma a %.3f m" % [_label, _drawer.value,
		held, _palm_error(handle)])
	if not is_equal_approx(_drawer.value, 0.35):
		_fail("el cajón no llega a 0,35 m (%.3f)" % _drawer.value)
	if not _limits.has([_drawer, true]):
		_fail("el cajón no avisa del límite")
	if not held:
		_fail("el cajón se suelta antes de tiempo")
	elif _palm_error(handle) > MAX_PALM_ERROR:
		_fail("la mano se separa %.3f m del tirador del cajón" % _palm_error(handle))
	# Sigue tirando: a más de release_distance del asa, la mano lo suelta sola.
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.45))
	await _move_hand(far, Transform3D(pose.basis, far.origin + Vector3(0, 0, 0.4)), 20)
	print("%s cajón: tras alejar la mano, cogido %s" % [_label, handle.is_held()])
	if handle.is_held() or GXDKPickup.picked_up_by(handle):
		_fail("el cajón no se suelta al alejar la mano")
	if not _released.has(_drawer):
		_fail("el cajón no avisa de que se suelta")
	if not is_equal_approx(_drawer.value, 0.35):
		_fail("el cajón se mueve al soltarse (%.3f)" % _drawer.value)
	await _release()


func _check_lever() -> void:
	var handle := _handle_of(_lever)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	_limits.clear()
	var pivot := _lever.global_position
	for i in 40:
		var rot := Basis(Vector3.RIGHT, deg_to_rad(65.0 * (i + 1) / 40.0))
		_sim.set_hand_global_transform(RIGHT,
			Transform3D(rot * pose.basis, pivot + rot * (pose.origin - pivot)))
		await _physics(1)
	await _physics(5)
	print("%s palanca: %.1f° (máx. 45)" % [_label, _lever.value])
	if not is_equal_approx(_lever.value, 45.0):
		_fail("la palanca no llega a 45° (%.1f)" % _lever.value)
	await _release()
	await _physics(60)
	print("%s palanca: %.1f° un segundo después de soltarla" % [_label, _lever.value])
	if absf(_lever.value) > 0.5:
		_fail("la palanca no vuelve a 0 (%.1f)" % _lever.value)


func _check_knob() -> void:
	var handle := _handle_of(_knob)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	for i in 50:
		var rot := Basis(Vector3.BACK, deg_to_rad(150.0 * (i + 1) / 50.0))
		_sim.set_hand_global_transform(RIGHT, Transform3D(rot * pose.basis, pose.origin))
		await _physics(1)
	await _physics(5)
	print("%s pomo: %.1f° al girar la muñeca 150°" % [_label, _knob.value])
	if absf(_knob.value - 150.0) > 10.0:
		_fail("el pomo no sigue a la muñeca (%.1f de 150)" % _knob.value)
	await _release()


# Control: un StaticBody3D normal en la capa 19. GXDK lo coge como agarradera estática y mueve al
# jugador al tirar, que es lo que GXDKHandle evita. Solo informa.
func _check_static_control() -> void:
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Node3D
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = PICKUP_MASK
	_hand.add_child(_pickup)
	add_child(_player)
	_label = "control"
	_sim.reset_hands()
	await _physics(30)
	var bar := StaticBody3D.new()
	bar.collision_layer = GXDKHandle.DEFAULT_LAYER
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	bar.add_child(cs)
	bar.position = Vector3(-0.1, 1.55, -0.3)
	add_child(bar)
	var pose := _approach_pose(bar.global_position, Vector3.BACK)
	await _approach(pose)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(25)
	var p0 := _player.global_position
	await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2)), 25)
	print("  control desplazamiento ", _player.global_position - p0)
	print("control: con un StaticBody3D normal, cogido %s, GXDK mueve al jugador %.3f m" % [
		GXDKPickup.picked_up_by(bar) != null, _player.global_position.distance_to(p0)])
	await _release()
#endregion


#region Utilidades
# Captura desde los ojos del jugador mirando a [param target] (con carpeta y ventana).
func _capture(capture_name: String, target: Vector3) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	# Las manos del simulador van con la cabeza: se vuelven a poner donde estaban en el mundo.
	var hand_pose := _sim.get_hand_global_transform(RIGHT)
	_sim.look_at_point(target)
	_sim.set_hand_global_transform(RIGHT, hand_pose)
	await _frames(5)
	var path := await _sim.capture_screenshot(
		_folder.path_join("handles_%s_%s.png" % [_label, capture_name]))
	print("captura: ", path)
	_sim.set_head_rotation(0.0, 0.0)
	_sim.set_hand_global_transform(RIGHT, hand_pose)


func _handle_of(joint: GXDKHandleJoint) -> GXDKHandle:
	return joint.find_children("*", "GXDKHandle", true, false)[0] as GXDKHandle


# Mando delante del asa con la palma (su -X) hacia ella.
func _approach_pose(center: Vector3, normal: Vector3) -> Transform3D:
	var x := normal.normalized()
	var y := (Vector3.UP - x * x.dot(Vector3.UP)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), center + x * GRAB_GAP)


func _approach(pose: Transform3D) -> void:
	var far := Transform3D(pose.basis, pose.origin + pose.basis.x * 0.15)
	_sim.set_hand_global_transform(RIGHT, far)
	await _physics(15)
	await _move_hand(far, pose, 20)
	await _physics(10)


# Coge el asa y devuelve la pose del mando; Transform3D() si no la coge.
func _grab(handle: GXDKHandle) -> Transform3D:
	var n := handle.global_basis * handle.palm_normal
	var pose := _approach_pose(handle.global_position, n)
	await _approach(pose)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(25)
	if GXDKPickup.picked_up_by(handle) != _pickup or not handle.is_held():
		_fail("no se coge el asa de %s" % handle.get_parent().name)
		await _release()
		return Transform3D()
	var err := _palm_error(handle)
	print("%s %s cogido, palma a %.3f m de su sitio" % [_label, handle.get_parent().name, err])
	if err > MAX_PALM_ERROR:
		_fail("la palma queda a %.3f m de su sitio en %s" % [err, handle.get_parent().name])
	return pose


func _release() -> void:
	_sim.set_grip_locked(RIGHT, false)
	await _physics(10)
	_sim.reset_hands()
	await _physics(20)


# Distancia de la palma a donde debe estar sobre el asa (centro + normal × holgura).
func _palm_error(handle: GXDKHandle) -> float:
	var g := handle.global_transform.orthonormalized()
	var target := g.origin + (g.basis * handle.palm_normal).normalized() * handle.palm_clearance
	var palm: Vector3
	if _hand.has_method("get_palm_frame"):
		palm = Bench.palm(_hand).origin
	else:
		palm = _pickup.global_transform * _pickup.detection_offset
	return palm.distance_to(target)


func _move_hand(from: Transform3D, to: Transform3D, frames: int) -> void:
	for i in frames:
		_sim.set_hand_global_transform(RIGHT, from.interpolate_with(to, (i + 1.0) / frames))
		await _physics(1)


func _fail(reason: String) -> void:
	_failures.append("%s: %s" % [_label, reason])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
#endregion
