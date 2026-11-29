---
name: gxdk-sin-casco
description: Probar un juego hecho con GXDK Advance sin casco de VR — el simulador de escritorio GXDKDesktopSimulator (autoload; cabeza y mandos con teclado y ratón, gatillo y agarre analógicos, toques y proximidad, cámara libre, capturas), lanzar Godot sin OpenXR, y montar un banco de pruebas propio del juego que se ejecute sin ventana y diga OK o FALLO. Úsala para jugar o depurar en el PC sin el Quest, automatizar una prueba de agarre, locomoción o UI, sacar capturas, o cuando sale «Couldn't locate head tracker» o el aviso de casco no conectado.
---

# Probar sin casco

Rutas desde la raíz del juego: el kit está en `addons/godot-xr-development-kit/` (abajo,
`<kit>`). Lee `<kit>/DOC/caracteristicas/simulador-de-escritorio.md` (controles completos y API).
Lo que solo se ve en el casco (comodidad, tirones, sombras) hay que comprobarlo en el Quest:
dilo en el resultado.

## Simulador de escritorio

1. **Autoload** (recomendado): ruta `res://addons/godot-xr-development-kit/debug/gxdk_desktop_simulator.gd`,
   nombre `GXDKDesktopSimulator`. Así se crea antes que el jugador y sigue entre escenas.
2. `activation = AUTO` (por defecto): solo se activa si no hay ninguna interfaz XR inicializada,
   así que en el Quest no estorba. En la línea de órdenes, `--gxdk-desktop` lo fuerza y
   `--gxdk-no-desktop` lo apaga.
3. Lanza Godot con `--xr-mode off` (o apaga `xr/openxr/enabled`) para que OpenXR no avise de que
   no hay casco.
4. Controles básicos: el ratón mueve la mano activa, botón derecho + ratón para mirar, clic
   izquierdo = gatillo, `G` = agarre fijo, `Tab` cambia de mano, `W A S D` y flechas = sticks,
   `C` agacharse, `F2` cámara libre y `F12` captura. `F1` muestra la ayuda en pantalla.

## Banco de pruebas del juego

El kit trae el suyo en `<kit>/tests/`, pero no se importa en el juego (`.gdignore`). Úsalo como
modelo (`<kit>/DOC/pruebas/banco-de-pruebas.md`) y haz el del juego en su propia carpeta:

1. Una escena por prueba (`test_<cosa>.tscn`) con un script que monte lo mínimo: luz, suelo, el
   jugador del juego y `GXDKDesktopSimulator.new()` añadido **antes** que el jugador.
2. Mueve las manos con la API del simulador: `set_hand_global_transform(GXDKDesktopSimulator.RIGHT, pose)`,
   `set_grip_locked(hand, true)`, `set_hand_input(hand, &"trigger", 1.0)`, `look_at_point(p)`,
   `capture_screenshot(path)`. También puedes mandar teclas con `Input.parse_input_event()`.
   Espera frames de física (`await get_tree().physics_frame`) entre pasos: acerca la mano despacio
   en vez de teletransportarla dentro de un objeto.
3. Comprueba el resultado (por ejemplo, `GXDKPickup.picked_up_by(body)`), imprime `OK <nombre>` o
   `FALLO <nombre>: <motivo>` y termina con `get_tree().quit(0)` o `quit(1)`.
4. Ejecútala sin ventana:
   ```powershell
   & "<ruta>\Godot_v4.7.2-stable_win64_console.exe" --headless --xr-mode off --path . res://tests/test_<cosa>.tscn
   ```
   Para capturas, sin `--headless`. Una prueba falla si sale con código distinto de 0, si no
   imprime `OK` o si el log tiene un `SCRIPT ERROR`.

## Errores habituales

- **«GXDK: Couldn't locate head tracker!»** sin casco: normal si el simulador se crea después del
  jugador. Como autoload no pasa.
- **Con `ALWAYS` y el visor puesto**, el visor y el simulador se pisan. Úsalo solo para depurar.
- **Una UI de escritorio del juego que consume el evento** tiene prioridad: el simulador lee en
  `_unhandled_input()`.
- **La mano física se queda fuera del objeto en una prueba de agarre:** el mando entró en el
  objeto, o la mano choca con otra cosa (el borde de la mesa). Al coger, GXDK guarda esa
  diferencia.
