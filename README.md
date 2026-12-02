# Un millón de llaves

Juego incremental en primera persona: ordenar el millón de llaves de la trastienda de la cerrajería de Don Mateo
(un cobertizo detrás del mostrador que por dentro es muchísimo más grande que por fuera).
Godot 4.7 (renderer Compatibility, corre bien en gráficas integradas).

## Abrir y jugar
Godot → Importar → `project.godot` → F5. Arranca en el menú principal.

## Controles
- WASD moverse · Mouse mirar · Click agarrar de la montaña / colgar en el tablero
- Tab mejoras · 1–6 viajar entre zonas abiertas · Esc pausa (M = guardar y volver al menú)
- F9 (debug) dinero x2

## Estructura
- `menu.tscn` / `scripts/menu.gd` — menú principal y opciones
- `main.tscn` / `scripts/main.gd` — el juego: reglas, HUD, intro (puerta + interruptor), máquinas, baúles
- `scripts/world.gd` — la trastienda: tienda, puerta PRIVADO, interruptor, 6 naves, lámparas
- `scripts/ui.gd` — tipografías y estilos de la interfaz
- `scripts/zones.gd` — tamaños de zona, tipos de llave y textos de Mateo
- `scripts/upgrades.gd` — carga `data/mejoras.json` (300 mejoras) y calcula efectos
- `scripts/upgrade_panel.gd` — panel de mejoras (Tab)
- `scripts/game_state.gd` — partida guardada (`user://partida.json`)
- `scripts/pile.gd`, `board.gd`, `player.gd`, `key_factory.gd`, `sfx.gd`
- `assets/` — fondo y logo del menú (exportados de `docs/menu-principal.html`)
- `docs/` — plan (`PLAN.md`), GDD, PDF del concepto, CSV de mejoras (Godot ignora esta carpeta)

## Pruebas
```
Godot --headless --path . main.tscn -- --selftest
Godot --path . main.tscn -- --shot=captura.png --pose=zone3 --wait=3
# poses: far | pile | boards | panel | zone3 | menu | intro (con --wait=segundos)
```