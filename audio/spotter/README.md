# Spotter clips

Each event has its own folder. Add voice recordings directly inside the matching
folder; multiple clips provide random variations. WAV, Ogg Vorbis and MP3 work.

Connected events:

- [`pre_race/`](pre_race/): one pep talk when the player enters a race session.
- [`coming_to_green/`](coming_to_green/): before the initial pace-car handoff; one lap to green on caution restarts.
- [`pacecar_in/`](pacecar_in/): when the pace car pulls away and leaves the leader in control, after the warning finishes.
- [`green_flag/`](green_flag/): when green is waved at the initial start and every caution restart.
- [`yellow_out/`](yellow_out/): immediately when a new race caution is thrown for a cause other than debris.
- [`yellow_out_debris/`](yellow_out_debris/): immediately when debris causes a new race caution, replacing the generic call.

Empty or missing event folders stay silent. Green-flag and yellow-out calls take
priority over an older spotter call. The pace-car handoff waits for a coming-to-green
warning still in progress. No spotter recordings are bundled with the project.

See [the spotter guide](../../docs/spotter_audio.md) for settings and how to wire
additional events.
