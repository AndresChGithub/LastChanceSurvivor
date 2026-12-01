# Last Chance Survivor: Windows and Android

This is an incremental source patch for LastChanceSurvivor(6).zip. It is not a compiled APK or EXE. Close Godot before copying the files into the project root. Keep a backup. The same source code exports into two distinct packages; the existing Windows controls remain unchanged.

## Controls

- Windows PC: WASD/arrow keys, mouse interaction, E to eat, 1–6 hotbar, 7 bag.
- Android Mobile: left joystick moves the player (including walking into Login/Signup at the entrance); right Interact attacks the nearest enemy in melee range, or harvests the nearest resource if no enemy is in range. Select Meat and tap Eat. Tap menu, craft and inventory buttons. Release joystick before manipulating menus or dragging inventory stacks. Closing crafting restores the joystick; no gameplay pause is added. Death hides the touch controls.
- Preview the Android controls using a mouse on PC: from a terminal, run the Godot executable with `--path . -- --mobile-preview`. Use your own path to Godot. Normal F5 runs the desktop version. This preview is not a multitouch or APK test.

## Export setup (Windows)

1. Godot > Editor > Manage Export Templates. Download and install templates matching the exact editor version (the project was using 4.7.2). Do not mix engine/template versions.
2. Install OpenJDK 17 and Android Studio (or its standalone SDK tools). In Android Studio SDK Manager install Android SDK Platform 35, Build-Tools 35.0.1, Platform-Tools, Command-line Tools (latest), CMake 3.10.2.4988404 and NDK 28.1.13356709, as described by the Godot 4.7 export guide. Accept SDK licenses. If the editor requires other versions, follow its matching version guide.
3. In Godot Editor > Editor Settings > Export > Android, set Java SDK Path to the JDK 17 folder and Android SDK Path to the SDK folder (typically `%LOCALAPPDATA%\Android\Sdk`).
4. Open Project > Export. Two presets are provided: Windows PC and Android Mobile. Create the destination directories outside the repository (`../LCS-builds/Windows` and `../LCS-builds/Android`), or choose other paths.
5. Android Mobile: confirm ARM64-v8a is the only enabled architecture, APK format, Gradle build disabled, signing enabled. The existing SQLite extension ships with ARM64 debug and release Android binaries, not ARMv7 or x86. Export Project with Export With Debug enabled for a sideloadable APK. Godot uses a debug signing key (configure it if the editor asks). No private keys or passwords are supplied in this patch.
6. Copy the APK to your Android phone and open it. Allow installation from the specific app you use to open the APK if prompted; do not disable broader device protections. Alternatively, with USB debugging enabled and your own phone authorized, use `adb install -r LastChanceSurvivor.apk` from the SDK's platform-tools directory or deploy from Godot. An existing installation with a different signing key cannot be updated in place. Uninstalling normally removes local data, so do not uninstall a valuable save without a backup.
7. Windows PC: choose that preset and Export Project. Keep the EXE, PCK and SQLite DLL(s) together in the exported directory; send the complete folder as a ZIP, not just the EXE. The Android build has its own APK and database, independent of the Windows database.

Official guides:
- https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html
- https://docs.godotengine.org/en/4.7/tutorials/export/exporting_projects.html

## Verification

This patch adds three joystick math tests to the existing headless suite. Run `godot --headless --path . --script res://tests/run_tests.gd` with the actual engine executable. No runtime tests or Android builds were executed in the patch preparation environment.

On Windows, verify no touch overlay appears, normal movement and clicking work, and existing accounts/worlds load. On Android, verify landscape layout; joystick and second-finger Interact/Eat; registration and login; world creation; harvesting, crafting, inventory tapping and dragging; combat, eating, death/restart; save-and-exit and relaunch; profile stats. Menus may use the native keyboard. Only claim Android support in the report after successful real-device tests. Existing local accounts are not synchronized across devices. Multiplayer and mobile administrator provisioning remain outside scope.
