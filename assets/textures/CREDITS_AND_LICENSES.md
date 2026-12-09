# Textur-Quellen, Lizenzen & Aufloesungen (CC0 / Public Domain)

Alle Texturen unter `assets/textures/` und `assets/textures/shared/` stehen unter **CC0 1.0 Universal (Public Domain)** und sind auf niedrigen Speicher-/VRAM-Bedarf fuer Onboard-GPUs optimiert (keine 2K/4K-Texturen, keine Echtzeit-Displacement-Maps).

---

## 1. Bereits vorhandene CC0-Texturen (`assets/textures/`)

| Dateiname(n) | Quelle / URL | Lizenz | Aufloesung | Verwendungszweck |
|---|---|---|---|---|
| `asphalt021_color.jpg`, `asphalt021_normalgl.jpg`, `asphalt021_roughness.jpg` | ambientCG — Asphalt 021 (https://ambientcg.com/view?id=Asphalt021) | CC0 1.0 | 512x512 | Fahrbahn-Asphalt, Parkwege, Hauptstrassen |
| `bricks066_color.jpg`, `bricks066_normalgl.jpg`, `bricks066_roughness.jpg` | ambientCG — Bricks 066 (https://ambientcg.com/view?id=Bricks066) | CC0 1.0 | 512x512 | Berliner Klinkerfassaden, Backsteinwaende, Brueckenwiderlager |
| `concrete012_color.jpg`, `concrete012_normalgl.jpg`, `concrete012_roughness.jpg` | ambientCG — Concrete 012 (https://ambientcg.com/view?id=Concrete012) | CC0 1.0 | 512x512 | Plattenbau-Fassaden, Gehweg-Beton, Brueckenpfeiler, U-Bahn-Schaechte |
| `ground037_color.jpg`, `ground037_normalgl.jpg`, `ground037_roughness.jpg` | ambientCG — Ground 037 (https://ambientcg.com/view?id=Ground037) | CC0 1.0 | 512x512 | Altbau-Putz, unbefestigte Randstreifen |
| `grass004_color.jpg`, `grass004_normalgl.jpg`, `grass004_roughness.jpg` | ambientCG — Grass 004 (https://ambientcg.com/view?id=Grass004) | CC0 1.0 | 512x512 | Parks, Gruenflaechen, Brandenburg-Wiesen |
| `metal063_color.jpg`, `metal063_normalgl.jpg`, `metal063_roughness.jpg` | ambientCG — Metal 063 (https://ambientcg.com/view?id=Metal063) | CC0 1.0 | 512x512 | Metall-Props, Laternenmasten, Gelaender, Werkbank-Teile |
| `road001_color.jpg`, `road001_normalgl.jpg`, `road001_roughness.jpg` | ambientCG — Road 001 (https://ambientcg.com/view?id=Road001) | CC0 1.0 | 512x512 | Strassenmarkierungen / Nebenstrassen-Belag |
| `detail_micro_albedo.png`, `detail_micro_normal.png` | Eigenerzeugung via `tools/blender/build_hl2_assets.py` | CC0 1.0 | 512x512 | Mikro-Detail-Overlay (Asphalt/Beton/Fassaden) |
| `decal_bullet_hole.png`, `decal_blood_splat.png` | Eigenerzeugung via `tools/blender/build_hl2_assets.py` | CC0 1.0 | 256x256 | Einschuss- und Blutspritzer-Decals |

---

## 2. Neue CC0-Shared-Texturen (`assets/textures/shared/`)

Erzeugt mit `blender_assets/scripts/generate_shared_textures.py` (deterministisches periodisches Fourier-Rauschen, ohne Cycles-Renderings, **CC0 1.0**):

| Dateiname(n) | Quelle / Generator | Lizenz | Aufloesung | Verwendungszweck |
|---|---|---|---|---|
| `shared/roads/road_marking_atlas_color.png`, `shared/roads/road_marking_atlas_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Strassenmarkierungen, Mittelstreifen, U-Bahn-Kanten |
| `shared/buildings/roof_tar_color.png`, `shared/buildings/roof_tar_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 512x512 | Flachdaecher, Dachpappe, Dachaufbauten |
| `shared/buildings/window_glass_atlas_color.png`, `shared/buildings/window_glass_atlas_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Gebaeude- & Fahrzeugscheiben, BVG-Wartehaeuschen |
| `shared/vehicles/vehicle_paint_color.png`, `shared/vehicles/vehicle_paint_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Neutrale Metallic-Lackbasis (Faerbung per Instance/`albedo_color`) |
| `shared/vehicles/tire_tread_color.png`, `shared/vehicles/tire_tread_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Fahrzeugreifen, Gummipuffer, Skateboardrollen |
| `shared/props/wood_grain_color.png`, `shared/props/wood_grain_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Holz-Props, Baumhaus, Spielplatz, Moebel, Kisten |
| `shared/props/tree_bark_color.png`, `shared/props/tree_bark_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Baumstaemme, Baumhaus-Stuetzen |
| `shared/props/foliage_leaves_color.png`, `shared/props/foliage_leaves_normalgl.png` | Eigenerzeugung (`blender_assets/scripts/generate_shared_textures.py`) | CC0 1.0 | 256x256 | Baumkronen, Buesche, Parkvegetation |
