# Scrap Knight Architecture

```mermaid
flowchart TB
    Input["Keyboard and mouse"] --> Main["main.odin<br/>Game loop and state"]

    Main --> Menu["menu.odin<br/>Title, settings, pause"]
    Main --> Tutorial["tutorial.odin<br/>Guided tutorial"]
    Main --> Enemies["enemies.odin<br/>Spawning, AI, attacks"]
    Main --> Parts["parts.odin<br/>Drops and weapon effects"]
    Main --> Render["render.odin<br/>Game and HUD drawing"]
    Main --> Leaderboard["leaderboard.odin<br/>Local scores"]

    Types["types.odin<br/>Shared game data and states"] -. shared types .-> Main
    Types -.-> Enemies
    Types -.-> Parts
    Types -.-> Render

    Config["data/game.cfg<br/>Tuning values"] --> Loader["assets.odin<br/>Loads data and resources"]
    Arena["data/main_arena.ldtk<br/>Arena and player spawn"] --> Loader
    Media["assets/<br/>Sprites and audio"] --> Loader
    Loader --> Main

    Leaderboard --> SavedScores["data/leaderboard.txt"]
```