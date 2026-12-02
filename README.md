# Last Chance Survivor

A 2D survival game made for CEN3031 at the University of Florida (Fall 2026, Group 3).

Explore a seeded world, gather resources, craft tools and fight enemies. Accounts, worlds, inventories and player statistics are saved locally using SQLite. The game supports separate player and administrator accounts. Online multiplayer and a central database were not completed.

## Running the game

Open `project.godot` in Godot 4.7.2 and press F5 after the assets finish importing. Keep the SQLite addon in the project. For the exported Windows version, extract the entire build and run `LastChanceSurvivor.exe` with its PCK and DLL files in the same folder.

## Controls

- WASD or arrow keys: move
- Left click: gather resources or attack
- 1–6: select a hotbar slot
- 7 or Bag: open the inventory
- Drag items between slots to rearrange them
- E: eat selected meat

The Android build uses a joystick and on-screen Interact and Eat buttons. Export presets are in `export_presets.cfg`; exporting requires the matching Godot templates and, for Android, the Java and Android SDKs.

## Development

`Scenes/` contains the game and menu scenes; `Scripts/` contains their logic. Sprites and audio are in `Assets/`. The `tests/` folder contains the custom test runner. To run it from the project directory (with Godot on PATH):

```sh
godot --headless --path . --script res://tests/run_tests.gd
```

For local administrator setup, see [tools/ADMIN_SETUP.md](tools/ADMIN_SETUP.md). Python is not required to play the game. The original proposal is kept in `docs/` for reference.

## Credits

Andres Chavez Palma, Yosef Gilbert, Nick Chaves and Delaney Seguin.

- [Godot Engine](https://godotengine.org/)
- [godot-sqlite](https://github.com/2shady4u/godot-sqlite) (MIT; license included in the addon)
- [Sound credits](Assets/Sounds/CREDITS.txt)

AI assistance was used in development, debugging and documentation.
