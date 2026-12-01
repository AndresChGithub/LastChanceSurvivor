# Last Chance Survivor

Last Chance Survivor is a 2D single-player survival game with multiple local user accounts. Players explore procedurally generated worlds, gather resources, craft items, fight enemies, manage health and hunger, and begin new runs after death. Progress and lifetime player statistics are stored in a local SQLite database. Administrators can manage local accounts and selected saved resources.

The original project proposed networked multiplayer; that functionality is not included in this version. Android touch controls and an export preset are included; device testing is separate from desktop testing.

## Run the project

Open `project.godot` in Godot 4.7.2, allow asset imports to finish, then press F5. The bundled godot-sqlite addon must remain in `addons/godot-sqlite`. The Windows PC and Android Mobile export presets are retained. Install the corresponding Godot export templates before exporting; Android also needs a configured Java and Android SDK.

Desktop controls: WASD or arrow keys to move, left-click to harvest or attack, 1–6 to select hotbar slots, 7 to expand the inventory, and E to eat selected meat. Mobile uses the on-screen controls.

## Source layout

- `Assets/Sprites`: pixel-art images; `Assets/Sounds`: audio clips.
- `Scenes/Menus`, `Scenes/World`, `Scenes/Entities`, `Scenes/HUD`: Godot scenes and the menu theme.
- `Scripts/Backend`, `Scripts/Gameplay`, `Scripts/Inventory`, `Scripts/Menus`, `Scripts/Audio`, `Scripts/Mobile`: GDScript modules grouped by responsibility.
- `tests`: automated test runner and suites.
- `tools`: local administrator setup and optional sound installer.
- `docs`: original planning notes and test case template.

## Tests and administration

From the project directory, with Godot available on PATH:

```
godot --headless --path . --script res://tests/run_tests.gd
```

To promote an existing local account, close the game and run `py -3 tools/promote_admin.py` on Windows with Python 3 installed. See `tools/ADMIN_SETUP.md`. No Python installation is required for normal gameplay.

The game saves data under Godot's `user://` directory; reorganizing the source does not change that location. Do not delete your local database when updating the project.

Repository: https://github.com/AndresChGithub/LastChanceSurvivor
