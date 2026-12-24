#-------------------------------------------------------------------------------
# gxdk_inventory_view_3d_area.gd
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

extends Area3D

## The flat area of a [GXDKInventoryView3D], in front of its tiles' faces: to the laser
## ([GXDKPointer]) and to the fingertip ([GXDKFingertipTouch]) it is a panel of
## [member display_size] centred on this node (its +Z towards the head), and it passes their
## events to the view, which finds the tile under the point.


## Size of the panel (m), set by the view to cover its tiles.
var display_size: Vector2 = Vector2.ONE

var _view: GXDKInventoryView3D


## The view the events go to.
func set_view(view: GXDKInventoryView3D) -> void:
	_view = view


func _xr_pointer_input(event: GXDKPointer.PointerEvent) -> void:
	if _view:
		_view._on_pointer_event(event)
