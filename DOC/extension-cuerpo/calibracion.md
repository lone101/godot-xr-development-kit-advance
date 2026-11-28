# Calibración de altura y brazos

> **Cuándo leer:** quieres medir al jugador (altura de los ojos, largo del brazo, envergadura) para
> escalar el avatar o la altura de GXDK, o vas a hacer la pantalla de calibración de un juego.
> **Fuentes:** `body/gxdk_body_calibration.gd`, `body/gxdk_body_measurements.gd`,
> `tests/test_body_calibration.gd`; decisión [KIT-11](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n).
> Viene de `ConfigManager.medir_cuerpo()` y `config_menu.gd` del juego (DEC-132, DEC-143 y DEC-213),
> traído el 2026-11-28.

## Qué hace

El kit pone **la medición**. **La UI la pone cada juego**: las instrucciones, la cuenta atrás en
pantalla, los botones y dónde se guarda el resultado.

- `GXDKBodyCalibration` (`Node`): mide con los trackers del `XRServer` (`head`, `left_hand`,
  `right_hand`) y avisa del paso a paso con señales. Lee en el **espacio de seguimiento**, con el
  suelo real en y = 0. Por eso el ajuste de altura de `GXDKPhysicalMovementHandler` no cambia la
  medida y vale con el `GXDKDesktopSimulator`. No necesita el avatar ni un `XRController3D`.
- `GXDKBodyMeasurements` (`Resource`): el resultado. El juego lo guarda donde quiera y lo pasa al
  avatar o a GXDK con `apply_to()`.

Ninguna de las dos depende de `GXDKPlayerAvatar`, y el avatar no sabe nada de ellas: se unen con
`apply_targets` (`@export`), con `apply_to()` o con la señal `finished`.

## Pasos

| Paso | Pose del jugador | Mide |
|---|---|---|
| `ARMS_FORWARD` | De pie y recto, los dos brazos estirados al frente a la altura de los hombros. | Altura de los ojos y largo de cada brazo (hombro→muñeca). |
| `ARMS_OUT` (si `measure_span`) | Los brazos en cruz, a los lados y a la altura de los hombros. | Envergadura de muñeca a muñeca. |

En cada paso, `step_started` → `countdown_time` segundos de cuenta atrás (`countdown`, una vez por
segundo) → `sample_time` segundos de muestras (`sample_taken` en cada frame) que se promedian. Al
final, `finished(measurements)`. Si una muestra no vale, o si el brazo o la envergadura varían más
de `max_spread` entre muestras, `cancelled(reason)` y `measurements` no cambia.

### Cómo se mide

El hombro no se ve: se estima desde los ojos, con el torso girado como la cabeza (guiñada). Queda
`shoulder_drop` más abajo, `shoulder_back` más atrás y `shoulder_half_width` a cada lado. Son los
mismos valores que usa `GXDKPlayerAvatar` para colocar los brazos (0,27, 0,07 y 0,18 m).

- **Brazo:** distancia del hombro a la pose del mando menos `palm_to_wrist` (0,07 m: de la palma a
  la muñeca). La pose del mando es la primera de `hand_poses` con datos (`palm_pose`, `palm`,
  `grip`, `grip_pose`, `default`). El largo medio es el que usa el avatar.
- **Envergadura:** distancia entre los dos mandos menos dos `palm_to_wrist`. La de punta a punta de
  los dedos es esa más dos largos de mano.
- **Ancho de hombros:** `arm_span − 2 × arm_length`; es 0 si no se midió la envergadura.

Una muestra no vale (`BAD_POSE`) si alguna mano se aleja menos de `min_reach` (0,3 m) de su hombro
en la dirección del paso, o si queda más de `max_height_offset` (0,3 m) por encima o por debajo de
él. Tampoco vale si el brazo sale fuera de `arm_length_range` (0,35-0,9 m), si los dos brazos
difieren más de `max_arm_difference` (0,12 m) o si la envergadura sale fuera de `span_range`
(0,8-2,2 m). Son las tolerancias del juego, salvo las de la envergadura, que son nuevas.

## `GXDKBodyCalibration`

| Grupo | Propiedad | Por defecto | Nota |
|---|---|---|---|
| | `measurements` | null | Dónde se escriben las medidas. Si está vacío, se crea un recurso al terminar. |
| | `measure_span` | true | Hace también el paso `ARMS_OUT`. |
| | `countdown_time` | 3,0 s | Tiempo para colocarse (como el juego). |
| | `sample_time` | 1,0 s | Tiempo de muestras que se promedian (como el juego). |
| | `max_spread` | 0,05 m | Lo que pueden variar las muestras de un paso. |
| | `apply_targets` | `[]` | Nodos a los que se pasan las medidas al terminar (`GXDKPlayerAvatar`, `GXDKPhysicalMovementHandler`). |
| | `apply_on_ready` | true | Al entrar en el árbol, las aplica si ya hay medidas calibradas. |
| Body model | `shoulder_drop`, `shoulder_back`, `shoulder_half_width` | 0,27, 0,07, 0,18 m | Hombro estimado. |
| | `palm_to_wrist` | 0,07 m | De la pose del mando a la muñeca. |
| | `hand_poses` | `palm_pose`, `palm`, `grip`, `grip_pose`, `default` | Poses del tracker de cada mando que se prueban, en ese orden. |
| Limits | `eye_height_range` | (1,0, 2,1) m | Fuera de este rango: `NOT_STANDING`. |
| | `arm_length_range`, `max_arm_difference` | (0,35, 0,9), 0,12 m | |
| | `span_range` | (0,8, 2,2) m | |
| | `max_height_offset`, `min_reach` | 0,3, 0,3 m | |

| Señal | Cuándo |
|---|---|
| `started` | `start()`. |
| `step_started(step: Step)` | Empieza un paso: es el momento de enseñar sus instrucciones. |
| `countdown(step: Step, seconds_left: int)` | Una vez por segundo de cuenta atrás. |
| `sample_taken(step: Step, sample: Dictionary)` | Cada muestra buena (las claves de `evaluate()`). |
| `finished(measurements: GXDKBodyMeasurements)` | Todo bien; `measurements` ya está al día y aplicado. |
| `cancelled(reason: Failure)` | Fallo o `cancel()`. |

`enum Step { ARMS_FORWARD, ARMS_OUT }` ·
`enum Failure { NONE, NO_HEADSET, NO_CONTROLLERS, NOT_STANDING, BAD_POSE, MOVED, CANCELLED }`.
Los textos de cada fallo los pone el juego. El juego tenía `CALIBRAR_ERROR_CASCO`, `_MANDOS`,
`_DE_PIE`, `_POSE` y `_QUIETA`.

| Método | Qué hace |
|---|---|
| `start()` | Empieza, o vuelve a empezar, desde el primer paso. |
| `cancel()` | Cancela (`cancelled(CANCELLED)`). |
| `is_running()`, `get_step()` | Estado. |
| `apply()` | Pasa `measurements` a `apply_targets`. |
| `measure(step) -> Dictionary` | Una muestra con los trackers de ahora. |
| `evaluate(step, head, left, right) -> Dictionary` | La cuenta pura, con transformadas en espacio de seguimiento: `{"failure": Failure}` o `eye_height` y `left_arm_length`, `right_arm_length` y `arm_length` (`ARMS_FORWARD`), o `arm_span` (`ARMS_OUT`). |

## `GXDKBodyMeasurements`

| Propiedad | Qué es |
|---|---|
| `eye_height` | Altura de los ojos de pie (m). 0 = sin calibrar. |
| `arm_length` | Brazo medio, hombro→muñeca (m). 0 = sin calibrar. |
| `left_arm_length`, `right_arm_length` | Cada brazo (m). |
| `arm_span` | Muñeca a muñeca en cruz (m). 0 = no se midió. |
| `shoulder_width` | `arm_span − 2 × arm_length` (m). |
| `calibrated_at` | Segundos Unix. 0 = nunca. |

Métodos: `is_calibrated()` (tiene ojos y brazo), `clear()`, `copy_from()`, `to_dictionary()`,
`from_dictionary()` (para un `ConfigFile` o JSON) y `apply_to(target) -> bool`.

`apply_to()` sabe usar dos tipos de nodo:
- un `GXDKPlayerAvatar`: escribe `player_arm_length` y `player_eye_height` (con
  `posture = AUTO`, la altura de pie con la que decide si va sentado, KIT-14);
- un `GXDKPhysicalMovementHandler`: escribe `player_target_eye_height`, y solo si está calibrado.

No pases el `GXDKPhysicalMovementHandler` si el juego tiene un modo sentado. Sentado, el juego deja
ahí 0 (la altura física real), como hacía el juego con `aplicar_altura()`.

## Uso

```gdscript
const RUTA := "user://cuerpo.tres"

@onready var calibracion: GXDKBodyCalibration = $GXDKBodyCalibration

func _ready() -> void:
	if ResourceLoader.exists(RUTA):
		calibracion.measurements = load(RUTA)    # apply_on_ready lo aplica al avatar
	calibracion.step_started.connect(func(paso): instrucciones.text = TEXTOS[paso])
	calibracion.countdown.connect(func(_paso, s): cuenta.text = str(s))
	calibracion.finished.connect(func(m): ResourceSaver.save(m, RUTA))
	calibracion.cancelled.connect(func(motivo): aviso.text = ERRORES[motivo])
```

Con `apply_targets = [^"../XROrigin3D/GXDKPlayerAvatar"]`, el avatar recibe el brazo nada más
terminar y escala sus brazos ([escala de los brazos](cuerpo-jugador.md#escala-de-los-brazos-dec-143-y-dec-213)).
Con un modelo de brazos estilizado, `scale_by_arm_length = false` hace que el brazo calibrado no lo
escale (DEC-213).

Para saber qué escala daría un brazo calibrado en un modelo concreto, `tests/measure_hand.gd` acepta
un `.tres` guardado ([banco de pruebas](../pruebas/banco-de-pruebas.md#ficheros)). Con el maniquí
de ejemplo y un brazo de 0,60 m, da `arms_scale` 1,306.

## Diferencias con el juego

| Juego | Kit |
|---|---|
| `ConfigManager.medir_cuerpo()` (autoload del juego) | `GXDKBodyCalibration.measure()` / `evaluate()` |
| Cuenta atrás y promedio en `config_menu.gd` | Dentro de `GXDKBodyCalibration`, con señales |
| `altura_ojos_calibrada`, `largo_brazo_calibrado` en `user://config.cfg` | `GXDKBodyMeasurements.eye_height`, `arm_length`; el juego decide dónde guardarlo |
| `aplicar_altura()` busca `CuerpoJugadorXR` y `GXDKPhysicalMovementHandler` | `apply_to()` o `apply_targets`; el modo sentado o de pie lo decide el juego |
| Un solo paso (brazos al frente) | Además, brazos en cruz (envergadura y ancho de hombros), que se pueden quitar con `measure_span = false` |
| Poses `palm_pose`, `aim_pose`, `default` | `palm_pose`, `palm`, `grip`, `grip_pose`, `default` (GXDK usa `grip`) |
| `CALIBRAR_ERROR_*` (claves de traducción) | `Failure` (enum) |

Para pasar el juego al kit:
1. Pon un `GXDKBodyCalibration` en el menú de configuración.
2. Cambia `medir_cuerpo()` y el `_process` de `config_menu.gd` por sus señales.
3. Guarda `GXDKBodyMeasurements` en `config.cfg` con `to_dictionary()`, o como un `.tres` aparte.
4. En `aplicar_altura()`, usa `apply_to()` en lugar de escribir las propiedades a mano.

Para que el resultado sea el mismo que antes, pon `measure_span = false`, que deja solo el paso del
juego.

## Prueba y pendiente

`tests/test_body_calibration` usa el simulador de escritorio con la cabeza a 1,62 m. Pone las manos
justo donde el kit espera los hombros, para dar brazos de 0,58 y 0,60 m y una envergadura de
1,55 m. Comprueba:
- las medidas, con 5 mm de tolerancia;
- el orden de las señales;
- que el avatar cambie de escala (1,0 → 1,255 con el maniquí) y que `GXDKPhysicalMovementHandler`
  reciba la altura;
- que el recurso se guarde y se lea igual;
- los fallos: brazos caídos (`BAD_POSE`), agachado (`NOT_STANDING`), moverse al medir (`MOVED`) y
  `cancel()`.

**Pendiente de validar en VR:**
- si el hombro estimado (0,27/0,07/0,18) da un brazo real con personas de distintas alturas;
- si la pose `palm_pose` o `grip` del Quest 3 queda a 0,07 m de la muñeca;
- si los 0,3 m de holgura en altura dejan pasar poses malas;
- cómo se siente el paso en cruz con los mandos en la mano.
