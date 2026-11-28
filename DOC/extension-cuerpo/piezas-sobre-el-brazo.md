# Piezas sobre el antebrazo y la mano

> **Cuándo leer:** montas un arma, herramienta, guante o brazal sobre el avatar.
> **Fuentes:** `body/gxdk_player_avatar.gd`, `body/gxdk_avatar_collision_hand.gd`, `body/gxdk_arms_modifier3d.gd`;
> ejemplo `scripts/traje/montaje_mano.gd` del juego. Decisión: DEC-208 (y DEC-144, DEC-219).

## Herramientas

| Necesidad | API |
|---|---|
| Colocar algo sobre el antebrazo | `GXDKPlayerAvatar.get_forearm_frame(side)` tras `forearms_placed`. |
| Colocar algo que envuelve la mano | `GXDKPlayerAvatar.get_hand_frame(side)` (incluye gestos). Sin avatar, `GXDKAvatarCollisionHand.get_palm_frame()`. |
| Esconder la mano dentro de la pieza | `GXDKAvatarCollisionHand.hand_covered = true` → el avatar encoge la mano a `covered_hand_scale`; sin avatar se oculta la malla de GXDK. |
| Pieza rígida que lleva mano **y** antebrazo | `GXDKAvatarCollisionHand.forearm_guide = func(): return Transform3D` (muñeca, +Z hacia el codo) o null para soltarla. |
| Que la piel no atraviese una manga | `GXDKAvatarCollisionHand.forearm_thickness` < 1 (lo estrecha alrededor de su eje). `GXDKPlayerAvatar.get_forearm_radius()` mide el real. |
| Retroceso al disparar | `GXDKPlayerAvatar.gesture(side, &"recoil", strength)`, o mover la pieza. |

## Patrón del brazo-cañón (juego)

- El cañón entero **apunta como el mando**, con origen en el centro de la palma de GXDK, y escala
  con el avatar.
- Mientras está puesto, da `forearm_guide`. `GXDKArmsModifier3D` pone la muñeca dentro y el
  antebrazo a lo largo del cañón (el hombro se desliza y el brazo se estira o encoge para llegar
  al codo), y la mano va con `hand_covered`.
- Si la mano coge algo o se encaja (`is_holding()`), se suelta la guía, la cabeza del
  cañón se recoge y vuelve la mano.
- Se descartó partir el cañón por la muñeca: al girarla se veía el muñón.

## Reglas

- **Nunca uses `BoneAttachment3D`**: el modelo se crea en juego y no tiene owner.
- **No cuelgues de la mano nodos que no sean `Node3D`** (`AnimationPlayer`, `Timer`…): GXDK busca
  su `GXDKPickup` recorriendo esos hijos como `Node3D` y la búsqueda se corta. Anima las piezas con
  scripts en cada pieza, no con un `AnimationPlayer` colgado de la mano.
- Recoge la pieza cuando la mano coja algo, para que se vea la mano que coge.
