# Little Industries

A production and industrial management game about building up a small manufacturing company in an undeveloped mountain valley, gradually supplying the construction of entire towns, industries and a railway network.

The factory is something you nurture. Every machine you build should feel like an investment in something bigger.

The visual direction is a living miniature industrial world, somewhere between Little Big Workshop, Townsmen and a model railway. The images are references for mood and scale. See the [design bible](design-bible.md) for the game's own visual language.

- [Pets (Archipelago), Puzzle Breakers](https://images.openai.com/static-rsc-4/_1unkHsDHmjf_qR0QzJXPmWo1rxazv0nnM9jeBESZcXmrikNqR0v78ZYb0qyA4lo8_drM5gaRKStO-QsgKv3tZzVXuzG59ZBWsxbC9DH6W650GmdZmPgLl_g7oi-ueNbuo1as_a-KQu5bTnboY7QscGGgyF4gfNOttWPfWQuhOsstJmoZi1suvMk4CekA4l0?purpose=fullsize)
- [Voxel Tycoon](https://images.openai.com/static-rsc-4/b52b-TR-JbF7-BxH4fUZIaRtbVUwyUdA1ztgXJTbWpX3uxr0GIL_dNNfgA7cvX7yysefb10yQ_AQvianuPBf29h_J8wkt0hHuCOLqiJ__8PAURxLANMHS-JhjskDSBxJ4VF-9HXxN3VrS7Nh8mxAmqE8cA8PcQyz23Dsdd20o1qQXIV1-xNuoo7XE-KxxfWz?purpose=fullsize)
- [Isometric construction assets, Pixaise](https://images.openai.com/static-rsc-4/h2ktj6XgyNlLSkhPNl-vFPtSa8iStRAqOCUCTzYjlWbsCntfVmLsqTINWXAd08c78E0OfVMBrf5-CHyY5ixkDpP5wgB3vwtMlOJkjpvHrFUXtRBVkDDAI9qR1tTrnXa2T-cudU-YKJXCXtON-1rGRPGFZE6MZ7Ykh2bkjXVuNmuYFQNnCdkqp03ufrqkkcet?purpose=fullsize)

## 1. The premise

You inherit a little industrial depot at the end of an unfinished railway. You have a few workers, some money, a warehouse and access to a forest.

Beyond your depot is an entire undeveloped valley. Communities need houses, bridges, agricultural equipment, electricity, schools, machinery and eventually sophisticated industrial goods.

You're going to manufacture them.

As you fulfill construction contracts, the valley physically develops. Towns grow, railway tracks extend, mines open and new customers appear. The things you produce have a visible purpose beyond making a number go up.

## 2. The core gameplay loop

| Step | What you do |
| --- | --- |
| Extract | Harvest trees, mine ore and grow crops. |
| Refine | Produce lumber, metals, flour and chemicals. |
| Manufacture | Make components, tools and finished goods. |
| Deliver | Load orders onto departing freight trains. |
| Reinvest | Buy equipment, hire workers and expand. |

New infrastructure creates new customers, resources and manufacturing opportunities. The cycle repeats at increasing sophistication.

There's always something productive to do, but you're also perfectly welcome to sit back and watch your operation work.

## 3. Production without conveyor belts

All stations draw from and deposit into a shared inventory, with workers and little vehicles physically transporting goods between buildings.

You place buildings, assign recipes, prioritize production and manage capacity. You don't have to manually route individual items. In an early chain, the forestry camp supplies logs to the sawmill. The sawmill makes boards for the crate workshop. All three use shared stock.

Later, that same sawmill supplies houses, railway sleepers, tool handles, furniture, packaging and machinery. Your original investment remains useful hundreds of contracts later.

Each station can have:

- An assigned recipe or production queue.
- A target inventory level.
- An assigned number of workers.
- Equipment upgrades.
- Production priority.
- Actual and theoretical throughput statistics.

You could tell a workshop to maintain 100 wooden gears in storage, for instance. When stock falls below that amount, it automatically resumes production.

## 4. Bottlenecks are the main puzzle

You should be able to see exactly where your production is being constrained and incrementally fix it. Tap a finished item to see its entire upstream dependency tree, utilization and estimated production time.

### Production inspector example

The live simulation shows 3 finished crates per minute and $54 in gross sales per minute.

| Facility | Stations | Actual / capacity | Utilized |
| --- | ---: | --- | ---: |
| Forestry camp | 1 | 6 / 6 logs per minute | 100% |
| Sawmill | 1 | 12 / 12 boards per minute | 100% |
| Crate workshop | 2 | 3 / 4 crates per minute | 75% |

**Timber and milling capacity reached.** Increase both forestry and milling capacity to fully supply additional assembly demand.

## 5. Progression

New possibilities open when you complete meaningful regional projects.

| Chapter | Production | Main objective | Visual reference |
| --- | --- | --- | --- |
| 1. The Timber Settlement | Logging, sawing, firewood, crates, furniture and basic construction | Construct a railway bridge across the river. | [Low Poly Game Assets Animation, CG Cookie](https://images.openai.com/static-rsc-4/bzeuKkgF75X0pKkFZGnrOXC0Lb9IW35QgePT43z3xoEAW1Y9doDpt9iV_D_fArKD5sqE_qj93pDdSOWqqxk3bEVeknKvveb2QMQI3valD0_96kk_b4GlWgsdW6ARmhVTcXsK-MAe67ESuqxvMnjwDAalSMbLlsO1xxXFtCiqM7McGq6pUVLCXzTnWSJ6MeKy?purpose=fullsize) |
| 2. The Iron Hills | Mining, charcoal, iron, bricks, fasteners, tools and rails | Connect a mining settlement to your railway. | [Ravenwood Fair](https://images.openai.com/static-rsc-4/YC7IX_s0GX2rAl3JaL2YatkHiNpr1cxfqB6OkPBSoL5Rnb6pCNIArP_mmDCz3gCGFtO5fHa1i_u05EEP3sStve1QRogdldBSuuZYgUBEg5YnCGM1Qq9XsW-yTPQD287xxSc-jwTC5aFdAF9k9AUz5PzwiG9tg4Ri14SNufOJxDIU8vTjJjdrXVQ6Cwlrk2MF?purpose=fullsize) |
| 3. The Agricultural Plains | Wheat, flax, livestock, milling, textiles, food processing and fertilizers | Establish a self-sufficient regional town. | [My Little Farmies on Steam](https://store.steampowered.com/app/789100/My_Little_Farmies/) |
| 4. The Electric Age | Copper wire, generators, motors, steel, glass and powered machinery | Electrify the valley. | [Hydroelectric dam illustration, rawpixel](https://images.openai.com/static-rsc-4/_vD-WYnAgo0yiqLwbhoYSt_KURSx5NdsOAxHS_WLHOIEIDgMj7PcdRQyE7dm3lKXLJa3rdfnf7xsuBJJFaDF3Gwx-LIgh0eGpu3ne9szcwoBZyuqE553modvnEc54w8amhJsqwDF95DMCpoOy50JlGvaGajYp6xiwRUakArkn8dvEKF-iZ9Q-N7VqNxkBs9-?purpose=fullsize) |
| 5. The Industrial Powerhouse | Precision components, locomotives, automobiles, pumps, scientific instruments and advanced alloys | Become the manufacturing hub for the entire region. | [Isometric city game reference](https://images.openai.com/static-rsc-4/9TWb0ghxYnRusWyuK6vPiOAQb4ompCjQPPtfrBJyfW4FrBGYGRgc1xpjSpl1Jbj-uUCZOKUQ9KlKq9MtqShF3-mPVs1wu01r1o6evhWGzwLAmfBafCuro34k8g9vMoUxtbE4M_9yBXtkOTLMpWr253scusFyyWjcXKPQJGPEpT4EvSWSTsmqYB_X8ntfSM52?purpose=fullsize) |

Each chapter introduces additional resources, production facilities and customers into your existing economy. The earlier industries stay useful.

## 6. Equipment upgrades

One of the most satisfying aspects should be watching the technological evolution of your workshops.

| Facility | Basic | Improved | Advanced |
| --- | --- | --- | --- |
| Sawmill | Hand saw | Circular saw | Automated mill |
| Mine | Pickaxes | Pneumatic drills | Excavators |
| Metal shop | Hand forge | Power hammer | CNC mill |
| Farm | Manual labor | Tractor | Combine |
| Assembly | Workbench | Powered tools | Robotic cell |
| Transport | Handcart | Forklift | Electric freight vehicle |

Upgrades happen in place, often requiring components you manufacture yourself.

For instance, building your first electric motor might initially be a difficult, expensive undertaking. Once you manufacture enough of them, you can retrofit your old sawmills, increasing their throughput. Then your improved sawmills help you afford more advanced manufacturing equipment. Your factory effectively participates in its own technological development.

## 7. Contracts and quests

There are four simultaneous kinds of objectives.

- **Standing orders** provide recurring income. Supply 20 crates and 40 boards per freight departure. The order automatically renews. Customers who keep getting full freights offer better terms, and the player chooses between a bigger order and a better price. A bigger order needs more benches and wagon space. A better price rewards a full train.
- **Telegrams** ask for a batch of something the valley already makes, within two or three freights. Finishing in time earns a premium. Declining or running late costs nothing, so they are a temptation and never a punishment.
- **Special orders** are optional. The local school needs 30 desks, 60 chairs and 10 bookshelves. The order pays a premium and unlocks additional furniture recipes.
- **Regional projects** are major milestones. The hydroelectric dam unlocks regional electricity, powered equipment and electrical manufacturing.

| Hydroelectric dam materials | Delivered / required |
| --- | ---: |
| Concrete | 450 / 600 |
| Steel beams | 85 / 200 |
| Copper wire | 120 / 120 |
| Turbines | 1 / 4 |

Standing orders keep your existing manufacturing facilities relevant. Special orders encourage occasional changes in production. Regional projects provide ambitious long-term goals.

Projects should wait on production, not on the bank balance. A project the player can't yet supply gives them something to build. One they can't yet afford only gives them something to wait for. Price projects so that saving up overlaps with work already under way, and size quantities so that no single ingredient holds a project up long after the rest has arrived. Building sites get scarce materials ahead of hungry workbenches.

There should always be something achievable in the next five minutes, something achievable in the next hour and something you're working toward over several sessions.

## 8. Make it feel alive

Workers should visibly carry materials, operate machines, load carts and take breaks. Smokestacks should emit smoke proportional to activity. Furnaces should glow when operating. Logs should accumulate outside the sawmill. Forklifts should scurry between buildings.

When a freight train arrives, workers rush to load it. You watch the little locomotive depart with the goods you've spent the last twenty minutes producing.

Use positional sound for hammering, saws, machinery humming, birds, train whistles and the occasional steam release.

You should be able to hide the entire UI and enjoy watching your industrial diorama.

## 9. Mobile interface

Design portrait-first, with an optional landscape layout. Use a zoomable isometric view, large touch targets and contextual bottom sheets. Tap a building to inspect it without navigating away from the factory.

A conceptual HUD shows $12,480, 18/22 workers and Day 14. The Sawmill II sheet shows that it's producing boards at 12/min with 100% efficiency and 2/2 workers. The upgrade costs $1,200. The main destinations are Build, Production, Orders, Stock and Valley.

Include a global production dashboard where you can sort every product by shortage, surplus, profitability or utilization. That becomes particularly useful once you have dozens of buildings.

## 10. Depth without frustration

| Mechanic | Interesting decision |
| --- | --- |
| Alternative recipes | Charcoal versus coal versus electricity |
| Byproducts | Turn sawdust into fuel or particleboard |
| Worker specialization | Train existing workers or hire more |
| Research | Invest money in new equipment or immediate capacity |
| Inventory targets | Balance stockpiling against working capital |
| Output space | Each product fills its own rack, so a surplus of one never stops the rest |
| Recycling | Burn a surplus for a tenth of its value, or hold it for an order |
| Freight capacity | Add another wagon, up to seven, or give the space to the goods worth most |
| Customer terms | Take a bigger order or a better price |
| Yard layout | Crews walk up to 30% faster on well-trodden lanes |
| Quality | Manufacture ordinary or premium goods |
| Automation | Free workers from repetitive tasks |

Avoid machine breakdowns, employee micromanagement, mandatory resets, punitive deadlines, resource deposits that permanently run dry and intrusive survival mechanics. Problems should generally be opportunities to improve production.

## 11. How much content could it have?

| Content | Design target |
| --- | --- |
| Raw resources | 15–20 |
| Facility types | 25–35 |
| Goods, including raw materials | 60–75 |
| Campaign length | About six and a half to eight hours of valley time for the scripted player, longer for a first play |

These are design targets and still need playtesting. Adding items and recipes should be largely data-driven. An advanced product such as an industrial pump can draw on different parts of the production network, and generated contracts can exercise that network. Complex products consume simpler ones, keeping the earlier lines useful.

## 12. How to build it

Use Godot and stylized 2D graphics. Render the depot as a rotatable isometric diorama with four snap views, taking the quarter-turn camera interaction of the first RollerCoaster Tycoon as a reference.

Keep the economic simulation separate from presentation. The simulation maintains inventory, production jobs, labor, contracts and throughput. Workers and vehicles visualize actual logistics jobs. Animation and physics sit outside the economic clock. This supports fast-forward, saving, offline production and automated balancing tests.

The first playable version is deliberately small.

- One expandable depot.
- Six production buildings.
- Twelve items.
- Ten workers.
- Twenty contracts.
- Three equipment tiers.
- One major railway construction project.
- Pause, 1×, 2× and 5× simulation speeds.

Aim to make the first hour genuinely fun before adding the rest. Play without mandatory real-world waiting or energy systems.

## The feature to protect above everything else

You never outgrow your old factory. You grow into it.

I want you to be twenty hours into the game, manufacturing locomotives, and notice that the original little sawmill you built five minutes into the game is still churning out boards for freight wagons.

You tap it, install a motor that you manufactured yourself, watch its production rate double, and then discover that your forestry operation is now the bottleneck.

And there goes another twenty minutes.
