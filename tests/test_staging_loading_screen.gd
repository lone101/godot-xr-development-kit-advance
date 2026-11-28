#-------------------------------------------------------------------------------
# test_staging_loading_screen.gd
#-------------------------------------------------------------------------------
# MIT License
#
# Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#-------------------------------------------------------------------------------

extends Node3D

## Prueba sin casco de las opciones de pantalla de carga de [GXDKStaging] (parches P4 y P5):
## [br]1. Por defecto, la pantalla de carga conserva su logo y su texto, y al recargar una stage
## que ya está en caché no sale.
## [br]2. Con [member GXDKStaging.loading_screen_logo] y
## [member GXDKStaging.loading_screen_continue_text] puestos en juego, la pantalla los usa.
## [br]3. Con [member GXDKStaging.always_show_loading_screen] sale también con la stage en caché,
## dura al menos [member GXDKStaging.minimum_loading_screen_time] y la stage se instancia con
## ella a la vista.
## [br]4. Las mismas opciones puestas antes de entrar en el árbol (como en [code]main.tscn[/code])
## llegan a la pantalla de carga.
## Uso: [code]res://tests/test_staging_loading_screen.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const Stage := preload("res://tests/gxdk_test_stage.gd")
const STAGING_SCENE := "res://addons/godot-xr-development-kit/staging/gxdk_staging.tscn"
const STAGE_SCENE := "res://tests/gxdk_test_stage.tscn"
const KIT_ICON := "res://addons/godot-xr-development-kit/icon.png"
const DEFAULT_TEXT := "Hold trigger to continue"
const CUSTOM_TEXT := "Mantén el gatillo para seguir"
## Tiempo mínimo de pantalla de carga que se pide en la prueba 3.
const MIN_TIME := 1.5
## Duración del fundido a negro de GXDKStaging, que va después del tiempo mínimo.
const FADE_TIME := 1.0
## Margen de los tiempos, en segundos.
const TOLERANCE := 0.1
## Tiempo máximo de un cambio de escena antes de darlo por colgado.
const TIMEOUT_MSEC := 20000

var _failures: Array[String] = []
var _staging: GXDKStaging
var _screen: GXDKLoadingScreen
var _shown_count: int = 0
var _shown_msec: int = 0
var _hidden_msec: int = 0


func _ready() -> void:
	await _test_defaults()
	await _test_runtime_options()
	await _test_options_before_ready()
	Bench.finish(get_tree(), "staging_loading_screen", _failures)


# 1. Valores por defecto: el comportamiento de GXDK de siempre.
func _test_defaults() -> void:
	await _make_staging({})
	if _screen.spinning_logo == null or _screen.spinning_logo.resource_path != KIT_ICON:
		_failures.append("por defecto: el logo no es el icono del kit")
	if _screen.press_to_continue_text != DEFAULT_TEXT:
		_failures.append("por defecto: el texto es «%s»" % _screen.press_to_continue_text)

	# Primera carga: sale la pantalla (hay que pulsar para continuar).
	await _wait_scene_change("primera carga")
	if _shown_count != 1:
		_failures.append("primera carga: la pantalla de carga salió %d veces" % _shown_count)

	# Recarga de una stage en caché: GXDK no enseña la pantalla.
	_shown_count = 0
	_staging._current_scene.reset_scene()
	await _wait_scene_change("recarga por defecto")
	print("Por defecto, recarga en caché: pantalla de carga %d veces" % _shown_count)
	if _shown_count != 0:
		_failures.append("por defecto: la pantalla de carga sale con la stage en caché")


# 2 y 3. Opciones puestas con la staging ya en marcha.
func _test_runtime_options() -> void:
	var logo := _make_logo()
	_staging.loading_screen_logo = logo
	_staging.loading_screen_continue_text = CUSTOM_TEXT
	_check_custom_screen("en juego", logo)

	_staging.always_show_loading_screen = true
	_staging.minimum_loading_screen_time = MIN_TIME
	_shown_count = 0
	_hidden_msec = 0
	_staging._current_scene.reset_scene()
	await _wait_scene_change("recarga siempre visible")
	var visible_time := (_hidden_msec - _shown_msec) / 1000.0
	var created_after := (Stage.created_msec - _shown_msec) / 1000.0
	print("Siempre visible: pantalla %d veces, %.2f s a la vista; stage instanciada a %.2f s" % [
		_shown_count, visible_time, created_after])
	if _shown_count != 1:
		_failures.append("siempre visible: la pantalla de carga salió %d veces" % _shown_count)
	elif visible_time < MIN_TIME + FADE_TIME - TOLERANCE:
		_failures.append("siempre visible: la pantalla duró %.2f s (mínimo %.1f + fundido)" % [
			visible_time, MIN_TIME])
	if Stage.created_msec < _shown_msec or Stage.created_msec > _hidden_msec:
		_failures.append("siempre visible: la stage no se instanció con la pantalla a la vista")
	await _free_staging()


# 4. Opciones puestas antes de añadir la staging al árbol.
func _test_options_before_ready() -> void:
	var logo := _make_logo()
	await _make_staging({
		"loading_screen_logo": logo,
		"loading_screen_continue_text": CUSTOM_TEXT,
		"always_show_loading_screen": true,
	})
	_check_custom_screen("antes de entrar", logo)
	await _wait_scene_change("carga con opciones previas")
	await _free_staging()


func _check_custom_screen(when: String, logo: Texture2D) -> void:
	if _screen.spinning_logo != logo:
		_failures.append("%s: la pantalla no usa el logo nuevo" % when)
	if _screen.press_to_continue_text != CUSTOM_TEXT:
		_failures.append("%s: el texto es «%s»" % [when, _screen.press_to_continue_text])
	var label: Label3D = _screen.get_node("PressToContinue")
	if label.text != CUSTOM_TEXT:
		_failures.append("%s: el Label3D dice «%s»" % [when, label.text])


# Crea la staging de GXDK con la stage de prueba y las propiedades de [param options], puestas
# antes de añadirla al árbol, y espera a que arranque su primera carga.
func _make_staging(options: Dictionary) -> void:
	_staging = (load(STAGING_SCENE) as PackedScene).instantiate()
	_staging.main_scene = STAGE_SCENE
	for property: String in options:
		_staging.set(property, options[property])
	_shown_count = 0
	_staging.showing_loading_screen.connect(_on_showing_loading_screen)
	add_child(_staging)
	_screen = _staging.get_node("LoadingScreen")
	_screen.visibility_changed.connect(_on_loading_screen_visibility_changed)
	# load_scene() se llama en diferido desde _ready().
	await get_tree().process_frame


func _free_staging() -> void:
	_staging.queue_free()
	await get_tree().process_frame
	_staging = null
	_screen = null


# Espera a que termine el cambio de escena en curso, pulsando «continuar» si lo pide.
func _wait_scene_change(what: String) -> void:
	var start := Time.get_ticks_msec()
	await get_tree().process_frame
	while _staging._is_loading:
		if _screen.enable_press_to_continue and _screen._hold_button.enabled:
			_screen._on_hold_button_pressed()
		if Time.get_ticks_msec() - start > TIMEOUT_MSEC:
			_failures.append("%s: el cambio de escena no termina" % what)
			return
		await get_tree().process_frame


func _make_logo() -> Texture2D:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 0.5, 0.0))
	return ImageTexture.create_from_image(image)


func _on_showing_loading_screen() -> void:
	_shown_count += 1
	_shown_msec = Time.get_ticks_msec()


func _on_loading_screen_visibility_changed() -> void:
	if _screen and not _screen.visible:
		_hidden_msec = Time.get_ticks_msec()
