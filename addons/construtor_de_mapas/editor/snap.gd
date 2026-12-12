@tool
class_name CMSnap
extends RefCounted
## Snap por vértice, aresta e face contra caixas (AABB) de outros objetos.
## Tudo medido na tela: um alvo vale se estiver a até `raio_px` pixels do ponto.

const RAIO_PX := 14.0
const ARESTAS := [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]


static func cantos(a: AABB) -> Array:
	var mn := a.position
	var mx := a.end
	return [Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mn.y, mx.z), Vector3(mn.x, mn.y, mx.z),
		Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z)]


## O melhor alvo perto do ponto da tela: vértice ganha de aresta, que ganha de face.
## modos: {"vertice": bool, "aresta": bool, "face": bool}. Devolve {} ou {pos, tipo, dist, a?, b?, face?}.
static func procurar(cam: Camera3D, tela: Vector2, alvos: Array, modos: Dictionary, raio_px: float = RAIO_PX) -> Dictionary:
	var o := cam.project_ray_origin(tela)
	var d := cam.project_ray_normal(tela)
	var melhor := {}
	if modos.get("vertice", false):
		var md := raio_px
		for a: AABB in alvos:
			for c: Vector3 in cantos(a):
				if cam.is_position_behind(c):
					continue
				var dist := cam.unproject_position(c).distance_to(tela)
				if dist < md:
					md = dist
					melhor = {"pos": c, "tipo": "vertice", "dist": dist}
		if not melhor.is_empty():
			return melhor
	if modos.get("aresta", false):
		var md := raio_px
		for a: AABB in alvos:
			if a.size.length() < 0.001:
				continue
			var cs := cantos(a)
			for ar in ARESTAS:
				var pa: Vector3 = cs[ar[0]]
				var pb: Vector3 = cs[ar[1]]
				if pa.distance_to(pb) < 0.001:
					continue
				var r := Geometry3D.get_closest_points_between_segments(o, o + d * 4000.0, pa, pb)
				var q: Vector3 = r[1]
				if cam.is_position_behind(q):
					continue
				var dist := cam.unproject_position(q).distance_to(tela)
				if dist < md:
					md = dist
					melhor = {"pos": q, "tipo": "aresta", "dist": dist, "a": pa, "b": pb}
		if not melhor.is_empty():
			return melhor
	if modos.get("face", false):
		var mt := INF
		for a: AABB in alvos:
			if a.size.x < 0.001 or a.size.y < 0.001 or a.size.z < 0.001:
				continue
			var hit = a.intersects_ray(o, d)
			if hit == null:
				continue
			var t: float = (hit - o).length()
			if t < mt:
				mt = t
				melhor = {"pos": hit, "tipo": "face", "dist": 0.0, "face": _face(a, hit)}
	return melhor


## Para mover: escolhe, entre os pontos de origem (cantos da seleção já deslocada),
## o par origem→alvo mais próximo na tela. Devolve {} ou o alvo com "fonte".
static func casar(cam: Camera3D, fontes: Array, alvos: Array, modos: Dictionary, mouse: Vector2, raio_px: float = RAIO_PX) -> Dictionary:
	var melhor := {}
	var sem_face := modos.duplicate()
	sem_face["face"] = false
	for f: Vector3 in fontes:
		if cam.is_position_behind(f):
			continue
		var r := procurar(cam, cam.unproject_position(f), alvos, sem_face, raio_px)
		if r.is_empty():
			continue
		r["fonte"] = f
		# Entre os pares que estão perto na tela, vale o que pede o menor ajuste no espaço:
		# canto de baixo com canto de baixo, sem afundar a peça no chão.
		r["ajuste"] = (r["pos"] - f).length()
		if melhor.is_empty() or _prioridade(r) > _prioridade(melhor) or (_prioridade(r) == _prioridade(melhor) and r["ajuste"] < melhor["ajuste"]):
			melhor = r
	if melhor.is_empty() and modos.get("face", false):
		# Face: encosta a origem mais perto do mouse na face que está sob ela.
		var perto: Vector3 = fontes[0]
		var md := INF
		for f: Vector3 in fontes:
			if cam.is_position_behind(f):
				continue
			var dd := cam.unproject_position(f).distance_to(mouse)
			if dd < md:
				md = dd
				perto = f
		var r := procurar(cam, cam.unproject_position(perto), alvos, {"face": true}, raio_px)
		if not r.is_empty():
			r["fonte"] = perto
			melhor = r
	return melhor


static func _prioridade(r: Dictionary) -> int:
	return {"vertice": 3, "aresta": 2, "face": 1}.get(r.get("tipo", ""), 0)


## Os 4 cantos da face da caixa que contém o ponto.
static func _face(a: AABB, p: Vector3) -> Array:
	var mn := a.position
	var mx := a.end
	var eps := 0.002
	for k in 3:
		for lado in [mn[k], mx[k]]:
			if absf(p[k] - lado) < eps:
				var u := (k + 1) % 3
				var v := (k + 2) % 3
				var r: Array = []
				for uv in [[mn[u], mn[v]], [mx[u], mn[v]], [mx[u], mx[v]], [mn[u], mx[v]]]:
					var q := Vector3.ZERO
					q[k] = lado
					q[u] = uv[0]
					q[v] = uv[1]
					r.append(q)
				return r
	return [p, p, p, p]
