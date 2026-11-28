#-------------------------------------------------------------------------------
# test_walk_movement.gd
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

## Prueba sin casco de [GXDKWalkMovement] con el jugador de GXDK
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) y el [GXDKDesktopSimulator]: los sticks se
## mueven con las teclas del simulador ([kbd]W A S D[/kbd] y flechas), como un jugador sin casco.
## Comprueba que se anda adelante, atrás y de lado a la velocidad configurada y sin deriva, que
## se para al soltar, que agachado va más despacio, que el giro a pasos gira un paso por empujón
## y el suave a su velocidad, que el salto sube una vez por empujón y vuelve al suelo, y que andar
## contra una pared no la atraviesa (ni el cuerpo ni la cámara).
## Uso: [code]res://tests/test_walk_movement.tscn -- [carpeta][/code] (con carpeta y sin
## [code]--headless[/code], guarda una captura delante de la pared).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
## Cara de la pared que mira al jugador (z); el jugador empieza en z = 0 mirando a -Z.
const WALL_FACE := -4.0
const WALL_THICKNESS := 0.4
## Fotogramas de física de cada tramo de andar (medio segundo a 60 Hz).
const WALK_FRAMES := 30
## Margen sobre la distancia esperada al andar (fracción).
const SPEED_TOLERANCE := 0.15
## Lo más que se puede desviar el jugador del eje por el que anda.
const MAX_DRIFT := 0.05
## Lo más que puede seguir andando tras soltar el stick (el stick simulado tarda un par de
## fotogramas en volver a cero).
const MAX_STOP := 0.1
## Margen de los giros.
const TURN_TOLERANCE := deg_to_rad(1.0)
const SMOOTH_TOLERANCE := deg_to_rad(10.0)

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _walk: GXDKWalkMovement
var _camera: XRCamera3D
var _snap_turns := 0
var _jumps := 0
var _failures: Array[String] = []


func _ready() -> void:
	var folder := Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, -2), Vector3(12, 0.1, 14), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, Vector3(0, 1.5, WALL_FACE - WALL_THICKNESS * 0.5),
		Vector3(8, 3, WALL_THICKNESS), Color(0.6, 0.45, 0.35))
	# Antes que el jugador, como un autoload: así el jugador encuentra el tracker de cabeza.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("el simulador no se activa sin XR")
		Bench.finish(get_tree(), "walk_movement", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	# Como lo pondría un juego: hijo del CharacterBody3D, junto al GXDKLocomotionHandler.
	_walk = GXDKWalkMovement.new()
	_walk.name = "GXDKWalkMovement"
	_walk.jump_enabled = true
	_walk.crouch_enabled = true
	_walk.snap_turned.connect(func(_angle: float) -> void: _snap_turns += 1)
	_walk.jumped.connect(func() -> void: _jumps += 1)
	_player.add_child(_walk)
	add_child(_player)
	_camera = _player.get_node("XROrigin3D/XRCamera3D") as XRCamera3D
	await _physics(60)

	await _check_walk(KEY_W, Vector3.FORWARD, _walk.forward_speed, "adelante")
	await _check_walk(KEY_S, Vector3.BACK, _walk.backward_speed, "atrás")
	await _check_walk(KEY_D, Vector3.RIGHT, _walk.strafe_speed, "a la derecha")
	await _check_crouch()
	await _check_snap_turn()
	await _check_jump()
	await _check_wall()
	if folder != "" and Bench.can_capture():
		await _frames(10)
		var path := await _sim.capture_screenshot(folder.path_join("walk_movement.png"))
		print("captura: ", path)
	await _check_smooth_turn()
	Bench.finish(get_tree(), "walk_movement", _failures)


## Anda [constant WALK_FRAMES] con la tecla y comprueba distancia, deriva y parada.
func _check_walk(key: Key, direction: Vector3, speed: float, label: String,
		factor := 1.0) -> void:
	var start := _player.global_position
	_hold_key(key, true)
	await _physics(WALK_FRAMES)
	_hold_key(key, false)
	var moved := _player.global_position - start
	await _physics(10)
	var after := _player.global_position - start
	var expected := speed * factor * WALK_FRAMES / float(Engine.physics_ticks_per_second)
	var along := moved.dot(direction)
	var drift := (moved - direction * along).length()
	print("%s: %.3f m (esperado %.3f), deriva %.3f m, tras soltar %.3f m" % [label, along,
		expected, drift, (after - moved).length()])
	if absf(along - expected) > expected * SPEED_TOLERANCE:
		_failures.append("%s anda %.3f m en vez de %.3f" % [label, along, expected])
	if drift > MAX_DRIFT:
		_failures.append("%s se desvía %.3f m" % [label, drift])
	if (after - moved).length() > MAX_STOP:
		_failures.append("%s no se para al soltar (%.3f m)" % [label, (after - moved).length()])


func _check_crouch() -> void:
	await _tap_key(KEY_DOWN)
	if not _walk.crouched:
		_failures.append("la flecha abajo no agacha")
		return
	await _check_walk(KEY_W, Vector3.FORWARD, _walk.forward_speed, "agachado",
		_walk.crouch_speed_factor)
	await _tap_key(KEY_DOWN)
	if _walk.crouched:
		_failures.append("la flecha abajo no levanta")


## Mantiene la flecha derecha: un solo paso aunque siga empujada; la izquierda lo deshace.
func _check_snap_turn() -> void:
	var yaw0 := _yaw()
	_hold_key(KEY_RIGHT, true)
	await _physics(30)
	_hold_key(KEY_RIGHT, false)
	await _physics(10)
	var turned := wrapf(_yaw() - yaw0, -PI, PI)
	print("giro a pasos con la flecha mantenida: %.1f° en %d pasos" % [rad_to_deg(turned),
		_snap_turns])
	if _snap_turns != 1 or absf(turned + _walk.snap_turn_angle) > TURN_TOLERANCE:
		_failures.append("la flecha derecha mantenida gira %.1f° en %d pasos (un paso de -%.0f°)"
			% [rad_to_deg(turned), _snap_turns, rad_to_deg(_walk.snap_turn_angle)])
	await _tap_key(KEY_LEFT)
	turned = wrapf(_yaw() - yaw0, -PI, PI)
	if absf(turned) > TURN_TOLERANCE:
		_failures.append("la flecha izquierda no deshace el paso (queda %.1f°)"
			% rad_to_deg(turned))


func _check_jump() -> void:
	var y0 := _player.global_position.y
	var top := y0
	_hold_key(KEY_UP, true)
	for i in 60:
		await _physics(1)
		top = maxf(top, _player.global_position.y)
	_hold_key(KEY_UP, false)
	await _physics(30)
	var rise := top - y0
	var landed := _player.global_position.y - y0
	print("salto: sube %.3f m, %d saltos, vuelve a %.3f m" % [rise, _jumps, landed])
	if _jumps != 1:
		_failures.append("la flecha arriba mantenida salta %d veces" % _jumps)
	if rise < 0.6 or rise > 1.0:
		_failures.append("el salto sube %.3f m (entre 0,6 y 1,0)" % rise)
	if absf(landed) > 0.05:
		_failures.append("tras el salto no vuelve al suelo (%.3f m)" % landed)


## Anda tres segundos hacia la pared: tiene que llegar a ella y no pasarla.
func _check_wall() -> void:
	var nearest_body := INF
	var nearest_camera := INF
	_hold_key(KEY_W, true)
	for i in 180:
		await _physics(1)
		nearest_body = minf(nearest_body, _player.global_position.z - WALL_FACE)
		nearest_camera = minf(nearest_camera, _camera.global_position.z - WALL_FACE)
	_hold_key(KEY_W, false)
	await _physics(10)
	print("contra la pared: cuerpo a %.3f m de la cara, cámara a %.3f m" % [nearest_body,
		nearest_camera])
	if nearest_body > 0.6:
		_failures.append("no llega a la pared (se queda a %.3f m)" % nearest_body)
	if nearest_body < 0.0 or nearest_camera < 0.0:
		_failures.append("atraviesa la pared (cuerpo %.3f m, cámara %.3f m)" % [nearest_body,
			nearest_camera])


func _check_smooth_turn() -> void:
	_walk.turn_mode = GXDKWalkMovement.TurnMode.SMOOTH
	var yaw0 := _yaw()
	_hold_key(KEY_LEFT, true)
	await _physics(Engine.physics_ticks_per_second)
	_hold_key(KEY_LEFT, false)
	await _physics(5)
	var turned := wrapf(_yaw() - yaw0, -PI, PI)
	print("giro suave en un segundo: %.1f°" % rad_to_deg(turned))
	if absf(turned - _walk.smooth_turn_speed) > SMOOTH_TOLERANCE:
		_failures.append("el giro suave gira %.1f° en un segundo, no %.0f°" % [
			rad_to_deg(turned), rad_to_deg(_walk.smooth_turn_speed)])


## Guiñada de la cámara en el mundo (0 = mirando a -Z; positiva, a la izquierda).
func _yaw() -> float:
	var back := _camera.global_basis.z
	return atan2(back.x, back.z)


func _tap_key(key: Key) -> void:
	_hold_key(key, true)
	await _physics(5)
	_hold_key(key, false)
	await _physics(5)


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
