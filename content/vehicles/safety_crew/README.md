# Roadside recovery crew

The first-response pickup is a 2001 Chevrolet Silverado 2500HD Extended Cab with the short box. The 3.645 m wheelbase follows [Chevrolet's 2001 Silverado HD information kit](https://news.chevrolet.com/content/dam/company/no_search/heritage-archive-docs/vehicle-information-kits/chevrolet/2001-Chevrolet-Silverado-HD.pdf). The white and red Unit 01 livery and rescue-bed layout are an original interpretation. The locker, extinguisher bottles and hose reel draw on [period Indianapolis safety truck reporting](https://www.hellercreative.com/indy_500.htm).

Rebuild the pickup with `blender --background --python tools/build_silverado.py`. The recovery capture also saves front and approaching-driver views as `builds/silverado_front.png` and `builds/silverado_approach.png`.

`recovery_workers.png` supplies the kneeling inspector and the worker bending over the car. `recovery_support.png` adds the crew chief using a radio, a responder carrying an extinguisher and a worker reaching into the pickup bed. Each shaded sprite turns toward its own work point as the camera moves.

The two inspectors and extinguisher carrier follow the stranded car's heading. The radio operator and equipment handler stand beside the pickup. The road query grounds each figure individually. All five appear with the pickup and clear the scene before flatbed loading.

Run `--path . --script tools/validate_recovery_visuals.gd -- --capture` to check the five distinct sprites, pickup arrival, loading clearance and tow. Screenshots go into `builds/`.

Artwork was generated and refined with the built-in image generation tool. Generation prompt:

> Photorealistic transparent sprite atlas of two separate male motorsport safety workers in orange fireproof coveralls, reflective silver bands, white protective helmets, gloves and black safety boots. One kneels on one knee reaching forward to inspect an unseen race car at about 45 cm above ground; the other bends forward with knees bent and reaches down toward cockpit/bodywork at about 80 cm. Both face right, look busy working, have credible anatomy and detailed fabric under neutral soft daylight. Full bodies, generous transparent margins, clear separation, same baseline and consistent human scale. No car, floor, scenery, text, logos or watermark; no cartoon or low-poly rendering.

Refinement prompt:

> Preserve the two orange fireproof safety workers and their poses, clothing, white helmets, faces, gloves and boots. Remove all orange glow, grey haze, shadows and background pixels outside the silhouettes. Use tight transparent alpha edges, keep full bodies and separate the figures.

The built-in image generation tool used the original workers as its wardrobe reference for the support atlas.

> Create one transparent game sprite atlas, a wide landscape sheet with three separate, evenly spaced full-body photographic cutouts in one row, one centered in each third. Reference image is wardrobe and photographic style only. Three different circa-2001 American open-wheel track safety crew in orange fireproof suits with silver reflective bands, white open-face motorsport helmets, black gloves and black boots. Left: a standing crew chief in right-facing three-quarter profile speaking into a black handheld radio. Middle: a responder in right-facing profile taking a purposeful step, carrying a portable red fire extinguisher by the handle at thigh height, unobscured silhouette. Right: a crew member in right-facing rear three-quarter profile, feet apart and arms reaching forward at lower chest height to retrieve gear from an unseen pickup bed. All three look to image right. Natural anatomies, visibly different poses, realistic protective clothing, soft neutral daylight. Match human scale; align boot soles on a common baseline. Generous clear gutters and margins on every edge, no touching. True transparent background right up to the cutout edges, no floor, shadows, halo, backdrop, lettering or vehicles.
