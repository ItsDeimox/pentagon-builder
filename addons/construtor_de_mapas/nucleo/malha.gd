@tool
class_name CMMalha
extends RefCounted
## Malha editável de um bloco: {"v": [[x,y,z], …], "f": [[i, j, k, …], …]}.
## Os vértices são normalizados (-0,5 a 0,5 em cada eixo do bloco, sem o giro), então mover,
## redimensionar ou girar o bloco leva a malha junto. As faces são polígonos (quadrados ou
## outros), no sentido anti-horário visto de fora. Todas as operações devolvem uma malha nova
## ({"erro": "mensagem"} quando não dá): o bloco só muda se a operação der certo.

const MAX_VERTICES := 4000


# --- criação -------------------------------------------------------------------

## Malha de uma forma do gray box (tamanho 1, centrada), com a mesma aparência da forma.
static func de_forma(forma: String, n_degraus: int = 0, tam: Vector3 = Vector3(2, 2, 2)) -> Dictionary:
	match forma:
		"cunha":
			return _cunha()
		"escada":
			return _escada(n_degraus if n_degraus > 0 else maxi(1, int(round(tam.y / CMFormas.ALTURA_DEGRAU))))
		"cilindro":
			return _cilindro(CMFormas.LADOS_CILINDRO)
		"esfera":
			return esfera()
		"plano":
			return plano(CMFormas.eixo_fino(tam))
		_:
			return _caixa()


# --- plano (uma face só) -------------------------------------------------------

## Uma face quadrada no meio do bloco, perpendicular ao eixo `k`, virada para o lado positivo dele.
static func plano(k: int = 1) -> Dictionary:
	var m := _nova()
	var a := 2 if k == 0 else 0
	var b := 2 if k == 1 else 1
	for q in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var v := Vector3.ZERO
		v[a] = q.x
		v[b] = q.y
		_p(m, v.x, v.y, v.z)
	var fora := Vector3.ZERO
	fora[k] = 1.0
	_face(m, [0, 1, 2, 3], fora)
	return m


## A malha tem borda (aresta de uma face só)?
static func aberta(m: Dictionary) -> bool:
	var usos := {}
	for f in m["f"]:
		for i in f.size():
			var a := int(f[i])
			var b := int(f[(i + 1) % f.size()])
			var chave := Vector2i(mini(a, b), maxi(a, b))
			usos[chave] = int(usos.get(chave, 0)) + 1
	return usos.values().has(1)


## Para desenhar uma folha dos dois lados: cada face ganha a de trás (vértices próprios), na posição `i + nº de faces`.
## Malha fechada volta como veio.
static func dois_lados(m: Dictionary) -> Dictionary:
	if not aberta(m):
		return m
	var v: Array = m["v"].duplicate()
	var f: Array = m["f"].duplicate()
	var n := v.size()
	v.append_array(m["v"].duplicate(true))
	for face in m["f"]:
		var r: Array = face.map(func(q): return int(q) + n)
		r.reverse()
		f.append(r)
	return {"v": v, "f": f}


## O eixo em que a malha é chata (todos os vértices na mesma altura dele), ou -1.
static func eixo_chato(m: Dictionary) -> int:
	for k in [1, 0, 2]:
		var c := float(m["v"][0][k])
		if m["v"].all(func(v): return absf(float(v[k]) - c) < 0.0005):
			return k
	return -1


## A folha chata (eixo `k`) com meia unidade para cada lado: um sólido fechado, que o Vão consegue cortar. As primeiras
## faces são as da folha, na mesma ordem.
static func laje(m: Dictionary, k: int) -> Dictionary:
	var r := _nova()
	var n: int = m["v"].size()
	for lado in [0.5, -0.5]:
		for v in m["v"]:
			var p := Vector3(v[0], v[1], v[2])
			p[k] += lado
			_p(r, p.x, p.y, p.z)
	var cima: Array = []
	var fora := Vector3.ZERO
	fora[k] = 1.0
	for face in m["f"]:
		var f: Array = face.map(func(q): return int(q))
		if _normal(_pontos(r), f).dot(fora) < 0.0:
			f.reverse()
		cima.append(f)
		r["f"].append(f)
	var arestas := {}
	for f in cima:
		var baixo: Array = f.map(func(q): return q + n)
		baixo.reverse()
		r["f"].append(baixo)
		for i in f.size():
			arestas[Vector2i(f[i], f[(i + 1) % f.size()])] = true
	for a: Vector2i in arestas:
		if not arestas.has(Vector2i(a.y, a.x)):   # borda da folha
			r["f"].append([a.y, a.x, a.x + n, a.y + n])
	return r


## De volta à folha depois do corte: só as faces do lado de cima da laje, na altura `c`. {"v", "f", "origem"}.
static func folha(m: Dictionary, k: int, c: float, origem: Array) -> Dictionary:
	var r := _nova()
	var novo := {}
	var orig: Array = []
	for i in m["f"].size():
		var face: Array = m["f"][i]
		if not face.all(func(q): return absf(float(m["v"][int(q)][k]) - c - 0.5) < 0.001):
			continue
		var f: Array = []
		for q in face:
			if not novo.has(int(q)):
				var v: Array = m["v"][int(q)]
				var p := Vector3(v[0], v[1], v[2])
				p[k] = c
				novo[int(q)] = _p(r, p.x, p.y, p.z)
			f.append(novo[int(q)])
		r["f"].append(f)
		orig.append(origem[i])
	return {"v": r["v"], "f": r["f"], "origem": orig}


## Esfera UV de poucos polígonos (diâmetro 1, centrada): `segmentos` em volta do eixo Y e `aneis` de polo a polo
## (os dois polos viram leques de triângulos, o resto são quadrados). `meia` faz só a metade de cima (domo),
## com a base reta tampada.
static func esfera(segmentos: int = 12, aneis: int = 8, meia: bool = false) -> Dictionary:
	var seg := clampi(segmentos, 3, 64)
	var an := clampi(aneis, 2, 64)
	var m := _nova()
	# Latitude: 0 = polo de cima, an = polo de baixo; no domo só até o equador.
	var ate := an / 2 if meia else an
	ate = maxi(ate, 1)
	var cima := _p(m, 0.0, 0.5, 0.0)
	var linhas: Array = []   # anel de latitude i (1..) → índices dos vértices
	for i in range(1, ate + (1 if meia else 0)):
		var lat := PI * float(i) / float(an)
		var anel: Array = []
		for j in seg:
			var lon := TAU * float(j) / float(seg)
			anel.append(_p(m, sin(lat) * cos(lon) * 0.5, cos(lat) * 0.5, sin(lat) * sin(lon) * 0.5))
		linhas.append(anel)
	var baixo := -1
	if not meia:
		baixo = _p(m, 0.0, -0.5, 0.0)
	for j in seg:
		var k := (j + 1) % seg
		var a: Array = linhas[0]
		_face(m, [cima, a[k], a[j]], _centro_dir(m, [cima, a[k], a[j]]))
		for i in range(0, linhas.size() - 1):
			var u: Array = linhas[i]
			var d: Array = linhas[i + 1]
			var q := [u[j], u[k], d[k], d[j]]
			_face(m, q, _centro_dir(m, q))
		if not meia:
			var ult: Array = linhas[linhas.size() - 1]
			_face(m, [baixo, ult[j], ult[k]], _centro_dir(m, [baixo, ult[j], ult[k]]))
	if meia:
		var base: Array = linhas[linhas.size() - 1].duplicate()
		_face(m, base, Vector3.DOWN)
	return m


## A direção do centro da malha ao meio dos vértices de `idx` (para a face apontar para fora da esfera).
static func _centro_dir(m: Dictionary, idx: Array) -> Vector3:
	var c := Vector3.ZERO
	for i in idx:
		var v: Array = m["v"][i]
		c += Vector3(v[0], v[1], v[2])
	return c / idx.size()


static func _nova() -> Dictionary:
	return {"v": [], "f": []}


static func _p(m: Dictionary, x: float, y: float, z: float) -> int:
	m["v"].append([x, y, z])
	return m["v"].size() - 1


## Adiciona a face com o sentido certo: a normal (Newell) fica do lado de `fora`.
static func _face(m: Dictionary, idx: Array, fora: Vector3) -> void:
	var pts := _pontos(m)
	if _normal(pts, idx).dot(fora) < 0.0:
		idx = idx.duplicate()
		idx.reverse()
	m["f"].append(idx)


static func _caixa() -> Dictionary:
	var m := _nova()
	for i in 8:
		_p(m, 0.5 if i & 1 else -0.5, 0.5 if i & 2 else -0.5, 0.5 if i & 4 else -0.5)
	_face(m, [0, 1, 3, 2], Vector3.BACK * -1)
	_face(m, [4, 5, 7, 6], Vector3.BACK)
	_face(m, [0, 1, 5, 4], Vector3.DOWN)
	_face(m, [2, 3, 7, 6], Vector3.UP)
	_face(m, [0, 2, 6, 4], Vector3.LEFT)
	_face(m, [1, 3, 7, 5], Vector3.RIGHT)
	return m


## Baixa em -Z, alta em +Z (como CMFormas).
static func _cunha() -> Dictionary:
	var m := _nova()
	var a := _p(m, -0.5, -0.5, -0.5)
	var b := _p(m, 0.5, -0.5, -0.5)
	var c := _p(m, 0.5, -0.5, 0.5)
	var d := _p(m, -0.5, -0.5, 0.5)
	var e := _p(m, 0.5, 0.5, 0.5)
	var f := _p(m, -0.5, 0.5, 0.5)
	_face(m, [a, b, c, d], Vector3.DOWN)
	_face(m, [d, c, e, f], Vector3.BACK)
	_face(m, [a, b, e, f], Vector3(0, 1, -1))
	_face(m, [a, d, f], Vector3.LEFT)
	_face(m, [b, c, e], Vector3.RIGHT)
	return m


static func _escada(n: int) -> Dictionary:
	n = clampi(n, 1, 64)
	var m := _nova()
	# Perfil no plano (z, y), no sentido anti-horário, depois extrudado em X.
	var perfil: Array = [Vector2(-0.5, -0.5), Vector2(0.5, -0.5)]
	var sd := 1.0 / n
	for i in range(n - 1, -1, -1):
		var y := -0.5 + (i + 1) * sd
		perfil.append(Vector2(-0.5 + (i + 1) * sd, y))
		perfil.append(Vector2(-0.5 + i * sd, y))
	var esq: Array = []
	var dir: Array = []
	for q in perfil:
		esq.append(_p(m, -0.5, q.y, q.x))
		dir.append(_p(m, 0.5, q.y, q.x))
	_face(m, esq, Vector3.LEFT)
	_face(m, dir, Vector3.RIGHT)
	var k := perfil.size()
	for i in k:
		var j := (i + 1) % k
		var du: float = perfil[j].x - perfil[i].x
		var dv: float = perfil[j].y - perfil[i].y
		_face(m, [esq[i], dir[i], dir[j], esq[j]], Vector3(0, -du, dv))
	return _soldar(m)


static func _cilindro(n: int) -> Dictionary:
	var m := _nova()
	for i in n:
		var a := TAU * i / n
		_p(m, cos(a) * 0.5, -0.5, sin(a) * 0.5)
	for i in n:
		var a := TAU * i / n
		_p(m, cos(a) * 0.5, 0.5, sin(a) * 0.5)
	for i in n:
		var j := (i + 1) % n
		var am := TAU * (i + 0.5) / n
		_face(m, [i, j, n + j, n + i], Vector3(cos(am), 0, sin(am)))
	var baixo: Array = []
	var cima: Array = []
	for i in n:
		baixo.append(i)
		cima.append(n + i)
	_face(m, baixo, Vector3.DOWN)
	_face(m, cima, Vector3.UP)
	return m


## Junta vértices na mesma posição (a escada gera cantos repetidos no perfil).
static func _soldar(m: Dictionary) -> Dictionary:
	var novo := _nova()
	var mapa := {}
	var onde := {}
	for i in m["v"].size():
		var v: Array = m["v"][i]
		var k := "%.4f,%.4f,%.4f" % [v[0], v[1], v[2]]
		if not onde.has(k):
			onde[k] = novo["v"].size()
			novo["v"].append(v)
		mapa[i] = onde[k]
	for f in m["f"]:
		var g: Array = []
		for i in f:
			var j: int = mapa[i]
			if g.is_empty() or g[-1] != j:
				g.append(j)
		if g.size() > 1 and g[0] == g[-1]:
			g.pop_back()
		if g.size() >= 3:
			novo["f"].append(g)
	return novo


# --- leitura -------------------------------------------------------------------

static func pontos(m: Dictionary) -> PackedVector3Array:
	return _pontos(m)


static func _pontos(m: Dictionary) -> PackedVector3Array:
	var r := PackedVector3Array()
	for v in m["v"]:
		r.append(Vector3(float(v[0]), float(v[1]), float(v[2])))
	return r


static func _normal(pts: PackedVector3Array, idx: Array) -> Vector3:
	var n := Vector3.ZERO
	for k in idx.size():
		var a := pts[idx[k]]
		var b := pts[idx[(k + 1) % idx.size()]]
		n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	return n.normalized()


static func normal_da_face(m: Dictionary, f: int) -> Vector3:
	return _normal(_pontos(m), m["f"][f])


static func centro_da_face(m: Dictionary, f: int) -> Vector3:
	var pts := _pontos(m)
	var c := Vector3.ZERO
	for i in m["f"][f]:
		c += pts[i]
	return c / maxf(m["f"][f].size(), 1)


static func _faces_por_aresta(m: Dictionary) -> Dictionary:
	var por_aresta := {}
	for fi in m["f"].size():
		var f: Array = m["f"][fi]
		for k in f.size():
			var chave := _chave(f[k], f[(k + 1) % f.size()])
			if not por_aresta.has(chave):
				por_aresta[chave] = []
			por_aresta[chave].append(fi)
	return por_aresta


## Anel (Ctrl+Alt+clique): as arestas paralelas à (a, b) atravessando só faces quadradas, e as
## faces atravessadas. Devolve {"arestas": [[a, b]…], "faces": [índices], "vertices": […]}.
static func anel(m: Dictionary, a: int, b: int) -> Dictionary:
	var por_aresta := _faces_por_aresta(m)
	if not por_aresta.has(_chave(a, b)):
		return {"arestas": [], "faces": [], "vertices": []}
	var faces: Array = m["f"]
	var achadas := {_chave(a, b): [mini(a, b), maxi(a, b)]}
	var faces_achadas := {}
	var fila: Array = [[mini(a, b), maxi(a, b)]]
	while not fila.is_empty():
		var e: Array = fila.pop_back()
		for fi in por_aresta[_chave(e[0], e[1])]:
			var f: Array = faces[fi]
			if f.size() != 4 or faces_achadas.has(fi):
				continue
			faces_achadas[fi] = true
			var k := -1
			for q in 4:
				if _chave(f[q], f[(q + 1) % 4]) == _chave(e[0], e[1]):
					k = q
			var ch := _chave(f[(k + 2) % 4], f[(k + 3) % 4])
			if not achadas.has(ch):
				achadas[ch] = [mini(f[(k + 2) % 4], f[(k + 3) % 4]), maxi(f[(k + 2) % 4], f[(k + 3) % 4])]
				fila.append(achadas[ch])
	var vs := {}
	for e in achadas.values():
		vs[e[0]] = true
		vs[e[1]] = true
	return {"arestas": achadas.values(), "faces": faces_achadas.keys(), "vertices": vs.keys()}


## Laço de arestas (Alt+clique): segue a aresta (a, b) pelos vértices de 4 arestas, sempre pela
## aresta que não divide face com a de chegada, até fechar ou bater num vértice de outra valência.
static func laco(m: Dictionary, a: int, b: int) -> Dictionary:
	var por_aresta := _faces_por_aresta(m)
	if not por_aresta.has(_chave(a, b)):
		return {"arestas": [], "vertices": []}
	var viz := {}
	for e in arestas(m):
		if not viz.has(e[0]):
			viz[e[0]] = []
		if not viz.has(e[1]):
			viz[e[1]] = []
		viz[e[0]].append(e[1])
		viz[e[1]].append(e[0])
	var res: Array = [[mini(a, b), maxi(a, b)]]
	var vistos := {_chave(a, b): true}
	for sentido in 2:
		var prev := a if sentido == 0 else b
		var cur := b if sentido == 0 else a
		while true:
			var vz: Array = viz.get(cur, [])
			if vz.size() != 4:
				break
			var prox := -1
			for w in vz:
				if w == prev or not por_aresta.has(_chave(cur, w)):
					continue
				var comum := false
				for fi in por_aresta[_chave(prev, cur)]:
					if por_aresta[_chave(cur, w)].has(fi):
						comum = true
				if not comum:
					prox = w
					break
			if prox < 0 or vistos.has(_chave(cur, prox)):
				break
			vistos[_chave(cur, prox)] = true
			res.append([mini(cur, prox), maxi(cur, prox)])
			prev = cur
			cur = prox
	var vs := {}
	for e in res:
		vs[e[0]] = true
		vs[e[1]] = true
	return {"arestas": res, "vertices": vs.keys()}


## Arestas únicas [a, b] com a < b.
static func arestas(m: Dictionary) -> Array:
	var vistas := {}
	var r: Array = []
	for f in m["f"]:
		for k in f.size():
			var a: int = f[k]
			var b: int = f[(k + 1) % f.size()]
			var chave := _chave(a, b)
			if not vistas.has(chave):
				vistas[chave] = true
				r.append([mini(a, b), maxi(a, b)])
	return r


## As arestas como pares planos [a0, b0, a1, b1, ...] (a < b), sem repetir. Mais leve que `arestas` para o desenho.
static func arestas_planas(m: Dictionary) -> PackedInt32Array:
	var vistas := {}
	var r := PackedInt32Array()
	for f in m["f"]:
		var nf: int = f.size()
		var a: int = f[nf - 1]
		for k in nf:
			var b: int = f[k]
			var chave: int = (mini(a, b) << 24) | maxi(a, b)
			if not vistas.has(chave):
				vistas[chave] = true
				r.append(mini(a, b))
				r.append(maxi(a, b))
			a = b
	return r


static func valida(m: Dictionary) -> bool:
	if not (m is Dictionary) or not m.has("v") or not m.has("f"):
		return false
	var n: int = m["v"].size()
	if n < 3 or n > MAX_VERTICES:
		return false
	for f in m["f"]:
		if f.size() < 3:
			return false
		for i in f:
			if int(i) < 0 or int(i) >= n:
				return false
	return true


## Caixa que contém a malha, normalizada.
static func limites(m: Dictionary) -> AABB:
	var pts := _pontos(m)
	var r := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


# --- malha de triângulos para desenhar ------------------------------------------

## ArrayMesh com sombreamento chapado; `tam` é o tamanho do bloco (antes do giro).
static func malha_3d(m: Dictionary, tam: Vector3, suave: Dictionary = {}) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_superficie(mesh, m, tam, range(m["f"].size()), suave)
	return mesh


## O sombreado suave (Shade Smooth com Auto Smooth) de um bloco: {"angulo": graus (30 por padrão), "faces": {"índice": true}}.
## Sem "faces" vale para todas; com, só as faces listadas são suaves e as outras seguem chapadas. Vazio = tudo chapado.
## Um canto só mistura a normal das faces vizinhas suaves que formam com a dele um ângulo de até `angulo`.
const ANGULO_SUAVE := 30.0
## A esfera nasce suave com este ângulo (a base reta do domo, a 90° do resto, continua com a quina).
const ANGULO_SUAVE_ESFERA := 60.0


## Normais de canto para as faces `indices`: {"fn": normais das faces, "viz": vértice → faces, "lim": cosseno, "suaves": ...}.
static func _info_suave(pts: PackedVector3Array, faces: Array, suave: Dictionary) -> Dictionary:
	if suave.is_empty():
		return {}
	var fn: Array = []
	var bruta: Array = []
	var viz := {}
	for fi in faces.size():
		var f: Array = faces[fi]
		var nb := Vector3.ZERO
		for k in f.size():
			var a := pts[f[k]]
			var b := pts[f[(k + 1) % f.size()]]
			nb += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
		bruta.append(nb)
		fn.append(nb.normalized())
		for vi in f:
			if not viz.has(vi):
				viz[vi] = []
			viz[vi].append(fi)
	var sf = suave.get("faces")
	return {"fn": fn, "bruta": bruta, "viz": viz, "lim": cos(deg_to_rad(float(suave.get("angulo", ANGULO_SUAVE)))) - 0.0001,
		"faces": sf if typeof(sf) == TYPE_DICTIONARY else null}


## A normal do canto `vi` da face `fi` (a da face se ela é chapada ou não há vizinha suave dentro do ângulo).
static func _normal_canto(info: Dictionary, vi: int, fi: int) -> Vector3:
	var fn: Array = info["fn"]
	var sf = info["faces"]
	if sf != null and not (sf as Dictionary).has(str(fi)):
		return fn[fi]
	var soma := Vector3.ZERO
	var lim: float = info["lim"]
	for g in info["viz"][vi]:
		if sf != null and not (sf as Dictionary).has(str(g)):
			continue
		if (fn[g] as Vector3).dot(fn[fi]) >= lim:
			soma += (info["bruta"][g] as Vector3)
	return soma.normalized() if soma.length() > 0.000001 else fn[fi]


## A face na ordem em que o leque (0, k, k+1) a divide bem. Num quadrilátero torto, a diagonal passa pelo vértice que
## mais sai do plano dos outros três (a quina levantada ou afundada fica com as duas metades iguais, e um 2×2 com o
## meio puxado vira pirâmide); num plano côncavo, pela reentrância. Plano e convexo: a ordem de sempre. `pts` em metros.
static func leque(pts, f: Array) -> Array:
	if f.size() != 4:
		return f
	var a: Vector3 = pts[f[0]]
	var b: Vector3 = pts[f[1]]
	var c: Vector3 = pts[f[2]]
	var d: Vector3 = pts[f[3]]
	# O dobro da área do triângulo oposto a cada vértice: a altura do vértice é `volume` sobre ela.
	var op0 := (c - b).cross(d - b).length()
	var op1 := (d - c).cross(a - c).length()
	var op2 := (a - d).cross(b - d).length()
	var op3 := (b - a).cross(c - a).length()
	var volume := absf((b - a).dot((c - a).cross(d - a)))
	var em_13 := false
	if volume > 0.001 * minf(minf(op0, op1), minf(op2, op3)):   # mais de 1 mm fora do plano
		em_13 = minf(op1, op3) < minf(op0, op2) * 0.999   # empate (sela): fica a de sempre
	else:
		var n := (c - a).cross(d - b)
		em_13 = (b - a).cross(c - b).dot(n) < 0.0 or (d - c).cross(a - d).dot(n) < 0.0
	return [f[1], f[2], f[3], f[0]] if em_13 else f


## Acrescenta ao `mesh` uma superfície com as faces `indices` (triângulos soltos, normal chapada da face).
## Montado com arrays de uma vez: a edição redesenha a malha inteira a cada movimento do mouse.
static func _superficie(mesh: ArrayMesh, m: Dictionary, tam: Vector3, indices: Array, suave: Dictionary = {}) -> void:
	var pts := _pontos(m)
	for i in pts.size():
		pts[i] = pts[i] * tam
	var info := _info_suave(pts, m["f"], suave)
	var faces: Array = m["f"]
	var nt := 0
	for fi in indices:
		nt += faces[fi].size() - 2
	if nt <= 0:
		return
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	vs.resize(nt * 3)
	ns.resize(nt * 3)
	uvs.resize(nt * 3)
	var o := 0
	for fi in indices:
		var f: Array = leque(pts, faces[fi])
		var nf := f.size()
		var p0: Vector3 = pts[f[0]]
		var n: Vector3
		if nf == 4:
			# Normal de Newell de um quadrilátero = produto das diagonais.
			n = (pts[f[2]] - p0).cross(pts[f[3]] - pts[f[1]]).normalized()
		else:
			n = _normal(pts, f)
		var n0 := n
		if not info.is_empty():
			n0 = _normal_canto(info, f[0], fi)
		for k in range(1, nf - 1):
			var b: Vector3 = pts[f[k]]
			var c: Vector3 = pts[f[k + 1]]
			var nb := n
			var nc := n
			if not info.is_empty():
				nb = _normal_canto(info, f[k], fi)
				nc = _normal_canto(info, f[k + 1], fi)
			# Godot usa sentido horário para a face da frente.
			if (b - p0).cross(c - p0).dot(n) > 0.0:
				var t := b
				b = c
				c = t
				var tn := nb
				nb = nc
				nc = tn
			vs[o] = p0
			vs[o + 1] = b
			vs[o + 2] = c
			ns[o] = n0
			ns[o + 1] = nb
			ns[o + 2] = nc
			uvs[o] = Vector2(p0.x + p0.z, p0.y)
			uvs[o + 1] = Vector2(b.x + b.z, b.y)
			uvs[o + 2] = Vector2(c.x + c.z, c.y)
			o += 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Como `malha_3d`, mas uma superfície por material: `mat_faces` {"índice da face": especificação}.
## Devolve {"mesh": ArrayMesh, "specs": [especificação de cada superfície]}; "" = material do bloco.
static func malha_3d_por_face(m: Dictionary, tam: Vector3, mat_faces: Dictionary, suave: Dictionary = {}) -> Dictionary:
	var grupos := {}
	for fi in m["f"].size():
		var spec := str(mat_faces.get(str(fi), ""))
		if not grupos.has(spec):
			grupos[spec] = []
		grupos[spec].append(fi)
	var mesh := ArrayMesh.new()
	var specs: Array = []
	for spec in grupos:
		_superficie(mesh, m, tam, grupos[spec], suave)
		specs.append(spec)
	return {"mesh": mesh, "specs": specs}


## As duas malhas têm as mesmas faces (mesmos vértices, na mesma ordem das faces)? Só a posição mudou
## ou o sentido da face: os materiais por face continuam valendo como estão.
static func mesmas_faces(a: Dictionary, b: Dictionary) -> bool:
	if a["f"].size() != b["f"].size():
		return false
	for i in a["f"].size():
		var x: Array = a["f"][i].duplicate()
		var y: Array = b["f"][i].duplicate()
		if x.size() != y.size():
			return false
		x.sort()
		y.sort()
		if x != y:
			return false
	return true


## Leva os materiais por face da malha antiga para a nova depois de uma operação que mudou as faces
## (as duas na mesma escala). Cada face nova herda de quem dividia mais vértices com ela (mesma posição);
## se nenhum vértice ficou no lugar, da face antiga de normal parecida mais perto.
static func remapear_materiais(antiga: Dictionary, nova: Dictionary, mat_faces: Dictionary) -> Dictionary:
	if mat_faces.is_empty():
		return {}
	if mesmas_faces(antiga, nova):
		return mat_faces.duplicate()
	var pa := _pontos(antiga)
	var pn := _pontos(nova)
	var por_ponto := {}   # chave de posição → índices de faces antigas
	for fi in antiga["f"].size():
		for vi in antiga["f"][fi]:
			var k := _chave_pos(pa[vi])
			if not por_ponto.has(k):
				por_ponto[k] = []
			if not por_ponto[k].has(fi):
				por_ponto[k].append(fi)
	# Face antiga que sumiu (nenhuma nova tem exatamente os mesmos cantos) é a que gerou as novas:
	# num empate de votos, a nova herda dela (a lateral de uma extrusão leva o material da face extrudada).
	var assin_nova := {}
	for fi in nova["f"].size():
		assin_nova[_assinatura(pn, nova["f"][fi])] = true
	var sumiu := []
	for fi in antiga["f"].size():
		sumiu.append(not assin_nova.has(_assinatura(pa, antiga["f"][fi])))
	var centros := []
	var normais := []
	for fi in antiga["f"].size():
		var c := Vector3.ZERO
		for vi in antiga["f"][fi]:
			c += pa[vi]
		centros.append(c / antiga["f"][fi].size())
		normais.append(_normal(pa, antiga["f"][fi]))
	var r := {}
	for fi in nova["f"].size():
		var votos := {}
		var c := Vector3.ZERO
		for vi in nova["f"][fi]:
			c += pn[vi]
			for fo in por_ponto.get(_chave_pos(pn[vi]), []):
				votos[fo] = int(votos.get(fo, 0)) + 1
		c /= nova["f"][fi].size()
		var n := _normal(pn, nova["f"][fi])
		var melhor := -1
		var nv := 0
		for fo in votos:
			var v: int = votos[fo]
			if v > nv or (v == nv and melhor >= 0 and ((sumiu[fo] and not sumiu[melhor]) or (sumiu[fo] == sumiu[melhor] and normais[fo].dot(n) > normais[melhor].dot(n)))):
				nv = v
				melhor = fo
		if melhor < 0 or nv < 2:
			var d_min := INF
			var alt := -1
			for fo in antiga["f"].size():
				if normais[fo].dot(n) < 0.7:
					continue
				var d: float = centros[fo].distance_to(c)
				if d < d_min:
					d_min = d
					alt = fo
			if alt >= 0 or melhor < 0:
				melhor = alt
		if melhor >= 0 and mat_faces.has(str(melhor)):
			r[str(fi)] = mat_faces[str(melhor)]
	return r


static func _assinatura(pts: PackedVector3Array, f: Array) -> String:
	var ks: Array = []
	for vi in f:
		ks.append(str(_chave_pos(pts[vi])))
	ks.sort()
	return ",".join(ks)


static func _chave_pos(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))


## Colisão exata (triângulos), no espaço local do bloco.
static func colisao(m: Dictionary, tam: Vector3) -> ConcavePolygonShape3D:
	var tris := PackedVector3Array()
	var pts := _pontos(m)
	for i in pts.size():
		pts[i] = pts[i] * tam
	for face in m["f"]:
		var f := leque(pts, face)
		for k in range(1, f.size() - 1):
			tris.append(pts[f[0]])
			tris.append(pts[f[k]])
			tris.append(pts[f[k + 1]])
	var s := ConcavePolygonShape3D.new()
	s.set_faces(tris)
	s.backface_collision = true
	return s


# --- operações -----------------------------------------------------------------

static func _copia(m: Dictionary) -> Dictionary:
	return {"v": m["v"].duplicate(true), "f": m["f"].duplicate(true)}


static func _erro(msg: String) -> Dictionary:
	return {"erro": msg}


## Move vértices por `delta` (normalizado).
static func mover(m: Dictionary, indices: Array, delta: Vector3) -> Dictionary:
	var r := _copia(m)
	for i in indices:
		if int(i) < 0 or int(i) >= r["v"].size():
			return _erro("Vértice inexistente: %s" % i)
		var v: Array = r["v"][int(i)]
		r["v"][int(i)] = [v[0] + delta.x, v[1] + delta.y, v[2] + delta.z]
	return r


## Corte em anel: acompanha as faces quadradas a partir da aresta (a, b) e divide cada uma em
## `cortes + 1` faixas. Devolve também os vértices novos ("novos") e as arestas do anel.
static func corte_em_anel(m: Dictionary, a: int, b: int, cortes: int = 1, deslize: float = 0.0) -> Dictionary:
	cortes = clampi(cortes, 1, 16)
	deslize = clampf(deslize, -0.98, 0.98)
	var r := _copia(m)
	var faces: Array = r["f"]
	# Faces por aresta.
	var por_aresta := {}
	for fi in faces.size():
		var f: Array = faces[fi]
		for k in f.size():
			var chave := _chave(f[k], f[(k + 1) % f.size()])
			if not por_aresta.has(chave):
				por_aresta[chave] = []
			por_aresta[chave].append(fi)
	if not por_aresta.has(_chave(a, b)):
		return _erro("Essa aresta não existe")
	# Anda pelo anel nos dois sentidos.
	var anel_arestas := {_chave(a, b): [mini(a, b), maxi(a, b)]}
	# Sentido de cada aresta do anel (as opostas de um quadrado andam no mesmo sentido): o deslize
	# empurra todos os cortes para o mesmo lado do anel.
	var sentido := {_chave(a, b): [a, b]}
	var anel_faces := {}
	var fila: Array = [[mini(a, b), maxi(a, b)]]
	while not fila.is_empty():
		var e: Array = fila.pop_back()
		for fi in por_aresta[_chave(e[0], e[1])]:
			var f: Array = faces[fi]
			if f.size() != 4 or anel_faces.has(fi):
				continue
			anel_faces[fi] = true
			var k := -1
			for q in 4:
				if _chave(f[q], f[(q + 1) % 4]) == _chave(e[0], e[1]):
					k = q
			var oposta := [f[(k + 2) % 4], f[(k + 3) % 4]]
			var ch := _chave(oposta[0], oposta[1])
			if not anel_arestas.has(ch):
				anel_arestas[ch] = [mini(oposta[0], oposta[1]), maxi(oposta[0], oposta[1])]
				var s_e: Array = sentido[_chave(e[0], e[1])]
				# Na face, p0→p1 anda junto com p3→p2.
				sentido[ch] = [f[(k + 3) % 4], f[(k + 2) % 4]] if f[k] == s_e[0] else [f[(k + 2) % 4], f[(k + 3) % 4]]
				fila.append(anel_arestas[ch])
	if anel_faces.is_empty():
		return _erro("O corte em anel precisa de faces quadradas ao lado da aresta")
	if r["v"].size() + anel_arestas.size() * cortes > MAX_VERTICES:
		return _erro("Malha grande demais")
	# Vértices novos de cada aresta do anel, do menor para o maior índice.
	var novos_por := {}
	var novos: Array = []
	for ch in anel_arestas:
		var e: Array = anel_arestas[ch]
		var va: Array = r["v"][e[0]]
		var vb: Array = r["v"][e[1]]
		var lista: Array = []
		var de_menor: bool = sentido[ch][0] == e[0]   # o sentido do anel vai do menor para o maior índice?
		for j in range(1, cortes + 1):
			var t := (float(j) + deslize) / (cortes + 1)
			if not de_menor:
				t = 1.0 - t
			r["v"].append([lerpf(va[0], vb[0], t), lerpf(va[1], vb[1], t), lerpf(va[2], vb[2], t)])
			lista.append(r["v"].size() - 1)
			novos.append(r["v"].size() - 1)
		if not de_menor:
			lista.reverse()   # os vértices guardados vão do menor para o maior índice
		novos_por[ch] = lista
	var saida: Array = []
	for fi in faces.size():
		var f: Array = faces[fi]
		if anel_faces.has(fi):
			# Acha uma aresta do anel nesta face e a oposta.
			var k := -1
			for q in 4:
				if anel_arestas.has(_chave(f[q], f[(q + 1) % 4])):
					k = q
					break
			var p0: int = f[k]
			var p1: int = f[(k + 1) % 4]
			var p2: int = f[(k + 2) % 4]
			var p3: int = f[(k + 3) % 4]
			var e1: Array = _na_direcao(novos_por[_chave(p0, p1)], p0, p1)
			var e2: Array = _na_direcao(novos_por[_chave(p3, p2)], p3, p2)
			var ant0 := p0
			var ant3 := p3
			for j in cortes:
				saida.append([ant0, e1[j], e2[j], ant3])
				ant0 = e1[j]
				ant3 = e2[j]
			saida.append([ant0, p1, p2, ant3])
		else:
			# Faces vizinhas que tocam uma aresta cortada ganham os vértices novos no lado.
			var g: Array = []
			for q in f.size():
				var p: int = f[q]
				var s: int = f[(q + 1) % f.size()]
				g.append(p)
				var ch := _chave(p, s)
				if novos_por.has(ch):
					g.append_array(_na_direcao(novos_por[ch], p, s))
			saida.append(g)
	r["f"] = saida
	r["novos"] = novos
	return r


## Quad Slice (Hammer): divide cada face quadrada de `faces` numa grade de `nx` por `ny` células. A direção
## com o menor eixo dominante no espaço da malha (X antes de Y antes de Z) leva `nx`, a outra leva `ny`, para
## faces vizinhas combinarem. Os vértices das bordas são compartilhados entre as faces divididas, e as faces
## vizinhas que não foram divididas ganham os vértices novos na aresta (sem rachadura nem T). Devolve
## {v, f, faces (as células novas), novos (vértices criados)} ou {erro}.
static func quad_slice(m: Dictionary, faces: Array, nx: int, ny: int) -> Dictionary:
	nx = clampi(nx, 1, 32)
	ny = clampi(ny, 1, 32)
	if nx == 1 and ny == 1:
		return _erro("Quad Slice: use pelo menos 2 divisões em uma das direções")
	var r := _copia(m)
	var fs: Array = r["f"]
	var alvo := {}
	for fi in faces:
		var i := int(fi)
		if i >= 0 and i < fs.size() and fs[i].size() == 4:
			alvo[i] = true
	if alvo.is_empty():
		return _erro("Quad Slice: escolha faces quadradas")
	var pts := _pontos(m)
	var por_pos := {}   # posição arredondada → índice do vértice (pontos coincidentes são o mesmo)
	for i in pts.size():
		por_pos[_chave_pos(pts[i])] = i
	var novos: Array = []
	var nas_arestas := {}   # chave da aresta original → vértices novos sobre ela
	var celulas: Array = []
	for fi in fs.size():
		if not alvo.has(fi):
			continue
		var f: Array = fs[fi]
		var p0 := pts[f[0]]
		var e0 := pts[f[1]] - p0
		var e1 := pts[f[3]] - p0
		var cruz := pts[f[2]] - pts[f[1]] - pts[f[3]] + p0
		var a0 := e0.abs().max_axis_index()
		var a1 := e1.abs().max_axis_index()
		var cols := nx if a0 <= a1 else ny
		var lins := ny if a0 <= a1 else nx
		var grade: Array = []
		for j in lins + 1:
			var linha: Array = []
			for i in cols + 1:
				var u := float(i) / cols
				var v := float(j) / lins
				var p := p0 + e0 * u + e1 * v + cruz * u * v
				var k := _chave_pos(p)
				if not por_pos.has(k):
					r["v"].append([p.x, p.y, p.z])
					por_pos[k] = r["v"].size() - 1
					novos.append(r["v"].size() - 1)
				linha.append(int(por_pos[k]))
			grade.append(linha)
		# Vértices novos de cada borda (para as faces vizinhas que não foram divididas).
		var bordas: Array = [[f[0], f[1], []], [f[1], f[2], []], [f[2], f[3], []], [f[3], f[0], []]]
		for i in range(1, cols):
			bordas[0][2].append(grade[0][i])
			bordas[2][2].append(grade[lins][i])
		for j in range(1, lins):
			bordas[1][2].append(grade[j][cols])
			bordas[3][2].append(grade[j][0])
		for b in bordas:
			var ch := _chave(b[0], b[1])
			if not nas_arestas.has(ch):
				nas_arestas[ch] = []
			for id in b[2]:
				if not nas_arestas[ch].has(id):
					nas_arestas[ch].append(id)
		for j in lins:
			for i in cols:
				celulas.append([grade[j][i], grade[j][i + 1], grade[j + 1][i + 1], grade[j + 1][i]])
	# As faces divididas saem; as outras ganham os vértices novos sobre as suas arestas (em ordem).
	var pos_v: Array = r["v"]
	var saida: Array = []
	for fi in fs.size():
		if alvo.has(fi):
			continue
		var f: Array = fs[fi]
		var g: Array = []
		for q in f.size():
			var p: int = f[q]
			var s: int = f[(q + 1) % f.size()]
			g.append(p)
			var ch := _chave(p, s)
			if nas_arestas.has(ch):
				var lista: Array = nas_arestas[ch].duplicate()
				var base := Vector3(pos_v[p][0], pos_v[p][1], pos_v[p][2])
				lista.sort_custom(func(x, y): return base.distance_squared_to(Vector3(pos_v[x][0], pos_v[x][1], pos_v[x][2])) < base.distance_squared_to(Vector3(pos_v[y][0], pos_v[y][1], pos_v[y][2])))
				g.append_array(lista)
		saida.append(g)
	var ids_novas: Array = []
	for c in celulas:
		ids_novas.append(saida.size())
		saida.append(c)
	r["f"] = saida
	r["faces"] = ids_novas
	r["novos"] = novos
	return r


## Chave inteira da aresta sem sentido (os dois vértices num número só; formatar texto custava
## demais nas operações interativas, que refazem isto a cada movimento do mouse).
## Prévia leve do corte em anel: só as linhas do corte (pares de pontos em coordenadas normalizadas, uma
## por face do anel e por corte), sem criar vértices nem refazer faces. `por_aresta` (de `_faces_por_aresta`)
## pode vir de fora para não ser refeito a cada movimento do mouse.
static func corte_em_anel_linhas(m: Dictionary, a: int, b: int, cortes: int = 1, deslize: float = 0.0, por_aresta: Dictionary = {}) -> Dictionary:
	cortes = clampi(cortes, 1, 16)
	deslize = clampf(deslize, -0.98, 0.98)
	var faces: Array = m["f"]
	if por_aresta.is_empty():
		por_aresta = _faces_por_aresta(m)
	if not por_aresta.has(_chave(a, b)):
		return _erro("Essa aresta não existe")
	var anel_arestas := {_chave(a, b): [mini(a, b), maxi(a, b)]}
	var sentido := {_chave(a, b): [a, b]}
	var anel_faces := {}   # face → [chave da aresta de entrada, chave da oposta]
	var fila: Array = [[mini(a, b), maxi(a, b)]]
	while not fila.is_empty():
		var e: Array = fila.pop_back()
		var ch_e := _chave(e[0], e[1])
		for fi in por_aresta[ch_e]:
			var f: Array = faces[fi]
			if f.size() != 4 or anel_faces.has(fi):
				continue
			var k := -1
			for q in 4:
				if _chave(f[q], f[(q + 1) % 4]) == ch_e:
					k = q
			var oposta := [f[(k + 2) % 4], f[(k + 3) % 4]]
			var ch := _chave(oposta[0], oposta[1])
			anel_faces[fi] = [ch_e, ch]
			if not anel_arestas.has(ch):
				anel_arestas[ch] = [mini(oposta[0], oposta[1]), maxi(oposta[0], oposta[1])]
				var s_e: Array = sentido[ch_e]
				sentido[ch] = [f[(k + 3) % 4], f[(k + 2) % 4]] if f[k] == s_e[0] else [f[(k + 2) % 4], f[(k + 3) % 4]]
				fila.append(anel_arestas[ch])
	if anel_faces.is_empty():
		return _erro("O corte em anel precisa de faces quadradas ao lado da aresta")
	var pts := _pontos(m)
	var linhas := PackedVector3Array()
	for fi in anel_faces:
		var s1: Array = sentido[anel_faces[fi][0]]
		var s2: Array = sentido[anel_faces[fi][1]]
		for j in range(1, cortes + 1):
			var t := (float(j) + deslize) / (cortes + 1)
			linhas.append(pts[s1[0]].lerp(pts[s1[1]], t))
			linhas.append(pts[s2[0]].lerp(pts[s2[1]], t))
	return {"linhas": linhas}


## Faca (K) como a do Blender. Cada segmento {"a", "b", "cam"} (pontos e câmera em METROS locais do bloco, sem o giro)
## corta por um plano que passa pela câmera e pelos dois pontos: o que se vê na tela entre eles. A face é cortada
## se a corda do plano nela cai (nem que seja em parte) entre os pontos; o corte vai até a borda da face. Sem
## `atraves` só as faces viradas para a câmera são cortadas; com `atraves` (Z) todas. Os segmentos são aplicados
## em ordem, cada um na malha já cortada pelo anterior. Com `so_linhas` não cria nada: devolve "linhas" (pares de
## pontos normalizados) da prévia. Devolve a malha, "novos" (vértices sobre o corte) e "cortadas" (quantas faces).
static func faca_caminho(m: Dictionary, tam: Vector3, segmentos: Array, atraves: bool, so_linhas: bool = false) -> Dictionary:
	var r := _copia(m)
	var linhas := PackedVector3Array()
	var novos: Array = []
	var cortadas := 0
	for s in segmentos:
		var res := _faca_cunha(r, tam, s["a"], s["b"], s["cam"], atraves, so_linhas)
		if res.has("erro"):
			continue
		cortadas += int(res["cortadas"])
		linhas.append_array(res["linhas"])
		if not so_linhas:
			var antigo := novos
			var mapa: Dictionary = res["mapa"]
			novos = []
			for v in antigo:
				if mapa.has(v):
					novos.append(mapa[v])
			for v in res["novos"]:
				if not novos.has(v):
					novos.append(v)
			r = res["malha"]
	if so_linhas:
		return {"linhas": linhas, "cortadas": cortadas}
	if cortadas == 0:
		return _erro("A faca não cortou nenhuma face (confira os pontos e se as faces estão viradas para a câmera; Z corta através)")
	var res_f := {"v": r["v"], "f": r["f"], "novos": novos, "cortadas": cortadas}
	return res_f


static func _faca_cunha(m: Dictionary, tam: Vector3, a: Vector3, b: Vector3, cam: Vector3, atraves: bool, so_linhas: bool) -> Dictionary:
	var ra := a - cam
	var rb := b - cam
	var n := ra.cross(rb)
	if n.length() < 0.000000001:
		return _erro("Os dois pontos coincidem na tela")
	n = n.normalized()
	var e1 := ra.normalized()
	var e2 := n.cross(e1)
	var theta_b: float = atan2(rb.dot(e2), rb.dot(e1))
	var pn := _pontos(m)
	var pm := PackedVector3Array()
	pm.resize(pn.size())
	var d := PackedFloat32Array()
	d.resize(pn.size())
	var lado := PackedInt32Array()
	lado.resize(pn.size())
	for i in pn.size():
		pm[i] = pn[i] * tam
		d[i] = n.dot(pm[i] - cam)
		lado[i] = 0 if absf(d[i]) <= 0.00005 else (1 if d[i] > 0.0 else -1)
	var tol := 0.0002
	var faces: Array = m["f"]
	var cruza := {}          # chave da aresta → vértice novo
	var r := _copia(m)
	var no_corte := {}       # vértices (antigos ou novos) sobre o corte
	var cortar_face := {}    # face → true
	var linhas := PackedVector3Array()
	var cortadas := 0
	# 1ª passada: quais faces são cortadas e onde a corda toca cada borda.
	for fi in faces.size():
		var f: Array = faces[fi]
		var nf := f.size()
		if not atraves:
			var centro := Vector3.ZERO
			for v in f:
				centro += pm[v]
			centro /= nf
			var nor := _normal(pm, f)
			if nor.dot(cam - centro) <= 0.0:
				continue
		var achados: Array = []   # [posição na borda, vértice antigo ou -1, ponto em metros, a, b]
		for k in nf:
			var va: int = f[k]
			var vb: int = f[(k + 1) % nf]
			if lado[va] == 0:
				achados.append([k, va, pm[va], va, va])
			elif lado[vb] != 0 and lado[va] * lado[vb] < 0:
				var t: float = d[va] / (d[va] - d[vb])
				achados.append([k, -1, pm[va].lerp(pm[vb], t), va, vb])
		if achados.size() != 2:
			continue
		if (achados[1][0] - achados[0][0]) % nf == 1 and achados[0][1] >= 0 and achados[1][1] >= 0:
			continue   # a aresta inteira está no plano: não há o que dividir
		if achados[0][1] >= 0 and achados[1][1] >= 0 and (achados[0][0] - achados[1][0]) % nf == 1:
			continue
		var th0: float = atan2((achados[0][2] - cam).dot(e2), (achados[0][2] - cam).dot(e1))
		var th1: float = atan2((achados[1][2] - cam).dot(e2), (achados[1][2] - cam).dot(e1))
		if maxf(th0, th1) < -tol or minf(th0, th1) > theta_b + tol:
			continue
		# Pontos atrás da câmera (ângulo perto de ±180°) não valem.
		if (achados[0][2] - cam).dot(e1) <= 0.0 and (achados[1][2] - cam).dot(e1) <= 0.0:
			continue
		cortar_face[fi] = achados
		cortadas += 1
		linhas.append(achados[0][2] / tam)
		linhas.append(achados[1][2] / tam)
	if so_linhas:
		return {"linhas": linhas, "cortadas": cortadas}
	if cortadas == 0:
		return _erro("Nenhuma face cortada")
	# Vértices novos nas arestas que as faces cortadas atravessam.
	for fi in cortar_face:
		for ach in cortar_face[fi]:
			if ach[1] >= 0:
				no_corte[ach[1]] = true
				continue
			var ch := _chave(ach[3], ach[4])
			if not cruza.has(ch):
				var q: Vector3 = ach[2] / tam
				r["v"].append([q.x, q.y, q.z])
				cruza[ch] = r["v"].size() - 1
			no_corte[cruza[ch]] = true
	# 2ª passada: reescreve todas as faces (as vizinhas ganham o vértice novo na borda, sem rachar) e divide as cortadas.
	var saida: Array = []
	for fi in faces.size():
		var f: Array = faces[fi]
		var nf := f.size()
		var seq: Array = []
		for k in nf:
			var va: int = f[k]
			var vb: int = f[(k + 1) % nf]
			seq.append(va)
			var ch := _chave(va, vb)
			if cruza.has(ch):
				seq.append(cruza[ch])
		if cortar_face.has(fi):
			var pos: Array = []
			for k in seq.size():
				if no_corte.has(seq[k]) and (seq[k] in [cortar_face[fi][0][1], cortar_face[fi][1][1]] or _eh_novo_de(seq[k], cortar_face[fi], cruza)):
					pos.append(k)
			if pos.size() == 2 and pos[1] - pos[0] > 1 and pos[0] + seq.size() - pos[1] > 1:
				saida.append(seq.slice(pos[0], pos[1] + 1))
				saida.append(seq.slice(pos[1]) + seq.slice(0, pos[0] + 1))
				continue
		saida.append(seq)
	r["f"] = saida
	var cx := _compactar_mapa(r)
	var novos: Array = []
	for v in no_corte:
		if cx["mapa"].has(v):
			novos.append(cx["mapa"][v])
	return {"malha": cx["malha"], "mapa": cx["mapa"], "novos": novos, "cortadas": cortadas, "linhas": linhas}


## O vértice `v` é um dos dois pontos da corda desta face (vértice antigo no plano ou o novo de uma aresta atravessada)?
static func _eh_novo_de(v: int, achados: Array, cruza: Dictionary) -> bool:
	for ach in achados:
		if ach[1] < 0 and cruza.get(_chave(ach[3], ach[4]), -1) == v:
			return true
	return false


## Prévia leve da faca: as linhas onde o plano (ponto e normal em coordenadas locais, `tam` o tamanho do bloco)
## atravessa cada face, como pares de pontos normalizados. Não cria nada.
static func linhas_plano(m: Dictionary, ponto: Vector3, normal: Vector3, tam: Vector3 = Vector3.ONE) -> PackedVector3Array:
	var out := PackedVector3Array()
	if normal.length() < 0.000001:
		return out
	var n := normal.normalized()
	var eps := 0.00005
	var pts := _pontos(m)
	var d := PackedFloat32Array()
	d.resize(pts.size())
	for i in pts.size():
		d[i] = n.dot(pts[i] * tam - ponto)
	for f in m["f"]:
		var nf: int = f.size()
		var achados: Array = []
		for k in nf:
			var a: int = f[k]
			var b: int = f[(k + 1) % nf]
			var da: float = d[a]
			var db: float = d[b]
			if absf(da) <= eps:
				achados.append(pts[a])
			elif absf(db) > eps and da * db < 0.0:
				achados.append(pts[a].lerp(pts[b], da / (da - db)))
		if achados.size() == 2 and not (achados[0] as Vector3).is_equal_approx(achados[1]):
			out.append(achados[0])
			out.append(achados[1])
	return out


## J (Connect Vertex Path do Blender): liga os vértices `vs`, NA ORDEM dada, dividindo cada face que tenha
## dois vértices seguidos do caminho (sem ser vizinhos). Dois seguidos que já são ponta de uma aresta ficam como estão;
## dois seguidos sem face em comum dão erro (nada muda). Devolve v, f, as arestas novas e quantos cortes.
static func conectar_caminho(m: Dictionary, vs: Array) -> Dictionary:
	if vs.size() < 2:
		return _erro("J: escolha 2 ou mais vértices (na ordem do caminho)")
	var r := _copia(m)
	var faces: Array = r["f"]
	var novas: Array = []
	var cortes := 0
	for i in vs.size() - 1:
		var a: int = int(vs[i])
		var b: int = int(vs[i + 1])
		if a == b:
			continue
		var dividir := -1
		var ia := -1
		var ib := -1
		var ligados := false
		for fi in faces.size():
			var f: Array = faces[fi]
			var pa: int = f.find(a)
			var pb: int = f.find(b)
			if pa < 0 or pb < 0:
				continue
			var d: int = absi(pa - pb)
			if d == 1 or d == f.size() - 1:
				ligados = true
			elif dividir < 0:
				dividir = fi
				ia = pa
				ib = pb
		if ligados:
			continue
		if dividir < 0:
			return _erro("Os vértices %d e %d não dividem uma face: o caminho J liga só vértices da mesma face" % [a, b])
		var f: Array = faces[dividir]
		var n: int = f.size()
		var lado1: Array = []
		var k := ia
		while true:
			lado1.append(f[k])
			if k == ib:
				break
			k = (k + 1) % n
		var lado2: Array = []
		k = ib
		while true:
			lado2.append(f[k])
			if k == ia:
				break
			k = (k + 1) % n
		faces[dividir] = lado1
		faces.append(lado2)
		novas.append([mini(a, b), maxi(a, b)])
		cortes += 1
	return {"v": r["v"], "f": faces, "arestas": novas, "cortes": cortes}


static func _chave(a: int, b: int) -> int:
	return (mini(a, b) << 24) | maxi(a, b)


## Os vértices guardados vão do menor para o maior índice; devolve na direção de p para s.
static func _na_direcao(lista: Array, p: int, s: int) -> Array:
	if p < s:
		return lista
	var r := lista.duplicate()
	r.reverse()
	return r


## Normal média (ponderada pela área) das faces, com os pontos `pts` já no espaço desejado (o mundo).
static func normal_media(pts: PackedVector3Array, m: Dictionary, faces: Array) -> Vector3:
	var n := Vector3.ZERO
	for fi in faces:
		var idx: Array = m["f"][int(fi)]
		for k in idx.size():
			var a := pts[idx[k]]
			var b := pts[idx[(k + 1) % idx.size()]]
			n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	return n.normalized()


## Extrude (E do Blender), sem mover nada: os vértices novos nascem em cima dos antigos e quem
## decide a distância é quem chama. Com `faces`, extruda a região (faces vizinhas escolhidas
## andam juntas e só a borda ganha laterais); sem faces, extruda as `arestas` ([[a, b], …]),
## cada uma vira uma faixa. Os índices das faces e dos vértices antigos não mudam.
## Devolve "novos" (vértices que andam), "faces" (as mesmas, agora no topo) e "arestas" (as novas).
static func extrudar(m: Dictionary, faces: Array, arestas: Array = []) -> Dictionary:
	var r := _copia(m)
	var novos: Array = []
	var novas_arestas: Array = []
	if not faces.is_empty():
		var sel: Array = []
		for f in faces:
			if int(f) < 0 or int(f) >= r["f"].size():
				return _erro("Face inexistente: %s" % f)
			if not sel.has(int(f)):
				sel.append(int(f))
		var uso := {}
		for fi in sel:
			var f: Array = r["f"][fi]
			for k in f.size():
				var ch := _chave(f[k], f[(k + 1) % f.size()])
				uso[ch] = int(uso.get(ch, 0)) + 1
		var borda := {}
		for fi in sel:
			var f: Array = r["f"][fi]
			for k in f.size():
				if uso[_chave(f[k], f[(k + 1) % f.size()])] == 1:
					borda[f[k]] = true
					borda[f[(k + 1) % f.size()]] = true
		var copia := {}
		for fi in sel:
			for i in r["f"][fi]:
				if copia.has(i):
					continue
				if borda.has(i):
					r["v"].append(r["v"][i].duplicate())
					copia[i] = r["v"].size() - 1
				else:
					copia[i] = i   # vértice de dentro da região: anda sozinho, sem lateral
				novos.append(copia[i])
		if r["v"].size() > MAX_VERTICES:
			return _erro("Malha grande demais")
		var laterais: Array = []
		for fi in sel:
			var f: Array = m["f"][fi]
			for k in f.size():
				var p: int = f[k]
				var s: int = f[(k + 1) % f.size()]
				if uso[_chave(p, s)] == 1:
					# Aresta contrária à da face (que agora percorre p' → s') e à da vizinha (s → p).
					laterais.append([copia[s], copia[p], p, s])
			r["f"][fi] = f.map(func(i): return copia[i])
		r["f"].append_array(laterais)
		return {"v": r["v"], "f": r["f"], "novos": novos, "faces": sel, "arestas": [], "copia": copia}
	if arestas.is_empty():
		return _erro("Escolha faces ou arestas para extrudar")
	var existentes := {}
	for e in CMMalha.arestas(m):
		existentes[_chave(e[0], e[1])] = true
	var copia_v := {}
	for e in arestas:
		var a := int(e[0])
		var b := int(e[1])
		if not existentes.has(_chave(a, b)):
			return _erro("Essa aresta não existe: %s" % [e])
		for v in [a, b]:
			if not copia_v.has(v):
				r["v"].append(r["v"][v].duplicate())
				copia_v[v] = r["v"].size() - 1
				novos.append(copia_v[v])
		var percorre := false
		for f in m["f"]:
			for k in f.size():
				if f[k] == a and f[(k + 1) % f.size()] == b:
					percorre = true
		r["f"].append([b, a, copia_v[a], copia_v[b]] if percorre else [a, b, copia_v[b], copia_v[a]])
		novas_arestas.append([copia_v[a], copia_v[b]])
	if r["v"].size() > MAX_VERTICES:
		return _erro("Malha grande demais")
	return {"v": r["v"], "f": r["f"], "novos": novos, "faces": [], "arestas": novas_arestas}


## Inset como no Blender: a região de faces escolhida encolhe `espessura` (metros, no espaço do
## bloco `tam`) para dentro, medida de cada aresta da borda, e `profundidade` empurra o miolo pela
## normal. `individual`: cada face é uma região (cada uma encolhe por conta própria). As faces
## escolhidas mantêm os índices (agora são as de dentro). Devolve também "novos".
## `espelhos` = planos ({o, n} no espaço da malha já em metros) em que a borda fica colada: a aresta da borda que
## está num deles não ganha moldura, e os vértices dela só correm dentro do plano (o B do inset).
static func inset_regiao(m: Dictionary, faces: Array, espessura: float, profundidade: float = 0.0, individual: bool = false, tam: Vector3 = Vector3.ONE, espelhos: Array = []) -> Dictionary:
	if faces.is_empty():
		return _erro("Escolha ao menos uma face")
	if individual and faces.size() > 1:
		var acum := _copia(m)
		var todos: Array = []
		for f in faces:
			var q := inset_regiao(acum, [f], espessura, profundidade, false, tam, espelhos)
			if q.has("erro"):
				return q
			acum = {"v": q["v"], "f": q["f"]}
			todos.append_array(q["novos"])
		return {"v": acum["v"], "f": acum["f"], "novos": todos, "faces": faces, "arestas": []}
	var e := extrudar(m, faces)
	if e.has("erro"):
		return e
	var pts_s := PackedVector3Array()
	for v in m["v"]:
		pts_s.append(Vector3(float(v[0]), float(v[1]), float(v[2])) * tam)
	var uso := {}
	for fi in e["faces"]:
		var f: Array = m["f"][fi]
		for k in f.size():
			var ch := _chave(f[k], f[(k + 1) % f.size()])
			uso[ch] = int(uso.get(ch, 0)) + 1
	var para_dentro := {}   # vértice da borda -> normais, no plano da face, que apontam para dentro
	var soma_n := {}
	var planos := {}        # vértice -> as normais (distintas) das quinas das faces escolhidas nele
	var coladas := {}       # arestas da borda que estão num plano de espelho
	var presos := {}        # vértice -> normais dos espelhos em que ele tem de continuar
	for fi in e["faces"]:
		var f: Array = m["f"][fi]
		var n := _normal(pts_s, f)
		for k in f.size():
			var a: int = f[k]
			var b: int = f[(k + 1) % f.size()]
			soma_n[a] = soma_n.get(a, Vector3.ZERO) + n
			_juntar_normal(planos, a, _normal_da_quina(pts_s, f, k, n))
			if uso[_chave(a, b)] == 1:
				var no_plano := false
				for esp: Dictionary in espelhos:
					var tol := maxf(tam.length() * 0.0002, 0.001)
					if absf((pts_s[a] - esp["o"]).dot(esp["n"])) <= tol and absf((pts_s[b] - esp["o"]).dot(esp["n"])) <= tol:
						no_plano = true
						_juntar_normal(presos, a, esp["n"])
						_juntar_normal(presos, b, esp["n"])
				if no_plano:
					coladas[_chave(a, b)] = true
					continue
				# Para dentro no plano da quina (as duas arestas do vértice): numa face torta, a normal média
				# tirava o vértice de dentro da superfície.
				var dir := (pts_s[b] - pts_s[a]).normalized()
				for par in [[a, k], [b, (k + 1) % f.size()]]:
					if not para_dentro.has(par[0]):
						para_dentro[par[0]] = []
					para_dentro[par[0]].append(_normal_da_quina(pts_s, f, par[1], n).cross(dir).normalized())
	var parados: Array = []   # vértices que não andam (canto entre dois espelhos): a cópia volta a ser o original
	for v in e["copia"]:
		var deslocar := Vector3.ZERO
		if para_dentro.has(v):
			deslocar = _deslocamento_inset(para_dentro[v], planos.get(v, []) + presos.get(v, []), espessura)
		if absf(profundidade) > 0.0:
			deslocar += (soma_n[v] as Vector3).normalized() * profundidade
		for pn: Vector3 in presos.get(v, []):
			deslocar -= pn * deslocar.dot(pn)   # nem um fio para fora do espelho
		if presos.has(v) and deslocar.length() < 0.00001:
			parados.append(v)
		var novo := (pts_s[v] + deslocar) / tam.max(Vector3.ONE * 0.0001)
		e["v"][e["copia"][v]] = [novo.x, novo.y, novo.z]
	if not coladas.is_empty() and absf(profundidade) <= 0.0:
		_colar_no_espelho(e, m, coladas, parados)
	return e


## Sem profundidade, a faixa de uma aresta colada não tem área: sai, a face vizinha (a do plano do espelho) ganha os
## dois vértices de dentro, e o canto que não andou volta a ser um vértice só.
static func _colar_no_espelho(e: Dictionary, m: Dictionary, coladas: Dictionary, parados: Array) -> void:
	var originais: int = m["f"].size()
	var copia: Dictionary = e["copia"]
	for i in range(e["f"].size() - 1, originais - 1, -1):
		var lat: Array = e["f"][i]   # [s', p', p, s]
		if coladas.has(_chave(lat[2], lat[3])):
			e["f"].remove_at(i)
	for i in originais:
		if e["faces"].has(i):
			continue
		var f: Array = e["f"][i]
		var nova: Array = []
		for k in f.size():
			var a: int = f[k]
			var b: int = f[(k + 1) % f.size()]
			nova.append(a)
			if coladas.has(_chave(a, b)):
				nova.append_array([copia[a], copia[b]])
		e["f"][i] = nova
	var volta := {}
	for v in parados:
		volta[copia[v]] = v
	for i in e["f"].size():
		e["f"][i] = _sem_espinhos((e["f"][i] as Array).map(func(x): return volta.get(x, x)))
	var c := _compactar_mapa({"v": e["v"], "f": e["f"]})
	e["v"] = c["malha"]["v"]
	e["f"] = c["malha"]["f"]
	var mapa: Dictionary = c["mapa"]
	e["novos"] = e["novos"].map(func(x): return mapa.get(volta.get(x, x), -1)).filter(func(x): return x >= 0)


## A normal do plano das duas arestas do vértice `k` da face (virada para o lado de `n`, a da face inteira).
static func _normal_da_quina(pts: PackedVector3Array, f: Array, k: int, n: Vector3) -> Vector3:
	var a := pts[f[k]]
	var c := (a - pts[f[(k + f.size() - 1) % f.size()]]).normalized().cross((pts[f[(k + 1) % f.size()]] - a).normalized())
	if c.length() < 0.02:
		return n   # quase em linha reta: não define plano
	c = c.normalized()
	return c if c.dot(n) >= 0.0 else -c


static func _juntar_normal(mapa: Dictionary, v: int, n: Vector3) -> void:
	if not mapa.has(v):
		mapa[v] = []
	if not (mapa[v] as Array).any(func(o): return absf((o as Vector3).dot(n)) > 0.9999):
		mapa[v].append(n)


## Quanto o vértice da borda da região anda no inset: `lados` são as direções (no plano da face, para dentro) das
## arestas de borda que chegam nele e `planos` as normais das faces escolhidas que o tocam. Acha o deslocamento d
## que fica `espessura` dentro de cada borda (d·lado = espessura) sem sair do plano de nenhuma face (d·normal = 0),
## por mínimos quadrados (o de menor tamanho quando sobra liberdade). Com uma face só dá a quina (mitra) de sempre;
## numa dobra da região (faces em planos diferentes) o vértice corre pela dobra em vez de sair de um dos planos.
static func _deslocamento_inset(lados: Array, planos: Array, espessura: float) -> Vector3:
	var soma := Basis(Vector3(1e-6, 0, 0), Vector3(0, 1e-6, 0), Vector3(0, 0, 1e-6))
	var rhs := Vector3.ZERO
	for l: Vector3 in lados:
		soma = _somar_externo(soma, l)
		rhs += l * espessura
	for n: Vector3 in planos:
		soma = _somar_externo(soma, n * 2.0)   # o plano pesa mais: a face não pode entortar
	var d: Vector3 = soma.inverse() * rhs
	var limite := espessura * 20.0   # quina muito fechada: a mitra é longa (como no Blender); só a degenerada é cortada
	if d.length() > limite:
		d = d.normalized() * limite
	return d


static func _somar_externo(b: Basis, v: Vector3) -> Basis:
	return Basis(b.x + v * v.x, b.y + v * v.y, b.z + v * v.z)


## Inset das faces escolhidas, cada uma por conta própria: a face encolhe para o centro por
## `fator` (0 a 1) e é ligada à borda original por faixas. `altura` (normalizada) empurra a
## face de dentro ao longo da normal (extrusão para fora, ou para dentro se negativa).
static func inset(m: Dictionary, faces: Array, fator: float = 0.25, altura: float = 0.0) -> Dictionary:
	fator = clampf(fator, 0.02, 0.95)
	var r := _copia(m)
	var pts := _pontos(m)
	var escolhidas := {}
	for f in faces:
		if int(f) < 0 or int(f) >= r["f"].size():
			return _erro("Face inexistente: %s" % f)
		escolhidas[int(f)] = true
	if escolhidas.is_empty():
		return _erro("Escolha ao menos uma face")
	var saida: Array = []
	for fi in r["f"].size():
		var f: Array = r["f"][fi]
		if not escolhidas.has(fi):
			saida.append(f)
			continue
		var n := _normal(pts, f)
		var c := centro_da_face(m, fi)
		var dentro: Array = []
		for i in f:
			var q := pts[i].lerp(c, fator) + n * altura
			r["v"].append([q.x, q.y, q.z])
			dentro.append(r["v"].size() - 1)
		for k in f.size():
			var j := (k + 1) % f.size()
			saida.append([f[k], f[j], dentro[j], dentro[k]])
		saida.append(dentro)
	if r["v"].size() > MAX_VERTICES:
		return _erro("Malha grande demais")
	r["f"] = saida
	return r


## Chanfro de uma aresta cujos dois cantos têm 3 faces (caixa, cunha, cilindro…).
## `largura` é a distância (normalizada) de cada lado, no máximo 45% das arestas vizinhas.
static func chanfro(m: Dictionary, a: int, b: int, largura: float = 0.1) -> Dictionary:
	var r := _copia(m)
	var pts := _pontos(m)
	var f1 := -1   # face que percorre a → b
	var f2 := -1   # face que percorre b → a
	for fi in r["f"].size():
		var f: Array = r["f"][fi]
		for k in f.size():
			var p: int = f[k]
			var s: int = f[(k + 1) % f.size()]
			if p == a and s == b:
				f1 = fi
			elif p == b and s == a:
				f2 = fi
	if f1 < 0 or f2 < 0:
		return _erro("A aresta precisa ter duas faces")
	var lado := {}   # vértice -> [vizinho em f1, vizinho em f2, terceira face]
	for v in [a, b]:
		var tocam: Array = []
		for fi in r["f"].size():
			if r["f"][fi].has(v):
				tocam.append(fi)
		if tocam.size() != 3:
			return _erro("Cada ponta da aresta precisa de 3 faces (valência 3)")
		var terceira := -1
		for fi in tocam:
			if fi != f1 and fi != f2:
				terceira = fi
		var outro := b if v == a else a
		lado[v] = [_vizinho_fora(r["f"][f1], v, outro), _vizinho_fora(r["f"][f2], v, outro), terceira]
	var novos := {}
	for v in [a, b]:
		var p1: int = lado[v][0]
		var p2: int = lado[v][1]
		var d1 := pts[v].distance_to(pts[p1])
		var d2 := pts[v].distance_to(pts[p2])
		var w1 := minf(largura, d1 * 0.45) / maxf(d1, 0.0001)
		var w2 := minf(largura, d2 * 0.45) / maxf(d2, 0.0001)
		var q1 := pts[v].lerp(pts[p1], w1)
		var q2 := pts[v].lerp(pts[p2], w2)
		r["v"].append([q1.x, q1.y, q1.z])
		var i1: int = r["v"].size() - 1
		r["v"].append([q2.x, q2.y, q2.z])
		novos[v] = [i1, r["v"].size() - 1]
	# f1 e f2 trocam a e b pelos vértices novos do seu lado.
	_trocar(r["f"][f1], a, [novos[a][0]])
	_trocar(r["f"][f1], b, [novos[b][0]])
	_trocar(r["f"][f2], a, [novos[a][1]])
	_trocar(r["f"][f2], b, [novos[b][1]])
	# As terceiras faces ganham os dois vértices novos no lugar do canto, na ordem certa.
	for v in [a, b]:
		var t: Array = r["f"][lado[v][2]]
		var k := t.find(v)
		var antes: int = t[(k - 1 + t.size()) % t.size()]
		var p1: int = lado[v][0]
		if antes == p1:
			_trocar(t, v, [novos[v][0], novos[v][1]])
		else:
			_trocar(t, v, [novos[v][1], novos[v][0]])
	# Faixa do chanfro.
	var fora := (_normal(pts, m["f"][f1]) + _normal(pts, m["f"][f2])).normalized()
	_face(r, [novos[a][0], novos[a][1], novos[b][1], novos[b][0]], fora)
	return compactar(r)


## Chanfro (Ctrl+B do Blender) de várias arestas, com `segmentos` e `largura` em metros (no espaço
## do bloco `tam`). Funciona em malha fechada com qualquer número de arestas chanfradas por canto:
## cada face recua da aresta, a faixa liga os dois lados (em arco quando há mais de um segmento) e
## o canto vira uma tampa quando precisa. Devolve "faces" (as faixas e tampas novas).
## `limitar` = "Clamp Overlap" do Blender (C na operação): trava a largura em 45% da menor aresta que chega nos
## cantos chanfrados, para a geometria não se cruzar. Desligado (padrão) a largura cresce sem teto.
static func chanfro_geral(m: Dictionary, arestas: Array, largura: float, segmentos: int = 1, tam: Vector3 = Vector3.ONE, limitar: bool = false) -> Dictionary:
	segmentos = clampi(segmentos, 1, 32)
	if arestas.is_empty():
		return _erro("Escolha ao menos uma aresta")
	var r := _copia(m)
	var faces: Array = r["f"]
	var pts := PackedVector3Array()
	for v in m["v"]:
		pts.append(Vector3(float(v[0]), float(v[1]), float(v[2])) * tam)
	var dirf := {}
	var faces_de := {}
	for fi in faces.size():
		var f: Array = faces[fi]
		for k in f.size():
			dirf[(int(f[k]) << 24) | int(f[(k + 1) % f.size()])] = fi
			if not faces_de.has(f[k]):
				faces_de[f[k]] = []
			faces_de[f[k]].append(fi)
	var bev := {}
	for e in arestas:
		var a := mini(int(e[0]), int(e[1]))
		var b := maxi(int(e[0]), int(e[1]))
		if not dirf.has((a << 24) | b) or not dirf.has((b << 24) | a):
			return _erro("A aresta %d–%d precisa ter duas faces (a malha tem de ser fechada)" % [a, b])
		bev[_chave(a, b)] = [a, b]
	var normais := {}   # só das faces que tocam os cantos chanfrados (calcular as de toda a malha custava dezenas de ms)
	var verts: Dictionary = {}
	for k in bev:
		for v in bev[k]:
			verts[v] = true
	for v in verts:
		for fi in faces_de[v]:
			if not normais.has(fi):
				normais[fi] = _normal(pts, faces[fi])
	# Largura máxima: 45% da menor aresta que chega nos cantos chanfrados.
	var menor := INF
	for v in verts:
		for fi in faces_de[v]:
			var f: Array = faces[fi]
			var i := f.find(v)
			menor = minf(menor, pts[v].distance_to(pts[f[(i + 1) % f.size()]]))
			menor = minf(menor, pts[v].distance_to(pts[f[(i - 1 + f.size()) % f.size()]]))
	var w := minf(largura, menor * 0.45) if limitar else largura
	if w < 0.0001:
		return _erro("Largura pequena demais")
	var novo_v := func(p: Vector3) -> int:
		r["v"].append([p.x / maxf(tam.x, 0.0001), p.y / maxf(tam.y, 0.0001), p.z / maxf(tam.z, 0.0001)])
		return r["v"].size() - 1
	var troca := {}      # "face_vertice" -> vértices que ocupam o lugar do canto
	var perfis := {}     # "vertice_chave" -> pontos do perfil (da face que sai do canto até a que entra)
	var tampas: Array = []   # [anel, normal de fora]
	for v in verts:
		# As faces em volta do canto, em ordem: cada uma com o vizinho de antes (p) e o de depois (n).
		var leque: Array = []
		var f0: int = faces_de[v][0]
		var f_atual := f0
		for _g in 64:
			var f: Array = faces[f_atual]
			var i := f.find(v)
			var nx: int = f[(i + 1) % f.size()]
			leque.append({"f": f_atual, "p": f[(i - 1 + f.size()) % f.size()], "n": nx})
			f_atual = int(dirf.get((nx << 24) | int(v), -1))
			if f_atual < 0:
				return _erro("O canto %d não é fechado" % v)
			if f_atual == f0:
				break
		if leque.size() != faces_de[v].size():
			return _erro("O canto %d tem faces demais ou soltas" % v)
		var k := leque.size()
		var bevs: Array = []
		for i in k:
			bevs.append(bev.has(_chave(v, leque[i]["n"])))
		var desliz: Array = []
		desliz.resize(k)
		desliz.fill(0.0)
		var a1s: Array = []
		var a2s: Array = []
		for i in k:
			var li: Dictionary = leque[i]
			var nn: Vector3 = normais[li["f"]]
			var d_in := (pts[v] - pts[li["p"]]).normalized()
			var d_out := (pts[li["n"]] - pts[v]).normalized()
			var a1 := nn.cross(d_in).normalized()
			var a2 := nn.cross(d_out).normalized()
			a1s.append(a1)
			a2s.append(a2)
			var ant: bool = bevs[(i - 1 + k) % k]
			var dep: bool = bevs[i]
			if ant and not dep:
				desliz[i] = maxf(desliz[i], w / maxf(d_out.dot(a1), 0.2))
			elif dep and not ant:
				var j := (i - 1 + k) % k
				desliz[j] = maxf(desliz[j], w / maxf((-d_in).dot(a2), 0.2))
		# Pontos nas arestas não chanfradas (o próprio canto quando nada desliza) e cantos de quina.
		var pa: Array = []
		for j in k:
			if bevs[j] or desliz[j] <= 0.0:
				pa.append(v)
			else:
				var dir_j := (pts[leque[j]["n"]] - pts[v]).normalized()
				var comp := pts[v].distance_to(pts[leque[j]["n"]]) * 0.9
				pa.append(novo_v.call(pts[v] + dir_j * (minf(desliz[j], comp) if limitar else desliz[j])))
		var quinas := {}
		for i in k:
			if bevs[(i - 1 + k) % k] and bevs[i]:
				var den := maxf(1.0 + (a1s[i] as Vector3).dot(a2s[i]), 0.25)
				quinas[i] = novo_v.call(pts[v] + ((a1s[i] as Vector3) + (a2s[i] as Vector3)) / den * w)
		var canto := func(i: int) -> int:
			var ant: bool = bevs[(i - 1 + k) % k]
			var dep: bool = bevs[i]
			if ant and dep:
				return quinas[i]
			if ant:
				return pa[i]
			return pa[(i - 1 + k) % k]
		for i in k:
			var ant: bool = bevs[(i - 1 + k) % k]
			var dep: bool = bevs[i]
			var li: Dictionary = leque[i]
			if ant or dep:
				troca["%d_%d" % [li["f"], v]] = [canto.call(i)]
			else:
				troca["%d_%d" % [li["f"], v]] = [pa[(i - 1 + k) % k], pa[i]]
		# Perfil de cada aresta chanfrada que sai deste canto e o anel da tampa. Duas arestas que se encontram numa
		# quina ligam os MESMOS dois pontos: o perfil é um só (o da bissetriz), com os mesmos vértices nos dois lados.
		# Em dobro, sobrava uma tampa sem área que aparecia como lasca e quebrava o próximo chanfro.
		var curvas := {}   # "menor_maior" -> perfil que vai do menor ao maior
		var anel: Array = []
		var fora_cap := Vector3.ZERO
		for i in k:
			fora_cap += normais[leque[i]["f"]]
			if not bevs[i]:
				anel.append(pa[i])
				continue
			var x0: int = canto.call(i)
			var x1: int = canto.call((i + 1) % k)
			var perfil: Array = [x0]
			var par := "%d_%d" % [mini(x0, x1), maxi(x0, x1)]
			if curvas.has(par):
				perfil = (curvas[par] as Array).duplicate()
				if perfil[0] != x0:
					perfil.reverse()
			elif segmentos > 1 and x0 != x1:
				var p0 := Vector3(r["v"][x0][0], r["v"][x0][1], r["v"][x0][2]) * tam
				var p1 := Vector3(r["v"][x1][0], r["v"][x1][1], r["v"][x1][2]) * tam
				# A curvatura vem da abertura entre as duas faces da aresta: igual nas duas pontas da faixa (faces planas).
				var na: Vector3 = normais[dirf[(int(v) << 24) | int(leque[i]["n"])]]
				var nb: Vector3 = normais[dirf[(int(leque[i]["n"]) << 24) | int(v)]]
				var peso := clampf(cos(na.angle_to(nb) * 0.5), 0.05, 1.0)
				for s in range(1, segmentos):
					var t := float(s) / segmentos
					var b0 := (1.0 - t) * (1.0 - t)
					var b1 := 2.0 * peso * t * (1.0 - t)
					var b2 := t * t
					perfil.append(novo_v.call((p0 * b0 + pts[v] * b1 + p1 * b2) / (b0 + b1 + b2)))
			if perfil[-1] != x1:
				perfil.append(x1)
			if not curvas.has(par):
				curvas[par] = perfil if x0 <= x1 else _invertido(perfil)
			perfis["%d_%s" % [v, _chave(v, leque[i]["n"])]] = perfil
			anel.append_array(perfil)
		var limpo: Array = []
		for q in anel:
			if limpo.is_empty() or limpo[-1] != q:
				limpo.append(q)
		limpo = _sem_espinhos(limpo)   # ida e volta pelo mesmo perfil não é face
		if limpo.size() >= 3:
			tampas.append([limpo, fora_cap])
	# Faces com os cantos trocados.
	var saida: Array = []
	for fi in faces.size():
		var g: Array = []
		for v in faces[fi]:
			var ch := "%d_%d" % [fi, v]
			if troca.has(ch):
				g.append_array(troca[ch])
			else:
				g.append(v)
		var limpa: Array = []
		for q in g:
			if limpa.is_empty() or limpa[-1] != q:
				limpa.append(q)
		while limpa.size() > 1 and limpa[0] == limpa[-1]:
			limpa.pop_back()
		saida.append(limpa)
	r["f"] = saida
	var novas_faces: Array = []
	# Faixas: cada aresta chanfrada liga o perfil de uma ponta ao da outra (que vem ao contrário).
	for k in bev:
		var a: int = bev[k][0]
		var b: int = bev[k][1]
		var pa_: Array = perfis["%d_%s" % [a, k]]
		var pb_: Array = perfis["%d_%s" % [b, k]].duplicate()
		pb_.reverse()
		if pa_.size() != pb_.size():
			return _erro("Perfis diferentes na aresta %s" % k)
		var fora: Vector3 = normais[dirf[(a << 24) | b]] + normais[dirf[(b << 24) | a]]
		for s in range(pa_.size() - 1):
			var quad: Array = [pa_[s], pa_[s + 1], pb_[s + 1], pb_[s]]
			var limpo: Array = []
			for q in quad:
				if limpo.is_empty() or limpo[-1] != q:
					limpo.append(q)
			while limpo.size() > 1 and limpo[0] == limpo[-1]:
				limpo.pop_back()
			if limpo.size() >= 3:
				_face(r, limpo, fora)
				novas_faces.append(r["f"].size() - 1)
	for t in tampas:
		_face(r, t[0], t[1])
		novas_faces.append(r["f"].size() - 1)
	if r["v"].size() > MAX_VERTICES:
		return _erro("Malha grande demais")
	# Remapear as faces novas depois de compactar (a ordem das faces não muda).
	var c := compactar(r)
	c["faces"] = novas_faces
	c["arestas"] = []
	return c


static func _invertido(a: Array) -> Array:
	var r := a.duplicate()
	r.reverse()
	return r


## O contorno sem repetidos seguidos e sem "vai e volta" (a, b, a), também na emenda do fim com o começo.
static func _sem_espinhos(anel: Array) -> Array:
	var r := anel.duplicate()
	var mudou := true
	while mudou and r.size() > 1:
		mudou = false
		for i in r.size():
			var prox: int = (i + 1) % r.size()
			if r[i] == r[prox]:
				r.remove_at(prox)
				mudou = true
				break
			if r.size() > 2 and r[i] == r[(i + 2) % r.size()]:
				var depois: int = (i + 2) % r.size()
				r.remove_at(maxi(prox, depois))
				r.remove_at(mini(prox, depois))
				mudou = true
				break
	return r


## Ctrl+Shift+B (Vertex Bevel do Blender): troca cada vértice de `vertices` por uma face pequena cujos cantos ficam
## nas arestas que chegam nele, a `largura` metros do vértice (com `segmentos` > 1 o contorno vira arco).
## `limitar` = Clamp Overlap: trava a largura em 45% da menor aresta do vértice. A malha precisa ser fechada.
static func chanfro_vertices(m: Dictionary, vertices: Array, largura: float, segmentos: int = 1, tam: Vector3 = Vector3.ONE, limitar: bool = false) -> Dictionary:
	segmentos = clampi(segmentos, 1, 32)
	if vertices.is_empty():
		return _erro("Escolha ao menos um vértice")
	if largura < 0.0001:
		return _erro("Largura pequena demais")
	var r := _copia(m)
	var faces: Array = r["f"]
	var pts := PackedVector3Array()
	for v in m["v"]:
		pts.append(Vector3(float(v[0]), float(v[1]), float(v[2])) * tam)
	var dirf := {}
	var faces_de := {}
	for fi in faces.size():
		var f: Array = faces[fi]
		for k in f.size():
			dirf[(int(f[k]) << 24) | int(f[(k + 1) % f.size()])] = fi
			if not faces_de.has(f[k]):
				faces_de[f[k]] = []
			faces_de[f[k]].append(fi)
	var troca := {}   # "face_vertice" -> pontos que ocupam o lugar do vértice
	var tampas: Array = []
	var novo_v := func(p: Vector3) -> int:
		r["v"].append([p.x / maxf(tam.x, 0.0001), p.y / maxf(tam.y, 0.0001), p.z / maxf(tam.z, 0.0001)])
		return r["v"].size() - 1
	var feitos := {}
	for v0 in vertices:
		var v: int = int(v0)
		if feitos.has(v):
			continue
		feitos[v] = true
		if not faces_de.has(v):
			return _erro("O vértice %d não tem faces" % v)
		# As faces em volta do vértice, em ordem (cada uma com o vizinho de antes e o de depois).
		var leque: Array = []
		var f0: int = faces_de[v][0]
		var f_atual := f0
		for _g in 64:
			var f: Array = faces[f_atual]
			var i := f.find(v)
			var nx: int = f[(i + 1) % f.size()]
			leque.append({"f": f_atual, "n": nx})
			f_atual = int(dirf.get((nx << 24) | v, -1))
			if f_atual < 0:
				return _erro("O vértice %d não é fechado (malha aberta)" % v)
			if f_atual == f0:
				break
		if leque.size() != faces_de[v].size():
			return _erro("O vértice %d tem faces demais ou soltas" % v)
		var k := leque.size()
		var menor := INF
		for li in leque:
			menor = minf(menor, pts[v].distance_to(pts[li["n"]]))
		var w := minf(largura, menor * 0.45) if limitar else largura
		var pe: Array = []   # o ponto de cada aresta que sai do vértice (a do vizinho `n` da face i)
		for i in k:
			var dir_i := (pts[leque[i]["n"]] - pts[v]).normalized()
			pe.append(novo_v.call(pts[v] + dir_i * w))
		var arcos: Array = []   # pontos do meio entre pe[i-1] e pe[i], na face i
		for i in k:
			var meio: Array = []
			if segmentos > 1:
				var p0 := Vector3(r["v"][pe[(i - 1 + k) % k]][0], r["v"][pe[(i - 1 + k) % k]][1], r["v"][pe[(i - 1 + k) % k]][2]) * tam
				var p1 := Vector3(r["v"][pe[i]][0], r["v"][pe[i]][1], r["v"][pe[i]][2]) * tam
				var peso := clampf(sin((p0 - pts[v]).angle_to(p1 - pts[v]) * 0.5), 0.05, 1.0)
				for s in range(1, segmentos):
					var t := float(s) / segmentos
					var b0 := (1.0 - t) * (1.0 - t)
					var b1 := 2.0 * peso * t * (1.0 - t)
					var b2 := t * t
					meio.append(novo_v.call((p0 * b0 + pts[v] * b1 + p1 * b2) / (b0 + b1 + b2)))
			arcos.append(meio)
		var fora_cap := Vector3.ZERO
		var anel: Array = []
		for i in k:
			var li: Dictionary = leque[i]
			var da_face: Array = [pe[(i - 1 + k) % k]]
			da_face.append_array(arcos[i])
			da_face.append(pe[i])
			troca["%d_%d" % [li["f"], v]] = da_face
			fora_cap += _normal(pts, faces[li["f"]])
		# A tampa percorre o contorno ao contrário do que as faces vizinhas percorrem.
		for i in range(k - 1, -1, -1):
			anel.append(pe[i])
			var meio_r: Array = arcos[i].duplicate()
			meio_r.reverse()
			anel.append_array(meio_r)
		tampas.append([anel, fora_cap])
	var saida: Array = []
	for fi in faces.size():
		var g: Array = []
		for q in faces[fi]:
			var ch := "%d_%d" % [fi, q]
			if troca.has(ch):
				g.append_array(troca[ch])
			else:
				g.append(q)
		saida.append(g)
	r["f"] = saida
	var novas_faces: Array = []
	for t in tampas:
		_face(r, t[0], t[1])
		novas_faces.append(r["f"].size() - 1)
	if r["v"].size() > MAX_VERTICES:
		return _erro("Malha grande demais")
	var c := compactar(r)
	c["faces"] = novas_faces
	c["arestas"] = []
	return c


## Tira os vértices que nenhuma face usa e renumera as faces.
## Apaga partes (X/Delete). Vértices e arestas levam junto as faces que os usam; faces só elas.
## `so_faces` apaga só as faces e deixa vértices e arestas soltos que ainda servem a outras faces.
static func apagar(m: Dictionary, vertices: Array, arestas: Array, faces: Array) -> Dictionary:
	var fora := {}
	for fi in faces:
		fora[int(fi)] = true
	var vs := {}
	for v in vertices:
		vs[int(v)] = true
	var es := {}
	for e in arestas:
		es[_chave(int(e[0]), int(e[1]))] = true
	for fi in m["f"].size():
		var f: Array = m["f"][fi]
		for k in f.size():
			if vs.has(int(f[k])) or es.has(_chave(f[k], f[(k + 1) % f.size()])):
				fora[fi] = true
	if fora.is_empty():
		return _erro("Nada para apagar")
	if fora.size() >= m["f"].size():
		return _erro("Não dá para apagar todas as faces do bloco")
	var r := {"v": m["v"].duplicate(true), "f": []}
	for fi in m["f"].size():
		if not fora.has(fi):
			r["f"].append(m["f"][fi].duplicate())
	r = compactar(r)
	r["apagadas"] = fora.size()
	return r


## Laços fechados formados por `arestas` ([[a, b]…]): lista de ciclos com os vértices em ordem.
## Componentes que não são ciclos simples (algum vértice não tem 2 arestas) vão para `abertos`.
static func ciclos(arestas: Array) -> Dictionary:
	var viz := {}
	for e in arestas:
		if not viz.has(int(e[0])):
			viz[int(e[0])] = []
		if not viz.has(int(e[1])):
			viz[int(e[1])] = []
		viz[int(e[0])].append(int(e[1]))
		viz[int(e[1])].append(int(e[0]))
	var vistos := {}
	var fechados: Array = []
	var abertos: Array = []
	var caminhos: Array = []
	for ini in viz:
		if vistos.has(ini):
			continue
		var comp: Array = []
		var pilha: Array = [ini]
		vistos[ini] = true
		while not pilha.is_empty():
			var v: int = pilha.pop_back()
			comp.append(v)
			for w in viz[v]:
				if not vistos.has(w):
					vistos[w] = true
					pilha.append(w)
		var simples := comp.size() >= 3
		for v in comp:
			if viz[v].size() != 2:
				simples = false
		if not simples:
			abertos.append(comp)
			# Caminho simples (duas pontas de 1 aresta, o resto com 2): vértices em ordem.
			var pontas: Array = []
			var cam_ok := true
			for v in comp:
				if viz[v].size() == 1:
					pontas.append(v)
				elif viz[v].size() != 2:
					cam_ok = false
			if cam_ok and pontas.size() == 2:
				var ordem_c: Array = [pontas[0]]
				var ant := -1
				var atual: int = pontas[0]
				while true:
					var seg := -1
					for w in viz[atual]:
						if w != ant:
							seg = w
					if seg < 0:
						break
					ordem_c.append(seg)
					ant = atual
					atual = seg
				caminhos.append(ordem_c)
			continue
		var ordem: Array = [ini]
		var prev := -1
		var cur: int = ini
		while true:
			var prox := -1
			for w in viz[cur]:
				if w != prev and (w != ini or ordem.size() >= 3):
					prox = w
					break
			if prox < 0 or prox == ini:
				break
			ordem.append(prox)
			prev = cur
			cur = prox
		fechados.append(ordem)
	return {"fechados": fechados, "abertos": abertos, "caminhos": caminhos}


## Preenche (F): cria faces. Os vértices que formam laços fechados de borda (arestas de uma
## face só) viram uma face cada, ao contrário do sentido das faces vizinhas. Sem borda, os
## vértices viram um polígono ordenado em volta do centro, virado para fora do corpo.
static func preencher(m: Dictionary, vertices: Array) -> Dictionary:
	var vs := {}
	for v in vertices:
		vs[int(v)] = true
	if vs.size() < 3:
		return _erro("Escolha pelo menos 3 vértices (ou o contorno de um buraco)")
	var por_aresta := _faces_por_aresta(m)
	var sentido := {}   # "a_b" → a→b é usada por alguma face
	for f in m["f"]:
		for k in f.size():
			sentido["%d_%d" % [f[k], f[(k + 1) % f.size()]]] = true
	var borda: Array = []
	for ch in por_aresta:
		if por_aresta[ch].size() != 1:
			continue
		var p0: int = ch >> 24
		var p1: int = ch & 0xFFFFFF
		if vs.has(p0) and vs.has(p1):
			borda.append([p0, p1])
	var r := _copia(m)
	var novas: Array = []
	var c := ciclos(borda)
	for ciclo in c["fechados"]:
		var ordem: Array = ciclo.duplicate()
		# A face nova percorre cada aresta ao contrário da face que já a usa.
		if sentido.has("%d_%d" % [ordem[0], ordem[1]]):
			ordem.reverse()
		r["f"].append(ordem)
		novas.append(r["f"].size() - 1)
	if novas.is_empty():
		var pts := _pontos(m)
		var ids: Array = vs.keys()
		var centro := Vector3.ZERO
		for i in ids:
			centro += pts[i]
		centro /= ids.size()
		var n := Vector3.ZERO
		for i in range(1, ids.size() - 1):
			n += (pts[ids[i]] - pts[ids[0]]).cross(pts[ids[i + 1]] - pts[ids[0]])
		if n.length() < 0.000001:
			return _erro("Esses vértices estão numa reta")
		n = n.normalized()
		var u := (pts[ids[0]] - centro).normalized()
		var w := n.cross(u)
		ids.sort_custom(func(a, b): return atan2((pts[a] - centro).dot(w), (pts[a] - centro).dot(u)) < atan2((pts[b] - centro).dot(w), (pts[b] - centro).dot(u)))
		# Para fora do corpo: normal do polígono (CCW em torno de n) do lado oposto ao centro da malha.
		var corpo := Vector3.ZERO
		for p in pts:
			corpo += p
		corpo /= maxf(pts.size(), 1)
		if n.dot(centro - corpo) < 0.0:
			ids.reverse()
		r["f"].append(ids)
		novas.append(r["f"].size() - 1)
	r["novas"] = novas
	return r


## Espelha (Ctrl+M) os vértices `vertices` pelo plano que passa por `ponto` com `normal` (espaço do
## bloco, em metros). As faces que ficam inteiras entre os espelhados trocam o sentido, para continuar
## virando para fora.
static func espelhar(m: Dictionary, vertices: Array, ponto: Vector3, normal: Vector3, tam: Vector3 = Vector3.ONE) -> Dictionary:
	if normal.length() < 0.000001:
		return _erro("O espelho não tem direção")
	var n := normal.normalized()
	var sel := {}
	for v in vertices:
		if int(v) >= 0 and int(v) < m["v"].size():
			sel[int(v)] = true
	if sel.is_empty():
		return _erro("Escolha vértices para espelhar")
	var r := _copia(m)
	for v in sel:
		var p: Vector3 = Vector3(m["v"][v][0], m["v"][v][1], m["v"][v][2]) * tam
		var q := (p - 2.0 * n * n.dot(p - ponto)) / tam
		r["v"][v] = [q.x, q.y, q.z]
	for fi in r["f"].size():
		var tudo := true
		for v in r["f"][fi]:
			if not sel.has(int(v)):
				tudo = false
		if tudo:
			r["f"][fi].reverse()
	return r


## Inverte o sentido (a normal) das faces dadas.
static func inverter_faces(m: Dictionary, faces: Array) -> Dictionary:
	var r := _copia(m)
	var feitas := 0
	for fi in faces:
		if int(fi) >= 0 and int(fi) < r["f"].size():
			r["f"][int(fi)].reverse()
			feitas += 1
	if feitas == 0:
		return _erro("Nenhuma face para inverter")
	return r


## Recalcula as normais para fora: acerta o sentido de cada pedaço ligado (todas as faces vizinhas
## concordam) e vira o pedaço inteiro se o volume ficou negativo.
static func recalcular_normais(m: Dictionary, tam: Vector3 = Vector3.ONE) -> Dictionary:
	var r := _copia(m)
	var faces: Array = r["f"]
	var por_aresta := _faces_por_aresta(r)
	var visto := {}
	var pts := _pontos(m)
	for ini in faces.size():
		if visto.has(ini):
			continue
		var comp: Array = [ini]
		visto[ini] = true
		var i := 0
		while i < comp.size():
			var fa: Array = faces[comp[i]]
			i += 1
			for k in fa.size():
				var a: int = fa[k]
				var b: int = fa[(k + 1) % fa.size()]
				for fj in por_aresta.get(_chave(a, b), []):
					if visto.has(fj) or fj == comp[i - 1]:
						continue
					var fb: Array = faces[fj]
					# Vizinha certa usa a aresta no sentido contrário (b→a).
					var usa_ab := false
					for q in fb.size():
						if fb[q] == a and fb[(q + 1) % fb.size()] == b:
							usa_ab = true
					if usa_ab:
						fb.reverse()
					visto[fj] = true
					comp.append(fj)
		var vol := 0.0
		for fi in comp:
			var f: Array = faces[fi]
			for k in range(1, f.size() - 1):
				vol += (pts[f[0]] * tam).dot((pts[f[k]] * tam).cross(pts[f[k + 1]] * tam)) / 6.0
		if vol < 0.0:
			for fi in comp:
				faces[fi].reverse()
	return r


## Arco de arestas (Edge Arc do Hammer): entorta o caminho de vértices `caminho` (aberto, na ordem)
## num arco de círculo com flecha `sagita` metros (positiva = para fora das faces vizinhas). Com
## `segmentos` maior que as arestas do caminho, ele ganha vértices novos (as faces vizinhas
## também). Os vértices do meio andam; as pontas ficam. Devolve "caminho" (todos os vértices em ordem).
static func arco(m: Dictionary, caminho: Array, sagita: float, segmentos: int = 0, tam: Vector3 = Vector3.ONE) -> Dictionary:
	if caminho.size() < 2:
		return _erro("O arco precisa de um caminho de 2 ou mais vértices")
	if caminho[0] == caminho[caminho.size() - 1]:
		return _erro("O arco não funciona num laço fechado: escolha um caminho aberto")
	var r := _copia(m)
	var pts := _pontos(m)
	var n_ar := caminho.size() - 1
	var alvo := clampi(maxi(segmentos, n_ar), n_ar, 64)
	# Quantas partes cada aresta recebe: a mais comprida divide primeiro.
	var partes: Array = []
	var comp: Array = []
	for i in n_ar:
		partes.append(1)
		comp.append((pts[caminho[i]] * tam).distance_to(pts[caminho[i + 1]] * tam))
	var total := n_ar
	while total < alvo:
		var melhor := 0
		for i in n_ar:
			if comp[i] / partes[i] > comp[melhor] / partes[melhor]:
				melhor = i
		partes[melhor] += 1
		total += 1
	var faces: Array = r["f"]
	var por_aresta := _faces_por_aresta(m)
	var cad: Array = [caminho[0]]
	for i in n_ar:
		var a: int = caminho[i]
		var b: int = caminho[i + 1]
		var novos: Array = []
		for j in range(1, partes[i]):
			var q: Vector3 = pts[a].lerp(pts[b], float(j) / partes[i])
			r["v"].append([q.x, q.y, q.z])
			novos.append(r["v"].size() - 1)
		if not novos.is_empty() and por_aresta.has(_chave(a, b)):
			for fi in por_aresta[_chave(a, b)]:
				var f: Array = faces[fi]
				for k in f.size():
					var u: int = f[k]
					var w: int = f[(k + 1) % f.size()]
					if u == a and w == b:
						f = f.slice(0, k + 1) + novos + f.slice(k + 1)
						break
					if u == b and w == a:
						var inv := novos.duplicate()
						inv.reverse()
						f = f.slice(0, k + 1) + inv + f.slice(k + 1)
						break
				faces[fi] = f
		cad.append_array(novos)
		cad.append(b)
	# Direção do arco: a média das normais das faces vizinhas, perpendicular à corda.
	var pa: Vector3 = pts[caminho[0]] * tam
	var pb: Vector3 = pts[caminho[caminho.size() - 1]] * tam
	var corda := pb - pa
	if corda.length() < 0.0001:
		return _erro("As pontas do caminho estão no mesmo lugar")
	var u_c := corda.normalized()
	var soma := Vector3.ZERO
	var pts_tam := PackedVector3Array()
	for q in pts:
		pts_tam.append(q * tam)
	for i in n_ar:
		for fi in por_aresta.get(_chave(caminho[i], caminho[i + 1]), []):
			soma += _normal(pts_tam, m["f"][fi])
	var dir := soma - u_c * soma.dot(u_c)
	if dir.length() < 0.001:
		dir = u_c.cross(Vector3.UP)
		if dir.length() < 0.001:
			dir = u_c.cross(Vector3.RIGHT)
	dir = dir.normalized()
	var n := cad.size() - 1
	if absf(sagita) < 0.0001:
		for i in range(1, n):
			var q: Vector3 = pa.lerp(pb, float(i) / n) / tam
			r["v"][cad[i]] = [q.x, q.y, q.z]
	else:
		var c := corda.length()
		var s := sagita
		var raio := (c * c / 4.0 + s * s) / (2.0 * absf(s))
		var d_sinal := dir * signf(s)
		var meio := (pa + pb) * 0.5
		var centro := meio - d_sinal * (raio - absf(s))
		var meia := atan2(c * 0.5, raio - absf(s))
		for i in range(1, n):
			var alfa := lerpf(-meia, meia, float(i) / n)
			var q: Vector3 = (centro + raio * (u_c * sin(alfa) + d_sinal * cos(alfa))) / tam
			r["v"][cad[i]] = [q.x, q.y, q.z]
	r["caminho"] = cad
	return r


## Corte por plano (faca K e clipping Shift+X). O plano passa por `ponto` com `normal` (ambos no espaço
## do bloco, em metros: vértice normalizado × `tam`). Arestas que cruzam o plano ganham um vértice,
## as faces cruzadas se dividem. `modo`: "dividir" (só corta), "positivo" ou "negativo" (clipping:
## joga fora o lado de trás/da frente e tampa o corte com uma face). Devolve "novos" (vértices no
## plano) e "faces" (a tampa, quando há).
static func cortar_plano(m: Dictionary, ponto: Vector3, normal: Vector3, tam: Vector3 = Vector3.ONE, modo: String = "dividir") -> Dictionary:
	if normal.length() < 0.000001:
		return _erro("O plano do corte não tem direção")
	var n := normal.normalized()
	var eps := 0.00005
	var r := _copia(m)
	var pts := _pontos(m)
	var lado: Array = []
	for p in pts:
		var d := n.dot(p * tam - ponto)
		lado.append(0 if absf(d) <= eps else (1 if d > 0.0 else -1))
	var cruza := {}   # chave da aresta → vértice novo
	var sem_corte := true
	for s in lado:
		if s != 0:
			sem_corte = false
	if sem_corte:
		return _erro("O plano coincide com uma face da malha")
	var no_plano := {}
	for i in lado.size():
		if lado[i] == 0:
			no_plano[i] = true
	var novas_faces: Array = []
	var divididas := 0
	for f in m["f"]:
		# Percurso da face com os vértices novos nas arestas que cruzam o plano.
		var seq: Array = []
		for k in f.size():
			var a: int = f[k]
			var b: int = f[(k + 1) % f.size()]
			seq.append(a)
			if lado[a] * lado[b] < 0:
				var ch := _chave(a, b)
				if not cruza.has(ch):
					var da := n.dot(pts[a] * tam - ponto)
					var db := n.dot(pts[b] * tam - ponto)
					var t := da / (da - db)
					var q: Vector3 = pts[a].lerp(pts[b], t)
					r["v"].append([q.x, q.y, q.z])
					cruza[ch] = r["v"].size() - 1
					lado.append(0)
					no_plano[cruza[ch]] = true
				seq.append(cruza[ch])
		var cortes: Array = []
		for k in seq.size():
			if no_plano.has(seq[k]):
				cortes.append(k)
		if cortes.size() == 2 and cortes[1] - cortes[0] > 1 and cortes[0] + seq.size() - cortes[1] > 1:
			var pa: Array = seq.slice(cortes[0], cortes[1] + 1)
			var pb: Array = seq.slice(cortes[1]) + seq.slice(0, cortes[0] + 1)
			novas_faces.append(pa)
			novas_faces.append(pb)
			divididas += 1
		else:
			novas_faces.append(seq)
	if divididas == 0 and cruza.is_empty():
		return _erro("O plano não corta a malha")
	var saida: Array = []
	for f in novas_faces:
		var frente := false
		var tras := false
		for v in f:
			var s: int = lado[v] if int(v) < lado.size() else 0
			if s > 0:
				frente = true
			elif s < 0:
				tras = true
		if modo == "positivo" and tras and not frente:
			continue
		if modo == "negativo" and frente and not tras:
			continue
		saida.append(f)
	if saida.is_empty():
		return _erro("O corte apagaria toda a malha")
	r["f"] = saida
	var cx := _compactar_mapa(r)
	var res: Dictionary = cx["malha"]
	var novos_f: Array = []
	for i in no_plano:
		if cx["mapa"].has(i):
			novos_f.append(cx["mapa"][i])
	res["novos"] = novos_f
	res["faces"] = []
	if modo != "dividir":
		var tampa := preencher(res, novos_f)
		if not tampa.has("erro"):
			res = tampa
			res["novos"] = novos_f
			res["faces"] = tampa["novas"]
	return res


## Ponte (Bridge): liga dois laços (ou dois caminhos) de borda com uma faixa de quadrados.
## Com `faces`, apaga essas faces antes e liga os dois buracos que ficam. Com `arestas`, elas
## precisam ser borda (uma face só). `torcao` gira a ligação de um laço fechado.
static func ponte(m: Dictionary, faces: Array, arestas: Array, torcao: int = 0) -> Dictionary:
	return ponte_loops(m, faces, arestas, {"torcao": torcao})


const PONTE_FORMAS := ["liso", "esfera", "raiz", "quadrado", "agudo"]


## O desenho do perfil (0 nas pontas, 1 no meio) para `t` de 0 a 1.
static func _forma_perfil(forma: String, t: float) -> float:
	match forma:
		"esfera":
			return sqrt(maxf(4.0 * t * (1.0 - t), 0.0))
		"raiz":
			return sqrt(maxf(sin(PI * t), 0.0))
		"quadrado":
			return pow(sin(PI * t), 2.0)
		"agudo":
			return 1.0 - absf(2.0 * t - 1.0)
		_:
			return sin(PI * t)


## Bridge Edge Loops do Blender: liga dois laços (ou caminhos) de borda, de tamanhos iguais ou DIFERENTES (os
## quadrados viram triângulos onde um lado tem mais vértices), com as opções:
##   modo "reto" (linear), "suave" (curva Hermite que sai e chega na direção das faces vizinhas) ou
##   "escada" (degraus entre um laço e o outro, sem torção: todo piso (tread) fica horizontal e todo espelho (riser)
##   vertical no eixo Y do bloco; a altura total, de cada coluna, é dividida por igual; o primeiro piso começa no topo
##   da face de baixo e o último espelho termina no topo da face de cima; larguras diferentes afunilam com as
##   laterais retas);
##   cortes: anéis intermediários (em "escada" é o número de DEGRAUS, no mínimo 1);
##   torcao: gira a ligação; suavidade: força da curva ("suave", 0 a 2); perfil: estufa (+) ou afunda (-) o meio
##   (fator de -2 a 2, relativo à distância) com a `forma` ("liso", "esfera", "raiz", "quadrado", "agudo") e a
##   `dir` da curva: "radial" (para fora do eixo que liga os laços, como o Bridge do Blender) ou "cima" (para cima:
##   arco de ponte, abóbada);
##   altura: altura do degrau em metros em "escada" (0 = os degraus dividem o espaço por igual); invertido:
##   o degrau começa pelo tread; tam: tamanho do bloco em metros (as medidas dos degraus e do perfil).
## Devolve a malha e "novas" (índices das faces criadas).
static func ponte_loops(m: Dictionary, faces: Array, arestas: Array, opc: Dictionary = {}) -> Dictionary:
	var torcao := int(opc.get("torcao", 0))
	var modo := str(opc.get("modo", "reto"))
	var cortes := clampi(int(opc.get("cortes", 0)), 0, 64)
	var suav := clampf(float(opc.get("suavidade", 1.0)), 0.0, 2.0)
	var perfil := clampf(float(opc.get("perfil", 0.0)), -2.0, 2.0)
	var forma := str(opc.get("forma", "liso"))
	var dir_curva := str(opc.get("dir", "radial"))
	var altura := maxf(0.0, float(opc.get("altura", 0.0)))
	var invertido := bool(opc.get("invertido", false))
	var tam: Vector3 = opc.get("tam", Vector3.ONE)
	var r := {"v": m["v"].duplicate(true), "f": []}
	var fora := {}
	for fi in faces:
		fora[int(fi)] = true
	var vs_fora := {}
	for fi in m["f"].size():
		if fora.has(fi):
			for v in m["f"][fi]:
				vs_fora[int(v)] = true
		else:
			r["f"].append(m["f"][fi].duplicate())
	var cand: Array = []
	var por_aresta := _faces_por_aresta(r)
	if not fora.is_empty():
		for ch in por_aresta:
			var p0: int = ch >> 24
			var p1: int = ch & 0xFFFFFF
			if por_aresta[ch].size() == 1 and vs_fora.has(p0) and vs_fora.has(p1):
				cand.append([p0, p1])
	else:
		for e in arestas:
			var ch := _chave(int(e[0]), int(e[1]))
			if not por_aresta.has(ch) or por_aresta[ch].size() != 1:
				return _erro("A ponte liga arestas de borda (de um buraco): apague as faces antes, ou escolha as faces")
			cand.append([int(e[0]), int(e[1])])
	var c := ciclos(cand)
	var lacos: Array = []
	var fechado := true
	if c["fechados"].size() == 2 and c["caminhos"].is_empty():
		lacos = c["fechados"]
	elif c["caminhos"].size() == 2 and c["fechados"].is_empty():
		lacos = c["caminhos"]
		fechado = false
	else:
		var n_lacos: int = c["fechados"].size() + c["caminhos"].size()
		if n_lacos == 1 and fora.size() >= 2 and _faces_se_tocam(m, faces):
			return _erro("Essas faces se tocam (dividem uma aresta) e formam um laço só. A ponte liga faces separadas: escolha faces afastadas uma da outra, ou feche o vão com F (preencher) nas arestas de borda")
		return _erro("A ponte precisa de exatamente dois laços (ou dois caminhos) de borda; achei %d" % n_lacos)
	var usada := {}
	var face_de := {}
	for fi in r["f"].size():
		var f: Array = r["f"][fi]
		for k in f.size():
			var ch2 := "%d_%d" % [f[k], f[(k + 1) % f.size()]]
			usada[ch2] = true
			face_de[ch2] = fi
	# Cada laço no sentido em que a face vizinha o usa.
	for i in 2:
		var l: Array = lacos[i]
		if not usada.has("%d_%d" % [l[0], l[1]]):
			if usada.has("%d_%d" % [l[1], l[0]]):
				l.reverse()
			else:
				return _erro("Não achei a face vizinha de uma das bordas")
	var a: Array = lacos[0]
	var b: Array = lacos[1]
	var na := a.size()
	var nb := b.size()
	var pm := PackedVector3Array()
	for q in _pontos(m):
		pm.append(q * tam)
	# O laço b no sentido contrário ao de a, girado até o par mais perto (e pela torção).
	var bp: Array = []
	if na == nb:
		var k_certo := na - 1
		if fechado:
			var melhor := INF
			for k in na:
				var soma := 0.0
				for i in na:
					soma += pm[a[i]].distance_to(pm[b[(k - i + na) % na]])
				if soma < melhor:
					melhor = soma
					k_certo = k
			k_certo = (k_certo + torcao % na + na) % na
		for i in na:
			bp.append(b[((k_certo - i) % na + na) % na])
	else:
		var br := b.duplicate()
		br.reverse()
		var s0 := 0
		if fechado:
			var dmin := INF
			for j in nb:
				var dd := pm[a[0]].distance_to(pm[br[j]])
				if dd < dmin:
					dmin = dd
					s0 = j
			s0 = ((s0 - torcao) % nb + nb) % nb
		for j in nb:
			bp.append(br[(j + s0) % nb])
	if r["v"].size() > MAX_VERTICES:
		return _erro("A malha ficaria com vértices demais")
	# As colunas: pares (vértice de a, vértice de bp) lado a lado; com tamanhos diferentes um lado repete.
	var cols: Array = []
	if na == nb:
		for i in na:
			cols.append([i, i])
	else:
		var fa := _fracoes_laco(pm, a, fechado)
		var fb := _fracoes_laco(pm, bp, fechado)
		var i := 0
		var j := 0
		cols.append([0, 0])
		var fim_a: int = na if fechado else na - 1
		var fim_b: int = nb if fechado else nb - 1
		while i < fim_a or j < fim_b:
			var sobe_a := false
			var sobe_b := false
			if i >= fim_a:
				sobe_b = true
			elif j >= fim_b:
				sobe_a = true
			else:
				var da: float = fa[i + 1]
				var db: float = fb[j + 1]
				if absf(da - db) < 0.0005:
					sobe_a = true
					sobe_b = true
				elif da < db:
					sobe_a = true
				else:
					sobe_b = true
			i += 1 if sobe_a else 0
			j += 1 if sobe_b else 0
			if fechado and i >= fim_a and j >= fim_b:
				break
			cols.append([i % na, j % nb])
	var n_col := cols.size()
	# Eixo e centros: a ligação entre os dois laços.
	var ca := Vector3.ZERO
	for v in a:
		ca += pm[v]
	ca /= na
	var cb := Vector3.ZERO
	for v in bp:
		cb += pm[v]
	cb /= nb
	var eixo := (cb - ca).normalized() if ca.distance_to(cb) > 0.00001 else Vector3.UP
	# Os anéis intermediários.
	var aneis: Array = []
	var n_deg := maxi(cortes, 1)
	var sobe := cb.y >= ca.y   # o laço b é o de cima
	if modo == "escada":
		var dy_total := absf(cb.y - ca.y)
		if altura > 0.0:
			n_deg = clampi(int(round(dy_total / altura)), 1, 64)
		# Sem diferença de altura (só anéis na horizontal) ou sem distância na horizontal (um em cima do outro):
		# não há degrau para fazer, a ponte vira reta com o mesmo número de partes.
		var hor_max := 0.0
		for cc in cols:
			var dd: Vector3 = pm[bp[cc[1]]] - pm[a[cc[0]]]
			hor_max = maxf(hor_max, Vector2(dd.x, dd.z).length())
		if dy_total < 0.0001 or hor_max < 0.0001:
			modo = "reto"
			cortes = n_deg - 1
	if modo == "escada":
		# Do laço de baixo para o de cima o primeiro passo é o piso; visto do laço a, quando a é o de cima, o
		# primeiro passo é um espelho. `invertido` troca o começo.
		var espelho_primeiro := invertido != (not sobe)
		for kk in range(1, n_deg + 1):
			var f1 := float(kk) / n_deg
			var f0 := float(kk - 1) / n_deg
			if espelho_primeiro:
				aneis.append({"s": f1, "r": f0})
			else:
				aneis.append({"s": f0, "r": f1})
			if kk < n_deg:
				aneis.append({"s": f1, "r": f1})
	else:
		for k in range(1, cortes + 1):
			aneis.append({"t": float(k) / (cortes + 1)})
	var n_an := aneis.size()
	# Direções de saída de cada laço (para o modo suave): da face vizinha para a borda.
	var dir_a: Array = []
	var dir_b: Array = []
	if modo == "suave" and n_an > 0:
		dir_a = _direcoes_borda(pm, r["f"], a, fechado, face_de)
		dir_b = _direcoes_borda(pm, r["f"], bp, fechado, face_de)
	var idx: Array = []   # idx[c][k]: vértice da coluna c no anel k (0 = laço a, n_an + 1 = laço b)
	for ci in n_col:
		var ia: int = cols[ci][0]
		var jb: int = cols[ci][1]
		var va: int = a[ia]
		var vb: int = bp[jb]
		var pa := pm[va]
		var pb := pm[vb]
		var linha: Array = [va]
		var dist := pa.distance_to(pb)
		var meio := (pa + pb) * 0.5
		var fora_v := (meio - ca) - eixo * (meio - ca).dot(eixo)
		fora_v = fora_v.normalized() if fora_v.length() > 0.00001 else Vector3.ZERO
		if dir_curva == "cima":
			fora_v = Vector3.UP
		for an in aneis:
			var q: Vector3
			if modo == "escada":
				var dd2 := pb - pa
				q = pa + Vector3(dd2.x, 0.0, dd2.z) * float(an["r"]) + Vector3.UP * (dd2.y * float(an["s"]))
			else:
				var tt: float = an["t"]
				q = pa.lerp(pb, tt)
				if modo == "suave":
					var t0: Vector3 = dir_a[ia] * dist * suav
					var t1: Vector3 = -dir_b[jb] * dist * suav
					var t2 := tt * tt
					var t3 := t2 * tt
					var h := (2.0 * t3 - 3.0 * t2 + 1.0) * pa + (t3 - 2.0 * t2 + tt) * t0 + (-2.0 * t3 + 3.0 * t2) * pb + (t3 - t2) * t1
					q = q.lerp(h, minf(suav, 1.0))
				if absf(perfil) > 0.0001:
					q += fora_v * (perfil * _forma_perfil(forma, tt) * dist * 0.5)
			var qn := q / tam
			r["v"].append([qn.x, qn.y, qn.z])
			linha.append(r["v"].size() - 1)
		linha.append(vb)
		idx.append(linha)
	if r["v"].size() > MAX_VERTICES:
		return _erro("A malha ficaria com vértices demais")
	var base: int = r["f"].size()
	var quadros: int = n_col if fechado else n_col - 1
	for ci in quadros:
		var cj := (ci + 1) % n_col
		for k in n_an + 1:
			var poli: Array = []
			for v in [idx[cj][k], idx[ci][k], idx[ci][k + 1], idx[cj][k + 1]]:
				if poli.is_empty() or poli[poli.size() - 1] != v:
					poli.append(v)
			if poli.size() > 1 and poli[0] == poli[poli.size() - 1]:
				poli.pop_back()
			if poli.size() >= 3:
				r["f"].append(poli)
	var novas := range(base, r["f"].size())
	r = compactar(r)
	r["novas"] = novas
	return r


## Duas das faces dadas dividem uma aresta?
static func _faces_se_tocam(m: Dictionary, faces: Array) -> bool:
	var vistas := {}
	for fi in faces:
		var f: Array = m["f"][int(fi)]
		for k in f.size():
			var ch := _chave(int(f[k]), int(f[(k + 1) % f.size()]))
			if vistas.has(ch):
				return true
			vistas[ch] = true
	return false


## Fração do comprimento acumulado em cada vértice do laço (0 … 1; fechado tem um a mais, o 1 do fim).
static func _fracoes_laco(pm: PackedVector3Array, l: Array, fechado: bool) -> Array:
	var n := l.size()
	var ac: Array = [0.0]
	var total := 0.0
	var passos := n if fechado else n - 1
	for i in passos:
		total += pm[l[i]].distance_to(pm[l[(i + 1) % n]])
		ac.append(total)
	var fr: Array = []
	for x in ac:
		fr.append(float(x) / total if total > 0.0 else 0.0)
	return fr


## Para cada vértice do laço, a direção que sai da face vizinha em direção à borda (e além dela): é por onde
## a ponte suave sai. A média das duas arestas ao lado do vértice.
static func _direcoes_borda(pm: PackedVector3Array, faces: Array, l: Array, fechado: bool, face_de: Dictionary) -> Array:
	var n := l.size()
	var por_aresta: Array = []
	var passos := n if fechado else n - 1
	for i in passos:
		var v0: int = l[i]
		var v1: int = l[(i + 1) % n]
		var fi: int = face_de.get("%d_%d" % [v0, v1], -1)
		var d := Vector3.ZERO
		if fi >= 0:
			var cen := Vector3.ZERO
			for v in faces[fi]:
				cen += pm[v]
			cen /= faces[fi].size()
			var ar := (pm[v1] - pm[v0]).normalized()
			var mid := (pm[v0] + pm[v1]) * 0.5
			d = mid - cen
			d -= ar * d.dot(ar)
			d = d.normalized() if d.length() > 0.00001 else Vector3.ZERO
		por_aresta.append(d)
	var res: Array = []
	for i in n:
		var d := Vector3.ZERO
		if fechado:
			d = por_aresta[(i - 1 + n) % n] + por_aresta[i]
		else:
			if i > 0:
				d += por_aresta[i - 1]
			if i < n - 1:
				d += por_aresta[i]
		res.append(d.normalized() if d.length() > 0.00001 else Vector3.ZERO)
	return res


static func compactar(m: Dictionary) -> Dictionary:
	return _compactar_mapa(m)["malha"]


## Como `compactar`, mas devolve também de onde veio cada vértice: {"malha", "mapa": {antigo: novo}}.
static func _compactar_mapa(m: Dictionary) -> Dictionary:
	var usados := {}
	for f in m["f"]:
		for i in f:
			usados[int(i)] = true
	var novo := {"v": [], "f": []}
	var mapa := {}
	for i in m["v"].size():
		if usados.has(i):
			mapa[i] = novo["v"].size()
			novo["v"].append(m["v"][i])
	for f in m["f"]:
		var g: Array = []
		for i in f:
			g.append(mapa[int(i)])
		novo["f"].append(g)
	return {"malha": novo, "mapa": mapa}


## Funde vértices (M). Modos: "centro" (todos num só, na média), "primeiro" / "ultimo" (na posição
## do primeiro/último da lista), "colapsar" (cada grupo ligado por arestas vira um vértice no seu
## centro) e "distancia" (os que estão a `limite` metros ou menos uns dos outros; `tam` converte).
## Faces que ficam com menos de 3 vértices somem. Devolve a malha e "vertices" (índices novos).
static func fundir(m: Dictionary, vertices: Array, modo: String, tam: Vector3 = Vector3.ONE, limite: float = 0.001) -> Dictionary:
	var sel: Array = []
	for v in vertices:
		if int(v) >= 0 and int(v) < m["v"].size() and not sel.has(int(v)):
			sel.append(int(v))
	if modo != "distancia" and sel.size() < 2:
		return _erro("Escolha 2 ou mais vértices para fundir")
	if modo == "distancia" and sel.is_empty():
		sel = range(m["v"].size())
	var pts := _pontos(m)
	var destino := {}   # vértice → vértice que o representa
	var posicao := {}   # representante → posição final
	match modo:
		"centro", "primeiro", "ultimo":
			var rep: int = sel[0] if modo != "ultimo" else sel[sel.size() - 1]
			var c := Vector3.ZERO
			for v in sel:
				c += pts[v]
				destino[v] = rep
			posicao[rep] = c / sel.size() if modo == "centro" else pts[rep]
		"colapsar":
			var viz := {}
			for e in arestas(m):
				if sel.has(e[0]) and sel.has(e[1]):
					if not viz.has(e[0]):
						viz[e[0]] = []
					if not viz.has(e[1]):
						viz[e[1]] = []
					viz[e[0]].append(e[1])
					viz[e[1]].append(e[0])
			var visto := {}
			for ini in sel:
				if visto.has(ini) or not viz.has(ini):
					continue
				var grupo: Array = []
				var pilha: Array = [ini]
				visto[ini] = true
				while not pilha.is_empty():
					var v: int = pilha.pop_back()
					grupo.append(v)
					for w in viz[v]:
						if not visto.has(w):
							visto[w] = true
							pilha.append(w)
				var c := Vector3.ZERO
				for v in grupo:
					c += pts[v]
					destino[v] = ini
				posicao[ini] = c / grupo.size()
		"distancia":
			# Cada vértice da lista contra todos os outros da malha (a lista vazia já virou "todos").
			var pai := {}
			var na_lista := {}
			for v in sel:
				na_lista[v] = true
			var achar := func(x: int) -> int:
				if not pai.has(x):
					pai[x] = x
				while pai[x] != x:
					pai[x] = pai[pai[x]]
					x = pai[x]
				return x
			var escala_pts: Array = []
			for q in pts:
				escala_pts.append(q * tam)
			for i in sel:
				for j in escala_pts.size():
					if j == i or (na_lista.has(j) and j < i):
						continue
					if escala_pts[i].distance_to(escala_pts[j]) <= limite:
						var ra: int = achar.call(i)
						var rb: int = achar.call(j)
						if ra != rb:
							pai[maxi(ra, rb)] = mini(ra, rb)
			var grupos := {}
			for v in pai.keys():
				var rz: int = achar.call(v)
				if not grupos.has(rz):
					grupos[rz] = []
				grupos[rz].append(v)
			for rz in grupos:
				if grupos[rz].size() < 2:
					continue
				var c := Vector3.ZERO
				for v in grupos[rz]:
					c += pts[v]
					destino[v] = rz
				posicao[rz] = c / grupos[rz].size()
		_:
			return _erro("Modo de fusão desconhecido: %s" % modo)
	if destino.is_empty():
		return _erro("Nenhum vértice para fundir")
	var r := _copia(m)
	for rep in posicao:
		var p: Vector3 = posicao[rep]
		r["v"][rep] = [p.x, p.y, p.z]
	var faces: Array = []
	for f in m["f"]:
		var g: Array = []
		for i in f:
			var d: int = destino.get(int(i), int(i))
			if g.is_empty() or g[g.size() - 1] != d:
				g.append(d)
		while g.size() > 1 and g[0] == g[g.size() - 1]:
			g.pop_back()
		# Vértice repetido no meio (a face se dobraria): fica só com o laço sem repetir.
		var unica: Array = []
		for d in g:
			if not unica.has(d):
				unica.append(d)
		if unica.size() >= 3 and unica.size() == g.size():
			faces.append(g)
	if faces.is_empty():
		return _erro("A fusão apagaria todas as faces")
	r["f"] = faces
	var c2 := _compactar_mapa(r)
	var saida: Dictionary = c2["malha"]
	var novos: Array = []
	for rep in posicao:
		if c2["mapa"].has(rep):
			novos.append(c2["mapa"][rep])
	saida["vertices"] = novos
	saida["juntados"] = destino.size() - posicao.size()
	return saida


## Combina faces (dissolve): cada grupo de faces vizinhas, ligadas por `faces` escolhidas ou por
## `arestas` ([[a, b]…] com uma face de cada lado), vira uma face só, sem as arestas de dentro.
## O grupo precisa ter uma borda só (sem buraco). Devolve "faces" (os índices das faces novas).
static func combinar(m: Dictionary, faces: Array, arestas: Array, limpar: bool = false) -> Dictionary:
	var por_aresta := _faces_por_aresta(m)
	var pai := {}
	var achar := func(x: int) -> int:
		while pai[x] != x:
			pai[x] = pai[pai[x]]
			x = pai[x]
		return x
	var envolvidas := {}
	for fi in faces:
		envolvidas[int(fi)] = true
	for e in arestas:
		var ch := _chave(int(e[0]), int(e[1]))
		if por_aresta.has(ch) and por_aresta[ch].size() == 2:
			envolvidas[por_aresta[ch][0]] = true
			envolvidas[por_aresta[ch][1]] = true
	for fi in envolvidas:
		pai[fi] = fi
	var uniu := func(a: int, b: int) -> void:
		var ra: int = achar.call(a)
		var rb: int = achar.call(b)
		if ra != rb:
			pai[maxi(ra, rb)] = mini(ra, rb)
	for ch in por_aresta:
		var lf: Array = por_aresta[ch]
		if lf.size() != 2:
			continue
		var escolhida := arestas.any(func(e): return _chave(int(e[0]), int(e[1])) == ch)
		if escolhida or (envolvidas.has(lf[0]) and envolvidas.has(lf[1]) and faces.has(lf[0]) and faces.has(lf[1])):
			uniu.call(lf[0], lf[1])
	var grupos := {}
	for fi in envolvidas:
		var rz: int = achar.call(fi)
		if not grupos.has(rz):
			grupos[rz] = []
		grupos[rz].append(fi)
	var a_combinar := {}   # primeira face do grupo → polígono novo
	var some := {}
	for rz in grupos:
		var g: Array = grupos[rz]
		if g.size() < 2:
			continue
		var usadas := {}
		for fi in g:
			var f: Array = m["f"][fi]
			for k in f.size():
				usadas["%d_%d" % [f[k], f[(k + 1) % f.size()]]] = true
		var proximo := {}
		var conta := 0
		for ch in usadas:
			var p: PackedStringArray = ch.split("_")
			if usadas.has("%s_%s" % [p[1], p[0]]):
				continue
			if proximo.has(int(p[0])):
				return _erro("As faces escolhidas se tocam por um vértice só ou têm buraco: escolha uma região sem buraco")
			proximo[int(p[0])] = int(p[1])
			conta += 1
		if conta < 3:
			return _erro("Essas faces não deixam uma borda para a face combinada")
		var ini: int = proximo.keys()[0]
		var poli: Array = [ini]
		var cur: int = proximo[ini]
		while cur != ini and poli.size() <= conta:
			poli.append(cur)
			if not proximo.has(cur):
				return _erro("A borda das faces escolhidas não fecha")
			cur = proximo[cur]
		if poli.size() != conta:
			return _erro("As faces escolhidas têm mais de uma borda (buraco): escolha uma região sem buraco")
		g.sort()
		a_combinar[g[0]] = poli
		for k in range(1, g.size()):
			some[g[k]] = true
	if a_combinar.is_empty():
		return _erro("Escolha duas ou mais faces vizinhas (ou a aresta entre elas)")
	var r := {"v": m["v"].duplicate(true), "f": []}
	var novas: Array = []
	for fi in m["f"].size():
		if some.has(fi):
			continue
		if a_combinar.has(fi):
			novas.append(r["f"].size())
			r["f"].append(a_combinar[fi])
		else:
			r["f"].append(m["f"][fi].duplicate())
	var juntas: Array = novas.map(func(k): return r["f"][k])
	if limpar:   # dissolver faces: o que só ligava as faces juntadas (ficou com duas arestas) também sai
		var antes := _graus(m["f"])
		_limpar_sobras(r["f"], r["v"], antes.keys().filter(func(v): return int(antes[v]) >= 3), false)   # sem mudar a forma
		novas = juntas.map(func(f): return _achar_face(r["f"], f))
	r = compactar(r)
	r["faces"] = novas
	return r


## Dissolver, como a pessoa espera (não como o do Blender, que só junta faces):
##   vértices e arestas: os vértices saem (os de uma aresta, os dois) e os vizinhos se reconectam: cada face em volta
##   perde o vértice, e o buraco que sobra vira uma face nova (várias, em triângulos, se não ficar plana). Um canto do
##   cubo vira um corte triangular; a aresta de cima da frente do cubo vira uma rampa (cunha de 6 vértices). Um vértice no
##   meio de uma linha só sai do contorno das faces. O vértice que não dá para tirar sem estragar a malha (o buraco não
##   fecha numa volta só) fica, e conta em "ignorados";
##   faces: cada grupo de faces vizinhas escolhidas vira uma face só (como `combinar`).
## Devolve a malha nova mais "faces" (as que nasceram do dissolve), "dissolvidos" (quantos vértices saíram) e
## "ignorados" (vértices que ficaram ou arestas de borda, com uma face só), ou {"erro"}.
static func dissolver(m: Dictionary, vertices: Array, arestas: Array, faces: Array) -> Dictionary:
	var por_aresta := _faces_por_aresta(m)
	var ignorados := 0
	var alvo: Array = []      # vértices que saem (cantos que viram rampa e os vértices escolhidos)
	var juntar: Array = []    # arestas que só juntam as duas faces (o dissolve do Blender)
	for e in arestas:
		var ch := _chave(int(e[0]), int(e[1]))
		if not (por_aresta.has(ch) and por_aresta[ch].size() == 2):
			ignorados += 1
			continue
		if _aresta_de_rampa(m, int(e[0]), int(e[1]), por_aresta):
			for v in [int(e[0]), int(e[1])]:
				if not alvo.has(v):
					alvo.append(v)
		else:
			juntar.append([int(e[0]), int(e[1])])
	for v in vertices:
		if int(v) >= 0 and int(v) < m["v"].size() and not alvo.has(int(v)):
			alvo.append(int(v))
	if alvo.is_empty() and juntar.is_empty():
		if faces.size() < 2:
			return _erro("Nada para dissolver: escolha vértices, arestas (com uma face de cada lado) ou 2 ou mais faces vizinhas")
		var rf := combinar({"v": m["v"].duplicate(true), "f": m["f"].duplicate(true)}, faces, [], true)
		if rf.has("erro"):
			return rf
		rf["dissolvidos"] = 0
		rf["ignorados"] = ignorados
		return rf
	var lista: Array = []
	for f in m["f"]:
		lista.append((f as Array).duplicate())
	var pontos: Array = m["v"]
	var tirados := 0
	var marcadas: Array = []   # as faces que nasceram (para a seleção)
	if not alvo.is_empty():
		var res := _tirar_vertices(lista, pontos, alvo)
		tirados = alvo.size()
		if not res.is_empty() and _estragou(lista, res["f"]):
			# Os escolhidos fecham um anel (as quinas de uma borda): tampar os dois lados achataria a peça. Aí o
			# que se dissolve são as arestas entre eles, e os vértices saem na limpeza das sobras.
			var entre: Array = []
			for ch in por_aresta:
				var par: Array = [int(ch) >> 24, int(ch) & 0xFFFFFF]
				if alvo.has(par[0]) and alvo.has(par[1]) and por_aresta[ch].size() == 2 and not _aresta_de_rampa(m, par[0], par[1], por_aresta):
					entre.append(par)
			if not entre.is_empty():
				juntar.append_array(entre)
				res = {"f": lista, "novas": 0}
				tirados = 0
			else:
				res = {}
		if res.is_empty():
			# Tudo junto não fechou: um vértice por vez, e os que não dão ficam.
			tirados = 0
			var atual: Array = lista
			var n_novas := 0
			for v in alvo:
				var um := _tirar_vertices(atual, pontos, [v])
				if um.is_empty() or _estragou(atual, um["f"]):
					ignorados += 1
					continue
				atual = um["f"]
				tirados += 1
				n_novas = int(um["novas"])   # os índices mudam a cada passo: vale a seleção do último
			if tirados == 0:
				if juntar.is_empty():
					return _erro("Não deu para dissolver: o buraco não fecha numa face só")
			else:
				res = {"f": atual, "novas": n_novas}
		if tirados > 0:
			lista = res["f"]
			for k in range(lista.size() - int(res["novas"]), lista.size()):
				marcadas.append(lista[k])
	var juntadas := 0
	for e in juntar:
		var nova := _juntar_aresta(lista, pontos, int(e[0]), int(e[1]))
		if nova.is_empty():
			ignorados += 1
		else:
			juntadas += 1
			marcadas.append(nova)
	if tirados == 0 and juntadas == 0:
		return _erro("Não deu para dissolver: nada se juntou nem se tirou")
	# Quem tinha três ou mais arestas e ficou com duas não é mais quina de nada: sai também (como no Blender).
	var antes_g := _graus(m["f"])
	_limpar_sobras(lista, pontos, antes_g.keys().filter(func(v): return int(antes_g[v]) >= 3))
	var ficaram := _graus(lista)
	tirados = maxi(tirados, alvo.filter(func(v): return not ficaram.has(v)).size())
	var r := compactar({"v": pontos.duplicate(true), "f": lista})
	var novas: Array = []
	for fa in marcadas:
		var k := _achar_face(lista, fa)
		if k >= 0:
			novas.append(k)
	r["faces"] = novas
	r["dissolvidos"] = tirados
	r["juntadas"] = juntadas
	r["ignorados"] = ignorados
	return r


## Tirar vértices deu errado: sobraram duas faces nos mesmos cantos (casca sem volume) ou a peça se partiu.
static func _estragou(antes: Array, depois: Array) -> bool:
	var vistas := {}
	for f in depois:
		var k: Array = (f as Array).map(func(x): return int(x))
		k.sort()
		if vistas.has(str(k)):
			return true
		vistas[str(k)] = true
	return _pedacos(depois) > _pedacos(antes)


static func _pedacos(faces: Array) -> int:
	var pai := {}
	var achar := func(x: int) -> int:
		while pai[x] != x:
			pai[x] = pai[pai[x]]
			x = pai[x]
		return x
	for f in faces:
		for v in f:
			if not pai.has(int(v)):
				pai[int(v)] = int(v)
		for v in f:
			pai[achar.call(int(v))] = achar.call(int(f[0]))
	var raizes := {}
	for v in pai:
		raizes[achar.call(v)] = true
	return raizes.size()


static func _achar_face(lista: Array, f: Array) -> int:
	for i in lista.size():
		if lista[i] == f:
			return i
	return -1


## Normal (Newell, sem normalizar) e centro de uma face.
static func _normal_centro(f: Array, pontos: Array) -> Array:
	var nm := Vector3.ZERO
	var c := Vector3.ZERO
	for i in f.size():
		var a := CMMapa.v3(pontos[f[i]])
		var b := CMMapa.v3(pontos[f[(i + 1) % f.size()]])
		nm += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
		c += a
	return [nm.normalized(), c / maxf(f.size(), 1)]


## A aresta (a, b) é um canto convexo isolado, que o dissolve vira rampa? Só quando as duas faces não são (quase)
## coplanares, o canto é convexo e os dois vértices são cantos de três faces (o canto do cubo). Qualquer outra aresta
## (no meio de uma parede, entre faces coplanares, côncava, num vértice com mais faces) só junta as duas faces.
static func _aresta_de_rampa(m: Dictionary, a: int, b: int, por_aresta: Dictionary) -> bool:
	var lf: Array = por_aresta[_chave(a, b)]
	var fa: Array = m["f"][lf[0]]
	var fb: Array = m["f"][lf[1]]
	var na := _normal_centro(fa, m["v"])
	var nb := _normal_centro(fb, m["v"])
	if (na[0] as Vector3).dot(nb[0]) > 0.985:
		return false   # coplanares: só junta
	var pa := CMMapa.v3(m["v"][a])
	if ((nb[1] as Vector3) - pa).dot(na[0]) > -0.0001 or ((na[1] as Vector3) - pa).dot(nb[0]) > -0.0001:
		return false   # côncavo
	for v in [a, b]:
		var n := 0
		for f in m["f"]:
			if (f as Array).has(v):
				n += 1
		if n != 3:
			return false
	return true


## Junta as duas faces da aresta (a, b) em uma só (sem a aresta) e tira os vértices da ponta que ficaram só numa
## linha reta (dois vizinhos, alinhados). `lista` muda no lugar. Devolve a face nova, ou [] se não deu (as faces se
## tocam em mais de uma aresta ou a face ficaria com um vértice repetido).
static func _juntar_aresta(lista: Array, pontos: Array, a: int, b: int) -> Array:
	var ia := -1
	var ib := -1
	for i in lista.size():
		var f: Array = lista[i]
		var k := f.find(a)
		if k < 0:
			continue
		if f[(k + 1) % f.size()] == b:
			ia = i
		elif f[(k - 1 + f.size()) % f.size()] == b:
			ib = i
	if ia < 0 or ib < 0 or ia == ib:
		return []
	var fa: Array = lista[ia]
	var fb: Array = lista[ib]
	var ka := fa.find(b)
	var kb := fb.find(a)
	var junta: Array = []
	for j in fa.size():
		junta.append(fa[(ka + j) % fa.size()])   # b ... a
	for j in range(1, fb.size() - 1):
		junta.append(fb[(kb + j) % fb.size()])   # o que há entre a e b em fb
	var vistos := {}
	for v in junta:
		if vistos.has(v):
			return []
		vistos[v] = true
	if junta.size() < 3:
		return []
	lista[ia] = junta
	lista.remove_at(ib)
	return junta


## Quantas arestas chegam em cada vértice: {vértice: vizinhos distintos}.
static func _graus(faces: Array) -> Dictionary:
	var viz := {}
	for f in faces:
		for k in f.size():
			var a := int(f[k])
			var b := int(f[(k + 1) % f.size()])
			if not viz.has(a):
				viz[a] = {}
			if not viz.has(b):
				viz[b] = {}
			viz[a][b] = true
			viz[b][a] = true
	for v in viz:
		viz[v] = (viz[v] as Dictionary).size()
	return viz


## Quanto a face sai do próprio plano (no espaço do bloco): 0 = plana.
static func _torta(f: Array, pontos: Array) -> float:
	var nc := _normal_centro(f, pontos)
	var pior := 0.0
	for i in f:
		pior = maxf(pior, absf((nc[0] as Vector3).dot(CMMapa.v3(pontos[i]) - (nc[1] as Vector3))))
	return pior


## Tira das faces (no lugar) os `candidatos` que ficaram com só duas arestas: os em linha reta sempre; os que fazem
## um joelho só com `joelhos` e quando, sem eles, as faces ficam planas (a base chanfrada vira um tronco de pirâmide
## limpo; um canto que daria face torta fica, porque tirá-lo comeria matéria).
static func _limpar_sobras(lista: Array, pontos: Array, candidatos: Array, joelhos: bool = true) -> void:
	var graus := _graus(lista)
	var sobra: Array = candidatos.filter(func(v): return int(graus.get(int(v), 0)) == 2)
	for v in sobra.duplicate():
		var viz := {}
		for f in lista:
			var k := (f as Array).find(v)
			if k >= 0:
				viz[f[(k + 1) % f.size()]] = true
				viz[f[(k - 1 + f.size()) % f.size()]] = true
		if viz.size() != 2:
			continue
		var ks: Array = viz.keys()
		var p := CMMapa.v3(pontos[v])
		if (CMMapa.v3(pontos[ks[0]]) - p).normalized().dot((CMMapa.v3(pontos[ks[1]]) - p).normalized()) <= -0.999 \
				and _tirar_juntos(lista, pontos, [v], false):
			sobra.erase(v)
	# Os joelhos saem juntos, por grupo ligado pelas mesmas faces (um sozinho deixaria a face torta do mesmo jeito).
	while joelhos and not sobra.is_empty():
		var grupo: Array = [sobra.pop_back()]
		var i := 0
		while i < grupo.size():
			for f in lista:
				if (f as Array).has(grupo[i]):
					for o in sobra.duplicate():
						if (f as Array).has(o):
							grupo.append(o)
							sobra.erase(o)
			i += 1
		_tirar_juntos(lista, pontos, grupo, true)


## Tira `vs` de todas as faces se nenhuma fica com menos de 3 cantos, nenhuma aresta passa a ter duas faces no mesmo
## sentido e (com `conferir_plano`) todas as que mudam ficam planas. Devolve se tirou.
static func _tirar_juntos(lista: Array, pontos: Array, vs: Array, conferir_plano: bool) -> bool:
	var novas := {}
	var depois := 0.0
	for i in lista.size():
		var f: Array = lista[i]
		var g: Array = f.filter(func(x): return not vs.has(x))
		if g.size() == f.size():
			continue
		if g.size() < 3:
			return false
		novas[i] = g
		depois = maxf(depois, _torta(g, pontos))
	if novas.is_empty() or (conferir_plano and depois > 0.001):
		return false
	var usadas := {}
	for i in lista.size():
		var f: Array = novas.get(i, lista[i])
		for k in f.size():
			var e := Vector2i(int(f[k]), int(f[(k + 1) % f.size()]))
			if usadas.has(e):
				return false
			usadas[e] = true
	for i in novas:
		var f: Array = lista[i]
		for v in vs:
			f.erase(v)   # no lugar: quem guardou a face continua valendo
	return true


## Arestas "abertas" de uma lista de faces: as dirigidas (a, b) cuja oposta (b, a) não existe em nenhuma face.
static func _abertas(fs: Array) -> Dictionary:
	var todas := {}
	for f in fs:
		for k in f.size():
			todas[Vector2i(int(f[k]), int(f[(k + 1) % f.size()]))] = true
	var r := {}
	for e: Vector2i in todas:
		if not todas.has(Vector2i(e.y, e.x)):
			r[e] = true
	return r


## Tira `vs` das faces e fecha cada buraco novo com uma face (ou triângulos). {"f": faces, "novas": quantas faces novas
## (as últimas)} ou {} se algum buraco não fecha numa volta simples.
static func _tirar_vertices(faces: Array, pontos: Array, vs: Array) -> Dictionary:
	var antes := _abertas(faces)
	var sobra: Array = []
	for f in faces:
		var g: Array = []
		for i in f:
			if not vs.has(int(i)):
				g.append(int(i))
		if g.size() >= 3:
			sobra.append(g)
	var buracos := {}   # início da volta da face nova -> fins
	var n_buracos := 0
	for e: Vector2i in _abertas(sobra):
		if antes.has(e):
			continue
		# a face nova percorre (e.y -> e.x)
		if not buracos.has(e.y):
			buracos[e.y] = []
		buracos[e.y].append(e.x)
		n_buracos += 1
	var novas: Array = []
	while n_buracos > 0:
		var s0 := -1
		for k in buracos:
			if not (buracos[k] as Array).is_empty():
				s0 = int(k)
				break
		var laco: Array = [s0]
		var atual := s0
		while true:
			var opcoes: Array = buracos.get(atual, [])
			if opcoes.is_empty():
				return {}
			var t: int = opcoes.pop_back()
			n_buracos -= 1
			if t == s0:
				break
			if laco.has(t):
				return {}
			laco.append(t)
			atual = t
		if laco.size() < 3:
			return {}
		var fechado := _fechar_buraco(laco, pontos)
		if fechado.is_empty():
			return {}
		novas.append_array(fechado)
	var final: Array = sobra.duplicate()
	final.append_array(novas)
	# Confere: nenhuma aresta aberta nova.
	for e: Vector2i in _abertas(final):
		if not antes.has(e):
			return {}
	return {"f": final, "novas": novas.size()}


## A(s) face(s) que cobre(m) o contorno `laco` (índices, na ordem da volta): uma face só se for plana, senão triângulos.
static func _fechar_buraco(laco: Array, pontos: Array) -> Array:
	if laco.size() == 3:
		return [laco]
	var nm := Vector3.ZERO
	var c := Vector3.ZERO
	for i in laco.size():
		var a := CMMapa.v3(pontos[laco[i]])
		var b := CMMapa.v3(pontos[laco[(i + 1) % laco.size()]])
		nm += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
		c += a
	if nm.length() < 0.000001:
		return []
	nm = nm.normalized()
	c /= laco.size()
	var plana := true
	for i in laco:
		if absf((CMMapa.v3(pontos[i]) - c).dot(nm)) > 0.002:
			plana = false
	if plana:
		return [laco]
	var u := nm.cross(Vector3.UP if absf(nm.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := nm.cross(u)
	var p2 := PackedVector2Array()
	for i in laco:
		var d := CMMapa.v3(pontos[i]) - c
		p2.append(Vector2(d.dot(u), d.dot(w)))
	var tri := Geometry2D.triangulate_polygon(p2)
	var r: Array = []
	if tri.is_empty():
		for k in range(1, laco.size() - 1):
			r.append([laco[0], laco[k], laco[k + 1]])
		return r
	for k in range(0, tri.size(), 3):
		var t := [laco[tri[k]], laco[tri[k + 1]], laco[tri[k + 2]]]
		var a := CMMapa.v3(pontos[t[0]])
		var tn := (CMMapa.v3(pontos[t[1]]) - a).cross(CMMapa.v3(pontos[t[2]]) - a)
		if tn.dot(nm) < 0.0:
			t = [t[0], t[2], t[1]]
		r.append(t)
	return r


## Vizinho de `v` ao longo da face, que não é `exceto`.
static func _vizinho_fora(f: Array, v: int, exceto: int) -> int:
	var k := f.find(v)
	var prox: int = f[(k + 1) % f.size()]
	var ant: int = f[(k - 1 + f.size()) % f.size()]
	return ant if prox == exceto else prox


static func _trocar(f: Array, v: int, por: Array) -> void:
	var k := f.find(v)
	f.remove_at(k)
	for j in por.size():
		f.insert(k + j, por[j])
