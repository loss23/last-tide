# Last Tide

2.5D co-op island survival for 1 to 6 players, made with Godot 4.3 or newer (desktop).

Every push to `main` plays a test round, connects two players, takes pictures (branch `screenshots`) and builds the Windows exe.

## Play

Download `LastTide.exe` from the [latest release](https://github.com/loss23/last-tide/releases/latest) and run it.
It is not signed, so Windows may warn the first time.

## Open in Godot

1. Unzip, then in Godot choose Import and pick `project.godot`. Wait for the pictures to import.
2. Press F5.

Two players on one computer: Debug > Customize Run Instances, enable multiple instances, set 2.
Press F5, choose "Host for friends" in one window, and "Join" with `127.0.0.1` in the other.

On one network, friends type the address shown in the host's lobby.
Over the internet, forward UDP port 24565 to the host, or use a private network such as Tailscale.
Windows may ask the host to allow Godot through the firewall.

## Goal

Build the boat on the south beach and leave before the volcano erupts after day 6 (24 minutes).

| Stage | For one player | Boat part |
|---|---|---|
| Build the hull | 20 wood, 6 rope | |
| Raise the sail | 10 wood, 4 rope | Sailcloth: wrecked plane, needs an axe |
| Stock the boat | 3 cooked meat, 4 coconuts | Compass: ruins, needs a lit torch. Chart: lighthouse, needs 3 rope |
| Launch the boat | Hold the beach for 40 seconds | |

Each extra player adds 50% to the materials.

## Controls

WASD walk, E use (hold), Space or left click attack, C craft, T chat, Esc leave.
Click an item to eat, drink or light it. Right click gives one to a friend nearby.

## Files

| File | What it does |
|---|---|
| `scripts/data.gd` | Every number: items, recipes, creatures, day length, boat costs |
| `scripts/sim.gd` | The rules. Runs only on the host |
| `scripts/world.gd` | Connections, messages, camera, light, walking |
| `scripts/island.gd` | Island shape, ground, sea |
| `scripts/actor.gd` | How players and creatures look and move |
| `scripts/hud.gd`, `scripts/minimap.gd` | Menus, bars, crafting, goals, map |
| `scripts/sfx.gd` | Sounds, made in code |
| `art/` | All pictures, as SVG |

The host decides health, items, crafting and creatures. Players send only their position and what they want to do.
