# Overcommit

An offline real-time strategy game for Linux. Command the red army against 1–11 rivals on the salt flats. Choose **Classic** to destroy rival sanctuaries or **Area Control** to conquer the map. The game remembers your choice and starts on Classic for new players.

![Red arches and green Springheels meet on both shores of a lagoon between two sanctuaries](docs/battle.png)

## Play

For the first install or to upgrade from a version that only opens a browser, download [the latest Linux x86-64 build from main](https://github.com/simonmcschubert/overcommit/releases/download/main-build/Overcommit-linux-x86_64.tar.gz). Quit the game, then run these commands next to the download.

```sh
tar -xzf Overcommit-linux-x86_64.tar.gz
./Overcommit/install.sh
```

Open **Overcommit** in the desktop launcher. The installer copies the executable and icon into `$XDG_DATA_HOME/overcommit` and creates `applications/overcommit.desktop` under the same data root. The default root is `~/.local/share`. No administrator access, game engine installation or network connection is needed to play. For a portable session, run `./Overcommit/overcommit` directly.

Choose **Settings → Update and restart** to get a newer build in one click. The game checks for updates only when asked. It downloads, verifies and installs the new version, then restarts with your settings and statistics intact. During a match, **Update after battle** downloads now and waits for you to return to the main menu before restarting.

Open **How to play** for a short illustrated guide. During a battle, **Controls** pauses the game and opens the command reference. Use the arrow keys or Tab to switch pages.

## Area Control

![An army of red arches fights for a rival area between two crystal ridges](docs/area-control.png)

Each army starts with five spirits and one area. The rest of the map is neutral. There are four areas per player, with a minimum of twelve. Higher **Terrain** settings close more borders with lakes and ridges. Paired chevrons mark open crossings.

Point at the battlefield or minimap and press a key. No clicking or dragging is needed.

- **Q** adds or removes a source area. Select several to attack together.
- **E** sends all spirits stationed in the selected areas to the pointer. Troops passing through keep their orders.
- **R** sends your whole army, including those on the march. Sending clears the selection. Later recruits stay where they spawn.
- **WASD** pans. **Space** over the minimap jumps to that spot. Elsewhere it returns to your starting area.

Spirits take the fewest crossings, preferring friendly areas and then shorter walks when routes tie. Arrows show the next crossing. Spirits cross individually, so a counterattack can split a column. Enemies in the same area always close in and fight. You can reinforce a fight, but the survivors must finish fighting and capturing before following new orders.

**Capture takes three seconds** alone in an area. Combat pauses the clock. Losing all your attackers resets it. Until capture finishes, the old owner can still spawn defenders. After capture, your local timer starts fresh and troops heading farther away continue marching. Empty areas stay yours and keep recruiting.

Hover to see your recruitment timer. Rival timers and final destinations are hidden. Everyone earns **1 gold per second**. All six upgrades and auto-buy still work. Your total recruitment rate and army limit both scale with the square root of your area count. Before upgrades, one area gives you 12 spirits per minute and room for 100. Four give you 24 per minute and room for 200. Production is shared evenly, and local timers keep their progress when rates change.

Recruitment slows over the last quarter of the limit. If you lose land and exceed your limit, you keep every spirit and recruitment pauses. You can retake land with a surviving army. Lose both your last area and your last spirit and you’re out. The last surviving army claims the whole map.

## Choose your army

Open **Settings → Unit type** from the main menu or during a pause. **Sun Gate** is the default. Changing the type switches your spirits and sanctuary together, including those already on the field. The game remembers your choice. All five types have the same abilities and stats.

- **Sun Gate** marches stone arches out of a sun temple.
- **Big Shadow** pairs a chick and its wolf-shaped shadow with a wolf den.
- **Uprooted** sends walking trees from a maple shrine.
- **Hole Thief** crawls out of a treasure vault.
- **Springheel** bounces out of a wind-up workshop.

![Army and base previews in Settings](docs/armies.png)

## Classic terrain

Set **Terrain** to **Low**, **Medium** or **High** before you begin a battle. The game starts on Medium and remembers your choice. Higher settings add more lakes and mountain passes where there’s room.

- **Lakes** split the route between neighboring sanctuaries. Send spirits to the gold ring on the longer shore or target the rival base to take the shortcut.
- **Mountain passes** let you guard a gap between two ridges. To flank the defenders, send spirits around the outer end of a ridge before ordering them to attack.

## Choose a difficulty

Try **Very Easy** to learn the controls. Rivals wait at least 25 seconds before giving an order. For the first 90 seconds they only target adjacent empty neutral areas in Area Control or patrol gold rings in Classic. You can still meet in the same area or fight if you attack first.

Both modes start each army with five identical spirits. You recruit 12 spirits per minute before upgrades or expansion. Normal is the default and the game remembers your choice.

| Difficulty | Rival spirits/min at start | First decision | Time between decisions | Attacks allowed after | Area Control sources per decision |
| --- | ---: | ---: | ---: | ---: | ---: |
| Very Easy | 4 | 25–35s | 18–24s | 90s | 1 |
| Easy | 7 | 12–18s | 12–16s | 60s | 2 |
| Normal | 12 | 4–6s | 6–8s | 30s | 3 |
| Hard | 15 | 1–3s | 3–5s | No delay | 5 |
| Very Hard | 18 | 0–1s | 1.5–2.5s | No delay | 8 |

On **Very Easy** and **Easy**, rivals pick a front at random in Area Control and raid the nearest sanctuary in Classic. They ignore enemy strength when choosing targets. From **Normal** up, they move their largest groups first in Area Control and weigh enemy defenses in both modes. **Hard** and **Very Hard** rivals also track rival territory and watch for competing raids.

In Classic, every army spawns at full speed through **150 spirits**. Each additional spirit reduces spawn speed by two percentage points. At 175, the army spawns at half its upgraded rate. At **200 spirits**, spawning pauses until the army loses a spirit.

Rivals draw a personality each match. **Aggressive** rivals attack early, **Defensive** rivals keep more spirits home, **Expansionists** send larger patrols to gold rings more often, and **Opportunists** favor exposed or damaged sanctuaries on Normal and above. Each favors a different mix of upgrades. Look below each rival sanctuary for its style.

## Classic commands

Point on the battlefield or minimap and press a key. Every troop command works without clicking, dragging or holding a key. You can also click a command, then left-click a destination. The buttons show how many spirits will go. Spirits fight nearby enemies along the way and continue toward the destination.

- **1 Send one** sends one spirit from home. Try it on an empty gold ring.
- **2 Send half** sends half the spirits ready at home, rounded up.
- **3 Send all** sends everyone ready at home.
- **4 All in** sends every spirit on the map, including ring guards.
- **R Regroup** redirects the whole army except one guard at each ring you occupy, even if contested.
- **C Rally** sends newly spawned spirits to the pointer. Aim at home to reset the rally point.
- **X Retreat** immediately brings everyone home without stopping to fight and resets the rally point.

To split your army, press **2** at one destination and **3** at another. Spirits already leaving home keep their orders.

### Redirect a group

Each destination gets a turquoise command flag. Its count includes spirits still on the way. Reinforcements sent to the same flag join the group. The red rally flag marks where new spirits will go.

- Point at a flag or its destination and press **F**. Then point elsewhere and press **1**, **2** or **3** to send one, half or all of its ready spirits.
- To keep the pointer on your destination, press **Tab** to cycle through groups with spirits to spare. The chosen flag turns gold on the battlefield and minimap. Press **1**, **2** or **3** to send.
- After one order, **1–3** send from home again. **Esc** cancels the choice. **4**, **R**, **C** and **X** keep their usual effects.

An occupied ring keeps one guard, even during a fight. With seven spirits at a ring, **2** sends three and **3** sends six.

Use **WASD** or click and drag the minimap to pan. **Space** centers the view on home. All teams can see the whole battlefield. **Esc** cancels a pending command, otherwise it pauses or resumes. **F11** toggles fullscreen.

### Read the minimap

The red bell marks home, the red flag marks your rally point and the white corners show your view. Rival sanctuaries are diamonds. One dot below a diamond means 1–8 defenders, two mean 9–16 and three mean 17 or more. Hover for the exact count above the minimap.

Gold rings are free to claim. A colored ring belongs to that army, a check marks yours and crossed swords mean the ring is contested. Hover over a ring to see its income.

Arrows show raids heading for home. The minimap times the next arrival. The **Incoming** panel lists forces in order of estimated arrival. When five or more rivals attack, it shows the first three and totals the rest. Click **Show all** for every arrival. Each estimate accounts for speed and planned detours. Fighting can delay arrival.

Spirits avoid cliffs and deep water. All other ground has equal movement speed. Unless retreating, spirits spot enemies up to **8.25 map units** away along a clear line, enough to cover a gold ring or a mountain pass. They close to melee range to strike. After chasing for 6 units without landing a hit, they briefly return to their orders.

Spirits engage rivals before attacking a sanctuary. Up to eight can damage one sanctuary at once. The arc of candles shows the shield. A countdown shows when it will start recharging after 15 seconds without damage, then how long it needs to fill. Lost stone stays lost.

## Upgrades

In Classic, each sanctuary earns **1 gold per second**. Leave a spirit inside a gold ring to hold it. Your first four rings add **0.5, 0.4, 0.3 and 0.2 gold per second**, bringing your total to **2.4 gold per second**. A contested ring pays nobody. The colored strip shows each army’s share of the spirits inside. When two armies contest a ring, the numbers show their counts. If you lose a ring, the others move up in capture order. Look for rings on the minimap and check your income next to your gold balance.

Kills count toward your stats but give no gold. Damaging enemy stone earns a proportional share of **30 gold per sanctuary**.

Each stat starts at **6 gold per level**. Its price rises by **1 gold every 5 levels**. For example, after buying five health levels, the next health level costs 7 gold. Your first spawn upgrade still costs 6.

Each match starts in **Manual**. Hover to preview the bonus, click to buy one level or hold **Shift** to see how many levels you can afford, up to five. **Shift + click** buys them for the displayed total, including any price increase along the way.

Each stat gets full gains for the first 60 levels. One level adds 1.3% health, 0.9% spawn rate, 1% attack rate, 1% damage, 0.08 HP per second of regeneration or one percentage point of critical chance. Spirits regenerate even during combat, up to their maximum health. Critical hits double the upgraded damage against spirits and sanctuaries. Later levels give progressively smaller gains. There is no level cap.

### Auto-buy

Choose a build below the upgrades to spend available gold immediately. Each preset upgrades its lowest-level stat first. Ties follow the order below. Rivals use the same builds and prices.

| Build | Order for tied levels |
| --- | --- |
| Tank | Health → Regeneration → Crit chance |
| Swarm | Health → Spawn rate → Crit chance |
| Brawler | Health → Damage |
| Burst | Damage → Regeneration → Crit chance |
| Sustained | Attack rate → Damage → Regeneration |
| Balanced | All six, from left to right |

For example, if you switch from Swarm to Tank with Health and Crit chance at level 5 and Regeneration at 0, Tank buys only Regeneration until it reaches level 5. Then it starts with Health again.

**Custom** pauses the battle while you pick any combination in order. Click again to remove a stat. **Apply** repeats your exact order regardless of levels and **Esc** cancels. The game remembers your custom order for the rest of the match.

Click a stat or press **Alt + 1–6** to buy it once before auto-buy resumes. Repeat to cancel a pending purchase. Switch builds at any time or choose **Manual** to save gold. Switching clears a pending override and keeps your levels.

Ten minutes of passive income gives you 600 gold. That buys 54 levels in one stat, 67 in Brawler, 75 in a three-stat build or 86 in Balanced. All upgrades and prices reset each match. Only settings and lifetime statistics persist in `user://settings.cfg`.

## Development

Built with Godot 4.5.1 and GDScript. The game uses a fixed 10 Hz simulation with interpolated motion, a 3D terrain mesh and team-colored sprites. The game uses AI-generated art, pre-rendered 3D models and original vector graphics. The heading font is DejaVu Serif. Its [font notice](art/DejaVuSerif.txt) is included in the game.

```sh
godot --headless --import
godot --headless --script tests/run.gd
godot --headless --script tests/balance.gd -- 5
godot --headless --script tests/balance.gd -- 5 areas
godot --disable-vsync --audio-driver Dummy --script tests/render.gd
godot
```

The rendering benchmark needs a display. It runs Classic and Area Control matches, then marches 480 and 2,400 spirits across the screen. Each scene warms up for 60 frames and measures 240 frames while panning. Compare median and 95th percentile frame times at the same window size and with the same graphics driver. Lower times are better.

The five spirits share [one sprite sheet](art/spirits.png). Each model has three rows of 16 frames for walking, idling and striking. Walking follows the distance each spirit travels. The other poses follow the match clock, so pausing freezes them too. [UnitArt](game/unit_art.gd) sets each model's stride length, foot position and crop. The terrain texture includes sunlight, cloud shadows, vegetation, ruins and Classic obstacles. Area Control caches its border shapes and draws the visible territories over the terrain.

The balance run plays five sets of seeded 8, 10 and 12 player bot matches, reporting levels at eight minutes, winning builds, match lengths and any unfinished after 15 simulated minutes. To export, install the matching Linux x86-64 release template and run `./linux/build.sh`. Set `GODOT` to override the editor executable. The archive is written under `build/`.

On each push to `main`, GitHub Actions stamps the workflow run number into the game, builds the archive and runs the tests. Successful builds refresh the [main-build prerelease](https://github.com/simonmcschubert/overcommit/releases/tag/main-build) with the same build number in the asset label. The Linux updater checks the archive against GitHub’s size and SHA-256 digest, extracts just the executable with `tar` and replaces it in place. The game folder must be writable and support hard links. The previous executable is restored if the new build fails to start.

Classic rules and shared combat live in `game/match.gd`. Area Control uses `game/conquest.gd` for orders, capture and bots, `game/territories.gd` for map generation and routes, and `game/area_view.gd` for borders and crossings. Rendering and orders use the same battlefield from `game/field.gd`. The open terrain uses a visibility graph around obstacles. `game/main.gd` handles input, `game/battlefield.gd` draws the armies, `game/field_atlas.gd` draws the minimap, `game/battle_hud.gd` draws the battle controls, and `game/interface.gd` owns menus and settings. Both use the drawing helpers in `game/game_canvas.gd`. The terrain mesh renders to a texture sized for the window. Panning only changes the visible region.
