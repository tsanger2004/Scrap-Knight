# Scrap Knight

Scrap Knight is a top-down survival shooter where you fight waves of scrap-built
enemies and adapt your weapon with parts they drop.

## Prerequisites

- Windows 10 or later, 64-bit.
- To build from source: install Odin and add it to `PATH`. Raylib is included
  through Odin's built-in `vendor:raylib` package.
- To run the prebuilt game: no Odin installation is needed. Keep `scrap_knight.exe`
  beside the `assets/` and `data/` folders.

## Build and run

Run from the repository root in PowerShell.

Run directly from source:

```powershell
odin run src
```

Build an executable, then run it:

```powershell
odin build src -out:scrap_knight.exe
.\scrap_knight.exe
```

To run a prebuilt copy, extract the game and run `scrap_knight.exe` from its
folder. Keep the `assets/` and `data/` folders alongside it.

## Controls

- **WASD** or **Arrow keys** — Move.
- **Mouse** — Aim.
- **Left mouse button** — Fire; click to select menu options.
- **Escape** — Pause/resume during gameplay; return to the main menu from the
  defeat screen.
- **R** — Start a new run after defeat.
