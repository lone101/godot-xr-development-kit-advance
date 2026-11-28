# Pruebas y depuración del cuerpo

> **Cuándo leer:** algo del avatar se ve mal o quieres validar un cambio sin casco.
> **Fuentes:** `poc/cuerpo_xr/`, `poc/colision_manos/` del proyecto consumidor (aún no están en
> este repo).

## Pruebas sin casco (proyecto consumidor)

Siempre con `--xr-mode off` y **sin** `--headless` (hacen capturas):

```powershell
& "C:\GODOT\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" --path . --xr-mode off --resolution 960x720 res://poc/cuerpo_xr/prueba_cuerpo.tscn -- 1 <carpeta> traje
```

| Escena | Qué prueba | Argumentos |
|---|---|---|
| `poc/cuerpo_xr/prueba_cuerpo.tscn` | Los tres modos en cuatro poses (de pie, agachada, cabeza girada, andando), desde fuera y desde los ojos. | `<modo 0\|1\|2> <carpeta> [traje\|calle] [brazo calibrado]` |
| `poc/colision_manos/prueba_dedos_agarre.tscn` | Objetos sobre una mesa con contacto de dedos. | `<modo 1\|2> <traje\|calle> <con\|sin_contacto\|sin_gxdk> [carpeta]` |
| `poc/colision_manos/prueba_dedos_mando.tscn` | Cada estado del mando; `DOS_MANOS=1`, `DEPURA_DEDOS=1`, `MANO_DEL_MANDO=1`. | `<modo 0\|1\|2> <traje\|calle> [carpeta]` |
| `poc/colision_manos/prueba_antebrazo.tscn`, `prueba_manos_stage.tscn` | Colisión de antebrazo y manos con mandos simulados. | |
| `poc/colision_manos/prueba_agarre_hub.tscn` | Tiradores y peluches. | |
| `poc/colision_manos/auditar_agarres.gd` | Inventario de cogibles y sus puntos. | |
| `poc/cuerpo_xr/medir_mano.gd` | Largo de mano y brazo de un modelo. | |

Lo que solo se ve en VR (alineación de la palma, sensación del hombro, pasos) queda pendiente de
validar en el casco.

## Avisos

- Sin casco, el cuerpo de GXDK se hunde unos 19 cm: coloca la cámara en coordenadas del mundo y
  toma el suelo con un rayo.
- `ModificadorBrazosXR` y `ModificadorCuerpoXR` no salen en el inspector; búscalos bajo el esqueleto.
- El editor cachea scripts `@tool`, `.glb` y escenas: reinícialo tras cambios hechos fuera.
- Tras cambiar el `.import` de un `.glb` (material externo), `reimport` puede no rehacerlo: borra su
  `.md5` en `.godot/imported/` y vuelve a escanear.

## Síntomas y causas

| Síntoma | Causa probable | Arreglo |
|---|---|---|
| Pecho deformado u hombro desplazado | El mando queda más lejos de lo que alcanza el brazo. | Baja `desliz_hombro` o sube `estirar_brazo`. |
| Brazos que se estiran al extenderlos | Avatar más corto que el jugador sin calibrar. | Calibra (`largo_brazo_jugador`) o sube `escala_brazos`. |
| Manos gigantes | Escala por brazo con manos grandes en el modelo. | `proporcion_mano`/`largo_mano_jugador`, o `escalar_por_brazo = false` (DEC-213). |
| Brazos largos y finos | Alargado en el tope `alargar_max`. | Igual que el anterior. |
| Palma girada respecto al mando | Marco de palma distinto (¿`alternative_hand_scene`?), o mano sacada del mando. | Revisa `get_marco_palma()` y `get_mano_del_mando()`. |
| Dedos metidos en el objeto | Sin `dedos_tocan` o máscara incorrecta. | Activa `dedos_tocan`; revisa `collision_mask` de la mano. |
| Palma dentro del objeto | `GXDKGrabPoint` genérico en el centro. | Quítalo o usa `PuntoAgarreXR`. |
| Rodillas dobladas de pie | Escala o suelo mal. | `player_target_eye_height`, `altura_ojos_jugador`, `mascara_suelo`. |
| «must be normalized» en el log | Dedos con brazo alargado. | Ya resuelto con `_girar_hueso_global`; si vuelve, revisa el alargado. |
| En el casco no hay brazos | Falta `[editable path="Player"]` en la escena. | Añádelo. |
