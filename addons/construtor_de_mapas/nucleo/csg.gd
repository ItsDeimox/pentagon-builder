@tool
class_name CMCsg
extends RefCounted
## Subtração de caixas de uma malha editável (CSG com árvore BSP, como o csg.js): o Vão (e qualquer bloco
## negativo) fura cunhas, escadas, cilindros, malhas editadas e blocos girados, não só caixas retas.
## Tudo no espaço local do bloco, em metros. A malha de entrada é a do CMMalha ({"v", "f"}, normalizada pelo
## tamanho); a de saída também, mais `origem`: de que face da malha de entrada veio cada face de saída
## (-1 = tampa nova, no corte), para os materiais por face acompanharem.

const EPS := 0.00001
## Tetos para o editor nunca travar: quantas classificações de polígono uma subtração pode gastar e até que
## profundidade a árvore vai. Passou disto, o corte é abandonado (a peça fica inteira).
const TETO := 250000
const FUNDO_MAXIMO := 400

static var _gasto := 0
static var estourou := false   # a última subtração desistiu por causa dos tetos


class Poli:
	extends RefCounted
	var v := PackedVector3Array()
	var plano := Plane()
	var tag := -1

	func _init(p_v: PackedVector3Array, p_tag: int) -> void:
		v = p_v
		tag = p_tag
		var n := Vector3.ZERO
		# Newell: aguenta polígonos com pontos quase colineares.
		for i in v.size():
			var a := v[i]
			var b := v[(i + 1) % v.size()]
			n.x += (a.y - b.y) * (a.z + b.z)
			n.y += (a.z - b.z) * (a.x + b.x)
			n.z += (a.x - b.x) * (a.y + b.y)
		n = n.normalized() if n.length() > 0.0000001 else Vector3.UP
		plano = Plane(n, n.dot(v[0]))

	func inverter() -> void:
		v.reverse()
		plano = Plane(-plano.normal, -plano.d)


class No:
	extends RefCounted
	var plano := Plane()
	var tem_plano := false
	var frente: No = null
	var tras: No = null
	var polis: Array = []

	func inverter() -> void:
		for p: Poli in polis:
			p.inverter()
		if tem_plano:
			plano = Plane(-plano.normal, -plano.d)
		if frente != null:
			frente.inverter()
		if tras != null:
			tras.inverter()
		var t := frente
		frente = tras
		tras = t

	func recortar(lista: Array) -> Array:
		if not tem_plano:
			return lista.duplicate()
		if not CMCsg.gastar(lista.size()):
			return lista.duplicate()
		var f: Array = []
		var b: Array = []
		for p in lista:
			CMCsg.dividir(plano, p, f, b, f, b)
		if frente != null:
			f = frente.recortar(f)
		b = tras.recortar(b) if tras != null else []
		return f + b

	func recortar_por(outro: No) -> void:
		polis = outro.recortar(polis)
		if frente != null:
			frente.recortar_por(outro)
		if tras != null:
			tras.recortar_por(outro)

	func todos() -> Array:
		var r: Array = polis.duplicate()
		if frente != null:
			r += frente.todos()
		if tras != null:
			r += tras.todos()
		return r

	## Sem recursão (a árvore funda estourava a pilha do GDScript). O polígono que dá o plano de um nó novo fica
	## nele: assim cada nó consome pelo menos um, mesmo com erro de arredondamento, e a montagem sempre termina.
	func construir(lista: Array) -> void:
		var pilha: Array = [[self, lista, 0]]
		while not pilha.is_empty():
			var item: Array = pilha.pop_back()
			var no: No = item[0]
			var l: Array = item[1]
			var fundo: int = item[2]
			if l.is_empty():
				continue
			if fundo > CMCsg.FUNDO_MAXIMO:
				CMCsg.estourou = true
			if not CMCsg.gastar(l.size()):
				return
			var inicio := 0
			if not no.tem_plano:
				no.plano = (l[0] as Poli).plano
				no.tem_plano = true
				no.polis.append(l[0])
				inicio = 1
			var f: Array = []
			var b: Array = []
			for i in range(inicio, l.size()):
				CMCsg.dividir(no.plano, l[i], no.polis, no.polis, f, b)
			if not f.is_empty():
				if no.frente == null:
					no.frente = No.new()
				pilha.append([no.frente, f, fundo + 1])
			if not b.is_empty():
				if no.tras == null:
					no.tras = No.new()
				pilha.append([no.tras, b, fundo + 1])


## Desconta do orçamento da subtração em curso; falso quando acabou.
static func gastar(n: int) -> bool:
	_gasto += n
	if _gasto > TETO:
		estourou = true
	return not estourou


static func _zerar() -> void:
	_gasto = 0
	estourou = false


## Parte o polígono `p` pelo plano: coplanares (do mesmo lado e do contrário), da frente e de trás.
static func dividir(plano: Plane, p: Poli, copl_f: Array, copl_t: Array, frente: Array, tras: Array) -> void:
	var tipo_geral := 0
	var tipos: Array[int] = []
	for pt in p.v:
		var d := plano.normal.dot(pt) - plano.d
		var t := 0 if absf(d) <= EPS else (1 if d > 0.0 else 2)
		tipo_geral |= t
		tipos.append(t)
	match tipo_geral:
		0:
			(copl_f if plano.normal.dot(p.plano.normal) > 0.0 else copl_t).append(p)
		1:
			frente.append(p)
		2:
			tras.append(p)
		_:
			var f := PackedVector3Array()
			var b := PackedVector3Array()
			var n := p.v.size()
			for i in n:
				var j := (i + 1) % n
				var ti := tipos[i]
				var tj := tipos[j]
				var vi := p.v[i]
				var vj := p.v[j]
				if ti != 2:
					f.append(vi)
				if ti != 1:
					b.append(vi)
				if (ti | tj) == 3:
					var t := (plano.d - plano.normal.dot(vi)) / plano.normal.dot(vj - vi)
					var corte := vi.lerp(vj, t)
					f.append(corte)
					b.append(corte)
			# Os pedaços ficam no plano do pai: recalcular a normal de uma lasca dá um plano qualquer.
			if f.size() >= 3:
				var pf := Poli.new(f, p.tag)
				pf.plano = p.plano
				frente.append(pf)
			if b.size() >= 3:
				var pb := Poli.new(b, p.tag)
				pb.plano = p.plano
				tras.append(pb)


## A malha é um sólido fechado (cada aresta aparece uma vez em cada sentido)?
static func fechada(m: Dictionary) -> bool:
	var arestas := {}
	for f in m["f"]:
		for i in f.size():
			var a: int = f[i]
			var b: int = f[(i + 1) % f.size()]
			var k := Vector2i(a, b)
			if arestas.has(k):
				return false
			arestas[k] = true
	for k: Vector2i in arestas:
		if not arestas.has(Vector2i(k.y, k.x)):
			return false
	return not arestas.is_empty()


## Volume com sinal (positivo se as normais por Newell apontam para fora).
static func volume(m: Dictionary, tam: Vector3) -> float:
	var pts := CMMalha.pontos(m)
	var vol := 0.0
	for f in m["f"]:
		var p0 := pts[f[0]] * tam
		for k in range(1, f.size() - 1):
			var p1 := pts[f[k]] * tam
			var p2 := pts[f[k + 1]] * tam
			vol += p0.dot(p1.cross(p2)) / 6.0
	return vol


## As seis faces de uma caixa (centro, eixos locais, meia medida), com as normais para fora.
static func _poli_caixa(centro: Vector3, base: Basis, meio: Vector3) -> Array:
	var r: Array = []
	var cantos: Array[Vector3] = []
	for i in 8:
		cantos.append(centro + base * Vector3(meio.x if i & 1 else -meio.x, meio.y if i & 2 else -meio.y, meio.z if i & 4 else -meio.z))
	# índices dos cantos por face, sentido anti-horário visto de fora (regra da mão direita)
	var faces := [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
	for f in faces:
		var pts := PackedVector3Array()
		for i in f:
			pts.append(cantos[i])
		var p := Poli.new(pts, -1)
		if p.plano.normal.dot(pts[0] - centro) < 0.0:
			p.inverter()
		r.append(p)
	return r


## Os polígonos de um cortador: uma caixa {centro, base, meio} ou uma malha fechada {v, f} (espaço local, em
## metros, faces convexas com a normal para fora, como o prisma de CMRecorte.cortador_local).
static func _polis_cortador(c: Dictionary) -> Array:
	if c.has("f"):
		var lista: Array = []
		for f in c["f"]:
			var q := PackedVector3Array()
			for i in f:
				q.append(CMMapa.v3(c["v"][i]))
			if q.size() >= 3:
				lista.append(Poli.new(q, -1))
		return lista
	return _poli_caixa(c["centro"], c["base"], c["meio"])


## Igual a `subtrair`, o nome antigo (só caixas).
static func subtrair_caixas(m: Dictionary, tam: Vector3, cortes: Array) -> Dictionary:
	return subtrair(m, tam, cortes)


static var _rasgos := {}   # formato do rasgo (relativo à sua caixa) -> polígonos


## Atalho da prévia ao vivo para uma parede que é uma caixa lisa: cada cortador recorta só a caixinha em volta dele
## (reaproveitada enquanto o formato não muda: mover uma porta não refaz a conta) e o resto da parede são caixas
## retas. Devolve a malha como `subtrair` ({"v", "f"}); {} quando dois cortadores se cruzam (aí vale `subtrair`).
## Sobram faces internas, escondidas dentro do sólido: serve para ver, a malha que fica é a do `subtrair`.
static func caixa_menos(tam: Vector3, cortes: Array) -> Dictionary:
	var cheio := AABB(-tam * 0.5, tam)
	var regioes: Array = []
	var usados: Array = []
	for c in cortes:
		var r := _caixa_cortador(c).intersection(cheio)
		if r.size.x < 0.001 or r.size.y < 0.001 or r.size.z < 0.001:
			continue
		for o: AABB in regioes:
			if r.grow(-0.0005).intersects(o):
				return {}
		regioes.append(r)
		usados.append(c)
	if regioes.is_empty():
		return {}
	var polis: Array = []
	for p: AABB in CMFormas.caixas_furadas(cheio, regioes):
		polis.append_array(_poli_caixa(p.get_center(), Basis.IDENTITY, p.size * 0.5))
	for i in regioes.size():
		var reg: AABB = regioes[i]
		var meio := reg.get_center()
		var rel := _cortador_movido(usados[i], -meio)
		var chave := str(reg.size.snappedf(0.001)) + _assinatura(rel)
		if not _rasgos.has(chave):
			_zerar()
			if _rasgos.size() > 64:
				_rasgos.clear()
			var a := No.new()
			a.construir(_poli_caixa(Vector3.ZERO, Basis.IDENTITY, reg.size * 0.5))
			_menos(a, rel)
			if estourou:
				return {}
			_rasgos[chave] = a.todos().map(func(q: Poli): return q.v.duplicate())
		for q: PackedVector3Array in _rasgos[chave]:
			var v := q.duplicate()
			for k in v.size():
				v[k] += meio
			polis.append(Poli.new(v, -1))
	return _indexar(polis, tam, volume(CMMalha.de_forma("caixa", 0, tam), tam) < 0.0)


static func _caixa_cortador(c: Dictionary) -> AABB:
	if c.has("f"):
		var r := AABB(CMMapa.v3(c["v"][0]), Vector3.ZERO)
		for p in c["v"]:
			r = r.expand(CMMapa.v3(p))
		return r
	var base: Basis = c["base"]
	var meio: Vector3 = c["meio"]
	var e := base.x.abs() * meio.x + base.y.abs() * meio.y + base.z.abs() * meio.z
	return AABB((c["centro"] as Vector3) - e, e * 2.0)


static func _cortador_movido(c: Dictionary, d: Vector3) -> Dictionary:
	if c.has("f"):
		return {"f": c["f"], "v": (c["v"] as Array).map(func(p): return CMMapa.arr(CMMapa.v3(p) + d))}
	return {"centro": (c["centro"] as Vector3) + d, "base": c["base"], "meio": c["meio"]}


static func _assinatura(c: Dictionary) -> String:
	if c.has("f"):
		return str((c["v"] as Array).map(func(p): return Vector3i((CMMapa.v3(p) * 1000.0).round())))
	return str([Vector3i(((c["centro"] as Vector3) * 1000.0).round()), c["base"], c["meio"]])


## a - cortador (csg.js), em `a`.
static func _menos(a: No, c: Dictionary) -> void:
	var b := No.new()
	b.construir(_polis_cortador(c))
	a.inverter()
	a.recortar_por(b)
	b.recortar_por(a)
	b.inverter()
	b.recortar_por(a)
	b.inverter()
	a.construir(b.todos())
	a.inverter()


## `m` menos os `cortes`, uma mistura de caixas ([{centro, base, meio}]) e malhas fechadas ([{v, f}]), no espaço
## local, em metros. Devolve a malha nova (com `origem`) ou {} se a malha não é fechada, não mudou ou o resultado
## ficou vazio. A saída tem junções em T (`fechada` dá false nela): faça todos os cortes de uma peça numa chamada só.
static func subtrair(m: Dictionary, tam: Vector3, cortes: Array) -> Dictionary:
	if cortes.is_empty() or not CMMalha.valida(m) or not fechada(m):
		return {}
	var em_metros := CMMalha.pontos(m)
	for i in em_metros.size():
		em_metros[i] = em_metros[i] * tam
	var invertida := volume(m, tam) < 0.0
	var polis: Array = []
	for fi in m["f"].size():
		var f: Array = CMMalha.leque(em_metros, m["f"][fi])
		for k in range(1, f.size() - 1):
			var tri := PackedVector3Array([em_metros[f[0]], em_metros[f[k]], em_metros[f[k + 1]]])
			if invertida:
				tri.reverse()
			var p := Poli.new(tri, fi)
			if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() > 0.0000001:
				polis.append(p)
	_zerar()
	var a := No.new()
	a.construir(polis)
	for c in cortes:
		_menos(a, c)
		if estourou:
			return {}
	return _indexar(a.todos(), tam, invertida)


## Os polígonos como malha editável (vértices juntados, normalizados pelo tamanho) com a `origem` de cada face.
static func _indexar(saida: Array, tam: Vector3, invertida: bool) -> Dictionary:
	if saida.is_empty():
		return {}
	var vertices: Array = []
	var chave := {}
	var faces: Array = []
	var origem: Array = []
	for p: Poli in saida:
		var idx: Array = []
		for pt in p.v:
			var k := Vector3i((pt * 10000.0).round())
			if not chave.has(k):
				chave[k] = vertices.size()
				var q := pt / tam
				vertices.append([q.x, q.y, q.z])
			var i: int = chave[k]
			if idx.is_empty() or idx[idx.size() - 1] != i:
				idx.append(i)
		if idx.size() > 1 and idx[0] == idx[idx.size() - 1]:
			idx.pop_back()
		if idx.size() < 3:
			continue
		if invertida:
			idx.reverse()
		faces.append(idx)
		origem.append(p.tag)
	if faces.is_empty():
		return {}
	return {"v": vertices, "f": faces, "origem": origem}
