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

## Roadmap
- **Läs `ROADMAP.md` först.** Uppdateringarna heter *Pace 1, Pace 2 …*.
- Jobba på den Pace som är markerad 🔨 *Pågår*. Bocka av uppgifter (`- [x]`) när de fungerar
  och är pushade, och skriv en rad i *Logg*.
- Lägg inte till egna uppgifter i en Pace – skriv förslag under *Idéer (parkerade)*.

## Arbetssätt
- Bygg i små steg och låt mig testa ofta.
- Om Godot MCP finns tillgänglig: kör spelet och läs felutskriften efter ändringar.
- Kommentera koden på svenska.
- **Bygg rätt:** balanssiffror bara i balansfilen, data (Factions, fiender, cargo, uppgraderingar) i
  `data/` som Resources, all spelpåverkande slump via seedade generatorer, och sparfilen har alltid
  ett versionsnummer – ändras formatet höjs versionen och en migrering läggs till.
- **Fördjupa innan du lägger till:** max en ny spelmekanik per Pace. Föreslå fördjupningar hellre än
  nya system.
- Allt nytt ska gå att styra med både tangentbord/mus och handkontroll (PS5/DualSense) – lägg alltid in båda i Input Map.
