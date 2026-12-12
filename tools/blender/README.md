# Blender-modeller

Modellerna byggs med Python-skript i Blender (4.5 LTS) och exporteras som .glb till `assets/models/`.

```
blender -b --python tools/blender/player_ship.py -- assets/models
blender -b --python tools/blender/player_ship.py -- assets/models --preview /tmp/preview
```

- `common.py` – hjälpfunktioner (material, lådor, cylindrar, loft, export, förhandsbilder).
- `player_ship.py` – piratskeppet. Varje del är ett eget objekt med samma namn som skeppets
  träffzoner i `ship.gd` (hull_front, mast_upper, sail, wheel …), så att delar kan skadas och gömmas.
- Materialen heter som i spelet: `hull`, `hull_low` och `sail` färgas om per skepp.
- `dumpling.py` – Dumplings-besättningen: bao-kroppen med ansikte (`dumpling`), kaptenens
  trekantshatt (`hat`), Smörets smörpaket (`butter`) och piratsorternas djur (Pace 23): `cat`, `gull` och `frog`. `dough`, `fold` och `hat` färgas om per
  Dumpling i `scripts/dumpling_crew.gd`, som bakar ihop varje Dumpling till ett ritanrop.
