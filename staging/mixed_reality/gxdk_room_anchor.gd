#-------------------------------------------------------------------------------
# gxdk_room_anchor.gd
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

class_name GXDKRoomAnchor
extends RefCounted


## A spatial anchor in the real room
##
## A point fixed to the player's real room, as [GXDKRoom] reports it: the
## runtime keeps it in place while it refines its map of the room, and can keep
## it between sessions (persistent anchors). Created with
## [method GXDKRoom.create_anchor], or found by the runtime. Without a runtime
## that supports spatial anchors (on the desktop or in the test bench) it is a
## local anchor: a fixed transform that lives while the [GXDKRoom] does.


#region Public variables
## Unique name of the anchor (the [XRServer] tracker's name, or a
## [code]gxdk_anchor_n[/code] name for a local anchor).
var id : StringName

## Position and orientation of the anchor in the [GXDKRoom]'s space.
var transform : Transform3D = Transform3D()

## UUID the runtime gave the anchor when it was persisted, or empty.
var uuid : String = ""

## True if the anchor was asked to persist between sessions.
var persistent : bool = false

## The [XRServer] tracker of the anchor, or null for a local anchor.
var tracker : XRPositionalTracker
#endregion


#region Public functions
## Returns true if the anchor only exists in the kit (there was no runtime
## support for spatial anchors when it was created).
func is_local() -> bool:
	return tracker == null
#endregion
