# Pikes Peak — first scenery pass

Choose **Pikes Peak International Raceway (Placeholder)** in Race Weekend setup,
then choose Private Testing, Practice, Qualifying or Race. AI sessions use the
shared ICR2 controller and support up to 22 total cars (21 AI plus the player).

The supplied `Pike.dat` contains `pike.trk`: a 1,608.352 m circuit with 21 source
sections. Native plan geometry, cubic elevations and banking transitions are
retained. Measured road banking ranges from 3.053 to 10.081 degrees; both main
turn complexes peak at 10.081 degrees. These figures describe the supplied ICR2
track, not independently verified 2001 venue dimensions.

Rendering and collision share the source heights, sampled approximately every
two metres with section boundaries included. A uniform vertical offset keeps
paving above the placeholder ground without changing slopes. The apron includes
the source elevation break at lateral 13.716 m; pit extensions hold the innermost
source height beyond that coverage.

Includes basic road, apron, an outer collision wall, finish markings, ordered lap
timing, inspection cameras and a pit lane with 22 numbered service stalls. The
constant 21.336 m road width, pit footprint and scenery remain provisional.
`source.json` records archive provenance and assumptions; `banking.json` records
sampled road-edge heights and banking. The source DAT remains outside the project.
No original textures or scenery are imported. The `ai/` directory includes
converted ICR2 racing-line geometry and a player-recorded speed profile.

Rebuild and verify with Python's standard library:

```powershell
python tools/build_pikes_peak.py 'C:\path\to\Pike.dat'
python tools/validate_pikes_peak_elevation.py 'C:\path\to\Pike.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_pikes_peak.gd`.
Checks cover menu availability, solo spawning, road/pit collision heights,
collision banking, ordered lap timing, pit departure and reset.

## Scenery pass (21 October 2026)

`scenery.gd` builds three curved frontstretch grandstand groups: a 38-row central
stand with a press/suite block, and two 26-row wings. Green benches, aisles,
handrails, support steel and footings are authored as material-batched meshes.
The stand fronts sit 14 m beyond the existing outside wall. Seating is empty
for the current Private Testing mode.

Catch fencing follows every sample of the imported outer wall, including its
elevation changes. Posts are spaced at 4 m, with a 2.7 m upright section and an
inward-leaning upper section. Fine wire fades below pixel size. Eighteen simple
lighting poles complete the circuit perimeter.

The infield joins the back of the existing pit pavement and the apron around
the rest of the circuit. A graded grass mesh has matching ground collision.
Dry prairie materials, an approximate service/road-course loop, a paved paddock,
parking bays, three low garage blocks and six transporters establish the site.
The paving and markings are rendered on the continuous terrain using the
authored `infield_layout.svg` channel mask, avoiding overlapping road/grass
surfaces at long viewing distances. Garages, vehicles, seating and fence wire
are visual scenery; the original outside wall remains the barrier collider.

`front_range.gdshader` provides a layered, hazy mountain silhouette and a broad
Pikes Peak summit northwest of the grandstands. This is an authored angular
skyline, not surveyed elevation data. It is visible in cockpit and mirror
cameras without increasing their draw distances. In this imported coordinate
frame, +Z is treated as west (grandstand side) and -X as north. The track applies
its own sky, ambient lighting and sunlight strength, restoring the host's
settings when removed. The shared city environment is not edited.

The supplied road geometry, banking, pit session data, reference paths and
timing gates are unchanged. Re-running `build_pikes_peak.py` preserves the
separate authored scenery files.

References consulted for this pass:

- [Aerial photograph by Quintin Soloviev, 21 March 2026](https://commons.wikimedia.org/wiki/File:Pikes_Peak_International_Raceway.jpg):
  dry surroundings, paddock/garage character, central stand and mountain horizon.
- [Jay Bonvouloir's July 2005 race photographs](https://www.flickr.com/photos/jbonvouloir/albums/72157603766125975/):
  period paddock reference.
- [NBC Sports photograph of IndyCar racing at PPIR](https://www.nbcsports.com/nascar/news/pikes-peak-international-raceway-may-become-police-training-center):
  extended grandstands and catch-fence character.

These are modelling references only; no downloaded photographs or map imagery
are included in the game. Stand extents, row counts, buildings, infield roads
and skyline are provisional interpretations fitted to the supplied oval, not
an exact reconstruction of 2001 or the modern facility. In particular, the
extended grandstand wings evoke the earlier racing venue rather than today's
reduced central stand.

Render checks: `--path . --script tools/capture_pikes_peak.gd` writes overview,
grandstand, infield, frontstretch, mountain, pit and real-cockpit views to `tmp/`.
Use `--windowed --resolution 1280x720` for the standard capture size. The capture
tool needs a rendering display; the runtime validator above supports headless.

Future work: period-specific detailing, refined road/pit boundaries and longer
AI race testing.

## Pit access update

The central pit lane is straight, with a grass verge between it and the
frontstretch apron. Separate paved access follows the inside of turns 3/4 on
entry and turns 1/2 on exit. The pit stall, speed-zone polygon and pit reference
path follow the new pavement. This is an authored fit to the existing ICR2
oval, informed by the supplied annotated satellite image; its exact
dimensions and period configuration remain provisional.

The exit now continues around turns 1/2 to the backstretch, with a second grass
island separating it from the apron near the middle and end of the corner.
The entry begins on the backstretch approach to turn 3. It follows the supplied
green endpoint markings with a short tapered grass island, a paved gap, then a
longer island around turns 3/4 before joining the straight pit lane. Both entry
islands have collision surfaces. Pit-box and speed-zone positions remain fixed
when the approach length changes.
Both ends taper into the backstretch apron: a 64 m entry taper and an 89 m exit
taper narrow the added pavement to zero width at the joins. The pit reference
path and guide line follow these joins, with a gap between entry and exit.

An inner concrete collision wall follows the infield edge of the pit roads
and the remaining backstretch apron. It sits 0.35 m beyond the pavement, is
0.5 m thick and stands 1.2 m above the adjacent road. Along the straight pit
lane it drops to 0.6 m, with 30 m height transitions at each end. It follows
the tapered pavement boundary without closing either track/pit merge.

## Surface and frontstretch detail

Local procedural materials add asphalt aggregate, weathering and tar repairs
to the road and pit paving. The racing surface has a broad, streaked rubber
groove that grows darker through the corners; this is visual only and does
not change grip. Grass tufts and fine grain cover the infield and all verges,
with distance filtering to limit shimmer. Both walls use weathered white
paint, concrete pores, panel joints and lower dirt/rubber staining.

The perimeter floodlights have been removed. Eight slim frontstretch poles
carry paired flared horn speakers, based on the supplied photograph. Dark,
slanted PIKES PEAK INTERNATIONAL RACEWAY lettering follows the outer wall at
the finish line. These details are generated geometry and materials; no
reference photographs or external font assets are bundled. The finish-detail
capture in `tools/capture_pikes_peak.gd` checks this composition.

The straight pit lane has 22 service stalls at 8 m spacing, each marked with a
6 m by 3.6 m box on the infield side. The passing lane remains clear. Each
stall has a matching team canopy, timing desk and equipment behind the low
wall, using the shared pit-station model. The session and manifest both list
22 boxes; the pace-car position is outside the numbered row. Rebuilding the
pit layout preserves this setup and the enabled AI session modes.

## AI lines and pace (3 November 2026)

`tools/build_pikes_peak_ai.py` converts the supplied Race.lp, Minrace.lp and
Maxrace.lp at native Papyrus station spacing onto the current road and banking.
RACE is smoothed and constrained where necessary to leave 3.4 m to each passing
path. MINRACE/MAXRACE bound the corridor, clipped to 1.7 m inside the current
road edges. Alternate passing centres sit another 1.8 m inside those bounds.
This retains the imported groove's shape where space permits; it is not an
unmodified reproduction of the LP offsets.

Speeds come from `practice_2026-11-03T12-56-14_8514.csv`, not the old LP speeds.
Nine complete ordered, grounded, tarmac-only laps without wall impacts were
found; the fastest was 20.158528 s at 32.07–31.49 gal. Spatially mapped speeds
range from 272.1 to 308.4 km/h. They are not scaled to a historical lap time.
The profile records source hashes, clean laps, rows and fuel compensation.
The adapted line integrates to 19.988034 s before driver/fuel effects.

```powershell
python tools/build_pikes_peak_ai.py --telemetry 'C:\path\to\practice.csv' --lp-dir 'C:\path\to\Pike'
```

`tools/validate_pikes_peak_ai.gd` exercises actual pit departures and circulation.
Use `-- --qualifying`, `-- --race`, or `-- --field --race --start-only` to test
qualifying, a small race plus a complete pit stop, or the 21-AI race start.
The shared active planner, passing, drafting and incident/caution rules apply.

The straight pit driving line is 4 m towards the track from the lane centre
to clear cars parked in the service boxes. `pit_lane.stall_turn_in_m` is 8 m
for the tightly spaced stalls; the shared default remains 35 m for tracks
without this setting. This prevents a long diagonal approach through occupied
neighbouring stalls.

Validation: solo track checks, practice departure/circulation, two-car
qualifying, the 180 s 21-AI formation/race-start run, and a two-car race with
pit entry, service and rejoin passed. The field run recorded zero vehicle
contacts and zero unsupported samples, with at least 3.29 m of centre-to-road
edge clearance. This is a short circulation check, not a full-distance race
or a simultaneous full-field pit-stop test.

### Lane-specific passing pace

Pikes Peak opts into `lane_speed_mps.inside` and `.outside` in `race.lp.json`.
These preserve the measured RACE pace and adjust it for parallel inside/outside
radii on the same banked road, with braking and acceleration envelopes. The
road radius comes from a broad stencil on the road centre rather than from
lateral LP movement. Neither alternate profile can exceed the measured speed.

The controller blends the applicable cap according to physical position
between RACE and the passing path. Merely selecting a target lane or having
another car alongside no longer invokes the old worst-of-all-lanes profile.
Each lane retains the native braking preview, fuel/tyre/driver calibration,
draft and dirty-air effects; collision guards remain active. The tactical
planner uses the same lane caps for its travel-time estimates.

Only Pikes Peak supplies these optional profiles. Other tracks retain the
previous calculation. `tools/validate_pikes_peak_lane_speeds.gd` checks the
reported turn-1 case, gradual physical-lane blending, and numerical parity
with the previous calculation at Phoenix, Homestead and Indianapolis.
`tools/validate_pikes_peak_ai.gd -- --encounter` runs a warm-tyre two-car
encounter approaching turn 1, followed by 120 seconds of circulation.

`python tools/build_pikes_peak_pits.py` regenerates the pit geometry from the
existing oval without the source archive. The main track builder also calls it.

### Wider pit lane

Pit pavement is now 13 m wide, adding 3 m on the infield side while retaining
the track-side boundary. All 22 stalls, their markings and team canopies move
3 m infield. The inner wall follows the expanded pavement with its existing
0.35 m clearance, 0.5 m thickness and low servicing section. The infield terrain
also follows the new pavement boundary.

The added width fades through the existing 64 m entry and 89 m exit tapers.
The access driving line follows the wider lane centre and blends into the
unchanged straight passing line, now 4 m towards the track from lane centre.
Pit-area and limiter polygons are regenerated with the new pavement. Runtime
validation checks the 13 m width, relocated stalls/canopies, smooth road/wall
boundaries and collision along the added pavement.
