#-------------------------------------------------------------------------------
# gxdk_body_measurements.gd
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

@tool
class_name GXDKBodyMeasurements
extends Resource

## GXDK Body Measurements
##
## Medidas del cuerpo del jugador que deja [GXDKBodyCalibration]: altura de los ojos de pie, largo
## del brazo (hombro→muñeca) y envergadura (muñeca a muñeca con los brazos en cruz).[br]
## Es un recurso normal: el juego lo guarda donde quiera, con
## [code]ResourceSaver.save(medidas, "user://cuerpo.tres")[/code] o, si ya tiene un
## [ConfigFile], con [method to_dictionary] y [method from_dictionary].[br]
## No depende del avatar: [method apply_to] pasa las medidas a un [GXDKPlayerAvatar] o a un
## [GXDKPhysicalMovementHandler] si se le da uno, y el juego puede leer las propiedades y usarlas
## como quiera. 0 en una medida = sin medir.


#region Export variables
## Altura de los ojos de pie, sobre el suelo real (m). 0 = sin calibrar.
@export_range(0.0, 2.5, 0.005, "suffix:m") var eye_height := 0.0
## Largo medio del brazo, del hombro a la muñeca (m). Es el que usa
## [member GXDKPlayerAvatar.player_arm_length]. 0 = sin calibrar.
@export_range(0.0, 1.0, 0.005, "suffix:m") var arm_length := 0.0
## Largo del brazo izquierdo, del hombro a la muñeca (m).
@export_range(0.0, 1.0, 0.005, "suffix:m") var left_arm_length := 0.0
## Largo del brazo derecho, del hombro a la muñeca (m).
@export_range(0.0, 1.0, 0.005, "suffix:m") var right_arm_length := 0.0
## Envergadura de muñeca a muñeca con los brazos en cruz (m). La de punta a punta de los dedos es
## esta más dos largos de mano. 0 = no se midió.
@export_range(0.0, 2.5, 0.005, "suffix:m") var arm_span := 0.0
## Ancho de hombros que sale de la envergadura y del brazo (m): [code]arm_span − 2 ×
## arm_length[/code]. 0 = no se midió la envergadura.
@export_range(0.0, 1.0, 0.005, "suffix:m") var shoulder_width := 0.0
## Cuándo se midió (segundos Unix). 0 = nunca.
@export var calibrated_at := 0
#endregion


#region Public functions
## Si tiene altura de ojos y largo de brazo.
func is_calibrated() -> bool:
	return eye_height > 0.0 and arm_length > 0.0


## Vuelve a «sin calibrar».
func clear() -> void:
	eye_height = 0.0
	arm_length = 0.0
	left_arm_length = 0.0
	right_arm_length = 0.0
	arm_span = 0.0
	shoulder_width = 0.0
	calibrated_at = 0
	emit_changed()


## Copia las medidas de [param other].
func copy_from(other: GXDKBodyMeasurements) -> void:
	from_dictionary(other.to_dictionary())


## Las medidas en un diccionario (para un [ConfigFile] o JSON).
func to_dictionary() -> Dictionary:
	return {
		"eye_height": eye_height,
		"arm_length": arm_length,
		"left_arm_length": left_arm_length,
		"right_arm_length": right_arm_length,
		"arm_span": arm_span,
		"shoulder_width": shoulder_width,
		"calibrated_at": calibrated_at,
	}


## Lee las medidas de un diccionario de [method to_dictionary]; las claves que falten quedan a 0.
func from_dictionary(data: Dictionary) -> void:
	eye_height = float(data.get("eye_height", 0.0))
	arm_length = float(data.get("arm_length", 0.0))
	left_arm_length = float(data.get("left_arm_length", 0.0))
	right_arm_length = float(data.get("right_arm_length", 0.0))
	arm_span = float(data.get("arm_span", 0.0))
	shoulder_width = float(data.get("shoulder_width", 0.0))
	calibrated_at = int(data.get("calibrated_at", 0))
	emit_changed()


## Pasa las medidas a [param target] si sabe usarlas y devuelve si lo hizo:[br]
## - [GXDKPlayerAvatar]: [member GXDKPlayerAvatar.player_arm_length] y
##   [member GXDKPlayerAvatar.player_eye_height];[br]
## - [GXDKPhysicalMovementHandler]: [member GXDKPhysicalMovementHandler.player_target_eye_height]
##   (solo tiene sentido jugando de pie: sentado, el juego deja ahí 0).[br]
## Sin calibrar, deja 0 en las propiedades del avatar (usa sus valores por defecto) y no toca el
## [GXDKPhysicalMovementHandler].
func apply_to(target: Object) -> bool:
	if target is GXDKPlayerAvatar:
		var avatar := target as GXDKPlayerAvatar
		if not is_equal_approx(avatar.player_arm_length, arm_length):
			avatar.player_arm_length = arm_length
		avatar.player_eye_height = eye_height
		return true
	if target is GXDKPhysicalMovementHandler:
		if eye_height > 0.0:
			(target as GXDKPhysicalMovementHandler).player_target_eye_height = eye_height
		return true
	return false
#endregion
