# Coming to green

Drop your "get ready / coming to green" voice clips directly into this folder.
Supported formats: `.wav`, `.ogg`, `.mp3`. Filenames are unrestricted.

One random clip plays before the pace car leaves the leader to control the field.
On the initial formation lap, it starts about eight seconds before the pace car
pulls away, or earlier if a longer recording needs more time. On caution restarts,
it plays when race control announces one lap to green. The `pacecar_in` call
follows the warning without cutting it off. Use short calls.
Restart the session after adding clips so Godot imports and loads them.

No recordings are bundled. An empty folder simply produces no audio.
See [the spotter guide](../../../docs/spotter_audio.md) for configuration and events.
