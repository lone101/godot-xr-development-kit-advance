# Pruebas — índice

Banco de pruebas sin casco del kit: escenas en `tests/` que montan el jugador con un maniquí de
ejemplo, simulan los mandos y dicen `OK` o `FALLO`. Viene de `poc/cuerpo_xr` y
`poc/colision_manos` del juego (KIT-05). También prueba las opciones de pantalla de carga de
`GXDKStaging` (P4 y P5), el simulador de escritorio (`GXDKDesktopSimulator`, KIT-07) y la
locomoción a pie (`GXDKWalkMovement`, KIT-08). En `tests/bench/` hay medidas de rendimiento, que
no son pruebas: activar las físicas por zonas (KIT-09).

| Fichero | Contenido | Léelo si… |
|---|---|---|
| [banco-de-pruebas.md](banco-de-pruebas.md) | Dónde están las pruebas, cómo se lanzan, qué comprueba cada una, resultados y lo que queda para el casco. | Vas a probar un cambio sin casco o a añadir una prueba. |
| [medidas-fisica-por-zonas.md](medidas-fisica-por-zonas.md) | Estudio con medidas (KIT-09): activar las físicas de los agarrables por zonas no compensa con Jolt. Coste de cuerpos dormidos y despiertos, picos de cada variante, escala al Quest, riesgos y cómo repetirlo con `tests/bench/`. | Quieres congelar o desactivar objetos para ahorrar CPU, o medir el coste de la física. |
| [modelos-y-licencias.md](modelos-y-licencias.md) | Origen, prompt, coste, procesado y licencia del maniquí de ejemplo, y licencia del kit. | Vas a cambiar o regenerar un modelo de ejemplo, o a redistribuir el kit. |
