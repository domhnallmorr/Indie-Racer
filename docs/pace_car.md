# Pace car and pit capacity

The Mile Oval has 26 assignable race stalls and a separate pace-car stall at x=176.043, before the limiter exit at x=195. Existing painted geometry already contained 27 stalls; session.json now exposes the first 26 to rosters and reserves the last. Current roster sizes are unchanged.

The four-door pace car uses a 2001 Oldsmobile Aurora-style body with a fictional red-and-white pace-car livery. The [factory brochure](https://www.outrightolds.com/PDFBrochure/2001OldsmobileAurora.pdf) supplies the body dimensions, axle spacing and tyre size. Blender builds `content/vehicles/pace_car/aurora.glb` from `tools/build_aurora.py`; the Godot model script controls the amber lenses and provides the tyre contact coordinates. It parks in its dedicated bay during practice and qualifying. During race formation it starts 25 metres ahead of pole at rolling speed, follows the reference oval, and adjusts its pace against the actual qualifying leader. Early in Turn 3 the amber roof lights go out and it accelerates toward 140 km/h. It follows a smooth pit-entry curve, brakes for the 60 mph limit, and eases into its stall.

The field holds a two-wide formation at the track-configured pace speed. Starts and restarts use the shared leader-controlled launch described below; the pace car must clear the track before launch. The pace car is excluded from timing and race positions. During [full-course cautions](cautions.md), it redeploys along the pit exit, picks up the leader and circulates until Race Control calls it in. Caution restarts use single file.

The render model fits its roll, pitch and vertical offset to road samples at all four tyre contacts. This keeps both sides grounded on banking and through the flat/banked transitions during formation, caution circulation, deployment and pit return. Racing car bodies are excluded from the road samples. Route position, pace, and race-control progress are unchanged.

Validation: tools/validate_pace_car.gd covers capacity, bay separation, pace-car gap, pull-away, limiter, green interlock and parking. Run headless with --fixed-fps 120. `tools/capture_pace_car.gd` renders the side, pit-bay and pole-sitter views to `builds/pace_car_side.png`, `builds/pace_car_bay.png` and `builds/pace_car_cockpit.png`. tools/validate_pace_grounding.gd checks tyre clearance around the full oval, formation/return route, pit deployment and final bay, including rejection of racing cars as support surfaces. Add -- --capture in a rendered run to save builds/pace_car_banking.png.

## Shared starts and restarts

All ten race-enabled tracks have an authored `launch_zone.json` in their track package. It specifies track-local start/end points, an end offset along the racing line, the initial pace-car pull-away point, and the player instruction. These files survive track/session rebuilds. Zones are projected onto each circuit and measured modulo lap length, including zones that cross the lap origin.

The ovals use the latter part of the final corner through 30 metres beyond its exit. Indianapolis preserves its original Turn 4 apex-to-exit window. Surfers Paradise uses the latter part of its final corner. Shared behaviour does not depend on distance from the finish line.

`game/race/rolling_start.gd` releases the leader at a seeded random position within the zone, once the pace car is clear. Green follows acceleration, or the end of the zone for a hesitant human leader. Following cars observe actual acceleration ahead and react after 0.15–0.30 seconds by default. Homestead sets `grid_reaction_scale` to 0.5 for the initial start, giving each follower 0.075–0.15 seconds to react. Initial starts follow each lane, and single-file caution restarts follow the immediate predecessor. Lane holding and acceleration smoothing remain active without a second row delay.

Race Control owns restart arming, field-gathering checks, cancellation and the return to green. Released cars are exempt from the yellow speed cap and formation resynchronisation. Reactions continue after green until the whole field is released. Pit commitments and retirements remove cars from the pending reaction chain.

Validation: `tools/validate_rolling_start.gd` covers AI/player leaders, starts/restarts, lap wrapping, pace-car and gathering interlocks, reaction propagation and duplicate-delay prevention on every race-enabled package. `tools/validate_rolling_start_field.gd` defaults to Phoenix; pass `-- --track=TRACK_ID --no-telemetry` for another track. `tools/validate_rolling_restart_field.gd` checks the actual one-to-green handoff, cancellation, pace-car return and sequential release.

## Indianapolis formation

Indy uses 100-foot (30.48-metre) spacing between row centres, also retained by
`tools/build_indianapolis.py`. Formation pace compensates for each lane's local
path length so the longer outside arc does not steadily pull the outside car
back. A position correction relative to the leader and assigned row allows a
metre of natural stagger, then adds at most 1.5 m/s of correction. Speed targets
change at no more than 3 m/s per second after initialization, allowing the field
to follow a human pole sitter accelerating from rest. The human leader's path
ratio is measured from actual progress, without assuming an AI driving line.
This applies before the initial launch;
the existing reaction sequence takes over once the leader accelerates.

The shared controller projects the authored Turn 3 entry onto the pace-car route for its pull-away. Once the pace car is clear, the AI leader chooses a seeded launch point between the Turn 4 apex and 30 metres beyond the authored turn exit. Green follows the leader's acceleration; it does not release every driver together.

Each AI reacts after 0.15–0.30 seconds of observing acceleration from the car ahead in its lane. Acceleration is measured from that car's speed when released, so the formation corrections do not add an unintended delay to a slower lane. The outside front-row car observes the pole sitter. The existing acceleration smoothing and lane-holding remain active, without adding the generic row delay a second time. A player on pole controls the formation pace and chooses the launch in the same zone. If they hesitate beyond the zone, green appears, but AI followers still wait for actual acceleration. The HUD explains the leader's role. The same leader/reaction procedure now applies to the other race-enabled circuits and caution restarts.

`tools/validate_indy_start.gd` checks launch boundaries, pace-car clearance, player hesitation, spacing and reaction propagation. `tools/validate_indy_start_field.gd` runs the 33-car field and checks release order, road support and contacts. Run with `--headless --fixed-fps 120 --script tools/validate_indy_start_field.gd -- --no-telemetry`; add `--player-pole` to supply a scripted human trajectory and acceleration through the player interface (this checks start coordination, not manual steering physics).
