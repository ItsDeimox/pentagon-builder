# Pentagon Builder

**Map editor**

Block a level out with gray boxes, drop in doors and
windows that cut the walls by themselves, paint with flat materials, and wire buttons to doors without writing
code. It runs **inside the Godot editor** as a plugin and also as a **standalone Windows program**.

[Português (Brasil)](README.pt-BR.md) · The interface is in Portuguese (Brazil).

<img src="marca/logo_512.png" width="160" alt="Pentagon Builder">

![Editor](docs/img/01-editor.png)

## Features

- **Blender-like editing:** `G` move, `R` rotate, `S` scale, axis locks, typed values, gizmos and snapping.
- **Mesh editing:** vertex, edge and face modes, extrude, inset, bevel, loop cut, knife, live mirror.
- **Walls that adapt:** paths with posts and gates; doors and windows cut the wall; optional brickwork around the holes.
- **Triggers without code:** buttons, levers, pressure plates, timers, sliding doors, lights.
- **Look:** flat-colour material presets, your own textures, day / dusk / night weather.
- **Output:** `.tscn` scenes for Godot and `.glb` for anything else.
- **AI assistants:** a local MCP server lets an assistant build maps in the open editor.

| | |
|---|---|
| ![Doors and windows](docs/img/02-portas-e-janelas.png) | ![Materials](docs/img/03-materiais.png) |

## Get it

### Standalone (Windows)

Download `pentagon-builder-…-windows.zip` from [Releases](../../releases), unzip and run
`PentagonBuilder.exe`. No Godot needed. The program is not code-signed, so Windows SmartScreen may ask you to
confirm ("More info" → "Run anyway").

Your files live in `Documents/Pentagon Builder/`: maps, imported models (`.glb`), materials and your music.
Drag a `.glb` or an image onto the window to import it.

### Godot plugin (4.7 or newer)

Map editor for Godot 4.

1. Copy `addons/construtor_de_mapas/` into your project (C# projects work too). Also copy `kits/generico/` if you
   want the sample models and wall styles.
2. Enable it in *Project → Project Settings → Plugins*.
3. Open the **Mapa** tab at the top of the editor.

## Controls

| Action | Input |
|---|---|
| Orbit / pan / zoom | middle button / Shift + middle / wheel |
| Fly | hold right button + `WASD`, `Q`/`E` down/up, `Shift` faster |
| Frame selection | `F` or double click |
| Add menu at the cursor | `Shift+A` |
| Search any command | `F1` or `F3` |
| Full screen (program) | `F11` or `Alt+Enter` |
| Move / rotate / scale | `G` / `R` / `S`, then `X` `Y` `Z`, type a value, `Enter` |
| Edit mode (mesh) | `Tab`, then `1` vertex, `2` edge, `3` face |
| Loop cut / inset / bevel | `Ctrl+R` / `I` / `Ctrl+B` |
| Mirror | `Ctrl+M` |
| Snap on/off | `Shift+Tab` (hold `Ctrl` to invert) |
| Cancel | `Esc` or right click |
| Save | `Ctrl+S` |

The full guide (in Portuguese) is in [docs/guide.pt-BR.md](docs/guide.pt-BR.md).

## MCP (optional)

`mcp/servidor.py` talks to the open editor over `127.0.0.1` only. See `mcp/exemplo.mcp.json`. It can create,
change and save maps, so only connect assistants you trust. In the standalone program the port stays closed unless
you set the `CM_PORTA` environment variable.

## Music

Ten lo-fi tracks come with it (not MIT, see below). You can also put your own `.ogg`, `.mp3` or `.wav` files in `Documents/Pentagon Builder/Minhas músicas`
(standalone) or `res://minhas_musicas/` (plugin): they show up as "Minhas músicas".

## Licence

Code: [MIT](LICENSE).

Music: non-commercial use only (see [LICENSE-MUSIC.txt](addons/construtor_de_mapas/sons/musica/LICENSE-MUSIC.txt)).

Elastic (stretch) sound: not MIT, non-commercial use only
(see [LICENSE-SFX.txt](addons/construtor_de_mapas/sons/LICENSE-SFX.txt)).

Some interface pops and clicks come from CC0 sounds on [OpenGameArt](https://opengameart.org)
("bubbles-pop", "bubble-sound-effects", "pop-effect-sounds", "pop-sounds"); the other sounds are synthesised by code.
Built with [Godot Engine](https://godotengine.org/license).
