# Art sources

Every sprite in Little Industries is original. Each one is a small procedural model
written in Python for Blender and rendered to a transparent PNG. Nothing in `art/` ships
with the game: `art/.gdignore` keeps Godot out of this folder. The Godot-ready atlases go
in `assets/sprites/` and the item icons in `assets/icons/items/`.

The procedural Blender models are the editable originals for all five chapters. The
timber settlement and later campaign share the camera, sun, material palette, ground
pivot, worker scale and packing tools. Their atlases are baked independently.

## Rebuild

```bash
tools/bake_art.sh
```

This runs `art/bake/bake.py` in Blender 5.3 (set `BLENDER_BIN` to use another copy) and
then packs the sprites and builds the facility depth meshes. The starter frames go in
`art/bake/out/raw/` and the expansion frames in `art/bake/out/campaign/`. Both are
ignored by Git. To rebuild the expansion alone use `tools/bake_art.sh --campaign`.
For subsequent partial bakes, pass model prefixes such as `tools/bake_art.sh sawmill_,w_logger`
or `tools/bake_art.sh --campaign furnace_,mine_`. Packing uses Pillow and NumPy.
Set `PYTHON_BIN` to a Python installation containing these packages when needed.

| File | Contents |
| --- | --- |
| `bake/lib.py` | Camera, lights, palette, materials and modelling helpers |
| `bake/models_buildings.py` | Facilities at three tiers, station, platform, track, cottages, hall, bridge stages, sites |
| `bake/models_campaign.py` | Nineteen workshop families, regional construction, branch train, motor retrofits and locomotive assembly stages |
| `bake/models_freight.py` | Regional products, from ore and empty spools to finished motors, boilers and cabs |
| `bake/models_nature.py` | Spruce, broadleaf, saplings, stumps, bushes, rocks |
| `bake/models_people.py` | Workers by role and pose, handcarts, locomotive and wagon |
| `bake/models_items.py` | Goods piles at three sizes, carried loads and item icons |
| `bake/bake.py` | The list of every sprite, its frame size, origin and headings |
| `bake/facility_depth.py` | Samples the facility models to map each atlas frame to rectangles with a projected ground depth |
| `bake/style_test.py` | A quick style sheet render used while tuning the look |

## Projection

- **Camera.** Orthographic, 30 degrees above the ground, looking along the tile diagonal.
  A tile renders as a 2:1 diamond 128 pixels wide. The game draws it 64 units wide, so the
  bake is twice the on-screen size before packing.
- **Light.** The key light is fixed to the camera and lights every facing from screen
  left. A cool fill light comes from the right. Shadows fall on a shadow catcher and are
  recoloured to the palette's ink, `#182B2B`, during packing.
- **Palette.** The named colours in `lib.PALETTE` follow the design bible: enamel greens,
  paper, timber, spruce, river blue, brass for highlights and clay for warnings.

## Facings, footprints and pivots

- **Buildings and props** have four facings. Frame `f` shows the model turned a quarter
  turn `f` times. A building placed with rotation `r` in view `v` uses frame `(r + v) % 4`.
  Each model's yard, where goods are stacked, faces tile +y at rotation 0.
- **Workers, handcarts and carried goods** have eight headings 45 degrees apart in tile space.
  The four diagonal load facings share `assets/sprites/carry_diagonals.png`. Both cart
  tiers carry goods at the centre of the deck, 0.10 tiles forward of the cart pivot
  and 0.25 tiles high. The worker and loaded cart sort at their own ground positions.
- **Footprints.** Facilities are 2 or 3 tiles square, as in `data/facilities.json`. The
  model is centred on the footprint's centre. Cottages and the hall sit on the lots in
  `scripts/sim/world_gen.gd`.
- **Pivot.** Every frame's pivot is the ground point under the model's centre: `origin`
  in `out/raw/frames.json`, carried into `assets/sprites/manifest.json` after trimming.
  Sprites draw at that projected tile position. Facilities also use
  `assets/sprites/facility_depth.json` to interleave their walls, roof and yard furnishings
  with carts and stockpiles. A layer groups regions of the original frame within a
  six-pixel ground-depth band at 1×. The game caches the meshes for each facing.
- **Bridge.** Each stage is baked at the bridge centre, tile (48.5, 36.5). From stage 3,
  the deck and abutments draw under the land track and rolling stock. The two truss parts
  (`frontp`, `frontn`) sort at their own ground depths, 0.6 tiles to either side of the
  centre. The completed span matches the land track's sleeper and rail heights.

The later workshops all occupy 3 × 3 tiles. Their material yards face +y. The recycling
plant's fire door and ash tray also face +y, with its stack at the back on +x and the open
sorting shed on −x. It has a single tier, like the drawing office. The depot-built
locomotive and the mine shunter face +x, and the assembly bay turns the same locomotive
model to match the shed rails. Regional landmarks stand 1.5 tiles behind their workers’
delivery point. The east-bank siding, town market and hydroelectric powerhouse grow
through phases in place. The map projects the siding's curved tracks and the moving
rolling stock from the same world coordinates. Mail and mineral charters add a clerestory
postal van and an open hopper to the main-line consist.

## Packing

`tools/pack_sprites.py` trims each frame to its visible pixels and scales it to 75% (62.5%
for the bridge and platform, which are seen from far away). Each frame gets a 3-pixel
bleed, and the packer fills 2048-pixel pages. Godot imports the pages losslessly with
mipmaps. The manifests store each frame's page, rectangle, pivot and export scale. The
`campaign_atlas_*` pages contain all four orientations for the new workshops and
landmarks, piles at three sizes and eight headings for carried goods. The
`campaign_depth.json` meshes use the same surface sampling as the starter. Pages
and facility depth data load on demand. The game sets a sprite's scale to `0.5 / export_scale`.

## Checks

The packed pages were reviewed for clean transparency, shadow edges and palette, and the
game was screenshotted in all four views at several zoom levels with `tests/render_shot.gd`
and `tests/ui_shot.gd`.
