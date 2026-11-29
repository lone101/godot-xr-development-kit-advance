#-------------------------------------------------------------------------------
# gxdk_physics_monitor.gd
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

class_name GXDKPhysicsMonitor
extends Node

## Cuenta los [RigidBody3D] despiertos de la escena, para vigilarlo en el casco (KIT-09).
##
## Con Jolt, [code]PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)[/code] siempre devuelve
## 0, así que este nodo recorre la escena cada [member update_interval] segundos y cuenta los
## cuerpos por estado. Los números salen en el depurador de Godot, pestaña [i]Monitores[/i], grupo
## [code]GXDK[/code] (también con el juego en el Quest y el depurador remoto), con la señal
## [signal counts_changed] y, si [member print_to_console] está activo, en la consola.[br]
## Se añade a la escena o como autoload. Para contar a mano está [method count_bodies].[br]
## También dice si el proyecto usa Jolt ([method is_jolt]); el plugin lo usa para avisar en el
## editor.

## Se emite cuando cambia algún número: [param counts] es lo de [method count_bodies].
signal counts_changed(counts: Dictionary)

## Ajuste del motor de física 3D y valor que activa Jolt.
const PHYSICS_ENGINE_SETTING := "physics/3d/physics_engine"
const JOLT := "Jolt Physics"
## Grupo de los monitores en el depurador.
const MONITOR_PREFIX := "GXDK/"

## Contar o no. Apagado, no recorre la escena ni actualiza los monitores.
@export var enabled: bool = true

## Segundos entre recuentos. Recorrer la escena cuesta, así que no conviene hacerlo en cada frame.
@export_range(0.1, 10.0, 0.1, "suffix:s") var update_interval: float = 0.5

## Nodo desde el que se cuenta. Vacío: la raíz del árbol (toda la escena, autoloads incluidos).
@export var root_path: NodePath

## Imprimir los números en la consola cada vez que cambian.
@export var print_to_console: bool = false

## Último recuento (ver [method count_bodies]).
var counts: Dictionary = _empty_counts()

var _elapsed: float = 0.0


## [code]true[/code] si el proyecto pide Jolt. Con [code]DEFAULT[/code], Godot 4.7 usa Godot
## Physics, donde un cuerpo despierto cuesta el triple y las pilas no llegan a dormirse (KIT-09).
static func is_jolt() -> bool:
	return str(ProjectSettings.get_setting(PHYSICS_ENGINE_SETTING, "DEFAULT")) == JOLT


## Texto del aviso cuando el proyecto no usa Jolt, o vacío si lo usa.
static func get_engine_warning() -> String:
	if is_jolt():
		return ""
	return ("GXDK: the 3D physics engine is \"%s\", not Jolt. GXDK is tuned for Jolt: set "
		+ "Project Settings > Physics > 3D > Physics Engine to \"Jolt Physics\".") \
		% ProjectSettings.get_setting(PHYSICS_ENGINE_SETTING, "DEFAULT")


## Cuenta los [RigidBody3D] que cuelgan de [param root] (incluido) y devuelve un diccionario con
## [code]total[/code], [code]awake[/code] (ni dormidos ni congelados), [code]sleeping[/code],
## [code]frozen[/code] y [code]cannot_sleep[/code] (con [member RigidBody3D.can_sleep] apagado y
## sin congelar). Los [PhysicalBone3D] no cuentan.
static func count_bodies(root: Node) -> Dictionary:
	var result := _empty_counts()
	if not root:
		return result
	var bodies: Array[Node] = root.find_children("*", "RigidBody3D", true, false)
	if root is RigidBody3D:
		bodies.append(root)
	for node in bodies:
		var body := node as RigidBody3D
		if not body.is_inside_tree():
			continue
		result.total += 1
		if body.freeze:
			result.frozen += 1
		elif body.sleeping:
			result.sleeping += 1
		else:
			result.awake += 1
			if not body.can_sleep:
				result.cannot_sleep += 1
	return result


func _enter_tree() -> void:
	for key: String in counts:
		var id: String = MONITOR_PREFIX + "rigid_bodies_" + key
		if not Performance.has_custom_monitor(id):
			Performance.add_custom_monitor(id, _get_count.bind(key))


func _exit_tree() -> void:
	for key: String in counts:
		var id: String = MONITOR_PREFIX + "rigid_bodies_" + key
		if Performance.has_custom_monitor(id):
			Performance.remove_custom_monitor(id)


func _ready() -> void:
	if not Engine.is_editor_hint() and not is_jolt():
		push_warning(get_engine_warning())
	update_counts()


func _process(delta: float) -> void:
	if not enabled or Engine.is_editor_hint():
		return
	_elapsed += delta
	if _elapsed >= update_interval:
		_elapsed = 0.0
		update_counts()


## Cuenta ahora (sin esperar a [member update_interval]) y devuelve el recuento.
func update_counts() -> Dictionary:
	var root: Node = get_node_or_null(root_path) if not root_path.is_empty() else get_tree().root
	var new_counts := count_bodies(root)
	if new_counts != counts:
		counts = new_counts
		counts_changed.emit(counts)
		if print_to_console:
			print("GXDK physics: %d rigid bodies, %d awake (%d can't sleep), %d sleeping, %d frozen"
				% [counts.total, counts.awake, counts.cannot_sleep, counts.sleeping, counts.frozen])
	return counts


func _get_count(key: String) -> int:
	return counts.get(key, 0)


static func _empty_counts() -> Dictionary:
	return {"total": 0, "awake": 0, "sleeping": 0, "frozen": 0, "cannot_sleep": 0}
