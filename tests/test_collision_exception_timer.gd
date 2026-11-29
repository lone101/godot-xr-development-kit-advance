#-------------------------------------------------------------------------------
# test_collision_exception_timer.gd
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

## Prueba sin casco del temporizador de excepciones de colisión de [GXDK] (issue #4 del fork):
## tres pares de cuerpos separados, con la excepción ya soltada y sin retraso pendiente. Un solo
## tic del temporizador tiene que quitar las tres. Antes, al borrar un par mientras recorría el
## mismo array, se saltaba el siguiente hasta el próximo tic.
## Uso: [code]res://tests/test_collision_exception_timer.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var pairs: Array = []
	for i in 3:
		var a := _make_body(Vector3(i * 4.0, 0.0, 0.0))
		var b := _make_body(Vector3(i * 4.0, 0.0, 2.0))
		pairs.append([a, b])
	for _i in 3:
		await get_tree().physics_frame

	for p in pairs:
		GXDK.add_collision_exception(p[0], p[1])
		GXDK.remove_collision_exception(p[0], p[1])
		# Sin el segundo de espera: el próximo tic ya puede quitarla.
		GXDK._find_collision_exception_pair(p[0], p[1], false).delay = 0.0

	GXDK._on_collision_check_timer()

	var left := 0
	for p in pairs:
		if GXDK._find_collision_exception_pair(p[0], p[1], false) != null:
			left += 1
		if not (p[0] as PhysicsBody3D).get_collision_exceptions().is_empty():
			_failures.append("%s sigue con su excepción de colisión" % (p[0] as Node).name)
	if left > 0:
		_failures.append("tras un tic quedan %d de 3 pares" % left)

	Bench.finish(get_tree(), "collision_exception_timer", _failures)


func _make_body(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = at
	return body
