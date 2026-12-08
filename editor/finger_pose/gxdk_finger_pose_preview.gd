#-------------------------------------------------------------------------------
# gxdk_finger_pose_preview.gd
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
extends SkeletonModifier3D

## Editor only: the live preview of the "GXDK Finger Poses" dock.
##
## The dock adds it as an internal child of the shown skeleton (nothing is saved in the scene,
## and the modifiers' poses are not stored in the skeleton) and every frame it poses the
## [member sides] of that skeleton with the dock's rig, that is, with the game's code
## ([code]gxdk_finger_pose_rig.gd[/code]).


#region Public variables
## The dock's rig ([code]gxdk_finger_pose_rig.gd[/code]).
var rig: RefCounted
## Sides of this skeleton it poses (0 left, 1 right).
var sides: Array[int] = []
## Closure of each finger (finger -> 0..1).
var closures := {}
## Weight of the grab pose.
var held := 0.0
#endregion


#region Private functions
func _process_modification() -> void:
	var skel := get_skeleton()
	if rig == null or skel == null or not rig.is_valid():
		return
	for s in sides:
		if rig.get_skeleton(s) == skel:
			rig.evaluate(s, closures, held, skel)
#endregion
