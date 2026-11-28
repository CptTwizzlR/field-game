# Field Game – instruktioner för Claude Code

3D-spel byggt i **Godot 4.6** med **GDScript**. Modeller görs i Blender.

## Viktigt
- Skriv alltid **Godot 4-syntax** (inte Godot 3): `@export`, `@onready`, `CharacterBody3D`,
  `move_and_slide()` utan argument, `velocity` som inbyggd egenskap, `Callable`/`signal.connect()`.
- Renderer är **GL Compatibility** eftersom spelet publiceras på webben. Undvik funktioner som
  bara finns i Forward+ (t.ex. SDFGI, volumetrisk dimma, compute shaders).
- Fysikmotor: Jolt.
- Varje push till `main` bygger webbversionen automatiskt via GitHub Actions och publicerar på
  GitHub Pages. Kontrollera att Actions-körningen blev grön efter en push.

## Struktur
- `scenes/` – .tscn-scener (`main.tscn` är startscenen)
- `scripts/` – GDScript-filer
- `assets/models/` – modeller exporterade från Blender som **.glb (glTF binary)**
- `export_presets.cfg` – exportinställning "Web"

## Arbetssätt
- Bygg i små steg och låt mig testa ofta.
- Om Godot MCP finns tillgänglig: kör spelet och läs felutskriften efter ändringar.
- Kommentera koden på svenska.
