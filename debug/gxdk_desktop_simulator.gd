#-------------------------------------------------------------------------------
# gxdk_desktop_simulator.gd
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

class_name GXDKDesktopSimulator
extends Node

## Simulador de escritorio: jugar sin casco con cualquier escena que use el rig de GXDK.
##
## Registra en el [XRServer] un tracker de cabeza ([code]head[/code]) y dos de mando
## ([code]left_hand[/code], [code]right_hand[/code]) y los mueve con el teclado y el ratón, así que
## todo lo de GXDK que lee trackers (la [XRCamera3D], los [XRController3D], las
## [GXDKCollisionHand], [GXDKPickup], [GXDKPointer], [GXDKDirectMovement],
## [GXDKPhysicalMovementHandler]…) funciona como con el visor. Hace actual la [XRCamera3D] del
## [XROrigin3D] actual, ofrece una [GXDKFreeCamera] ([kbd]F2[/kbd]) y guarda capturas
## ([kbd]F12[/kbd]). Viene de [code]ModoSinCasco[/code] del juego [i]the game[/i],
## que solo ponía una cámara libre; los mandos simulados son nuevos.[br][br]
## [b]Uso:[/b] como autoload (recomendado; sigue a la escena aunque cambie) o como nodo en
## cualquier parte de la escena. Con [member activation] en [constant AUTO] se activa al entrar en
## el árbol si no hay ninguna interfaz XR inicializada, y se apaga solo si una arranca después.
## En la línea de órdenes, [code]--gxdk-desktop[/code] lo fuerza y [code]--gxdk-no-desktop[/code]
## lo apaga.[br]
## [b]Mandos:[/b] la mano activa sigue al cursor a [member hand_distance_default] de los ojos y
## apunta hacia él; las poses van en el espacio de la cabeza, así que las manos acompañan a la
## mirada. Los controles están en la ayuda ([kbd]F1[/kbd]) y en
## [code]DOC/caracteristicas/simulador-de-escritorio.md[/code].

## Se emite al activarse (trackers registrados y cámara puesta).
signal activated
## Se emite al desactivarse.
signal deactivated
## Se emite al guardar una captura, con su ruta.
signal screenshot_saved(path: String)

## Cuándo se activa.
enum Activation {
	## Solo si no hay ninguna interfaz XR inicializada.
	AUTO,
	## Siempre. Con una interfaz XR en marcha, sustituye sus trackers y la ventana deja de ser XR.
	ALWAYS,
	## Nunca.
	NEVER,
}

## Dedos de una mano sobre el mando, para los sensores capacitivos y de proximidad ([kbd]T[/kbd]).
enum FingerRest {
	## Los dedos lejos del mando: solo tocan lo que se pulse.
	OFF,
	## Índice y pulgar cerca del gatillo y de la cara del mando: proximidad sin toque.
	NEAR,
	## Índice sobre el gatillo y pulgar sobre el reposapulgar: toque.
	TOUCHING,
}

## Qué cámara se ve.
enum View {
	## La [XRCamera3D] del jugador, movida por el tracker de cabeza.
	PLAYER,
	## La [GXDKFreeCamera], separada del jugador.
	FREE,
}

## Mano izquierda.
const LEFT := 0
## Mano derecha.
const RIGHT := 1
## Argumento que fuerza el simulador.
const ARG_FORCE := "--gxdk-desktop"
## Argumento que lo apaga.
const ARG_DISABLE := "--gxdk-no-desktop"
## Nombres de los trackers de mando, por mano.
const CONTROLLER_TRACKERS: Array[StringName] = [&"left_hand", &"right_hand"]
## Poses que se publican en cada mando (todas iguales).
const CONTROLLER_POSES: Array[StringName] = [&"default", &"aim", &"grip"]
## Posición de reposo de cada mano en el espacio de la cabeza.
const REST_POSITIONS: Array[Vector3] = [Vector3(-0.18, -0.3, -0.45), Vector3(0.18, -0.3, -0.45)]
## Texto de la ayuda ([kbd]F1[/kbd]).
const HELP: Array[String] = [
	"Ratón: la mano activa sigue al cursor · rueda: más cerca o más lejos",
	"Botón derecho mantenido: mirar · Ctrl + ratón: girar la mano · Ctrl + rueda: muñeca",
	"Clic izquierdo: gatillo · G: agarre fijo (otra vez, soltar) · botón central: agarre",
	"Shift + rueda: gatillo fijo · Alt + rueda: agarre fijo (de 0,1 en 0,1)",
	"T: dedos sobre el mando (lejos, cerca, tocando) · 5: tocar el reposapulgar",
	"1: A/X · 2: B/Y · 3: clic del stick · 4: menú · Tab: cambiar de mano · R: reposo",
	"W A S D: stick izquierdo · flechas: stick derecho · C: agacharse",
	"F2: cámara libre (W A S D, Q E, Shift, Alt, botón derecho) · F12: captura · F1: ayuda",
]

#region Export variables
## Cuándo se activa. La línea de órdenes manda sobre esto.
@export var activation: Activation = Activation.AUTO

## Altura de los ojos sobre el [XROrigin3D], de pie.
@export_range(0.5, 2.5, 0.01, "suffix:m") var head_height: float = 1.7

## Fracción de [member head_height] al agacharse ([kbd]C[/kbd]).
@export_range(0.2, 1.0, 0.01) var crouch_factor: float = 0.6

## Radianes de giro por píxel de ratón, al mirar y al girar la mano.
@export_range(0.0005, 0.02, 0.0005) var mouse_sensitivity: float = 0.004

## Distancia inicial de la mano activa a los ojos al seguir al cursor.
@export_range(0.1, 1.5, 0.01, "suffix:m") var hand_distance_default: float = 0.5

## Distancia mínima y máxima de una mano a los ojos (rueda del ratón).
@export var hand_distance_range: Vector2 = Vector2(0.15, 1.2)

## Carpeta de las capturas ([kbd]F12[/kbd]).
@export var screenshot_folder: String = "user://screenshots"

## Enseña la línea de estado y la ayuda en pantalla.
@export var show_hud: bool = true:
	set(value):
		show_hud = value
		if _hud:
			_hud.visible = value
#endregion

#region Public variables
## Vista actual. Al pasar a [constant FREE], la cámara libre empieza donde está la cabeza.
var view: View = View.PLAYER:
	set(value):
		view = value
		_apply_view()

## Mano que mueven el ratón y los botones ([constant LEFT] o [constant RIGHT]). Al cambiarla, el
## cursor va a ella.
var active_hand: int = RIGHT:
	set(value):
		active_hand = clampi(value, LEFT, RIGHT)
		_warp_to_hand(active_hand)

## Gatillo ([code]x[/code]) y agarre ([code]y[/code]) fijos de cada mano (0..1), los de
## [kbd]Shift[/kbd]/[kbd]Alt[/kbd] + rueda. El ratón y [kbd]G[/kbd] los suben a 1 mientras se
## pulsan. Se publican en el siguiente fotograma (o al llamar a [method set_hand_input]).
var analog_levels: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

## Dedos de cada mano sobre el mando ([kbd]T[/kbd]): desde [constant FingerRest.NEAR] el mando da
## [code]trigger_proximity[/code] y [code]thumb_proximity[/code], y con
## [constant FingerRest.TOUCHING] también [code]trigger_touch[/code] y
## [code]thumbrest_touch[/code]. Se publican como [member analog_levels].
var finger_rest: Array[FingerRest] = [FingerRest.OFF, FingerRest.OFF]

## Cabeza agachada ([kbd]C[/kbd]): a [member crouch_factor] de [member head_height].
var crouched: bool = false:
	set(value):
		crouched = value
		_update()
#endregion

#region Private variables
var _active: bool = false
var _mode: Activation = Activation.AUTO
var _viewport_was_xr: bool = false
var _head_yaw: float = 0.0
var _head_pitch: float = 0.0
# Poses de las manos en el espacio de la cabeza.
var _hands: Array[Transform3D] = [Transform3D(), Transform3D()]
var _hand_distance: Array[float] = [0.5, 0.5]
var _hand_rotation: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _last_hand_origin: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _grip_locked: Array[bool] = [false, false]
var _input_overrides: Array[Dictionary] = [{}, {}]
var _sent_inputs: Array[Dictionary] = [{}, {}]
var _head_tracker: XRPositionalTracker
var _controller_trackers: Array[XRControllerTracker] = []
var _replaced_trackers: Array[XRTracker] = []
var _origins: Array[XROrigin3D] = []
var _origin: XROrigin3D
var _free_camera: GXDKFreeCamera
var _hud: CanvasLayer
var _hud_label: Label
var _help_visible: bool = false
# "" (el ratón mueve la mano), "look" (mirar) o "rotate" (girar la mano).
var _mouse_grab: String = ""
var _mouse_before := Vector2.ZERO
#endregion


#region Public functions
## Guarda una captura de [param viewport] en [param path] (PNG). Espera al siguiente dibujado.
## Sin ventana ([code]--headless[/code]) devuelve [constant ERR_UNAVAILABLE].
static func capture_viewport(viewport: Viewport, path: String) -> Error:
	if DisplayServer.get_name() == "headless":
		return ERR_UNAVAILABLE
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	await RenderingServer.frame_post_draw
	var img := viewport.get_texture().get_image()
	if not img:
		return ERR_UNAVAILABLE
	return img.save_png(path)


## [code]true[/code] si el simulador está activo.
func is_active() -> bool:
	return _active


## Activa el simulador ya, sin mirar [member activation] (si hay una interfaz XR en marcha, como
## [constant ALWAYS]).
func activate() -> void:
	if _active or not is_inside_tree():
		return
	if _xr_running():
		_mode = Activation.ALWAYS
	_active = true
	_viewport_was_xr = get_viewport().use_xr
	get_viewport().use_xr = false
	_create_trackers()
	reset_hands()
	for o in get_tree().root.find_children("*", "XROrigin3D", true, false):
		_on_node_added(o)
	get_tree().node_added.connect(_on_node_added)
	_free_camera = GXDKFreeCamera.new()
	_free_camera.name = "GXDKFreeCamera"
	_free_camera.near = 0.02
	_free_camera.input_enabled = false
	add_child(_free_camera)
	_create_hud()
	set_process(true)
	set_process_unhandled_input(true)
	_update()
	print("GXDKDesktopSimulator: activo (F1 ayuda, F2 cámara libre, F12 captura)")
	activated.emit()


## Desactiva el simulador: quita sus trackers y devuelve los que hubiera sustituido.
func deactivate() -> void:
	if not _active:
		return
	_active = false
	set_process(false)
	set_process_unhandled_input(false)
	_set_mouse_grab("")
	if get_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	XRServer.remove_tracker(_head_tracker)
	for t in _controller_trackers:
		XRServer.remove_tracker(t)
	_controller_trackers.clear()
	_head_tracker = null
	for t in _replaced_trackers:
		XRServer.add_tracker(t)
	_replaced_trackers.clear()
	if _free_camera:
		_free_camera.queue_free()
		_free_camera = null
	if _hud:
		_hud.queue_free()
		_hud = null
		_hud_label = null
	_origins.clear()
	_origin = null
	if _viewport_was_xr and is_inside_tree():
		get_viewport().use_xr = true
	deactivated.emit()


## [XROrigin3D] que sigue el simulador: el actual de la ventana.
func get_origin() -> XROrigin3D:
	return _origin


## [XRCamera3D] del [XROrigin3D] que sigue el simulador.
func get_xr_camera() -> XRCamera3D:
	if not _origin:
		return null
	for c in _origin.get_children():
		if c is XRCamera3D:
			return c
	return null


## Cámara libre ([kbd]F2[/kbd]); [code]null[/code] si el simulador no está activo.
func get_free_camera() -> GXDKFreeCamera:
	return _free_camera


## Pose de la cabeza en el espacio del [XROrigin3D] (la que recibe el tracker [code]head[/code]).
func get_head_transform() -> Transform3D:
	var h := head_height * (crouch_factor if crouched else 1.0)
	return Transform3D(Basis.from_euler(Vector3(_head_pitch, _head_yaw, 0.0)), Vector3(0, h, 0))


## Gira la cabeza: [param yaw_deg] hacia la izquierda y [param pitch_deg] hacia arriba.
func set_head_rotation(yaw_deg: float, pitch_deg: float) -> void:
	_head_yaw = deg_to_rad(yaw_deg)
	_head_pitch = clampf(deg_to_rad(pitch_deg), -1.45, 1.45)
	_update()


## Gira la cabeza para mirar a [param target] (en el mundo).
func look_at_point(target: Vector3) -> void:
	var local := _origin_global().affine_inverse() * target - get_head_transform().origin
	if local.length() < 0.001:
		return
	_head_yaw = atan2(-local.x, -local.z)
	_head_pitch = clampf(atan2(local.y, Vector2(local.x, local.z).length()), -1.45, 1.45)
	_update()


## Pose de la mano [param hand] en el espacio de la cabeza.
func get_hand_transform(hand: int) -> Transform3D:
	return _hands[hand]


## Pone la mano [param hand] en [param pose], en el espacio de la cabeza (se queda ahí al mirar).
func set_hand_transform(hand: int, pose: Transform3D) -> void:
	_hands[hand] = pose
	_hand_distance[hand] = clampf(pose.origin.length(), hand_distance_range.x,
		hand_distance_range.y)
	_update()


## Pose de la mano [param hand] en el mundo.
func get_hand_global_transform(hand: int) -> Transform3D:
	return _origin_global() * get_head_transform() * _hands[hand]


## Pone la mano [param hand] en [param pose], en el mundo.
func set_hand_global_transform(hand: int, pose: Transform3D) -> void:
	set_hand_transform(hand,
		(_origin_global() * get_head_transform()).affine_inverse() * pose)


## Devuelve las dos manos a su reposo, sin giros.
func reset_hands() -> void:
	for h in 2:
		_hand_rotation[h] = Vector3.ZERO
		_hand_distance[h] = hand_distance_default
		_place_hand(h, REST_POSITIONS[h])
		_last_hand_origin[h] = Vector3.INF
	_update()


## Fija o suelta el agarre de [param hand] (lo que hace [kbd]G[/kbd]).
func set_grip_locked(hand: int, locked: bool) -> void:
	_grip_locked[hand] = locked
	_update()


## [code]true[/code] si el agarre de [param hand] está fijo.
func is_grip_locked(hand: int) -> bool:
	return _grip_locked[hand]


## Fuerza la entrada [param input_name] del mando [param hand] a [param value] (gana al teclado)
## hasta [method clear_hand_inputs]. Los nombres son los del action map de GXDK
## ([code]trigger[/code], [code]grip[/code], [code]primary[/code], [code]ax_button[/code]…).
func set_hand_input(hand: int, input_name: StringName, value: Variant) -> void:
	_input_overrides[hand][input_name] = value
	_update()


## Quita las entradas forzadas con [method set_hand_input].
func clear_hand_inputs(hand: int) -> void:
	_input_overrides[hand].clear()
	_update()


## Guarda una captura de la ventana, sin la línea de estado. Sin [param path], en
## [member screenshot_folder] con la fecha. Devuelve la ruta, o [code]""[/code] si no se pudo.
func capture_screenshot(path: String = "") -> String:
	if path == "":
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		path = screenshot_folder.path_join("gxdk_%s_%03d.png" % [stamp,
			Time.get_ticks_msec() % 1000])
	var hud_visible := _hud != null and _hud.visible
	if _hud:
		_hud.visible = false
	var err: Error = await capture_viewport(get_viewport(), path)
	if _hud:
		_hud.visible = hud_visible
	if err != OK:
		push_warning("GXDKDesktopSimulator: no se pudo guardar la captura (%s)" %
			error_string(err))
		return ""
	print("GXDKDesktopSimulator: captura en ", ProjectSettings.globalize_path(path))
	screenshot_saved.emit(path)
	return path
#endregion


#region Private functions
func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	if Engine.is_editor_hint():
		return
	_mode = _requested_activation()
	if _mode == Activation.NEVER:
		return
	# Godot arranca OpenXR antes que los scripts (si está activado en el proyecto), así que aquí ya
	# se sabe. Como autoload, esto pasa antes que la escena: el jugador encuentra los trackers en
	# su _ready(). Si después arranca una interfaz (GXDKStartXR), _process() lo apaga.
	if _mode == Activation.AUTO and _xr_running():
		print_verbose("GXDKDesktopSimulator: hay una interfaz XR en marcha, no se activa")
		return
	activate()


func _exit_tree() -> void:
	deactivate()


func _apply_view() -> void:
	_set_mouse_grab("")
	if not _active:
		return
	var cam := get_xr_camera()
	if view == View.FREE:
		if cam:
			_free_camera.global_transform = cam.global_transform
		_free_camera.input_enabled = true
		_free_camera.current = true
	else:
		_free_camera.input_enabled = false
		if cam:
			cam.current = true
	_update()


func _warp_to_hand(hand: int) -> void:
	var cam := get_xr_camera()
	if _active and cam and view == View.PLAYER:
		var at := cam.global_transform * _hands[hand].origin
		if not cam.is_position_behind(at):
			Input.warp_mouse(cam.unproject_position(at))
	_update()


func _requested_activation() -> Activation:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	if ARG_DISABLE in args:
		return Activation.NEVER
	if ARG_FORCE in args:
		return Activation.ALWAYS
	return activation


func _xr_running() -> bool:
	var openxr := XRServer.find_interface("OpenXR")
	if openxr and openxr.is_initialized():
		return true
	var primary := XRServer.primary_interface
	return primary != null and primary.is_initialized()


func _create_trackers() -> void:
	_head_tracker = XRPositionalTracker.new()
	_head_tracker.name = &"head"
	_head_tracker.type = XRServer.TRACKER_HEAD
	_add_tracker(_head_tracker)
	for h in 2:
		var t := XRControllerTracker.new()
		t.name = CONTROLLER_TRACKERS[h]
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if h == LEFT \
			else XRPositionalTracker.TRACKER_HAND_RIGHT
		_add_tracker(t)
		_controller_trackers.append(t)
	for h in 2:
		_sent_inputs[h].clear()


func _add_tracker(tracker: XRTracker) -> void:
	var old := XRServer.get_tracker(tracker.name)
	if old:
		_replaced_trackers.append(old)
		XRServer.remove_tracker(old)
	XRServer.add_tracker(tracker)


func _on_node_added(node: Node) -> void:
	var origin := node as XROrigin3D
	if origin and not _origins.has(origin):
		_origins.append(origin)


func _refresh_origin() -> void:
	if _origin and is_instance_valid(_origin) and _origin.is_inside_tree() and _origin.current:
		return
	# Sin tipo en el parámetro: un origen liberado ya no es un XROrigin3D. assign() conserva el
	# tipo del array (filter() devuelve uno sin tipo).
	_origins.assign(_origins.filter(func(o: Variant) -> bool:
		return is_instance_valid(o) and (o as Node).is_inside_tree()))
	_origin = null
	for o in _origins:
		if o.current:
			_origin = o
			return
	if not _origins.is_empty():
		_origin = _origins[0]
		_origin.current = true


func _origin_global() -> Transform3D:
	_refresh_origin()
	return _origin.global_transform if _origin else Transform3D()


func _place_hand(hand: int, position_in_head: Vector3) -> void:
	var dir := position_in_head.normalized()
	var aim := Basis()
	if dir != Vector3.ZERO and absf(dir.y) < 0.99:
		aim = Basis.looking_at(dir, Vector3.UP)
	_hands[hand] = Transform3D(aim * Basis.from_euler(_hand_rotation[hand]), position_in_head)


func _process(delta: float) -> void:
	if _mode == Activation.AUTO and _xr_running():
		print("GXDKDesktopSimulator: ha arrancado una interfaz XR, se desactiva")
		deactivate()
		return
	_refresh_origin()
	if view == View.PLAYER:
		var cam := get_xr_camera()
		if cam and not cam.current:
			cam.current = true
	elif _free_camera and not _free_camera.current:
		_free_camera.current = true
	_update(delta)


# Publica las poses y las entradas en los trackers y pone al día la línea de estado.
func _update(delta: float = 0.0) -> void:
	if not _active:
		return
	var head := get_head_transform()
	_head_tracker.set_pose(&"default", head, Vector3.ZERO, Vector3.ZERO,
		XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	for h in 2:
		var pose := head * _hands[h]
		var velocity := Vector3.ZERO
		if delta > 0.0 and _last_hand_origin[h] != Vector3.INF:
			velocity = (pose.origin - _last_hand_origin[h]) / delta
		_last_hand_origin[h] = pose.origin
		for p in CONTROLLER_POSES:
			_controller_trackers[h].set_pose(p, pose, velocity, Vector3.ZERO,
				XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		_send_inputs(h)
	_update_hud()


func _send_inputs(hand: int) -> void:
	var inputs := _read_inputs(hand)
	inputs.merge(_input_overrides[hand], true)
	var sent := _sent_inputs[hand]
	# Una entrada forzada que ya no está (y que el teclado no da) vuelve a su valor en reposo.
	for k: StringName in sent:
		if not inputs.has(k):
			inputs[k] = type_convert(null, typeof(sent[k]))
	for k: StringName in inputs:
		var v: Variant = inputs[k]
		if not sent.has(k) or sent[k] != v:
			_controller_trackers[hand].set_input(k, v)
			sent[k] = v


func _read_inputs(hand: int) -> Dictionary:
	var playing := view == View.PLAYER
	var active := playing and hand == active_hand
	var stick := Vector2.ZERO
	if playing:
		if hand == LEFT:
			stick = Vector2(_axis(KEY_D, KEY_A), _axis(KEY_W, KEY_S))
		else:
			stick = Vector2(_axis(KEY_RIGHT, KEY_LEFT), _axis(KEY_UP, KEY_DOWN))
		stick = stick.limit_length(1.0)
	var levels := analog_levels[hand].clamp(Vector2.ZERO, Vector2.ONE)
	var trigger := 1.0 if active and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		else levels.x
	var grip := 1.0 if _grip_locked[hand] or \
		(active and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)) else levels.y
	var ax := active and Input.is_physical_key_pressed(KEY_1)
	var by := active and Input.is_physical_key_pressed(KEY_2)
	var click := active and Input.is_physical_key_pressed(KEY_3)
	var menu := active and Input.is_physical_key_pressed(KEY_4)
	var rest := finger_rest[hand]
	var touching := rest == FingerRest.TOUCHING
	var near := rest != FingerRest.OFF
	var thumbrest := touching or (active and Input.is_physical_key_pressed(KEY_5))
	var stick_touch := click or stick != Vector2.ZERO
	var thumb := ax or by or stick_touch or thumbrest
	var trigger_touch := trigger > 0.0 or touching
	return {
		&"trigger": trigger, &"trigger_click": trigger > 0.5, &"trigger_touch": trigger_touch,
		&"trigger_proximity": trigger_touch or near,
		&"grip": grip, &"grip_click": grip > 0.5,
		&"primary": stick, &"primary_click": click, &"primary_touch": stick_touch,
		&"ax_button": ax, &"ax_touch": ax, &"by_button": by, &"by_touch": by,
		&"menu_button": menu, &"thumbrest_touch": thumbrest, &"thumb_touch": thumb,
		&"thumb_proximity": thumb or near,
	}


func _axis(positive: Key, negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - \
		float(Input.is_physical_key_pressed(negative))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key:
		_on_key(key)
		return
	if view != View.PLAYER:
		return
	var button := event as InputEventMouseButton
	if button:
		_on_mouse_button(button)
		return
	var motion := event as InputEventMouseMotion
	if motion:
		_on_mouse_motion(motion)


func _on_key(key: InputEventKey) -> void:
	if key.echo:
		return
	if key.physical_keycode == KEY_CTRL:
		if key.pressed and view == View.PLAYER and _mouse_grab == "":
			_set_mouse_grab("rotate")
		elif not key.pressed and _mouse_grab == "rotate":
			_set_mouse_grab("")
		return
	if not key.pressed:
		return
	match key.physical_keycode:
		KEY_F1:
			_help_visible = not _help_visible
		KEY_F2:
			view = View.FREE if view == View.PLAYER else View.PLAYER
		KEY_F12:
			capture_screenshot()
	if view != View.PLAYER:
		_update_hud()
		return
	match key.physical_keycode:
		KEY_TAB:
			active_hand = RIGHT if active_hand == LEFT else LEFT
		KEY_G:
			_grip_locked[active_hand] = not _grip_locked[active_hand]
		KEY_T:
			finger_rest[active_hand] = ((finger_rest[active_hand] + 1) % 3) as FingerRest
		KEY_R:
			reset_hands()
		KEY_C:
			crouched = not crouched
	_update()


func _on_mouse_button(button: InputEventMouseButton) -> void:
	var h := active_hand
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			if button.pressed:
				_set_mouse_grab("look")
			elif _mouse_grab == "look":
				_set_mouse_grab("")
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not button.pressed:
				return
			var step := 1.0 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if button.shift_pressed or button.alt_pressed:
				var add := Vector2(0.1 * step, 0.0) if button.shift_pressed \
					else Vector2(0.0, 0.1 * step)
				analog_levels[h] = (analog_levels[h] + add).snapped(Vector2(0.1, 0.1)) \
					.clamp(Vector2.ZERO, Vector2.ONE)
			elif button.ctrl_pressed:
				_hand_rotation[h].z += step * 0.15
				_place_hand(h, _hands[h].origin)
			else:
				_hand_distance[h] = clampf(_hand_distance[h] * (1.0 + 0.08 * step),
					hand_distance_range.x, hand_distance_range.y)
				_place_hand(h, _hands[h].origin.normalized() * _hand_distance[h])
			_update()


func _on_mouse_motion(motion: InputEventMouseMotion) -> void:
	var h := active_hand
	match _mouse_grab:
		"look":
			_head_yaw -= motion.relative.x * mouse_sensitivity
			_head_pitch = clampf(_head_pitch - motion.relative.y * mouse_sensitivity, -1.45, 1.45)
		"rotate":
			_hand_rotation[h].y -= motion.relative.x * mouse_sensitivity
			_hand_rotation[h].x -= motion.relative.y * mouse_sensitivity
			_place_hand(h, _hands[h].origin)
		_:
			var cam := get_xr_camera()
			if not cam:
				return
			var dir := cam.project_local_ray_normal(motion.position)
			if dir.is_zero_approx():
				return
			_place_hand(h, dir.normalized() * _hand_distance[h])
	_update()


func _set_mouse_grab(mode: String) -> void:
	if mode == _mouse_grab:
		return
	if _mouse_grab == "":
		_mouse_before = get_viewport().get_mouse_position()
	_mouse_grab = mode
	if mode == "":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(_mouse_before)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _create_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "GXDKDesktopSimulatorHUD"
	_hud.layer = 100
	_hud.visible = show_hud
	add_child(_hud)
	_hud_label = Label.new()
	_hud_label.position = Vector2(10, 8)
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_label.add_theme_font_size_override("font_size", 14)
	_hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud_label.add_theme_constant_override("outline_size", 4)
	_hud.add_child(_hud_label)


func _update_hud() -> void:
	if not _hud_label:
		return
	var text := "GXDK sin casco · vista: %s · mano activa: %s · agarre fijo: %s · F1 ayuda" % [
		"jugador" if view == View.PLAYER else "cámara libre",
		"izquierda" if active_hand == LEFT else "derecha",
		"/".join([("I" if _grip_locked[LEFT] else "-"), ("D" if _grip_locked[RIGHT] else "-")])]
	var h := active_hand
	if analog_levels[h] != Vector2.ZERO:
		text += " · gatillo %.1f, agarre %.1f" % [analog_levels[h].x, analog_levels[h].y]
	if finger_rest[h] != FingerRest.OFF:
		text += " · dedos %s" % ("cerca" if finger_rest[h] == FingerRest.NEAR else "tocando")
	if crouched:
		text += " · agachado"
	if _help_visible:
		text += "\n" + "\n".join(HELP)
	if _hud_label.text != text:
		_hud_label.text = text
#endregion
