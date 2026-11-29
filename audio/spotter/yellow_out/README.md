# Yellow out

Drop your "yellow flag / caution is out" voice clips directly into this folder.
Supported formats: `.wav`, `.ogg`, `.mp3`. Filenames are unrestricted.

One random clip plays immediately whenever a new race caution is thrown for a
cause other than debris, including manual and incident-triggered cautions.
Debris cautions use [`yellow_out_debris/`](../yellow_out_debris/) instead.
It interrupts an older spotter call. Additional incidents during an existing
caution do not repeat the call,
including an announced restart being waved off while the track is still yellow.

An empty folder stays silent and does not interrupt an existing call.
Let Godot import new clips, then restart the session to load them.
See [the spotter guide](../../../docs/spotter_audio.md) for settings and events.
