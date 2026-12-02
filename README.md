# Un millón de llaves — prototipo

Godot 4.7 (renderer Compatibility, pensado para correr en gráficas integradas).

## Abrir
Godot → Importar → elegir `project.godot` → F5 para jugar.

## Controles
- WASD moverse · Mouse mirar · Click agarrar / colgar
- 1 2 3 comprar mejoras · Esc soltar el mouse · F9 (debug) +$500

## Estructura
- `scripts/main.gd` — mundo (ático), HUD, reglas de la zona 1, mejoras de prueba
- `scripts/pile.gd` — montaña de llaves (MultiMesh, se encoge)
- `scripts/board.gd` — tablero de ganchos por tipo de llave
- `scripts/player.gd` — primera persona
- `scripts/key_factory.gd` — malla low poly de la llave y colores por tipo
- `data/mejoras-300.csv` — las 300 mejoras balanceadas (aún no conectadas)
- `docs/` — PDF del concepto

## Pruebas sin abrir el editor
```
Godot --headless --path . -- --selftest
Godot --path . -- --shot=captura.png --pose=boards
```
