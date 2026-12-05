#-------------------------------------------------------------------------------
# gxdk_inventory_view_style.gd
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
class_name GXDKInventoryViewStyle
extends Resource

## The look of a [GXDKInventoryView]: the background of each part, the fonts and the sizes.
##
## Every background is a [StyleBox]: a [StyleBoxFlat] (colour, border, rounded corners), a
## [StyleBoxTexture] (an image, nine-patch) or a [StyleBoxEmpty] (nothing). Null leaves the part
## with the theme's default. The view's parts:[br]
## - [member panel]: the whole panel, behind everything;[br]
## - [member header]: the bar of section tabs;[br]
## - [member grid]: the area of the tiles;[br]
## - each tab: [member tab_normal], [member tab_hover], [member tab_selected], [member tab_full]
## (its section is full) and [member tab_rejected] (flashes when an item does not fit);[br]
## - [member counter]: behind the "n / max" of each tab;[br]
## - each tile: [member tile_normal], [member tile_hover], [member tile_pressed],
## [member tile_empty] (a free tile) and [member tile_rejected];[br]
## - [member count_badge]: behind the number of copies of a stack.[br][br]
## The panel is drawn opaque (no transparency on the Quest): a transparent background shows black.
## Keep [member font_size] at 22 px or more with the default panel (about 3.5 mm per letter at
## 45 cm, readable on Quest 3).

@export_group("Backgrounds")
## The whole panel.
@export var panel: StyleBox
## The bar of section tabs.
@export var header: StyleBox
## The area of the tiles.
@export var grid: StyleBox
## Behind the "n / max" counter of each tab.
@export var counter: StyleBox
## Behind the number of copies of a stack.
@export var count_badge: StyleBox

@export_group("Tabs")
## A tab.
@export var tab_normal: StyleBox
## A tab under the finger or the laser.
@export var tab_hover: StyleBox
## The tab shown.
@export var tab_selected: StyleBox
## The tab of a full section.
@export var tab_full: StyleBox
## A tab flashing because an item did not fit.
@export var tab_rejected: StyleBox

@export_group("Tiles")
## A tile with an item.
@export var tile_normal: StyleBox
## A tile under the finger, the laser or the other hand.
@export var tile_hover: StyleBox
## A tile being pressed.
@export var tile_pressed: StyleBox
## A free tile.
@export var tile_empty: StyleBox
## A tile flashing because an item did not fit.
@export var tile_rejected: StyleBox

@export_group("Text")
## Font of every text (null: the theme's).
@export var font: Font
## Size of the section names and counters (px of the view's viewport).
@export_range(8, 96, 1, "suffix:px") var font_size: int = 24
## Size of the number of copies on a tile.
@export_range(8, 96, 1, "suffix:px") var count_font_size: int = 22
## Colour of the section names.
@export var font_color: Color = Color(0.92, 0.94, 0.97)
## Colour of the "n / max" counters.
@export var counter_color: Color = Color(0.75, 0.82, 0.9)
## Colour of the counter of a full section.
@export var full_color: Color = Color(1.0, 0.62, 0.35)
## Colour of the number of copies.
@export var count_color: Color = Color(1.0, 1.0, 1.0)

@export_group("Layout")
## Columns of tiles.
@export_range(1, 12, 1) var columns: int = 4
## Largest size of a tile (px); tiles shrink to fit the capacity in the panel.
@export var tile_size: Vector2 = Vector2(96, 96)
## Gap between tiles (px).
@export_range(0, 48, 1, "suffix:px") var tile_gap: int = 8
## Size of the icons in the tabs (px).
@export_range(8, 96, 1, "suffix:px") var tab_icon_size: int = 32
## Seconds a rejected tab or tile flashes.
@export_range(0.0, 3.0, 0.05, "suffix:s") var reject_flash_time: float = 0.6
