# Arquitectura de la extensión de cuerpo

> **Cuándo leer:** primera vez con la extensión o antes de cambiarla.
> **Fuentes:** `body/*.gd`, `body/gxdk_avatar_character_body_3d.tscn`.

## Idea clave

**La mano de GXDK sigue mandando; el avatar la viste.** Las `GXDKCollisionHand` siguen siendo
los `RigidBody3D` que chocan, cogen y apuntan. La extensión:

1. oculta su malla (pero no su esqueleto, que sigue calculando los dedos);
2. pone la mano del avatar exactamente sobre la palma de la mano de GXDK;
3. resuelve el brazo (IK) desde el hombro del avatar hasta esa mano;
4. copia los dedos de la mano de GXDK al avatar y los apoya en lo que tocan;
5. devuelve a la mano física la forma de los dedos del avatar, para que choque con lo que se ve;
6. frena la mano cuando el antebrazo del avatar choca.

Así no hay que tocar GXDK: el agarre, las poses de los puntos de agarre y el seguimiento de manos
siguen funcionando, y el avatar los hereda.

## Clases

| Clase | Base | Papel |
|---|---|---|
| `GXDKPlayerAvatar` | `Node3D` (`@tool`) | Elige el modo, instancia el modelo, crea los modificadores, coloca el torso o el cuerpo. |
| `GXDKAvatarCollisionHand` | `GXDKCollisionHand` (`@tool`) | Mano de GXDK que cede su aspecto y acepta formas, encajes y guías. |
| `GXDKArmsModifier3D` | `SkeletonModifier3D` | Mano, codo, hombro, dedos y formas de colisión del avatar. |
| `GXDKFullBodyModifier3D` | `SkeletonModifier3D` | Cabeza, caderas, columna y piernas en cuerpo completo. |
| `GXDKControllerFingersModifier3D` | `SkeletonModifier3D` | Dedos de la mano de GXDK con mandos (pulgar, toque capacitivo, rodear lo cogido). |
| `GXDKBodyCalibration` | `Node` | Mide altura de ojos, brazos y envergadura con los trackers ([calibración](calibracion.md)). |
| `GXDKBodyMeasurements` | `Resource` | Las medidas; se guardan donde quiera el juego y se pasan al avatar con `apply_to()`. |
| `GXDKForearmCollision` | `ShapeCast3D` | Colisión del antebrazo (cápsula que gira sobre el codo). |
| `GXDKShapeGrabPoint` | `GXDKGrabPoint` (`@tool`) | Punto de agarre que calcula la pose de la palma según la forma del objeto. |
| `GXDKBoneProfile` | `Resource` (`@tool`) | Papel → hueso; detecta humanoide de Godot, VRM y Mixamo. |
| `GXDKTwoBoneIK` | `RefCounted` | IK analítica de dos huesos sin suponer ejes locales. |
| `GXDKHeadMeshSplitter` | `RefCounted` | Separa cabeza y cuello en mallas aparte para ocultarlos sin escalar el hueso (KIT-13). |

## Árbol de `gxdk_avatar_character_body_3d.tscn`

Escena **heredada** de `gxdk_character_body_3d.tscn`:

```
GXDKAvatarCharacterBody3D (hereda de prefabs/gxdk_character_body_3d.tscn)
├── GXDKLocomotionHandler, GXDKRaycastBody          (sin cambios)
└── XROrigin3D
    ├── GXDKPhysicalMovementHandler, XRCamera3D      (sin cambios)
    ├── LeftCollisionHand    script → GXDKAvatarCollisionHand
    ├── RightCollisionHand   script → GXDKAvatarCollisionHand
    ├── GXDKPlayerAvatar     (mode, arms_scene, body_scene…)
    │   └── <modelo>         creado en juego, sin owner (no se guarda)
    │       └── Skeleton3D
    │           ├── GXDKFullBodyModifier3D   (solo FULL_BODY)
    │           └── GXDKArmsModifier3D
    ├── LeftForearmCollision   ShapeCast3D + GXDKForearmCollision (cápsula r 3,5 cm, h 20 cm)
    └── RightForearmCollision  ShapeCast3D + GXDKForearmCollision (side = 1)
```

El esqueleto oculto de cada mano de GXDK lleva además un `GXDKControllerFingersModifier3D` detrás de los
modificadores de GXDK.

## Orden en cada frame

```mermaid
sequenceDiagram
    participant Ph as Física (GXDK)
    participant Ant as GXDKForearmCollision
    participant Mano as GXDKAvatarCollisionHand
    participant GH as Esqueleto mano GXDK<br/>(GXDKHandModifier3D + GXDKControllerFingersModifier3D)
    participant CJ as GXDKPlayerAvatar
    participant MC as GXDKFullBodyModifier3D
    participant MB as GXDKArmsModifier3D
    Ant->>Ant: _physics_process: barre la cápsula codo→muñeca, calcula el desvío
    Ph->>Mano: get_tracked_transform() = mando + desvío del antebrazo (o encaje)
    Mano->>Mano: fuerzas hacia el objetivo (física de GXDK)
    GH->>GH: dedos de GXDK (seguimiento, gatillo/agarre, finger_poses) + mezcla de mando
    CJ->>CJ: _process: torso virtual bajo la cámara (brazos) o cuerpo en el suelo
    MC->>MC: cabeza, caderas, columna, piernas (solo cuerpo completo)
    MB->>MB: mano a la palma de GXDK, IK del codo, dedos copiados y apoyados
    MB->>Mano: set_avatar_shapes(palma, falanges)
    MB-->>CJ: modification_processed → forearms_placed
    CJ-->>Ant: codo y muñeca para el siguiente paso de física
```

## Contratos con GXDK que hay que vigilar al actualizar

- `GXDKCollisionHand.get_tracked_transform()`, `get_is_hand_tracking()`, `get_hand_tracker()` y
  `get_pose()` se **sobrescriben** en `GXDKAvatarCollisionHand`. Si upstream cambia sus firmas o deja de
  llamarlas, la extensión se rompe.
- Nombres de huesos de las manos glTF de GXDK (`LeftHand`, `LeftIndexProximal`…).
- `add_target_override` / `remove_target_override` (encajes).
- La señal `picked_up` del `GXDKPickup` hijo de la mano, y el recorrido de hijos `Node3D`.
- `GXDKFingerPoses` y el mismo cálculo de giros que hace `GXDKFingerPosesModifier3D`.
- `GXDKPhysicalMovementHandler.player_target_eye_height` (escala en cuerpo completo).
