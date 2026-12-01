"""Promote an existing local Last Chance Survivor account. Close Godot first."""
import argparse
import os
from pathlib import Path
import sqlite3
import sys


def default_db():
    if sys.platform == "win32":
        base = Path(os.environ.get("APPDATA", str(Path.home() / "AppData/Roaming"))) / "Godot/app_userdata"
    elif sys.platform == "darwin":
        base = Path.home() / "Library/Application Support/Godot/app_userdata"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))) / "godot/app_userdata"
    return base / "LastChanceSurvivor/last_chance_survivor.db"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, default=default_db(), help="Override the local database path")
    args = parser.parse_args()
    path = args.db.expanduser().resolve()
    print(f"Database: {path}")
    if not path.is_file():
        print("Database not found. Launch the patched game and register an account first.", file=sys.stderr)
        return 1
    try:
        # mode=rw prevents accidentally creating an empty database.
        with sqlite3.connect(path.as_uri() + "?mode=rw", uri=True) as db:
            columns = {row[1] for row in db.execute("PRAGMA table_info(players)")}
            if not {"player_uid", "username", "role"}.issubset(columns):
                print("Run the patched game once to migrate its database, then close it.", file=sys.stderr)
                return 1
            username = input("Enter existing username: ").strip()
            row = db.execute("SELECT player_uid, role FROM players WHERE username = ?", (username,)).fetchone()
            if row is None:
                print("Account not found. Username is case-sensitive.", file=sys.stderr)
                return 1
            if row[1] == "admin":
                print("This account is already an administrator.")
                return 0
            if input(f"Promote {username} to administrator? (y/n): ").strip().lower() != "y":
                print("Cancelled.")
                return 0
            result = db.execute("UPDATE players SET role = 'admin' WHERE player_uid = ? AND role = 'player'", (row[0],))
            if result.rowcount != 1:
                print("Account changed or has an invalid role; no promotion made.", file=sys.stderr)
                return 1
        print("Account successfully promoted. Log in again to access Administration.")
        return 0
    except (sqlite3.Error, OSError, EOFError, KeyboardInterrupt) as exc:
        print(f"Setup failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
