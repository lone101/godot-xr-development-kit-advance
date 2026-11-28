#-------------------------------------------------------------------------------
# gxdk_bone_profile.gd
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
class_name GXDKBoneProfile
extends Resource

## GXDK Bone Profile
##
## Qué hueso del esqueleto hace cada papel del cuerpo (DEC-108).
##
## Lo usan [GXDKArmsModifier3D] y [GXDKFullBodyModifier3D] para trabajar con cualquier
## humanoide. Sin perfil (o con [member bone_names] vacío) los huesos se detectan solos: se
## prueban las convenciones conocidas (humanoide de Godot, VRM / J_Bip_* y Mixamo con cualquier
## prefijo "algo:") y gana la que más huesos encuentra. [member bone_names] sobrescribe papeles
## sueltos: clave = papel (ver [constant CENTER_ROLES] y [constant SIDE_ROLES]; los de lado llevan
## "_l" o "_r", p. ej. "hand_l"), valor = nombre del hueso.


#region Constants
## Papeles del tronco.
const CENTER_ROLES := ["hips", "spine", "chest", "upper_chest", "neck", "head"]
## Papeles de cada lado, con sufijo "_l" o "_r".
const SIDE_ROLES := ["shoulder", "upper_arm", "lower_arm", "hand", "upper_leg", "lower_leg",
	"foot", "toes"]
## Los dedos son cadenas de 3 huesos (base, medio, punta): "index_l1", "index_l2", "index_l3"...
const FINGERS := ["thumb", "index", "middle", "ring", "little"]

## {L} = lado en la convención ("Left"/"Right", "L"/"R").
const CONVENTIONS := {
	"godot": {
		"sides": ["Left", "Right"],
		"hips": "Hips", "spine": "Spine", "chest": "Chest", "upper_chest": "UpperChest",
		"neck": "Neck", "head": "Head",
		"shoulder": "{L}Shoulder", "upper_arm": "{L}UpperArm", "lower_arm": "{L}LowerArm",
		"hand": "{L}Hand", "upper_leg": "{L}UpperLeg", "lower_leg": "{L}LowerLeg",
		"foot": "{L}Foot", "toes": "{L}Toes",
		"thumb": ["{L}ThumbMetacarpal", "{L}ThumbProximal", "{L}ThumbDistal"],
		"index": ["{L}IndexProximal", "{L}IndexIntermediate", "{L}IndexDistal"],
		"middle": ["{L}MiddleProximal", "{L}MiddleIntermediate", "{L}MiddleDistal"],
		"ring": ["{L}RingProximal", "{L}RingIntermediate", "{L}RingDistal"],
		"little": ["{L}LittleProximal", "{L}LittleIntermediate", "{L}LittleDistal"],
	},
	"vrm": {
		"sides": ["L", "R"],
		"hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_Chest",
		"upper_chest": "J_Bip_C_UpperChest", "neck": "J_Bip_C_Neck", "head": "J_Bip_C_Head",
		"shoulder": "J_Bip_{L}_Shoulder", "upper_arm": "J_Bip_{L}_UpperArm",
		"lower_arm": "J_Bip_{L}_LowerArm", "hand": "J_Bip_{L}_Hand",
		"upper_leg": "J_Bip_{L}_UpperLeg", "lower_leg": "J_Bip_{L}_LowerLeg",
		"foot": "J_Bip_{L}_Foot", "toes": "J_Bip_{L}_ToeBase",
		"thumb": ["J_Bip_{L}_Thumb1", "J_Bip_{L}_Thumb2", "J_Bip_{L}_Thumb3"],
		"index": ["J_Bip_{L}_Index1", "J_Bip_{L}_Index2", "J_Bip_{L}_Index3"],
		"middle": ["J_Bip_{L}_Middle1", "J_Bip_{L}_Middle2", "J_Bip_{L}_Middle3"],
		"ring": ["J_Bip_{L}_Ring1", "J_Bip_{L}_Ring2", "J_Bip_{L}_Ring3"],
		"little": ["J_Bip_{L}_Little1", "J_Bip_{L}_Little2", "J_Bip_{L}_Little3"],
	},
	"mixamo": {
		"sides": ["Left", "Right"],
		"hips": "Hips", "spine": "Spine", "chest": "Spine1", "upper_chest": "Spine2",
		"neck": "Neck", "head": "Head",
		"shoulder": "{L}Shoulder", "upper_arm": "{L}Arm", "lower_arm": "{L}ForeArm",
		"hand": "{L}Hand", "upper_leg": "{L}UpLeg", "lower_leg": "{L}Leg",
		"foot": "{L}Foot", "toes": "{L}ToeBase",
		"thumb": ["{L}HandThumb1", "{L}HandThumb2", "{L}HandThumb3"],
		"index": ["{L}HandIndex1", "{L}HandIndex2", "{L}HandIndex3"],
		"middle": ["{L}HandMiddle1", "{L}HandMiddle2", "{L}HandMiddle3"],
		"ring": ["{L}HandRing1", "{L}HandRing2", "{L}HandRing3"],
		"little": ["{L}HandPinky1", "{L}HandPinky2", "{L}HandPinky3"],
	},
}
#endregion


#region Export variables
## Sobrescrituras papel -> nombre de hueso (ver la descripción de la clase).
@export var bone_names: Dictionary[String, String] = {}
#endregion


#region Public functions
## Devuelve papel -> índice de hueso (solo los encontrados). Papeles de lado con "_l"/"_r";
## dedos con "_l1".."_l3" / "_r1".."_r3".
func resolve(skel: Skeleton3D) -> Dictionary:
	return GXDKBoneProfile.detect(skel, bone_names)


## Como [method resolve], sin perfil: solo las convenciones conocidas y [param overrides].
static func detect(skel: Skeleton3D, overrides: Dictionary = {}) -> Dictionary:
	var best := {}
	for convention: String in CONVENTIONS:
		var r := _apply(skel, CONVENTIONS[convention])
		if r.size() > best.size():
			best = r
	for role: String in overrides:
		var i := find_bone(skel, overrides[role])
		if i >= 0:
			best[role] = i
	return best


## [method Skeleton3D.find_bone] que además acepta prefijos tipo "mixamorig:" o "Armature_".
static func find_bone(skel: Skeleton3D, bone_name: String) -> int:
	var i := skel.find_bone(bone_name)
	if i >= 0:
		return i
	for j in skel.get_bone_count():
		var n := skel.get_bone_name(j)
		if n.ends_with(":" + bone_name) or n.ends_with("_" + bone_name):
			return j
	return -1
#endregion


#region Private functions
static func _apply(skel: Skeleton3D, convention: Dictionary) -> Dictionary:
	var r := {}
	for role: String in CENTER_ROLES:
		var i := find_bone(skel, convention[role])
		if i >= 0:
			r[role] = i
	for s in 2:
		var side: String = convention.sides[s]
		var suffix := "_l" if s == 0 else "_r"
		for role: String in SIDE_ROLES:
			var i := find_bone(skel, String(convention[role]).replace("{L}", side))
			if i >= 0:
				r[role + suffix] = i
		for finger: String in FINGERS:
			var chain: Array = convention[finger]
			for k in chain.size():
				var i := find_bone(skel, String(chain[k]).replace("{L}", side))
				if i >= 0:
					r["%s%s%d" % [finger, suffix, k + 1]] = i
	return r
#endregion
