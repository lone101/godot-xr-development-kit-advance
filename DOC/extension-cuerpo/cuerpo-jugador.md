# `CuerpoJugadorXR`: modos, montaje y escala

> **Cuándo leer:** pones el avatar en una escena, cambias de modo o ajustas su tamaño.
> **Fuentes:** `addons/gxdk_cuerpo_xr/cuerpo_jugador_xr.gd` (615 líneas).

## Modos

| `modo` | Valor | Qué se ve |
|---|---|---|
| `MANOS_GXDK` | 0 | Las manos de GXDK, como siempre (por defecto). |
| `BRAZOS_IK` | 1 | `escena_brazos` en un **torso virtual** bajo la cámara: hombros a `altura_hombros` (0,27 m) bajo los ojos y `hombros_atras` (0,07 m) por detrás; el torso sigue la guiñada de la cabeza con `seguimiento_giro`. |
| `CUERPO_COMPLETO` | 2 | `escena_cuerpo` de pie en el suelo del jugador, escalado a su altura de ojos. El torso sigue a la cabeza cuando el giro pasa de `umbral_giro_torso` (40°) y se recentra despacio (`recentrado_torso`). |

- Si falta el modelo del modo pedido, avisa y vuelve a `MANOS_GXDK`.
- Cambiar `modo` en juego reconstruye el avatar (diferido) y emite `modo_cambiado(modo)`.
- Fuera de `MANOS_GXDK`, las manos de GXDK se ocultan (`representacion_externa`) pero conservan
  colisión, agarre y puntero.
- En el editor (`@tool`) se ve el modelo en reposo, y las manos de GXDK se ocultan con
  `vista_previa_externa()` sin cambiar propiedades guardadas. El modelo no tiene owner: no se
  guarda en la escena.

## Montaje en una stage

1. Instancia `jugador_xr.tscn` (una por stage, llamada `Player`).
2. En `Player/XROrigin3D/CuerpoJugadorXR` pon `modo` y `escena_brazos` y/o `escena_cuerpo`.
3. **Obligatorio en `.tscn` con overrides dentro de la instancia:** `[editable path="Player"]` al
   final del fichero. Sin esa línea, el editor y `load()` funcionan, pero **la exportación
   re-empaqueta la escena y descarta los overrides** (en el casco no hay brazos).
4. El código que busca manos debe aceptar `GXDKCollisionHand`; `is GXDKCollisionHand` ya cubre
   `ManoColisionXR`.

## Propiedades

| Grupo | Propiedad | Por defecto | Qué hace |
|---|---|---|---|
| General | `perfil` | null | `PerfilHuesosXR` opcional; sin él, autodetección. |
| | `camara_path`, `mano_izquierda_path`, `mano_derecha_path` | `../XRCamera3D`, `../LeftCollisionHand`, `../RightCollisionHand` | |
| | `adelante_modelo` | (0, 0, 0) | Frente del modelo; 0 = deducirlo de los pies (o +Z). |
| | `proyectar_sombra` | false | |
| Brazos | `altura_hombros`, `hombros_atras` | 0,27 / 0,07 m | Torso virtual. |
| | `escala_brazos` | 1,0 | Escala sin calibrar. |
| | `largo_brazo_jugador` | 0 | Hombro→muñeca real (m). Con > 0 y `escalar_por_brazo`, sustituye a `escala_brazos`. |
| | `escalar_por_brazo` | true | Apagado: la calibración no escala (modelos estilizados, DEC-213). |
| | `largo_mano_jugador` | 0 | Muñeca→punta del corazón (m); 0 = `proporcion_mano` × brazo. |
| | `proporcion_mano` | 0,27 | Mano/brazo. 0 = escalar el modelo entero. |
| | `alargar_max` | 1,6 | Tope del alargado de brazo y antebrazo. |
| | `seguimiento_giro` | 6,0 | 1/s. |
| Cuerpo completo | `ajustar_a_altura` | true | Ojos del avatar a los del jugador (escala 0,8–1,3). |
| | `altura_ojos_jugador` | 0 | 0 = la de `GXDKPhysicalMovementHandler`, o la máxima medida. |
| | `umbral_giro_torso`, `recentrado_torso` | 40°, 0,6 | |
| | `ocultar_cabeza` | true | |
| | `mascara_suelo` | 1 | Rayo al suelo real (el cuerpo de GXDK flota o se hunde unos cm). |

## Escala de los brazos (DEC-143 y DEC-213)

Con un brazo calibrado largo, escalar el modelo entero daba **manos gigantes**. Por eso, en
`BRAZOS_IK`, la escala pedida se reparte:

- **escala del modelo** (`get_escala_manos()`): hace que la mano mida `largo_mano_jugador` o
  `proporcion_mano` × brazo;
- **alargado** (`ModificadorBrazosXR.alargar`, hasta `alargar_max`): brazo y antebrazo se alargan
  a lo largo, sin engordar, hasta el largo pedido.

Ejemplo: Mari con traje y brazo de 60 cm da escala 1,41 y alargado ×1,21. Un modelo de manos
grandes y brazos cortos se queda en el tope ×1,6 y se ve deforme: en ese caso, apaga
`escalar_por_brazo`, pon `escala_brazos` a mano y `alargar_max = 1` (DEC-213).

`get_escala_brazos()` da la escala total; `get_escala_modelo()`, la del modelo en cualquier modo.

## API pública

| Método o señal | Devuelve |
|---|---|
| `get_modelo()`, `get_esqueleto()` | Modelo y esqueleto activos (null en `MANOS_GXDK`). |
| `gesto(lado, &"impulso" \| &"apoyo", fuerza)` | Retroceso con la palma abierta, o palma apoyada. |
| `get_marco_antebrazo(lado)` | Marco del antebrazo en el mundo: origen en la muñeca, −Z del codo a la muñeca, +Y hacia el dorso. |
| `get_marco_mano(lado)` | Marco de la palma del avatar con los gestos (origen en el centro, Y hacia los dedos, X hacia el índice). |
| `get_codo(lado)` | Codo del último IK, o null. |
| `get_radio_antebrazo(lado, hasta, percentil)` | Grosor del antebrazo medido en la malla en reposo. |
| señal `antebrazos_colocados` | Tras el IK de cada frame: el momento de leer los marcos. |
| señal `modo_cambiado(modo)` | |

`lado`: 0 izquierda, 1 derecha. Para montar piezas usa estos marcos, **nunca un
`BoneAttachment3D`** (el modelo se crea en juego y no tiene owner).
