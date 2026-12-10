# Little Industries

Build a small manufacturing company at the end of an unfinished railway. As you supply the valley, towns grow, tracks extend and your first workshops become part of a much bigger operation.

This prototype plays the first chapter, **The Timber Settlement**, in about an hour. Turn a spruce valley into a working depot: fell timber, saw boards, make crates, quarry and dress stone, and fill orders that leave on the daily freight. Grow the village of Riverbend so you can hire more workers, upgrade buildings in place, and finish the railway bridge that carries the line on to the next chapter.

Every worker in the valley is simulated and drawn doing their actual job: felling trees, carrying loads, pushing carts, sawing and building. The game plays in portrait or landscape.

### Playing

- Follow the goal card at the top. **Show me** opens the right panel or points the camera.
- **Build** places buildings. Placement starts on a spot that works, and haulers bring the materials.
- Tap a building to see what it is doing, why it is waiting, and what to do about it.
- **Production** names the depot's biggest problem. **Orders** shows the freight, standing orders, Riverbend's homes and the bridge.
- Drag to move, pinch or scroll to zoom. The turn buttons, or **Q** and **E**, rotate the view a quarter turn.
- Keyboard: **Space** pauses, **1** to **3** set the speed, **B**, **P**, **O**, **S** and **V** open the panels, **R** turns a building while placing it, **Esc** goes back.

- [Game design guide](docs/game-design-guide.md)
- [Design bible](docs/design-bible.md)
- [Development and asset guidelines](AGENTS.md)
- [Art sources and pipeline](art/README.md)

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

The check script imports resources, then runs two headless tests. `tests/sim_test.gd` checks that a save resumes exactly and that a scripted player finishes the chapter in 40 to 75 minutes. `tests/smoke.gd` drives the real scenes: title, new game, placing a building, mouse and touch input, every panel, the menu, saving, settings and continuing. Set `GODOT_BIN` if your 4.7.2 executable has a different name or path.

Other tools:

| Command | Purpose |
| --- | --- |
| `godot --headless --path . --script res://tests/balance.gd -- 80` | Play the chapter with the scripted player and print a timeline |
| `godot --path . --resolution 540x960 --script res://tests/ui_shot.gd -- shot.png 12 orders` | Screenshot the game after 12 minutes with a panel open |
| `tools/bake_art.sh` | Render the sprites in Blender and pack the atlases |
| `tools/make_icons.py` | Write the interface icons |
| `tools/generate_sfx.py --all` | Generate missing sounds with ElevenLabs |

For a local Android debug export, install matching export templates and configure the Android SDK and JDK in Godot.

```sh
mkdir -p build
godot --headless --path . --export-debug Android build/LittleIndustries-debug.apk
```

The game stores its single depot and independent settings in Godot's `user://` directory. Starting a new game asks before replacing an existing depot. The depot saves every 45 seconds of play, from the menu, when returning to the title, on quit, and when Android sends the app to the background.

## Assets

The sprites are original Blender models baked to atlases; see [art/README.md](art/README.md). The interface icons are drawn by `tools/make_icons.py`. The sound effects were generated for this project with ElevenLabs Sound Effects from the prompts in `tools/generate_sfx.py`; see [assets/audio/CREDITS.md](assets/audio/CREDITS.md). Fonts are Barlow Condensed and Source Sans 3 under the SIL Open Font License, with their licences beside them in `assets/fonts/`.

GitHub Actions uses the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` for release signing.
