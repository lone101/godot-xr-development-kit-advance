#-------------------------------------------------------------------------------
# test_desktop_simulator.gd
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

## Prueba sin casco de [GXDKDesktopSimulator] con el jugador de GXDK
## ([code]prefabs/gxdk_character_body_3d.tscn[/code], sin avatar): que se active solo sin XR,
## que la [XRCamera3D] sea la actual y siga al tracker de cabeza, que el ratón mueva el mando
## activo y el clic izquierdo dé el gatillo, que el mando derecho coja una caja de una mesa con
## [kbd]G[/kbd], la levante y la suelte, que [kbd]S[/kbd] haga andar hacia atrás con
## [GXDKDirectMovement] y que [kbd]F2[/kbd] cambie a la cámara libre y vuelva.
## Las teclas y el ratón se mandan con [method Input.parse_input_event], como si se pulsaran.
## Con carpeta (y sin [code]--headless[/code]) guarda una captura con el simulador.
## Uso: [code]res://tests/test_desktop_simulator.tscn -- [carpeta][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
## Centro de la cara de arriba de la mesa (delante del jugador).
const TABLE := Vector3(0.15, 0.75, -0.55)
const BOX_SIZE := 0.08
## Lo menos que tiene que subir la caja cuando la mano sube 25 cm.
const MIN_LIFT := 0.15
## Lo menos que tiene que retroceder el jugador con S en un segundo.
const MIN_WALK := 0.3

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _box: RigidBody3D
var _failures: Array[String] = []


func _ready() -> void:
	var folder := Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.6, 0.75, 0.4),
		Color(0.55, 0.42, 0.3))
	_box = _make_box()
	add_child(_box)
	_box.global_position = TABLE + Vector3(0, BOX_SIZE * 0.5, 0)
	# Antes que el jugador, como un autoload: así el jugador encuentra el tracker de cabeza.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("no se activa al entrar en el árbol sin XR (activation = AUTO)")
		Bench.finish(get_tree(), "desktop_simulator", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	# GXDKPickup en la mano derecha y GXDKDirectMovement en la izquierda, como lo pondría un juego.
	var pickup := GXDKPickup.new()
	pickup.name = "GXDKPickup"
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(pickup)
	var walk := GXDKDirectMovement.new()
	walk.name = "GXDKDirectMovement"
	_player.get_node("XROrigin3D/LeftCollisionHand").add_child(walk)
	add_child(_player)

	await _check_activation()
	await _check_mouse()
	await _check_grab()
	await _check_walk()
	await _check_free_camera()
	if folder != "" and Bench.can_capture():
		_sim.look_at_point(TABLE)
		await _frames(10)
		var path := await _sim.capture_screenshot(folder.path_join("desktop_simulator.png"))
		print("captura: ", path)
		if path == "":
			_failures.append("no se guardó la captura")
	Bench.finish(get_tree(), "desktop_simulator", _failures)


## Caja cogible con [GXDKGrabPoint], en las capas 1 y 2 (como en [code]test_finger_grab[/code]).
func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.3
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * BOX_SIZE
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(shape.size, Color(0.3, 0.5, 0.8)))
	var grab := GXDKGrabPoint.new()
	grab.name = "GrabPoint"
	body.add_child(grab)
	body.add_child(GXDKRigidBodyBehaviour.new())
	return body


func _check_activation() -> void:
	await _frames(5)
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	if head == null or head.get_pose(&"default") == null:
		_failures.append("no hay tracker de cabeza con pose")
	var cam := _sim.get_xr_camera()
	if cam == null or not cam.current:
		_failures.append("la XRCamera3D del jugador no es la actual")
	elif absf(cam.position.y - _sim.head_height) > 0.01:
		_failures.append("la XRCamera3D está a %.2f m, no a %.2f" % [cam.position.y,
			_sim.head_height])
	print("activo; cámara a %.2f m sobre el origen" % (cam.position.y if cam else -1.0))


func _check_mouse() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x < 1.0 or size.y < 1.0:
		print("ventana sin tamaño: se salta el ratón")
		return
	var motion := InputEventMouseMotion.new()
	motion.position = size * 0.5
	Input.parse_input_event(motion)
	await _frames(3)
	var local := _sim.get_hand_transform(GXDKDesktopSimulator.RIGHT).origin
	var expected := Vector3(0, 0, -_sim.hand_distance_default)
	print("mano derecha con el cursor en el centro: %s" % local)
	if local.distance_to(expected) > 0.01:
		_failures.append("el ratón no lleva la mano al centro (%s)" % local)
	var tracker := XRServer.get_tracker(&"right_hand") as XRControllerTracker
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = motion.position
	click.pressed = true
	Input.parse_input_event(click)
	await _frames(3)
	if float(tracker.get_input(&"trigger")) < 1.0:
		_failures.append("el clic izquierdo no aprieta el gatillo")
	click = click.duplicate()
	click.pressed = false
	Input.parse_input_event(click)
	await _frames(3)
	if float(tracker.get_input(&"trigger")) > 0.0:
		_failures.append("el gatillo no se suelta")


func _check_grab() -> void:
	var top := _box.global_position + Vector3(0, BOX_SIZE * 0.5, 0)
	# Mano encima de la caja, con la palma (su -X) hacia abajo; baja despacio desde 20 cm.
	var palm_down := Basis(Vector3.UP, Vector3.BACK.cross(Vector3.UP), Vector3.BACK)
	var near := Transform3D(palm_down, top + Vector3(0, 0.06, 0))
	var far := Transform3D(palm_down, near.origin + Vector3(0, 0.2, 0))
	_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT, far)
	await _physics(20)
	for i in 20:
		_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT,
			far.interpolate_with(near, (i + 1) / 20.0))
		await _physics(1)
	await _physics(10)
	_press_key(KEY_G)
	await _physics(25)
	var by := GXDKPickup.picked_up_by(_box)
	print("cogida con G: %s" % (by != null))
	if by == null:
		_failures.append("la caja no se coge con G")
		return
	var y0 := _box.global_position.y
	_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT,
		Transform3D(palm_down, near.origin + Vector3(0, 0.25, 0)))
	await _physics(30)
	var lift := _box.global_position.y - y0
	print("la caja sube %.3f m (la mano 0.25 m)" % lift)
	if lift < MIN_LIFT:
		_failures.append("la caja no sigue a la mano (%.3f m)" % lift)
	_press_key(KEY_G)
	await _physics(10)
	if GXDKPickup.picked_up_by(_box) != null:
		_failures.append("la caja no se suelta con G")
	_sim.reset_hands()
	await _physics(60)


func _check_walk() -> void:
	var z0 := _player.global_position.z
	_hold_key(KEY_S, true)
	await _physics(60)
	_hold_key(KEY_S, false)
	await _physics(20)
	var walked := _player.global_position.z - z0
	print("con S el jugador retrocede %.2f m" % walked)
	if walked < MIN_WALK:
		_failures.append("S no hace retroceder al jugador (%.2f m)" % walked)


func _check_free_camera() -> void:
	_press_key(KEY_F2)
	await _frames(3)
	var free_cam := _sim.get_free_camera()
	if _sim.view != GXDKDesktopSimulator.View.FREE or not free_cam.current:
		_failures.append("F2 no pasa a la cámara libre")
	_press_key(KEY_F2)
	await _frames(3)
	if _sim.view != GXDKDesktopSimulator.View.PLAYER or not _sim.get_xr_camera().current:
		_failures.append("F2 no vuelve a la vista del jugador")


func _press_key(key: Key) -> void:
	_hold_key(key, true)
	_hold_key(key, false)


func _hold_key(key: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = pressed
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
