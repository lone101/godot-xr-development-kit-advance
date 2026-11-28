# Cuerpo completo: `GXDKFullBodyModifier3D`

> **Cuándo leer:** tocas `FULL_BODY` (cabeza, tronco, piernas, pasos).
> **Fuentes:** `body/gxdk_full_body_modifier3d.gd` (308 líneas).

Lo crea `GXDKPlayerAvatar` en `FULL_BODY`, antes de `GXDKArmsModifier3D`. `GXDKPlayerAvatar`
pone la raíz del modelo en el suelo real bajo la cabeza (rayo con `floor_mask`), con la
guiñada del torso y escalado a la altura de ojos. Se accede con
`avatar.get_skeleton().get_node("GXDKFullBodyModifier3D")`.

## Cada frame

1. **Tronco:** la cabeza va a la cámara (los ojos, `eye_offset`, respecto al hueso de la cabeza); las caderas,
   debajo (bajan al agacharse); la columna y el cuello se doblan para llegar. `tilt_share`
   (0,6) es la parte de la inclinación que absorbe la columna y `spine_twist` (0,4), la del giro de la
   cabeza que se reparte por ella.
2. **Piernas:** `GXDKTwoBoneIK` hacia pies plantados (rayo al suelo). Un pie da un paso si se aleja
   más de `step_threshold` (22 cm), si gira más de `foot_turn_threshold` (35°) o si se queda quieto mal
   colocado. Nunca dan el paso los dos a la vez (`step_duration` 0,22 s, `step_height` 7 cm,
   `stance_width` 22 cm, `knee_direction`). Sin suelo (vuelo, caída) cuelgan en reposo.
3. **Cabeza oculta** (`hide_head`) con escala casi cero, para que no tape la vista.

## Problemas conocidos

- **Cabeza aplastada:** escalar la cabeza a 0,001 deja la malla de cabeza y pelo en un punto
  pegado a la cámara. En el Quest provocaba manchas negras en un ojo con sombras. Solución
  aplicada en el juego (DEC-213): un modelo **sin cabeza ni cuello** para primera persona.
  Candidato a mejora: ocultar por máscara de capa de render o por malla, no por escala.
- **Modo sentado:** el cuerpo sale agachado.
- La sombra del avatar sale sin cabeza (por eso `cast_shadows` está apagado por defecto).
- Rodillas dobladas estando de pie: escala o suelo mal. Revisa
  `GXDKPhysicalMovementHandler.player_target_eye_height`, `player_eye_height` y `floor_mask`.
- Pies abiertos: `stance_width`.
