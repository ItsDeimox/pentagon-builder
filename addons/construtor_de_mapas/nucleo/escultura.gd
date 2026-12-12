@tool
class_name CMEscultura
extends RefCounted
## Malha de triângulos esculpível (terreno, caverna dentro de uma esfera, qualquer malha solta).
## Dados no mapa (lista "esculturas"): {id, etiqueta, pos, v: [x,y,z,…], t: [a,b,c,…], c: [camada por vértice],
## camadas: [ids]}. Os vértices são locais a `pos`. Triângulos no sentido anti-horário visto de fora
## (a normal é (b-a)×(c-a)); na hora de desenhar entram invertidos, que é o horário da Godot.
## A camada é só um índice; as cores e texturas vêm do kit (CMKit.camadas).
## Aqui tudo é estático e trabalha num dicionário {v: PackedVector3Array, t: PackedInt32Array, c: PackedInt32Array}.

const MAX_VERTICES := 60000
const FERRAMENTAS := ["subir", "baixar", "suavizar", "aplainar", "ruido", "pintar"]
const PERFIS := ["suave", "linear", "agudo", "solido"]
const FORMAS := ["plano", "esfera", "caixa", "disco"]


# --- dados ------------------------------------------------------------------------

static func de_dados(d: Dictionary) -> Dictionary:
	var v := PackedVector3Array()
	var flat: Array = d.get("v", [])
	v.resize(flat.size() / 3)
	for i in v.size():
		v[i] = Vector3(flat[i * 3], flat[i * 3 + 1], flat[i * 3 + 2])
	var t := PackedInt32Array()
	var ft: Array = d.get("t", [])
	t.resize(ft.size())
	for i in ft.size():
		t[i] = int(ft[i])
	var c := PackedInt32Array()
	var fc: Array = d.get("c", [])
	c.resize(v.size())
	for i in v.size():
		c[i] = int(fc[i]) if i < fc.size() else 0
	return {"v": v, "t": t, "c": c}


## Grava no dicionário do mapa (milímetros, para o arquivo ficar igual em qualquer máquina).
static func para_dados(m: Dictionary, d: Dictionary) -> void:
	var v: PackedVector3Array = m["v"]
	var flat: Array = []
	flat.resize(v.size() * 3)
	for i in v.size():
		flat[i * 3] = snappedf(v[i].x, 0.001)
		flat[i * 3 + 1] = snappedf(v[i].y, 0.001)
		flat[i * 3 + 2] = snappedf(v[i].z, 0.001)
	d["v"] = flat
	d["t"] = Array(m["t"])
	d["c"] = Array(m["c"])


static func valida(m: Dictionary) -> bool:
	if not (m.has("v") and m.has("t") and m.has("c")):
		return false
	var n: int = m["v"].size()
	if m["t"].size() % 3 != 0 or m["c"].size() != n or n == 0 or n > MAX_VERTICES * 2:
		return false
	for i in m["t"]:
		if i < 0 or i >= n:
			return false
	return true


static func limites(m: Dictionary) -> AABB:
	var v: PackedVector3Array = m["v"]
	if v.is_empty():
		return AABB()
	var a := AABB(v[0], Vector3.ZERO)
	for p in v:
		a = a.expand(p)
	return a


# --- criar ------------------------------------------------------------------------

static func _vazia() -> Dictionary:
	return {"v": PackedVector3Array(), "t": PackedInt32Array(), "c": PackedInt32Array()}


static func criar(forma: String, tam: Vector3, res: int = 16, invertida: bool = false) -> Dictionary:
	var m: Dictionary
	match forma:
		"esfera":
			m = _esfera(tam, clampi(res, 0, 5))
		"caixa":
			m = _caixa(tam, clampi(res, 1, 60))
		"disco":
			m = _plano(tam, clampi(res, 1, 120), true)
		_:
			m = _plano(tam, clampi(res, 1, 120), false)
	if invertida:
		virar(m)
	return m


## Troca o lado de fora (a caverna dentro da esfera usa a face interna).
static func virar(m: Dictionary) -> void:
	var t: PackedInt32Array = m["t"]
	for i in range(0, t.size(), 3):
		var x := t[i + 1]
		t[i + 1] = t[i + 2]
		t[i + 2] = x
	m["t"] = t


static func _plano(tam: Vector3, res: int, disco: bool) -> Dictionary:
	var m := _vazia()
	var v := PackedVector3Array()
	for j in res + 1:
		for i in res + 1:
			var u := float(i) / res * 2.0 - 1.0
			var w := float(j) / res * 2.0 - 1.0
			if disco:
				var u2 := u * sqrt(maxf(1.0 - w * w * 0.5, 0.0))
				w = w * sqrt(maxf(1.0 - u * u * 0.5, 0.0))
				u = u2
			v.append(Vector3(u * tam.x * 0.5, 0, w * tam.z * 0.5))
	var t := PackedInt32Array()
	for j in res:
		for i in res:
			var p00 := j * (res + 1) + i
			var p10 := p00 + 1
			var p01 := p00 + res + 1
			var p11 := p01 + 1
			t.append_array([p00, p01, p10, p10, p01, p11])
	m["v"] = v
	m["t"] = t
	var c := PackedInt32Array()
	c.resize(v.size())
	m["c"] = c
	return m


static func _caixa(tam: Vector3, res: int) -> Dictionary:
	var v := PackedVector3Array()
	var t := PackedInt32Array()
	var chave := {}
	var h := tam * 0.5
	# Seis faces: (eixo normal, sinal); u e v são os outros dois eixos.
	for eixo in 3:
		for sinal in [-1.0, 1.0]:
			var eu := (eixo + 1) % 3
			var ev := (eixo + 2) % 3
			var base: Array = []
			for j in res + 1:
				for i in res + 1:
					var p := Vector3.ZERO
					p[eixo] = sinal * h[eixo]
					p[eu] = (float(i) / res * 2.0 - 1.0) * h[eu]
					p[ev] = (float(j) / res * 2.0 - 1.0) * h[ev]
					var k := Vector3i((p / 0.0005).round())
					if not chave.has(k):
						chave[k] = v.size()
						v.append(p)
					base.append(chave[k])
			for j in res:
				for i in res:
					var p00: int = base[j * (res + 1) + i]
					var p10: int = base[j * (res + 1) + i + 1]
					var p01: int = base[(j + 1) * (res + 1) + i]
					var p11: int = base[(j + 1) * (res + 1) + i + 1]
					for tri in [[p00, p10, p11], [p00, p11, p01]]:
						var n := (v[tri[1]] - v[tri[0]]).cross(v[tri[2]] - v[tri[0]])
						var fora := Vector3.ZERO
						fora[eixo] = sinal
						if n.dot(fora) < 0.0:
							t.append_array([tri[0], tri[2], tri[1]])
						else:
							t.append_array(tri)
	var c := PackedInt32Array()
	c.resize(v.size())
	return {"v": v, "t": t, "c": c}


static func _esfera(tam: Vector3, subdiv: int) -> Dictionary:
	var f := (1.0 + sqrt(5.0)) * 0.5
	var v := PackedVector3Array([
		Vector3(-1, f, 0), Vector3(1, f, 0), Vector3(-1, -f, 0), Vector3(1, -f, 0),
		Vector3(0, -1, f), Vector3(0, 1, f), Vector3(0, -1, -f), Vector3(0, 1, -f),
		Vector3(f, 0, -1), Vector3(f, 0, 1), Vector3(-f, 0, -1), Vector3(-f, 0, 1)])
	for i in v.size():
		v[i] = v[i].normalized()
	var t := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11,
		1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9,
		4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for _k in subdiv:
		var meio := {}
		var nt := PackedInt32Array()
		for i in range(0, t.size(), 3):
			var ab := _meio_esfera(v, meio, t[i], t[i + 1])
			var bc := _meio_esfera(v, meio, t[i + 1], t[i + 2])
			var ca := _meio_esfera(v, meio, t[i + 2], t[i])
			nt.append_array([t[i], ab, ca, t[i + 1], bc, ab, t[i + 2], ca, bc, ab, bc, ca])
		t = nt
	for i in v.size():
		v[i] = v[i] * tam * 0.5
	var c := PackedInt32Array()
	c.resize(v.size())
	return {"v": v, "t": t, "c": c}


static func _meio_esfera(v: PackedVector3Array, meio: Dictionary, a: int, b: int) -> int:
	var k := mini(a, b) * 1048576 + maxi(a, b)
	if meio.has(k):
		return meio[k]
	v.append(((v[a] + v[b]) * 0.5).normalized())
	meio[k] = v.size() - 1
	return v.size() - 1


## Malha de um Mesh (modelo solto): soldada por posição e com a nossa orientação.
static func de_mesh(mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY) -> Dictionary:
	var faces := mesh.get_faces()
	var v := PackedVector3Array()
	var t := PackedInt32Array()
	var chave := {}
	for i in range(0, faces.size(), 3):
		var ids: Array = []
		for k in 3:
			var p: Vector3 = xf * faces[i + k]
			var kk := Vector3i((p / 0.0005).round())
			if not chave.has(kk):
				chave[kk] = v.size()
				v.append(p)
			ids.append(chave[kk])
		if ids[0] == ids[1] or ids[1] == ids[2] or ids[0] == ids[2]:
			continue
		t.append_array([ids[0], ids[2], ids[1]])   # a Godot é horária; aqui é anti-horária
	var c := PackedInt32Array()
	c.resize(v.size())
	return {"v": v, "t": t, "c": c}


## Malha poligonal editável (CMMalha, vértices normalizados) em triângulos, no tamanho `tam`.
static func de_malha_poligonal(malha: Dictionary, tam: Vector3) -> Dictionary:
	var v := PackedVector3Array()
	for p in malha["v"]:
		v.append(Vector3(p[0], p[1], p[2]) * tam)
	var t := PackedInt32Array()
	for face in malha["f"]:
		var f := CMMalha.leque(v, face)
		for k in range(1, f.size() - 1):
			t.append_array([f[0], f[k], f[k + 1]])
	var c := PackedInt32Array()
	c.resize(v.size())
	return {"v": v, "t": t, "c": c}


static func transformar(m: Dictionary, xf: Transform3D) -> void:
	var v: PackedVector3Array = m["v"]
	for i in v.size():
		v[i] = xf * v[i]
	m["v"] = v


# --- subdivisão ---------------------------------------------------------------------

## Parte as arestas maiores que `alvo` dentro de `raio` de `centro` (raio <= 0: todas).
## No máximo `orcamento` arestas por passagem. Devolve quantas foram partidas.
static func subdividir_perto(m: Dictionary, centro: Vector3, raio: float, alvo: float, orcamento: int = 6000) -> int:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var c: PackedInt32Array = m["c"]
	if v.size() >= MAX_VERTICES:
		return 0
	orcamento = mini(orcamento, MAX_VERTICES - v.size())
	var partir := {}   # chave da aresta → índice do ponto médio (-1 até criar)
	var r2 := pow(raio * 1.1, 2.0)
	var a2 := alvo * alvo
	var global := raio <= 0.0
	for i in range(0, t.size(), 3):
		if partir.size() >= orcamento:
			break
		for k in 3:
			var a := t[i + k]
			var b := t[i + (k + 1) % 3]
			var chave := mini(a, b) * 1048576 + maxi(a, b)
			if partir.has(chave):
				continue
			if v[a].distance_squared_to(v[b]) <= a2:
				continue
			if not global:
				var ab := v[b] - v[a]
				var s := clampf((centro - v[a]).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
				if (v[a] + ab * s).distance_squared_to(centro) > r2:
					continue
			partir[chave] = -1
			if partir.size() >= orcamento:
				break
	if partir.is_empty():
		return 0
	for chave in partir:
		var a: int = chave / 1048576
		var b: int = chave % 1048576
		v.append((v[a] + v[b]) * 0.5)
		c.append(c[a])
		partir[chave] = v.size() - 1
	var nt := PackedInt32Array()
	for i in range(0, t.size(), 3):
		var a := t[i]
		var b := t[i + 1]
		var cc := t[i + 2]
		var kab := mini(a, b) * 1048576 + maxi(a, b)
		var kbc := mini(b, cc) * 1048576 + maxi(b, cc)
		var kca := mini(cc, a) * 1048576 + maxi(cc, a)
		var mab: int = partir.get(kab, -1)
		var mbc: int = partir.get(kbc, -1)
		var mca: int = partir.get(kca, -1)
		var mascara := (1 if mab >= 0 else 0) | (2 if mbc >= 0 else 0) | (4 if mca >= 0 else 0)
		match mascara:
			0:
				nt.append_array([a, b, cc])
			1:
				nt.append_array([a, mab, cc, mab, b, cc])
			2:
				nt.append_array([a, b, mbc, a, mbc, cc])
			4:
				nt.append_array([a, b, mca, mca, b, cc])
			3:
				nt.append_array([mab, b, mbc, a, mab, mbc, a, mbc, cc])
			6:
				nt.append_array([mbc, cc, mca, a, b, mbc, a, mbc, mca])
			5:
				nt.append_array([a, mab, mca, mab, b, cc, mab, cc, mca])
			_:
				nt.append_array([a, mab, mca, mab, b, mbc, mca, mbc, cc, mab, mbc, mca])
	m["v"] = v
	m["t"] = nt
	m["c"] = c
	return partir.size()


## Divide até nenhuma aresta passar de `alvo` (ou até o limite de vértices).
static func subdividir_tudo(m: Dictionary, alvo: float) -> void:
	for _i in 12:
		if subdividir_perto(m, Vector3.ZERO, 0.0, alvo, 100000) == 0:
			break


# --- simplificação --------------------------------------------------------------------

## Junta arestas curtas (menores que `comp_min`) onde a superfície é plana (normais quase iguais).
## `raio` > 0 limita a uma região. Respeita as bordas abertas. Devolve quantas arestas juntou.
static func simplificar(m: Dictionary, comp_min: float, centro: Vector3 = Vector3.ZERO, raio: float = 0.0, planicidade: float = 0.97) -> int:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var nt := t.size() / 3
	var vivo := PackedByteArray()
	vivo.resize(nt)
	vivo.fill(1)
	var adj := {}   # vértice → [triângulos]
	var arestas := {}   # chave → contagem
	for i in nt:
		for k in 3:
			var a := t[i * 3 + k]
			var b := t[i * 3 + (k + 1) % 3]
			if not adj.has(a):
				adj[a] = []
			adj[a].append(i)
			var chave := mini(a, b) * 1048576 + maxi(a, b)
			arestas[chave] = int(arestas.get(chave, 0)) + 1
	var borda := {}
	for chave in arestas:
		if arestas[chave] == 1:
			borda[chave / 1048576] = true
			borda[chave % 1048576] = true
	var cand: Array = []
	var local := raio > 0.0
	for chave in arestas:
		var a: int = chave / 1048576
		var b: int = chave % 1048576
		if arestas[chave] != 2:
			continue
		var l := v[a].distance_to(v[b])
		if l >= comp_min:
			continue
		if local and (v[a].distance_to(centro) > raio or v[b].distance_to(centro) > raio):
			continue
		cand.append([l, a, b])
	cand.sort_custom(func(x, y): return x[0] < y[0])
	var morto := {}
	var juntou := 0
	for e in cand:
		var a: int = e[1]
		var b: int = e[2]
		if morto.has(a) or morto.has(b):
			continue
		if borda.has(a) and borda.has(b):
			continue
		var manter := a
		var tirar := b
		if borda.has(b):
			manter = b
			tirar = a
		var tris_m: Array = (adj[manter] as Array).filter(func(x): return vivo[x] == 1)
		var tris_t: Array = (adj[tirar] as Array).filter(func(x): return vivo[x] == 1)
		var comuns: Array = tris_m.filter(func(x): return tris_t.has(x))
		if comuns.size() != 2:
			continue
		# Condição de ligação: só os dois vértices opostos são vizinhos dos dois.
		var viz_m := {}
		for x in tris_m:
			for k in 3:
				viz_m[t[x * 3 + k]] = true
		var viz_comum := 0
		for x in tris_t:
			for k in 3:
				var q := t[x * 3 + k]
				if q != manter and q != tirar and viz_m.has(q):
					viz_comum += 1
		# Cada vizinho comum aparece em cada triângulo de `tirar` que o contém; os dois opostos
		# aparecem 2 vezes cada, os demais seriam extras.
		var distintos := {}
		for x in tris_t:
			for k in 3:
				var q := t[x * 3 + k]
				if q != manter and q != tirar and viz_m.has(q):
					distintos[q] = true
		if distintos.size() != 2:
			continue
		var n_ref := _normal_tri(v, t, comuns[0])
		var plano := true
		for x in tris_m + tris_t:
			if _normal_tri(v, t, x).dot(n_ref) < planicidade:
				plano = false
				break
		if not plano:
			continue
		var nova := v[manter] if borda.has(manter) else (v[manter] + v[tirar]) * 0.5
		var vira := false
		for x in tris_t + tris_m:
			if comuns.has(x):
				continue
			var p := [t[x * 3], t[x * 3 + 1], t[x * 3 + 2]]
			var antes := _normal_tri(v, t, x)
			var q: Array = []
			for id in p:
				q.append(nova if (id == tirar or id == manter) else v[id])
			var cruz: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
			if cruz.length() < 1e-9 or cruz.normalized().dot(antes) < 0.3:
				vira = true
				break
		if vira:
			continue
		# Aplica.
		for x in comuns:
			vivo[x] = 0
		for x in tris_t:
			if comuns.has(x):
				continue
			for k in 3:
				if t[x * 3 + k] == tirar:
					t[x * 3 + k] = manter
			(adj[manter] as Array).append(x)
		v[manter] = nova
		morto[tirar] = true
		juntou += 1
	if juntou == 0:
		return 0
	var nt2 := PackedInt32Array()
	for i in nt:
		if vivo[i] == 1:
			nt2.append_array([t[i * 3], t[i * 3 + 1], t[i * 3 + 2]])
	m["v"] = v
	m["t"] = nt2
	compactar(m)
	return juntou


static func _normal_tri(v: PackedVector3Array, t: PackedInt32Array, i: int) -> Vector3:
	var n := (v[t[i * 3 + 1]] - v[t[i * 3]]).cross(v[t[i * 3 + 2]] - v[t[i * 3]])
	return n.normalized() if n.length_squared() > 1e-18 else Vector3.UP


## Tira vértices que nenhum triângulo usa e triângulos degenerados.
static func compactar(m: Dictionary) -> void:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var c: PackedInt32Array = m["c"]
	var novo := PackedInt32Array()
	novo.resize(v.size())
	novo.fill(-1)
	var nv := PackedVector3Array()
	var nc := PackedInt32Array()
	var nt := PackedInt32Array()
	for i in range(0, t.size(), 3):
		var a := t[i]
		var b := t[i + 1]
		var d := t[i + 2]
		if a == b or b == d or a == d:
			continue
		for id in [a, b, d]:
			if novo[id] < 0:
				novo[id] = nv.size()
				nv.append(v[id])
				nc.append(c[id])
		nt.append_array([novo[a], novo[b], novo[d]])
	m["v"] = nv
	m["t"] = nt
	m["c"] = nc


# --- pincéis ---------------------------------------------------------------------------

static func _peso(perfil: String, dist: float, raio: float) -> float:
	var x := 1.0 - dist / raio
	if x <= 0.0:
		return 0.0
	match perfil:
		"linear":
			return x
		"agudo":
			return x * x
		"solido":
			return 1.0
	return x * x * (3.0 - 2.0 * x)


## Um toque do pincel. `p`: ferramenta, centro (local), raio, forca (0 a 1), perfil, direcao
## ("media", "vertice" ou "face" com `normal`), invertir, plano {ponto, normal} (aplainar),
## ruido_escala, semente, camada (índice, para pintar), detalhe (aresta alvo = raio × detalhe; 0 desliga
## a subdivisão), orcamento. Devolve {mudou, partiu}.
static func pincel(m: Dictionary, p: Dictionary) -> Dictionary:
	var ferramenta := str(p.get("ferramenta", "subir"))
	var centro: Vector3 = p["centro"]
	var raio := clampf(float(p.get("raio", 1.0)), 0.05, 100.0)
	var forca := clampf(float(p.get("forca", 0.5)), 0.0, 1.0)
	var perfil := str(p.get("perfil", "suave"))
	var sinal := -1.0 if bool(p.get("invertir", false)) else 1.0
	if ferramenta == "baixar":
		sinal = -sinal
	var detalhe := float(p.get("detalhe", 0.2))
	var partiu := 0
	if detalhe > 0.0 and ferramenta != "suavizar":
		var alvo := maxf(raio * detalhe, 0.03)
		for _i in 4:
			var n := subdividir_perto(m, centro, raio, alvo, int(p.get("orcamento", 6000)))
			partiu += n
			if n == 0:
				break
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var c: PackedInt32Array = m["c"]
	# Vértices dentro do raio e seus pesos.
	var regiao := {}   # índice → peso
	for i in v.size():
		var d := v[i].distance_to(centro)
		if d < raio:
			var w := _peso(perfil, d, raio)
			if w > 0.0:
				regiao[i] = w
	if regiao.is_empty():
		return {"mudou": 0, "partiu": partiu}
	if ferramenta == "pintar":
		var camada := int(p.get("camada", 0))
		var n := 0
		for i in regiao:
			if regiao[i] >= (1.0 - forca) * 0.5 + 0.02:
				c[i] = camada
				n += 1
		m["c"] = c
		return {"mudou": n, "partiu": partiu}
	var normais := {}
	var modo := str(p.get("direcao", "media"))
	var media := Vector3.ZERO
	if ferramenta in ["subir", "baixar", "ruido"]:
		normais = _normais_regiao(v, t, regiao)
		if modo == "face" and p.has("normal"):
			media = (p["normal"] as Vector3).normalized()
		else:
			for i in regiao:
				media += (normais[i] as Vector3) * float(regiao[i])
			media = media.normalized() if media.length() > 1e-6 else Vector3.UP
	var novos := {}
	match ferramenta:
		"subir", "baixar":
			for i in regiao:
				var dir: Vector3 = normais[i] if modo == "vertice" else media
				novos[i] = v[i] + dir * (sinal * forca * raio * 0.3 * float(regiao[i]))
		"ruido":
			var ruido := FastNoiseLite.new()
			ruido.seed = int(p.get("semente", 1))
			ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX
			ruido.frequency = 1.0 / maxf(float(p.get("ruido_escala", raio)), 0.05)
			for i in regiao:
				var dir2: Vector3 = normais[i] if modo == "vertice" else media
				novos[i] = v[i] + dir2 * (ruido.get_noise_3d(v[i].x, v[i].y, v[i].z) * forca * raio * 0.6 * float(regiao[i]))
		"suavizar":
			var viz := {}
			for i in t.size() / 3:
				for k in 3:
					var a := t[i * 3 + k]
					if regiao.has(a):
						if not viz.has(a):
							viz[a] = {}
						viz[a][t[i * 3 + (k + 1) % 3]] = true
						viz[a][t[i * 3 + (k + 2) % 3]] = true
			for i in regiao:
				if not viz.has(i):
					continue
				var s := Vector3.ZERO
				for q in viz[i]:
					s += v[q]
				s /= viz[i].size()
				novos[i] = v[i].lerp(s, clampf(forca * float(regiao[i]), 0.0, 1.0))
		"aplainar":
			var plano: Dictionary = p.get("plano", {})
			var pt: Vector3 = plano.get("ponto", centro)
			var nr: Vector3 = (plano.get("normal", p.get("normal", Vector3.UP)) as Vector3).normalized()
			for i in regiao:
				var dist := (v[i] - pt).dot(nr)
				novos[i] = v[i] - nr * dist * clampf(forca * float(regiao[i]) * 1.5, 0.0, 1.0)
	for i in novos:
		v[i] = novos[i]
	m["v"] = v
	return {"mudou": novos.size(), "partiu": partiu}


## Normais suaves (ponderadas pela área) só dos vértices da região.
static func _normais_regiao(v: PackedVector3Array, t: PackedInt32Array, regiao: Dictionary) -> Dictionary:
	var r := {}
	for i in regiao:
		r[i] = Vector3.ZERO
	for i in range(0, t.size(), 3):
		var a := t[i]
		var b := t[i + 1]
		var d := t[i + 2]
		if not (regiao.has(a) or regiao.has(b) or regiao.has(d)):
			continue
		var n := (v[b] - v[a]).cross(v[d] - v[a])
		for id in [a, b, d]:
			if regiao.has(id):
				r[id] += n
	for i in r:
		r[i] = (r[i] as Vector3).normalized() if (r[i] as Vector3).length_squared() > 1e-18 else Vector3.UP
	return r


# --- desenho e colisão ---------------------------------------------------------------------

## Normais suaves de todos os vértices.
static func normais(m: Dictionary) -> PackedVector3Array:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in range(0, t.size(), 3):
		var cruz := (v[t[i + 1]] - v[t[i]]).cross(v[t[i + 2]] - v[t[i]])
		n[t[i]] += cruz
		n[t[i + 1]] += cruz
		n[t[i + 2]] += cruz
	for i in n.size():
		n[i] = n[i].normalized() if n[i].length_squared() > 1e-18 else Vector3.UP
	return n


## ArrayMesh com normais e cor por vértice (`cores`: cor de cada camada, na ordem do índice).
## `chapado`: cada triângulo leva a cor inteira da camada que domina nele (sem degradê entre as cores
## da paleta, como pedem os jogos de cor chapada); as normais continuam suaves.
static func mesh(m: Dictionary, cores: Array = [], chapado: bool = false) -> ArrayMesh:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var c: PackedInt32Array = m["c"]
	var am := ArrayMesh.new()
	if v.is_empty() or t.is_empty():
		return am
	var neutra := Color(0.55, 0.57, 0.6)
	if chapado:
		var nn := normais(m)
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pc := PackedColorArray()
		pv.resize(t.size())
		pn.resize(t.size())
		pc.resize(t.size())
		for i in range(0, t.size(), 3):
			var a := t[i]
			var b := t[i + 1]
			var d := t[i + 2]
			var camada := c[a] if (c[a] == c[b] or c[a] == c[d]) else (c[b] if c[b] == c[d] else c[a])
			var cor: Color = cores[camada] if camada >= 0 and camada < cores.size() else neutra
			# Horário para a Godot: a, d, b.
			pv[i] = v[a]
			pv[i + 1] = v[d]
			pv[i + 2] = v[b]
			pn[i] = nn[a]
			pn[i + 1] = nn[d]
			pn[i + 2] = nn[b]
			pc[i] = cor
			pc[i + 1] = cor
			pc[i + 2] = cor
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pv
		arr[Mesh.ARRAY_NORMAL] = pn
		arr[Mesh.ARRAY_COLOR] = pc
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am
	var col := PackedColorArray()
	col.resize(v.size())
	for i in v.size():
		col[i] = cores[c[i]] if c[i] >= 0 and c[i] < cores.size() else neutra
	var idx := PackedInt32Array()
	idx.resize(t.size())
	for i in range(0, t.size(), 3):   # horário para a Godot
		idx[i] = t[i]
		idx[i + 1] = t[i + 2]
		idx[i + 2] = t[i + 1]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = normais(m)
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


## Colisão exata (os dois lados).
static func colisao(m: Dictionary) -> ConcavePolygonShape3D:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var tris := PackedVector3Array()
	tris.resize(t.size())
	for i in t.size():
		tris[i] = v[t[i]]
	var s := ConcavePolygonShape3D.new()
	s.set_faces(tris)
	s.backface_collision = true
	return s


## Para tocar com raio: BVH nativo da Godot (rápido mesmo com dezenas de milhares de triângulos).
static func triangulos(m: Dictionary) -> TriangleMesh:
	return mesh(m).generate_triangle_mesh()


## O mesmo BVH sem passar pelo ArrayMesh (serve em segundo plano; a `generate_triangle_mesh` só roda na principal).
static func triangulos_rapido(m: Dictionary) -> TriangleMesh:
	var v: PackedVector3Array = m["v"]
	var t: PackedInt32Array = m["t"]
	var faces := PackedVector3Array()
	faces.resize(t.size())
	for i in range(0, t.size(), 3):   # horário, como a malha desenhada
		faces[i] = v[t[i]]
		faces[i + 1] = v[t[i + 2]]
		faces[i + 2] = v[t[i + 1]]
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	return tm
