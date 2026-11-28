#-------------------------------------------------------------------------------
# gxdk_physics_layers.gd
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

class_name GXDKPhysicsLayers
extends Object

## GXDK physics layer convention
##
## Named bit masks for the 3D physics layers used by GXDK, its components and
## the projects built on it. GXDK does not enforce them: they are the values the
## kit's own nodes default to and the ones its tests use. Use them instead of
## magic numbers, for example
## [code]pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK[/code].
## [br][br]
## Layers 1-8 are the ones the player body collides with
## ([constant PLAYER_BODY_MASK], the mask of [code]gxdk_character_body_3d.tscn[/code]),
## so anything the player may walk through must stay out of them.
## Layer 32 is used internally by [GXDK] and must stay free.
## [br][br]
## The layer names to set in the project settings
## ([code]layer_names/3d_physics/layer_n[/code]) are in [constant LAYER_NAMES].


#region Layers
## Layer 1: static world (floors, walls). The player body collides with it.
const WORLD : int = 1 << 0

## Layer 2: bodies the hands can pick up ([GXDKPickup.collision_mask]).
const PICKABLE : int = 1 << 1

## Layers 3-8: free for the project, the player body collides with them.
const PROJECT_SOLID : int = 0b1111_1100

## Layer 19: handles and knobs ([GXDKHandle]). Out of layers 1-8 so the player
## body does not bump into them in a doorway.
const HANDLE : int = 1 << 18

## Layer 20: UI panels hit by [GXDKPointer] (only add it to the pointer mask).
const UI_POINTER : int = 1 << 19

## Layer 21: activation areas around zones ([Area3D] that only monitor the player probe).
const ZONE : int = 1 << 20

## Layer 22: player probe that zone areas monitor (a small body on the player, mask 0).
const PLAYER_PROBE : int = 1 << 21

## Layer 23: inactive (frozen) pickables, out of [constant PICKUP_MASK] so they
## can't be grabbed as static bodies. See the physics zones study (KIT-09).
const INACTIVE : int = 1 << 22

## Layer 32: reserved by [GXDK] for its collision exception checks. Don't use it.
const GXDK_RESERVED : int = 1 << 31
#endregion


#region Masks
## Mask of the player body in [code]gxdk_character_body_3d.tscn[/code] (layers 1-8).
const PLAYER_BODY_MASK : int = 0b1111_1111

## Suggested [GXDKPickup.collision_mask]: pickables and handles (layers 2 and 19).
const PICKUP_MASK : int = PICKABLE | HANDLE

## Names for the project settings, by layer number.
const LAYER_NAMES : Dictionary[int, String] = {
	1: "World",
	2: "Pickable",
	19: "Handle",
	20: "UI Pointer",
	21: "Zone",
	22: "Player Probe",
	23: "Inactive",
	32: "GXDK Reserved",
}
#endregion


#region Public functions
## Bit mask of the physics layer [param layer_number] (1-32).
static func layer(layer_number: int) -> int:
	assert(layer_number >= 1 and layer_number <= 32, "Physics layers go from 1 to 32")
	return 1 << (layer_number - 1)
#endregion
