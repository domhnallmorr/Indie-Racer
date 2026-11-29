# Pre-race

Drop your spotter pep-talk clips directly into this folder.
Supported formats: `.wav`, `.ogg`, `.mp3`. Filenames are unrestricted.

One random clip plays when the player enters a race session, before the formation
start-preparation calls. It plays once per race entry and does not repeat on
caution restarts or car resets. Practice, qualifying and private testing stay silent.

Coming-to-green and flag calls can interrupt a long pep talk so race instructions
remain timely. An empty folder stays silent. Let Godot import new clips, then
restart the session to load them.
See [the spotter guide](../../../docs/spotter_audio.md) for settings and events.
