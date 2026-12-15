# Richmond: early-2000s raceway

Choose **Richmond International Raceway (Placeholder)** in Race Weekend setup,
then **Private Testing**, **Practice**, **Qualifying** or **Race**. Opponents use
the shared controller and active lane planner used at Pikes Peak and Homestead.
The 21 stalls accommodate the 20 starters in the 2001 Richmond roster plus the
player. Richmond pace uses the clean player recording from 6 November 2026.

The supplied `nrichmon.dat` contains `nrichmon.trk`: a 1,207.546 m circuit with
18 source sections. Its plan, cubic elevation profiles, banking transitions and
longitudinal undulations are retained. Sampled road banking ranges from 2.148 to
14.820 degrees, with peaks of 14.518 degrees in turns 1–2 and 14.820 degrees in
turns 3–4. These values describe the supplied ICR2 track, not independently
verified dimensions of the 2001 venue.

Rendering and collision use identical source heights, sampled approximately
every two metres plus all source section boundaries. A uniform vertical offset
keeps the lowest paving above the placeholder ground without altering slopes.
The 6.5 m apron explicitly includes the source cross-slope break at lateral
15.24 m. The oval and apron retain those imported heights. New pit surfaces
blend from the apron into the separate NR2003 pit elevation data.

Includes road, apron, outer collision wall, finish markings, ordered lap timing,
inspection cameras and a pit lane with 21 stall anchors and full entry/exit.
Constant 24.2824 m racing-road width and scenery dimensions remain provisional.
`source.json` records the source hash and import assumptions; `banking.json`
records sampled edge heights and banking. The original archive stays outside
the project. No original textures, scenery or LP opponent speed profiles are imported.
The `ai/` directory holds racing/passing lines, pace profiles, pit reference
paths and timing gates.

## NR2003 pit lane and access

`pit_source.json` stores numeric geometry recovered from the user-supplied
`richmond_night.dat` / `richmond_night.ptf`, PIT0/MINPIT0/MAXPIT0/RACE lateral
samples, and 40 stall poses plus pit/merge markers from the adjacent `track.ini`.
Source hashes identify the supplied files; the original archive and art remain
outside the project. `tools/nr2003_track.py` reads the DAT and typed PTF graph
without external unpackers. Its restricted DCL decoder is an altered Python
adaptation of Mark Adler's blast algorithm; its notice is in that source file.
PTF descriptor layouts follow the [OpenNR format reference](https://github.com/619motorsports/OpenNR-Tools/blob/main/docs/formats/3do-ptf-descriptors.md).

The NR reference loop is 1,207.793 m versus 1,207.546 m in ICR2. A rigid fit
without scaling has 1.175 m RMS residual. Local corrections at corresponding
normalized source stations join the two plans while retaining NR lateral
dimensions. Existing racing-road, apron, outer-wall and banking data stay intact.
NR surface/material boundaries determine the new paving and grass islands;
positive-lateral ground-wall descriptors determine divider and infield barriers,
including their entry/exit openings. Newly authored colours and bay outlines
replace the original textures and artwork.

The frontstretch service lane runs roughly 31 m farther inward than the old
placeholder near start/finish. PIT0 supplies the driving reference; the LP
lattice assumes 3 m spacing, consistent with 403 records and the decoded lap
length. MIN/MAXPIT are vehicle-path bounds, **not** road edges. Smooth hand-offs
join the pit route to the ICR2 reference on the backstretch. The approximately
953 m route starts at NR station 700 m, passes the pit-lane start at 1,000 m,
wraps start/finish, leaves the speed zone at 300 m, and rejoins the reference
at 580 m after turns 1–2. The source apron-merge marker is 521 m.

NR pit heights use a +0.25 m datum to suit the existing infield. A 28 m lateral
blend joins them to the ICR2 apron; this is an authored transition between the
two simulations, not an independently surveyed elevation reconstruction.
Collision and render vertices share the same resulting surface. The infield
terrain boundary follows the new paving, keeping terrain out of the pit route.
Twenty-one stalls are spaced along the full row of 40 source anchors, with
inherited lateral offsets and headings. The player starts in bay 1 near pit
exit. A team canopy sits behind the paddock wall for each bay. Pit and
speed-zone polygons include the complete stall footprint and the limit is 60 mph.
Opponent sessions use the shared open-wheel controller; NASCAR speeds are excluded.

The pit-entry limiter begins at source station 1,000 m, before the first
encountered stall at 1,040 m (bay 21).
The painted entry/exit lines and speed-zone polygon span the full paved road,
bounded by the apron edge and decoded pit walls, including the service bays.
This fixes the former narrow PIT0-centred trigger: an inside approach at source
lateral 30 m could remain unlimited until about station 1,044 m, past that first
stall. The shared car limiter continues to use its normal centre-position query;
no global physics or speed-limit rule was changed.

## AI setup (4 November 2026)

`tools/build_richmond_ai.py` reads the supplied NR2003 `race.lp`, `minrace.lp`
and `maxrace.lp` (version 0x10003, 403 samples each). Numeric lateral samples and
hashes are retained in `ai/nr2003_lines.json`. The NR racing-road edge fractions
are mapped onto the existing wider ICR2 pavement, with source stations aligned
by normalized lap distance. RACE receives a cosine smoothing pass and remains
within the adapted MIN/MAX paths. Physical corridor bounds use the actual ICR2
road with 1.7 m of edge clearance. MIN/MAX supply preferred passing paths; they
are not physical pavement edges. A 3.4 m passing-separation requirement prevents
new attacks where a preferred alternative converges onto the racing groove.
All generated paths use the existing source banking and road elevations.

Richmond uses 15 Hz speed planning, 30 Hz steering planning, the shared 1.5
draft multiplier and 3% maximum dirty-air speed loss. The following reserve
is 12 m. Qualifying follows a single groove. F9 and Ctrl+F9
retain their shared comparison controls.
Each corner complex has an authored commitment region. Alternate-lane speed
caps account for their different radii, with braking/acceleration envelopes.
Richmond keeps a 180 m transition from the two-wide starting formation.
In racing, a new inside pass needs room for a 100 m move out, one second
at the current speed and a 110 m return. This opens a short opportunity off
Turn 4 while keeping the 3.4 m separation check. See the
[passing window tests](../../../docs/passing_windows.md).

The 6 November 2026 recording `practice_2026-11-06T18-27-09_14720.csv`
contains 21 complete clean laps through the ordered timing gates. The fastest
is 17.078352 s, with warm tyres, no tow or dirty air, no wall strike and
31.061–30.618 gallons of fuel. Its measured speed trace replaces the initial
Pikes Peak geometry-based estimate: approximately 231.1–292.1 km/h rather than
220.8–319.1 km/h. This reduces straight-line speed while retaining the faster
measured corner speeds; it is not a uniform percentage reduction.

`ai/pace_source.json` caches the spatially mapped samples, all clean lap times,
source row range and file/metadata hashes. Measured speeds are mapped by road
station onto the existing NR2003-derived groove without lap-time normalization.
The shorter AI path integrates to 16.737108 s before runtime effects; this is
not the recorded player lap time. The shared 0.0218 s/gallon fuel model is
compensated once through `baseline_speed_scale` (1.040169), then normal roster,
fuel, tyre and traffic effects apply. Racing/passing geometry, the shared
controller and roster spread are unchanged.

The matched clean-air check (warm tyres, fresh rubber, 31 gallons, no tow)
changed the two calibration drivers from 17.217/17.730 s to 16.942/17.462 s.
Despite the lower peak speed, their laps improve because the measured corner
speeds are higher. Both completed repeated laps with no vehicle contacts or
loss of road support; maximum groove error was 1.07 m. These are the test-roster
extremes at default strength, not a prediction for every driver or session.
Normal practice departures and eight timed laps per car also passed, with
best laps of 17.101/17.596 s, no contacts, continuous road support and valid
pit-limiter behaviour.
The updated profile also passed a 180-second rolling-start/circulation check
with all 32 IRL opponents completing five or six timed laps, no vehicle contacts
and continuous road support. The fastest lap in that traffic run was 17.169 s.

The grid follows the curved reference loop rather than a straight tangent.
The short 8 m stall pull-out/turn-in avoids sweeping through adjacent bays;
the exit joins the inside groove and holds its traffic yield gate 160 m before
the authored route ends, while still on the apron. These are track-data settings,
not a different racing policy. The original ICR2 racing skin and the NR2003 pit
pavement remain the geometry sources.

```powershell
python tools/build_richmond_ai.py --lp-dir 'C:\path\to\richmond_night'
python tools/build_richmond_ai.py --telemetry 'C:\path\to\Richmond_practice.csv'
```

Subsequent `python tools/build_richmond_ai.py` calls use cached numeric sources.
The main Richmond builder reapplies the AI after regenerating the oval/pits.

## Surface textures and lane markings

Richmond's road, apron, NR2003-derived pit paving, infield service roads and
grass now use tileable albedo textures. `surface_materials.gd` reuses the
project's original asphalt, grass and concrete images in
`content/tracks/kansas/textures/`; their original generation prompts and
provenance remain in that directory's `generation.json`. No original game art
is imported. Asphalt repeats every three metres and grass every two metres,
with mipmaps, anisotropic filtering and texture-derived bump lighting.
Richmond's own shaders add restrained weathering, tar repairs, a rubbered
corner groove and mown lawn bands. The apron is lighter than the racing road.

Three dashed off-white dividers mark four lanes through turns 1–2 and 3–4.
They sit at 25%, 50% and 75% of the racing-road width and follow the imported
cross-slope and elevations. Their authored dimensions are 0.15 m wide, with
3 m dashes in a 9 m repeat; exact period paint measurements have not been
surveyed. Paint is part of the racing material, avoiding floating overlays or
z-fighting. Source-station UVs keep the dashes aligned around the turns.
These are visual changes; road collision, grip, pit routing and AI pace retain
their existing data.

The wall material adds concrete panels, grime and tire scuffs to the existing
barrier mesh. The real-scene capture tool includes `richmond_turns12.png`,
`richmond_turns34.png`, `richmond_surface_detail.png` and
`richmond_grass_detail.png` alongside its overview and cockpit captures.

## Scenery and period choices

`scenery.gd` builds an early-2000s interpretation around the imported oval:

- Lower Capital, Commonwealth and Veranda frontstretch seating, with a modest
  press box and suite buildings. The much taller 2007 Commonwealth Tower is
  deliberately absent.
- Dogwood seating and suites around turns one and two, Henrico lower seating
  and its upper backstretch tier, and Old Dominion/Colonial turn-three and
  turn-four stands. This preserves the enclosed bowl lost in later removals.
- Aluminium bleacher rows, aisles, railings, exposed steel supports, continuous
  catch fencing, a start/finish flagstand and signs for the SunTrust Indy
  Challenge, Dogwood, Old Dominion and the backstretch wall. Race sessions
  populate the lower stands with instanced spectators in uneven groups.
- A graded infield, garages, media building, hauler parking, fuel canopy,
  utility buildings, open garage bays, pit carts, tire stacks, and a simple
  scoring pylon with decorative numbers.
- Mown grass, clustered deciduous woodland, exterior service roads, small
  parking lots and a low wooded Virginia sky.

Races start at twilight with the stadium lights already on. The sky darkens
as the timed race progresses while the pit lights cast a warmer light over
the stall lane. A lighting contribution authored on the visible pavement and
walls keeps distant sections legible in Compatibility and the cockpit mirrors.
The timing scales to the selected race distance. Practice, qualifying and
private testing use daylight.

This is a period-inspired first pass, not a surveyed reconstruction of a
particular race weekend. Stand positions and the broad silhouette follow the
references; row counts, heights, individual suite blocks, building footprints,
tree placement and paddock details are authored approximations. The mixed-date
seating chart is used for stand names and locations, not as a 2001 blueprint.
The infield is intentionally the older utilitarian layout, without the modern
fan-zone redevelopment. No downloaded photographs or map tiles are bundled.

`bleachers.gdshader` filters row stripes over each pixel to avoid distant row
shimmer, including in cockpit mirrors. `catch_fence.gdshader` similarly filters
wire detail. `infield_layout.svg` is an authored channel mask: red paving,
green parking markings and blue concrete. `grounds.gdshader` applies these to
the same graded surface as the grass, avoiding overlapping paving planes.
Buildings, stands and fence wires are visual props; the original outside wall
remains the track barrier. The graded ground has collision. Scenery adds no AI
or racing-line data. Richmond's duplicated environment and sunlight adjustment
are restored when the track is removed, leaving other circuits' settings intact.

Reference trail:

- [2001 Indy Racing League event preview](https://au.motorsport.com/indycar/news/irl-richmond-preview/1894147/):
  twilight start and finish under the lights for the inaugural SunTrust Indy Challenge.
- [1998 track photographs reproduced by Daily Downforce](https://dailydownforce.com/does-nascar-have-an-attendance-problem/):
  old Veranda press box, bare aluminium seating and the enclosed stadium form.
- [Older seating chart from Vivid Seats](https://www.vividseats.com/richmond-international-raceway-tickets/venue/1420)
  ([chart image](https://d2o50i5c2dr30a.cloudfront.net/5c901c6f-496c-403c-91ec-19fa9fdf3e19.jpg)):
  stand names and locations, including Henrico and Old Dominion; this chart also
  contains the later Commonwealth Tower, excluded from this build.
- [WTVR, January 2016](https://www.wtvr.com/2016/01/05/rir-to-remove-backstretch-seating):
  remaining backstretch seating removed in 2016 after earlier removals in 2013.
- [Racing News, January 2016](https://racingnews.co/2016/01/07/richmond-international-raceway-removing-grandstands/):
  identifies the Henrico Tower removal in October 2013.
- [Motorsport.com, Richmond spotlight, 2007](https://au.motorsport.com/nascar-cup/news/richmond-int-l-raceway-jeff-burton-spotlight/2141052/):
  dates the new Commonwealth Tower to 2007, outside this scenery's period.

## Validation

Rebuild and validate with Python's standard library:

```powershell
python tools/build_richmond.py 'C:\path\to\nrichmon.dat'
python tools/validate_richmond_elevation.py 'C:\path\to\nrichmon.dat'
python tools/build_richmond_pits.py
```

The main builder automatically reapplies `pit_source.json`. To refresh that
numeric source from the original NR2003 folder, run
`python tools/build_richmond_pits.py --source 'C:\path\to\richmond_night'`.

Godot runtime validation: `--headless --path . --script tools/validate_richmond.gd`.
Checks cover session availability, solo spawning, all 21 grid footprints, road/pit collision heights,
collision banking, ordered lap timing, pit departure, reset, period scenery
construction and environment restoration. `tools/capture_richmond.gd` captures
daylight views into `tmp/richmond_*.png` using the normal game scene and static
batching. Pass `-- --race` for the twilight grid and `-- --night` for the
full-night lighting. Race images go into `tmp/richmond_twilight` or
`tmp/richmond_night`. Append `--motion` after the separator for a sequence
of cockpit and mirror frames sampled along the racing line.
Additional pit validation: `--headless --path . --script tools/validate_richmond_pits.gd`.
It checks every route centre and tyre-width footprint against real paved
collision, vehicle-size barrier clearance, all 21 stall footprints and canopies, pit/speed-zone
coverage and exclusion of the racing reference from pit classification.
`--headless --fixed-fps 120 --path . --script tools/validate_richmond_pit_drive.gd`
drives the real player physics over the complete route with a modest-speed test
controller, checking completion, barrier contacts and suspension support.

`tools/validate_richmond_ai.gd` exercises live pit departures, traffic, limiter
compliance, ordered laps and reference tracking. Add `-- --qualifying`,
`-- --race --pit-cycle`, or `-- --field --race --start-only` for qualifying,
a complete race pit stop, or the full 32-AI rolling start and circulation.
`-- --field --default-departures` tests the full practice roster using the
normal game release schedule. `-- --encounter` exercises a two-lane encounter.

Initial checks passed for two-car practice, both timed qualifying runs, the
32-AI rolling start and circulation, two-lane encounters, a complete pit cycle,
all 40 grid footprints and blocked/released merges. The 500-second full-roster
practice check also passed: all 32 AI joined and completed at least three laps,
with no contacts or loss of road support. The pit-cycle fixture parks
its unattended human as a stopped car, so it does not falsely count as moving
pit-lane traffic. The shared qualifying-route correction also passes the
Homestead qualifying regression. These are short deterministic checks; longer
race review remains useful after pace or physics changes.

Rebuilding geometry does not regenerate the separate scenery scripts or mask.
Future work: longer race testing and refined period measurements, textures
and road boundaries.
