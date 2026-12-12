@tool
class_name CMEdicao
extends RefCounted
## Modo edição (Tab, como no Blender): vértices, arestas e faces dos blocos selecionados.
## O bloco é uma caixa alinhada; cada parte é um conjunto de cantos (0..7, ver CMComandos.canto).
## Escolher uma parte e movê-la ou escalá-la muda os lados da caixa que passam por ela.

const RAIO_PX := 12.0

## As 12 arestas: pares de cantos que diferem em um bit.
const ARESTAS := [
	[0, 1], [2, 3], [4, 5], [6, 7],   # ao longo de X
	[0, 2], [1, 3], [4, 6], [5, 7],   # ao longo de Y
	[0, 4], [1, 5], [2, 6], [3, 7],   # ao longo de Z
]

## As 6 faces (eixo * 2 + lado), com os cantos em volta (para desenhar o contorno).
const FACES := [
	[0, 2, 6, 4], [1, 3, 7, 5],   # -X, +X
	[0, 1, 5, 4], [2, 3, 7, 6],   # -Y, +Y
	[0, 1, 3, 2], [4, 5, 7, 6],   # -Z, +Z
]


static func cantos_do_elemento(modo: String, elem: int) -> Array:
	match modo:
		"vertice":
			return [elem]
		"aresta":
			return ARESTAS[elem].duplicate()
		"face":
			return FACES[elem].duplicate()
	return []


## O elemento de `modo` mais perto do mouse entre as caixas {id: AABB}.
## Devolve {} ou {id, elem, cantos}.
static func escolher(cam: Camera3D, mouse: Vector2, caixas: Dictionary, modo: String, raio: float = RAIO_PX) -> Dictionary:
	var melhor := {}
	var md := INF
	var o := cam.project_ray_origin(mouse)
	var d := cam.project_ray_normal(mouse)
	for id in caixas:
		var a: AABB = caixas[id]
		match modo:
			"vertice":
				for i in 8:
					var p := CMComandos.canto(a, i)
					if cam.is_position_behind(p):
						continue
					var dist := cam.unproject_position(p).distance_to(mouse)
					# Entre dois cantos no mesmo lugar da tela, ganha o da frente.
					var nota := dist + cam.global_position.distance_to(p) * 0.01
					if dist <= raio and nota < md:
						md = nota
						melhor = {"id": id, "elem": i, "cantos": [i]}
			"aresta":
				for e in ARESTAS.size():
					var pa := CMComandos.canto(a, ARESTAS[e][0])
					var pb := CMComandos.canto(a, ARESTAS[e][1])
					if cam.is_position_behind(pa) or cam.is_position_behind(pb):
						continue
					var sa := cam.unproject_position(pa)
					var sb := cam.unproject_position(pb)
					var q := Geometry2D.get_closest_point_to_segment(mouse, sa, sb)
					var dist := q.distance_to(mouse)
					var nota := dist + cam.global_position.distance_to((pa + pb) * 0.5) * 0.01
					if dist <= raio and nota < md:
						md = nota
						melhor = {"id": id, "elem": e, "cantos": ARESTAS[e].duplicate()}
			"face":
				var hit := CMVista._raio_aabb(o, d, a)
				if hit.is_empty():
					continue
				var t: float = hit["t"]
				if t < md:
					var n: Vector3 = hit["n"]
					var k := 0 if absf(n.x) > 0.5 else (1 if absf(n.y) > 0.5 else 2)
					var f := k * 2 + (1 if n[k] > 0 else 0)
					md = t
					melhor = {"id": id, "elem": f, "cantos": FACES[f].duplicate()}
	return melhor


## Partes dentro de um retângulo da tela: {id: [cantos]}. Aresta e face entram quando todos
## os cantos dela estão dentro.
static func na_caixa(cam: Camera3D, ret: Rect2, caixas: Dictionary, modo: String) -> Dictionary:
	var r := {}
	for id in caixas:
		var a: AABB = caixas[id]
		var dentro := {}
		for i in 8:
			var p := CMComandos.canto(a, i)
			dentro[i] = not cam.is_position_behind(p) and ret.has_point(cam.unproject_position(p))
		var sel: Array = []
		var grupos: Array = []
		match modo:
			"vertice":
				for i in 8:
					grupos.append([i])
			"aresta":
				grupos = ARESTAS
			"face":
				grupos = FACES
		for g in grupos:
			if g.all(func(i): return dentro[i]):
				for i in g:
					if not sel.has(i):
						sel.append(i)
		if not sel.is_empty():
			r[id] = sel
	return r


## Soma (ou tira, se já estavam todos) os cantos de `novos` em `partes`.
static func alternar(partes: Dictionary, id: String, novos: Array) -> void:
	var atual: Array = partes.get(id, [])
	if novos.all(func(i): return atual.has(i)):
		for i in novos:
			atual.erase(i)
	else:
		for i in novos:
			if not atual.has(i):
				atual.append(i)
	if atual.is_empty():
		partes.erase(id)
	else:
		partes[id] = atual


## Centro dos cantos escolhidos (o pivô, como o "ponto médio" do Blender).
static func centro(caixas: Dictionary, partes: Dictionary) -> Vector3:
	var soma := Vector3.ZERO
	var n := 0
	for id in partes:
		if not caixas.has(id):
			continue
		for i in partes[id]:
			soma += CMComandos.canto(caixas[id], int(i))
			n += 1
	return soma / n if n > 0 else Vector3.ZERO


## Caixa que envolve os cantos escolhidos.
static func caixa_das_partes(caixas: Dictionary, partes: Dictionary) -> AABB:
	var r := AABB()
	var primeiro := true
	for id in partes:
		if not caixas.has(id):
			continue
		for i in partes[id]:
			var p := CMComandos.canto(caixas[id], int(i))
			if primeiro:
				r = AABB(p, Vector3.ZERO)
				primeiro = false
			else:
				r = r.expand(p)
	return r
