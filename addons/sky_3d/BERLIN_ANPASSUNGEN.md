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
3. **`shaders/SkyMaterial.gdshader`**: die Mondtextur
   (`assets/thirdparty/textures/moon/MoonMap.png`, MIT, 5,8 MB) ist **entfernt**.
   Der Mond entsteht jetzt prozedural (`procedural_moon()`): fuenf Mare-Regionen
   plus Kraterkorn, berechnet in den Texturkoordinaten. Am Modell ausgemessen:
   Maria-Anteil 18,7 % (echt ~17 %), Naht zwischen u=0 und u=1 bei 0,0016.
   Keine Bilddatei, keine Attribution noetig. Wer das Kartenbild zurueckwill:
   PNG nach `assets/thirdparty/textures/moon/` legen und das Uniform
   `moon_use_texture` auf `true` setzen (zusätzlich
   `src/SkyDome.gd::MOON_TEXTURE` wiederherstellen).
   Godot-Shader haben **keinen** Preprocessor — deshalb ein Uniform und kein
   `#define`.

Die Lizenztexte der Drittinhalte liegen unveraendert unter
`assets/thirdparty/textures/*/LICENSE.md`.
