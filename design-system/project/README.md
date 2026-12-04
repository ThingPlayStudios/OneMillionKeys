# Un Millón de Llaves

La interfaz de la trastienda de Mateo: madera, papel y oro de llave, con contornos gruesos de tinta como el logo. Este sistema sale del código del juego (`scripts/ui.gd`, `menu.gd`, `options_panel.gd`, `upgrade_panel.gd`, `main.gd`, `key_factory.gd`) y lo ordena en uno nuevo: menos tonos repetidos, tipografía propia y tres direcciones para rehacer cada pantalla.

## Qué cambió respecto al código de hoy

| Antes (código) | Ahora (sistema) |
| --- | --- |
| Tres tintas casi iguales: `#1c121a`, `#24141f`, `#241733` | Una sola: `tinta` |
| Dos maderas: `#94572e` (ui.gd) y `#9e6133` (menu.gd) | Una sola: `madera` |
| Dos papeles: `#fff5d4` y `#fff5c9` | `papel` + `papel-claro` para memos |
| Sombra difusa negra al 45% en todo | `sombra-pegatina` (dura, de tinta) para botones; la difusa solo para hojas |
| Segoe UI Black / Semibold / Bahnschrift (fuentes de Windows) | **Luckiest Guy** para rótulos, **Nunito** para texto y números (ya están en `assets/fonts`, OFL) |
| Tamaños sueltos (13–60px) | 9 estilos de texto con nombre |
| Radios 6/8/10/12/14/18/26 | `r-sm` 6, `r-md` 10, `r-lg` 14, `r-xl` 18, `r-full` |

> El juego todavía **no** usa Luckiest Guy ni Nunito: este sistema las propone. Para aplicarlas basta cambiar `display()`, `body()` y `numbers()` en `scripts/ui.gd`.

## Voz y contenido

- **Español de casa, cálido y concreto.** "Faltan $900", "Llega en la entrega 3", "Antes: Puño firme". El botón apagado siempre dice *por qué*.
- **Mateo habla en las notas** (comillas latinas y firma «—M.»); la interfaz nunca habla como Mateo.
- **Rótulos en MAYÚSCULAS** con la fuente `display`; texto corrido en oración normal con `body`.
- Cifras con coma de miles (`1,000,000`), signo `$` pegado y `◆` para recuerdos.
- Dos idiomas: ES y EN. Todo texto pasa por `T.t()`. Deja aire: el inglés es ~10% más corto, el español ~10% más largo.

## Fundamentos visuales

- **Dos superficies, nada más.** Sobre la escena 3D: `noche` (pastillas) o texto con contorno. Para leer con calma: `papel`. No hay tarjetas grises ni azules.
- **Contorno de tinta siempre.** Todo lo que se toca tiene borde `tinta`: `b-grueso` en botones y hojas, `b-medio` en pastillas y tarjetas, `b-fino` en controles chicos.
- **Oro = la llave = el foco.** `oro` marca lo enfocado, lo que se puede comprar, el relleno de las barras y el aviso. No lo uses de decoración.
- **Inclinación leve.** Las hojas van a `incl-hoja` (−0.6°), los papelitos a `incl-papelito`, las etiquetas del menú alternan ±1°. Nunca más de 1.5°.
- **Colores con significado fijo.** `dinero`, `recuerdo`, `maquina`, `racha` solo sobre `noche`. Los tipos de llave (`llave-*`) y las ramas (`rama-*`) nunca se reutilizan para otra cosa.
- **Contraste.** Tinta sobre papel 15:1; crema sobre madera 5.2:1; `sello` y `oro-hondo` sobre papel ≥ 5.6:1. `papel-borde` es solo decorativo. `llave-coche` es oscura: lleva texto `crema`.

## Movimiento

- Aviso: escala 1.08 → 1 en 0.15s, queda 1.5s, se va en 0.5s.
- Logo del menú: se mece entre −0.8° y 1.2° cada 2.4s (sinusoidal).
- Botón apretado: baja 3px, sombra a 1px. Cambio de pestaña con sonido `page`; foco con `clink`.
- Respeta "Balanceo y sacudidas de cámara" apagado: sin mecer el logo ni sacudir avisos.

## Las tres direcciones para rehacer las pantallas

Cada pantalla (menú principal, HUD, pausa, opciones, libreta de mejoras, avisos y logros) tiene tres opciones en **Componentes → Pantallas**. Las tres usan los mismos tokens; cambia la forma.

| | Dirección | En una frase | Para quién |
| --- | --- | --- | --- |
| **A** | Etiquetas y papel | Lo de hoy, ordenado: madera colgada, hojas inclinadas, pastillas. | Menos riesgo: se aplica cambiando estilos en `ui.gd`. |
| **B** | Llavero | Placas de latón, aros y llaves como botones; el HUD se junta en una barra abajo. | Más identidad y mejor con control (botones grandes, pestañas). |
| **C** | Libreta | Papel rayado, cinta, casillas y subrayado de lápiz; el HUD casi sin cajas. | La más narrativa: todo parece escrito por Mateo. |

**Elegida: C · Libreta**, en todas las pantallas (es la más cozy y la que mejor luce en capturas). Ya está aplicada en el juego: `UI.LinedPaper`, `UI.PriceTag`, `UI.marker()`, `UI.hud_text()` y `UI.check_button()` en `scripts/ui.gd`.

Se pueden mezclar por pantalla (por ejemplo: menú C, HUD B, libreta A), pero dentro de una pantalla no mezcles direcciones.

## Iconografía

Los íconos del juego se dibujan por código (`ach_icon.gd`, cursor en `ui.gd`): trazo grueso redondeado en `crema` dentro de un **sello** circular del color de la rama, contorno `tinta`. Aquí se usan dos de muestra (la llave y la mano); en el juego reemplázalos por `AchIcon.branch()`. Nada de emoji en la interfaz, salvo los signos ya usados: `◆`, `★`, `✓`, `✕`, `⚙`.

## Componentes

Botón (etiqueta de madera), Pastilla, Hoja, Controles (interruptor, deslizador, elección), Barra de avance, Tarjeta de mejora con pestañas, Avisos (aviso, logro, tecla). Las clases están en `components/bundle.css` y usan solo variables de `tokens.css`.

## Recursos

- **Logos**: `logo.png`, el logo en español. En inglés se escribe "A MILLION KEYS" debajo con la fuente `display`.
- **Fondos**: `menu-bg.png`, render de la trastienda (1920×1050) para el menú y las pantallas de muestra.
- **Fuentes**: Luckiest Guy (Apache 2.0) y Nunito variable (OFL) en `fonts/`.
