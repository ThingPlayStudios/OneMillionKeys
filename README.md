<div align="center">

<img src="assets/logo.png" alt="Un millón de llaves" width="420">

**Un juego de [ThingPlay Studios](https://github.com/ThingPlayStudios)**

![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-100%25-355570)
![Forward+](https://img.shields.io/badge/render-Forward%2B-6a4c93)
![Idiomas](https://img.shields.io/badge/idiomas-ES%20%7C%20EN-f4a261)
![Plataforma](https://img.shields.io/badge/PC-Windows%20%7C%20Linux-2a9d8f)

<img src="docs/img/intro.gif" alt="Se prenden las luces de la trastienda" width="720">

</div>

Juego incremental en primera persona hecho en **Godot 4.7** (GDScript, renderer **Forward+**).

Estás en la trastienda de la cerrajería de Don Mateo, un cobertizo detrás del mostrador que por dentro
es muchísimo más grande que por fuera. Ahí hay una montaña de **un millón de llaves reales**.
Tú agarras llaves, las cuelgas en el tablero de su color, ganas dinero y compras mejoras.
Las mejoras te hacen más rápido y luego ponen máquinas que ordenan solas.
La meta es ordenar el millón y abrir la Puerta del Fondo.

## En movimiento

| Agarrar y colgar | El árbol se ramifica |
|:---:|:---:|
| <img src="docs/img/bucle.gif" width="400"> | <img src="docs/img/arbol.gif" width="400"> |
| **Las máquinas trabajando** | **La montaña baja** |
| <img src="docs/img/maquinas.gif" width="400"> | <img src="docs/img/montana_baja.gif" width="400"> |

Los GIF se rehacen con `tools/grabar_gifs.ps1` (ver §5).

> ¿Eres nuevo en el proyecto? Lee en este orden:
> 1. Este README: cómo abrirlo, jugarlo y probarlo.
> 2. [`docs/COMO-SE-JUEGA.md`](docs/COMO-SE-JUEGA.md): recorrido de una partida con capturas, pantalla por pantalla, y qué archivo hace cada cosa.
> 3. [`docs/ARQUITECTURA.md`](docs/ARQUITECTURA.md): cómo está armado el código, archivo por archivo, y cómo fluye una partida.
> 4. [`docs/PLAN.md`](docs/PLAN.md): qué está hecho, qué falta y el historial de cambios.
> 5. [`docs/PROBAR.md`](docs/PROBAR.md): lista de cosas para probar jugando.

## Capturas

| | |
|---|---|
| ![Menú](docs/img/01_menu.png) **Menú principal** | ![Montaña](docs/img/04_montana.png) **La montaña de un millón** |
| ![Agarrar](docs/img/05_agarrar.png) **Agarrar llaves** | ![Tableros](docs/img/06_tableros.png) **Colgarlas en su tablero** |
| ![Máquinas](docs/img/09_maquinas.png) **Las máquinas trabajando** | ![Árbol](docs/img/11_arbol.png) **El árbol de mejoras** |
| ![Pedido](docs/img/07_pedido.png) **Pedidos de los vecinos** | ![Candado](docs/img/08_candado.png) **Candado, el gato** |

Hay más en [docs/COMO-SE-JUEGA.md](docs/COMO-SE-JUEGA.md).

## El bucle en 30 segundos

1. **Agarras** llaves de la montaña (click).
2. **Las cuelgas** en el tablero de su color (Plana, Candado, Paleta, Coche, Seguridad) y cada una paga.
3. **Compras mejoras** en la libreta (Tab): un árbol de 300 hexágonos que se va abriendo.
4. Las mejoras te hacen más rápido y luego compran **máquinas** que ordenan solas, aunque no estés jugando.
5. En el camino hay pedidos de vecinos, baúles con recuerdos, tormentas y el gato.
   Al llegar al millón se abre la **Puerta del Fondo**.

---

## 1. Abrir y jugar

1. Instala **Godot 4.7 estable** (la versión normal, no la de .NET/C#).
2. En el gestor de proyectos: **Importar** y elige `project.godot`.
3. Pulsa **F5**. El juego arranca en el menú principal (`menu.tscn`).

La primera vez que se abre, Godot reimporta los modelos y las texturas y tarda un poco.
La carpeta `.godot/` se genera sola y no se sube al repo.

## 2. Controles

| Acción | Teclado y mouse | Control |
|---|---|---|
| Moverse / mirar | WASD (o flechas) + mouse | Stick izq. / der. |
| Correr | Shift | L3 |
| Agarrar de la montaña / colgar en el tablero | Click | A |
| Un solo color (la montaña solo te da ese tipo) | 1–5 (0 o la misma tecla = todos) | Cruceta izq./der. |
| Libreta de mejoras | Tab | Y |
| Pausa | Esc | Start |
| Opciones (en pausa) | O | X |
| Volver al menú (en pausa) | M | Select |
| Foto sin interfaz | P | — |
| **Menú de pruebas** (solo desarrollo) | **F9** | — |

En la libreta: Q / E (o LB / RB) cambian de pestaña y B (o X) compra todo lo que te alcance.

## 3. Menú de pruebas (F9)

Llegar al millón llave por llave toma horas, así que mientras se desarrolla hay un menú para adelantar.
Con él puedes:

- dar dinero o recuerdos;
- ordenar 1,000, 10,000 o 100,000 llaves al instante, o dejar solo 100;
- comprar todas las mejoras, las 25 más baratas, o quitarlas todas;
- lanzar eventos: baúl, pedido de un vecino, tormenta, regalo de Candado o ir directo al final.

Está en `scripts/dev_menu.gd`. **Antes de publicar** hay que poner `const ENABLED := false` en ese archivo.

## 4. Estructura del repositorio

```
project.godot          Configuración del proyecto (escena inicial: menu.tscn)
menu.tscn              Escena del menú principal  → scripts/menu.gd
main.tscn              Escena del juego (un solo nodo) → scripts/main.gd
export_presets.cfg     Exportación: Windows, Windows (demo), Linux
icon.png               Ícono (lo genera tools/make_icon.gd)

scripts/               Todo el código del juego (ver docs/ARQUITECTURA.md)
data/
  mejoras.json         Las 300 mejoras: rama, nombre, efecto, tipo, valor, costo, requisito
  en.json              Traducción al inglés (clave = texto en español)
assets/
  models/              Modelos .glb de terceros (licencias en assets/models/CREDITS.md)
  fonts/               Luckiest Guy + Nunito (OFL). Descargadas pero AÚN NO se usan
  gen/                 Recursos generados por código (sonidos, texturas); se rehacen con --gentex
  logo.png, menu-bg.png
tools/                 Scripts de línea de comandos (pruebas, GIF, ícono; y material para una futura página de Steam)
docs/                  Plan, GDD, concepto, notas de prueba (Godot ignora esta carpeta: .gdignore)
build/                 Ejecutables exportados (no se suben)
```

Casi todo se construye **por código**: el cobertizo, los tableros, las llaves, la interfaz y hasta
los sonidos. Las escenas `.tscn` solo tienen un nodo raíz con su script. Si buscas dónde se crea algo,
búscalo en `scripts/`, no en el editor.

## 5. Pruebas automáticas

Cambia `Godot` por la ruta de tu ejecutable de Godot 4.7.

```powershell
# Prueba completa sin ventana: debe terminar con "SELFTEST OK"
Godot --headless --path . main.tscn -- --selftest

# Que todos los textos tengan traducción al inglés: debe decir 0 faltantes
Godot --headless --path . --script res://tools/i18n_check.gd

# Simulación de una partida completa (ritmo y balance)
Godot --headless --path . main.tscn -- --sim
```

**Corre las dos primeras antes de cada commit.**
La prueba usa su propio archivo de guardado, así que no toca tu partida.

### Capturas de pantalla desde la línea de comandos

```powershell
Godot --path . main.tscn -- --shot=captura.png --pose=far --wait=3
```

- Poses útiles: `far`, `pile`, `boards`, `panel`, `grab`, `dev`, `menu`, `intro`, `demoend`.
- Opciones extra:
  - `--cam=x,z,yaw,pitch`: cámara libre.
  - `--nohud`: sin interfaz.
  - `--pick=N`: un solo color.
  - `--treeall` / `--treestart`: árbol de mejoras completo o recién empezado.
  - `--pad`: finge que hay un control conectado.
  - `--lang=en`: inglés.
  - `--fpslog`: imprime los FPS y las llaves dibujadas.

### GIF de la documentación

```powershell
powershell -ExecutionPolicy Bypass -File tools/grabar_gifs.ps1 -Godot "C:\ruta\Godot_v4.7-stable_win64.exe"
```

Graba 5 escenas actuadas (`intro`, `gif_loop`, `gif_tree`, `machines`, `gif_shrink`) con el Movie Maker de Godot,
a 20 fps fijos, así salen fluidas aunque la PC sea lenta. Luego `tools/make_gifs.py` las convierte en `docs/img/*.gif`.
Necesita Python con Pillow (`pip install pillow`). Con `-Only arbol` se graba una sola.

## 6. Exportar el .exe

Hacen falta las *export templates* de Godot 4.7. Se instalan desde el editor en
Editor → Manage Export Templates.

```powershell
Godot --headless --path . --export-release "Windows" "build/windows/UnMillonDeLlaves.exe"
```

El preset **Windows (demo)** agrega la etiqueta `demo`. Con ella el juego termina a las 20,000 llaves
y muestra la tarjeta de la demo. Si el .exe está abierto, la exportación falla porque Windows bloquea el archivo.

## 7. Dónde se guardan las cosas

Godot usa `user://`, que en Windows es `%APPDATA%\Godot\app_userdata\Un millón de llaves\`.

- `partida.json`: la partida (se guarda cada 10 s y al salir).
- `opciones.json`: idioma, volumen, gráficos, sensibilidad, etc.
- `fotos/`: las fotos tomadas con P.

Para empezar de cero, borra `partida.json` o elige «Nueva partida» en el menú.

## 8. Qué está hecho y qué no

| Cosa | Estado |
|---|---|
| El juego completo (del primer día al millón y la Puerta del Fondo) | ✅ jugable de principio a fin |
| Guardado, progreso sin conexión, opciones, español e inglés | ✅ |
| Logros | ✅ dentro del juego (se guardan en la partida) |
| **Steam** (logros de Steam, página de tienda, subir el juego) | ⬜ **no implementado.** No hay Steamworks ni GodotSteam en el proyecto. `docs/steam/` y `tools/make_capsules.gd`, `make_ach_icons.gd` y `steam_achievements.gd` son material preparado para el futuro, y las capturas de `docs/steam/` son viejas (del tiempo de las entregas). |
| Versión demo (preset «Windows (demo)») | 🔶 existe; termina a las 20,000 llaves |
| Control (gamepad) | 🔶 programado, nunca probado con un control real |
| Fuentes propias (`assets/fonts/`) | ⬜ descargadas, sin aplicar; hoy usa fuentes de Windows |
| Diseño del árbol de mejoras | 🔶 funciona; el aspecto se va a rehacer |
| Menú de pruebas F9 | ⚠️ apagarlo antes de publicar |

## 9. Reglas del proyecto

- **Idiomas: solo español e inglés.** Todo texto visible se escribe en español dentro de `T.t("...")`
  y su traducción va en `data/en.json`, con el texto en español como clave.
  `tools/i18n_check.gd` avisa si falta alguno.
- **Fuentes:** la interfaz usa fuentes de Windows (Segoe UI / Bahnschrift).
  Las de `assets/fonts/` no se aplican hasta que se decida. Cuando se haga, solo cambia `scripts/ui.gd`.
- **Estilo de código:** GDScript con tipos, tabulaciones, archivos en UTF-8 sin BOM.
  - Los comentarios `##` al inicio de cada script explican qué hace; mantenlos al día.
  - Los commits van en español.
- Cada cambio deja una línea en `docs/PLAN.md`.
- Antes de publicar: apagar el menú de pruebas (`DevMenu.ENABLED = false`).
