# Pawn's Promotion

A chess tactics RPG. Start as a humble Pawn and fight your way through ten handcrafted boards, leveling up and earning promotions to Knight, Bishop, Rook and finally Queen, each with new ways to move and attack.

**[Play it in your browser on itch.io](https://nathanrosedev.itch.io/pawns-promotion)** (best played on a computer)

![A level 20 Queen mid-battle, with the character panel on the right](screenshots/battle.png)

## How it plays

- **One move and one attack per turn**, in any order. Hit and run, or step in for the finishing blow.
- **Promotions change everything.** The Pawn hits adjacent squares, the Knight adds the L-jump, and the Bishop, Rook and Queen gain line attacks that pierce through rows of enemies. Each new rank keeps the attacks of the ones before it.
- **RPG progression.** Levels 1 to 20 raise HP, strength, defense and luck (critical-hit chance), and higher ranks heal a little every turn.
- **Enemies fight like chess pieces.** Each type moves and attacks in its own pattern, and the board shows every square that's in danger.
- **A Moves card (V)** shows exactly what your piece and every enemy can do.
- **Three save slots**, an achievement row on the title screen, and a secret for players who never fall.

## Screenshots

| | |
|---|---|
| ![The title screen with the promotion arch, save slots and achievements](screenshots/title.png) | ![The war room lobby map with a level selected](screenshots/lobby.png) |

![The Moves & Attacks card showing how every enemy moves and attacks](screenshots/moves.png)

## Under the hood

- **Pieces drawn from code.** Every chess piece is built from simple shapes (circles, rectangles and polygons) instead of image files.
- **Polygon-based death animations.** Defeated pieces tip over, get sliced in two, crumble into falling chunks or fly off the board. Slicing and crumbling cut the piece's polygons apart with Godot's `Geometry2D` clipping.
- **Enemy AI with pathfinding.** Each enemy uses a breadth-first search over its own movement rules to find the shortest route to a square it can attack from.
- **Data-driven levels.** Boards, enemies, themes and XP rewards live in JSON files in `levels/`, so new levels need no code changes.
- **Asset pipeline in Python.** Scripts in `tools/` build the backgrounds and character portraits from CC0 art packs and generate or layer the sound effects.
- **Web-friendly.** Music streams instead of being fully decoded into memory, which fixed long pauses and crashes on phones, and phones get a lighter effects mode.

## Code structure

| File | What it does |
|---|---|
| `main.gd` | Game state, turns, combat, enemy AI, input and the battle screen |
| `scripts/chess_rules.gd` | How each piece moves and attacks, and the rank order |
| `scripts/piece_shapes.gd` | Piece shapes and the polygon math for slicing and crumbling |
| `scripts/death_effects.gd` | Death animations, confetti, embers and the victory paint splash |
| `scripts/title_screen.gd` | Title screen: promotion arch, save slots, achievements |
| `scripts/lobby_screen.gd` | The war room map and level info |
| `scripts/moves_card.gd` | The Moves & Attacks card |
| `scripts/credits_screen.gd` | Scrolling credits with small chess fights |
| `scripts/audio_manager.gd` | Sound effects and music |
| `scripts/save_store.gd` | Save files (three slots) |

## Controls

- **Mouse:** click a highlighted square to move or attack
- **Space** or right-click: end your turn
- **V:** Moves card · **H:** help · **M:** sound on/off · **R:** restart the level · **Esc:** back to the lobby

## Built with

- [Godot 4](https://godotengine.org/) and GDScript, with Python for the asset tools
- Free CC0 art, sound and music from Kenney, Screaming Brain Studios and OpenGameArt creators. See [CREDITS.md](CREDITS.md) for every asset and its license.
- $0 budget: no paid assets or services

## Running it

Open the project in Godot 4 and press **Play**.

## Author

Nathan Rose: [GitHub](https://github.com/nrose-dev314) · [LinkedIn](https://www.linkedin.com/in/nathan-rose-301461322/)
