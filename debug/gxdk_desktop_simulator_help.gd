#-------------------------------------------------------------------------------
# gxdk_desktop_simulator_help.gd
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

extends RefCounted

# On-screen help of GXDKDesktopSimulator (F1), one line per entry. Not a class of its own: the
# simulator preloads it (GXDKDesktopSimulator.HELP), which keeps its own script shorter.

const LINES: Array[String] = [
	"Mouse: the active hand follows the cursor · wheel: closer or further",
	"Right button held: look · Ctrl + mouse: rotate the hand · Ctrl + wheel: wrist",
	"Left click: trigger · G: locked grip (again, release) · middle button: grip",
	"Shift + wheel: locked trigger · Alt + wheel: locked grip (in steps of 0.1)",
	"T: fingers on the controller (away, near, touching) · 5: touch the thumb rest",
	"1: A/X · 2: B/Y · 3: stick click · 4: menu · Tab: switch hands · R: rest",
	"L: linked hands (the other hand moves with the active one: a pull with both hands)",
	"W A S D: left stick · arrows: right stick · C: crouch",
	"Q E held: tilt the head left or right (roll) · X: level the head",
	"B: the active hand to the next body slot of the inventory (then back to rest)",
	"H: hand tracking · with hands: left click pinch, middle button fist, P: hand shape,",
	"  G: locked pinch, Shift + wheel: pinch in steps of 0.1",
	"F2: free camera (W A S D, Q E, Shift, Alt, right button) · F12: screenshot · F1: help",
]
