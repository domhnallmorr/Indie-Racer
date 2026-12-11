# Text spotter

The driving HUD automatically shows amber CAR LEFT / CAR RIGHT warnings when
an AI car overlaps the player's length within 26 metres to either side.
Cars on both sides produce THREE WIDE — HOLD YOUR LINE. After traffic clears,
a green clear call stays visible for two seconds. Warnings stay visible for
the entire overlap; they are not repeated every frame.

Sides are relative to the player's car. The spotter projects each opponent's
collision box onto the player's longitudinal axis and checks for overlap.
The opponent's centre must also sit beyond the side of the player's box.
The lateral range has a 0.6 m release margin. Each opponent holds its most
recent side for 0.4 seconds after overlap ends and switches sides immediately
when detected on the other side.
The 2.5 m height check follows the road banking when the player has road
support. Hidden cars and cars in pit lane are ignored. Entering pit lane
or opening a menu that disables driving resets and hides the spotter.

`game/race/spotter.gd` owns detection and emits `callout(message, occupied_sides)`
on transitions. The side bitmask is
1 for left, 2 for right, 3 for both, and 0 for clear. Presentation lives in
`game/ui/spotter_hud.gd`; no sound assets are required.

Run `tools/validate_spotter.gd` with Godot's headless `--script` option for
detection checks, and `tools/validate_race_ui.gd` for HUD/menu integration.
