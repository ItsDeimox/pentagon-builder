@tool
class_name CMDeslizar
extends RefCounted
## Edge Slide e Vertex Slide do Blender (G G no modo edição): o elemento escolhido desliza ao longo das arestas
## vizinhas, sem sair da superfície. A topologia não muda, só as posições.
##
## Aresta (ou face, pela borda da seleção, ou dois vértices ligados): cada vértice do laço ou caminho anda pela
## aresta lateral de um dos dois lados. `t` vai de -1 a 1: positivo para um lado, negativo para o outro (`flip`
## troca os lados). Sem `even`, cada vértice anda `|t|` da própria aresta lateral (chega no vizinho em 1); com
## `even`, todos andam a mesma distância (`|t|` vezes a menor aresta lateral) e o laço fica paralelo. `clamp`
## (padrão ligado) segura em |t| <= 1; desligado, passa do vizinho pela mesma reta (até T_MAX).
## Vértice (nenhum par de vértices ligados escolhido): cada vértice anda pela aresta do vizinho de índice 0 (ou 1
## com `flip`) para t > 0, e pelo seguinte para t < 0.

const T_MAX := 8.0


static func _erro(msg: String) -> Dictionary:
	return {"erro": msg}


static func _chave(a: int, b: int) -> int:
	return (a << 24) | b


static func _depois(f: Array, v: int) -> int:
	var i := f.find(v)
	return -1 if i < 0 else int(f[(i + 1) % f.size()])


static func _antes(f: Array, v: int) -> int:
	var i := f.find(v)
	return -1 if i < 0 else int(f[(i - 1 + f.size()) % f.size()])


## Arestas que a seleção escolhe: as dadas; senão a borda das faces; senão as que ligam dois vértices escolhidos.
static func _arestas_da_selecao(fs: Array, viz: Dictionary, vertices: Array, arestas: Array, faces: Array) -> Array:
	var r: Array = []
	var vistos := {}
	if not arestas.is_empty():
		for e in arestas:
			var a := mini(int(e[0]), int(e[1]))
			var b := maxi(int(e[0]), int(e[1]))
			if not vistos.has(_chave(a, b)):
				vistos[_chave(a, b)] = true
				r.append([a, b])
		return r
	if not faces.is_empty():
		var conta := {}
		for fi in faces:
			var f: Array = fs[int(fi)]
			for k in f.size():
				var a := mini(int(f[k]), int(f[(k + 1) % f.size()]))
				var b := maxi(int(f[k]), int(f[(k + 1) % f.size()]))
				conta[_chave(a, b)] = int(conta.get(_chave(a, b), 0)) + 1
		for ch in conta:
			if conta[ch] == 1:
				r.append([ch >> 24, ch & 0xFFFFFF])
		return r
	var sel := {}
	for v in vertices:
		sel[int(v)] = true
	for v in sel:
		for u in viz.get(v, {}):
			if v < u and sel.has(u):
				r.append([v, u])
	return r


static func calcular(m: Dictionary, tam: Vector3, vertices: Array, arestas: Array, faces: Array, opc: Dictionary = {}) -> Dictionary:
	var t := clampf(float(opc.get("t", 0.0)), -T_MAX, T_MAX)
	var flip := bool(opc.get("flip", false))
	var even := bool(opc.get("even", false))
	var segurar := bool(opc.get("clamp", true))
	var fs: Array = m["f"]
	var pts := PackedVector3Array()
	for v in m["v"]:
		pts.append(Vector3(float(v[0]), float(v[1]), float(v[2])) * tam)
	var dirf := {}
	var viz := {}
	for fi in fs.size():
		var f: Array = fs[fi]
		for k in f.size():
			var a := int(f[k])
			var b := int(f[(k + 1) % f.size()])
			dirf[_chave(a, b)] = fi
			if not viz.has(a):
				viz[a] = {}
			if not viz.has(b):
				viz[b] = {}
			viz[a][b] = true
			viz[b][a] = true
	var sel := _arestas_da_selecao(fs, viz, vertices, arestas, faces)
	if sel.is_empty() and not faces.is_empty():
		return _erro("A seleção de faces não tem borda para deslizar")
	var alvo := {}      # vértice -> vizinho para onde anda quando o lado é o positivo
	var oposto := {}    # vértice -> vizinho do lado negativo
	var modo := "aresta"
	if sel.is_empty():
		modo = "vertice"
		if vertices.is_empty():
			return _erro("Escolha vértices, arestas ou faces para deslizar")
		for v in vertices:
			var lista: Array = viz.get(int(v), {}).keys()
			lista.sort()
			if lista.is_empty():
				continue
			var a := (1 if flip else 0) % lista.size()
			alvo[int(v)] = int(lista[a])
			if lista.size() > 1:
				oposto[int(v)] = int(lista[(a + 1) % lista.size()])
	else:
		var grafo := {}
		for e in sel:
			for par in [[e[0], e[1]], [e[1], e[0]]]:
				if not grafo.has(par[0]):
					grafo[par[0]] = []
				grafo[par[0]].append(par[1])
		for v in grafo:
			if grafo[v].size() > 2:
				return _erro("Escolha um laço ou um caminho sem ramificações")
		var visto := {}
		var inicios: Array = []
		for v in grafo:
			if grafo[v].size() == 1:
				inicios.append(v)
		inicios.sort()
		var outros: Array = grafo.keys()
		outros.sort()
		inicios.append_array(outros)
		for ini in inicios:
			if visto.has(ini):
				continue
			var seq: Array = [ini]
			visto[ini] = true
			var atual: int = ini
			while true:
				var prox := -1
				for u in grafo[atual]:
					if not visto.has(u):
						prox = u
						break
				if prox < 0:
					break
				seq.append(prox)
				visto[prox] = true
				atual = prox
			var fechado: bool = seq.size() > 2 and grafo[seq[-1]].has(seq[0])
			for i in seq.size():
				var v: int = seq[i]
				var ant := -1
				var dep := -1
				if i > 0:
					ant = seq[i - 1]
				elif fechado:
					ant = seq[-1]
				if i < seq.size() - 1:
					dep = seq[i + 1]
				elif fechado:
					dep = seq[0]
				var esq := -1
				var dir := -1
				if ant >= 0:
					var fe: int = dirf.get(_chave(ant, v), -1)
					if fe >= 0:
						esq = _depois(fs[fe], v)
					var fd: int = dirf.get(_chave(v, ant), -1)
					if fd >= 0:
						dir = _antes(fs[fd], v)
				elif dep >= 0:
					var fe2: int = dirf.get(_chave(v, dep), -1)
					if fe2 >= 0:
						esq = _antes(fs[fe2], v)
					var fd2: int = dirf.get(_chave(dep, v), -1)
					if fd2 >= 0:
						dir = _depois(fs[fd2], v)
				if esq >= 0 and (esq == ant or esq == dep):
					esq = -1
				if dir >= 0 and (dir == ant or dir == dep):
					dir = -1
				alvo[v] = dir if flip else esq
				oposto[v] = esq if flip else dir
		if alvo.is_empty():
			return _erro("Não achei para onde deslizar")
	# Menor aresta de cada lado: a distância do modo even.
	var ref_pos := INF
	var ref_neg := INF
	for v in alvo:
		if int(alvo[v]) >= 0:
			var l: float = pts[int(alvo[v])].distance_to(pts[int(v)])
			if l > 0.0001:
				ref_pos = minf(ref_pos, l)
	for v in oposto:
		if int(oposto[v]) >= 0:
			var l2: float = pts[int(oposto[v])].distance_to(pts[int(v)])
			if l2 > 0.0001:
				ref_neg = minf(ref_neg, l2)
	var novos := pts.duplicate()
	var movidos: Array = []
	var soma := Vector3.ZERO
	var n_soma := 0
	var positivo := t >= 0.0
	var f_t := absf(t)
	for v in alvo:
		var u := int(alvo[v]) if positivo else int(oposto.get(v, -1))
		var u_pos := int(alvo[v])
		if u_pos >= 0:
			soma += pts[u_pos] - pts[int(v)]
			n_soma += 1
		if u < 0 or is_zero_approx(f_t):
			continue
		var s: Vector3 = pts[u] - pts[int(v)]
		var comp := s.length()
		if comp < 0.0001:
			continue
		var passo: float
		if even:
			var ref := ref_pos if positivo else ref_neg
			passo = f_t * (ref if ref < INF else comp)
			if segurar:
				passo = minf(passo, comp)
		else:
			passo = (minf(f_t, 1.0) if segurar else f_t) * comp
		novos[int(v)] = pts[int(v)] + s / comp * passo
		movidos.append(int(v))
	var vs: Array = []
	for i in m["v"].size():
		if movidos.has(i):
			var p: Vector3 = novos[i]
			vs.append([p.x / (tam.x if absf(tam.x) > 0.00001 else 1.0), p.y / (tam.y if absf(tam.y) > 0.00001 else 1.0), p.z / (tam.z if absf(tam.z) > 0.00001 else 1.0)])
		else:
			vs.append((m["v"][i] as Array).duplicate())
	return {"v": vs, "f": (m["f"] as Array).duplicate(true), "vertices": movidos, "modo": modo, "dir": soma / maxf(n_soma, 1)}
