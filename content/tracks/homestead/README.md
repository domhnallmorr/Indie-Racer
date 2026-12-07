# Homestead-Miami Speedway

Choose **Homestead-Miami Speedway** in Race Weekend setup, then
**Practice**, **Qualifying**, **Race**, or **Private Testing**. AI sessions use
your selected roster, limited to 27 entries including the player to fit the pit
stalls. Private Testing remains solo. AI cars use a short pull-out connector to
clear adjacent parked stalls before accelerating along the pit travel lane.

The supplied `Miami.dat` contains `miami.trk`: a 2,421.590 m oval with 16 source
sections. The import preserves its native plan and cubic elevation profiles,
including banking transitions. Racing-surface banking ranges from 2.593 to
6.177 degrees; both turn complexes peak at 6.177 degrees. These are measurements
of the supplied ICR2 geometry, not independently verified 2001 venue dimensions.

Road rendering and collision share the same sampled geometry, with section
boundaries included. A uniform vertical translation keeps the lowest paving
above the placeholder ground without changing any slopes. `source.json` records
the archive hash, elevation method and offset; `banking.json` records sampled
road-edge heights and banking. The original archive remains outside the project.

Press **Left Arrow** once for the TV view. It rotates to a different camera
set automatically after about half a lap of driving, at the next suitable cut.
TV1 and TV2 use cut distances from
`miami.scr` (six shots each), with framing authored for this scene.
TV3 has nine fixed-zoom cameras mounted on the track side of the outer wall.
Each TV3 shot holds through the close pass before cutting to the next mount.
TV3 has a 10% chance per eligible draw and is skipped on consecutive picks.

Includes a textured road, apron, outer collision wall, start/finish markings,
ordered timing gates, inspection cameras and frontstraight pit access with
27 numbered pit stalls at approximately 12.31 m spacing. Each has a 9 m by
4.8 m painted box and a team canopy with equipment behind the infield pit wall.
A separate pace-car bay sits on the infield side, 28 m past stall 1 and before
the pit-speed exit line.
White transverse lines mark the actual start and end of the enforced pit-speed
zone. A 7 m wide pit exit follows Turns 1–2, separated from the apron by
a 12 m grass verge. The verge ends 90 m before Turn 2 ends (lap distance
870.311 m), opening a full paved merge area that tapers into the backstraight
over the next 60 m. Paving and grass have collision and their respective grip;
the session pit path follows the new exit. Run `python tools/build_homestead_pit_exit.py`
to rebuild this extension from the imported samples, or rebuild the complete
track as below. `pit_exit_source.json` retains the original frontstraight lane
for repeatable extension rebuilds.

The matching 7 m pit entry road starts at Turn 3 entry (lap distance
1491.053 m), follows Turns 3–4 and joins the frontstraight pit lane. The first
90 m have an open paved approach; after that a 12 m grass verge separates the
entry road from the apron through Turn 4. The pit reference path runs continuously
from this approach through the pit lane and the Turn 1–2 exit.

A continuous turquoise inner wall follows Turns 1–2, up to 20 m inward from
the inside edge of the pit exit road, with collidable grass between. It blends
smoothly past the paved pit merge, continues down the backstraight and follows
the matching Turn 3–4 pit entry, again reaching a 20 m grass gap inside the road.
The backstraight has a clear 20 m grass verge measured from the inner edge of
the paved apron to the wall's track-facing side. The wall is 1.10 m high around the turns and backstraight, reducing to
0.55 m along the pit-lane straight with short height transitions at its ends.
The pit-lane section has weathered unpainted concrete with mottling, grain,
runoff stains and expansion joints. All sections are 0.45 m thick, with
collision on both sides. Along the infield side of pit lane,
the inner wall is straight and 4 m beyond the main pit paving's inner edge.
It blends out of Turn 4 over the final 120 m, then follows the frontstraight
through to the Turn 1 approach, closing the inner wall into a continuous loop.
Additional tarmac fills the service strip up to the wall, clear of the pit stall.
This is an authored,
simplified barrier layout.

The constant 22.86 m racing width, pit footprint and scenery
are provisional. Pit paving follows the DAT's flat infield elevation records.
No source textures, scenery or LP opponent profiles are imported. The `ai/`
directory includes a player-telemetry speed profile, ICR2-derived racing groove,
passing corridor, pit entry/exit route and ordered timing gates. The initial
profile uses the fastest clean lap in the 2 November 11:11 recording (26.746 s);
its adapted ICR2 groove integrates to 26.380 s before roster and fuel
adjustments. Rebuild it after geometry changes with
`python tools/build_homestead_ai.py --telemetry PATH_TO_RECORDING.csv --lp-dir PATH_TO_MIAMI_FOLDER`.
Run this after the base track and pit extension builders, which recreate the
solo manifest and reference paths.

The authored scenery follows the supplied trackside and Google Maps photographs:

- A 700 m frontstretch grandstand, fifty rows of blue/cream seating, open steel
  supports, stairs, aisle rails, floodlights and a cream/teal terrace building.
- A continuous catch fence sampled from the actual wall geometry, including
  nonuniform source section boundaries, with inward-leaning upper posts.
- Weathered turquoise outer-wall paint and frontstretch venue lettering.
- A collidable frontstretch pit wall with its track-facing side 30 m inward
  from the outer wall, 0.55 m high and 0.45 m thick. A textured, approximately
  6 m grass verge lies between the racing apron and the wall (on the driver's
  left). The roughly 404 m wall stops short of both pit access transitions;
  the verge tapers at the ends. Offset and dimensions are authored estimates.
- Dry Florida turf, two infield lakes, a winding road course, service lanes,
  paddock hardstanding and low garages, adapted to the imported oval footprint.
- Victory Lane opposite start/finish, behind the pit canopies: blue rounded
  tower, white cantilever canopy, raised terrace, checkerboard forecourt,
  bollards and rails. The adjoining ochre building has a forward-leaning glazed
  facade, mullions and blue arched awnings; a scoring pylon rises behind it.
  These replace the plain central placeholder block. Placement and dimensions
  are authored estimates based on the supplied Street View image and the
  [venue panoramic tour](https://panowalks.com/embed/J0S5bwNXO27Qqmwf2uS6HRMDhhwk/)
  (Victory Lane viewpoint). The [official facility guide](https://www.homesteadmiamispeedway.com/maps-and-seating-charts/)
  also locates Victory Lane and nearby infield facilities around pit road.
- A single row of varied palms 17.5 m outside the backstretch wall, starting
  30 m after Turn 2 and stopping approximately 30 m before Turn 3. Trees are
  spaced 12.5 m apart, with tapered trunks and folded/serrated fronds.
- Large animated American and Florida flags on separate 28 m / 26 m poles,
  centered halfway down the backstraight and placed behind the palms. Flag
  artwork sources are recorded in [flags/README.md](flags/README.md).
- Asphalt aggregate, longitudinal paving seams and feathered high/low rubber
  bands that strengthen through corners using measured plan curvature.

These are visual approximations, not a surveyed recreation. Infield roads and
lakes are scenery, not a second driveable course. Scenery does not change the
imported racing surface, collision wall, banking, pit route or session support.
Meshes are batched by material; shaders provide repeatable detail without large
texture downloads. The track has its own daylight/sky configuration.

Additional visual references (reviewed 19 October 2026):

- [Speedway facility facts](https://www.homesteadmiamispeedway.com/track-history/)
  for the terrace, fencing, palms and two infield lakes.
- [Grandstand photographs](https://www.sharingmyinsight.com/travel/nascar-homestead-miami-speedway)
  for the cream/blue seating blocks and horizontal suite glazing.
- [SVRA aerial reference](https://www.svra.com/wp-content/uploads/2013/12/Homestead-Track-Photo.pdf).

All scenery geometry and procedural materials are authored locally; the reference
photographs are not redistributed as game textures.

Rebuild and validate with Python's standard library:

```powershell
python tools/build_homestead.py 'C:\path\to\Miami.dat'
python tools/validate_homestead_elevation.py 'C:\path\to\Miami.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_homestead.gd`.
It checks menu restrictions, solo spawning, source banking versus collision,
road/pit contact heights, ordered lap timing, pit departure, reset and scenery
construction. `tools/capture_homestead.gd` renders overview, pits, grandstand,
palms, corner rubber and top-down infield views into `tmp/homestead_*.png`.

Future work: refined road/pit boundaries, AI paths and pacing,
and race validation. Enable additional `supported_session_modes` when ready.

## AI validation

`tools/validate_homestead_ai.gd` exercises practice departures, traffic, repeated
ordered laps, surface support and pit speed compliance. Use `-- --clean` for
clean-air pace, `-- --qualifying` for timed attempts, and `-- --race --field`
for the 27-entry grid, formation, green running and a requested pit cycle.
The script writes reports to `builds/homestead_ai_*.json`.

## Pit-front garage terraces

`pit_garages.gd` adds two garage wings behind the team stations, leaving the
central Victory Lane and glass building open. Based on the supplied Street View
and race-day photos: teal concrete columns, open bays with occasional roller
shutters, three shallow rooftop seating rows, guardrails, end stairs and white
peaked temporary canopy roofs. Dimensions are representative approximations.
Scenery is batched by material and stays behind the pit wall. The existing deeper
paddock garage rows remain in place. Preview with `tools/capture_homestead.gd`
(`tmp/homestead_pit_garage_terraces.png`).

The AI pit-out speed curve uses the player departure recorded at 12:59 on
2 November: approximately 166/205/219/246 km/h at 100/250/400/600 m past
the limiter line, reaching 270 km/h at the authored route end before blending
to racing speed. `exit_speed_by_remaining_m` measures distance to the AI
racing-line join, so every assigned stall uses the same spatial targets.
Pit speed limits, traffic following and merge yielding still override it.

The AI pit-in approach and speed targets use the player's 30 November
recording at approximately 1243–1260 seconds. The entry line crosses the
paved Turn 3 opening in a single arc. Speed targets follow the recorded
braking before Turn 3, the pace through the separate pit road, and the
final slowdown to 60 mph at the painted limiter line.

## ICR2 racing groove

The matching Miami package identifies Homestead Motorsports Complex, and its
DAT hash matches our imported oval. RACE/MINRACE/MAXRACE each contain 729
samples. The builder verifies that folder identity and stores LP hashes.
RACE lateral offsets are smoothed over 20 m and clipped only to the road-edge
car-clearance limits. MINRACE/MAXRACE shape the corridor. Passing alternatives
can converge onto RACE at the edge: they no longer push the normal groove
toward track centre to reserve three lanes everywhere. Homestead opts into
3.4 m passing-path separation checks over the blend and attack horizon. New
attacks are rejected where that clearance will disappear; an existing attack
returns when the ordinary swept-traffic checks permit it. Original LP speeds are not imported: the
existing player speed samples are retained exactly. Pit-out and racecraft
tuning are preserved during rebuilds.

Homestead now opts into the shared position-based lane speed caps used at
Pikes Peak. A nearby rival or target lane alone cannot slow a car still on
RACE. Caps blend with actual displacement into either passing groove. The
shared corner-return fix also remains active: cars can gradually return from
either passing lane through a corner once swept traffic clearance permits.
Regression checks: `validate_pikes_peak_lane_speeds.gd` and
`validate_clear_lane_return.gd`, both including Homestead.

`tools/validate_homestead_low_apex.gd` measures the actual driven car against
road cross-sections, requiring an apex beyond +7.5 m inward (the rejected
central version was +2.85 m). It also checks unavailable inside attacks, an
available outside opportunity, road support and contacts over a complete lap.

For the edge-following groove, the road-edge guard uses the authored
car-centre corridor bounds, avoiding the former central +/-8 m assumption
which incorrectly triggered braking at the legal low apex. The low-apex
regression also checks paired cars retain clearance and racing pace. Optional
`-- --capture-trace` writes the actual driven lap to
`builds/homestead_low_apex_driven.csv`. Passing availability uses precomputed
distance to narrow sections, so the traffic tick does not scan the full path.
