# Boton

La etiqueta de madera: el único botón de acción del juego, en `madera` con texto `crema`, contorno `tinta` de `b-grueso` y `sombra-pegatina`.

- **Foco y hover son lo mismo**: fondo `oro`, texto `tinta`. Con control (gamepad) el foco siempre está visible; no hay un estado de foco aparte.
- **Apretado**: baja 3px y la sombra pasa a `0 1px 0` — se siente como apretar una pegatina.
- **Apagado** (`is-off`): fondo `apagado`, sin sombra. Úsalo para "Faltan $…" o "Llega en la entrega 3", nunca lo escondas.
- `sm` para filas de la pausa y la libreta (16px, `b-medio`). `gold` solo para la acción que gasta dinero (Comprar).
- Texto siempre en mayúsculas, en la fuente `display`. Máximo ~22 caracteres; si no cabe, acorta el texto.
- En el menú principal las etiquetas cuelgan inclinadas entre −1.2° y 1° (`incl-etiqueta`), alternando el signo.

Lo pone quien lo usa: el texto ya traducido (ES/EN) y el sonido `clink` al recibir foco.
