# Visión general y capas

> **Cuándo leer:** primera sesión en el repositorio, o antes de decidir dónde va un cambio.
> **Fuentes:** raíz del repo (núcleo); `body/` (extensión de cuerpo, KIT-03).

## Qué es GXDK

GXDK (Godot XR Development Kit) es el sucesor de *Godot XR Tools*, mantenido por Bastiaan Olij y
Malcolm Nixon en `GodotVR/godot-xr-development-kit`. Aporta, sobre OpenXR de Godot 4.6+:

- un flujo de **staging** (arranque XR, pantalla de carga y cambio de escenas en segundo plano);
- un **jugador room-scale** (`CharacterBody3D`) con cuerpo físico que sigue a la cabeza;
- **manos físicas** (`RigidBody3D`) que siguen al mando o al seguimiento de manos y chocan con el mundo;
- **agarre** de objetos rígidos, estáticos y animables, a una o dos manos, con puntos de agarre y poses de dedos;
- **snap** de objetos en receptores, **puntero** para UI 2D en 3D y **teletransporte**;
- utilidades de depuración (log en el visor, ejes, vectores, huesos) y cámara de espectador.

No registra autoloads: todo se usa por composición (instanciar prefabs, añadir scripts a nodos)
o con las funciones estáticas de `GXDK`. El plugin de editor solo añade el gizmo de `GXDKSnapZone`.

## Las cuatro capas

```mermaid
flowchart TB
    J["4 · Proyecto consumidor<br/>(stages, traje, armas, UI del juego)"]
    E["3 · Extensión de cuerpo body/<br/>(GXDKAvatarCollisionHand, GXDKPlayerAvatar, IK, dedos, antebrazo)"]
    P["2 · Parches al núcleo<br/>(cambios mínimos dentro de GXDK)"]
    N["1 · Núcleo GXDK upstream<br/>(GodotVR/main)"]
    J --> E --> N
    J --> N
    P -. modifica .-> N
```

| Capa | Dónde vive hoy | Regla |
|---|---|---|
| 1 · Núcleo | Raíz de este repo (copia en `addons/godot-xr-development-kit/` del juego). | Se actualiza desde upstream. No se toca salvo con un parche documentado. |
| 2 · Parches | Dentro del núcleo, listados en [parches-al-nucleo.md](../modificaciones/parches-al-nucleo.md). | Mínimos, genéricos y candidatos a enviarse upstream. |
| 3 · Extensión | `body/` de este repo (traída del juego el 2026-11-28, KIT-03). | Hereda o compone clases de GXDK. Sin nada propio de un juego (ni rutas, ni modelos, ni nombres de huesos fijos). |
| 4 · Juego | El proyecto consumidor. | Usa las capas 1 y 3. Lo que resulte genérico es candidato a subir de capa ([backlog](../evolucion/backlog.md)). |

Dependencias permitidas: 4 → 3 → 1 y 4 → 1. Nunca 1 → 3 ni 3 → 4.

## Por qué así

El proyecto consumidor decidió **no editar GXDK** (DEC-108) para poder seguir actualizándolo:
todo lo nuevo se hizo heredando (`GXDKAvatarCollisionHand extends GXDKCollisionHand`,
`GXDKShapeGrabPoint extends GXDKGrabPoint`, `StagingJuego extends GXDKStaging`) o componiendo nodos
(`GXDKPlayerAvatar`, `GXDKForearmCollision`). Este fork mantiene ese principio. La diferencia es
que ahora la extensión y los parches tienen su propio repositorio y su propia documentación.

## Mapa de carpetas del núcleo

| Carpeta | Contenido |
|---|---|
| `staging/` | `GXDKStaging`, `GXDKStartXR`, `GXDKStageBase`, pantalla de carga, entornos. |
| `prefabs/` | `gxdk_character_body_3d.tscn` (jugador), `gxdk_static_player_rig.tscn` (obsoleto). |
| `player/components/` | `GXDKLocomotionHandler`, `GXDKPhysicalMovementHandler`. |
| `player/movement_providers/` | `GXDKMovementProvider` (base), `GXDKDirectMovement`, `GXDKRaycastBody`. |
| `player/interaction_functions/` | `GXDKPickup`, `GXDKPointer`. |
| `player/teleport_function/` | `GXDKTeleport`. |
| `hands/` | `GXDKCollisionHand`, `GXDKHandModifier3D`, `GXDKHandAttachment`, `GXDKHandPose`, poses de dedos, manos glTF humanoides. |
| `components/` | `GXDKGrabPoint`, `GXDKRigidBodyBehaviour`, snap (`GXDKSnapPoint`, `GXDKSnapZone`), UI 2D en 3D, sub-viewport limitado. |
| `effects/`, `ui/`, `shaders/`, `images/` | Fundido, botón de mantener, shaders y texturas. |
| `debug/`, `spectator/` | Log, ejes, vectores, visor de huesos; cámaras de espectador. |
| `misc/` | PID lineal y scripts de CI (cabeceras de copyright, UIDs). |
| `gxdk.gd` | Clase estática `GXDK` (utilidades). |
| `plugin.gd`, `plugin.cfg` | Plugin de editor (gizmo de la snap zone). |

El núcleo tiene unas 9.000 líneas de GDScript; la extensión de cuerpo, unas 2.900.
