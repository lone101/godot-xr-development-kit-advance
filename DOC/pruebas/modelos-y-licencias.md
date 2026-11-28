# Modelos de ejemplo y licencias

> **Cuándo leer:** vas a cambiar o regenerar el maniquí de las pruebas, añadir otro asset de
> ejemplo, o redistribuir el kit y necesitas saber qué licencia tiene cada cosa.
> **Fuentes:** `tests/models/` (KIT-05), `LICENSE`, `README.md` (sección *Licensing*), tareas de
> Meshy del 2026-11-28.

## Licencia del kit

- **Código:** MIT (`LICENSE`), con la cabecera de upstream en cada `.gd`
  (`Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors`). El código propio
  del fork (`body/`, `tests/`) lleva la misma cabecera y la misma licencia.
- **Imágenes de upstream** (`images/`, iconos): CC0 salvo que se diga otra cosa (`README.md`).
- **Ningún asset del juego** *the game* está en el repo: ni modelos de personajes, ni
  texturas, ni escenas. Los modelos de ejemplo se generan aparte (abajo).

## Maniquí de ejemplo

| Fichero | Contenido | Tamaño |
|---|---|---|
| `tests/models/gxdk_test_mannequin_body.glb` | Cuerpo entero, 15.494 triángulos, esqueleto Mixamo de 66 huesos (`mixamorig:*`, con dedos de 4 falanges y `headfront`), material gris liso, sin texturas ni UV. 1,70 m, frente a +Z, en T. | 594 KB |
| `tests/models/gxdk_test_mannequin_arms.glb` | Solo brazos para `IK_ARMS`: las caras cuyos vértices pesan al menos un 85 % en brazo, antebrazo, mano o dedos (5.034 triángulos), mismo esqueleto, con los agujeros del corte tapados (40 triángulos más). | 222 KB |
| `tests/models/generar_maniqui.py` | Genera el modelo en Meshy (preview → refine → rigging). | |
| `tests/models/preparar_maniqui.py` | Lo prepara en Blender 5.2 (quita la textura, recorta los brazos, exporta). | |
| `tests/models/tapar_brazos.py` | Tapa los agujeros del corte del modelo de brazos editando el `.glb` (Python y numpy, sin Blender): duplica los vértices de cada borde abierto con su piel y la normal de la tapa, y los triangula. Sin tapa, el muñón abierto parecía un brazo aplastado visto desde fuera. | |

`GXDKBoneProfile` lo detecta por la convención Mixamo (Godot cambia `:` por `_` al importar).
Medidas (`tests/measure_hand.gd`): brazo 0,459 m, mano 0,191 m, palma 0,125 m, mano/brazo 0,416.

### Origen

Generado el **2026-11-28** con la API de **Meshy** (`api.meshy.ai`), con la cuenta del autor del
fork, **20 créditos** en total:

| Paso | Tarea | Parámetros | Créditos |
|---|---|---|---|
| Preview (text-to-3d) | `01a2236c-58dc-71dd-91fc-eca279b1d35a` | `model_type: smart-topology`, `ai_model: meshy-t2`, `target_polycount: 15000`, `pose_mode: t-pose` | 5 |
| Refine (textura, la exige el rigging) | `01a2236c-decd-7609-9d2b-a9bdc4fb6fbe` | `texture_resolution: 2k` | 10 |
| Rigging | `01a2236d-4991-70b6-85f8-ac30a3c08d81` | `height_meters: 1.7`, `skeleton_template: mixamo`, `include_fingers: true` | 5 |

Prompt:

> Full body adult human test mannequin, gender-neutral, wearing a plain tight light grey bodysuit,
> standing in T-pose with arms straight out horizontally, palms facing down, five fingers clearly
> separated and slightly spread, bare hands, bald smooth head, neutral face, realistic human
> proportions, symmetrical, simple shoes

La textura del refine (2048 px, casi blanca) se quita en `preparar_maniqui.py`: no aporta nada a las
pruebas y pesaría unos 2 MB.

### Licencia

Según las condiciones de Meshy, lo que se genera con una **suscripción de pago** pertenece a quien
lo genera y se puede usar y redistribuir, también comercialmente; lo generado con el **plan
gratuito** queda bajo **CC BY 4.0** (atribución a Meshy). **Pendiente de confirmar por el autor**
qué plan tenía la cuenta el 2026-11-28 (la API de Meshy exige créditos de pago). Mientras tanto, el
maniquí se distribuye con el kit bajo MIT y con esta atribución: *«Maniquí de prueba generado con
Meshy (meshy.ai)»*.

### Regenerarlo

En una carpeta temporal (nunca en el repo, y nunca en el juego), con `MESHY_API_KEY` en el
entorno:

```powershell
python <repo>/tests/models/generar_maniqui.py todo
& "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python <repo>/tests/models/preparar_maniqui.py
```

Después tapa el corte del hombro del modelo de brazos:

```powershell
python <repo>/tests/models/tapar_brazos.py gxdk_test_mannequin_arms.glb
```

Copia los dos `.glb` a `tests/models/`, pasa `comprobar.py --pruebas` y actualiza esta página (ids,
créditos, medidas). Mira antes el saldo: cada generación completa cuesta unos 20 créditos.

## Añadir otro asset de ejemplo

- Nunca de un juego. Generado (Meshy, con su prompt y tareas aquí) o con licencia CC0/CC BY
  apuntada aquí con su URL.
- En `tests/models/`, ligero: sin texturas si no hacen falta, o de 512 px como mucho.
- Una fila en la tabla de arriba con el tamaño, y el script que lo genera o la URL de origen.
