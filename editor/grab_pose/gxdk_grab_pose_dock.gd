#-------------------------------------------------------------------------------
# gxdk_grab_pose_dock.gd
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

@tool
extends VBoxContainer

## Panel «GXDK Agarre» del editor: decide cómo coge la mano un objeto.
##
## Trabaja sobre los [GXDKGrabPoint] hijos de un objeto agarrable ([PhysicsBody3D], también
## [GXDKHandle]) en la escena donde está: se marca con un clic el punto de la superficie donde se
## apoya la palma, [GXDKFingerPoseSolver] coloca la mano por la normal y cierra los dedos hasta
## tocar, y luego se afina la mano (gizmo de Godot o botones) y cada dedo (deslizadores). Todo se
## guarda en el [GXDKGrabPoint] (su transform y sus [member GXDKGrabPoint.finger_poses]) al guardar
## la escena, con deshacer y rehacer.[br]
## Lo crea y lo registra [code]plugin.gd[/code] (parche P9), que le pasa [method handles] y
## [method forward_3d_gui_input]. No tiene [code]class_name[/code]: solo existe en el editor.


#region Constants
const HAND_NAMES: Array[String] = ["Izquierda", "Derecha", "Las dos (pose de la izquierda)"]
const FINGER_LABELS: Array[String] = ["Pulgar", "Índice", "Corazón", "Anular", "Meñique"]
## Nombre de cada deslizador de un dedo: separación y las tres articulaciones.
const SLIDER_LABELS: Array = [
	["Separación (flexión)", "Hacia los dedos", "Base", "Punta"],
	["Separación", "Base", "Medio", "Punta"],
]
## Límites (grados) de los deslizadores, los mismos que los de [GXDKFingerPoses].
const SLIDER_RANGES: Array = [
	[Vector2(-20, 20), Vector2(-10, 90), Vector2(0, 90), Vector2(0, 90)],
	[Vector2(-20, 20), Vector2(-10, 90), Vector2(0, 90), Vector2(0, 90)],
]
## Cada cuánto (s) se mira si la mano se ha movido para actualizar los contactos.
const REFRESH_TIME := 0.25
#endregion


#region Private variables
var _plugin: EditorPlugin
var _body: CollisionObject3D
var _point: GXDKGrabPoint
var _picking := false
var _refresh_timer := 0.0
var _last_state := ""

var _title: Label
var _points: OptionButton
var _hand: OptionButton
var _pick_button: Button
var _solve_button: Button
var _show_hand: CheckBox
var _palm_gap: EditorSpinSlider
var _finger_gap: EditorSpinSlider
var _report: RichTextLabel
var _content: Control
# Por dedo: [CheckBox, separación, base, medio, punta].
var _finger_controls: Array = []
#endregion


#region Public functions
## Monta el panel en el editor: lo añade como dock y escucha la selección.
func setup(plugin: EditorPlugin) -> void:
	_plugin = plugin
	name = "GXDK Agarre"
	_build()
	plugin.add_control_to_dock(EditorPlugin.DOCK_SLOT_RIGHT_UL, self)
	EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)
	plugin.get_undo_redo().version_changed.connect(_sync)
	_on_selection_changed()


## Quita el panel del editor y lo libera.
func cleanup() -> void:
	var selection := EditorInterface.get_selection()
	if selection.selection_changed.is_connected(_on_selection_changed):
		selection.selection_changed.disconnect(_on_selection_changed)
	if _plugin:
		var undo := _plugin.get_undo_redo()
		if undo.version_changed.is_connected(_sync):
			undo.version_changed.disconnect(_sync)
		_plugin.remove_control_from_docks(self)
	queue_free()


## Para [method EditorPlugin._handles]: puntos de agarre y cuerpos.
func handles(object: Object) -> bool:
	return object is GXDKGrabPoint or object is CollisionObject3D


## Para [method EditorPlugin._forward_3d_gui_input]: con «Marcar punto» activo, el clic izquierdo
## en el visor coloca la mano donde toca el objeto y Escape lo cancela.
func forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _picking:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_set_picking(false)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pick_at(camera, event.position)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	return EditorPlugin.AFTER_GUI_INPUT_PASS


## Objeto y punto de agarre con los que trabaja el panel.
func edit(body: CollisionObject3D, point: GXDKGrabPoint) -> void:
	_body = body
	_point = point
	_sync()


## Marca el punto de la superficie bajo [param screen_position] del visor de [param camera]:
## coloca la mano y cierra los dedos (crea un punto de agarre si no hay). Devuelve
## [code]true[/code] si el rayo tocó el objeto.
func pick_at(camera: Camera3D, screen_position: Vector2) -> bool:
	_set_picking(false)
	if not _is_valid_body():
		return false
	var from := camera.project_ray_origin(screen_position)
	var to := from + camera.project_ray_normal(screen_position) * maxf(camera.far, 10.0)
	var surface := GXDKGrabSurface.from_body(_body)
	var hit := surface.intersect_ray(from, to)
	if hit.is_empty():
		_set_status("El clic no toca las formas de colisión de %s." % _body.name, true)
		return false
	var reference := _point.global_basis if _point else camera.global_basis
	place_hand(hit["position"], hit["normal"], reference)
	return true


## Coloca la mano en [param point] (global) contra [param normal] y cierra los dedos, como un clic
## con «Marcar punto». [param reference] decide el giro (el pulgar, hacia su Y).
func place_hand(point: Vector3, normal: Vector3, reference: Basis) -> void:
	if not _is_valid_body():
		return
	var surface := GXDKGrabSurface.from_body(_body)
	var target := _point
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: colocar la mano", UndoRedo.MERGE_DISABLE, _body)
	if not target:
		target = _new_point(undo, _hand.selected if _hand.selected < 2 else 0)
	var solver := _make_solver(_hand_of(target))
	var xform := solver.place_on_surface(surface, point, normal, reference)
	var poses := solver.solve(surface, xform, target.finger_poses)
	_do_transform(undo, target, xform)
	_do_poses(undo, target, poses)
	undo.add_do_property(target, "show_hand", true)
	undo.add_undo_property(target, "show_hand", target.show_hand)
	undo.commit_action()
	_point = target
	_select(target)
	_show_report(solver.get_report())


## Recalcula los dedos con la mano donde está.
func solve_fingers() -> void:
	if not _point or not _is_valid_body():
		return
	var solver := _make_solver(_hand_of(_point))
	var poses := solver.solve(GXDKGrabSurface.from_body(_body), _point.global_transform,
		_point.finger_poses)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: calcular dedos", UndoRedo.MERGE_DISABLE, _point)
	_do_poses(undo, _point, poses)
	undo.commit_action()
	_show_report(solver.get_report())


## Crea, para la otra mano, el punto de agarre en espejo (plano X = 0 del objeto), con las mismas
## poses.
func mirror_point() -> void:
	if not _point or not _is_valid_body() or _point.get_parent() != _body:
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: punto de agarre en espejo", UndoRedo.MERGE_DISABLE, _body)
	var other := _new_point(undo, 1 - _hand_of(_point))
	undo.add_do_property(other, "transform",
		GXDKFingerPoseSolver.mirror_transform(_point.transform))
	undo.add_do_property(other, "finger_poses",
		_point.finger_poses.duplicate() if _point.finger_poses else null)
	undo.add_do_property(other, "show_hand", true)
	undo.commit_action()
	_point = other
	_select(other)


## Cambia la mano del punto de agarre; la palma se queda donde estaba, mirando igual, y los dedos
## se recalculan. [param hand]: 0 izquierda, 1 derecha, 2 las dos.
func set_hand(hand: int) -> void:
	if not _point:
		return
	var before := _hand_of(_point)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: mano del punto de agarre", UndoRedo.MERGE_DISABLE, _point)
	undo.add_do_property(_point, "left_hand", hand != 1)
	undo.add_do_property(_point, "right_hand", hand != 0)
	undo.add_undo_property(_point, "left_hand", _point.left_hand)
	undo.add_undo_property(_point, "right_hand", _point.right_hand)
	var after := 0 if hand != 1 else 1
	if after != before and _is_valid_body():
		# Media vuelta sobre los nudillos: la palma de la otra mano mira hacia el mismo lado.
		var old_solver := _make_solver(before)
		var solver := _make_solver(after)
		var g := _point.global_transform
		var palm := g * old_solver.get_palm_point()
		var b := g.basis * Basis(Vector3.UP, PI)
		var xform := Transform3D(b, palm - b * solver.get_palm_point())
		_do_transform(undo, _point, xform)
		_do_poses(undo, _point, solver.solve(GXDKGrabSurface.from_body(_body), xform,
			_point.finger_poses))
	undo.commit_action()


## Gira la mano [param degrees] grados sobre la normal de la palma, alrededor de su centro.
func rotate_hand(degrees: float) -> void:
	if not _point:
		return
	var solver := _make_solver(_hand_of(_point))
	var g := _point.global_transform
	var pivot := g * solver.get_palm_point()
	var axis := (g.basis * solver.get_palm_normal()).normalized()
	var r := Transform3D(Basis(axis, deg_to_rad(degrees)), Vector3.ZERO)
	var xform := Transform3D(r.basis * g.basis, pivot + r.basis * (g.origin - pivot))
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: girar la mano", UndoRedo.MERGE_ENDS, _point)
	_do_transform(undo, _point, xform)
	undo.commit_action()


## Acerca (negativo) o aleja la palma [param meters] por su normal.
func move_hand(meters: float) -> void:
	if not _point:
		return
	var solver := _make_solver(_hand_of(_point))
	var g := _point.global_transform
	var xform := Transform3D(g.basis, g.origin - g.basis * solver.get_palm_normal() * meters)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: mover la mano", UndoRedo.MERGE_ENDS, _point)
	_do_transform(undo, _point, xform)
	undo.commit_action()


## Pone un valor (radianes, o bool para [code]*_enabled[/code]) en las poses del punto de agarre;
## si las poses son un fichero compartido, antes las copia en la escena.
func set_pose_value(property: String, value: Variant) -> void:
	if not _point:
		return
	var undo := _plugin.get_undo_redo()
	var poses := _point.finger_poses
	if not poses or not poses.resource_path.is_empty() and not "::" in poses.resource_path:
		poses = poses.duplicate() if poses else GXDKFingerPoses.new()
		undo.create_action("GXDK: poses propias del punto de agarre", UndoRedo.MERGE_DISABLE,
			_point)
		_do_poses(undo, _point, poses)
		undo.commit_action()
	undo.create_action("GXDK: ajustar %s" % property, UndoRedo.MERGE_ENDS, poses)
	undo.add_do_property(poses, property, value)
	undo.add_undo_property(poses, property, poses.get(property))
	undo.commit_action()


## Punto de agarre con el que trabaja el panel.
func get_point() -> GXDKGrabPoint:
	return _point


## Texto del informe de contactos (sin formato).
func get_report_text() -> String:
	return _report.get_parsed_text() if _report else ""
#endregion


#region Private functions
func _process(delta: float) -> void:
	if not is_visible_in_tree() or not _point or not is_instance_valid(_point):
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_TIME
	var state := "%s %s" % [_point.global_transform, _poses_state(_point.finger_poses)]
	if state != _last_state:
		_last_state = state
		_sync_fingers()
		_show_distances()


func _build() -> void:
	custom_minimum_size = Vector2(260, 0)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_title)
	_content = VBoxContainer.new()
	box.add_child(_content)

	var row := _row(_content, "Punto")
	_points = OptionButton.new()
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_points.item_selected.connect(_on_point_selected)
	row.add_child(_points)
	_button(row, "Nuevo", "Añade un GXDKGrabPoint al objeto", _on_new_point)

	row = _row(_content, "Mano")
	_hand = OptionButton.new()
	for h in HAND_NAMES:
		_hand.add_item(h)
	_hand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand.item_selected.connect(set_hand)
	row.add_child(_hand)
	_button(row, "Espejar", "Crea el punto de la otra mano, en espejo en el plano X = 0 del objeto",
		mirror_point)

	row = HBoxContainer.new()
	_content.add_child(row)
	_pick_button = _button(row, "Marcar punto",
		"Haz clic en la superficie del objeto en el visor 3D (Escape cancela)", _on_pick_toggled)
	_pick_button.toggle_mode = true
	_solve_button = _button(row, "Calcular dedos", "Cierra los dedos hasta tocar el objeto",
		solve_fingers)
	_show_hand = CheckBox.new()
	_show_hand.text = "Ver mano"
	_show_hand.toggled.connect(_on_show_hand)
	row.add_child(_show_hand)

	_section(_content, "Calculador")
	_palm_gap = _slider(_content, "Hueco de la palma", 0, 20, 4, " mm")
	_finger_gap = _slider(_content, "Hueco de los dedos", -5, 10, 1, " mm")

	_section(_content, "Mano (también con el gizmo: W mover, E girar)")
	row = HBoxContainer.new()
	_content.add_child(row)
	_button(row, "↺ 15°", "Gira la mano sobre la normal de la palma", rotate_hand.bind(15.0))
	_button(row, "↻ 15°", "Gira la mano sobre la normal de la palma", rotate_hand.bind(-15.0))
	_button(row, "Acercar", "Acerca la palma 1 mm", move_hand.bind(-0.001))
	_button(row, "Alejar", "Aleja la palma 1 mm", move_hand.bind(0.001))

	_section(_content, "Dedos (grados)")
	for f in 5:
		_build_finger(f)

	_section(_content, "Contactos")
	_report = RichTextLabel.new()
	_report.bbcode_enabled = true
	_report.fit_content = true
	_report.scroll_active = false
	_report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(_report)


func _build_finger(f: int) -> void:
	var check := CheckBox.new()
	check.text = FINGER_LABELS[f]
	check.toggled.connect(func(on: bool) -> void:
		set_pose_value(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f], on))
	_content.add_child(check)
	var controls := [check]
	var row := 0 if f == 0 else 1
	var props := [GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]]
	props.append_array(GXDKFingerPoseSolver.CURL_PROPERTIES[f])
	for i in 4:
		var range_deg: Vector2 = SLIDER_RANGES[row][i]
		var s := _slider(_content, SLIDER_LABELS[row][i], range_deg.x, range_deg.y, 0, "°")
		var prop: String = props[i]
		s.value_changed.connect(func(v: float) -> void: set_pose_value(prop, deg_to_rad(v)))
		controls.append(s)
	_finger_controls.append(controls)


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 48
	row.add_child(l)
	return row


func _section(parent: Control, text: String) -> void:
	parent.add_child(HSeparator.new())
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", get_theme_color("accent_color", "Editor"))
	parent.add_child(l)


func _button(parent: Control, text: String, tooltip: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _slider(parent: Control, text: String, min_value: float, max_value: float, value: float,
		suffix: String) -> EditorSpinSlider:
	var s := EditorSpinSlider.new()
	s.label = text
	s.min_value = min_value
	s.max_value = max_value
	s.step = 0.1 if suffix == "°" else 0.5
	s.suffix = suffix
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s


func _on_selection_changed() -> void:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var node: Node = nodes[0] if nodes.size() == 1 else null
	if node is GXDKGrabPoint:
		var parent := node.get_parent()
		edit(parent as CollisionObject3D if parent is CollisionObject3D else null, node)
	elif node is CollisionObject3D:
		var keep := _point if _point and is_instance_valid(_point) \
			and _point.get_parent() == node else null
		var points := _grab_points(node)
		edit(node, keep if keep else (points[0] if not points.is_empty() else null))
	else:
		edit(null, null)


func _on_point_selected(index: int) -> void:
	var points := _grab_points(_body)
	if index >= 0 and index < points.size():
		_point = points[index]
		_select(_point)


func _on_new_point() -> void:
	if not _is_valid_body():
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: nuevo punto de agarre", UndoRedo.MERGE_DISABLE, _body)
	var p := _new_point(undo, _hand.selected if _point else 0)
	undo.add_do_property(p, "show_hand", true)
	undo.commit_action()
	_point = p
	_select(p)
	_set_status("Punto nuevo: pulsa «Marcar punto» y haz clic en el objeto.", false)


func _on_pick_toggled() -> void:
	_set_picking(_pick_button.button_pressed)


func _on_show_hand(on: bool) -> void:
	if not _point or _point.show_hand == on:
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: ver la mano", UndoRedo.MERGE_DISABLE, _point)
	undo.add_do_property(_point, "show_hand", on)
	undo.add_undo_property(_point, "show_hand", _point.show_hand)
	undo.commit_action()


func _set_picking(on: bool) -> void:
	_picking = on and _is_valid_body()
	if _pick_button:
		_pick_button.set_pressed_no_signal(_picking)
	if _picking:
		_set_status("Haz clic en el objeto, en el visor 3D (Escape cancela).", false)


func _sync() -> void:
	if not _title:
		return
	if _point and not is_instance_valid(_point):
		_point = null
	if _body and not is_instance_valid(_body):
		_body = null
		_point = null
	_content.visible = _body != null
	if not _body:
		_title.text = "Selecciona un objeto agarrable (un PhysicsBody3D, como un RigidBody3D o " \
			+ "un GXDKHandle) o uno de sus GXDKGrabPoint."
		_set_picking(false)
		return
	_title.text = "%s (%s)" % [_body.name, _body.get_class()]
	if _point is GXDKShapeGrabPoint:
		_title.text += "\nOjo: con el avatar, un GXDKShapeGrabPoint coloca la mano él solo."
	_points.clear()
	var points := _grab_points(_body)
	for p in points:
		_points.add_item("%s (%s)" % [p.name, _hand_text(p)])
	_points.selected = points.find(_point)
	var has_point := _point != null
	_hand.disabled = not has_point
	_solve_button.disabled = not has_point
	_show_hand.disabled = not has_point
	if has_point:
		_hand.selected = 2 if _point.left_hand and _point.right_hand else (0 if _point.left_hand \
			else 1)
		_show_hand.set_pressed_no_signal(_point.show_hand)
	_sync_fingers()
	_last_state = ""


func _sync_fingers() -> void:
	var poses := _point.finger_poses if _point else null
	for f in _finger_controls.size():
		var controls: Array = _finger_controls[f]
		var enabled: bool = poses.get(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f]) if poses \
			else false
		(controls[0] as CheckBox).set_pressed_no_signal(enabled)
		var props := [GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]]
		props.append_array(GXDKFingerPoseSolver.CURL_PROPERTIES[f])
		for i in 4:
			var s: EditorSpinSlider = controls[i + 1]
			s.read_only = not enabled
			if poses:
				s.set_value_no_signal(rad_to_deg(poses.get(props[i])))


func _show_report(report: Array[Dictionary]) -> void:
	_last_state = ""
	var lines := PackedStringArray()
	for f in report.size():
		var r := report[f]
		var touching: Array = r["touching"]
		var where := PackedStringArray()
		for j in 3:
			if touching[j]:
				where.append(["base", "medio", "punta"][j])
		var text := "toca (%s)" % ", ".join(where) if not where.is_empty() else "no llega"
		if r["penetrating"]:
			text = "[color=red]atraviesa el objeto ya abierto[/color]"
		lines.append("%s: %s" % [FINGER_LABELS[f], text])
	_set_status("Calculado. " + " · ".join(lines), false)


func _show_distances() -> void:
	if not _point or not _is_valid_body():
		return
	var solver := _make_solver(_hand_of(_point))
	var d := solver.get_distances(GXDKGrabSurface.from_body(_body), _point.global_transform,
		_point.finger_poses)
	var parts := PackedStringArray()
	for i in d.size():
		var label: String = FINGER_LABELS[i] if i < 5 else "Palma"
		var mm := d[i] * 1000.0
		var text := "%s %.1f mm" % [label, mm]
		if d[i] >= GXDKGrabSurface.FAR:
			text = "%s lejos" % label
		elif mm < -0.5:
			text = "[color=red]%s %.1f mm[/color]" % [label, mm]
		parts.append(text)
	_report.text = "Hueco con el objeto (negativo = lo atraviesa):\n" + " · ".join(parts)


func _set_status(text: String, error: bool) -> void:
	if not _report:
		return
	_report.text = "[color=red]%s[/color]" % text if error else text
	if error:
		push_warning("GXDK Agarre: " + text)


func _is_valid_body() -> bool:
	return _body != null and is_instance_valid(_body) and _body.is_inside_tree()


func _make_solver(hand: int) -> GXDKFingerPoseSolver:
	var s := GXDKFingerPoseSolver.create(hand)
	s.palm_clearance = _palm_gap.value / 1000.0
	s.contact_margin = _finger_gap.value / 1000.0
	return s


func _new_point(undo: EditorUndoRedoManager, hand: int) -> GXDKGrabPoint:
	var p := GXDKGrabPoint.new()
	var n := 1
	while _body.has_node("GrabPoint%d" % n):
		n += 1
	p.name = "GrabPoint%d" % n
	p.left_hand = hand != 1
	p.right_hand = hand != 0
	var root := EditorInterface.get_edited_scene_root()
	undo.add_do_method(_body, "add_child", p, true)
	undo.add_do_property(p, "owner", root)
	undo.add_do_reference(p)
	undo.add_undo_method(_body, "remove_child", p)
	return p


func _do_transform(undo: EditorUndoRedoManager, point: GXDKGrabPoint,
		global_xform: Transform3D) -> void:
	var parent := (point.get_parent() if point.is_inside_tree() else _body) as Node3D
	undo.add_do_property(point, "transform",
		parent.global_transform.affine_inverse() * global_xform)
	undo.add_undo_property(point, "transform", point.transform)


func _do_poses(undo: EditorUndoRedoManager, point: GXDKGrabPoint,
		poses: GXDKFingerPoses) -> void:
	undo.add_do_property(point, "finger_poses", poses)
	undo.add_undo_property(point, "finger_poses", point.finger_poses)


func _select(node: Node) -> void:
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(node)
	edit(_body, node as GXDKGrabPoint)


static func _grab_points(body: Node) -> Array[GXDKGrabPoint]:
	var out: Array[GXDKGrabPoint] = []
	if body:
		for c in body.get_children():
			if c is GXDKGrabPoint:
				out.append(c)
	return out


static func _hand_of(point: GXDKGrabPoint) -> int:
	return 0 if point.left_hand else 1


static func _hand_text(point: GXDKGrabPoint) -> String:
	if point.left_hand and point.right_hand:
		return "las dos"
	return "izquierda" if point.left_hand else ("derecha" if point.right_hand else "ninguna")


static func _poses_state(poses: GXDKFingerPoses) -> String:
	if not poses:
		return ""
	var values := []
	for f in 5:
		values.append(poses.get(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f]))
		values.append(poses.get(GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]))
		for p: String in GXDKFingerPoseSolver.CURL_PROPERTIES[f]:
			values.append(poses.get(p))
	return str(values)
#endregion
