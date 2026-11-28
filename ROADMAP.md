# Field Game – Roadmap

Spelets uppdateringar kallas **Pace** (Pace 1, Pace 2 …). Varje Pace är en spelbar
version som publiceras på GitHub Pages när den är klar.

> **Till Claude Code:** Läs den här filen innan du börjar jobba. Implementera uppgifterna i
> den Pace som har status 🔨 *Pågår*, uppifrån och ned. Bocka av (`- [x]`) varje uppgift när
> den fungerar och är pushad, och skriv en kort rad i *Logg* längst ned. Lägg inte till egna
> uppgifter i en Pace – föreslå dem under *Idéer (parkerade)* i stället.

## Status-nycklar
- 📝 Planerad – beskriven men inte påbörjad
- 🔨 Pågår – den här jobbar vi med nu (bara **en** Pace åt gången)
- ✅ Klar – allt avbockat, testat och publicerat

---

## Vision (fylls i av Otto)
*Vad är spelet? Vem spelar det och vad är det roliga?*

**Övergripande beskrivning:** Spelaren är en farkost – till att börja med en båt eller en
bil – som seglar eller åker runt på gräs och vatten.

- Genre/känsla: Fallout och Anno kombinerat, med en touch av Mad Max. Världen ska kännas
  något övergiven.
- Bas: En settlement/stad/hamn/docka som man kan återvända till för att lämna in skatterna
  man har samlat.
- Målet för spelaren: Åka runt och samla upp olika saker som gör att man kan välja mellan
  olika uppgraderingar.
- Fiender: Andra farkoster, likt ens egen.
- Det som gör spelet unikt: _…_

---

## Pace 0 – Grunden ✅ Klar
- [x] Godot 4.6-projekt med GL Compatibility-renderer och Jolt-fysik
- [x] Automatisk webbpublicering via GitHub Actions → GitHub Pages
- [x] Startvärld byggd i kod: himmel, sol, grönt fält 100×100, slumpade hinder
- [x] Tredjepersonsspelare: WASD, Shift = spring, Space = hoppa, muskamera

---

## Pace 1 – Känslan i rörelsen 🔨 Pågår
**Mål:** Att bara springa runt på fältet ska kännas bra innan vi bygger mer.
**Klart när:** Otto har testat webbversionen och godkänt styrningen.

*Förslag – Otto justerar fritt.*
- [ ] Flytta tangenter till Godots Input Map (`move_forward`, `jump`, `sprint` …) i stället för hårdkodade tangenter
- [ ] Mjukare acceleration/inbromsning i stället för direkt stopp
- [ ] "Coyote time" och hopp-buffert så att hopp känns förlåtande
- [ ] Kameran ska inte klippa igenom hinder (kontrollera SpringArm-kollisionen)
- [ ] Enkel HUD: visa styrningen i ett hörn vid start, tona bort efter några sekunder

---

## Pace 2 – Världen 📝 Planerad
**Mål:** _…_
- [ ] Byt grå lådor mot riktiga modeller från Blender (.glb i `assets/models/`)
- [ ] Byt kapseln mot en spelarkaraktär (Blender-modell, ev. animationer)
- [ ] _…_

---

## Pace 3 – Spelmålet 📝 Planerad
**Mål:** Ge spelaren något att göra (samla, nå ett mål, undvika något …).
- [ ] _…_

---

## Idéer (parkerade)
*Saker vi kanske gör senare. Flyttas in i en Pace när de är beslutade.*
- _…_

---

## Så jobbar vi med roadmapen
1. **Otto + Claude (chatten)** planerar: skriver vision, mål och uppgifter för nästa Pace här.
2. **Claude Code** implementerar Pacen som är 🔨, en uppgift i taget, pushar och bockar av.
3. **Otto** testar webbversionen. När allt funkar sätts Pacen till ✅ och nästa till 🔨.

En bra uppgift är liten och testbar: *"Spelaren tappar 1 liv när den rör en röd låda"* är
bättre än *"Lägg till fiender"*.

---

## Logg
*Claude Code skriver en rad per avklarad uppgift: datum – Pace – vad som gjordes.*
- 2026-11-29 – Pace 0 – Roadmap skapad.
