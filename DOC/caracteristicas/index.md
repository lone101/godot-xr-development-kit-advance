# Características — índice

Catálogo por capacidad: qué nodo usar y su API práctica. Comprobado contra el código el 2026-11-28.

| Fichero | Capacidad |
|---|---|
| [locomocion.md](locomocion.md) | Movimiento con stick, locomoción a pie con dos sticks (giro a pasos, salto, agache), teletransporte y proveedores propios; valores de confort. |
| [agarre-y-snap.md](agarre-y-snap.md) | Coger objetos, puntos de agarre, poses de dedos, snap points y zonas. |
| [herramienta-de-agarre.md](herramienta-de-agarre.md) | Panel del editor «GXDK Grab Pose»: marcar con un clic dónde se apoya la palma, dedos cerrados solos sobre el objeto (`GXDKFingerPoseSolver`) y ajuste fino; se guarda en el `GXDKGrabPoint`. |
| [asas-y-articulaciones.md](asas-y-articulaciones.md) | Puertas, cajones, palancas y pomos que se cogen y se mueven con sus límites (`GXDKHandle`, `GXDKHandleJoint`), sin trepar ni lanzar al jugador. |
| [ui-y-puntero.md](ui-y-puntero.md) | Puntero láser, UI 2D en 3D, botón de mantener. |
| [staging-y-carga.md](staging-y-carga.md) | Arranque, cambio de escenas, pantalla de carga, fundido. |
| [depuracion-y-espectador.md](depuracion-y-espectador.md) | Log en el visor, ejes, vectores, huesos, cámaras de espectador. |
| [simulador-de-escritorio.md](simulador-de-escritorio.md) | Jugar sin casco: cabeza y mandos simulados con teclado y ratón (gatillo y agarre analógicos, proximidad y toques capacitivos), cámara libre y capturas; controles y API. |

## Mapa rápido de decisión

| Necesito… | Usa |
|---|---|
| Arrancar OpenXR y cambiar de escena | `GXDKStaging` (+ `GXDKStartXR`) |
| Jugador room-scale con colisión | `gxdk_character_body_3d.tscn`, o `gxdk_avatar_character_body_3d.tscn` con avatar |
| Ver brazos o cuerpo en lugar de manos | Extensión de cuerpo: `GXDKPlayerAvatar` ([extension-cuerpo](../extension-cuerpo/index.md)) |
| Medir la altura y los brazos del jugador | `GXDKBodyCalibration` y `GXDKBodyMeasurements` ([calibración](../extension-cuerpo/calibracion.md)) |
| Andar con un stick y girar con el otro (a pasos, salto, agache) | `GXDKWalkMovement` |
| Andar y girar con un solo stick | `GXDKDirectMovement` o un `GXDKMovementProvider` propio |
| Teletransporte | `GXDKTeleport` |
| Coger y lanzar | `GXDKPickup` en la mano (+ `GXDKGrabPoint` o `GXDKShapeGrabPoint`) |
| Decidir cómo coge la mano un objeto (punto y pose de dedos) | Panel «GXDK Grab Pose» del editor sobre un `GXDKGrabPoint`; desde código, `GXDKFingerPoseSolver` |
| Pomos, puertas, cajones o palancas | `GXDKHandle` (el asa) + `GXDKHandleJoint` (bisagra, raíl o giro) |
| Un agarre a medida que el objeto resuelve él mismo | `_xr_custom_pickup_handler` en el cuerpo (+ `GXDKAvatarCollisionHand.attach_palm_to`) |
| Encajar objetos en un receptor | `GXDKSnapPoint` + `GXDKSnapZone` |
| Pulsar UI en el mundo | `GXDKPointer` + `GXDKUI2Din3D` |
| Ver la partida en el PC | `GXDKStabilizedCamera` o la escena del espectador |
| Jugar o probar sin casco | `GXDKDesktopSimulator` (autoload); cámara libre `GXDKFreeCamera` |
| Vigilar cuántos cuerpos están despiertos (rendimiento) | `GXDKPhysicsMonitor` ([depuración](depuracion-y-espectador.md)) |

## Clases públicas (`class_name`)

`GXDK`, `GXDKBoneVisualiser`, `GXDKCollisionHand`, `GXDKComfortVignette`, `GXDKDesktopSimulator`, `GXDKDirectMovement`,
`GXDKEffectFade`, `GXDKFingerPoses`, `GXDKFingerPoseSolver`, `GXDKFingerPosesModifier3D`, `GXDKFrameLimitedSubViewport`,
`GXDKFreeCamera`, `GXDKGrabPoint`, `GXDKGrabSurface`,
`GXDKHandAttachment`, `GXDKHandle`, `GXDKHandleJoint`, `GXDKHandModifier3D`, `GXDKHandPose`, `GXDKHoldButton`,
`GXDKLinearPIDController`, `GXDKLoadingScreen`, `GXDKLocomotionHandler`, `GXDKLogger`,
`GXDKMovementProvider`, `GXDKPhysicalMovementHandler`, `GXDKPhysicsLayers`, `GXDKPhysicsMonitor`, `GXDKPickup`, `GXDKPointer`,
`GXDKRaycastBody`, `GXDKRigidBodyBehaviour`, `GXDKSnapPoint`, `GXDKSnapZone`, `GXDKStageBase`,
`GXDKStaging`, `GXDKStartXR`, `GXDKStaticPlayerRig`, `GXDKStabilizedCamera`, `GXDKTeleport`,
`GXDKUI2Din3D`, `GXDKWalkMovement`.

De la extensión de cuerpo (`body/`, ver [extension-cuerpo](../extension-cuerpo/index.md)):
`GXDKArmsModifier3D`, `GXDKAvatarCollisionHand`, `GXDKBodyCalibration`, `GXDKBodyMeasurements`,
`GXDKBoneProfile`,
`GXDKControllerFingersModifier3D`, `GXDKForearmCollision`, `GXDKFullBodyModifier3D`,
`GXDKHeadMeshSplitter`,
`GXDKPlayerAvatar`, `GXDKShapeGrabPoint`, `GXDKTwoBoneIK`.

**Sin `class_name`** (se instancian por ruta, no se usan como tipo): `debug/gxdk_log.gd`,
`debug/gxdk_axis.gd`, `debug/gxdk_vector.gd`, `spectator/gxdk_spectator_camera.gd`,
`components/ui/gxdk_ui_2d_in_3d_area.gd`, `editor/grab_pose/gxdk_grab_pose_dock.gd` (solo en el
editor, lo crea `plugin.gd`).
