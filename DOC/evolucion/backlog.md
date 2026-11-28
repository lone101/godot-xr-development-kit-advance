# Backlog de necesidades

> **Cuándo leer:** al planificar o al empezar una tarea. Actualízalo al cerrar cada una.
> Estado: `[ ]` pendiente · `[~]` en curso · `[x]` hecha · `[?]` por decidir.

## P0 · Base del fork

- [x] 2026-11-28 · **Fusionar `godotvr/main`** (4 commits: filtros de snap por grupo, callbacks de
  captura, huesos físicos). Sin conflictos; base del fork en GodotVR `605459a`
  ([procedencia](../modificaciones/procedencia-y-remotos.md#historial)).
- [x] 2026-11-28 · **Aplicar P1 y P2** ([parches](../modificaciones/parches-al-nucleo.md)): suelo
  CSG y `null` en la UI. Reproducidos y comprobados sin casco; falta probarlos en el casco.
- [ ] **Enviar los PR de P1 y P2 a GodotVR**: preparados en
  [borradores-pr-upstream.md](../modificaciones/borradores-pr-upstream.md), sin abrir. Lo decide el
  usuario.
- [?] **Identidad del plugin:** `plugin.cfg` (nombre, descripción, autor, versión) y ruta de
  instalación (`addons/godot-xr-development-kit` o una propia). Hay que decidirlo antes de que el
  juego pase a usar el fork.
- [?] **Cómo lo consume el juego:** submódulo de git en `addons/` (recomendado por upstream) o copia
  sincronizada. Con submódulo desaparece `.gxdk-source-commit` y la revisión semanal cambia.

## P1 · Traer la extensión de cuerpo

- [x] 2026-11-28 · **Mover `gxdk_cuerpo_xr` a este repositorio** como módulo propio, sin depender
  del juego: carpeta hermana `body/` ([KIT-03](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)).
  Godot 4.7.2 no detecta un `plugin.cfg` dentro de la carpeta del kit, así que va sin el suyo, con
  el plugin GXDK. Las 9 clases cargan sin errores; falta probarlas con un modelo y en el casco.
- [x] 2026-11-28 · **Idioma de la API:** inglés con prefijo `GXDK`, sin alias
  ([KIT-04](../modificaciones/decisiones.md#decisiones-propias-del-kit-kit-n)). Renombrados en
  [migración del juego](../extension-cuerpo/migracion-del-juego.md).
- [x] 2026-11-28 · Traer `poses/*.tres` y `jugador_xr.tscn` (`body/poses/gxdk_fingers_*.tres` y
  `body/gxdk_avatar_character_body_3d.tscn`, con UID nuevos y rutas del kit).
- [ ] **Migrar el juego** a `body/` ([pasos](../extension-cuerpo/migracion-del-juego.md#pasos-para-que-el-juego-use-el-kit)).
  Depende de cómo lo consuma (P0).
- [ ] Traer las escenas de prueba (`poc/cuerpo_xr`, `poc/colision_manos`) como banco de pruebas
  del kit, con modelos de ejemplo libres de derechos (no los de Mari).

## P2 · Mejoras detectadas

- [ ] **Logo y textos de la pantalla de carga configurables** desde fuera (sustituye a P3).
- [ ] **Carga siempre visible** como opción de `GXDKStaging` (lo que hace `StagingJuego`).
- [ ] **Simulador de escritorio** a partir de `ModoSinCasco`: cámara libre, mandos simulados y
  capturas.
- [ ] **Locomoción a pie** genérica a partir de `LocomocionPie`.
- [ ] **Componente de asa, pomo o tirador** a partir de `TiradorAgarrable` + `encajar_en`.
- [ ] **Calibración de brazo y altura** reutilizable (medición; la UI la pone cada juego).
- [ ] **Ocultar la cabeza** en cuerpo completo por capa de render o máscara, no escalando el hueso
  (manchas en el Quest, DEC-213).
- [ ] Cuerpo completo **en modo sentado** (hoy sale agachado).
- [ ] **Sombra del avatar** con cabeza (cámara de sombras o malla solo para sombras).
- [ ] Orientación de un `PhysicalBone3D` agarrado (TODO upstream en `gxdk_pickup.gd`).
- [ ] `finger_poses` dentro del sistema de overrides (TODO upstream).
- [ ] Convención de **capas de física** documentada y con constantes.

## P3 · Calidad y mantenimiento

- [~] CI propia: checks de upstream (`static_checks.yml`, cabeceras, UIDs) y, más adelante, pruebas
  sin casco. Ya hay versión local: `.claude/skills/gxdk-comprobar/comprobar.py` (cabeceras, LF,
  gdlint y carga en Godot). Falta llevarla a GitHub Actions.
- [ ] **gdlint en rojo por código heredado** (2026-11-28, gdtoolkit 4.5.0): `comprobar.py` revisa todo
  lo que difiere de `origin/main` y encuentra 81 problemas de estilo que ya estaban en GodotVR
  (`gxdk_pickup.gd`, `gxdk_ui_2d_in_3d.gd`…); `gxdk_raycast_body.gd` no se puede analizar por una
  cadena multilínea. El CI de upstream no lo ve porque `static_checks.yml` tiene `if [ -f $file]`
  sin espacio antes de `]` y nunca ejecuta gdlint. Decidir: comparar solo contra los problemas que
  ya había (recomendado, no ensucia las fusiones), limpiar el estilo upstream o enviar el arreglo
  del CI a GodotVR.
- [ ] Revisión periódica de GodotVR adaptada al fork (la del juego, DEC-203, es semanal).
- [ ] Validar en el Quest lo que solo se ha probado sin casco ([decisiones](../modificaciones/decisiones.md#pendiente-de-validar-en-el-casco)).
- [ ] Nota de licencias: MIT del kit y licencias de los modelos de ejemplo.

## Hecho

- [x] 2026-11-28 · Fork creado, clonado y con remotos `origin`, `upstream` y `godotvr`.
- [x] 2026-11-28 · Primera documentación en `DOC/` (arquitectura, características, extensión de
  cuerpo, modificaciones, evolución).
- [x] 2026-11-28 · Skills para modificar el kit en `.claude/skills/` (KIT-02): cambiar el núcleo,
  componente nuevo, portar del juego, sincronizar upstream, comprobar y documentar.
