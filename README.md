# Little Industries

Build a small manufacturing company at the end of an unfinished railway. As you supply the valley, towns grow, tracks extend and your first workshops become part of a much bigger operation.

Play five chapters in the same valley. A depot saved in The Timber Settlement continues with its existing buildings, workers and orders. Finishing the bridge opens the Iron Hills and a railway advance helps fund the first mine.

| Chapter | What you build |
| --- | --- |
| The Timber Settlement | Grow Riverbend and supply the first railway bridge with stone, timber and sleepers. |
| The Iron Hills | Work far-bank ore, prove a rail profile and fit out the mine siding and its train. |
| The Agricultural Plains | Connect the orchard and grain trades, supply two market rounds and hold a valley fair. |
| The Electric Valley | Build the powerhouse and distribution grid. Fit motors from your own electrical works to the workshops that need them. |
| The Locomotive Works | Win a mail or mineral charter, assemble a steam locomotive and ride its acceptance run. Name it and commission it for daily freight. |

The scripted player finishes the campaign in about six and a half to eight hours of valley time. A first play takes longer, and fast-forward shortens it. The game records foreground play and accelerated valley time separately. For a depot started before foreground tracking, recorded play time starts with the update.

Every worker in the valley is simulated and drawn doing their actual job: felling trees, carrying loads, pushing carts, sawing and building. The game plays in portrait or landscape.

### Playing

- Tap the goal ticket to fold or unfold it. **Show me** takes you to the next job. **Visit site** checks on a building under construction.
- Choose a building in **Build**. Drag the map to move the footprint and turn the building to face its entrance toward the yard. Cancel to return to your previous view.
- Tap a building or its shortage bubble to see what it needs. Follow a missing ingredient to its supplier, then use Back to return to the original workshop.
- **Production** can show just the shops that are held up, paused, short of workers or under construction. **Stock** helps you find shortages, full stores and freight reserves.
- Every product has its own space in a workshop's yard, so a good that has backed up never stops the others. To clear a surplus, lower its target in **Stock** and tick it at a recycling plant, which opens with the Iron Hills. The crew burns only what's above the target and earns about a tenth of its value.
- Tap the crew at the top to hire someone or follow a worker on their rounds. Drag the map to stop following.
- Open **Orders** to see what will go on the next train. You can pause a special delivery and pick up where you left off.
- Fill a standing order in full often enough and the customer offers better terms: a bigger order or a better price. Pick whichever suits your benches and wagons.
- Telegrams start arriving once Riverbend has its first cottage. Each asks for a batch within two or three freights and pays a premium when the last of it leaves in time. Turning one down or running late costs nothing.
- The freight can grow to seven wagons. When orders outgrow the train, choose who gets the space.
- Crews walk faster on well-trodden ground, so the routes you use most become proper lanes.
- Tap a component on a project slip to trace it through its recipes, suppliers and current hauls. Set a freight reserve to hold material back for local work, or give a customer first call on the next train.
- Open **Valley** for engineering plans and branch freight. A drawing office builds one prototype at a time. Return trains bring ore or orchard produce back to the depot and can take empty crates out to the far bank.
- Drag to move, pinch or scroll to zoom. The turn buttons, or **Q** and **E**, rotate the view a quarter turn.
- Choose **Watch the valley** in the menu or press **H** to hide the controls. Tap the valley to bring them back. **Home** returns the camera to the depot.
- **Space** pauses and resumes at your previous speed. **1** to **3** set the speed. **B**, **P**, **O**, **S** and **V** open the panels. **R** turns a building while placing it. **Esc** goes back.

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

The check script imports resources and tests save continuity, bridge balance, regional freight, motors, engine commissioning, growing customers, telegrams, older saves and the campaign catalogue. It drives the game scenes through placement, research, order tracing, freight priority, both phone layouts, saving and continuing. Set `GODOT_BIN` if your 4.7.2 executable has a different name or path.

Other tools:

| Command | Purpose |
| --- | --- |
| `godot --headless --path . --script res://tests/balance.gd -- 80` | Play the chapter with the scripted player and print a timeline |
| `godot --headless --path . --script res://tests/campaign_playthrough.gd -- 3000 - /tmp/valley-playtest expand` | Play from a new depot to the first locomotive, writing resumable chapter saves. Replace `-` with a depot file to start from an existing save. |
| `godot --headless --path . --script res://tests/pacing.gd -- 900 - seed=7 save=/tmp/valley-pacing` | Profile the campaign: what each project waited for, quiet spells, freight fill and crew time. `save=` keeps a depot at the start of each chapter. |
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
