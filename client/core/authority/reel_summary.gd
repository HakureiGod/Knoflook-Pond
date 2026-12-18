class_name ReelSummary
extends RefCounted
## What the reel minigame reports back to the authority: only the button presses.
## The authority replays them (ReelSim.replay) and decides the result itself.

## Ticks at which the reel button changed: pressed, released, pressed, ... (starting released).
var toggle_ticks := PackedInt32Array()
## The tick the fight ended on this device (for logs; the authority works it out again).
var end_tick := 0
