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
3. **Sentado** (`seated`, lo pone `GXDKPlayerAvatar` según `posture`): caderas en el asiento y
   piernas dobladas delante ([sentado](#sentado-kit-14)).

El modificador no toca la escala de la cabeza: la oculta `GXDKPlayerAvatar` al montar el modelo.

## Sentado (KIT-14)

Sin postura, al bajar la cabeza el cuerpo de pie baja las caderas y dobla las rodillas: con el
jugador en una silla salía agachado. `GXDKPlayerAvatar.posture` lo decide:

| `posture` | Qué hace |
|---|---|
| `STANDING` (0, por defecto) | Como antes: de pie, se agacha al bajar la cabeza. |
| `SEATED` (1) | Siempre sentado: el juego lo sabe (menú «jugar sentado»). |
| `AUTO` (2) | Se sienta cuando los ojos se quedan `seated_detect_time` (1,5 s) entre `seated_min_ratio` (0,55) y `seated_eye_ratio` (0,85) de la altura de pie, y se levanta al salir de ahí (con 0,05 de margen). |

- **Altura de pie** para `AUTO`: `player_eye_height` (la calibrada, que pone
  `GXDKBodyMeasurements.apply_to()`, [calibración](calibracion.md)), si no la que fuerza
  `GXDKPhysicalMovementHandler.player_target_eye_height`, si no la máxima medida de pie. Si GXDK
  sube al jugador a esa altura al recentrar sentado, la cámara queda de pie y el cuerpo también.
- **Agacharse un momento** no sienta (hace falta el tiempo); agacharse a fondo (por debajo de
  0,55) tampoco. Una persona de rodillas más de 1,5 s sale sentada: no se distingue solo con la
  cabeza.
- **Asiento:** las caderas van a la altura del tronco erguido bajo la cabeza (la más alta desde
  que se sentó, así que inclinarse no las baja), entre 0,7 y 1,6 veces la altura de las rodillas
  en reposo; o a `seat_height` (m) si es > 0. Se deslizan hasta `seat_slide` (12 cm) para que la
  cabeza llegue a la cámara y solo suben (medio de pie), nunca bajan del asiento. La columna hace
  el resto: inclinarse dobla el tronco.
- **Silla fija:** el avatar guarda el asiento en el espacio del `XROrigin3D` (GXDK mueve el cuerpo
  del jugador bajo la cabeza) y solo lo mueve si la cabeza se aleja más de
  `seat_recenter_distance` (45 cm).
- **Piernas:** muslo hacia delante desde la cadera, rodillas separadas `seated_knee_width`
  (24 cm) y pie en el suelo (rayo) `seated_foot_forward` (6 cm) por delante de la rodilla. Al
  levantarse, los pies se vuelven a plantar.
- Señal `seated_changed(seated)` e `is_seated()` en el avatar.

Probado sin casco en `tests/test_full_body` con el maniquí y 1,6 m de pie: con los ojos a 1,18 m,
`STANDING` da muslos a 30° (agachado) y `AUTO` se sienta a los 1,5 s con caderas a 0,56 m, muslos a
7° de la horizontal, rodillas 35 cm delante y tobillos en el suelo; inclinado 25 cm hacia delante
el asiento no se mueve; de pie otra vez se levanta. **Pendiente del Quest:** las proporciones con
gente y sillas reales, y si 0,85 y 1,5 s distinguen bien sentarse de agacharse.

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
4. Sin sombras (`cast_shadows = false`, por defecto) las geometrías de la cabeza se apagan
   (`visible = false`). Con sombras quedan **solo para sombras**
   (`SHADOW_CASTING_SETTING_SHADOWS_ONLY`): ninguna cámara las dibuja, pero la sombra del avatar
   tiene cabeza. `get_head_meshes()` las devuelve.

El hueso de la cabeza sigue a la cámara sin escalar, así que no queda malla aplastada junto a los
ojos. El reparto se hace una vez por malla y se guarda: 30 ms en el PC con el maniquí de 11.000
vértices (unos 100 ms estimados en el Quest, al montar el avatar). Apagada, la cabeza no se dibuja.
Si el modelo no tiene malla con peso en la cabeza, avisa y no oculta nada.

Probado sin casco en `tests/test_full_body`: cabeza de 4.197 triángulos aparte, ninguno en el
cuerpo, hueso a escala 1 y a 13 cm de la cámara; con `cast_shadows`, cabeza en `SHADOWS_ONLY` y
cuerpo con sombra, y la sombra en el suelo con cabeza (capturas con el renderer Mobile).
**Pendiente del Quest:** que desaparezcan las manchas negras del ojo con sombras, ahora con la
cabeza en el pase de sombras justo sobre la cámara.

## Problemas conocidos

- **Cabeza aplastada (resuelto, KIT-13):** escalar la cabeza a 0,001 dejaba la malla de cabeza y
  pelo en un punto pegado a la cámara; en el Quest daba manchas negras en un ojo con sombras. El
  juego lo resolvió con un modelo sin cabeza ni cuello (DEC-213); el kit ya no escala el hueso,
  separa la malla. Un modelo recortado como el del juego sigue valiendo: no hay cabeza que separar
  y solo avisa.
- **Espejos:** la cabeza apagada tampoco se ve en un espejo ni en la cámara del espectador (se ve
  el hueco del cuello desde arriba). Si un
  juego lo necesita, la misma malla separada puede ir a una capa de render que la `XRCamera3D` no
  vea (variante descartada por ahora en KIT-13).
- **Modo sentado (resuelto, KIT-14):** con `posture = STANDING` el cuerpo sigue saliendo agachado
  en una silla; usa `SEATED` o `AUTO` ([sentado](#sentado-kit-14)).
- **Sombra sin cabeza (resuelto, KIT-13):** con `cast_shadows` la cabeza separada proyecta sombra
  sin verse (`SHADOWS_ONLY`). `cast_shadows` sigue apagado por defecto por el coste del pase de
  sombras en el Quest; se puede cambiar en juego.
- Rodillas dobladas estando de pie: escala o suelo mal. Revisa
  `GXDKPhysicalMovementHandler.player_target_eye_height`, `player_eye_height` y `floor_mask`.
- Pies abiertos: `stance_width`.
