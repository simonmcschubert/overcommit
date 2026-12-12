# Overcommit

An offline real-time strategy game for Linux. Command the red army against 1–11 rivals on the salt flats. The last sanctuary standing wins.

![Red spirits contest a gold ring on one shore while two take the short route to the rival sanctuary](docs/battle.png)

## Play

For the first install or to upgrade from a version that only opens a browser, download [the latest Linux x86-64 build from main](https://github.com/simonmcschubert/overcommit/releases/download/main-build/Overcommit-linux-x86_64.tar.gz). Quit the game, then run these commands next to the download.

```sh
tar -xzf Overcommit-linux-x86_64.tar.gz
./Overcommit/install.sh
```

Open **Overcommit** in the desktop launcher. The installer copies the executable and icon into `$XDG_DATA_HOME/overcommit` and creates `applications/overcommit.desktop` under the same data root. The default root is `~/.local/share`. No administrator access, game engine installation or network connection is needed to play. For a portable session, run `./Overcommit/overcommit` directly.

Choose **Settings → Update and restart** to get a newer build in one click. The game checks for updates only when asked. It downloads, verifies and installs the new version, then restarts with your settings and statistics intact. During a match, **Update after battle** downloads now and waits for you to return to the main menu before restarting.

## Choose your army

Open **Settings → Unit type** from the main menu or during a pause. **Sun Gate** is the default. Changing the type switches your spirits and sanctuary together, including those already on the field. The game remembers your choice. All five types have the same abilities and stats.

- **Sun Gate** marches stone arches out of a sun temple.
- **Big Shadow** pairs a chick and its wolf-shaped shadow with a wolf den.
- **Uprooted** sends walking trees from a maple shrine.
- **Hole Thief** crawls out of a treasure vault.
- **Springheel** bounces out of a wind-up workshop.

![Army and base previews in Settings](docs/armies.png)

## Choose terrain

Set **Terrain** to **Low**, **Medium** or **High** before you begin a battle. The game starts on Medium and remembers your choice. Higher settings add more lakes and mountain passes where there’s room.

- **Lakes** split the route between neighboring sanctuaries. Send spirits to the gold ring on the longer shore or target the rival base to take the shortcut.
- **Mountain passes** let you guard a gap between two ridges. To flank the defenders, send spirits around the outer end of a ridge before ordering them to attack.

## Choose a difficulty

Every army starts with five identical spirits. Before upgrades, you gain 12 spirits per minute. Each rival gains 6 on **Very Easy**, 9 on **Easy**, 12 on **Normal**, 15 on **Hard** or 18 on **Very Hard**. The main menu defaults to Normal and remembers your choice.

Every army spawns at full speed through **150 spirits**. Each additional spirit reduces spawn speed by two percentage points. At 175, the army spawns at half its upgraded rate. At **200 spirits**, spawning pauses until the army loses a spirit.

Rivals draw a personality each match. **Aggressive** rivals attack early, **Defensive** rivals keep more spirits home, **Expansionists** send larger patrols to gold rings more often, and **Opportunists** look for exposed or damaged sanctuaries. Each favors a different mix of upgrades. Look below each rival sanctuary for its style.

## Command the spirits

Point at the battlefield or minimap and press a number to send spirits immediately. These orders work with or without a selection and leave your selection and rally point intact.

- **1 Push** sends everyone at home.
- **2 Send half** sends half the spirits at home, rounded up.
- **3 Surge** sends everyone at home and draws from every gold ring, leaving one spirit at each occupied ring.
- **4 All in** sends every spirit, including guards and those already fighting.

With nothing selected, **right click** uses Push. Click a numbered button to choose a different order for the next right click. The highlighted movement mode applies to both methods.

- **WASD** pans. **Space** returns to the red base.
- **Left click** selects a spirit. Drag a box to select a group. **Q** selects the army. **Ctrl + 1–3** saves a group and **Shift + 1–3** selects it.
- **Alt + 1–6** buys one level in Manual or queues the next purchase in auto-buy, from left to right.
- **E** sends selected spirits to the pointer. They fight nearby enemies along the way, then continue. By default, **right click** uses **Advance**, which briefly breaks contact before fighting along the way.
- **R** moves selected spirits to the pointer without fighting until they arrive.
- The **Advance**, **Attack-move** and **Move only** buttons change the order for right clicks. **Shift + right click** moves without fighting for one order.
- **C** sets a rally point at the pointer without needing a selection. New spirits attack-move there, even if **Move only** is selected. Spirits already on the field keep their orders.
- You can also select the red base and right click to set a rally point. Use **Move only** or **Shift + right click** to have new spirits skip fights on the way.
- **X** recalls every spirit and resets the rally point. By default, new spirits defend home.
- On the minimap, left click or drag to pan. Use **E**, **R**, **C** or right click to give orders. All teams can see the whole battlefield.
- **Esc** pauses. **F11** toggles fullscreen.

### Read the minimap

The red bell marks home, the flag marks your rally point and the white corners show your view. Rival sanctuaries are diamonds. One dot below a diamond means 1–8 defenders, two mean 9–16 and three mean 17 or more. Hover for the exact count in the orders panel.

Gold rings are free to claim. A colored ring belongs to that army, a check marks yours and crossed swords mean the ring is contested. Hover over a ring to see its income.

Arrows show raids heading for home. The minimap times the next arrival. The warnings at the top right list each rival's force and estimated arrival time, including movement speed and planned detours. Fighting can delay arrival.

Spirits avoid cliffs and deep water. All other ground has equal movement speed. Idle spirits and those on attack-move spot enemies up to **8.25 map units** away along a clear line, enough to cover a gold ring or a mountain pass. They close to melee range to strike. After chasing for 6 units without landing a hit, they briefly return to their orders.

Spirits engage rivals before attacking a sanctuary. Up to eight can damage one sanctuary at once. The arc of candles shows the shield. A countdown shows when it will start recharging after 15 seconds without damage, then how long it needs to fill. Lost stone stays lost.

## Upgrades

Each sanctuary earns **1 gold per second**. Leave a spirit inside a gold ring to hold it. Your first four rings add **0.5, 0.4, 0.3 and 0.2 gold per second**, bringing your total to **2.4 gold per second**. A contested ring pays nobody. If you lose a ring, the others move up in capture order. Look for rings on the minimap and check your income next to your gold balance.

Kills count toward your stats but give no gold. Damaging enemy stone earns a proportional share of **30 gold per sanctuary**.

Each stat starts at **6 gold per level**. Its price rises by **1 gold every 5 levels**. For example, after buying five health levels, the next health level costs 7 gold. Your first spawn upgrade still costs 6.

Each match starts in **Manual**. Hover to preview the bonus, click to buy one level or hold **Shift** to see how many levels you can afford, up to five. **Shift + click** buys them for the displayed total, including any price increase along the way.

Each stat gets full gains for the first 60 levels. One level adds 1.3% health, 0.9% spawn rate, 1% attack rate, 1% damage, 0.08 HP per second of regeneration or one percentage point of critical chance. Spirits regenerate even during combat, up to their maximum health. Critical hits double the upgraded damage against spirits and sanctuaries. Later levels give progressively smaller gains. There is no level cap.

### Auto-buy

Choose a build below the upgrades to spend available gold immediately. The build repeats its purchase order, waiting until you can afford the next level. Rivals use the same builds and prices.

| Build | Purchase order |
| --- | --- |
| Tank | Health → Regeneration → Crit chance |
| Swarm | Health → Spawn rate → Crit chance |
| Brawler | Health → Damage |
| Burst | Damage → Regeneration → Crit chance |
| Sustained | Attack rate → Damage → Regeneration |
| Balanced | All six, from left to right |

**Custom** pauses the battle while you pick any combination in order. Click again to remove a stat. **Apply** starts buying and **Esc** cancels. The game remembers your custom order for the rest of the match.

Click a stat or press **Alt + 1–6** to buy it once before resuming the cycle. Repeat to cancel a pending purchase. Switch builds at any time or choose **Manual** to save gold. Switching clears a pending override and keeps your levels.

Ten minutes of passive income gives you 600 gold. That buys 54 levels in one stat, 67 in Brawler, 75 in a three-stat build or 86 in Balanced. All upgrades and prices reset each match. Only settings and lifetime statistics persist in `user://settings.cfg`.

## Development

Built with Godot 4.5.1 and GDScript. The game uses a fixed 10 Hz simulation with interpolated motion, a 3D terrain mesh and team-colored sprites. AI generated the artwork for this game.

```sh
godot --headless --import
godot --headless --script tests/run.gd
godot --headless --script tests/balance.gd -- 5
godot
```

The balance run plays five sets of seeded 8, 10 and 12 player bot matches, reporting levels at eight minutes, winning builds, match lengths and any unfinished after 15 simulated minutes. To export, install the matching Linux x86-64 release template and run `./linux/build.sh`. Set `GODOT` to override the editor executable. The archive is written under `build/`.

On each push to `main`, GitHub Actions stamps the workflow run number into the game, builds the archive and runs the tests. Successful builds refresh the [main-build prerelease](https://github.com/simonmcschubert/overcommit/releases/tag/main-build) with the same build number in the asset label. The Linux updater checks the archive against GitHub’s size and SHA-256 digest, extracts just the executable with `tar` and replaces it in place. The game folder must be writable and support hard links. The previous executable is restored if the new build fails to start.

Gameplay rules and bots live in `game/match.gd`. Rendering and orders use the same battlefield from `game/field.gd`. The open terrain uses a visibility graph around obstacles. `game/main.gd` handles input, `game/battlefield.gd` draws the armies, `game/field_atlas.gd` draws the minimap, and `game/interface.gd` owns the menus, HUD and settings.
