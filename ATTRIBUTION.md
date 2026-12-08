# Attribution

## AI Use

- GitHub Copilot, accessed through Copilot SDK in VS Code, assisted with project
  structure, Odin/Raylib setup, CP2 architecture, helped implement tutorial, created a temporary system to take screenshots (removed), helped refactor code out of 1 giant main file into many files, created the seperation system enemies use to not cluster together as well as the associated overlap issue.
- The author reviewed, understood, and made the final decisions for all submitted
  code and design changes.

## Libraries and Tools

- Odin programming language: https://odin-lang.org/
- Raylib, used through Odin's built-in `vendor:raylib` package:
  https://github.com/raysan5/raylib
- Pixelorama, used to create the arena tileset and all sprites:
  https://orama-interactive.itch.io/pixelorama
- LDtk, used to author the arena layout and entity placement:
  https://ldtk.io/

## Assets

- Visual art: Unless otherwise noted, all art assets were created by the author
  for this project. This includes `assets/Player.png`, `assets/Weapon.png`,
  `assets/Charger.png`, `assets/Scrapper.png`, `assets/Gunner.png`,
  `assets/Crosshair.png`, `assets/ArrowCursor.png`, `assets/Scrap.png`, and
  `assets/Floor Tileset.png`. Other in-game visuals are drawn with Raylib.
- Arena layout: created in LDtk and stored in `data/main_arena.ldtk`.
- Sound effects:
  - `assets/pickup.wav` is a short procedurally generated tone shipped with
    this repository; it is original project content, not downloaded from a
    third party.
  - `assets/swoosh.mp3`, used for Gunner dashes, is “swoosh-1.mp3” by
    [lesaucisson on Freesound](https://freesound.org/people/lesaucisson/sounds/585257/)
    and is licensed under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
  - `assets/charger.wav`, used for Charger dashes, is “Rocky Dash” by
    [Atomic-Potato on Freesound](https://freesound.org/people/Atomic-Potato/sounds/646165/)
    and is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
  - `assets/Metal.wav`, used for player and enemy hit sounds, is
    “FootstepsOnMetal-07.wav” by
    [elgronbo on Freesound](https://freesound.org/people/elgronbo/sounds/144103/)
    and is licensed under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
  - `assets/gunshotsfx.wav`, used for player and enemy gunfire, is “A Generic
    9mm Handgun being shot once” by
    [serøutōnin//deprivəd on Freesound](https://freesound.org/people/serøutōnin--deprivəd/sounds/883069/);
    it is licensed under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/);
    the creator says credit is appreciated but not required.
- Music: `assets/Nolan's Game-Menu Music.mp3` was created by a friend of 
  me, Owen Maughan, for me to use in any games I make
  ([Video game music](https://owenmaughanmusic.com/video-game)). No formal
  license is specified.
- Fonts: no custom font; the default Raylib font is used.