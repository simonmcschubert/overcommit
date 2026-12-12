# Overcommit

An offline real-time strategy game for Linux. Choose 1–11 rivals on the main menu and command the red bell spirits. The last sanctuary standing wins.

![Overcommit gameplay](docs/battle.png)

## Play

Download [the Linux x86-64 archive](https://github.com/simonmcschubert/overcommit/releases) and run these commands next to the download.

```sh
tar -xzf Overcommit-linux-x86_64.tar.gz
./Overcommit/install.sh
```

Open **Overcommit** in the desktop launcher. The installer copies the executable and icon into `$XDG_DATA_HOME/overcommit` and creates `applications/overcommit.desktop` under the same data root. The default root is `~/.local/share`. No administrator access, game engine installation or network connection is needed to play. For a portable session, run `./Overcommit/overcommit` directly.

## Choose a difficulty

Every army starts with five identical spirits. Before upgrades, you gain 12 spirits per minute. Each rival gains 6 on **Very Easy**, 9 on **Easy**, 12 on **Normal**, 15 on **Hard** or 18 on **Very Hard**. The main menu defaults to Normal and remembers your choice.

## Command the spirits

- **WASD** pans. **Space** returns to the red hand.
- **Left click** selects a spirit. Drag a box to select a group. **Q** selects the army. **Ctrl + 1–3** saves a group and **1–3** selects it.
- **Alt + 1–5** buys one level of the corresponding upgrade, from left to right.
- **E** sends selected spirits to the pointer. They fight nearby enemies along the way, then continue. **Right click** does the same after briefly breaking contact.
- **R** moves selected spirits to the pointer without fighting until they arrive.
- **X** recalls every spirit to defend home and resets the rally point.
- Select the red hand and right click to set a rally point for future spirits. By default they defend home.
- On the minimap, left click or drag to pan. Use **E**, **R** or right click to give orders. All teams can see the whole battlefield.
- **Esc** pauses. **F11** toggles fullscreen.

Spirits avoid cliffs and deep water. All other ground has equal movement speed. Spirits engage rivals before attacking a sanctuary. Up to eight can damage one sanctuary at once. The candle ring shows the shield, which starts recharging after 15 seconds without damage. Lost stone stays lost.

Earn one gold per second and two per defeated spirit. Dealing permanent damage earns a proportional share of 20 gold per sanctuary. Attack rate, health, spawning, movement and critical hits each have three upgrade levels. Upgrades reset each match. Godot stores only settings and lifetime statistics as game progress in `user://settings.cfg`.

## Development

Built with Godot 4.5.1 and GDScript. The game uses a fixed 10 Hz simulation with interpolated motion, a 3D terrain mesh and hand-painted style sprites. AI generated the artwork for this game.

```sh
godot --headless --import
godot --headless --script tests/run.gd
godot --headless --script tests/balance.gd -- 5
godot
```

The balance run plays five sets of seeded 8, 10 and 12 player bot matches, reporting any unfinished after 15 simulated minutes. To export, install the matching Linux x86-64 release template and run `./linux/build.sh`. Set `GODOT` to override the editor executable. The archive is written under `build/`.

Gameplay rules and bots live in `game/match.gd`. Rendering and orders use the same battlefield from `game/field.gd`. The open terrain uses a visibility graph around obstacles. `game/main.gd` handles input, `game/battlefield.gd` draws the armies, and `game/interface.gd` owns the menus, minimap and settings.
