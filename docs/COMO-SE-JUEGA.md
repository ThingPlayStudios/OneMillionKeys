# Cómo se juega — recorrido con capturas

Este es el recorrido de una partida, de principio a fin, en el orden en que la vive el jugador.
Cada sección dice qué archivo hace esa parte, para que la encuentres rápido en el código.

> Las capturas se sacan solas con el juego (`--shot` y `--pose`, ver el README).
> Para actualizarlas después de un cambio visual, vuelve a correr esas poses y reemplaza las imágenes de `docs/img/`.

---

## 1. Menú principal

![Menú principal](img/01_menu.png)

El fondo es un render del propio juego, con el logo y etiquetas de madera como botones.
Desde aquí se entra a Jugar / Nueva partida, Opciones (idioma, volumen, gráficos, controles) y Créditos.

**Código:** `menu.tscn` + `scripts/menu.gd`; la hoja de opciones es `scripts/options_panel.gd`.

## 2. La intro: la puerta y el interruptor

![Intro](img/intro.gif)

En una partida nueva empiezas en la tienda de Don Mateo, a oscuras. Abres la puerta **PRIVADO**,
prendes el interruptor y las lámparas del cobertizo se encienden una por una. Ahí aparece la montaña.
Mateo deja la primera nota: «Vuelvo a las 5».

**Código:** `main.gd` → `_play_intro()`, `_flip_switch()`, `_lights_sequence()`; la puerta y el interruptor los arma `world.gd`.

## 3. La trastienda

![La trastienda](img/03_trastienda.png)

Es un solo cuarto, con todo disponible desde el principio:

- en el centro, la montaña de **un millón de llaves**;
- alrededor, los **5 tableros**, uno por tipo de llave;
- la tienda con el mostrador y la campanita;
- la radio de Mateo, las ventanas por donde entra la lluvia y Candado, el gato.

**Código:** `world.gd` (el cuarto y la utilería), `board.gd` (tableros), `pile.gd` (montaña), `cat.gd` (gato).

## 4. La montaña

![La montaña](img/04_montana.png)

Son un millón de llaves de verdad: cada una existe y se puede agarrar. Hay tres metales (acero, cobre y oro),
y la montaña se va vaciando de arriba hacia abajo conforme ordenas.

**Código:** `pile.gd`. Cómo se logra que corra bien está explicado en [ARQUITECTURA.md §5](ARQUITECTURA.md#5-la-montaña-pilegd).

## 5. Agarrar

| Agarrar | Agarrar y colgar |
|---|---|
| ![Agarrar llaves](img/05_agarrar.png) | ![Agarrar y colgar](img/bucle.gif) |

Click en la montaña y las llaves vuelan a tu mano. Saltan llavecitas, aparece un «+N» y la cámara se sacude un poquito.
Cuántas agarras por click y cuántas caben en la mano depende de las mejoras.

Con las teclas **1–5** eliges **un solo color**. Desde ese momento la montaña solo te da llaves de ese tipo,
y con 0 o la misma tecla vuelves a todos.

**Código:** `main.gd` → `_grab()`, `_set_pick()`.

## 6. Colgar en los tableros

![Tableros](img/06_tableros.png)

Cada tablero tiene su letrero y su color: **Plana** (dorada), **Candado** (gris), **Paleta** (naranja),
**Coche** (azul) y **Seguridad** (roja).

Al hacer click en un tablero, las llaves de tu mano que son de ese color vuelan a los ganchos y las demás se quedan contigo.

- Cada llave paga dinero.
- Colgar seguido sube la **racha**, que multiplica el pago. Equivocarte de color o tardar más de 6 s la rompe.
- Cuando un tablero se llena (96 ganchos) suena la campana, el tablero se archiva en una caja y vuelve a empezar.
- La **llave verde** (misteriosa) va en cualquier tablero y abre un **baúl** con un recuerdo de Mateo.

**Código:** `main.gd` → `_hang()`, `_fly_key()`, `_landed()`; `board.gd`.

## 7. Pedidos de los vecinos

![Pedido](img/07_pedido.png)

Cada tanto suena la campanita del mostrador: un vecino del pueblo quiere N llaves de un tipo.
Si las cuelgas a tiempo te da una recompensa extra. Solo cuentan las que cuelgas tú; las máquinas no atienden clientes.

**Código:** `main.gd` → `_tick_order()`, `_new_order()`, `CUSTOMERS`.

## 8. Candado, el gato

![Candado](img/08_candado.png)

Duerme, se despierta y camina entre sus lugares favoritos. Si lo acaricias (click), ronronea.
Cada tanto encuentra una llave perdida y te la trae en la boca.

**Código:** `cat.gd`; el regalo lo maneja `main.gd` → `_tick_cat_gift()`.

## 9. Máquinas

| Las máquinas | Con máquinas, la montaña baja sola |
|---|---|
| ![Máquinas](img/maquinas.gif) | ![La montaña baja](img/montana_baja.gif) |

Las ramas automáticas del árbol compran ayudantes que **se ven trabajando** en el cuarto:

- llaves con patitas (y el desfile);
- ratones que cargan llaves;
- tubos de vidrio;
- la cinta transportadora y la clasificadora;
- imanes de pared y de techo;
- la grúa con electroimán;
- carritos y el montacargas.

Las máquinas siguen ordenando aunque no estés jugando, a media velocidad y hasta 8 horas.

**Código:** `machines.gd` dibuja las máquinas. El conteo real lo hace `main.gd` → `_tick_auto()`, y lo de cuando no estás, `_apply_offline()`.

## 10. La libreta de Mateo: el árbol de mejoras

| Al empezar | Con algunas compras | Todo comprado |
|---|---|---|
| ![Árbol al inicio](img/10_arbol_inicio.png) | ![Árbol](img/11_arbol.png) | ![Árbol completo](img/12_arbol_completo.png) |

Con **Tab** se abre la libreta. El árbol empieza con una sola mejora. Cada compra destapa sus hijas,
que aparecen con un saltito, y el árbol se va abriendo en 7 ramas:

| Rama | Qué mejora |
|---|---|
| **Fundamentos** | lo básico (guantes, bolsillos, tarifa); de aquí nacen las otras ramas |
| **Manos** | velocidad de agarre, llaves por click y probabilidad de llave rara |
| **Carga** | rapidez al ir y venir, pago y los primeros ayudantes |
| **Imanes** | jalan más llaves por agarre y potencian las máquinas |
| **Tableros** | pago por llave, la racha y máquinas de tablero |
| **Llaves vivas** | ayudantes automáticos (llaves con patitas, ratones, desfile) |
| **Oficio** | mejoras especiales de Mateo, pago, llaves raras y la Puerta del Fondo |

En total son **300 mejoras**. El hexágono que brilla es una mejora que alcanzas a comprar, y las que tienen palomita ya las tienes.
El árbol se mueve arrastrando y hace zoom con la rueda.

![El árbol creciendo](img/arbol.gif)

> El diseño visual del árbol se va a rehacer: se están reuniendo referencias.

**Código:** `upgrade_panel.gd` (la libreta), `hex_tree.gd` (el árbol), `upgrades.gd` y `data/mejoras.json` (los datos).

## 11. Logros, recuerdos y números

![Logros](img/13_logros.png)

La libreta también tiene otras pestañas:

- **Logros:** 31 logros propios del juego, guardados en la partida. Steam todavía no está conectado.
- **Recuerdos:** las notas de Mateo y lo que salió de los baúles. Es la historia de Mateo y Elena.
- **Números:** las estadísticas de la partida.

**Código:** `achievements.gd`, `ach_icon.gd` (las medallas), `upgrade_panel.gd`.

## 12. Pausa

![Pausa](img/14_pausa.png)

Con **Esc** se pausa. La pantalla muestra el avance hacia el millón, fichas con los datos de la partida,
un consejo al azar y los controles. Desde aquí se abren las opciones y se vuelve al menú. La partida se guarda sola.

**Código:** `main.gd` → `_show_pause()`, `_build_pause_box()`.

## 13. Menú de pruebas (F9, solo desarrollo)

![Menú de pruebas](img/15_menu_pruebas.png)

Sirve para adelantar la partida sin jugar horas: dinero, ordenar miles de llaves de golpe, comprar todas las mejoras y lanzar eventos.
**Se apaga antes de publicar** (`const ENABLED := false` en `scripts/dev_menu.gd`).

## 14. El final

![Final](img/16_final.png)

Al ordenar el millón se abre la **Puerta del Fondo**: una cinemática te lleva al banco de trabajo de 1961
y a la última nota de Mateo. Después puedes seguir jugando para terminar los logros.

**Código:** `main.gd` → `_finish_game()`, `_ending_walk()`, `_keep_playing()`; el texto está en `zones.gd` (`ENDING`).

---

## El ritmo de la partida

El millón está dividido en 6 **tramos**. Cada uno termina con una nota de Mateo y tiene sus propios baúles:

| Tramo | Llaves | Baúles |
|---|---|---|
| La Trastienda | 2,000 | 2 |
| La Estantería | 18,000 | 4 |
| Las Cajas de Mudanza | 80,000 | 6 |
| El Archivo del Pueblo | 150,000 | 8 |
| La Vitrina | 250,000 | 10 |
| El Fondo | 500,000 | 10 |

Al principio todo es a mano. Como a la mitad del juego, las máquinas ya ordenan más que tú,
y el final del millón se vuelve un incremental clásico: ves cómo baja la montaña mientras compras las últimas ramas.
Para revisar el ritmo sin jugar, corre `--sim`, que simula una partida entera.
