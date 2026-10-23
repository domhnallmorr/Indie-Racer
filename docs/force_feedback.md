# Force feedback prototype

Windows x86-64, Godot 4.7+, initially intended for the Logitech G29. The optional
DirectInput extension outputs steering torque derived from the player's existing
front tyre contact forces. It is built separately from the AI extension.

## Try it

1. Connect and power the G29 before launching the game. Keep Logitech's driver
   software available; close ICR2FFB or another application applying wheel forces.
2. This checkout already has a built DLL. After pulling source on another machine,
   run `./tools/build_force_feedback.ps1`, then restart Godot or the game.
   Building requires Rust MSVC, Visual Studio C++ tools and the Windows SDK.
3. In Options or **F10 → Controls**, retain/calibrate and enable the wheel and
   pedal bindings as usual. Scroll down to **Force feedback (Windows)**.
4. Click **Refresh wheels**, select the G29, and enable force feedback.
   Start with **Strength 20%**, **Damping 10%**, **Smoothing 20 ms**.
5. Close setup and drive forward. Normal cornering should resist turning the wheel;
   if it pulls further into the turn, change **Invert force direction** in setup.
   Tune strength after checking direction. Increase damping or smoothing if the
   wheel oscillates on straights.

The status line shows detection/driver errors, successful update count, peak
commanded force for this session and signed current output as a percentage of
the device's maximum commanded force. Opening F10 releases force, so current
output will be zero there; the update count and peak remain visible. A driver
failure stops attempts until **Refresh wheels** or an FFB setting changes. This
avoids repeatedly blocking the driving loop on a failed driver call.
Force is released while setup or the
race UI is open, during pit service, on reset, pause, lost focus, disconnect,
keyboard steering override, retirement and scene exit. Airborne cars also release
force. This first model fades force below 3 m/s and produces no reverse/stationary
steering force.

FFB starts disabled. Wheel choice, gain, damping, smoothing and direction persist
in a `[force_feedback]` section of `user://wheel_controls.cfg`, alongside the
existing calibration. Neither settings editor discards the other's section.
Without the extension, calibrated controls continue to work and the UI shows the
build instruction. Build the DLL before exporting a version that includes FFB;
the `.gdextension` descriptor declares its Windows library for export.

## Model and output

Each front tyre's lateral force is multiplied by a provisional steering trail:
10 mm mechanical plus 70 mm pneumatic, with the pneumatic part decreasing as slip
grows. This produces steering weight from actual tyre forces, aero load, banking
and grip, with lighter steering as the front tyres slide. Uneven front longitudinal
forces contribute a small scrub-radius pull. These are steering feel approximations;
the vehicle model does not currently calculate a physical aligning moment.

The summed torque uses an 800 Nm rack reference to normalize output. This leaves
headroom through fast corners; the initial 400 Nm reference flattened the normal
cornering signal at the output limit, hiding the start of a falling-force cue.
Strength remains an output cap, so reducing strength alone cannot restore a
signal already clipped before that cap. Software
damping opposes calibrated steering-wheel motion. Gain caps the combined force,
an exponential filter smooths it, and a slew limit bounds changes. Physics runs
at 120 Hz; DirectInput writes one signed constant-force effect at 60 Hz. The effect
is renewed with a finite 100 ms duration, so a stalled game cannot leave an infinite
effect playing. Native code also checks that the game owns the foreground window.

This is front-tyre steering feedback. Rear grip loss changes the cue as vehicle
motion changes the front contact forces and slips; there is no separate rear-slip
warning effect. A sudden rear breakaway therefore does not guarantee a large
advance warning at the wheel.

DirectInput requires exclusive access for FFB. While acquired, the backend also
polls the selected wheel's axes and buttons using SDL's compact offset order and
axis range. USB vendor/product IDs match the G29 even though SDL and the Logitech
driver give it different names. The existing calibration normalizes these samples; separate USB
pedals retain Godot input. Paddle rising edges shift once and matching Godot paddle
events are ignored during native polling. Releasing FFB returns input to Godot.
This path targets wheels reported as ordinary SDL joysticks; remapped gamepads
retain Godot's input path.

The reference was [gplaps/ICR2FFB](https://github.com/gplaps/ICR2FFB), particularly
its DirectInput constant-force output. This implementation uses our live physics
instead of reading the original game's memory. See also Microsoft's
[constant-force example](https://github.com/walbourn/directx-sdk-samples-reworked/blob/main/DirectInput/FFConst/ffconst.cpp)
and [SDL's DirectInput input mapping](https://github.com/libsdl-org/SDL/blob/main/src/joystick/windows/SDL_dinputjoystick.c).

## Verification and current limits

Run Godot headless with `--path . --script res://tools/validate_force_feedback.gd -- --no-telemetry`
after building. This checks force direction and symmetry, slip falloff, damping,
gain limits, 60 Hz output, release conditions, input/paddle routing, configuration
preservation and native loading using a fake output device. It never drives hardware.
Regression checks also cover failed acquisition/update latching without repeated
opens, explicit retry recovery and the G29's differing SDL/DirectInput names.
The captured `tools/fixtures/force_feedback_turn2.csv` is a 120 Hz excerpt from
the user's 13 October 2026 16:40:33 run, around 195.15–196.70 seconds with rear bar
scale 1.4. Replaying it at strength 100%, damping 10% and smoothing 20 ms verifies
no clipping, a torque drop before rear slip exceeds 6.5 degrees and bounded
software lag. The revised output falls from about 72% to 62% between rear slip
4.5 and 6.5 degrees; both points clipped with the original scale. The fitted lag
between calculated force and sent commands is about 17 ms. This is a software
replay measurement, not measured G29 motor latency.
Existing `validate_wheel.gd` and `validate_steering.gd` cover the input/steering path.

Driving telemetry now appends `ffb_enabled`, `ffb_active`, `ffb_faulted`, `ffb_gain`,
`ffb_raw`, `ffb_target`, `ffb_filtered`, `ffb_last_sent`, `ffb_send_age_ms`,
`ffb_updates` and `ffb_clipped`. Force values are normalized signed commands;
`ffb_raw` precedes clipping/gain, and `ffb_last_sent` is the most recent accepted
command (zero after release). Send age is -1 before the first command/release.
The run metadata saves the FFB model, reference and starting settings. F10 also
shows the percentage of valid force samples that clipped during the session.

`tools/probe_force_feedback.gd` enumerates DirectInput FFB devices and Godot input
devices without acquiring a wheel or applying any force. It can run headless for
DirectInput enumeration; use a normal window to initialize Godot joystick input.

`tools/validate_force_feedback_hardware.gd` runs in a focused Windows window with
exactly one connected FFB wheel. It creates the effect, sends only zero torque
at 60 Hz, polls at 120 Hz for two seconds and reports driver call timings. It
does not load a driving scene or change saved settings.

The build and automated checks passed on 13 October 2026. Testing the connected
G HUB G29 found an invalid effect-axis offset (driver-native X offset 4 had been
used instead of requested-format `DIJOFS_X` offset 0). This prevented effect
creation, while repeated acquisition attempts caused roughly 180 ms driving
hitches every two seconds. The corrected plugin created the effect successfully
and accepted 120 zero-force writes plus 240 input polls. Maximum poll/write call
times were below 0.1 ms in this diagnostic. Initial acquisition took 27–46 ms.
The user subsequently confirmed force during driving. The recorded Turn 2 spin
exposed clipping in the original force scale, now corrected as described above.
Perceived breakaway warning and the revised force scale still need a driving test.
Curb vibration, collision effects, soft steering stops and
hardware condition-effect damping are not included in this first version.
