# Indie Racer

Indie Racer is a single-player open-wheel racing sim. Drive from the cockpit or watch from onboard and TV cameras at circuits including Indianapolis, Homestead-Miami, and Texas.

Race Weekend offers solo testing, practice, qualifying, and races against AI fields, including event-specific 2001 IRL rosters. Races feature rolling starts, drafting, fuel stops, and full-course cautions with pace-car restarts.

![Trackside view of Greg Ray and Jeff Ward leading the field two abreast at Atlanta, with Director Mode timing graphics](docs/assets/atlanta-2001-director.jpg)

*The 2001 IRL field on the formation lap at Atlanta Motor Speedway in Director Mode.*

| Cockpit HUD at Atlanta | Atlanta at night | Indianapolis Motor Speedway |
|:---:|:---:|:---:|
| ![Cockpit view from the Atlanta starting grid with the race HUD and fuel panel](docs/assets/atlanta-cockpit-hud.jpg) | ![Cars running two abreast through a floodlit banked turn at Atlanta](docs/assets/atlanta-night.png) | ![Cars racing down the Indianapolis front straight past the scoring pylon and grandstands](docs/assets/indianapolis-pagoda.png) |

## Run the game on Windows

If you have a packaged build, keep the export files together and run `indie_racer.exe`.

To run from source:

1. Install **Godot 4.7.2**, the **Rust MSVC toolchain**, and **Visual Studio Build Tools** with the Desktop development with C++ workload.
2. From PowerShell in the repository root, build the required AI library:

   ```powershell
   .\tools\build_rust_ai.ps1
   ```

3. In Godot, import [project.godot](project.godot), let the assets import, and press **F5** to open the main menu.
4. Choose **Race Weekend**, select **Homestead-Miami Speedway** and **2001 IRL - Homestead**, then choose **Continue → Race**. Choose **Private Testing** for a solo run.

Use **WASD** to drive, **Q/E** to shift, and **M** to toggle automatic shifting.
Press **Esc** on track or **P** to pause and resume. Choose [**Instant replay**](docs/practice.md#instant-replay) to watch the last ten minutes from any car. The pause menu also lets you restart the session or return to Race Weekend.

[Driving and camera controls](docs/cockpit.md) · [Rosters](docs/rosters.md) · [Native build details](native/ai_kernels/README.md) · [Adding tracks and cars](docs/content_packages.md)

## Chassis showroom

Double-click `Chassis Showroom.cmd` to open a separate window with the 2001 Dallara in Hélio Castroneves’s #68 Team Penske livery and the 2001 G-Force in Tony Stewart’s #33 Chip Ganassi Racing livery. The showroom uses the source project’s car assets and requires Godot 4.7.2. If Godot is installed elsewhere, pass the path to its executable as the first argument.

Use the chassis buttons or **1** and **2** to switch cars. Left-drag to orbit, right- or middle-drag to pan, and scroll to zoom. **T** opens the top view, **R** resets the camera, and **Esc** closes the showroom.

## Sound credits

Indie Racer uses sounds from KNRMT’s [IndyCar 2003 mod for rFactor](https://www.overtake.gg/downloads/indycar-2003-by-knrmt.83829/).

## Licence

Indie Racer is free to play and source-available under the [Indie Racer Non-Commercial Licence v1.0](LICENSE). You may study, modify and share the licensed parts of the project, including free forks, builds and mods, for non-commercial purposes with attribution. Commercial use, resale and paid redistribution require prior written permission.

You may monetise Indie Racer gameplay videos on YouTube and streams on Twitch. Credit Indie Racer and link to this repository in the video description or stream information. Third-party material remains subject to its own terms.
