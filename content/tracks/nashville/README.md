# Nashville Superspeedway — first scenery pass

Choose **Nashville Superspeedway (Placeholder)** in Race Weekend setup, then
**Private Testing**. No AI opponents or pace car are required. Opponent practice,
qualifying and racing remain disabled until AI driving data is developed.

The supplied `nashvile.dat` contains `nashvile.trk`: a 2,139.391 m circuit with
27 source sections. Native plan geometry, cubic elevation profiles and banking
transitions are retained. Sampled banking ranges from 6.203 to 14.036 degrees;
both main turn complexes peak at 14.036 degrees. These measurements describe
the supplied ICR2 geometry, not independently verified 2001 venue dimensions.

Rendering and collision use identical source heights, sampled approximately
every two metres with source section boundaries included. A uniform vertical
translation keeps paving above the placeholder ground without changing slopes.
The apron includes the last source control line at lateral 15.24 m, and pit
extensions beyond source coverage hold its height.

Includes basic concrete-coloured road, apron, outer collision wall, finish
markings, ordered lap timing, inspection cameras and simple pit access with one
player stall. Constant 18.288 m road width and pit layout are provisional.
`source.json` records provenance and assumptions; `banking.json` records sampled
edge heights and banking. The original DAT stays outside the project. No source
textures, scenery or LP opponent profiles are imported. The `ai/` directory holds
shared session paths and timing gates only.

## Early-2000s scenery

The first pass adds the tall central silver grandstand, upper red seating blocks,
lower turn-one and turn-four seating wings, a stepped white/glass control tower,
continuous catch fencing and floodlight poles. The paddock has three long pale-roof
garages, media/utility buildings, a victory-lane canopy, transporters and a static
scoring pylon. The white water tower, camping vehicles, open grass slopes,
perimeter road and wooded horizon establish the surrounding rural setting.

Reference trail, inspected 23 October 2026:

- [LawlerWood development aerial](https://www.lawlerwood.com/img/superspeedway-03.jpg):
  original facility arrangement, lower event seating wings, garage roofs, grass
  earthworks, water tower and countryside. The gallery does not date this image;
  it is a visual reference, not proof of a particular year's event configuration.
- [UPI's June 2020 reopening report](https://www.upi.com/Sports_News/2020/06/03/Nashville-Superspeedway-to-host-first-NASCAR-Cup-Series-race-in-2021/9891591187206/):
  pre-reopening photograph of silver seating, red centre sections and stepped
  glazed control building.
- [Aerial plan reference](https://app.myracingcareer.com/en/track/nss/): central
  stand footprint and the long garage/paddock arrangement.
- [Official facility map](https://www.nashvillesuperspeedway.com/documents/nss-facility-map.pdf):
  landmark cross-check only; modern event branding and hospitality additions
  are not treated as early-2000s features.
- [NASCAR's 2020 reopening announcement](https://www.nascar.com/news-media/2020/06/03/nascar-cup-series-to-race-at-nashville-superspeedway-in-2021/):
  distinguishes the 2001–2011 operation from later refurbishment, temporary
  seating expansion and surrounding industrial development.

All mesh geometry, material masks and shaders are authored locally. Reference
photos are not bundled or used as textures. Building dimensions, seat counts,
wing extents, terrain profiles and landmark positions are approximate; this is
a recognisable period-oriented pass rather than a surveyed reconstruction.
The source road, banking, pit access and timing data are unchanged.

`scenery.gd` batches procedural details by material; distant trees use MultiMesh.
Filtered shader bands keep seating and fence wire readable at driving distance.
The infield and outer slopes have collision; buildings and other props are visual
only. Pylon numbers are decorative. The track owns a separate sky/environment
and restores the shared scene environment when unloaded.

Rebuild and validate using Python's standard library:

```powershell
python tools/build_nashville.py 'C:\path\to\nashvile.dat'
python tools/validate_nashville_elevation.py 'C:\path\to\nashvile.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_nashville.gd`.
Checks cover menu restrictions, solo spawning, collision banking, road/pit
contact heights, ordered lap timing, pit departure, reset, scenery assembly,
outer terrain collision and environment restoration. `tools/capture_nashville.gd`
captures overview, grandstand, infield, pit and real cockpit/mirror views into
`tmp/nashville_*.png`.

Future work: refined scenery dimensions/detail and road/pit boundaries, AI paths
and pacing, then race
validation before enabling additional `supported_session_modes`.
