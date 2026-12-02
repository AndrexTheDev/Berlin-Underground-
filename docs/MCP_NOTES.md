# MCP-Notizen (`@satelliteoflove/godot-mcp`)

Der Auftrag erlaubt Szenenbearbeitung entweder über MCP oder direkt auf
Dateiebene. Geprüft wurde:

| Prüfung | Ergebnis |
|---|---|
| npm-Paket existiert | ja, `@satelliteoflove/godot-mcp@4.3.0` (MIT), Bin `godot-mcp` |
| Gegenstelle nötig | ja — der MCP-Server verbindet sich über WebSocket mit einem **laufenden Godot-Editor** und dessen Addon |
| Editor in dieser Sandbox | nein: Godot wurde hier headless-only gebaut (`x11=no`, `vulkan=no`, `opengl3=no`) |

Deshalb wurde **dateibasiert** gearbeitet: Szenen als `.tscn`-Text, Logik in
`.gd`, Verifikation über `--import` + GUT. Das ist reproduzierbarer als
Editor-Klickpfade und läuft in CI.

## Wenn MCP genutzt werden soll (Rechner mit GPU + Editor)

```bash
# 1) Addon in diesem Projekt aktivieren (Editor: Project > Tools > Godot MCP)
# 2) MCP-Server starten
npx @satelliteoflove/godot-mcp --port 6007
# 3) In der Agenten-Konfiguration als MCP-Server eintragen (stdio/http je nach Client)
```

Die Szenen dieses Projekts sind absichtlich **dünn** (`scenes/main.tscn` enthält
nur einen Node mit `main.gd`). Der Aufbau passiert in `_ready()` aus Code. Damit
sind MCP-Szenenoperationen nicht nötig, um die Welt zu ändern — aber sie können
genutzt werden, um z. B. `WorldEnvironment`-Werte live zu tweaken.
