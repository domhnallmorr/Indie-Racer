# Animated pit crews

Each assigned pit box in race and practice has a guide, four tyre changers,
a fueler and an air jack operator. The player also has a crew in solo sessions.
The player's overalls match the blue and gold G-Force. AI crews use roster colours.

## Timing and placement

- `pit_marker.gd` places the crew at the box transform. It watches the car's
  stall state and departure signal. `ai_pit_crew.gd` uses the AI's entry mode
  to distinguish a planned stop from a drive through the lane.
- `pit_service.gd` samples the existing service timers. The six-second tyre
  sequence includes the run to the car, lift, removal, refit, lowering and
  retreat. A tyre delay holds the final fastening step. Fuel and air work
  have separate timelines. The crew clears the car before a restart delay.
- The service pose follows the stopped car. The guide and cart remain in
  stall coordinates. Wheel targets come from the actual mounted wheel nodes.
  During the swap, copies share their meshes and materials while the live
  wheels stay hidden in their suspension branches. The jack offset moves
  the visual and cockpit only. The crew has no colliders.
- Practice and qualifying retain their instant setup changes. The guide
  still signals arrival and departure. Full service plays during timed stops.
- Approaching cars, timed stops and the departure wave use the full rig at
  every camera distance. Each rendered frame samples the current service
  time. Camera changes preserve the lift, wheel exchange and hose positions.
- Idle boxes switch to the detailed crew inside 48 m and back to a shared
  static 3D mesh beyond 52 m. Nearby idle poses update less frequently
  beyond 20 m, with shadows inside 26 m. The guide wears the signalman's cap
  and headset. The six mechanics wear helmets with shaded visors. Waiting
  changers hold the car's spare wheels until the distant mesh takes over.
  That mesh combines all seven figures, four tyres and the cart into one surface per box. Standard
  and compact stalls share their respective geometry across team colours.

## Authoring

`mechanic.gd` drives 15 independent model-space bones with procedural poses
and two-link arm and leg IK. The mesh faces local -Z. Tool origins mark
the working tips. The shader uses vertex colours for fabric and equipment,
UV.x for team/trim selection and UV.y for roughness.

Run the following from the project root to regenerate the editable Blender
source, runtime GLBs and synthesised wheel gun WAV. This overwrites the
generated assets, including the Blender file. Append `-- --standby-only`
to the Blender command to rebuild just `pit_standby.glb`.
Use `-- --signalman-only` to rebuild `signalman.glb` for the pit guide and
Indianapolis board holders.
It shares the mechanic skeleton and suit, with a cap, glasses and radio
headset. The track script positions the hands on the moving board handle.

```sh
blender -b --factory-startup --python tools/build_pit_crew.py
godot --headless --path . --import
```

## Verification

Run `godot --headless --path . --script tools/capture_pit_crew.gd -- --no-telemetry`
to check assignments, tool alignment, wheel removal, fuel-only and tyre-only
stops, off-centre parking, camera changes, release and a delayed AI stop.
Omit `--headless` to capture cockpit and trackside PNGs under `builds/`.
Run `godot --headless --path . --script tools/validate_kansas_pit_crews.gd -- --no-telemetry`
to check all three broadcast camera sets across 27 spectator race pit boxes.
The stall, pit fault, wheel visual and race pit stop validators cover the
underlying game systems.
