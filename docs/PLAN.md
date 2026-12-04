# Plan de desarrollo — Un millón de llaves

Basado en el GDD (`docs/gdd.html`) y el PDF del concepto. Motor: Godot 4.7, renderer Forward+.
Meta: demo para Steam Next Fest y lanzamiento a $3.99. 6 hitos de ~1 semana cada uno.

Leyenda: ✅ hecho · 🔶 a medias · ⬜ pendiente · 👤 lo tienes que hacer tú (o tu amigo)

---

## Hito 1 — El bucle básico (semana 1)
- ✅ Agarrar llaves del montón y colgarlas en el tablero de su tipo
- ✅ Contador gigante, dinero, racha, llaves volando al gancho
- ✅ Montaña inmensa hecha solo de llaves (capa de 20-60 mil llaves-tarjeta + núcleo), se vacía de arriba hacia abajo
- ✅ Escenario: la trastienda de la cerrajería (cobertizo de tablas, techo de lámina, cerchas, lámparas de fábrica)
- ✅ Tableros tipo pegboard: letrero esmaltado, barra de progreso, cajas de tableros archivados, brillan si llevas su tipo
- ✅ Estado del juego separado + guardado automático (cada 10 s y al salir)
- ✅ Tablero completo: campana, se archiva y empieza vacío
- ⬜ 👤 Probar el "feel" de agarrar y colgar y anotar qué se siente lento o aburrido

## Hito 2 — Las 300 mejoras (semana 2)
- ✅ Cargar `data/mejoras.json` (las 300 balanceadas) con requisitos y zona
- ✅ Aplicar los efectos: agarre, velocidad, viaje, imán, automatización, pago, rareza, racha
- ✅ Panel de mejoras (Tab) por rama, con costo, estado y requisito
- ⬜ Árbol visual con forma de llave (reemplaza la lista)
- ⬜ Rebalancear con datos reales de partidas (el sim supone un jugador "ideal")

## Hito 3 — Zonas y máquinas (semana 3)
- ✅ 6 zonas (2k / 18k / 80k / 150k / 250k / 500k), cada una más grande que la anterior
- ✅ Al ordenar el 80 % se abre la puerta a la siguiente zona
- ✅ Tipos de llave por zona: Plana y Candado (Z1), Paleta (Z2), Coche (Z3), Seguridad (Z4)
- ✅ Automatización: llaves que vuelan solas a los tableros según llaves/min
- ✅ UN solo cuarto que crece: cada "zona" es ahora una ENTREGA de Mateo (fundido, lluvia de llaves, el cuarto se agranda,
  aparecen tableros nuevos y cosas de su historia). Se quitó el viaje 1–6
- ✅ Máquinas visibles (`scripts/machines.gd`): llaves con patitas (gorrito con el desfile), ratones que cargan llaves,
  carretillas y montacargas, tubos de vidrio, cinta transportadora + clasificadora, imanes de pared/techo y grúa con
  electroimán. Solo se mueven en la zona donde las máquinas trabajan de verdad (las viejas primero)
- ⬜ 👤 Modelos low poly en Blender (Claude puede generar los simples por script)

## Hito 4 — El alma (semana 4)
- ✅ Notas de Mateo al abrir cada zona
- ✅ Llaves misteriosas → baúles → Recuerdos (40 en el juego) + 3 por zona
- ✅ Rama Oficio pagada con Recuerdos; la última mejora abre la Puerta del Fondo (pantalla de final con texto)
- ✅ Efectos de sonido generados por código (tintineo, error, campana, compra)
- ✅ Escena final: el banco de trabajo de 1961, el delantal y la llave de la tienda
- ⬜ 👤 Música (buscar en itch.io con licencia comercial o encargarla)

## Hito 5 — Presentación (semana 5)
- ✅ Menú principal con logo (Continuar / Nueva partida / Opciones / Salir), fondo renderizado del juego
- ✅ HUD nuevo: placa del contador, barra de zona, pastillas de dinero/racha, fichas de la mano, mira que cambia de color
- ✅ Intro: abrir la puerta PRIVADO, mirar a oscuras, prender el interruptor, se encienden las lámparas y aparece la montaña
- 🔶 Tipografías: por ahora Segoe UI Black / Semibold y Bahnschrift (vienen con Windows); falta pasar a Luckiest Guy + Nunito (OFL) para Mac/Linux
- ✅ Opciones: volumen, sensibilidad del mouse, pantalla completa
- ⬜ Logros de Steam (Steamworks GDExtension) y tabla de speedrun
- ⬜ 👤 Página de Steam "Próximamente" + cápsulas (Claude prepara textos e imágenes)

## Hito 6 — Pulido y demo (semana 6)
- ✅ Partículas, sacudida de cámara, números flotantes de dinero
- 🔶 Optimizar para gráficas integradas: la montaña dibuja solo la corteza (3 capas + laderas, ~37 mil de 1 millón) y al recoger hace swap con la última activa y baja visible_instance_count. Iris Xe: de 5 a 35–44 FPS en Forward+
- ⬜ Juice al depositar, Fiebre de Llave Maestra, pulso magnético y tableros que evolucionan
- ✅ Sin entregas: un solo cuarto con los 5 tableros desde el inicio; los tramos del millón solo traen las notas de Mateo y los baúles
- ✅ Árbol de mejoras en hexágonos (pestaña Árbol): empieza con una mejora y se ramifica en 7 direcciones
- ✅ Un solo color: teclas 1–5 (◄ ► con control) para agarrar solo llaves de un tipo; 0 vuelve a todas
- ✅ Letreros: el de la entrada mira hacia adentro; el de la pared del fondo ya no se sale
- 🔶 Menú de pruebas F9 (dinero, ordenar al instante, mejoras, eventos): QUITAR antes de publicar (DevMenu.ENABLED = false)
- 🔶 Demo con zonas 1–2 para Next Fest (listo: preset «Windows (demo)» en export_presets.cfg; solo faltan las plantillas de exportación)
- ⬜ 👤 Playtest con 5–10 amigos, grabar clips para TikTok
- ⬜ Exportar .exe y subir a Steam (👤 cuenta de Steamworks, pago de $100, banco, W-8BEN)

---

## Para retomar en otra sesión (traspaso)
- Objetivo vigente: seguir puliendo el juego por cuenta propia hasta que se sienta digno de Steam (cosas coherentes, interfaz), sin preguntar.
- Reglas: no aplicar las fuentes hasta que lo digas; no descargar nada sin permiso (ni plantillas de exportación ni fuente de emojis); un solo cuarto que crece por entregas, sin viajes.
- Verificar cada cambio con `--selftest` (debe decir `SELFTEST OK · ordenadas=16399 ...`), `tools/i18n_check.gd` (0 faltantes) y capturas (`--pose=...`). Rutas con espacios rompen `--shot`: capturar en una carpeta temporal y copiar.
- Textos nuevos: escribir `T.t("español")` y agregar la traducción al principio de `data/en.json`.
- Al cerrar, avisar: el control (gamepad) no está probado; hacen falta las plantillas de exportación (con permiso); riesgo de fuentes en Steam Deck/Linux (los emojis ya casi no se usan); los WAV en `docs/` para escuchar; ritmo del simulador (abajo).
- Últimos cambios (4 dic, tarde): ver «Cambios del 4 de diciembre (tarde)»: íconos propios (logros, libreta, cursor), pausa rediseñada con teclas dibujadas, polaroid de la foto, Comprar lo que alcance, volumen de efectos, idioma automático; después: Ganzúa y Caja de música funcionan, modo demo (entregas 1–2) y presets de exportación, cronómetro opcional, porcentajes según idioma; luego vecinos con motivos (y el doctor y el alcalde), frases de Candado, primer trueno, FPS, ayudas según teclado/control, Q/E y LB/RB en la libreta, nombre en inglés bajo el logo.
- Ideas que siguen: probar «Comprar lo que alcance» y la polaroid jugando de verdad; quedan símbolos sueltos (◆ ★ ✓ ✕ ♥) en textos que dependen de la fuente; la mano sube de 26 a 195 durante la entrega 2, pero es gradual (unas 25 mejoras de imanes y manos de $280 a $2300), no un salto de golpe.

## Cambios del 4 de diciembre (tarde)
- Menú: el botón Continuar muestra entrega, llaves, tiempo jugado y una barrita de avance hacia el millón.
- Opciones: volumen de Efectos aparte (bus «Efectos») y botón Restablecer (deja el idioma y la pantalla completa).
- Libreta: botón «Comprar lo que alcance (N)» por rama (lo más barato primero; no compra la Puerta del Fondo). Captura: `--pose=panel --fundamentos`.
- Íconos de logros dibujados con vectores (`scripts/ach_icon.gd`): ya no usan emojis. Se ven en la tarjeta ¡LOGRO! y en la pestaña Logros (en gris si faltan); los PNG de Steam se rehicieron (`tools/make_ach_icons.gd`, `-- --sheet=hoja.png` para verlos todos).
- Libreta: pestañas y sellos de las tarjetas con dibujitos propios por rama (martillo, mano, llavero, imán, tablero, llave con patas, rombo, estrella, sobre, lápiz) en vez de emojis/símbolos. Hoja de revisión: `make_ach_icons.gd -- --sheet=x.png --ramas`.
- Idioma la primera vez: español si el sistema está en español, si no inglés (después manda lo que elijas en Opciones).
- Pausa rediseñada: barra de avance hacia el millón, fichas (entrega, recuerdos, tiempo, dinero), el consejo en un recuadro y los controles en letra chica.
- Bienvenida y pausa: los controles se muestran como teclas dibujadas ([WASD] moverse, [Click] agarrar…; con control, los botones).
- La mira crece suave al apuntar a algo usable (montaña, tablero, gato, radio, puerta).
- Foto (P): destello de cámara y una polaroid con la miniatura; botón FOTOS en la pausa (abre la carpeta) cuando ya sacaste alguna. Captura: `--pose=photo`.
- Libreta: sonido de hoja (sintetizado, `page` en sfx.gd) al abrir/cerrar y al cambiar de pestaña; aparece subiendo un poquito.
- Créditos: fila «Íconos». Capturas de Steam rehechas: `00_menu.png` (nuevo Continuar) y `07_libreta.png` (íconos nuevos).
- Correr con Shift (o L3 en el control): ×1.65 de velocidad y el campo de visión se abre un poco (no si apagaste el balanceo).
- Tarjeta de «Llegó otra entrega»: camioncito dibujado con el número que se mece al entrar, y «Entrega N de 6».
- Inglés: comillas tipográficas “así” en todas las notas y recuerdos (antes mezcladas con "rectas" y «españolas»); `T.quote()` pone «» en español y “” en inglés.
- Historia: la vecina «La maestra Elena» pasa a ser «La maestra Carmen» (Elena es la esposa de Mateo, ya fallecida). Inglés: «Don Chuy» se queda como Don; «mountain» en vez de «pile» en todos lados.
- Cursor del mouse con forma de llavecita dorada (dibujado por código en `UI.cursor_image()`).
- Mejoras que prometían cosas que no existían: la Ganzúa ahora sí abre sola un baúl pendiente (llave verde) cada 5 minutos y la Caja de música da +5 % a las máquinas; Lámpara, Tablero de candados, Contador, Lupa, Libreta, Mapa y Postal dicen con honestidad que abren más mejoras. Inglés: «+21%» sin espacio.
- Modo demo (Next Fest): exportando con la etiqueta de función `demo` (o con `--demo`) el juego llega hasta la entrega 2 y muestra «Fin de la demo» con invitación a la lista de deseados. Prueba: `main.tscn -- --sim --demo` se queda en la entrega 2.
- Opciones: «Cronómetro en pantalla» (para speedruns): tiempo jugado con décimas en la columna del HUD. Porcentajes con T.pct(): «80 %» en español, «80%» en inglés.
- Montaña: al borrarse espera al hilo que genera las llaves (antes, al cerrar a veces salían errores «previously freed»).
- Pedidos: cada vecino dice para qué quiere las llaves («Son para los casilleros de la escuela», «No dice para qué. Nunca dice.»). Al entregar, el agradecimiento varía (se fue silbando, te dejó un dulce…).
- Candado: frases a la caricia 1, 10, 50 y 100 («Candado duerme en tu chamarra…»). Dos consejos nuevos en la pausa.
- Menú en inglés: «A MILLION KEYS» bajo el logo (que está en español). Créditos: «Candado, the cat» (antes salía «Padlock»). Título de la ventana según el idioma.
- Inglés: Doña Rosa y Don Ernesto conservan el Doña/Don, igual que Don Chuy.
- Con control conectado, las indicaciones dicen «A · …» en vez de «CLICK · …» (y «A: SALTAR» en la intro). La ayuda de la esquina cambia a «Y libreta · START pausa» al conectar un control.
- Pedidos: dos vecinos nuevos, el doctor (el que siempre pierde las llaves, como dice una nota) y el alcalde.
- Primer trueno: «Candado se esconde bajo la mesa. A Mateo le encantaban las tormentas.»
- Tarjeta final: también cuenta las caricias a Candado.
- Opciones: «Mostrar FPS» (junto al cronómetro en el HUD).
- Probado a 1280×800 (Steam Deck, 16:10): el HUD se acomoda bien (stretch «expand»).
- Libreta: Q/E en el teclado y LB/RB en el control pasan de pestaña (y un consejo lo dice). La tecla B (X en el control) hace «Comprar lo que alcance».
- Aviso «ObjectDB instances leaked at exit»: son sonidos sintetizados (AudioStreamWAV) guardados en cachés estáticas; solo pasa al cerrar y no afecta al juego.
- Capturas con `--pad`: simula un control conectado (para ver las ayudas con botones). Controles con mando: cruceta abajo = foto.
- Consejos de la pausa según el aparato: con control no salen los de teclas/mouse y sale uno propio del control; la libreta dice «LB / RB», «· X» y «✕ B» con control.

## Cambios del 4 de diciembre (mañana)
- Pausa: un consejo al azar cada vez y línea de controles. Aviso discreto «Partida guardada» cada autoguardado.
- Simulador de partida: `Godot --headless --path . main.tscn -- --sim`. Jugador ideal (sin perder tiempo, compra lo más barato): entrega 2 a los 8 min, 3 a los 28, 4 a los 44, 5 a 1 h 02, 6 a 1 h 20, final a 1 h 49. Una persona real: ~2–3× (3–5 h). La mano salta de 26 a 195 entre la entrega 2 y la 3: vigilar en las pruebas con gente.
- ⚠️ Pendiente IMPORTANTE para Steam: toda la interfaz usa fuentes del sistema (Segoe UI, Bahnschrift: vienen con Windows). En Steam Deck/Linux/Mac se vería con otra letra. Aplicar las fuentes ya descargadas (Luckiest Guy + Nunito, en `assets/fonts/`) cuando lo decidas.
- ⚠️ Pendiente (casi resuelto: logros y libreta ya son dibujos; quedan símbolos sueltos como ◆ ★ ✓ ✕ en textos): la interfaz usaba emojis que dependen de la fuente del sistema. En Steam Deck/Linux podrían verse como cuadritos: incluir una fuente de emojis libre (p. ej. Noto Color Emoji, OFL; necesita permiso para descargarla) o cambiarlos por íconos dibujados.
- Pedidos de los vecinos: suena la campanita y alguien pide N llaves de un tipo en 2 minutos; si cumples, paga y se sella ¡ENTREGADO!
- Pausa con botones (Seguir, Opciones, Menú principal, Salir del juego).
- Opciones: apagar balanceo/sacudidas de cámara (mareo) e invertir eje vertical.
- Pedidos urgentes (1 minuto, pagan casi el doble) y campanita de la puerta que se sacude al llegar un pedido.
- Libreta: pestaña Recuerdos para releer las notas de Mateo y lo de los baúles.
- Rayos que hacen parpadear los focos; flechas del teclado para moverse; controles en la pausa.
- Textos de tienda en `docs/steam/TIENDA.md`.
- Capturas 1920×1080 para la página de Steam en `docs/steam/` (se rehacen con `--pose=... --noach`).

## Cambios del 4 de diciembre (madrugada)
- Tormenta: de vez en cuando relampaguea por las ventanas y truena (logro "Tormenta").
- La radio tiene 3 estaciones (bolero, vals, cumbia): click en la radio para cambiar (logro "Dial").
- Candado a veces te trae una llave dorada en la boca y se sienta a esperarte: tómala y te da dinero (logro "Regalo").
- Progreso sin conexión: al volver, las máquinas trabajaron a media velocidad (hasta 8 h) y te lo dice la bienvenida.
- Guardado seguro: escribe a `.tmp`, guarda copia `.bak` y si el archivo se daña carga la copia.
- Opciones también desde la pausa (O): volumen, ambiente, sensibilidad, campo de visión, pantalla completa, vsync, calidad gráfica.
- Calidad gráfica baja/media/alta: menos llaves dibujadas y sin brillo en equipos modestos.
- Idioma inglés completo (`data/en.json`), selector en Opciones del menú; `tools/i18n_check.gd` revisa que no falte nada.
- Control (gamepad): palancas, A agarra, Y libreta, Start pausa, B atrás, X opciones. ⚠️ Sin probar con control físico.
- Mantener click sigue agarrando; pasos al caminar; pestaña "Números" en la libreta con estadísticas.
- Después del final se puede seguir jugando (C); la pausa se activa sola si cambias de ventana.
- Ícono del juego (llave dorada) y pantalla de arranque.
- Intro: la luz del local entra por la puerta y deja ver la montaña en la oscuridad antes de prender las luces.

## Cambios del 3 de diciembre (noche)
- Libreta de Mateo: el panel de mejoras ahora es una libreta de papel con pestañas por rama y tarjetas.
- Lluvia en el techo y la radio de Mateo con un bolero (todo sintetizado). La radio se apaga con E.
- Candado, el gato de Mateo: duerme, pasea esquivando la montaña y ronronea si lo acaricias.
- 25 logros (mismos ids que se usarán en Steamworks) con tarjeta dorada y pestaña en la libreta.
- Meta guía en el HUD: tutorial de los primeros pasos y después el siguiente logro.
- Final: la Puerta del Fondo se abre sola, se prende la luz y entras al cuartito del banco de 1961.
- Menú: créditos, fondo nuevo, opciones en papel. Volumen aparte para lluvia y radio.

## Cambios del 3 de diciembre
- Modelos 3D de verdad (CC0, ver `assets/models/CREDITS.md`): KayKit Furniture Bits, Kenney Furniture Kit y Factory Kit.
- Rincón de Mateo convertido en sala: sofá, sillón, alfombra, mesa de centro con radio, tele vieja, plantas, lámpara de pie.
- Paredes llenas de punta a punta: libreros con libros y cajitas, pilas de cajas, barriles; libreros en la pared del frente.
- Historia: estantería del 68 y cajas de mudanza con modelos reales.
- Máquinas: tolvas y clasificadora con modelos del Factory Kit.
- Luz: ambiente frío y bajo + lámparas cálidas (charcos de luz), tonemap ACES, más contraste.
- Capturas: `--cam=x,z,giro,inclinación` y `--nohud` para revisar cualquier rincón.
- Montaña más brillante (llaves menos metálicas + brillo de borde, luces de relleno al pie).
- Piso de cemento con manchas (textura de ruido), línea amarilla de seguridad alrededor de la montaña,
  mesa de clasificar con charolas y banquitos, tarimas con costales de llaves, cubetas llenas de llaves.

## Cambios del 2 de diciembre (tarde)
- Un solo cuarto con una sola montaña; 6 entregas en lugar de 6 naves.
- Montaña: llaves con relieve metálico (mapa de normales) y núcleo hecho de llaves (sin círculo negro).
- Decoración: guirnalda de focos, polvo en el aire, rincón de Mateo (sillón, radio, lámpara), llaveros en las paredes,
  máquina de copiar llaves, cartel CERRAJERÍA MATEO; con cada entrega: estantería del 68, cajas de mudanza, archivadores, vitrina.
- Game feel: llaves que saltan al agarrar, +N y +$ flotantes, sacudida de cámara, balanceo al caminar, tableros que rebotan.
- La prueba automática ya no borra tu partida (usa su propio archivo).

## Estado al 2 de diciembre de 2026
Hecho en esta tanda: zonas 1–6 jugables de punta a punta, 300 mejoras conectadas, máquinas, baúles,
notas de Mateo, sonidos, guardado y menú principal. Prueba automática: OK.

**Lo siguiente (en orden):**
1. 👤 Jugar 15–20 min y anotar qué se siente lento, aburrido o roto.
2. Rebalancear la capacidad de la mano: con muchas mejoras llega a ~180 llaves (demasiado).
3. Fuentes del juego (Luckiest Guy + Nunito): ya descargadas en `assets/fonts/`, se aplican cuando digas.
4. Árbol de mejoras con forma de llave en lugar de la lista.

## Cómo probar sin abrir el editor
```
Godot --headless --path . main.tscn -- --selftest                  # prueba la lógica
Godot --path . main.tscn -- --shot=captura.png --pose=zone3        # captura (intro|far|boards|grab|panel|zone3|machines|machines2|delivery|ending|gift|storm|options|welcome) [--lang=en] [--nohud]
Godot --path . -- --shot=menu.png                                   # captura del menú
```
- ✅ Documentación para el equipo: README.md reescrito (abrir, controles, F9, pruebas, exportar, reglas) y docs/ARQUITECTURA.md (cómo está armado el código)
- ✅ Documentación con capturas: docs/COMO-SE-JUEGA.md (recorrido de una partida), galería en el README, docs/img/ con 16 capturas del juego, y en ARQUITECTURA diagrama de secuencia, glosario, máquinas y cómo trabajar entre dos con git
- ✅ GIF del juego en el README (intro, agarrar y colgar, árbol, máquinas, montaña bajando): poses gif_loop/gif_tree/gif_shrink + tools/grabar_gifs.ps1 y tools/make_gifs.py (Movie Maker a 20 fps)
- ✅ Avisos: si no caben en una línea se parten en dos en el centro, ya no los tapa el papelito del pedido
- ✅ Revisión de errores:
  - Las máquinas ya no se rehacen en cada compra: solo cambia la familia comprada y los agentes no se reinician.
  - Las llaves verdes de tramos terminados ya no se abren solas: se quedan en la montaña.
  - Agarrar reparte las llaves entre tramos.
  - La llave verde ya no descuadra el conteo.
  - La simulación (--sim) va en orden e imprime cada tramo.
  - Se borró el código muerto de las entregas.
  - El texto de la demo ya no habla de Steam.
  - README con tabla «qué está hecho y qué no» y docs/steam/LEEME.md: Steam NO está implementado.
- ✅ Calidad gráfica de verdad y en vivo:
  - Antes solo se leía al construir el cuarto y no tocaba la resolución ni el antialiasing.
  - Ahora la Baja va a 60 % de resolución con FSR, sin AA, sin sombras ni efectos.
  - La Media va a 80 % de resolución, con SSAO, brillo y desenfoque.
  - La Alta va a 100 %, con MSAA 2× y niebla volumétrica.
  - Medido en Iris Xe: Baja y Media a 60 FPS (tope de vsync), Alta a 41 FPS.
  - Argumento de prueba: --quality=N.

- **Repaso visual y pulido**
  - Hay tres logros que repetían a otros. Ahora cuentan otras cosas: «La primera nota» (1 tramo), «Esto no para» (4 tramos) y «Toda la historia» (los 40 baúles).
  - Esos tres llevan íconos nuevos: nota doblada y baúl con el 40. Antes salía un camión de la época de las entregas.
  - El cartel de fin de demo ya no corta la frase a la mitad.
  - Se ajustó la posición de la nota.
  - El consejo de Shift ahora habla de la trastienda.
  - Al salir, el juego calla el audio y espera medio segundo (quit_clean en menu.gd). Así Godot no avisa «2 resources still in use at exit»; con la espera, 10 de 10 salidas limpias.
  - La pose panel acepta --scroll=N, para capturar el final de la lista.

- **Segunda revisión de fallos**
  - **Baúles repetidos.** La llave verde que llevas en la mano no contaba como encontrada. Si se seguía ordenando ese tramo, salía otro baúl igual, con su Recuerdo extra, y la historia se adelantaba. Ahora vive en `gs.held_mystery` y sí cuenta. El selftest lo prueba.
  - **Llave verde perdida al salir.** Si guardabas y salías con ella en la mano, el baúl se perdía. Ahora al guardar vuelve a la montaña.
  - **Partidas viejas o dañadas.** Si traen menos de 6 tramos, se completan al cargar en vez de tronar.
  - **Tableros de las máquinas.** Los que llenan las máquinas ahora cuentan para «Tablero lleno», «Archivista» y los Números.
  - **Aprendiz / Oficial cerrajero.** Ya no cuentan «Primer día», que viene regalado.
  - **Ayuda de la esquina.** Se esconde mientras está abierta la libreta, para que no se asome debajo.
  - **Revisión.** Las 30 poses de captura corren sin un solo error ni aviso. La simulación termina el millón en 1 h 46 min.

- **Pausa:** la píldora «5 DE 5 TABLEROS» venía de cuando había entregas y siempre decía lo mismo. Ahora muestra los tableros llenos («N TABLEROS LLENOS» / «N BOARDS FILLED»).

- **Opciones: interruptores propios.** El de Godot casi no se distinguía prendido de apagado sobre el papel.
  - Prendido es dorado, con la bolita oscura a la derecha.
  - Apagado es gris, con la bolita crema a la izquierda.
  - Miden 38×20, no más alto que el texto, para que el panel siga cabiendo en el menú.

- **Libreta, repaso:**
  - El resaltador de los avisos pinta un trazo por renglón; antes, si el aviso se partía en dos, solo se resaltaba el segundo.
  - «LLAVES POR ORDENAR» más grande y con contorno grueso, para que se lea sin la placa aunque detrás pase un letrero.
  - Con la libreta abierta, el papelito del logro queda pegado dentro de la hoja.
  - Fuera el interruptor viejo de opciones (lo reemplazó la casilla) y una separación repetida del HUD.