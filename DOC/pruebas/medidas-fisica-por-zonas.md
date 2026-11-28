# Medidas: activar las físicas de los agarrables por zonas

> **Cuándo leer:** te planteas congelar, desactivar o cambiar los agarrables lejanos para ahorrar
> CPU, o quieres saber cuánto cuesta un `RigidBody3D` dormido o despierto con Jolt o con Godot
> Physics.
> **Fuentes:** `tests/bench/` (KIT-09), `player/interaction_functions/gxdk_pickup.gd`,
> `components/snapping/gxdk_snap_zone.gd`, `staging/gxdk_start_xr.gd`. Medido el 2026-11-28 con
> Godot 4.7.2 en un PC (i7-10750H), sin casco.

## Veredicto

**No compensa con Jolt** (KIT-09). La idea era que un `Area3D` por zona activara las físicas de
sus objetos al acercarse el jugador. Pero un `RigidBody3D` **dormido** ya casi no cuesta nada: con
1000 o con 5000 dormidos, el frame cuesta lo mismo que un mundo vacío. Quitar del espacio los lejanos
ahorra como mucho **16-35 µs por frame** (≈0,1 ms en el Quest), y congelarlos no ahorra nada que se
pueda medir. En cambio, cada activación de una zona de 100 objetos mete un **pico de 0,14 a 4,7 ms**
(≈0,4-14 ms en el Quest) y casos raros de agarre. Lo que sí cuesta es un cuerpo **despierto**: 1,1-1,5 µs
por frame con Jolt y unos 3 µs con Godot Physics. Hay que conseguir que los agarrables **se duerman**.

Solo compensa cuando los cuerpos no se duermen. En las medidas pasó con pilas de cajas en Godot
Physics (3,5 ms con 1000 frente a 0,05 ms congeladas). También pasaría con objetos con
`can_sleep = false` o movidos desde un script en cada frame.

## Cómo funciona hoy

- `GXDKPickup` no usa `Area3D`: hace en `_process` una consulta de forma (`get_rest_info`, esfera
  de `detection_radius`), que cuesta ~23 µs con Jolt y ~12 µs con Godot Physics, sin depender de N.
  `pickup_object()` coge lo que encontró el frame anterior.
- Un `RigidBody3D` congelado o un `StaticBody3D` **se coge como estático**
  (`_grab_as_static_body`, `gxdk_pickup.gd:321`): mueve al jugador, como al trepar. En la medida, el
  `CharacterBody3D` salió a 22 m/s al subir la mano 0,3 m.
- Al coger un objeto, `GXDK.apply_force_to_target()` llama a `apply_central_force`, que **despierta**
  un cuerpo dormido con los dos motores.
- `GXDKSnapZone` congela lo que captura y le devuelve su `freeze` al soltarlo
  (`_captured_was_frozen`).
- `GXDKStartXR` pone la física a la frecuencia del casco (`physics_rate_multiplier = 1`): un paso
  por frame a 72 o 90 Hz.
- **Motor:** si `project.godot` no tiene `physics/3d/physics_engine` (`DEFAULT`), Godot 4.7.2 usa
  **Godot Physics** (los RID que crea son `GodotBody3D`). El juego fija `"Jolt Physics"`.
- Un cuerpo despertado sin moverse se vuelve a dormir en 44 frames con Jolt y en 46 con Godot
  Physics a 90 Hz (0,5 s por defecto en los dos).
- Con Jolt, `PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)` devuelve **siempre 0**, así que
  no sirve para contar cuerpos despiertos: hay que contar `sleeping` o usar el perfilador.

## Medidas (PC, Jolt, objetos sueltos)

Diez zonas con N/10 cajas de 0,15 m cada una, 25 activaciones por casilla y 3000 frames × 3 de
reposo. El pico neto se mide sobre la variante A, que lleva la misma instrumentación.

| Variante: lejos → al entrar | Ahorro en reposo, N=1000 / 5000 | Pico neto con 100 por zona (mediana / máx.) | Con 500 por zona (mediana) | Despiertos al activar |
|---|---|---|---|---|
| A: dormido, sin hacer nada (referencia) | 0 | 0 | 0 | 0 |
| A0: `can_sleep = false` (cota) | **−1,08 / −7,3 ms** | — | — | todos |
| B1: `freeze` estático → `freeze = false` | ruido | 0,49 / 0,94 ms | 2,0 ms | 100 (0,5 s) |
| **B1s: B1 y además `sleeping = true`** | ruido | **0,14 / 2,4 ms** | **0,55 ms** | **0** |
| B2: `freeze` cinemático | ruido | 0,40 / 0,83 ms | 1,4 ms | 100 |
| C1: `process_mode` desactivado (fuera del espacio) | +24 / +23 µs | 0,64 ms (un pico aislado de 29 ms) | 2,3 ms | 100 |
| C2: forma `disabled` + `freeze` | ruido | 0,74 / 1,5 ms | 2,9 ms | 100 |
| C3: fuera del árbol (`remove_child`) | +16 / +35 µs | 1,15 / 2,5 ms | 4,7 ms | 100 |
| C4: capa y máscara a 0 + `freeze` | ruido | 0,51 / 1,2 ms | 2,0 ms | 100 |
| D: `StaticBody3D` → `RigidBody3D` nuevo | ruido | **3,9 / 6,4 ms** | **18 ms** | 100 |

- Lo que cuesta el script de activación, por objeto: B1s ~1,4 µs, C1 ~2 µs, C3 5-8 µs y D 31-41 µs
  (crear y liberar nodos). Desactivar cuesta del orden de la mitad, salvo D, que cuesta lo mismo.
- Después de activar, B1, B2 y las C tienen la zona despierta durante 44 frames. Con 100 objetos eso
  son +7 ms en total con B1 y +14 ms con C1, repartidos en 0,5 s.
- **Godot Physics:** 42-50 µs por frame en reposo con cualquier N y ninguna variante ahorra nada.
  Los picos son parecidos o algo mayores (con 1000 objetos, B1s 0,43 ms y D 4,7 ms).
- **Pilas** (columnas de 4 cajas que se tocan): con Jolt se duermen y se mueven ≤ 1 mm al activar.
  Con Godot Physics no se duermen y se asientan 2,8 cm cada vez.
- **Detectar la zona:** 10 `Area3D` cuestan ~15 µs por frame con Jolt (1000 áreas, ~120 µs) y ~60 µs
  con Godot Physics; comprobar distancias en GDScript, ~0,09 µs por zona. El `Area3D` avisa
  **2 frames** después de que el jugador cruza el borde. Jolt tiene además un coste fijo de ~150 µs
  por frame aunque el mundo esté vacío (Godot Physics, ~12 µs).
- **Agarre:** en las 2000 activaciones, la consulta del pickup encuentra el cuerpo ya dinámico **en
  el mismo frame**, tras el paso de física. Antes del paso también, salvo C2 con Godot Physics. En las
  400 pruebas de agarre, el objeto sube 0,35 m con la mano, incluso B1s, que sigue dormido al
  cogerlo. Lejos de la zona, la mano coge como estáticos los objetos de B y D, y no detecta los de C.

## Escala al Quest 3

El XR2 Gen 2 (Cortex-A78C, hasta 2,36 GHz) saca unos 660-780 puntos de un solo núcleo en Geekbench 6,
frente a ~1540-1720 del i7-10750H: unas 2,3 veces menos. Contando los niveles de CPU, el calor y que
Jolt tiene menos núcleos para sus hilos, se estima **×3 (×4 en el peor caso)**. Un frame da 13,9 ms
a 72 Hz y 11,1 ms a 90 Hz para todo el hilo principal; la física no debería pasar de 1-2 ms.

| Con Jolt y 100 objetos por zona | PC | Quest (×3 / ×4) |
|---|---|---|
| Ahorro máximo en reposo (C1/C3) | 0,016-0,035 ms | 0,05-0,14 ms (≤ 1,3 % del frame) |
| Pico de B1s | 0,14-0,35 ms | 0,4-1,4 ms |
| Pico de B1, B2 o C4 | 0,4-0,55 ms | 1,2-2,2 ms |
| Pico de C1 / C3 | 0,64 / 1,2 ms | 1,9-2,6 / 3,5-4,6 ms |
| Pico de D (500 por zona) | 3,9 ms (18 ms) | 12-16 ms (54-72 ms): frames perdidos |
| Cada cuerpo que no se duerme | 1,1-1,5 µs por frame | 3-6 µs por frame (500 → 1,6-3 ms) |

Con objetos que se duermen **no compensa con ningún N medido (hasta 5000)**: el ahorro no crece con
N y el pico sí crece con el tamaño de la zona. En CPU acumulada, C1 se recuperaría tras ~4 s en una
zona, pero en VR lo que importa es el pico de cada frame, no la media. **Falta medirlo en el Quest**
con el perfilador de Godot o con OVR Metrics.

## Riesgos si algún día se implementa

1. **Coger congelados como estáticos** (B y D): un objeto inactivo al alcance se convierte en una
   agarradera para trepar. El radio de la zona debe superar el alcance de la mano más 2 frames de
   retraso a la velocidad máxima. Con teletransporte eso no basta: el objeto inactivo tiene que estar
   en una capa fuera de `GXDKPickup.collision_mask`.
2. **Agarre en vacío** (C): el objeto no se detecta hasta que se activa la zona, por ejemplo justo
   después de un teletransporte o de cargar una escena. Al cargar, decide el estado por distancia,
   sin esperar a la señal del `Area3D`.
3. **Objetos cogidos o en vuelo:** sáltate los que tienen `GXDKPickup.picked_up_by(cuerpo)`,
   desactiva solo los que estén dormidos y cambia el objeto de zona cuando se suelta en otra.
4. **`GXDKSnapZone`:** sáltate los objetos que tienen `GXDKSnapZone.captured_by(cuerpo)`, o el
   objeto se cae del receptor o se queda congelado al soltarlo.
5. **Caídas:** un objeto mal apoyado en el editor salta o cae cada vez que se activa la zona, porque
   congelado nunca llega a asentarse. B1, B2 y las C despiertan la zona entera durante 0,5 s.
6. **D cambia la identidad del nodo:** se rompen las referencias, señales, grupos y metadatos.
   **C3** dispara `_exit_tree` y `_enter_tree`. No las uses.
7. **Staging:** activar una escena entera de golpe es el peor pico. Crea los objetos ya en su estado
   y reparte los cambios en varios frames (con B1s, unos 50 objetos por frame ≈ 0,1 ms en el PC).

Si hiciera falta, la variante es **B1s con cambio de capa**: inactivo, `freeze` estático en una capa
fuera de la máscara del pickup; al entrar, se restaura la capa, `freeze = false` y `sleeping = true`.
Si lo caro son los **scripts** de los objetos, C1 también apaga sus `_process`; mídelo con esos
scripts antes de decidir.

## Cómo repetir las medidas

```powershell
python tests/bench/medir_fisica_zonas.py --salida "<scratchpad>/fisica" principal
python tests/bench/medir_fisica_zonas.py --salida "<scratchpad>/fisica" --sin-montar reposo
python tests/bench/medir_fisica_zonas.py --salida "<scratchpad>/fisica" resumen
```

- El script monta un anfitrión desechable en `<salida>/anfitrion/`: el kit en `addons/` y
  `tests/bench/` en `res://tests/bench/`. Lo configura con 90 ticks, un paso por frame y
  `low_processor_mode_sleep_usec = 0` para que no haya esperas entre frames, y elige el motor con un
  `override.cfg`.
- Planes: `principal` (400 ejecuciones, unos 15 min), `pilas`, `reposo`, `areas` o una ejecución
  suelta como `jolt:B1s:1000`. Las ejecuciones van **en serie**. Cierra el editor y otros procesos
  pesados, porque el ruido es de ±30-50 µs.
- `bench_physics_zones.tscn` mide las variantes (`variant=`, `n=`, `zones=`, `layout=loose|stacks`,
  `seed=`, `rest_frames=`, `cycles=`, `out=`) y `bench_zone_detection.tscn` mide la detección
  (`m=`, `mode=area|distance|none`). No empiezan por `test_`, así que `comprobar.py --pruebas` no las
  ejecuta.
- Cronómetro propio: el frame completo va del primer `_physics_process` de un frame al del siguiente.
  `Performance.TIME_PHYSICS_PROCESS` no sirve porque es un máximo por segundo.
- Las cifras de esta página salen de la primera versión de estos scripts, el mismo día y con nombres
  en español. Las comprobé de nuevo con los scripts del repositorio en cuatro ejecuciones sueltas
  (Jolt: A, B1s y D con 1000; Godot Physics: A con 200) y en el plan `areas`, y salen las mismas
  dentro del ruido.
