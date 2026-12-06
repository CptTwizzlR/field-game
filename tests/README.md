# Automatiska tester

Körs med Godot utan fönster från projektmappen. `-- --no-save` gör att spelet startar
en ren omgång i stället för att ladda sparfilen, utan startskärmen "Välj din Dumpling". Varje test skriver `RESULTAT: 0 fel`
när allt stämmer.

```
godot --headless -s res://tests/test_balance.gd  -- --no-save   # balansfilen och datafilerna
godot --headless -s res://tests/test_seed.gd     -- --no-save   # samma frö ger samma drops
godot --headless -s res://tests/test_save.gd     -- --no-save   # sparfil, laddning och migrering
godot --headless -s res://tests/test_new_game.gd -- --no-save   # ny omgång med samma frö blir likadan
godot --headless -s res://tests/test_camera.gd    -- --no-save   # zoomen styr kamerans vinkel
godot --headless -s res://tests/test_camera_ground.gd -- --no-save   # kameran fastnar inte under marken
godot --headless -s res://tests/test_island.gd   -- --no-save   # hamnön: skatter, fiender, start och sparfiler
godot --headless -s res://tests/test_parts.gd    -- --no-save   # skeppens delar: liv, skador och reparation
```

`tests/saves/` har en exempelsparfil per version. Mappen `tests/` tas inte med i webbversionen.
