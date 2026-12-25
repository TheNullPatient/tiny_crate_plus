# ![icon](media/image/icon.png) Tiny Crate
Made with Godot 3.6 · Ported to Godot 4.8 Mono (GDScript)

Precision Puzzle Platformer Game

Play on itch.io [harmonymonroe.itch.io/tinycrate](https://harmonymonroe.itch.io/tinycrate) ! (:

## Migration status
This branch migrates the original game to Godot 4.8 Mono while keeping GDScript and the original behavior of the 36-level campaign (`1-1`..`5-4`) plus the `win` scene. Menus, saves, replays, pixel-perfect rendering and snapping are preserved.

The `TileMap` nodes have been converted to `TileMapLayer`, with the shared tilesets extracted to `src/stage/*.tres`. The level editor and other Plus features are temporarily removed while migration parity is stabilized.

### Tests
```sh
HOME="$(mktemp -d)" godot --headless --path . res://tests/test_runner.tscn
```

### Design notes (Russian)
- [Mechanics and campaign content audit](docs/mechanics_and_content_audit.md)
- [Level editor UX and architecture proposal](docs/level_editor_design.md)

## License
This is free and unencumbered software! See [UNLICENSE](UNLICENSE) for more information.

## Screenshots
![shot1](media/image/screens/1.png)
![shot2](media/image/screens/2.png)
![shot3](media/image/screens/3.png)
![shot4](media/image/screens/4.png)
![shot5](media/image/screens/5.png)
![shot6](media/image/screens/6.png)
![shot7](media/image/screens/7.png)
![shot8](media/image/screens/8.png)
![shot9](media/image/screens/9.png)
![shot10](media/image/screens/10.png)
