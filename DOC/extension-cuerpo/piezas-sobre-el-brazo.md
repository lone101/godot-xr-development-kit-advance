# Piezas sobre el antebrazo y la mano

> **Cuándo leer:** montas un arma, herramienta, guante o brazal sobre el avatar.
> **Fuentes:** `cuerpo_jugador_xr.gd`, `mano_colision_xr.gd`, `modificador_brazos_xr.gd`;
> ejemplo `scripts/traje/montaje_mano.gd` del juego. Decisión: DEC-208 (y DEC-144, DEC-219).

## Herramientas

| Necesidad | API |
|---|---|
| Colocar algo sobre el antebrazo | `CuerpoJugadorXR.get_marco_antebrazo(lado)` tras `antebrazos_colocados`. |
| Colocar algo que envuelve la mano | `CuerpoJugadorXR.get_marco_mano(lado)` (incluye gestos). Sin avatar, `ManoColisionXR.get_marco_palma()`. |
| Esconder la mano dentro de la pieza | `ManoColisionXR.mano_cubierta = true` → el avatar encoge la mano a `escala_mano_cubierta`; sin avatar se oculta la malla de GXDK. |
| Pieza rígida que lleva mano **y** antebrazo | `ManoColisionXR.guia_antebrazo = func(): return Transform3D` (muñeca, +Z hacia el codo) o null para soltarla. |
| Que la piel no atraviese una manga | `ManoColisionXR.grosor_antebrazo` < 1 (lo estrecha alrededor de su eje). `CuerpoJugadorXR.get_radio_antebrazo()` mide el real. |
| Retroceso al disparar | `CuerpoJugadorXR.gesto(lado, &"impulso", fuerza)`, o mover la pieza. |

## Patrón del brazo-cañón (juego)

- El cañón entero **apunta como el mando**, con origen en el centro de la palma de GXDK, y escala
  con el avatar.
- Mientras está puesto, da `guia_antebrazo`. `ModificadorBrazosXR` pone la muñeca dentro y el
  antebrazo a lo largo del cañón (el hombro se desliza y el brazo se estira o encoge para llegar
  al codo), y la mano va con `mano_cubierta`.
- Si la mano coge algo o se encaja (`tiene_algo_cogido()`), se suelta la guía, la cabeza del
  cañón se recoge y vuelve la mano.
- Se descartó partir el cañón por la muñeca: al girarla se veía el muñón.

## Reglas

- **Nunca uses `BoneAttachment3D`**: el modelo se crea en juego y no tiene owner.
- **No cuelgues de la mano nodos que no sean `Node3D`** (`AnimationPlayer`, `Timer`…): GXDK busca
  su `GXDKPickup` recorriendo esos hijos como `Node3D` y la búsqueda se corta. Anima las piezas con
  scripts en cada pieza, no con un `AnimationPlayer` colgado de la mano.
- Recoge la pieza cuando la mano coja algo, para que se vea la mano que coge.
