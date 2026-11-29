# Herramienta de agarre («GXDK Grab Pose») y calculador de dedos

> **Cuándo leer:** quieres decidir en el editor cómo coge la mano un objeto (dónde se apoya la
> palma y cómo quedan los dedos), o calcular desde código una pose de dedos que toque un objeto.
> **Fuentes:** `editor/grab_pose/gxdk_grab_pose_dock.gd`, `plugin.gd` (parche P9),
> `hands/poses/gxdk_finger_pose_solver.gd`, `hands/poses/gxdk_grab_surface.gd`; KIT-17, P8.
> Comprobado contra el código el 2026-11-29.

## Qué es

Un panel del editor, **«GXDK Grab Pose»**, que se abre como pestaña junto al Inspector. Trabaja en la
escena donde está el objeto, sobre sus nodos `GXDKGrabPoint`:

1. marcas con un clic el punto de la superficie donde se apoya la palma;
2. el **calculador** coloca la mano alineada con la normal y cierra cada dedo, falange a falange,
   hasta que toca el objeto;
3. afinas la mano (gizmo de Godot o botones) y cada dedo (deslizadores);
4. guardas la escena: todo queda en el `GXDKGrabPoint`, en su transform y en sus `finger_poses`.

En el juego no hace falta la herramienta. `GXDKPickup` lleva la mano al `GXDKGrabPoint` y pasa sus
`finger_poses` al override de destino de la mano (parche P8), así que la mano de GXDK toma esa
pose. Para volver a editarla, selecciona el objeto o el punto.

![El panel «GXDK Grab Pose» con un punto de la mano izquierda recién calculado](imagenes/agarre-panel.png)

## Paso a paso

1. **Abre la escena del objeto.** Puede ser cualquier `PhysicsBody3D` con formas de colisión: un
   `RigidBody3D`, un `StaticBody3D` o un `GXDKHandle`. Un `GXDKGrabPoint` hijo manda sobre el agarre
   de un asa (KIT-10).
2. **Selecciona el objeto** (o uno de sus `GXDKGrabPoint`) y abre la pestaña **GXDK Grab Pose**.
   Si el objeto tiene varios puntos, elígelo en la lista **Point**. Con **New** añades otro.
3. **Elige la mano** en **Hand**: *Left* o *Right*. *Both* deja el punto para las dos manos,
   pero la pose es de la izquierda (GXDK usa el mismo transform para ambas). Si cambias de mano,
   la palma de la otra mano se queda en el mismo sitio, mirando igual, y los dedos se recalculan.
4. **Coloca el objeto en la vista.** Gira la vista o mueve y gira el objeto con los gizmos de Godot
   (W, E). La mano va con el objeto porque el punto es hijo suyo.
5. **Pulsa «Pick point» y haz clic en el objeto**, en el visor 3D. Escape cancela. El clic lanza
   un rayo contra las **formas de colisión** del objeto, no contra la malla que se ve. Si no hay
   punto, se crea `GrabPoint1`. Después:
   - la palma se apoya en el punto, a **Palm gap** (4 mm), mirando contra la normal;
   - los nudillos van a lo largo de lo más largo del objeto en ese plano, para que los dedos
     rodeen lo estrecho. Si no hay un lado claramente más largo, se conserva el giro del punto (o
     el pulgar apunta hacia arriba en la pantalla si el punto es nuevo);
   - si la palma atraviesa el objeto, se aparta por la normal;
   - cada dedo se cierra desde abierto hasta que su piel queda a **Finger gap** (1 mm). Un
     hueco negativo hunde los dedos, para objetos blandos.
6. **Afina la mano.** Selecciona el punto y muévelo o gíralo con el gizmo, o usa los botones:
   **↺/↻ 15°** (giro sobre la normal de la palma, alrededor de su centro) y **Closer / Away**
   (1 mm por la normal). Después pulsa **Solve fingers** para volver a cerrarlos desde donde está
   la mano. Ese cálculo conserva la separación de los dedos y la oposición del pulgar.
7. **Afina cada dedo** con sus deslizadores, en grados: separación y las tres articulaciones (base,
   medio y punta), o desactiva el dedo para que siga al mando. La sección **Contacts** muestra
   el hueco de cada dedo y de la palma con el objeto. En rojo, el dedo atraviesa el objeto.
8. **Mirror** crea el punto de la otra mano reflejado en el plano X = 0 del objeto, con las mismas
   poses. Sirve para objetos simétricos.
9. **Guarda la escena** (Ctrl+S). Todo tiene deshacer y rehacer (Ctrl+Z).

**Show hand** enciende `show_hand` del punto, la vista previa de la mano que ya trae
`GXDKGrabPoint`. Si las poses eran un `.tres` compartido (por ejemplo
`body/poses/gxdk_fingers_grab.tres`), el primer ajuste las copia dentro de la escena antes de
tocarlas. Así no se cambia el fichero compartido.

## El calculador desde código

![Poses calculadas sobre una caja, una esfera, un cilindro y una cápsula, con las dos manos](imagenes/agarre-calculador.png)

`GXDKFingerPoseSolver` (`RefCounted`, sin nodos) funciona en el editor, en el juego y sin ventana:

```gdscript
var surface := GXDKGrabSurface.from_body(body)            # formas de colisión de body
var solver := GXDKFingerPoseSolver.create(1)              # 0 izquierda, 1 derecha
var hit := surface.intersect_ray(from, to)                # { position, normal } o vacío
var xform := solver.place_on_surface(surface, hit.position, hit.normal, reference_basis)
var poses := solver.solve(surface, xform)                 # GXDKFingerPoses con los 5 dedos
grab_point.global_transform = xform
grab_point.finger_poses = poses
```

| `GXDKFingerPoseSolver` | Qué hace |
|---|---|
| `create(hand)` (estático) | Calculador para una mano. Lee una vez la malla del glTF de la mano de GXDK. |
| `place_on_surface(surface, point, normal, reference) -> Transform3D` | Transform global del `GXDKGrabPoint`: palma en `point`, a `palm_clearance`. `reference` decide el giro cuando el objeto no lo decide. |
| `solve(surface, hand_transform, base = null) -> GXDKFingerPoses` | Cierra los dedos. De `base` conserva la separación y `thumb_metacarpal_curl`. |
| `get_report()` | Por dedo: `curl`, `touching` (qué falanges tocan), `penetrating` (ya atravesaba abierto) y `distance`. |
| `get_distances(surface, hand_transform, poses)` | Hueco mínimo de cada dedo y de la palma (índice 5). |
| `get_skin(...)`, `get_bone_position(bone, ...)` | Vértices de la mano o posición de un hueso (`"IndexTip"`) con esa pose. |
| `mirror_transform(t)` (estático) | El punto en espejo para la otra mano (plano X = 0 del objeto). |

| Propiedad | Por defecto | Qué es |
|---|---|---|
| `contact_margin` | 0,001 m | Hueco al parar cada falange. Si es negativo, se hunde. |
| `palm_clearance` | 0,004 m | Hueco entre la palma y la superficie. |
| `step` | 2° | Paso de cierre; el contacto se afina con 8 bisecciones. |
| `min_curl`, `max_curl`, `start_curl`, `curl_rate` | ver código | Límites, arranque y ritmo de cada articulación (índice 0: pulgar; 1: los demás). |
| `thumb_opposition` | 20° | `thumb_metacarpal_curl` con el que cierra el pulgar si `base` no lo trae. |

`GXDKGrabSurface.from_body(body)` toma las `CollisionShape3D` activas del cuerpo con su transform
de ese momento (si el cuerpo se mueve, se crea otra). Caja, esfera, cilindro y cápsula se miden
con su distancia con signo: es exacto y no necesita física. Las demás formas (convexas, de
triángulos, de alturas) se consultan al motor de física con una esfera de 1 mm y un rayo,
filtrando el cuerpo. Solo dicen si un punto toca, necesitan que el cuerpo esté en un mundo y son
unas tres veces más lentas.

### Cómo calcula

- **Espacio de trabajo:** el del `GXDKGrabPoint`, que es el del hueso `MiddleMetacarpal` orientado
  a Godot, donde `GXDKPickup` pone su nodo y por tanto la mano. Ahí la palma mira a +X en la mano
  izquierda y a −X en la derecha, los dedos van hacia −Z y el pulgar hacia +Y. Las dos manos de
  GXDK son simétricas en X, por eso funciona el espejo.
- **Tocar es tocar con la malla visible:** el calculador hace la piel de la malla de la mano (603
  vértices, sus pesos y huesos) con la misma cuenta de giros que `GXDKFingerPosesModifier3D`, y
  cada vértice cuenta para la falange que más pesa en él.
- **Apoyo de la palma:** el punto de la palma que se apoya está en la línea del corazón, a
  5,5 cm del metacarpiano hacia los dedos (`GRIP_DEPTH`, cerca de la base de los dedos, como el
  `detection_offset` de `GXDKPickup`). Apoyar el centro geométrico de la palma dejaba los dedos más
  allá de objetos estrechos.
- **Cierre:** todas las articulaciones de un dedo cierran a la vez (la punta, a 0,75 del ritmo).
  Cuando una falange toca, se afina el contacto y se paran ella y las anteriores, y las siguientes
  siguen cerrando. Un dedo que no llega a nada acaba en su cierre máximo.
- **Pulgar:** en las manos de GXDK, `thumb_spread` dobla el pulgar hacia la palma y
  `thumb_metacarpal_curl` lo lleva hacia los dedos. El calculador abre el pulgar del todo y lo
  cierra con `thumb_spread`, `thumb_proximal_curl` y `thumb_distal_curl`. La oposición se queda
  fija.
- **Tiempo:** unos 10-15 ms por mano con formas exactas y unos 35 ms con consultas de física (PC,
  i7-10750H).

## Límites

- Solo calcula para las **manos de GXDK** (`hands/gltf/`). El avatar de `body/` aplica las mismas
  `GXDKFingerPoses` a su esqueleto, pero con otras proporciones: los dedos pueden quedar algo
  separados o hundidos. El maniquí de `tests/models/` tiene el mismo problema. Para el avatar está
  `GXDKShapeGrabPoint`, que coloca la mano él solo.
- La mano no tiene brazo: la «IK» es alinear la palma con la normal. No mira si el brazo del jugador
  llegaría a esa pose.
- Los dedos no chocan entre sí ni con la palma, y la separación no se calcula.
- `open_finger_poses` no se toca. Si quieres que el gatillo o el agarre abran los dedos, ponla a
  mano en el inspector.
- **Al coger, GXDK guarda la diferencia entre el mando y la mano física.** Si el mando se mete
  dentro del objeto antes de coger, la mano física se queda fuera y el objeto queda desplazado esa
  distancia respecto a la pose. Es el comportamiento de `GXDKPickup` (evita saltos), no de la
  herramienta. `test_grab_pose_simulator` lo vio con una caja baja: la mano chocaba con el borde de
  la mesa y quedaba 11 cm desplazada.

## Pruebas

- `tests/test_finger_pose_solver`: caja, esfera, cilindro, cápsula y convexa con las dos manos, el
  modificador real, el espejo y guardar y cargar.
- `tests/test_grab_pose_simulator`: coger con el simulador; la mano llega al punto y los dedos
  reproducen la pose.
- `tests/editor/gxdk_test_grab_pose`: el panel dentro del editor sin ventana.

Todo pasa con `comprobar.py --pruebas` ([banco de pruebas](../pruebas/banco-de-pruebas.md)).

**Rehacer la captura** del panel (`imagenes/agarre-panel.png`): ejecuta una vez
`comprobar.py --pruebas grab --salida <carpeta>`. Después abre con ventana el proyecto anfitrión
`<carpeta>/anfitrion`, con el plugin `gxdk_test_grab_pose` copiado a `addons/` y activado en
`project.godot`, y define antes `GXDK_CAPTURE=<ruta .png>`. La prueba pone delante la pestaña del
panel, lo captura a trozos desplazándolo y une los trozos. Sin ventana no captura nada.

**Falta probarlo a mano en el editor con ventana**, porque el clic con el ratón real, el gizmo y
los deslizadores no se pueden automatizar:

- que el clic en el visor (y no la selección de Godot) coloque la mano;
- que la vista previa se vea bien sobre el objeto;
- que arrastrar el punto con el gizmo actualice los contactos;
- que deshacer, rehacer y guardar funcionen con el ratón y el teclado.

**Pendiente de validar en VR:** que la pose se vea bien con el Quest, con mandos y con seguimiento
de manos. Con seguimiento de manos el metacarpiano no está en reposo, así que la pose puede
cambiar un poco.
