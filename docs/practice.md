# Practice session

Choose Race Weekend in the startup menu, select a track, Continue, then Practice
or Private Testing. Both start a 60-minute session with the player in the first
configured pit box and the cockpit camera selected. The HUD shows remaining time,
pit-lane state and the assigned box. At zero it displays SESSION COMPLETE and the
clock stops. F12 opens the combined session/roster panel, where a 10-lap rolling-
start race can be selected.
Basic WASD driving and the pit limiter are described in `docs/driving.md`. Speed is
live; other cockpit telemetry remains placeholder data. Session time follows Godot process time and pauses with
the scene tree. The compact driving HUD only shows session, pit and essential
vehicle/spectator state. F12, 9, F10 and 8 open the Session, Timing, Controls and
Diagnostics screens in the shared race UI; selecting the active screen, choosing
Drive or pressing Escape returns to the track. Player driving input is suspended
while the UI is open, while the session clock and AI continue.

## Pausing a session

Press **Esc** on track, **P** or **Pause** to freeze the session, including
opponents, timing and audio. This also works when watching a session. Choose
**Resume** or press the shortcut again to continue at the same speed.
**Esc** backs out of an open panel or pit monitor first and still opens the
results during cooldown. Use **Pause** when typing in a text field.

**Restart session** keeps the weekend seed and starting grid. **Return to Race
Weekend** takes you back to the session selection. Both discard progress in
the current session after confirmation. Press **Esc** to cancel a confirmation.

## Instant replay

Choose **Instant replay** in the pause menu to watch the last ten minutes of
the current session. Playback starts ten seconds before you paused, or at the
first available frame in a shorter recording. Drag the timeline to stop at a
specific moment. The clock measures time from the oldest available frame.

| Key | Action |
| --- | --- |
| Space | Play or pause |
| R | Switch between reverse and forward playback |
| ← / → | Jump back or forward five seconds |
| Comma / period | Step back or forward one frame |
| Home / End | Go to the oldest or newest frame |
| ↓ / ↑ | Slow down or speed up through 0.1×, 0.25×, 0.5×, 1×, 2× and 4× |
| 6 / 7 | Follow the previous or next car, including the pace car |
| C | Cycle through TV, chase, T-cam, nose and rear views |
| Page Down / Page Up | Go to chase view or cycle onboard views |
| H | Hide or show the controls. Clicking also brings them back |
| Esc, P or Pause | Return to the pause menu |

Choose **Resume** to drive from the original pause point. The session and its
audio stay paused throughout playback. Replays use 30 visual samples per
second of simulation time, including in fast-forward qualifying. Recording
starts once the session is underway, including the formation lap. It stays
in memory and clears when you restart or leave the session.

## Wind

Set wind in Race Weekend Setup. **Constant** accepts a **Wind from** compass
direction and 0–30 mph. **Random** draws one wind for the session, with a uniform
360° bearing for tracks without a custom wind profile.
The same seed, track and session type reproduce the same wind. Use `-1` to
generate a seed, and check F12 for the active seed and wind.

The player uses the full apparent wind for drag and downforce. Opponents use
the wind along their heading to adjust drag and straight-line pace.
Tracks can set a `wind` profile in their `session.json` to favor a prevailing
bearing. In that profile, `direction_deg` is where the wind blows toward
(default 0°), and `direction_variation_deg` sets the spread (default ±45°).
`north_heading_deg` rotates north clockwise from track-local −Z. Random wind
speed defaults to 10 mph with ±5 mph of variation, configurable with
`speed_mph` and `speed_variation_mph`.

## Private Testing

Private Testing uses the same practice clock, pit departure, fuel, tyre wear,
lap timing, wings/gearing setup and R reset. It loads only the player vehicle:
the AI roster is not loaded and no pace car is created. Random race incidents
are inactive, as in normal practice. All four available tracks support it.

Choose **Private Testing** in the Race Weekend menu, or select it in the F12
Session panel and start the session. The Session panel can also restart testing
or switch back to Practice, Qualifying or Race. F10 offers separate steering,
stability, traction and ABS strengths for experimenting with the player physics;
changes last until the session restarts. F11 toggles player telemetry.

`tools/validate_private_testing.gd` checks menu launch, all four tracks, solo
timing, setup access, assist controls, pit departure/reset and clock expiry.

## Text-file pit-box placement

Edit `content/tracks/mile_oval/session.json`. Positions use track-local Godot
coordinates in metres: X right, Y up, Z back. `heading_deg` is rotation about +Y;
zero faces -Z and -90 faces +X, the front-straight race direction.

```json
{
  "id": "ai_pit_33",
  "position": [166.155, 0.025, 92.75],
  "heading_deg": -90.0
}
```

The player gets the last stall along the pit path before pit exit. On the mile
oval this is stall 33. The ID identifies the physical stall, so its historical
prefix does not determine who uses it. AI cars take the remaining stalls in
file order. Spectator sessions make every stall available to AI cars.
Track transformations are applied to these local coordinates.
The old PlayerSpawn marker in the track scene is not used for practice.

## Runtime state

Practice cars start parked with their engines off. In cockpit view, press Enter
or click the physical pit monitor to open its close-up. Choose Edit Car Setup,
then Wings to adjust the wings and body package, or Fuel Load to select a
5–35 US-gallon load. Each return to your stall in practice or qualifying restores
the selected fuel load automatically. Return to Cockpit closes the monitor.
Go to Track clears the monitor, starts the engine and enables driving. Escape
backs out one menu level at a time, then closes the monitor. The same controls are available in
qualifying; the LCD retains driving instruments and race refuelling progress.
Fuel is live for the player: the 35-gallon tank holds
132.5 L of methanol-equivalent fuel, adding up to 105 kg to the 700 kg dry chassis.
It burns continuously with distance at a nominal 60 green-flag laps per full tank.
Session panels take priority over the pit menu. After session expiry, departure
is unavailable. The practice clock continues while parked.

Returning within 1.2 m sideways and 2 m longitudinally of the assigned stall,
within 15 degrees of its heading and below 1 km/h for 0.35 seconds, parks the
player again. Leaving inhibits this detection until the car clears the stall.
R also returns the player to a parked, engine-off state in practice.
AI uses its existing arrival and departure schedule with the same engine state.
Race driving is unchanged; `PlayerState.StallState` reserves SERVICING for future
pit-stop rules, independently of the session and pit-lane state.

- `Session.session_type`: PRACTICE, QUALIFYING, RACE or PRIVATE_TESTING.
- `Session.practice_duration_seconds`: 3600 by default; editable on the main
  scene's Session node. `remaining_seconds` counts down and clamps at zero.
- `Session.status`: NOT_STARTED, RUNNING or FINISHED; emits `finished` once on expiry.
- `DisplayCar/PlayerState.is_in_pit_lane`: boolean recalculated each physics frame.
- `DisplayCar/PlayerState.pit_lane_changed`: signal emitted only when that state changes.
- `DisplayCar/PlayerState.assigned_pit_box_id`: box assignment, not a claim that the
  car is currently stopped in that box.

The lane test uses the car origin in track coordinates. It includes a 5 m corridor
on each side of the existing pit reference path (entry, front straight, T1/T2 bypass,
backstraight merge), plus the configured X/Z polygon over the pit stalls. The height
range prevents unrelated objects above/below the lane from being classified inside.
This first-pass region is intentionally full width at the tapered entry/exit and
has rounded end caps; it is not yet a regulatory pit-speed enforcement boundary.
A separate pit-speed polygon now ends before T1; see `docs/driving.md`. The full
exit route remains part of the pit-lane region without being speed limited.

Track lane/spawn configuration is separate from session rules and player state.
Include this JSON and the referenced path JSON when making an export, along with
the other track manifests. See `docs/content_packages.md` for export limitations.

Validation: `tools/validate_practice.gd` checks startup, heading, duration/expiry,
lane membership and transitions, ground collision and mirror repositioning.

## Rolling-start race

A race loads with the player in the pit stall and the pit monitor open. Use the
monitor to edit the car or load a saved setup, then choose **Start Race** to join
the grid for the pace lap. At Mile Oval the field starts in a two-wide grid on
the back straight and runs one formation lap at 80 km/h, with 8 m between car
centres in each lane and 5 m between lanes. AI cars hold their formation groove until the lead AI
passes the configured release point after Turn 4, then normal pace and racecraft
take over. The player is never speed-limited or position-controlled by the start
procedure.

The first start/finish crossing after green begins lap 1. The session finishes
when the first car completes ten laps. Race standings rank completed laps first,
then checkpoint progress; practice continues to rank best laps. Grid dimensions,
pace speed, lap count and the green point live in the track's `session.json`.

Validation: `tools/validate_race_session.gd` checks grid geometry, formation mode,
the Turn 4 green release, unrestricted player control and the ten-lap finish.

## AI practice pit cycles

Each AI draws an initial departure delay of 0–7 minutes, then randomly selects
its stint length from six timed laps up to 80% of the full-tank range at that
circuit, rounded down to whole laps. If the cap is below six, the AI uses the
cap. The out-lap is untimed. Cars follow the last corners, brake into the pit lane
and return to their assigned box. Once stopped, they wait a fresh random 4–10 minutes and
start another randomly sized run. The roster seed also makes these choices
repeatable. Session expiry prevents further departures and calls circulating cars back
at the next pit entry. Select an AI with 6/7 to see its run target or box countdown.

AI cars ignore car collisions while parked, entering the pits and following the
pit-exit route, including the merge. Ground and wall collisions remain active.
Car collisions resume at the end of the exit route, outside the pit-lane region;
the existing merge traffic check remains active. Racing AI ignore ghosted cars
in their traffic planning. Race sessions do not use the practice run schedule.

`tools/validate_practice_pits.gd` exercises departure, entry, assigned-box stopping,
dwell and repeat departure, including collision exceptions and their restoration.
Pass `-- --bicycle` for the bicycle AI or `-- --natural` for six actual timed laps
and a return to the last AI box. The default test advances the lap eligibility
and dwell deadline to exercise the full driving cycle quickly.


## Qualifying and the race grid

Choose **Qualifying — 10 minutes** on Race Weekend. Qualifying uses practice's
pit controls, AI departure schedule (the opening seven minutes), stint cycles
and valid-lap timing. At 00:00 it immediately returns to Race Weekend; laps still
in progress do not count. Results show each driver's fastest completed lap.
**Go to Race** uses this order for every grid slot, including the player. Equal
times retain entry order; drivers without a timed lap start behind timed drivers.
Skipping qualifying retains the default roster grid. The pole sitter, including
the player, triggers green when crossing the configured formation release point.

The roster, session seed, race length and race fuel capacity carry between
sessions. Starting qualifying again replaces its previous result. Continuing
from weekend setup starts a fresh weekend. Use **F12 > Session > Return to Race
Weekend** to leave practice and choose qualifying. Leaving qualifying early does
not save an incomplete classification.

Validation: `tools/validate_qualifying.gd` checks the clock, pit controls, AI
schedule, classification, automatic menu return, retained settings, grid and
player-led green flag.
