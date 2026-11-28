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

## Prueba sin casco de los dedos con mandos (de [code]poc/colision_manos/prueba_dedos_mando[/code]
## del juego): las manos delante del pecho, sin nada que coger, en cada estado del mando (suelta,
## dedo en el gatillo, gatillo apretado, agarre, pulgar sobre los botones, todo). Comprueba que el
## índice del avatar se cierra con el gatillo y el corazón con el agarre, midiendo la punta de
## cada dedo frente al centro de la palma del avatar.
## Con carpeta (y sin [code]--headless[/code]) guarda una foto de cada estado.
## [code]DOS_MANOS=1[/code] pone también la izquierda delante y saca una foto de las dos desde
## arriba. [code]MANO_DEL_MANDO=1[/code] añade la mano que el Quest saca del mando
## ([XRHandTracker] con fuente [code]CONTROLLER[/code]): los dedos deben seguir al mando igual.
## Uso: [code]res://tests/test_controller_fingers.tscn -- [modo 0|1|2] [carpeta][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const STATES := {
	"relaxed": {},
	"trigger_touch": {"trigger_touch": true},
	"trigger": {"trigger_touch": true, "trigger": 1.0},
	"grip": {"grip": 1.0},
	"thumb": {"thumb_touch": true},
	"all": {"trigger_touch": true, "trigger": 1.0, "grip": 1.0, "thumb_touch": true},
	"grip_thumb": {"grip": 1.0, "thumb_touch": true, "trigger_touch": true},
}
## Cuánto tiene que acercarse a la palma la punta del dedo al cerrarlo.
const MIN_CLOSE := 0.01

var _failures: Array[String] = []
var _trackers: Array[XRControllerTracker] = []
var _controller_hands: Array[XRHandTracker] = []
var _origin: Node3D
var _folder := ""
var _camera: GXDKFreeCamera


func _ready() -> void:
	var mode := Bench.arg_int(0, 1)
	_folder = Bench.arg_str(1, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.4, 0.4, 0.42))
	_camera = Bench.desktop_camera(self)
	var player := Bench.make_player(mode)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	for side in 2:
		var t := Bench.add_controller_tracker(side)
		_trackers.append(t)
		if OS.has_environment("MANO_DEL_MANDO"):
			var h := XRHandTracker.new()
			h.name = &"/user/hand_tracker/left" if side == 0 else &"/user/hand_tracker/right"
			h.hand = t.hand
			h.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
			h.has_tracking_data = true
			XRServer.add_tracker(h)
			_controller_hands.append(h)
	await _hold(30, {})
	var tips := {}
	for state: String in STATES:
		await _hold(25, STATES[state])
		if avatar.get_skeleton() != null:
			tips[state] = await _tip_distances(avatar)
			print("%s %-13s índice %.3f m, corazón %.3f m, pulgar %.3f m de la palma" % [
				Bench.MODE_NAMES[mode], state, tips[state][0], tips[state][1], tips[state][2]])
		await _photos(state)
	if mode > 0:
		_expect_closer(tips, "trigger", 0, "índice")
		_expect_closer(tips, "grip", 1, "corazón")
	Bench.finish(get_tree(), "controller_fingers", _failures)


func _expect_closer(tips: Dictionary, state: String, finger: int, finger_name: String) -> void:
	if not tips.has(state) or not tips.has("relaxed"):
		_failures.append("sin medidas de los dedos")
		return
	var closed: float = tips["relaxed"][finger] - tips[state][finger]
	if closed < MIN_CLOSE:
		_failures.append("%s: el %s solo se cierra %.3f m" % [state, finger_name, closed])


## Distancia de la punta del índice, el corazón y el pulgar derechos del avatar al centro de su
## palma.
func _tip_distances(avatar: GXDKPlayerAvatar) -> Array[float]:
	var skel := avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	var roles := ["index_r3", "middle_r3", "thumb_r3"]
	var ids := []
	for r: String in roles:
		ids.append(bones.get(r, -1))
	if ids.has(-1):
		return [0.0, 0.0, 0.0]
	var pos: Dictionary = await Bench.read_bones(get_tree(), skel, ids)
	var palm := (avatar.get_hand_frame(1) as Transform3D).origin
	var out: Array[float] = []
	for id: int in ids:
		out.append((pos[id] as Vector3).distance_to(palm))
	return out


## Las dos manos delante del pecho, como sujetando los mandos (la palma hacia dentro y los dedos
## hacia delante y abajo). Sin [code]DOS_MANOS[/code], la izquierda queda apartada.
func _hold(frames: int, inputs: Dictionary) -> void:
	var both := OS.has_environment("DOS_MANOS")
	for i in frames:
		for side in 2:
			var b := Basis.from_euler(Vector3(deg_to_rad(-25.0), 0.0, 0.0))
			var x := 0.12 if side == 1 else (-0.12 if both else -0.6)
			var pose := Transform3D(b, Vector3(x, 1.05, -0.38))
			var t := _trackers[side]
			Bench.set_grip_pose(t, _origin, pose)
			if side < _controller_hands.size():
				_controller_hands[side].set_pose(&"default",
					_origin.global_transform.affine_inverse() * pose, Vector3(), Vector3(),
					XRPose.XR_TRACKING_CONFIDENCE_HIGH)
			for a in ["trigger", "grip"]:
				t.set_input(a, float(inputs.get(a, 0.0)))
			for a in ["trigger_touch", "thumb_touch"]:
				t.set_input(a, bool(inputs.get(a, false)))
			t.set_input(&"grip_click", float(inputs.get("grip", 0.0)) > 0.5)
		await get_tree().physics_frame


## La mano derecha desde el lado del pulgar y desde arriba (y las dos con DOS_MANOS).
func _photos(state: String) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var center := Vector3(0.12, 1.05, -0.43)
	Bench.look_from(_camera, center + Vector3(-0.3, 0.05, 0.0), center)
	await Bench.capture(get_tree(), _folder, state + "_side")
	Bench.look_from(_camera, center + Vector3(0.02, 0.32, 0.12), center)
	await Bench.capture(get_tree(), _folder, state + "_back")
	if OS.has_environment("DOS_MANOS"):
		Bench.look_from(_camera, Vector3(0.0, 1.45, -0.25), Vector3(0.0, 1.05, -0.43))
		await Bench.capture(get_tree(), _folder, state + "_both")
