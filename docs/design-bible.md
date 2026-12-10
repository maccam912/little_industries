# Little Industries design bible

The valley should look like a model railway you could lean over and inspect. A building's use should be recognizable from its roof, yard and movement. You ought to be able to find the sawmill from its log stacks and see whether it's busy from the workers coming and going. The [game design guide](game-design-guide.md) sets the gameplay and progression.

## World and materials

Use illustrated 2D sprites with the slightly oversized forms of a tabletop diorama. Keep silhouettes strong at the default phone zoom. Use broad painted surfaces, small areas of wear around places people touch, and restrained contact shadows under buildings and carts.

Start with dark spruce, weathered timber, gray stone and the warm metalwork of a small railway. Add brick and iron in the hills, more open greens and straw in the plains, then ceramic insulators, copper and enamel as the valley electrifies. Keep a retrofit recognizable as the same building. A motor and belt housing can change what the sawmill does while its roof, foundation and identifying colors stay familiar.

## Color

| Role | Color | Use |
| --- | --- | --- |
| Deep enamel | `#263C3C` | Title, menus and control surfaces |
| Ink | `#182B2B` | Text and icons on light fills |
| Paper | `#F3E8CE` | Main text on dark enamel, future order sheets and labels |
| Muted paper | `#B8C6B8` | Secondary labels on dark enamel |
| Spruce | `#537869` | Established scenery and completed work |
| Sage | `#9CB3A2` | Secondary UI accents and lighter foliage |
| Brass | `#F2BA72` | Primary actions, selection and keyboard focus |
| Clay | `#E69A81` | Shortages and blocked work with an icon and a plain-language cause |
| River | `#557E8B` | Water and distant cool tones |
| Timber | `#B07745` | Wood faces, ballast edges and older work surfaces |

Keep large areas quiet so moving freight and status markers can read at a glance. Give every production state a text or shape cue as well as color. Pair text and fills for contrast, especially on the smallest dashboard labels.

## Typography and controls

Use **Barlow Condensed Bold** for the game title and major panel headings. Use **Source Sans 3** for buttons, labels, sentences and numbers. Use mixed case where possible, align comparable quantities, and put units beside rates. Use the same terms in the HUD, order sheets and inspector. The bundled fonts ship under the SIL Open Font License. [Barlow Condensed](https://github.com/google/fonts/tree/main/ofl/barlowcondensed) · [Source Sans 3](https://github.com/google/fonts/tree/main/ofl/sourcesans3)

Use enamel surfaces, paper labels and square corners with a small radius. One brass action per panel is usually enough. Use large controls with separation around them. Aim for at least 48 dp touch targets on the smallest supported layout and test on narrow portrait phones, in landscape and with display cutouts. Give keyboard focus a visible outline.

The factory stays visible when you inspect a building. In portrait, a bottom sheet opens onto production, workers and the next action. Landscape can move the same information to the side when there is room. Keep Build, Production, Orders, Stock and Valley reachable in both orientations. The starter uses the same title, depot, pause and settings flows in both layouts.

## Isometric camera and sprites

Use a 2:1 diamond in four 90° steps. Keep world coordinates, tile footprints and facility IDs stable across views. As the camera turns, project the same world coordinates and select the matching sprite facing. Keep text and HUD fixed to the screen.

Put the sprite anchor at the center of its occupied footprint at ground level. Record footprint, pivot and facing order alongside source art. Match tile scale and ground contact across adjacent buildings. Sort by projected ground depth and check overlaps at all four turns before approving an asset. Keep the light direction consistent across adjacent rendered sprites and across the whole scene. Use separately layered ground shadows where that helps maintain contact.

For early validation, place an asymmetric facility in all four facings, next to another building and a track. Check doors, roof details, the track approach and the order of near and far objects. Use a quarter-turn camera interaction inspired by the original RollerCoaster Tycoon with Little Industries' own assets, interface and layouts.

## Motion and sound

Let activity describe the factory. Running equipment should look different from equipment waiting for stock. Dispatching an order should put the goods on the platform, give workers something to carry and end with the train leaving. Keep workers and vehicles on paths you can follow at game speed. Tie positional sound to meaningful activity and mix it so you can still enjoy the valley when a lot is running.

## Production art

Generate original bitmap concept art and sprites with ImageGen. Start with a reference sheet for scale, facings and palette, then generate or clean up each facing against the same template. Keep source prompts and editable originals in `art/` and runtime outputs in `assets/`. Inspect transparency, shared pivots, sprite scale and readability in Godot. Keep text in the UI so it remains sharp and legible. Save reusable sounds locally and ship them with the game.
