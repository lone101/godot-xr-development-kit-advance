#-------------------------------------------------------------------------------
# gxdk_test_bench.gd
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

extends RefCounted

## Utilidades del banco de pruebas sin casco del kit (KIT-05).
##
## Las pruebas viven en [code]tests/[/code] (con [code].gdignore[/code], fuera del addon) y se
## ejecutan en un proyecto anfitrión donde el kit está en
## [code]res://addons/godot-xr-development-kit/[/code] y las pruebas en [code]res://tests/[/code]
## ([code]comprobar.py --pruebas[/code]). Cada prueba imprime [code]OK[/code] o
## [code]FALLO <motivo>[/code] y sale con código 0 o 1.[br]
## Sin casco no hay tracking: los mandos se simulan con [XRControllerTracker] falsos y la cámara
## del jugador se coloca a mano. [method desktop_camera] es la versión mínima del
## [code]ModoSinCasco[/code] del juego: una cámara de escritorio para las capturas.


const AVATAR_SCENE := \
	"res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"
const BODY_MODEL := "res://tests/models/gxdk_test_mannequin_body.glb"
const MODE_NAMES := ["GXDK_HANDS", "IK_ARMS", "FULL_BODY"]


## Argumentos de la prueba (lo que va tras [code]--[/code] en la línea de órdenes).
static func args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


## Argumento [param i] como entero, o [param default] si no está.
static func arg_int(i: int, default: int) -> int:
	var a := args()
	return int(a[i]) if a.size() > i and a[i] != "" else default


## Argumento [param i] como texto, o [param default] si no está.
static func arg_str(i: int, default: String) -> String:
	var a := args()
	return a[i] if a.size() > i and a[i] != "" else default


## True si hay ventana (se pueden hacer capturas).
static func can_capture() -> bool:
	return DisplayServer.get_name() != "headless"


## Jugador de [code]body/gxdk_avatar_character_body_3d.tscn[/code] con el maniquí de ejemplo, en
## el modo [param mode] (0 manos de GXDK, 1 brazos con IK, 2 cuerpo completo). Sin añadir al árbol.
static func make_player(mode: int) -> Node3D:
	var player := (load(AVATAR_SCENE) as PackedScene).instantiate() as Node3D
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar")
	avatar.set("arms_scene", load(ARMS_MODEL))
	avatar.set("body_scene", load(BODY_MODEL))
	avatar.set("mode", mode)
	return player


## Tracker falso del mando [param side] (0 izquierdo, 1 derecho), registrado en el [XRServer].
static func add_controller_tracker(side: int) -> XRControllerTracker:
	var t := XRControllerTracker.new()
	t.name = &"left_hand" if side == 0 else &"right_hand"
	t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
		else XRPositionalTracker.TRACKER_HAND_RIGHT
	XRServer.add_tracker(t)
	return t


## Pone el mando en [param pose] (en el mundo; se pasa al espacio de [param origin]).
static func set_grip_pose(tracker: XRControllerTracker, origin: Node3D, pose: Transform3D) -> void:
	tracker.set_pose(&"grip", origin.global_transform.affine_inverse() * pose, Vector3(),
		Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## Caja estática (con malla si [param color] no es transparente).
static func add_box(parent: Node, pos: Vector3, size: Vector3,
		color := Color.TRANSPARENT) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	if color.a > 0.0:
		body.add_child(box_mesh(size, color))
	body.position = pos
	parent.add_child(body)
	return body


## Malla de caja de color liso.
static func box_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	return mi


## Luz y fondo neutros para las capturas.
static func add_environment(parent: Node) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	light.shadow_enabled = true
	parent.add_child(light)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.55, 0.6, 0.65)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	parent.add_child(we)


## Cámara de escritorio (lo mínimo del [code]ModoSinCasco[/code] del juego): sin sesión XR la
## [XRCamera3D] no llega a ser la actual y la ventana sale en negro. Esta cámara se hace actual y
## se coloca con [method look_from].
static func desktop_camera(parent: Node) -> Camera3D:
	var cam := Camera3D.new()
	cam.name = "DesktopCamera"
	cam.near = 0.01
	parent.add_child(cam)
	cam.current = true
	return cam


## Coloca [param cam] en [param from] mirando a [param to].
static func look_from(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.current = true
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD
	cam.look_at_from_position(from, to, up)


## Guarda una captura de la ventana en [param folder]/[param file_name].png (si hay ventana).
static func capture(tree: SceneTree, folder: String, file_name: String) -> void:
	if folder == "" or not can_capture():
		return
	DirAccess.make_dir_recursive_absolute(folder)
	for i in 4:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var img := tree.root.get_viewport().get_texture().get_image()
	img.save_png(folder.path_join(file_name + ".png"))


## Palma de la mano física [param hand] en el mundo.
static func palm(hand: Node3D) -> Transform3D:
	return hand.global_transform * (hand.call("get_palm_frame") as Transform3D)


## Posición en el mundo de los huesos [param bones] de [param skel] tal como quedan tras los
## modificadores (índice -> [Vector3]). Fuera del paso de los modificadores el esqueleto da la
## pose sin IK, así que se leen al emitir [signal Skeleton3D.skeleton_updated].
static func read_bones(tree: SceneTree, skel: Skeleton3D, bones: Array) -> Dictionary:
	var out := {}
	var read := func() -> void:
		if out.is_empty():
			for b: int in bones:
				out[b] = skel.global_transform * skel.get_bone_global_pose(b).origin
	skel.skeleton_updated.connect(read)
	await tree.process_frame
	await tree.process_frame
	skel.skeleton_updated.disconnect(read)
	return out


## Imprime el resultado y sale: [code]OK <name>[/code] sin fallos, si no
## [code]FALLO <name>: ...[/code].
static func finish(tree: SceneTree, test_name: String, failures: Array[String]) -> void:
	if failures.is_empty():
		print("OK %s" % test_name)
		tree.quit(0)
	else:
		print("FALLO %s: %s" % [test_name, "; ".join(failures)])
		tree.quit(1)
