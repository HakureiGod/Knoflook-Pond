extends Node
## Cross-feature broadcasts only.
##
## Normal communication uses direct calls (parent to child) and signals (child to parent).
## Use this bus only for announcements that several unrelated features care about.
## Every broadcast event is declared here, so this file is the complete list.


## Show a short message to the player (e.g. "Not enough money").
signal toast_requested(message: String)

## The local player reached a new level.
signal level_reached(new_level: int)
