# Oval surface materials

The track scripts opt in when they build their visual meshes. All dimensions below are in metres. The materials use existing triangles and textures. They require no extra decals, collision objects or per-frame updates.

## Racing surface

`Surfaces.build_strip()` emits the original two triangles per quad for Kentucky, Michigan and the Indianapolis walls. The default pavement shader expects the following attributes.

| Input | Meaning |
| --- | --- |
| UV | Distance along the lap and distance from the inside edge |
| UV2 | Turn weight and local road width |
| COLOR.r | Floodlight coverage |
| COLOR.g | Racing line as a fraction of width, measured from the inside |
| aggregate | Raw, repeating height texture with anisotropic mipmaps |

`groove_fractions()` projects the recorded lap onto each cross section at load time. Custom materials can keep their existing vertex layouts and pass a signed distance to the functions in `road_wear.gdshaderinc`. Positive values point towards the outside wall. Phoenix reverses its inward distance. Richmond keeps its three lighting channels and stores the groove in alpha. Nashville uses a concrete scan and slab joints.

## Walls

On the closed outer wall, `wall_profile()` returns the lap fraction in UV2.x and one plus the local turn weight in UV2.y. Apply these values only to the panel between columns 1 and 2. Zero UV2.y leaves caps, backs, inner barriers and pit walls free of tyre deposits. Phoenix stores the vertical distance in vertex alpha so the scan still wraps over the top of the barrier.

`wall_wear.gdshaderinc` generates static marks in two layers. Each layer retains one mark per pair of candidate positions, matching Atlanta's reduced density. Whole numbers of cells close the loop at the start line. Scale by wall length for other ovals. Keep local paint, signage and floodlight handling in the track shader.

## Grass

`turf.gdshaderinc` blends 1.55 m and 3.25 m tiles for close views with 6.7 m and 10.7 m tiles for TV cameras. Each pair uses two orientations to break up repeats. Use `turf_sample()` for a colour texture or `turf_fibres()` for raw detail over a track-specific tint. Apply paint and paving masks after shading the grass.

`Surfaces.turf(base, dry)` creates a world-space grass material with mowing stripes and close-range relief. Homestead, Michigan and the Surfers Paradise islands use this helper. Atlanta sets the same shader parameters in `turf.tres`. The Mile Oval shares its grass material between the ground and the backstraight bank.

## Verification

Run the following command at the project root. Append `-- michigan kentucky` to check a subset.

```sh
godot --headless --script tools/validate_track_surfaces.gd
```

This loads the 13 participating scenes, compares the road and outer-wall triangles with the source strips, checks material textures and verifies the contact masks. Check shader compilation and appearance separately with Vulkan Mobile.
