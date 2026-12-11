# Working on Little Industries

Read the [game design guide](docs/game-design-guide.md) for gameplay and the [design bible](docs/design-bible.md) for art, layout and interaction. Keep the factory worth investing in. Preserve facility identity through in-place upgrades, keep early products useful, and give shortages clear causes and actions.

- Build for Godot 4.7.2 with the Compatibility renderer. Use original 2D isometric art, four snap views and a shared world coordinate system. Test mobile controls in portrait and landscape.
- Keep economy, inventory, workers, orders and simulation time independent of visuals. Render the actual state and logistics jobs. Use stable identifiers for save data and data-driven items, recipes and contracts.
- Model original sprites in Blender and bake them with the project's orthographic cameras. Keep editable models and their facing, footprint and pivot notes in `art/`. Put Godot-ready exports in `assets/`. Check transparency, palette, projected footprint and in-game readability for all four facings. Keep words and numbers in Godot controls. Generate sound effects with ElevenLabs and keep their prompts in `tools/generate_sfx.py`.
- Include third-party assets only when their license permits redistribution. Record creator, source and license alongside the assets. Bundle fonts and sounds for offline use. Keep service credentials outside Git.
- Track binary art, font and audio formats with Git LFS. Commit the text import settings and resource UID files. Keep generated build output and Android signing material out of Git.
- Run `tools/check.sh` before pushing. Verify Android interaction on an emulator or a device when touch, layout or resume behavior changes. Confirm the Actions run and its signed release separately.
