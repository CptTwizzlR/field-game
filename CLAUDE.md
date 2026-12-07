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
- **Läs `ROADMAP.md` först.** Arbetskön heter **Next** och ligger överst. Varje rad har ett fast
  nummer: "kör Next 6" = gör rad Next 6, "kör nästa" = första obockade raden ("kör Next 6–8" = de
  raderna, en push per rad). Pacerna visar samma steg sorterade per område, med alla detaljer.
- När en Next-rad är klar och pushad: bocka av den i Next (`- [x]`) **och** steget i dess Pace, och
  skriv en rad i *Logg*. Ta aldrig bort, flytta eller numrera om rader i Next.
- Lägg inte till egna rader i Next eller egna uppgifter i en Pace – skriv förslag under
  *Idéer (parkerade)*. Nya rader i Next lägger chatten in med nästa lediga nummer.

## Arbetssätt
- Bygg i små steg och låt mig testa ofta.
- Om Godot MCP finns tillgänglig: kör spelet och läs felutskriften efter ändringar.
- Kommentera koden på svenska.
- **Spelet är för barn:** inget blod eller grymt våld, kusligt men inte läskigt (inga jump scares), och
  allt ska gå att förstå utan att läsa – ikoner, pilar och knappsymboler före text.
- **Bygg rätt:** balanssiffror bara i balansfilen, data (Factions, fiender, cargo, uppgraderingar) i
  `data/` som Resources, all spelpåverkande slump via seedade generatorer, och sparfilen har alltid
  ett versionsnummer – ändras formatet höjs versionen och en migrering läggs till.
- **Fördjupa innan du lägger till:** max en ny spelmekanik per Pace. Föreslå fördjupningar hellre än
  nya system.
- Allt nytt ska gå att styra med både tangentbord/mus och handkontroll (PS5/DualSense) – lägg alltid in båda i Input Map.
