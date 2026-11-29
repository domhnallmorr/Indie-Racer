# Yellow out: debris

Drop your "caution for debris" voice clips directly into this folder.
Supported formats: `.wav`, `.ogg`, `.mp3`. Filenames are unrestricted.

One random clip plays immediately when debris causes a new race caution. This
replaces the generic `yellow_out` call for that caution and interrupts an older
spotter call. Other caution causes continue to use `yellow_out`.

An empty folder stays silent; there is no fallback to the generic caution call.
Additional incidents during an existing yellow do not repeat either call.
Let Godot import new clips, then restart the session to load them.
See [the spotter guide](../../../docs/spotter_audio.md) for settings and events.
