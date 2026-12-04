# Arquitectura — cómo está hecho «Un millón de llaves»

Guía para quien llega nuevo al código: dónde vive cada cosa, cómo se conectan las piezas y
qué pasa en una partida, desde que das click hasta que la llave queda colgada.

---

## 1. La idea en una frase

Hay **dos escenas** con un nodo cada una (`menu.tscn`, `main.tscn`). **Todo lo demás se arma por
código** al arrancar: el cobertizo, la montaña, los tableros, las máquinas, el HUD, la libreta y hasta
los sonidos. No hay escenas anidadas ni autoloads. Los scripts se cargan unos a otros con `preload`
y se pasan referencias a mano (casi siempre `game` = el nodo de `main.gd`).

```mermaid
flowchart TD
    menu[menu.tscn · menu.gd] -->|Jugar| main[main.tscn · main.gd<br/>reglas, HUD, input, eventos]
    main --> gs[game_state.gd<br/>partida guardada]
    main --> up[upgrades.gd<br/>300 mejoras + efectos]
    main --> world[world.gd<br/>cobertizo, tienda, luces, gato]
    main --> pile[pile.gd<br/>montaña de 1,000,000 llaves]
    main --> boards[board.gd ×5<br/>tableros por color]
    main --> mach[machines.gd<br/>máquinas visibles]
    main --> player[player.gd<br/>primera persona]
    main --> panel[upgrade_panel.gd<br/>la libreta]
    panel --> hex[hex_tree.gd<br/>árbol en hexágonos]
    main --> dev[dev_menu.gd<br/>F9, solo desarrollo]
    main --> amb[ambience.gd + sfx.gd<br/>sonido hecho por código]
    world --> cat[cat.gd · Candado]
    up -.lee.-> json[(data/mejoras.json)]
    i18n[i18n.gd · T.t] -.lee.-> en[(data/en.json)]
```

## 2. Archivos de `scripts/`

Cada script empieza con comentarios `##` que explican qué hace. Léelos primero.

| Archivo | Qué hace |
|---|---|
| **main.gd** (~2,800 líneas) | El corazón. Fórmulas del juego, agarrar/colgar, HUD, pausa, intro, final, eventos (pedidos, tormenta, gato, baúles), máquinas automáticas, progreso sin conexión, argumentos de línea de comandos, `--selftest` y `--sim`. |
| **game_state.gd** | Todo lo que se guarda: dinero, recuerdos, mejoras compradas, llaves ordenadas por tramo, conteo de tableros, logros, estadísticas, tiempo jugado. También guarda opciones estáticas (sensibilidad, FOV, calidad). Escribe `user://partida.json`. |
| **upgrades.gd** | Carga `data/mejoras.json`, arma el árbol (`_branch_out`) y suma los efectos de lo comprado (`stats()`). |
| **zones.gd** | Los 6 **tramos** del millón (cuántas llaves tiene cada uno), los tipos de llave, las notas de Mateo y lo que hay en cada baúl. |
| **pile.gd** | La montaña: un millón de llaves reales dibujadas con 3 `MultiMesh`, más un núcleo opaco. Es la parte más técnica (ver §5). |
| **board.gd** | Un tablero de ganchos (16×6) para un color. Al llenarse se archiva en una caja y vuelve a empezar. |
| **key_factory.gd** | Malla low poly de la llave y sus materiales, compartidos por todo el juego. Tipos, colores y nombres de llave. |
| **world.gd** (~1,600) | El escenario: tienda, puerta PRIVADO, interruptor, cobertizo, lámparas, ventanas (relámpagos), letreros, radio, utilería con modelos de `assets/models`. |
| **machines.gd** (~900) | Lo que compras en las ramas automáticas **se ve**: tubos, cinta, grúa, imanes, llaves con patitas, ratones, carritos. Es decoración: el conteo real lo hace `main.gd` (`_tick_auto`). |
| **player.gd** | Movimiento en primera persona, rayo para apuntar, golpe de mano, sacudidas de cámara. |
| **cat.gd** | Candado, el gato: duerme, camina, ronronea, trae llaves perdidas. |
| **upgrade_panel.gd** | «La libreta de Mateo» (Tab): pestañas Árbol / Logros / Recuerdos / Números. |
| **hex_tree.gd** | El árbol de mejoras en hexágonos dentro de la libreta (ver §6). |
| **achievements.gd** / **ach_icon.gd** | Logros **internos del juego** (se guardan en la partida) y su medalla dibujada con vectores. Los ids están pensados para Steam, pero **Steam todavía no está conectado**. |
| **ui.gd** | Colores, fuentes y estilos compartidos. Para cambiar la tipografía de todo el juego, se cambia aquí. |
| **i18n.gd** | `T.t("texto")`: devuelve el texto en el idioma elegido. |
| **sfx.gd** / **ambience.gd** | Efectos y ambiente (lluvia, radio, trueno) **sintetizados por código**. Se pueden cambiar luego por grabaciones. |
| **menu.gd** / **options_panel.gd** | Menú principal y hoja de opciones (se usa en el menú y en la pausa). |
| **dev_menu.gd** | Menú de pruebas F9. Se apaga con `ENABLED := false` antes de publicar. |

`tools/` tiene scripts que se corren con `--script`: el chequeo de traducciones, los íconos, las cápsulas
y los logros para cuando se suba a Steam (material preparado, nada conectado), y una galería de modelos.

## 3. Arranque (`main.gd::_ready`)

1. Lee el idioma y los argumentos de la línea de comandos.
2. `Upgrades.load_data()` carga las 300 mejoras y arma el árbol.
3. Carga la partida, o crea una nueva. «Primer día» (id 0) siempre se tiene.
4. `_build_world()` arma el cobertizo, la montaña y los 5 tableros; luego crea el jugador, el HUD, la libreta y el menú F9.
5. `_recalc()` calcula los stats de las mejoras y ajusta la velocidad del jugador y las máquinas.
6. `_sync_world()` deja la montaña y los tableros igual que en la partida guardada.
7. `_apply_offline()` calcula lo que ordenaron las máquinas mientras no estabas: media velocidad, hasta 8 horas.
8. Si la partida es nueva, va a la intro (puerta, interruptor, luces). Si no, a la pantalla de «click para seguir».

Cada cuadro, `_process` mueve el HUD y la mira y llama a los «ticks»:
`_tick_auto` (máquinas), `_tick_storm`, `_tick_cat_gift` y `_tick_order` (pedidos de vecinos).
La partida se guarda cada 10 s, al salir y al cambiar de ventana.

## 4. El bucle principal: agarrar → colgar → cobrar

```
click en la montaña ─► _grab()   → llaves a la mano (hand: Array[Vector2i(tipo, tramo)])
click en un tablero ─► _hang()   → separa las del color del tablero; las demás se quedan en la mano
                       _fly_key()→ la llave vuela en un tween hasta un gancho libre
                       _landed() → cuenta +1 ordenada, cobra, sube la racha, revisa pedido/baúl
                       _after_sorted() → notas de Mateo al terminar un tramo, logros, fin del juego
```

El mismo recorrido, visto como mensajes entre las piezas:

```mermaid
sequenceDiagram
    actor J as Jugador
    participant M as main.gd
    participant P as pile.gd
    participant B as board.gd
    participant G as game_state.gd
    J->>M: click en la montaña
    M->>M: _grab(): cuántas (kpc), de qué color (pick o al azar)
    M->>P: la montaña debe tener 1M − ordenadas − en la mano
    P-->>J: llaves que vuelan a la mano + destello
    J->>M: click en un tablero
    M->>M: _hang(): separa las del color correcto
    M->>B: reserve_slot() (gancho libre)
    M-->>J: tween: la llave vuela al gancho
    M->>B: add_key()
    M->>G: sorted_zone[tramo] += 1, money += pago
    M->>M: _after_sorted(): ¿terminó el tramo? ¿logro? ¿final?
    B-->>M: señal filled (tablero lleno → se archiva)
```

Las fórmulas están al principio de `main.gd`, en la sección «reglas». `st` es lo que devuelve `up.stats()`.

| Qué | Fórmula |
|---|---|
| Llaves por click | `kpc = grab · (1 + mag)` |
| Capacidad de la mano | `ceil(kpc · 6)` |
| Espera entre agarres | `0.45 / (1 + vel)` s |
| Pago por llave | `(1 + pay) · racha` (×10 si sale «llave rara») |
| Máquinas | `auto · (1 + autop)` llaves/min |
| Racha | crece con cada llave bien colgada, se rompe si te equivocas de color o pasan 6 s |

**«Un solo color»** (teclas 1–5): `pick` fuerza que todo lo que agarras sea de ese tipo.

**Tramos.** El millón se divide en 6 tramos (`Zones.size(z)`). Las llaves ordenadas se cuentan por
tramo en `gs.sorted_zone`. Al terminar uno llega una nota de Mateo y el juego da recuerdos.

> **Ojo, vocabulario viejo.** Antes el juego tenía «entregas»: el cuarto crecía por etapas. Eso se quitó.
> Ahora es un solo cuarto con los 5 tableros desde el inicio. Por eso en el código siguen
> nombres como `zone`, `stage`, `unlocked` o `sorted_zone`, y algunos comentarios
> todavía hablan de «naves» o «entregas». Hoy `unlocked` vale siempre 6, y «zona» quiere decir «tramo».
> El código de la animación de entregas ya se borró.
>
> Con una sola montaña, los tramos son solo una cuenta: al agarrar, las llaves salen del primer tramo sin terminar,
> y si se acaba a media mano, el resto sale del siguiente. Las llaves verdes de un tramo ya terminado se quedan
> en la montaña hasta que las agarres; solo si la montaña entera se vacía, las máquinas abren los baúles que quedaban.

## 4b. Máquinas: qué se rehace al comprar

Antes, **cada compra** (hasta unos guantes) destruía y volvía a construir todas las máquinas: los agentes
volvían a empezar y había un tirón. Ahora `machines.gd::refresh()` compara los niveles de antes y de ahora:

- si subió una familia de **instalaciones** (`STATIC_FAMS`: tubos, cinta, clasificadora, imanes, grúa), rehace las instalaciones;
- si subió una familia de **agentes** (`AGENT_FAMS`: patitas, desfile, ratones, carrito, montacargas), solo agrega los que faltan
  (`_sync_agents`) y los que ya andaban siguen donde estaban;
- cualquier otra compra no toca las máquinas.

El selftest lo comprueba (`_selftest_machines`).

## 5. La montaña (`pile.gd`)

![La montaña](img/04_montana.png)

Son 1,000,000 de llaves **de verdad**: cada una tiene un índice, un metal y una columna. Con esta cantidad
hay que tener cuidado con el rendimiento:

- **Columnas sobre una cuadrícula** (heightmap). Cada celda es una pila de índices de llave.
- **3 `MultiMeshInstance3D`** (acero, cobre, oro), sin sombras.
- **Shell culling.** Solo se mandan a la GPU las llaves que se pueden ver:
  - las `SHELL` capas de arriba de cada columna;
  - en las laderas, 1 de cada `STRIDE` capas (cada llave tapa a las de alrededor).
  
  El resto está escondido. `_refresh_col()` agrega o quita llaves dibujadas en una columna y sus 4 vecinas.
- **Swap-remove.** Cuando una llave sale, la última activa del MultiMesh ocupa su lugar y baja
  `visible_instance_count`, así la GPU nunca procesa llaves muertas. Los diccionarios `_slot_of` y
  `_key_in_slot` guardan qué llave está en qué lugar.
- **Núcleo opaco.** Una malla de alturas oscura bajo las llaves evita que se vean huecos por dentro.
  Se reconstruye como mucho cada 0.25 s.
- **Sincronía.** La montaña siempre debe tener `1,000,000 − ordenadas − en la mano`. `main.gd` le dice
  cuántas debe tener y ella quita las que sobren, sin importar quién las ordenó (tú, las máquinas o el gato).
  Para que se vea bonito, de vez en cuando sale una llave volando en arco desde la montaña.

Para medir: `--fpslog` imprime los FPS y cuántas llaves se están dibujando.

## 6. Mejoras y árbol

**Datos (`data/mejoras.json`).** Cada mejora tiene `id, rama, nombre, efecto, tipo, valor, costo, requiere, estrella`.

- `tipo` dice qué stat sube: `grab, vel, trip, mag, auto, autop, pay, rare, combo, qol, goal`.
- Hay 7 ramas: Fundamentos, Manos, Carga, Imanes, Tableros, Llaves vivas y Oficio.
- El archivo de origen y el balance están en `docs/mejoras-300.csv`.

**Cómo se arma el árbol (`upgrades.gd::_branch_out`).** El campo `requiere` del JSON se **reescribe al cargar**:

- la raíz es «Primer día»;
- cada familia va en orden por su número romano (Imán de latón I → II → III);
- la primera mejora de cada familia nueva cuelga del 2.º escalón de la familia anterior, y así el árbol se bifurca;
- cada rama nace de una mejora de Fundamentos (`BRANCH_ANCHOR`).

Si cambias el JSON, el árbol se reacomoda solo.

![Árbol de mejoras](img/11_arbol.png)

**Dibujo (`hex_tree.gd`).** Coordenadas axiales de hexágono.

- Primero cada rama recibe una cuña del círculo, proporcional a cuántas hojas tiene. Después cada hija busca la celda libre pegada a su madre que esté más cerca de su objetivo.
- Solo se ven las compradas y las que ya se pueden comprar; al comprar, las hijas aparecen con un saltito.
- Se arrastra para mover y la rueda hace zoom. Con control, el foco salta entre hexágonos.
- Al hacer click en un hexágono, emite `buy_requested(id)` y la compra la hace `main.gd::try_buy`.

> El aspecto del árbol se va a rediseñar: se están juntando referencias visuales. La lógica de arriba se queda.

## 7. Guardado

`GameState.to_dict()` / `from_dict()` pasan todo a JSON. Si agregas un campo nuevo a la partida:

1. Declara la `var` en `game_state.gd`.
2. Agrégalo en `to_dict()`.
3. Léelo en `from_dict()` con un valor por defecto, para que las partidas viejas sigan abriendo.

Las opciones van aparte, en `user://opciones.json` (`options_panel.gd`).

## 8. Textos e idiomas

- Todo texto visible: `T.t("Texto en español")`.
- Se agrega la clave en `data/en.json` con su traducción. Respeta los `%s` y los `\n`.
- Los nombres con número romano se traducen por la base («Dedos ágiles» → «Nimble fingers» + « IV»).
- Chequeo: `Godot --headless --path . --script res://tools/i18n_check.gd` debe decir 0 faltantes.
- Solo español e inglés por ahora.

## 9. Recetas comunes

| Quiero… | Dónde |
|---|---|
| Cambiar precios o efectos de una mejora | `data/mejoras.json` (y `docs/mejoras-300.csv`). Si cambias `tipo`, revisa `upgrades.gd::stats()`. |
| Que una mejora haga algo especial | Busca su `id` en `main.gd` (ej. `up.is_owned(283)` = Caja de música). |
| Agregar un logro | `achievements.gd` (lista + condición), texto en `en.json`, ícono en `ach_icon.gd`. |
| Agregar un evento | Un `_tick_xxx(dt)` en `main.gd` llamado desde `_process`, y un botón en `dev_menu.gd` para probarlo. |
| Cambiar el cuarto o la utilería | `world.gd`. Los modelos están en `assets/models/` (créditos en `CREDITS.md`). |
| Cambiar colores o fuentes de la UI | `ui.gd`. |
| Cambiar el tamaño de la montaña | `pile.gd` (`RADIUS`, `CELL`, `DY`) y `zones.gd::pile_dims`. |
| Probar algo sin jugar horas | F9 en el juego, o `--savefile=` con una partida preparada. |

## 10. Máquinas: lo que se ve y lo que cuenta

Las máquinas tienen dos partes separadas a propósito:

- **El conteo** (`main.gd::_tick_auto`) ordena `auto_rate()` llaves por minuto. Para eso suma
  a `sorted_zone`, llena los tableros con `add_bulk()` y paga.
- **El espectáculo** (`machines.gd`) se encarga de lo visual. Revisa qué familias de mejoras compraste
  (`FAMILIES`: patitas, ratones, tubos, cinta, clasificadora, imanes, grúa, carrito, montacargas)
  y pone esas máquinas en el cuarto. Solo se mueven mientras de verdad hay trabajo.

Si agregas una máquina nueva, la mejora va en el JSON con `tipo` `auto` o `autop`, y la figura va en `machines.gd`.

## 11. Glosario

| Palabra | En el código | Qué es |
|---|---|---|
| Tramo | `z`, `zone`, `Zones.ZONES[z]` | Uno de los 6 pedazos del millón (2k, 18k, 80k, 150k, 250k, 500k). |
| Mano | `hand: Array[Vector2i]` | Llaves cargadas: `x` = tipo (o `KF.MYSTERY`), `y` = tramo. |
| En el aire | `taken[z]` | Llaves que salieron de la montaña y todavía no se cuelgan. |
| Racha | `combo`, `combo_mult()` | Multiplicador por colgar seguido sin errores. |
| Recuerdos | `gs.recuerdos` | Moneda de historia: se gana al terminar tramos. |
| Baúl / llave verde | `pending_mystery`, `_open_chest()` | Llave misteriosa que da una nota de `CHEST_NOTES`. |
| Primer día | id 0 | Raíz del árbol, gratis. |
| Puerta del Fondo | `tipo: "goal"` | La última mejora; abre el final. |
| Un solo color | `pick` | Teclas 1–5: la montaña solo da ese tipo. |

## 12. Trabajar entre dos con git

El repo está en `https://github.com/ThingPlayStudios/OneMillionKeys` (privado).

```powershell
git pull                          # antes de empezar, trae lo del otro
git checkout -b mi-cambio         # una rama por tarea
# ... cambios, pruebas ...
git add -A; git commit -m "Qué cambié, en español"
git push -u origin mi-cambio      # y abre un Pull Request en GitHub
```

Consejos para no pisarse:

- **`main.gd` es enorme**: avísense si los dos van a tocarlo, o trabajen en funciones distintas.
- `world.gd` y `machines.gd` también son grandes; lo mismo aplica.
- No abran `main.tscn` ni `menu.tscn` en el editor para "acomodar" cosas: no tienen nada que acomodar,
  y Godot podría reescribirlos y causar conflictos sin necesidad.
- Los archivos `.uid` que crea Godot sí se suben, junto con su `.gd`.
- `.godot/` y `build/` nunca se suben (ya están en `.gitignore`).
- Si dos personas agregan textos, los dos van a tocar el principio de `data/en.json`. Al resolver el conflicto,
  dejen las dos entradas y revisen que el JSON siga siendo válido.

## 13. Antes de hacer commit

```powershell
Godot --headless --path . main.tscn -- --selftest              # → SELFTEST OK
Godot --headless --path . --script res://tools/i18n_check.gd   # → 0 faltantes
```

Agrega una línea a `docs/PLAN.md` con lo que cambiaste. Los commits van en español.
