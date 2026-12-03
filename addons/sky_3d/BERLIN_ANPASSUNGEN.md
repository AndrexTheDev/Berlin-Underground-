# Sky3D — Anpassungen in diesem Projekt

Upstream: https://github.com/TokisanGames/Sky3D (MIT, siehe `LICENSE.txt`).
Aenderungen sind klein und hier dokumentiert, damit ein Update nachvollziehbar
bleibt:

1. **`src/SkyDome.gd`**: `STARMAP_TEXTURE`/`STARFIELD_TEXTURE` auf `null`
   gesetzt, die beiden Texturen entfernt (4,6 MB + 0,1 MB). Ein Berliner
   Nachthimmel braucht keine Milchstrasse.
2. **`src/Sky3D.gd`**: unveraendert. Die Standortdaten (Berlin 52,52 N /
   13,40 O, UTC +1) werden beim Aufbau gesetzt, nicht im Addon gepatcht
   (`scripts/world/world_environment_setup.gd`).
3. Die Mondtextur (`assets/thirdparty/textures/moon/MoonMap.png`, MIT, 5,8 MB)
   bleibt: ohne sie waere der Mond ein grauer Punkt.

Die Lizenztexte der Drittinhalte liegen unveraendert unter
`assets/thirdparty/textures/*/LICENSE.md`.
