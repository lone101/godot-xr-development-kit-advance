# Arquitectura de la extensión de cuerpo

> **Cuándo leer:** primera vez con la extensión o antes de cambiarla.
> **Fuentes:** `addons/gxdk_cuerpo_xr/*.gd`, `jugador_xr.tscn` (proyecto consumidor).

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
| `CuerpoJugadorXR` | `Node3D` (`@tool`) | Elige el modo, instancia el modelo, crea los modificadores, coloca el torso o el cuerpo. |
| `ManoColisionXR` | `GXDKCollisionHand` (`@tool`) | Mano de GXDK que cede su aspecto y acepta formas, encajes y guías. |
| `ModificadorBrazosXR` | `SkeletonModifier3D` | Mano, codo, hombro, dedos y formas de colisión del avatar. |
| `ModificadorCuerpoXR` | `SkeletonModifier3D` | Cabeza, caderas, columna y piernas en cuerpo completo. |
| `ModificadorMandoXR` | `SkeletonModifier3D` | Dedos de la mano de GXDK con mandos (pulgar, toque capacitivo, rodear lo cogido). |
| `AntebrazoColisionXR` | `ShapeCast3D` | Colisión del antebrazo (cápsula que gira sobre el codo). |
| `PuntoAgarreXR` | `GXDKGrabPoint` (`@tool`) | Punto de agarre que calcula la pose de la palma según la forma del objeto. |
| `PerfilHuesosXR` | `Resource` (`@tool`) | Papel → hueso; detecta humanoide de Godot, VRM y Mixamo. |
| `IKDosHuesos` | `RefCounted` | IK analítica de dos huesos sin suponer ejes locales. |

## Árbol de `jugador_xr.tscn`

Escena **heredada** de `gxdk_character_body_3d.tscn`:

```
JugadorXR (GXDKCharacterBody3D heredado)
├── GXDKLocomotionHandler, GXDKRaycastBody          (sin cambios)
└── XROrigin3D
    ├── GXDKPhysicalMovementHandler, XRCamera3D      (sin cambios)
    ├── LeftCollisionHand    script → ManoColisionXR
    ├── RightCollisionHand   script → ManoColisionXR
    ├── CuerpoJugadorXR      (modo, escena_brazos, escena_cuerpo…)
    │   └── <modelo>         creado en juego, sin owner (no se guarda)
    │       └── Skeleton3D
    │           ├── ModificadorCuerpoXR   (solo CUERPO_COMPLETO)
    │           └── ModificadorBrazosXR
    ├── AntebrazoIzquierdo   ShapeCast3D + AntebrazoColisionXR (cápsula r 3,5 cm, h 20 cm)
    └── AntebrazoDerecho     ShapeCast3D + AntebrazoColisionXR (lado = 1)
```

El esqueleto oculto de cada mano de GXDK lleva además un `ModificadorMandoXR` detrás de los
modificadores de GXDK.

## Orden en cada frame

```mermaid
sequenceDiagram
    participant Ph as Física (GXDK)
    participant Ant as AntebrazoColisionXR
    participant Mano as ManoColisionXR
    participant GH as Esqueleto mano GXDK<br/>(GXDKHandModifier3D + ModificadorMandoXR)
    participant CJ as CuerpoJugadorXR
    participant MC as ModificadorCuerpoXR
    participant MB as ModificadorBrazosXR
    Ant->>Ant: _physics_process: barre la cápsula codo→muñeca, calcula el desvío
    Ph->>Mano: get_tracked_transform() = mando + desvío del antebrazo (o encaje)
    Mano->>Mano: fuerzas hacia el objetivo (física de GXDK)
    GH->>GH: dedos de GXDK (seguimiento, gatillo/agarre, finger_poses) + mezcla de mando
    CJ->>CJ: _process: torso virtual bajo la cámara (brazos) o cuerpo en el suelo
    MC->>MC: cabeza, caderas, columna, piernas (solo cuerpo completo)
    MB->>MB: mano a la palma de GXDK, IK del codo, dedos copiados y apoyados
    MB->>Mano: fijar_formas_avatar(palma, falanges)
    MB-->>CJ: modification_processed → antebrazos_colocados
    CJ-->>Ant: codo y muñeca para el siguiente paso de física
```

## Contratos con GXDK que hay que vigilar al actualizar

- `GXDKCollisionHand.get_tracked_transform()`, `get_is_hand_tracking()`, `get_hand_tracker()` y
  `get_pose()` se **sobrescriben** en `ManoColisionXR`. Si upstream cambia sus firmas o deja de
  llamarlas, la extensión se rompe.
- Nombres de huesos de las manos glTF de GXDK (`LeftHand`, `LeftIndexProximal`…).
- `add_target_override` / `remove_target_override` (encajes).
- La señal `picked_up` del `GXDKPickup` hijo de la mano, y el recorrido de hijos `Node3D`.
- `GXDKFingerPoses` y el mismo cálculo de giros que hace `GXDKFingerPosesModifier3D`.
- `GXDKPhysicalMovementHandler.player_target_eye_height` (escala en cuerpo completo).
