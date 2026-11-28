# `ManoColisionXR`

> **Cuándo leer:** tocas la mano física, haces un agarre propio o la palma sale girada.
> **Fuentes:** `addons/gxdk_cuerpo_xr/mano_colision_xr.gd` (500 líneas), `extends GXDKCollisionHand`.

Es una `GXDKCollisionHand` completa (física, agarre, puntero, señales) que puede ceder su aspecto
a un avatar.

## Aspecto

- `representacion_externa`: oculta la malla y la mano fantasma de GXDK (y lo restaura al
  apagarse). Emite `representacion_cambiada(externa)`.
- `vista_previa_externa(ocultar)`: lo mismo, solo en el editor y sin cambiar propiedades.
- `mano_cubierta`: una pieza envuelve la mano. Se oculta la malla de GXDK, o el avatar la encoge
  (`ModificadorBrazosXR.escala_mano_cubierta`).

## Marcos de palma

Todos usan el mismo marco anatómico: origen en el centro de la palma, Y hacia los dedos y X hacia
el índice (`marco_palma(muñeca, corazón, índice, meñique)`). Así casan dos esqueletos de mano
distintos.

| Método | Devuelve |
|---|---|
| `get_marco_palma()` | Palma de la mano de GXDK en el espacio de la mano, con el desplazamiento del modo mandos. |
| `get_marco_palma_vivo()` | La misma, sacada de las articulaciones del `XRHandTracker`; null sin datos. Con seguimiento de manos, los ejes no coinciden con el reposo (unos 90° de giro en la muñeca en el Quest). |
| `marco_palma_escena(escena, lado)` / `marco_palma_esqueleto(skel, respecto_a, lado)` | Para manos que no son `ManoColisionXR`. |

## Objetivo de la mano

- `get_tracked_transform()` (sobrescrito): pose del mando **más el desvío del antebrazo** (si su
  `AntebrazoColisionXR` ha chocado). GXDK la usa como objetivo en cada paso de física.
- `get_tracked_transform_crudo()`: la del mando, sin desvío. **Quien mueva una pieza agarrada
  debe leer esta (o la del mando), no la de la mano encajada.**
- `tiene_objetivo_externo()`: un agarre de GXDK está colocando la mano.
- `tiene_algo_cogido()`: sujeta algo (`GXDKPickup`) o está encajada.

## La mano que el Quest saca del mando (DEC-206)

Con `hand_tracking_controller_data_source`, el Quest da un `XRHandTracker` **también con los mandos
en la mano**, con una pose fija que no reacciona al toque. GXDK lo tomaba por seguimiento de manos
y la palma no casaba con la del modo mandos. `get_mano_del_mando()` lo detecta y las sobrescrituras
de `get_is_hand_tracking()`, `get_hand_tracker()`, `get_pose()` y `get_tracked_transform()` lo
ignoran: se juega como con mandos. En las pruebas de agarre pasó de 11 fallos (palma desplazada)
a ninguno.

## Formas de colisión del avatar (DEC-199)

`fijar_formas_avatar(palma, tamano_palma, falanges)` sustituye las falanges genéricas de GXDK
por cápsulas sobre los dedos del avatar y una caja en su palma (lo llama `ModificadorBrazosXR`
cada frame). **La palma de GXDK se mantiene como núcleo**: sin ella, una mano a más de unos 10 m/s
atravesaba mallas de una cara. `quitar_formas_avatar()` lo deshace.

## Agarre por la superficie y encajes (DEC-204)

- `holgura_palma` (1,5 cm): al coger sin punto de agarre, separa la palma de la superficie (GXDK la
  dejaba unos 4 mm dentro).
- `encajar_en(ancla, centro, normal, eje, holgura)` / `soltar_encaje(ancla)`: deja la palma en un
  asa, pomo o tirador (target override) y la mano sigue a `ancla` si la pieza se mueve. `eje` es
  la barra por la que corre el índice; cero en un pomo.
- `pose_palma_sobre(centro, normal, eje, holgura)`: la pose global que usaría.
- `encajar_pickup(pickup, cuerpo, holgura)` (estática): para cuerpos con
  `_xr_custom_pickup_handler` cuyo `GXDKGrabPoint` no trae giro por mano. `normal_hacia(cuerpo,
  punto)` da la cara más cercana.

## Dedos y entrada

- `dedos_mando` (true): pone `ModificadorMandoXR` en el esqueleto de su mano de GXDK
  (`get_modificador_mando()`).
- `get_esqueleto_mano()`: el esqueleto de la mano de GXDK, oculto pero vivo, del que copia el avatar.
- `get_cierre_dedos()`: gatillo (x) y agarre (y), de 0 a 1.

## Piezas rígidas

`guia_antebrazo` (Callable → `Transform3D` o null) y `grosor_antebrazo` (< 1 estrecha el
antebrazo): ver [piezas-sobre-el-brazo.md](piezas-sobre-el-brazo.md).
