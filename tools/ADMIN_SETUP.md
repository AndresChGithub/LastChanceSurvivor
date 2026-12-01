# Local administration

1. Apply the patch and run Last Chance Survivor once. Existing accounts and worlds are migrated automatically; accounts default to `player`.
2. Register an account normally if you do not already have one. Close the game and Godot before changing the database. Back up `last_chance_survivor.db` if it contains important saves.
3. Open a terminal in the project root. On Windows, run `py -3 tools/promote_admin.py` (or `python tools/promote_admin.py` if that is your Python 3 command).
4. Enter the exact username, then confirm with `y`. No password is stored or printed by the tool.
5. Reopen the game and log in normally. The Administration button appears for that account.

The default database is `%APPDATA%\Godot\app_userdata\LastChanceSurvivor\last_chance_survivor.db` on Windows. If your project uses another path, run the tool with `--db "path/to/last_chance_survivor.db"`. The utility uses only Python's standard library.

In Administration, select an account to view lifetime statistics, rename the account, or select one of its worlds and edit wood, stone, fiber and meat quantities. Changes are saved immediately. Unvisited worlds and dead runs cannot receive resources. Administrative edits do not alter lifetime statistics. No password hashes or salts are displayed.

Regular signup never creates admins. All management methods check the signed-in role against the local database. This is local-only application access control: someone with direct access to the computer/database can still edit it. It is not a secure online service or cross-device administration system.
