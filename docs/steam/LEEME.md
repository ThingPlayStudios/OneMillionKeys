# Material para Steam (todavía NO implementado)

El juego **no está conectado a Steam**: no hay Steamworks ni GodotSteam en el proyecto, no hay página de tienda
y los logros solo existen dentro del juego.

Esta carpeta guarda material preparado para cuando se haga:

- `TIENDA.md`: borrador de los textos de la página de tienda.
- `LOGROS.md` y `logros/`: lista de logros con sus íconos de 256×256, para cargarlos a mano en Steamworks.
  Se generan con `tools/steam_achievements.gd` y `tools/make_ach_icons.gd`.
- `capsula_*.png`, `fondo_biblioteca.png`: cápsulas de la tienda (`tools/make_capsules.gd`).
- `00_menu.png` … `07_libreta.png`: capturas.

⚠️ Las capturas y las cápsulas son **viejas**, de cuando el juego tenía entregas (por ejemplo, `04_entrega3.png`).
Hay que rehacerlas antes de usarlas. Las capturas actuales del juego están en `docs/img/`.
