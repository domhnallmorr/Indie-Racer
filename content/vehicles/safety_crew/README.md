# Roadside recovery crew

`recovery_worker.gd` uses two photographic work poses from `recovery_workers.png`: a kneeling inspector and a worker bending over the car. Both wear orange fireproofs with reflective bands, white helmets, gloves and black boots. Shaded fixed-Y billboards match the canopy and player pit crew. Each figure mirrors toward its work point as the camera moves.

The recovery effect places both workers alongside the stranded car's actual heading and grounds their feet using the existing road query. They appear with the safety pickup and hide before flatbed loading. They remain static visual figures without collisions or race-control effects.

Verification: run `--path . --script tools/validate_recovery_visuals.gd -- --capture` to exercise pickup arrival, two work sprites, loading clearance and the full tow lifecycle. Screenshots go into `builds/`.

Artwork was generated and refined with the built-in image generation tool. Generation prompt:

> Photorealistic transparent sprite atlas of two separate male motorsport safety workers in orange fireproof coveralls, reflective silver bands, white protective helmets, gloves and black safety boots. One kneels on one knee reaching forward to inspect an unseen race car at about 45 cm above ground; the other bends forward with knees bent and reaches down toward cockpit/bodywork at about 80 cm. Both face right, look busy working, have credible anatomy and detailed fabric under neutral soft daylight. Full bodies, generous transparent margins, clear separation, same baseline and consistent human scale. No car, floor, scenery, text, logos or watermark; no cartoon or low-poly rendering.

Refinement prompt:

> Preserve the two orange fireproof safety workers and their poses, clothing, white helmets, faces, gloves and boots. Remove all orange glow, grey haze, shadows and background pixels outside the silhouettes. Use tight transparent alpha edges, keep full bodies and separate the figures.
