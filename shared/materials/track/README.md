# Oval surface materials

## Grass

`turf.gdshaderinc` blends 1.55 m and 3.25 m tiles for close views with 6.7 m and 10.7 m tiles for TV cameras. Each pair uses two orientations to break up repeats. Use `turf_sample()` for a colour texture or `turf_fibres()` for raw detail over a track-specific tint. Apply paint and paving masks after shading the grass.

`Surfaces.turf(base, dry)` creates a world-space grass material with mowing stripes and close-range relief. Homestead, Michigan and the Surfers Paradise islands use this helper. Atlanta sets the same shader parameters in `turf.tres`. The Mile Oval shares its grass material between the ground and the backstraight bank.
