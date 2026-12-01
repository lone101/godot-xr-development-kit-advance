#-------------------------------------------------------------------------------
# gxdk_cue.gd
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
class_name GXDKCue
extends Resource

## One named cue of a [GXDKCues]: a haptic pulse and a sound.
##
## Used in [member GXDKCues.custom_cues], keyed by the name passed to
## [method GXDKCues.play_named] (a game's own moment, or the names the kit sends:
## [code]button_pressed[/code], [code]button_released[/code], [code]hand_entered[/code],
## [code]hand_held[/code] and [code]hand_exited[/code]).

## Haptic amplitude (0 turns the pulse off).
@export_range(0.0, 1.0, 0.01) var amplitude: float = 0.4
## Duration of the pulse (s); 0 uses the [GXDKCues]' [member GXDKCues.haptic_duration].
@export_range(0.0, 0.5, 0.005, "suffix:s") var duration: float = 0.0
## Sound played with the cue (null, none).
@export var sound: AudioStream
