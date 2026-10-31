# Player pit-box crew

`pit_marker.gd` creates five realistic photo-cutout Sprite3D figures using the same shaded, fixed-Y billboards as the canopy engineers: one standing guide with a raised hand and four kneeling tyre changers holding pneumatic wheel guns. Each axle has a changer on either side of the stopped car. Their sprites turn with the camera and mirror toward the car so their tools face inward.

`practice.gd` creates this visual crew in the player's assigned box for each loaded track/session. The guide remains 3.7 m ahead of the box centre and 1.7 m toward the infield. Changers sit at +/-1.95 m across the box and +/-1.55 m along it. All five figures are static scenery without collisions or servicing logic.

`crew_sprites.png` is a transparent atlas generated with the built-in image generation tool. Prompt: photorealistic red-overall pit crew with white helmets and gloves, one standing guide signalling with a raised hand and two opposing kneeling tyre changers holding wheel guns, isolated on transparency, no logos or text. The atlas is sampled with separate pixel regions; no image processing is needed.

Run Godot with `--path . --script tools/capture_pit_crew.gd` to verify assignment, placement, sprite count and capture detail, approach and overhead views in `builds/`.
