extends RefCounted
## Logros. Se revisan cada segundo contra la partida; los que se cumplen se guardan en gs.achievements.
## Los ids están pensados para Steamworks (Steam todavía no está conectado). No cambiarlos:
## las partidas guardadas los usan. Por eso «entrega2/4/6» conservan el nombre de cuando había entregas.

const LIST := [
	{"id": "primera", "name": "La primera", "desc": "Cuelga tu primera llave.", "icon": "🔑"},
	{"id": "cien", "name": "Cien", "desc": "Ordena 100 llaves.", "icon": "💯"},
	{"id": "mil", "name": "Mil llaves", "desc": "Ordena 1,000 llaves.", "icon": "🗝"},
	{"id": "diezmil", "name": "Diez mil", "desc": "Ordena 10,000 llaves.", "icon": "📦"},
	{"id": "cienmil", "name": "Cien mil", "desc": "Ordena 100,000 llaves.", "icon": "🏗"},
	{"id": "medio", "name": "La mitad", "desc": "Ordena 500,000 llaves.", "icon": "⚖"},
	{"id": "millon", "name": "Un millón de llaves", "desc": "Ordena todas. Todas.", "icon": "👑"},
	{"id": "tablero", "name": "Tablero lleno", "desc": "Llena un tablero completo.", "icon": "▦"},
	{"id": "tableros25", "name": "Archivista", "desc": "Llena 25 tableros.", "icon": "🗄"},
	{"id": "llenas", "name": "Manos llenas", "desc": "Llena el llavero hasta que no quepa ni una.", "icon": "✋"},
	{"id": "error", "name": "Eso no va ahí", "desc": "Intenta colgar llaves en el tablero equivocado.", "icon": "✗"},
	{"id": "entrega2", "name": "La primera nota", "desc": "Termina el primer tramo (2,000 llaves): llega una nota por el tubo.", "icon": "✉"},
	{"id": "entrega4", "name": "Esto no para", "desc": "Termina cuatro tramos del millón (250,000 llaves).", "icon": "✉"},
	{"id": "entrega6", "name": "Toda la historia", "desc": "Abre los 40 baúles de Mateo.", "icon": "◆"},
	{"id": "baul", "name": "Un recuerdo", "desc": "Abre tu primer baúl.", "icon": "◆"},
	{"id": "recuerdos10", "name": "Álbum de fotos", "desc": "Abre 10 baúles.", "icon": "📷"},
	{"id": "gato", "name": "Amigo de Candado", "desc": "Acaricia al gato.", "icon": "🐈"},
	{"id": "gato25", "name": "Candado te eligió", "desc": "Acaricia al gato 25 veces.", "icon": "♥"},
	{"id": "regalo", "name": "Un regalo de Candado", "desc": "Recibe la llave que te trae el gato.", "icon": "🎁"},
	{"id": "radio", "name": "Silencio, por favor", "desc": "Apaga la radio de Mateo.", "icon": "📻"},
	{"id": "dial", "name": "Buscando estación", "desc": "Escucha las tres estaciones de la radio.", "icon": "🎶"},
	{"id": "foto", "name": "Para el álbum", "desc": "Saca una foto de la trastienda (tecla P).", "icon": "📸"},
	{"id": "tormenta", "name": "Noche de tormenta", "desc": "Escucha 10 truenos en la trastienda.", "icon": "⛈"},
	{"id": "pedido", "name": "A sus órdenes", "desc": "Entrega el pedido de un vecino a tiempo.", "icon": "🛎"},
	{"id": "pedidos15", "name": "El cerrajero del barrio", "desc": "Entrega 15 pedidos a tiempo.", "icon": "🏘"},
	{"id": "maquinas", "name": "No estás solo", "desc": "Algo ordena llaves por ti.", "icon": "⚙"},
	{"id": "mejoras10", "name": "Aprendiz", "desc": "Compra 10 mejoras.", "icon": "📓"},
	{"id": "mejoras100", "name": "Oficial cerrajero", "desc": "Compra 100 mejoras.", "icon": "📘"},
	{"id": "rico", "name": "Caja fuerte", "desc": "Junta $100,000 al mismo tiempo.", "icon": "💰"},
	{"id": "hora", "name": "Una tarde con Mateo", "desc": "Juega una hora.", "icon": "☕"},
	{"id": "puerta", "name": "La Puerta del Fondo", "desc": "Abre la puerta. Termina la historia.", "icon": "🚪"},
]


static func by_id(id: String) -> Dictionary:
	for a in LIST:
		if a["id"] == id:
			return a
	return {}


## Devuelve los ids que se acaban de cumplir (y los marca en la partida).
static func check(game) -> Array:
	var gs = game.gs
	var total: int = gs.total_sorted()
	var cond := {
		"primera": total >= 1,
		"cien": total >= 100,
		"mil": total >= 1000,
		"diezmil": total >= 10000,
		"cienmil": total >= 100000,
		"medio": total >= 500000,
		"millon": total >= 1000000,
		"tablero": gs.stat("boards") >= 1,
		"tableros25": gs.stat("boards") >= 25,
		"llenas": gs.stat("full_hand") >= 1,
		"error": gs.stat("wrong") >= 1,
		"entrega2": gs.zones_done.count(true) >= 1,
		"entrega4": gs.zones_done.count(true) >= 4,
		"entrega6": gs.chest_note_idx >= 40,
		"baul": gs.chest_note_idx >= 1,
		"recuerdos10": gs.chest_note_idx >= 10,
		"gato": gs.stat("pets") >= 1,
		"gato25": gs.stat("pets") >= 25,
		"regalo": gs.stat("gifts") >= 1,
		"radio": gs.stat("radio_off") >= 1,
		"dial": gs.stat("radio_dial") >= 2,
		"foto": gs.stat("photos") >= 1,
		"tormenta": gs.stat("thunder") >= 10,
		"pedido": gs.stat("orders") >= 1,
		"pedidos15": gs.stat("orders") >= 15,
		"maquinas": game.auto_rate() > 0.0,
		# «Primer día» (id 0) viene regalado: no cuenta como compra
		"mejoras10": game.up.owned.size() - 1 >= 10,
		"mejoras100": game.up.owned.size() - 1 >= 100,
		"rico": gs.money >= 100000.0,
		"hora": gs.play_time >= 3600.0,
		"puerta": gs.finished,
	}
	var out := []
	for id in cond:
		if cond[id] and not gs.achievements.has(id):
			gs.achievements.append(id)
			out.append(id)
	return out
