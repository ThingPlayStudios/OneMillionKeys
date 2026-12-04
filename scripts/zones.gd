extends RefCounted
## Los 6 tramos del millón y los textos de Mateo.
## Ya no hay entregas: el cuarto está completo desde el inicio, con los 5 tableros. Los tramos
## solo marcan la historia (al terminar uno llega una nota de Mateo) y reparten los baúles.

const TOTAL := 1000000

## El juego pasa en la trastienda de la cerrajería de Don Mateo: un cobertizo detrás
## del mostrador que por dentro es muchísimo más grande que por fuera.
const ZONES = [
	{"name": "La Trastienda", "size": 2000, "types": [0, 1, 2, 3, 4], "chests": 2},
	{"name": "La Estantería", "size": 18000, "types": [0, 1, 2, 3, 4], "chests": 4},
	{"name": "Las Cajas de Mudanza", "size": 80000, "types": [0, 1, 2, 3, 4], "chests": 6},
	{"name": "El Archivo del Pueblo", "size": 150000, "types": [0, 1, 2, 3, 4], "chests": 8},
	{"name": "La Vitrina", "size": 250000, "types": [0, 1, 2, 3, 4], "chests": 10},
	{"name": "El Fondo", "size": 500000, "types": [0, 1, 2, 3, 4], "chests": 10},
]

## Nota que llega por el tubo al abrir cada zona.
const ZONE_NOTES = [
	"Muchacho: hoy te toca ordenar la trastienda.\nSon unas poquitas llaves, nada más.\nCuelga cada una en el tablero de su tipo. Vuelvo a las 5.\n\nPD: no abras la puerta del fondo.",
	"¿Ya terminaste? Detrás hay una estantería que armé en el 68.\nAhí guardaba las llaves de la escuela.\nLas de paleta son pesadas: agárralas con cariño.",
	"Esas cajas son de cuando nos mudamos al pueblo con Elena.\nElla le ponía etiqueta a todo. Yo no.\nPerdón por eso.",
	"El archivo del pueblo. Cada casa, cada coche, cada candado de bicicleta\npasó por mis manos. Ahora no me acuerdo de la mitad.\nLas llaves sí se acuerdan.",
	"La vitrina era de Elena. Decía que una llave es la confianza de alguien.\nSi las ordenas, a lo mejor yo también me ordeno un poco.",
	"Ya sé que te dije que no abrieras la puerta del fondo.\nÁbrela. Pero termina primero.",
]

## Lo que hay dentro de cada baúl (llave misteriosa). Se recorren en orden.
const CHEST_NOTES = [
	"Una foto: Mateo joven con Elena, frente a la cerrajería recién pintada. 1961.",
	"La llave del primer coche del pueblo. La etiqueta dice: «el doctor siempre la pierde».",
	"Una carta de Elena: «Mateo, ponle nombre a las cajas. Te quiero igual».",
	"Un candado de bicicleta con un corazón rayado. Nunca tuvo llave.",
	"La llave de la escuela. Mateo la copió 41 veces: los directores siempre la perdían.",
	"Una receta de alfajores escrita a mano, manchada de café.",
	"Un llavero de la playa, 1974. El único viaje que hicieron.",
	"Un ticket de la ferretería: «3 llaves en blanco, 1 sonrisa». La letra es de Elena.",
	"Un dibujo de un ratón con sombrero. Firmado: «para el ayudante».",
	"La llave del hospital, 1998. Sin nota. Está gastada de tanto apretarla.",
	"Una lista: «cosas que no quiero olvidar». La mitad está tachada.",
	"Una medalla de cerrajero del año. Atrás dice: «Elena me obligó a ir».",
	"La llave de la iglesia. La etiqueta dice: «el padre Tomás la devuelve los lunes».",
	"Un recibo de 1983: «Copia de llave para Doña Rosa. Pagó con una gallina».",
	"La llave del cine del pueblo, que cerró en 1989. Todavía huele a palomitas.",
	"Una foto del desfile de 1979: Mateo carga en el hombro una llave gigante de cartón.",
	"Una caja de fósforos con un teléfono anotado. Al lado, con la letra de Elena: «no llames, ve».",
	"La llave de la tiendita de Lupita. Mateo le arregló la cerradura gratis durante veinte años.",
	"Un cuaderno con la fecha en que nació cada niño del pueblo. Al margen: cuántas llaves les hizo.",
	"Una llave doblada en forma de anillo. La nota dice: «la primera. Dijo que sí».",
	"El delantal de Elena, con las iniciales bordadas: «E. y M.». La M está al revés.",
	"Un frasco de botones. Elena guardaba uno por cada cliente que volvía.",
	"Una postal de la playa que nunca mandaron. Dice: «estamos aquí, por fin».",
	"La llave de la casa azul, la primera que rentaron. Elena pintó la puerta ella sola.",
	"Un casete con una etiqueta: «Boleros, lado A. Lado B: Mateo cantando (no escuchar)».",
	"Un recorte de periódico: «Cerrajero abre la caja fuerte del banco en cuatro minutos». La foto salió movida.",
	"Los lentes de Elena, doblados sobre una lista del súper: «pan, hilo, paciencia».",
	"Una llave chiquita sin etiqueta. Es la de la vitrina. La vitrina nunca estuvo cerrada.",
	"Una carta de Elena desde el hospital: «Cuando yo no esté, que alguien te ayude con las llaves».",
	"Un gatito de cerámica naranja. Abajo dice: «Candado I». El de ahora es el tercero.",
	"Una libreta de Mateo, 2009: «Hoy no me acordé del nombre de la calle. De su llave, sí».",
	"Una foto de un niño sentado en el mostrador con una llave en la boca. Atrás: «el ayudante, 4 años».",
	"Un dibujo de niño de la trastienda con un millón de rayitas. Título: «las llaves del abuelo».",
	"Un sobre con 41 llaves de la escuela. La etiqueta dice: «por si el director pierde la 42».",
	"La lista de «cosas que no quiero olvidar», versión nueva. Tiene un solo renglón: tu nombre.",
	"Un reloj de bolsillo parado a las 5. Mateo siempre decía «vuelvo a las 5».",
	"Una caja con llaves sin dueño. La tapa dice: «para las puertas que todavía no existen».",
	"La receta de los alfajores, copiada con otra letra. Abajo: «¿Así, abuelo?» y una palomita.",
	"Una llave con un listón rojo. La etiqueta dice: «Puerta del Fondo. Cuando termines».",
	"Una foto de hoy: tú, frente a la cerrajería, sin darte cuenta de la cámara. Atrás: «La tienda, otra vez con alguien adentro».",
]

const ENDING = "Detrás de la Puerta del Fondo está el banco de trabajo de 1961,\nel delantal colgado y la llave de la tienda.\n\nHay una última nota:\n«Ahora la tienda tiene quien se acuerde. —M.»"


static func size(z: int) -> int:
	return int(ZONES[z]["size"])


static func zone_name(z: int) -> String:
	return ZONES[z]["name"]


static func types(z: int) -> Array:
	return ZONES[z]["types"]


## Medidas de cada nave: lo justo para la montaña, los tableros a los lados y pasillos.
static func pile_dims(_z: int) -> Vector2:
	# un solo cuarto: medido para la montaña del millón (radio ~11 m), no para el tramo
	return load("res://scripts/pile.gd").dims(6000)


static func width(z: int) -> float:
	return roundf(pile_dims(z).x * 2.0 + 19.0)


static func length(z: int) -> float:
	return roundf(pile_dims(z).x * 2.0 + 22.0)


## Llaves ordenadas (en total) que hacen falta para abrir la zona z (0 = primera).
## Igual que en la simulación: todas las anteriores menos el 20 % de la última.
static func unlock_at(z: int) -> int:
	if z <= 0:
		return 0
	var s := 0
	for i in z:
		s += size(i)
	return s - int(0.2 * size(z - 1))
