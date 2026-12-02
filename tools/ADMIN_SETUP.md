# Local administrator setup

1. Launch the game and register a normal account.
2. Close the game and Godot. Back up the database if needed.
3. From the project folder, run the command below with Python 3 installed.

```sh
py -3 tools/promote_admin.py
```

Enter the existing username and confirm with `y`. Log in again to see the Administration button.

On Windows the default database is `%APPDATA%\Godot\app_userdata\LastChanceSurvivor\last_chance_survivor.db`. Use `--db "path/to/last_chance_survivor.db"` to specify a different file.

Administrators can view accounts and worlds, rename accounts, and edit resource quantities for active saved runs. This only affects the local database; it is not remote administration or protection against direct access to the database file.
