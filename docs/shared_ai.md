# Shared AI behaviour

All ICR2 tracks with a valid speed profile and racing corridor now start with
active profile lane selection, using the controller developed at Indianapolis.
The profile overlay and the underlying racecraft encounter, speed, steering and
collision logic work together; there is no track-name branch selecting a
different racing policy. Qualifying still uses its single-car driving mode.
Track-specific pit routing and the Indy initial rolling start remain separate.

Shared defaults retain Indy's 1.5 AI draft multiplier, disabled lane changes
purely to seek a tow, failed-inside-pass reconsideration at corner exit, and
0.5 m tow pull-out anticipation.

## Track tuning

- `content/racecraft.json`: shared racecraft defaults. Each track's
  `ai/racecraft.json` can override individual values. The previously hard-coded
  `draft_line_seeking_enabled`, `reconsider_inside_exit`,
  `inside_return_blend_distance_m` and `tow_pull_out_anticipation_m` now use this
  same configuration path as following clearance and lane blending.
- Each track's `ai/profiles.json`, under `classes.open_wheel`:
  `ai_draft_scale` (0–2, shared default 1.5),
  `ai_max_dirty_air_speed_loss` (0–0.1, default 0.03),
  `speed_plan_hz`, `steering_plan_hz`, and `planning_full_rate_safety`.
  The shared cadence defaults to 30 Hz speed/steering without full-rate planning
  guards; authored overrides on other tracks are retained. Movement/contact
  updates remain 60 Hz by default.
- Each track's `ai/race.lp.json`: reference pace and `driver_pace_spread`.
- Optional `ai/groove_speed.json`: extra speed cost for running off the preferred
  corner groove. Indy's up-to-10% outside-groove cost is distinct from the 3%
  dirty-air loss; Phoenix has no additional authored groove penalty.
- Each track's `ai/pit_out.lp.json`: departure/cruise speeds and merge distance.

Phoenix now uses 30 Hz speed and steering planning with the same strict cadence
as Indy, 1.5 draft strength and the shared active planner. Its 3% dirty-air loss,
0.45 roster pace spread, 12 m following guard, 110 m lane blends, pit speeds and
reaction/lane-hold settings are retained. Phoenix now overrides the initial
launch/restart acceleration limit to 8 m/s^2 (shared default 5), allowing its
normal speed-dependent acceleration envelope after release. Its inside-to-racing-line return distance is
explicitly 110 m, matching its existing blend distance, versus Indy's 220 m.
These distances affect lane motion and predicted traffic clearance during a return.

## Permanent defaults

Active profile lane selection and 1.5x AI draft are the supported configuration.
The F9/Ctrl+F9 comparison shortcuts, legacy/shadow driving modes, and draft-scale
startup/track overrides have been retired. Shared racecraft traffic checks and
lane blending remain part of the active planner. Invalid profile data still
uses the existing safety fallback.
Use `--ai-planner-log-dir=res://builds/ai_planner_logs` for active planner diagnostics.
Older comparison tools and results below describe historical experiments.

## Validation

`tools/validate_indy_profile_active.gd` tests the shared live lane handoff,
blocked-lane veto, track settings and F9 field toggle at Indy; add `--phoenix`
after Godot's `--` to test Phoenix. For the shadow replay fixture, pass
`--ai-planner=off` so it starts in the legacy comparison state it exercises.
`tools/validate_phoenix_ai.gd -- --field --race --start-only` exercises the
27-car AI race start and subsequent circulation. Driving quality and overtaking
still need visual review at Phoenix.

Validated on 31 October: live planner handoff, blocked lanes and field F9 toggle
passed at Indy and Phoenix; shadow purity/replay passed in explicit off mode;
dirty-air checks passed. The 120-second Phoenix field start/circulation check
reached green with all 27 AI cars, zero contact events and zero unsupported
samples. Minimum body clearance was 1.61 m; maximum racing-path error was 2.04 m.
This short run does not establish long-run overtaking quality or pit-cycle safety.

The older `validate_racecraft_rules.gd` fixture reports failures for queue escape
and separated-car status. Both also reproduce with legacy planner selection and
the pre-unification racecraft behaviour values restored in a temporary fixture;
they are not counted as passing checks. The sandbox also prevents the engine's
user-directory telemetry/log writes; default active-planner driving opens no
planner trace files.

## Clear returns through corners

After a battle ends, either passing groove can return gradually to the racing
line through a corner or its approach. Returns no longer require the entire
blend and settling distance to fit on the preceding straight. Launch lane holds
and overlap commitments still apply; live swept-corridor and predicted front/
rear clearance checks gate the move and pause it when traffic intervenes.
The configured blend distance still controls how gradually the car moves.

The shared profile planner lets an unneeded passing-lane return complete,
rather than retaining that groove for its static travel-time or switching-cost
advantage. Cached choices are refreshed after the return. This applies to all
tracks using shared racecraft, in active and legacy comparison modes.

`tools/validate_clear_lane_return.gd` checks solo inside/outside returns,
overlap and fast rear-traffic vetoes, clearance recovery, and actual driven
corner returns at Pikes Peak, Phoenix, Homestead and Indianapolis.
