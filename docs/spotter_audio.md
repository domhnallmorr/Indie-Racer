# Spotter audio

Put recordings in the matching event folder: `audio/spotter/pre_race/`,
`audio/spotter/coming_to_green/`,
`audio/spotter/pacecar_in/`, `audio/spotter/green_flag/`, `audio/spotter/yellow_out/`,
`audio/spotter/yellow_out_debris/`, `audio/spotter/pitopen/`, `audio/spotter/inside/`
`audio/spotter/outside/` or `audio/spotter/clear/`.
Any filenames work; supported formats are WAV, Ogg Vorbis and MP3. Open the
project in Godot to import newly added recordings, then start a session.

The initial start sequence is `pre_race` -> `coming_to_green` -> `pacecar_in` -> `green_flag`.
The `pre_race` event plays one random pep-talk clip as the race scene finishes
configuring, while the session is in formation. It plays once per race entry;
caution restarts, car resets and clip reloads do not replay it. It does not play
in practice, qualifying or private testing. Empty folders stay silent. A long pep
talk can be interrupted by coming-to-green or flag calls to keep instructions timely.

On the initial formation lap, the warning uses the pace car's actual route
progress and expected leading speed to allow eight seconds before its pull-away
point, checking at 10 Hz. The speed estimate allows for acceleration to the pace
controller's upper leading speed; a slower field can produce a longer interval.
Longer recordings move the warning earlier: the lead is at
least the longest warning clip's duration plus one second. This replaces the old
15-seconds-before-green estimate, which could announce readiness after the pace
car had already left. It also follows Indianapolis's authored pull-away point.

On caution restarts, `coming_to_green` plays when race control announces one lap
to green. The `pacecar_in` event fires when the pace car actually starts pulling
away from the leader, both initially and on restarts. It does not wait until the
car reaches pit lane. If the warning is still speaking, the handoff call waits
for it to finish. An unusually short formation first supplies any missing warning,
then the handoff call. Empty warning folders allow immediate handoff playback.

Green and yellow flags discard a deferred handoff call. A waved-off restart stops
preparation audio and rearms the sequence for the next restart attempt. Finishing
under yellow may send the pace car home but does not produce a handoff call.

The `green_flag` event plays one random clip immediately when green is waved,
both at the initial start and on every caution restart. It interrupts an older
spotter call so a long advance warning cannot delay the green call. An empty
green-flag folder stays silent and leaves the older call playing. Finishing under
yellow does not trigger a green-flag call.

The `yellow_out` event plays one random clip immediately when a new caution is
thrown during a race for a cause other than debris, including manual cautions and
cautions caused by incidents.
It interrupts an older call. Additional incidents during the same yellow, including
a restart being waved off before green, do not repeat it. A subsequent caution
after racing resumes triggers a new call. It does not trigger during formation,
practice, qualifying, private testing or after the race finishes. Empty folders
stay silent and leave any current call playing.

The `yellow_out_debris` event plays instead of `yellow_out` when debris causes
the caution. It has the same immediate playback and interruption behavior, and
does not play alongside the generic call. Empty debris folders stay silent,
without falling back to the generic call. The incident system passes an explicit
`CautionCause.DEBRIS` to race control; the displayed reason text does not select
the audio event. Other caution callers keep the default `CautionCause.OTHER`.

The `pitopen` event plays a random clip when race control opens the pits under
caution, including when they reopen after a wave-around. It can interrupt an
older spotter call. A waved-off restart leaves the pits open and stays silent.

In the node's Inspector, adjust `Coming To Green Lead Seconds`, `Volume Db` or
`Enabled`. Audio is a non-positional radio voice on the separate `Spotter` bus,
audible in every camera view. Scene pause pauses playback; leaving the scene or
finishing a session stops it. Donor loop settings are disabled on private stream
copies.

Inside and outside calls use the same overlap detection as the visual spotter
while the player is driving in a running session. On counterclockwise tracks,
left is inside. On clockwise tracks, right is inside. The first call can play
as soon as the radio is free. Calls repeat while a car remains alongside and
alternate if both sides are occupied. `Traffic Call Interval Seconds` sets
the minimum time between a traffic call and the start of the preceding radio
clip, defaulting to two seconds. Traffic calls also wait for the voice to finish.
When the last alongside car clears, the `clear` event plays one random clip
after the detector's clearance delay and once the radio is free. It uses the
same two-second interval and waits if another car is alongside.

To add another event, create `audio/spotter/<event_name>/`, then call
`$SpotterAudio.play_event("<event_name>")` from the relevant race event handler.
The connected events are `pre_race` (race entry), `coming_to_green` and `pacecar_in` (starts and caution
restarts), `green_flag` (starts and caution restarts), `yellow_out` (new non-debris
cautions), `yellow_out_debris` (new debris cautions), `pitopen` (pit opening
under caution), and `inside`, `outside` and `clear` (alongside traffic).

All connected events' clips are loaded during scene setup. Additional event banks
load on their first `play_event` call. Empty/missing banks are silent. Multiple
clips are selected randomly without an immediate repeat. One voice plays at a
time; ordinary calls received while it is busy are skipped. Only the pace-car
handoff can wait for an in-progress coming-to-green warning. Flag handlers use priority playback
(`play_event(event, true)`) to interrupt the previous call. The formation warning
is consumed even if its folder is empty.
Use `reload_clips()` to refresh cached banks when developing; in normal use,
restart the session after adding or changing clips. The current export preset
includes all imported resources, including the spotter recordings.

Run `godot --headless --audio-driver Dummy --path . --script tools/validate_spotter_audio.gd` to check
race-entry pep talks, the formation trigger, clip-length-aware warning lead, handoff order, session gating,
clip discovery, start/restart/caution calls and priority playback. The validation
uses existing engine WAV assets for discovery and generated tones for playback,
without spotter donor recordings or speaker playback.

Add `--fixed-fps 120` before `--script` and `-- --integration` at the end to also
drive an AI-led formation through the actual green flag on Mile Oval and
Indianapolis, checking the warning interval before the actual pace-car handoff,
the handoff call and the initial green call.
It also exercises new cautions, debris-specific incident calls, duplicate caution
requests, waved-off restarts, repeated restarts and finishing under yellow,
confirming that audio preserves scored laps.
