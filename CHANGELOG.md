# Changelog

## 0.1.2

**Program**
- The "unsaved changes" prompt now matches the rest of the app and offers **Save and quit**, **Quit without saving** and **Cancel** (`Esc`).
- Every dialog, menu and tooltip uses the app's own theme; the color picker no longer shows untranslated parts.

## 0.1.1

**Program**
- Its own identity: loading screen, window and taskbar icon, and `.exe` icon and details.
- Short intro with the logo when the program opens (any key or click skips it).
- No more freezes on the first clicks: shaders are prepared behind the intro on the first launch.
- First-run tutorial: build a room, cut a door and a window, change a material, wire a trigger.
  It can be skipped and reopened from the File menu (Tutorial).
- Full screen with `F11` or `Alt+Enter` (also in the View menu); it is remembered between launches.
- Settings now live in `%APPDATA%/Pentagon Builder` (copied over from 0.1.0 on first run).

**Mesh editing**
- Live mirror: both sides update while you edit or move; the text labels were removed from the viewport.
- Inset: same width on every side, also on tilted and warped faces.
- Inset: press `B` to keep the border on the mirror planes.
- Warped quads are split through the vertex that sticks out, so a raised or sunken point gives a symmetric shape.
- Loop cut: right click before the first click leaves the tool without cutting; while sliding, it cuts in the middle.

**Sound**
- New elastic sound when stretching pieces (non-commercial use only, see LICENSE-SFX.txt).

## 0.1.0

First public release of Pentagon Builder.

- Gray box building: boxes, wedges, stairs, cylinders and openings, with a Blender-like move, rotate and scale.
- Mesh editing: vertex, edge and face modes, extrude, inset, bevel, loop cut, knife, live mirror.
- Walls that adapt: paths with posts and gates, doors and windows that cut the wall, optional brickwork around the holes.
- Triggers and behaviours without code: buttons, levers, pressure plates, timers, sliding doors and lights.
- Flat-colour material presets, your own image textures, weather and lighting presets.
- Godot plugin and standalone Windows program from the same code. Exports `.tscn` and `.glb`.
- Local MCP server so an AI assistant can build maps in the open editor.

The interface is in Portuguese (Brazil). The bundled music tracks are not covered by the MIT licence
(non-commercial use only, see LICENSE-MUSIC.txt). You can add your own `.ogg`, `.mp3` or `.wav` files.
