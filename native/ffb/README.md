# Windows force-feedback extension

Independent optional GDExtension: `IndyForceFeedback`, Godot 4.7+, Windows x86-64.
The Rust wrapper uses the project's pinned godot-rust 0.5.5 dependency; a small C++
bridge owns DirectInput COM interfaces and a finite-duration constant-force effect.

Build from the repository root with `./tools/build_force_feedback.ps1` (or
`-Profile debug`). Requires Rust's MSVC toolchain, Visual Studio C++ tools and the
Windows SDK. The script locates MSVC/SDK tools, builds the bridge as a static
library, runs locked Cargo, and copies the DLL to `game/input/native/bin/`.
Build outputs are ignored. Close Godot/game instances holding the DLL before
rebuilding it. The existing AI build cache is reused; no new third-party dependency
is introduced beyond godot-rust.

Methods: `devices()` (enumeration only), `open_device(instance_guid, hwnd)`,
`input_state()`, `set_force(normalized_signed_force)`, `close_device()`, `status()`.
`devices()` includes USB vendor/product IDs to match differently named SDL inputs.
Enumerate before opening; `open_device()` reuses that list without scanning USB.
The application explicitly selects the wheel by DirectInput instance GUID; the
Godot/SDL calibration GUID is a different identifier. The native backend validates
the process/window and foreground state. `open_device()` creates a zero-magnitude
effect; `set_force()` renews it for 100 ms. Invalid force, focus loss or device
errors release output. Destruction stops effects, restores the previously readable
autocenter setting, unacquires the device, and releases COM references.

Object GUIDs are mapped to the requested `c_dfDIJoystick2` offsets. Native offsets
reported by `EnumObjects` are not interchangeable with those buffer offsets: the
G29 reports native X at 4 while `DIJOFS_X` is 0. A one-axis effect uses direction 0.

See [setup, force model and verification](../../docs/force_feedback.md).
