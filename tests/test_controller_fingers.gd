#-------------------------------------------------------------------------------
# test_controller_fingers.gd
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

## Prueba sin casco de los dedos con mandos ([GXDKControllerFingersModifier3D]) con
## [GXDKDesktopSimulator]: las manos delante del pecho, sin nada que coger, y el simulador manda
## gatillo y agarre analógicos, proximidad y toques capacitivos ([member STATES]). En cada estado
## comprueba:[br]
## - el cierre de cada dedo (pulgar, índice y los otros tres) frente a la curva esperada con los
##   valores por defecto, también el pulgar a medias y el índice que va al gatillo con el agarre
##   si el mando aún no ha dado el toque;[br]
## - que la punta del índice y la del corazón se acercan a la palma, paso a paso, al apretar el
##   gatillo y el agarre, y que el pulgar se mueve al tocar y no más con el agarre;[br]
## - que al cambiar de golpe la entrada el dedo pasa por valores intermedios (sin saltos);[br]
## - que con el modelo del mando visible los dedos son los mismos que sin él;[br]
## - con avatar, que su índice, su corazón y su pulgar se cierran también.[br]
## Se repite en las manos de GXDK solas y con el avatar (brazos con IK), con el modelo del mando
## oculto y visible. Con carpeta (y sin [code]--headless[/code]) guarda una foto de cada estado.
## [code]DOS_MANOS=1[/code] pone también la izquierda delante y saca una foto de las dos desde
## arriba. [code]MANO_DEL_MANDO=1[/code] añade la mano que el Quest saca del mando
## ([XRHandTracker] con fuente [code]CONTROLLER[/code]): los dedos deben seguir al mando igual.
## Uso: [code]res://tests/test_controller_fingers.tscn -- [modo 0|1|2|-1 = 0 y 1] [carpeta][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const RIGHT := GXDKDesktopSimulator.RIGHT
const REST := GXDKDesktopSimulator.FingerRest
## Estados: nombre, entradas forzadas en el mando derecho
## ([method GXDKDesktopSimulator.set_hand_input]), gatillo y agarre fijos
## ([member GXDKDesktopSimulator.analog_levels]), dedos sobre el mando
## ([member GXDKDesktopSimulator.finger_rest]), y cierre esperado de pulgar, índice y los otros
## tres. El primero va antes de cualquier toque del gatillo.
const STATES := [
	["grip_no_touch", {}, Vector2(0.0, 1.0), REST.OFF, [0.25, 0.35, 1.0]],
	["relaxed", {}, Vector2.ZERO, REST.OFF, [0.0, 0.0, 0.0]],
	["near", {}, Vector2.ZERO, REST.NEAR, [0.25, 0.25, 0.0]],
	["touching", {}, Vector2.ZERO, REST.TOUCHING, [0.5, 0.5, 0.0]],
	["trigger_0", {"trigger_touch": true}, Vector2(0.0, 0.0), REST.OFF, [0.0, 0.5, 0.0]],
	["trigger_25", {"trigger_touch": true}, Vector2(0.25, 0.0), REST.OFF, [0.0, 0.625, 0.0]],
	["trigger_50", {"trigger_touch": true}, Vector2(0.5, 0.0), REST.OFF, [0.0, 0.75, 0.0]],
	["trigger_75", {"trigger_touch": true}, Vector2(0.75, 0.0), REST.OFF, [0.0, 0.875, 0.0]],
	["trigger_100", {"trigger_touch": true}, Vector2(1.0, 0.0), REST.OFF, [0.0, 1.0, 0.0]],
	["trigger_curl", {"trigger_curl": 0.6}, Vector2.ZERO, REST.OFF, [0.0, 0.3, 0.0]],
	["grip_25", {}, Vector2(0.0, 0.25), REST.OFF, [0.0625, 0.0, 0.25]],
	["grip_50", {}, Vector2(0.0, 0.5), REST.OFF, [0.125, 0.0, 0.5]],
	["grip_75", {}, Vector2(0.0, 0.75), REST.OFF, [0.1875, 0.0, 0.75]],
	["grip_100", {}, Vector2(0.0, 1.0), REST.OFF, [0.25, 0.0, 1.0]],
	["thumb_stick", {"primary_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_ax", {"ax_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_by", {"by_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_rest", {"thumbrest_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_touch", {"thumb_touch": true}, Vector2.ZERO, REST.OFF, [0.5, 0.0, 0.0]],
	["thumb_near", {"thumb_proximity": true}, Vector2.ZERO, REST.OFF, [0.25, 0.0, 0.0]],
	["thumb_grip", {"thumb_touch": true}, Vector2(0.0, 1.0), REST.OFF, [0.5, 0.0, 1.0]],
	["all", {"trigger_touch": true, "thumb_touch": true}, Vector2(1.0, 1.0), REST.OFF,
		[0.5, 1.0, 1.0]],
]
## Tiempo para que los dedos lleguen a su cierre (el pulgar va a 10/s).
const SETTLE := 0.55
## Diferencia admitida entre el cierre medido y el esperado.
const CLOSURE_TOLERANCE := 0.02
## Diferencia admitida en las puntas de los dedos con el modelo del mando visible y oculto (m).
const MODEL_TOLERANCE := 0.002
## Cuánto tiene que acercarse a la palma la punta del dedo del avatar al cerrarlo (m).
const MIN_CLOSE := 0.01
## Cuánto tiene que moverse la punta del pulgar de GXDK al tocar el mando (m).
const MIN_THUMB_MOVE := 0.005

var _failures: Array[String] = []
var _sim: GXDKDesktopSimulator
var _controller_hands: Array[XRHandTracker] = []
var _player: Node3D
var _origin: XROrigin3D
var _hand: GXDKAvatarCollisionHand
var _avatar: GXDKPlayerAvatar
var _mod: GXDKControllerFingersModifier3D
var _model: XRController3D
var _folder := ""
# "modo/estado" -> {"gxdk": [puntas en el espacio de la muñeca], "avatar": [distancias]}
var _results := {}


func _ready() -> void:
	var only := Bench.arg_int(0, -1)
	_folder = Bench.arg_str(1, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.4, 0.4, 0.42))
	# Antes que el jugador, como un autoload: así el jugador encuentra los trackers.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("el simulador no se activa sin XR")
		Bench.finish(get_tree(), "controller_fingers", _failures)
		return
	_sim.view = GXDKDesktopSimulator.View.FREE
	_sim.show_hud = false
	if OS.has_environment("MANO_DEL_MANDO"):
		for side in 2:
			var h := XRHandTracker.new()
			h.name = &"/user/hand_tracker/left" if side == 0 else &"/user/hand_tracker/right"
			h.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
				else XRPositionalTracker.TRACKER_HAND_RIGHT
			h.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
			h.has_tracking_data = true
			XRServer.add_tracker(h)
			_controller_hands.append(h)
	var modes := [0, 1] if only < 0 else [only]
	for mode: int in modes:
		for model_visible: bool in [false, true]:
			await _run(mode, model_visible)
		_compare_model(mode)
	Bench.finish(get_tree(), "controller_fingers", _failures)


## Una pasada por todos los estados con un jugador nuevo.
func _run(mode: int, model_visible: bool) -> void:
	var run := "%s/%s" % [Bench.MODE_NAMES[mode], "mando" if model_visible else "sin_mando"]
	_player = Bench.make_player(mode)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D") as XROrigin3D
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	_model = _add_controller_model(model_visible)
	_place_hands()
	_set_inputs({}, Vector2.ZERO, REST.OFF)
	await _wait(0.4)
	_mod = _hand.get_controller_fingers_modifier()
	if _mod == null:
		_failures.append("%s: la mano no tiene GXDKControllerFingersModifier3D" % run)
	else:
		for s: Array in STATES:
			_set_inputs(s[1], s[2], s[3])
			await _wait(SETTLE)
			await _measure(run, s)
			await _photos(run, s[0])
		_check_curves(run)
		await _check_smooth(run, "index", {"trigger_touch": true}, Vector2(1.0, 0.0))
		await _check_smooth(run, "thumb", {"thumb_touch": true}, Vector2.ZERO)
		await _check_smooth(run, "middle", {}, Vector2(0.0, 1.0))
	_player.queue_free()
	_player = null
	await get_tree().physics_frame


## Un modelo del mando de pega en la mano derecha (sin colisión, como el de OpenXR): no debe
## cambiar los dedos.
func _add_controller_model(model_visible: bool) -> XRController3D:
	var c := XRController3D.new()
	c.name = "ControllerModel"
	c.tracker = &"right_hand"
	c.pose = &"grip"
	var body := Bench.box_mesh(Vector3(0.04, 0.045, 0.11), Color(0.15, 0.15, 0.17))
	body.position = Vector3(0.0, -0.01, 0.03)
	body.rotation_degrees = Vector3(-20.0, 0.0, 0.0)
	c.add_child(body)
	var face := Bench.box_mesh(Vector3(0.05, 0.02, 0.06), Color(0.2, 0.2, 0.22))
	face.position = Vector3(0.0, 0.03, -0.02)
	c.add_child(face)
	c.visible = model_visible
	_origin.add_child(c)
	return c


## Las manos delante del pecho, como sujetando los mandos (la palma hacia dentro y los dedos
## hacia delante y abajo). Sin [code]DOS_MANOS[/code], la izquierda queda apartada.
func _place_hands() -> void:
	var both := OS.has_environment("DOS_MANOS")
	for side in 2:
		var b := Basis.from_euler(Vector3(deg_to_rad(-25.0), 0.0, 0.0))
		var x := 0.12 if side == 1 else (-0.12 if both else -0.6)
		var pose := Transform3D(b, Vector3(x, 1.05, -0.38))
		_sim.set_hand_global_transform(side, pose)
		if side < _controller_hands.size():
			_controller_hands[side].set_pose(&"default",
				_origin.global_transform.affine_inverse() * pose, Vector3(), Vector3(),
				XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func _set_inputs(inputs: Dictionary, analog: Vector2, rest: int) -> void:
	_sim.analog_levels[RIGHT] = analog
	_sim.finger_rest[RIGHT] = rest as GXDKDesktopSimulator.FingerRest
	_sim.clear_hand_inputs(RIGHT)
	for k: String in inputs:
		_sim.set_hand_input(RIGHT, StringName(k), inputs[k])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Cierres del modificador y puntas de los dedos de la mano de GXDK y del avatar.
func _measure(run: String, s: Array) -> void:
	var state_name: String = s[0]
	var expected: Array = s[4]
	var got := [_mod.get_finger_closure("thumb"), _mod.get_finger_closure("index"),
		_mod.get_finger_closure("middle")]
	var labels := ["pulgar", "índice", "corazón"]
	for i in 3:
		if absf(got[i] - expected[i]) > CLOSURE_TOLERANCE:
			_failures.append("%s/%s: cierre del %s %.3f, se esperaba %.3f" % [
				run, state_name, labels[i], got[i], expected[i]])
	for f: String in ["ring", "little"]:
		if absf(_mod.get_finger_closure(f) - _mod.get_finger_closure("middle")) > 1e-4:
			_failures.append("%s/%s: el %s no va con el corazón" % [run, state_name, f])
	var r := {"closure": got, "gxdk": await _gxdk_tips()}
	if _avatar.get_skeleton() != null:
		r["avatar"] = await _avatar_tip_distances()
	_results[run + "/" + state_name] = r
	print("%-28s %-13s cierre pulgar %.2f índice %.2f corazón %.2f" % [run, state_name, got[0],
		got[1], got[2]])


## Curvas: el índice se acerca a la palma en cada paso del gatillo y el corazón en cada paso del
## agarre; el pulgar se mueve al tocar, menos al acercarse, y el agarre no lo cierra más.
func _check_curves(run: String) -> void:
	var index := []
	for n: String in ["trigger_0", "trigger_25", "trigger_50", "trigger_75", "trigger_100"]:
		index.append(_palm_distance(run, n, 1))
	_expect_decreasing(run, "índice con el gatillo", index)
	var middle := []
	for n: String in ["relaxed", "grip_25", "grip_50", "grip_75", "grip_100"]:
		middle.append(_palm_distance(run, n, 2))
	_expect_decreasing(run, "corazón con el agarre", middle)
	var touch := _thumb_move(run, "touching")
	var near := _thumb_move(run, "near")
	if touch < MIN_THUMB_MOVE:
		_failures.append("%s: el pulgar solo se mueve %.4f m al tocar" % [run, touch])
	if near <= 0.0 or near >= touch:
		_failures.append("%s: el pulgar cerca (%.4f m) no queda entre suelto y tocando (%.4f m)"
			% [run, near, touch])
	var tips_touch: Array = _results[run + "/thumb_touch"]["gxdk"]
	var tips_grip: Array = _results[run + "/thumb_grip"]["gxdk"]
	if (tips_touch[0] as Vector3).distance_to(tips_grip[0]) > MODEL_TOLERANCE:
		_failures.append("%s: el agarre cierra más el pulgar que lo tocaba" % run)
	if _results[run + "/relaxed"].has("avatar"):
		_expect_avatar_closer(run, "trigger_100", 0, "índice")
		_expect_avatar_closer(run, "grip_100", 1, "corazón")
		_expect_avatar_closer(run, "touching", 2, "pulgar", 0.003)


func _expect_decreasing(run: String, what: String, values: Array) -> void:
	for i in range(1, values.size()):
		if values[i] > values[i - 1] - 0.0005:
			_failures.append("%s: %s no se cierra paso a paso (%s)" % [run, what,
				", ".join(values.map(func(v: float) -> String: return "%.4f" % v))])
			return


func _expect_avatar_closer(run: String, state: String, finger: int, finger_name: String,
		minimum := MIN_CLOSE) -> void:
	var closed: float = _results[run + "/relaxed"]["avatar"][finger] \
		- _results[run + "/" + state]["avatar"][finger]
	if closed < minimum:
		_failures.append("%s/%s: el %s del avatar solo se cierra %.3f m" % [run, state,
			finger_name, closed])


func _palm_distance(run: String, state: String, finger: int) -> float:
	return (_results[run + "/" + state]["gxdk"][finger] as Vector3).length()


func _thumb_move(run: String, state: String) -> float:
	return (_results[run + "/" + state]["gxdk"][0] as Vector3).distance_to(
		_results[run + "/relaxed"]["gxdk"][0])


## Desde la mano suelta, cambia de golpe a [param inputs] y comprueba que el cierre de
## [param finger] sube sin saltos: siempre hacia arriba y pasando por valores intermedios.
func _check_smooth(run: String, finger: String, inputs: Dictionary, analog: Vector2) -> void:
	_set_inputs({}, Vector2.ZERO, REST.OFF)
	await _wait(SETTLE)
	var start := _mod.get_finger_closure(finger)
	_set_inputs(inputs, analog, REST.OFF)
	var samples: Array[float] = []
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < SETTLE * 1000.0:
		await get_tree().process_frame
		samples.append(_mod.get_finger_closure(finger))
	var target := _mod.get_target_closure(finger)
	var gap := target - start
	var middle := 0
	var first := -1.0
	var previous := start
	for v in samples:
		if v < previous - 1e-5:
			_failures.append("%s: el cierre del %s baja al subir" % [run, finger])
			return
		if first < 0.0 and absf(v - start) > 1e-5:
			first = v
		var f := (v - start) / gap if absf(gap) > 1e-4 else 1.0
		if f > 0.1 and f < 0.9:
			middle += 1
		previous = v
	if absf(gap) < 0.2 or middle < 2 or absf(first - start) > 0.9 * absf(gap) \
			or absf(samples[-1] - target) > CLOSURE_TOLERANCE:
		_failures.append("%s: el %s salta de %.2f a %.2f (%d intermedios en %d fotogramas)"
			% [run, finger, start, target, middle, samples.size()])
	_set_inputs({}, Vector2.ZERO, REST.OFF)


## Con el modelo del mando visible, los cierres y las puntas deben ser los mismos.
func _compare_model(mode: int) -> void:
	var a := "%s/sin_mando/" % Bench.MODE_NAMES[mode]
	var b := "%s/mando/" % Bench.MODE_NAMES[mode]
	for s: Array in STATES:
		if not _results.has(a + s[0]) or not _results.has(b + s[0]):
			continue
		var ra: Dictionary = _results[a + s[0]]
		var rb: Dictionary = _results[b + s[0]]
		for i in 3:
			if absf(ra["closure"][i] - rb["closure"][i]) > CLOSURE_TOLERANCE * 0.5 \
					or (ra["gxdk"][i] as Vector3).distance_to(rb["gxdk"][i]) > MODEL_TOLERANCE:
				_failures.append("%s%s: los dedos cambian con el modelo del mando" % [b, s[0]])
				break
		if ra.has("avatar") and rb.has("avatar"):
			for i in 3:
				if absf(ra["avatar"][i] - rb["avatar"][i]) > MODEL_TOLERANCE:
					_failures.append("%s%s: los dedos del avatar cambian con el modelo del mando"
						% [b, s[0]])
					break


## Puntas del pulgar, el índice y el corazón derechos de la mano de GXDK (su esqueleto fantasma,
## el que mueve el modificador y se copia a la mano y al avatar), en el espacio de la muñeca.
func _gxdk_tips() -> Array:
	var skel := _hand.get("_ghost_skeleton") as Skeleton3D
	var names := ["RightHand", "RightThumbTip", "RightIndexTip", "RightMiddleTip"]
	var ids := []
	for n: String in names:
		ids.append(skel.find_bone(n) if skel else -1)
	if ids.has(-1):
		_failures.append("sin huesos de la mano de GXDK")
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var out := []
	var read := func() -> void:
		if out.is_empty():
			var palm := skel.get_bone_global_pose(ids[0])
			for k in range(1, ids.size()):
				out.append(palm.affine_inverse() * skel.get_bone_global_pose(ids[k]).origin)
	skel.skeleton_updated.connect(read)
	await get_tree().process_frame
	await get_tree().process_frame
	skel.skeleton_updated.disconnect(read)
	return out if out.size() == 3 else [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


## Distancia de la punta del índice, el corazón y el pulgar derechos del avatar al centro de su
## palma.
func _avatar_tip_distances() -> Array[float]:
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	var ids := []
	for r: String in ["index_r3", "middle_r3", "thumb_r3"]:
		ids.append(bones.get(r, -1))
	if ids.has(-1):
		return [0.0, 0.0, 0.0]
	var pos: Dictionary = await Bench.read_bones(get_tree(), skel, ids)
	var palm := (_avatar.get_hand_frame(1) as Transform3D).origin
	var out: Array[float] = []
	for id: int in ids:
		out.append((pos[id] as Vector3).distance_to(palm))
	return out


## La mano derecha desde el lado del pulgar y desde arriba (y las dos con DOS_MANOS).
func _photos(run: String, state: String) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var cam := _sim.get_free_camera()
	var prefix := run.replace("/", "_") + "_" + state
	var center := _hand.global_position
	cam.look_from(center + Vector3(-0.22, 0.04, 0.0), center)
	await Bench.capture(get_tree(), _folder, prefix + "_side")
	cam.look_from(center + Vector3(0.02, 0.24, 0.1), center)
	await Bench.capture(get_tree(), _folder, prefix + "_back")
	if OS.has_environment("DOS_MANOS"):
		cam.look_from(Vector3(0.0, 1.45, -0.25), Vector3(0.0, 1.05, -0.43))
		await Bench.capture(get_tree(), _folder, prefix + "_both")
