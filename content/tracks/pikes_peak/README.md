# Pikes Peak — first scenery pass

Choose **Pikes Peak International Raceway (Placeholder)** in Race Weekend setup,
then **Private Testing**. No AI opponents or pace car are required. Other session
modes remain disabled until their driving data and race behaviour are developed.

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
timing, inspection cameras and a simple pit lane with one player stall. The
constant 21.336 m road width, pit footprint and scenery remain provisional.
`source.json` records archive provenance and assumptions; `banking.json` records
sampled road-edge heights and banking. The source DAT remains outside the project.
No original textures, scenery or LP opponent profiles are imported. The `ai/`
directory contains shared session paths and timing gates only.

Rebuild and verify with Python's standard library:

```powershell
python tools/build_pikes_peak.py 'C:\path\to\Pike.dat'
python tools/validate_pikes_peak_elevation.py 'C:\path\to\Pike.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_pikes_peak.gd`.
Checks cover menu restrictions, solo spawning, road/pit collision heights,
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

Future work: period-specific detailing, refined road/pit boundaries, AI paths
and pacing, and race validation before enabling additional session modes.
