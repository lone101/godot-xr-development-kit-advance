# Cuerpo completo: `GXDKFullBodyModifier3D`

> **Cuándo leer:** tocas `FULL_BODY` (cabeza, tronco, piernas, pasos).
> **Fuentes:** `body/gxdk_full_body_modifier3d.gd`, `body/gxdk_head_mesh_splitter.gd` y
> `GXDKPlayerAvatar._hide_head()`; KIT-13.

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
El modificador no toca la escala de la cabeza: la oculta `GXDKPlayerAvatar` al montar el modelo.

## Cabeza oculta (KIT-13)

Con `GXDKPlayerAvatar.hide_head` (por defecto), al montar `FULL_BODY` `GXDKHeadMeshSplitter`
parte cada malla con piel del modelo:

1. Huesos ocultos: la cabeza y todo lo que cuelga de ella (ojos, mandíbula, pelo) y, con
   `hide_neck` (por defecto), el cuello: corte al ras de los hombros, como el modelo recortado de
   DEC-213.
2. Un triángulo es de la cabeza si sus tres vértices pesan de media al menos `head_cut_weight`
   (0,5) en esos huesos. Bajarlo se lleva más piel del cuello.
3. La cabeza queda en un `MeshInstance3D` hermano (`<malla>Head`) con la misma piel y el mismo
   esqueleto, y el cuerpo conserva el resto. Las mallas que son todo cabeza (pelo, ojos) y lo que
   cuelga de un `BoneAttachment3D` de un hueso oculto (gafas, gorros) se ocultan enteras, sin
   partir.
4. Las geometrías de la cabeza se apagan (`visible = false`): ni la cámara XR ni ninguna otra las
   dibuja. `get_head_meshes()` las devuelve.

El hueso de la cabeza sigue a la cámara sin escalar, así que no queda malla aplastada junto a los
ojos. El reparto se hace una vez por malla y se guarda: 30 ms en el PC con el maniquí de 11.000
vértices (unos 100 ms estimados en el Quest, al montar el avatar). Apagada, la cabeza no se dibuja.
Si el modelo no tiene malla con peso en la cabeza, avisa y no oculta nada.

Probado sin casco en `tests/test_full_body`: cabeza de 4.197 triángulos aparte, ninguno en el
cuerpo, hueso a escala 1 y a 13 cm de la cámara. **Pendiente del Quest:** que desaparezcan las
manchas negras del ojo con sombras.

## Problemas conocidos

- **Cabeza aplastada (resuelto, KIT-13):** escalar la cabeza a 0,001 dejaba la malla de cabeza y
  pelo en un punto pegado a la cámara; en el Quest daba manchas negras en un ojo con sombras. El
  juego lo resolvió con un modelo sin cabeza ni cuello (DEC-213); el kit ya no escala el hueso,
  separa la malla. Un modelo recortado como el del juego sigue valiendo: no hay cabeza que separar
  y solo avisa.
- **Espejos:** la cabeza apagada tampoco se ve en un espejo ni en la cámara del espectador. Si un
  juego lo necesita, la misma malla separada puede ir a una capa de render que la `XRCamera3D` no
  vea (variante descartada por ahora en KIT-13).
- **Modo sentado:** el cuerpo sale agachado.
- La sombra del avatar sale sin cabeza (por eso `cast_shadows` está apagado por defecto).
- Rodillas dobladas estando de pie: escala o suelo mal. Revisa
  `GXDKPhysicalMovementHandler.player_target_eye_height`, `player_eye_height` y `floor_mask`.
- Pies abiertos: `stance_width`.
