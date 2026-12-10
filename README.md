# Little Industries

Build a small manufacturing company at the end of an unfinished railway. As you supply the valley, towns grow, tracks extend and your first workshops become part of a much bigger operation.

This Godot prototype opens to a title screen and an empty depot. Start a game, turn the isometric view, or use the depot menu to save and return to the title. **Continue** reopens the saved depot. **Settings** controls master volume and screen orientation on Android. Desktop players can resize the window to try the landscape layout.

- [Game design guide](docs/game-design-guide.md)
- [Design bible](docs/design-bible.md)
- [Development and asset guidelines](AGENTS.md)

## Android

Download `LittleIndustries.apk` and its checksum from the [latest GitHub release](../../releases/latest). The workflow tests each commit pushed to the default branch, then publishes a numbered, signed APK for each passing commit. The package is `dev.maccam912.littleindustries`. Later numbered APKs use the same key so Android can update the app in place.

## Development

Install Godot **4.7.2** and Git LFS. After cloning, run:

```sh
git lfs install
git lfs pull
tools/check.sh
godot --path .
```

The check script imports resources and runs the save and settings smoke test. Set `GODOT_BIN` if your 4.7.2 executable has a different name or path. For a local Android debug export, install matching export templates and configure the Android SDK and JDK in Godot.

```sh
mkdir -p build
godot --headless --path . --export-debug Android build/LittleIndustries-debug.apk
```

The game stores its single depot and independent settings in Godot's `user://` directory. Starting a new game asks before replacing an existing depot. **Save Game** and **Save & Return to Title** commit the current view. Android also saves the view when the app goes to the background.

GitHub Actions uses the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` for release signing.
