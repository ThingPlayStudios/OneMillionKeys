extends RefCounted
## Datos de las 6 zonas (del GDD) y los textos de Mateo.

const TOTAL := 1000000

## El juego pasa en la trastienda de la cerrajería de Don Mateo: un cobertizo detrás
## del mostrador que por dentro es muchísimo más grande que por fuera.
const ZONES = [
	{"name": "La Trastienda", "size": 2000, "types": [0, 1], "chests": 2},
	{"name": "La Estantería", "size": 18000, "types": [0, 1, 2], "chests": 4},
	{"name": "Las Cajas de Mudanza", "size": 80000, "types": [0, 1, 2, 3], "chests": 6},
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
]

const ENDING = "Detrás de la Puerta del Fondo está el banco de trabajo de 1961,\nel delantal colgado y la llave de la tienda.\n\nHay una última nota:\n«Ahora la tienda tiene quien se acuerde. —M.»"


static func size(z: int) -> int:
	return int(ZONES[z]["size"])


static func zone_name(z: int) -> String:
	return ZONES[z]["name"]


static func types(z: int) -> Array:
	return ZONES[z]["types"]


## Medidas de cada nave: lo justo para la montaña, los tableros a los lados y pasillos.
static func pile_dims(z: int) -> Vector2:
	return load("res://scripts/pile.gd").dims(size(z))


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
