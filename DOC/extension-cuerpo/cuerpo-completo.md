# Cuerpo completo: `ModificadorCuerpoXR`

> **Cuándo leer:** tocas `CUERPO_COMPLETO` (cabeza, tronco, piernas, pasos).
> **Fuentes:** `addons/gxdk_cuerpo_xr/modificador_cuerpo_xr.gd` (249 líneas).

Lo crea `CuerpoJugadorXR` en `CUERPO_COMPLETO`, antes de `ModificadorBrazosXR`. `CuerpoJugadorXR`
pone la raíz del modelo en el suelo real bajo la cabeza (rayo con `mascara_suelo`), con la
guiñada del torso y escalado a la altura de ojos. Se accede con
`cuerpo.get_esqueleto().get_node("ModificadorCuerpoXR")`.

## Cada frame

1. **Tronco:** la cabeza va a la cámara (los `ojos` respecto al hueso de la cabeza); las caderas,
   debajo (bajan al agacharse); la columna y el cuello se doblan para llegar. `reparto_inclinacion`
   (0,6) es la parte de la inclinación que absorbe la columna y `giro_columna` (0,4), la del giro de la
   cabeza que se reparte por ella.
2. **Piernas:** `IKDosHuesos` hacia pies plantados (rayo al suelo). Un pie da un paso si se aleja
   más de `umbral_paso` (22 cm), si gira más de `umbral_giro_pie` (35°) o si se queda quieto mal
   colocado. Nunca dan el paso los dos a la vez (`duracion_paso` 0,22 s, `altura_paso` 7 cm,
   `ancho_pies` 22 cm, `direccion_rodilla`). Sin suelo (vuelo, caída) cuelgan en reposo.
3. **Cabeza oculta** (`ocultar_cabeza`) con escala casi cero, para que no tape la vista.

## Problemas conocidos

- **Cabeza aplastada:** escalar la cabeza a 0,001 deja la malla de cabeza y pelo en un punto
  pegado a la cámara. En el Quest provocaba manchas negras en un ojo con sombras. Solución
  aplicada en el juego (DEC-213): un modelo **sin cabeza ni cuello** para primera persona.
  Candidato a mejora: ocultar por máscara de capa de render o por malla, no por escala.
- **Modo sentado:** el cuerpo sale agachado.
- La sombra del avatar sale sin cabeza (por eso `proyectar_sombra` está apagado por defecto).
- Rodillas dobladas estando de pie: escala o suelo mal. Revisa
  `GXDKPhysicalMovementHandler.player_target_eye_height`, `altura_ojos_jugador` y `mascara_suelo`.
- Pies abiertos: `ancho_pies`.
