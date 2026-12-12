@tool
class_name CMRecorte
extends RefCounted
## Recorte por silhueta: um modelo (porta, janela) dentro de uma parede corta a parede com o próprio
## contorno, e não com uma caixa. Aqui só se geram as formas; quem subtrai é o Vão BSP
## (CMCsg.subtrair) e quem decide quais paredes cortar é o Encaixe automático (lista `recortes`).
## Ver docs/encaixes-procedurais.md.
##
## Espaços usados:
## - "bloco": o do nó do bloco do modelo (origem no centro da AABB, sem giro) — é onde a moldura vive;
## - "planta": o do bloco já com o giro (o espaço da pasta Giro do gerador) — é onde a silhueta é medida;
## - 2D da silhueta: (u, y), com u o eixo largo da planta (X ou Z) e a profundidade no outro.

## Quanto a silhueta encolhe: o modelo cobre a borda do furo e nenhuma fresta aparece.
const FOLGA := 0.01
## Contorno com mais pontos que isto vira o fecho convexo (o BSP agradece).
const MAX_PONTOS := 96
## Moldura: largura do anel em volta do furo, quanto ela sai da face da parede e quanto entra nela.
const LARGURA_MOLDURA := 0.08
const SALIENCIA_MOLDURA := 0.04
const ENTRADA_MOLDURA := 0.02
const COR_MOLDURA := Color("8c7cad")
## Sem a parede, o cortador atravessa isto (m) para cada lado do plano do modelo.
const ALCANCE_PADRAO := 2.0
## Profundidade do furo (`modelo.furo`): "peca" (padrão) vai até as costas da peça, e atravessa só a parede fina;
## "atravessar" vara o bloco inteiro; um número é a profundidade em metros a partir da face da frente.
const PAREDE_FINA := 1.0     # parede até esta espessura é atravessada (janela numa parede se vê através)
const RECUO_MINIMO := 0.05   # peça encostada por fora ainda deixa este rebaixo

static var _cache := {}


## O bloco recorta paredes? Precisa ter modelo e não ter `modelo.recorta: false`.
static func recorta(b: Dictionary) -> bool:
	var m = b.get("modelo")
	return typeof(m) == TYPE_DICTIONARY and str(m.get("cena", "")) != "" and bool(m.get("recorta", true))


static func limpar_cache() -> void:
	_cache.clear()


## Silhueta e eixos do modelo do bloco `b`, com cache por cena, tamanho, encaixe e giro do modelo.
## {"pol": PackedVector2Array (u, y) já com a folga, "eixo_u": 0 (X) ou 2 (Z), "prof": Vector2(min, max)
## da profundidade do modelo na planta}. {} quando o bloco não tem modelo que dê para ler.
static func dados(b: Dictionary) -> Dictionary:
	if not recorta(b):
		return {}
	var modelo: Dictionary = b["modelo"]
	var tam := CMFormas.tamanho_local(b)
	var chave := "%s|%s" % [JSON.stringify(modelo), tam]
	if _cache.has(chave):
		return _cache[chave]
	var r := _calcular(modelo, tam)
	_cache[chave] = r
	return r


## Contorno 2D (u, y) do furo, no espaço da planta do bloco.
static func silhueta(b: Dictionary) -> PackedVector2Array:
	var d := dados(b)
	return d.get("pol", PackedVector2Array())


static func _calcular(modelo: Dictionary, tam: Vector3) -> Dictionary:
	var cena := str(modelo.get("cena", ""))
	if CMProcedural.eh(cena):
		# Preset procedural (lote 4): o contorno sai exato do gerador dele.
		var sp := CMProcedural.silhueta(modelo, tam)
		sp["pol"] = _limpar(_encolhida(sp["pol"]))
		return sp
	var inst := CMGerador.instanciar_modelo(cena)
	if inst == null:
		return {}
	var aj := CMGerador.ajuste_modelo(inst, tam, str(modelo.get("encaixe", "esticar")), float(modelo.get("giro", 0))) * inst.transform
	var meshes: Array = []   # os da instância: esticada, a peça é refeita (CMEsticar) e a malha do arquivo não vale
	CMGerador._coletar_meshes(inst, Transform3D.IDENTITY, meshes)
	inst.free()
	# Triângulos do modelo na planta.
	var tris: Array = []   # [Vector3, Vector3, Vector3]
	var caixa := AABB()
	var primeiro := true
	for m in meshes:
		var xf: Transform3D = aj * (m["xf"] as Transform3D)
		var mesh: Mesh = m["mesh"]
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				idx.resize(vs.size())
				for i in vs.size():
					idx[i] = i
			for i in range(0, idx.size() - 2, 3):
				var t := [xf * vs[idx[i]], xf * vs[idx[i + 1]], xf * vs[idx[i + 2]]]
				tris.append(t)
				for p in t:
					if primeiro:
						caixa = AABB(p, Vector3.ZERO)
						primeiro = false
					else:
						caixa = caixa.expand(p)
	if tris.is_empty():
		return {}
	# Profundidade = o eixo horizontal mais fino do modelo.
	var eixo_u := 0 if caixa.size.x >= caixa.size.z else 2
	var eixo_p := 2 - eixo_u
	var prof := Vector2(caixa.position[eixo_p], caixa.end[eixo_p])
	var pol := PackedVector2Array()
	if modelo.has("recorte") and typeof(modelo["recorte"]) == TYPE_ARRAY and modelo["recorte"].size() >= 3:
		# Contorno dado à mão, em (u, y) da planta.
		for p in modelo["recorte"]:
			pol.append(Vector2(float(p[0]), float(p[1])))
	else:
		pol = _uniao(tris, eixo_u)
	if pol.size() < 3:
		return {}
	return {"pol": _limpar(_encolhida(pol)), "eixo_u": eixo_u, "prof": prof}


## Anti-horária e encolhida pela FOLGA.
static func _encolhida(pol: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(pol):
		pol.reverse()
	var menor := Geometry2D.offset_polygon(pol, -FOLGA, Geometry2D.JOIN_MITER)
	for q in menor:
		if not Geometry2D.is_polygon_clockwise(q) and q.size() >= 3:
			pol = q
			break
	if Geometry2D.is_polygon_clockwise(pol):
		pol.reverse()
	return pol


## União das projeções dos triângulos (contorno real, côncavo ou não). Se sobrar mais de uma ilha
## ou pontos demais, vale o fecho convexo de tudo: o furo nunca fica menor que o modelo.
static func _uniao(tris: Array, eixo_u: int) -> PackedVector2Array:
	var ilhas: Array = []   # PackedVector2Array anti-horários
	var todos := PackedVector2Array()
	for t in tris:
		var a := Vector2(t[0][eixo_u], t[0].y)
		var b := Vector2(t[1][eixo_u], t[1].y)
		var c := Vector2(t[2][eixo_u], t[2].y)
		todos.append_array([a, b, c])
		if absf((b - a).cross(c - a)) < 1e-6:
			continue   # face de lado: não ocupa área na silhueta
		var junto := PackedVector2Array([a, b, c])
		if Geometry2D.is_polygon_clockwise(junto):
			junto.reverse()
		var resto: Array = []
		for ilha in ilhas:
			var r := Geometry2D.merge_polygons(ilha, junto)
			var fora: Array = r.filter(func(q): return not Geometry2D.is_polygon_clockwise(q))
			if fora.size() == 1:
				junto = fora[0]
			else:
				resto.append(ilha)
		resto.append(junto)
		ilhas = resto
	if ilhas.size() == 1 and (ilhas[0] as PackedVector2Array).size() <= MAX_PONTOS:
		return ilhas[0]
	return Geometry2D.convex_hull(todos)


## Tira pontos repetidos e colineares.
static func _limpar(pol: PackedVector2Array) -> PackedVector2Array:
	if pol.size() > 1 and pol[0].is_equal_approx(pol[pol.size() - 1]):
		pol.remove_at(pol.size() - 1)
	var r := PackedVector2Array()
	var n := pol.size()
	for i in n:
		var a := pol[(i - 1 + n) % n]
		var b := pol[i]
		var c := pol[(i + 1) % n]
		if b.distance_to(a) < 1e-4:
			continue
		if absf((b - a).cross(c - b)) < 1e-6 and (b - a).dot(c - b) > 0.0:
			continue
		r.append(b)
	return r


# --- espaços -------------------------------------------------------------------

## Ponto (u, y, profundidade) da planta → espaço do nó do bloco (centro da AABB, sem giro).
static func _na_planta(d: Dictionary, u: float, y: float, p: float) -> Vector3:
	return Vector3(u, y, p) if int(d["eixo_u"]) == 0 else Vector3(p, y, u)


static func _planta_para_bloco(b: Dictionary) -> Basis:
	return Basis(Vector3.UP, CMFormas.giro_no(b))


## Normal da parede no mundo (o eixo da profundidade do modelo).
static func normal(b: Dictionary) -> Vector3:
	var d := dados(b)
	if d.is_empty():
		return Vector3.BACK
	return _planta_para_bloco(b) * _na_planta(d, 0, 0, 1)


## O contorno do furo no mundo, em cada face da parede: [laço da frente, laço de trás] (PackedVector3Array fechado
## pelo primeiro ponto), para o editor desenhar o tracejado. [] quando o bloco não recorta.
static func contornos(b: Dictionary, parede: Dictionary) -> Array:
	var d := dados(b)
	if d.is_empty() or parede.is_empty():
		return []
	var pol: PackedVector2Array = d["pol"]
	var centro := CMMapa.aabb_bloco(b).get_center()
	var giro := _planta_para_bloco(b)
	var r: Array = []
	for face: Vector2 in alcance_furo(b, d, parede)["faces"]:
		var p := face.x
		var laco := PackedVector3Array()
		for q in pol:
			laco.append(centro + giro * _na_planta(d, q.x, q.y, p))
		r.append(laco)
	return r


## Faixa de profundidade (na planta do modelo) que cobre a parede inteira, com 5 cm de sobra.
static func _faixa_parede(b: Dictionary, d: Dictionary, parede: Dictionary) -> Vector2:
	if parede.is_empty():
		return Vector2(-ALCANCE_PADRAO, ALCANCE_PADRAO)
	var centro := CMMapa.aabb_bloco(b).get_center()
	var n := normal(b)
	var pa := CMMapa.aabb_bloco(parede)
	var mn := INF
	var mx := -INF
	for i in 8:
		var s := (pa.get_endpoint(i) - centro).dot(n)
		mn = minf(mn, s)
		mx = maxf(mx, s)
	return Vector2(mn - 0.05, mx + 0.05)


## O modo do furo do modelo do bloco: "peca", "atravessar" ou a profundidade em metros.
static func modo_furo(b: Dictionary) -> Variant:
	var m = b.get("modelo")
	var v = m.get("furo", "peca") if typeof(m) == TYPE_DICTIONARY else "peca"
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return maxf(float(v), RECUO_MINIMO)
	return "atravessar" if str(v) == "atravessar" else "peca"


## Onde o furo começa e acaba na profundidade da planta ("de", "ate") e as faces da parede em que ele abre
## ("faces": [Vector2(profundidade da face, sentido para fora)]). Sem atravessar, o furo entra pela face mais perto da
## peça e para nas costas dela (empurrada para dentro da parede, só a frente é aberta: ela não fica enterrada).
static func alcance_furo(b: Dictionary, d: Dictionary, parede: Dictionary) -> Dictionary:
	var prof: Vector2 = d["prof"]
	if parede.is_empty():
		return {"de": -ALCANCE_PADRAO, "ate": ALCANCE_PADRAO, "faces": [Vector2(prof.x, -1.0), Vector2(prof.y, 1.0)]}
	var faixa := _faixa_parede(b, d, parede)
	# Espessura de verdade da parede no eixo do furo (a caixa dela, mesmo girada, e não a AABB).
	var n := normal(b)
	var local := Basis(Vector3.UP, CMFormas.giro_no(parede)).inverse() * n
	var meia := local.abs().dot(CMFormas.tamanho_local(parede)) * 0.5
	var meio := (CMMapa.aabb_bloco(parede).get_center() - CMMapa.aabb_bloco(b).get_center()).dot(n)
	var f0 := meio - meia
	var f1 := meio + meia
	var inteiro := {"de": faixa.x, "ate": faixa.y, "faces": [Vector2(f0, -1.0), Vector2(f1, 1.0)]}
	var modo = modo_furo(b)
	if typeof(modo) == TYPE_STRING and (modo == "atravessar" or f1 - f0 <= PAREDE_FINA + 0.001):
		return inteiro
	var s := 1.0 if absf(f1) <= absf(f0) else -1.0   # a frente: a face mais perto da peça
	var frente := f1 if s > 0 else f0
	var fundo: float
	if typeof(modo) == TYPE_FLOAT:
		fundo = frente - s * float(modo)
	else:
		fundo = (prof.x - 0.002) if s > 0 else (prof.y + 0.002)
		fundo = minf(fundo, frente - RECUO_MINIMO) if s > 0 else maxf(fundo, frente + RECUO_MINIMO)
	if (s > 0 and fundo <= f0 + 0.01) or (s < 0 and fundo >= f1 - 0.01):
		return inteiro
	return {"de": fundo if s > 0 else faixa.x, "ate": faixa.y if s > 0 else fundo, "faces": [Vector2(frente, s)]}


# --- cortador -------------------------------------------------------------------

## O prisma da silhueta que atravessa a parede, como malha CMMalha FECHADA em espaço de MUNDO:
## {"v": [[x, y, z], …], "f": [[i, j, k, …], …]}, faces anti-horárias vistas de fora (só triângulos e
## quadrados convexos, como o BSP pede). `parede`: o bloco cortado (a profundidade passa dele
## inteiro); sem ela, ALCANCE_PADRAO para cada lado. {} quando o bloco não recorta.
static func cortador(b: Dictionary, parede: Dictionary = {}) -> Dictionary:
	var d := dados(b)
	if d.is_empty():
		return {}
	var pol: PackedVector2Array = d["pol"]
	var alcance := alcance_furo(b, d, parede)
	var centro := CMMapa.aabb_bloco(b).get_center()
	var giro := _planta_para_bloco(b)
	var n := pol.size()
	var v: Array = []
	for k in 2:
		var p: float = alcance["de"] if k == 0 else alcance["ate"]
		for q in pol:
			var w := centro + giro * _na_planta(d, q.x, q.y, p)
			v.append([w.x, w.y, w.z])
	var f: Array = []
	var tri := Geometry2D.triangulate_polygon(pol)
	# A orientação certa depende de o sistema (u, y, p) ser destro ou não: confere pela normal.
	var fora_p := _planta_para_bloco(b) * _na_planta(d, 0, 0, 1)
	for i in range(0, tri.size(), 3):
		_face_orientada(v, f, [n + tri[i], n + tri[i + 1], n + tri[i + 2]], fora_p)
		_face_orientada(v, f, [tri[i], tri[i + 1], tri[i + 2]], -fora_p)
	for i in n:
		var j := (i + 1) % n
		var meio := (pol[i] + pol[j]) * 0.5
		var lado := Vector2(pol[j].y - pol[i].y, pol[i].x - pol[j].x)   # normal à direita (fora, no anti-horário)
		var fora := giro * _na_planta(d, lado.x, lado.y, 0)
		_face_orientada(v, f, [i, j, n + j, n + i], fora)
	return {"v": v, "f": f}


static func _face_orientada(v: Array, f: Array, idx: Array, fora: Vector3) -> void:
	var nn := Vector3.ZERO
	for i in idx.size():
		var a := CMMapa.v3(v[idx[i]])
		var c := CMMapa.v3(v[idx[(i + 1) % idx.size()]])
		nn += Vector3((a.y - c.y) * (a.z + c.z), (a.z - c.z) * (a.x + c.x), (a.x - c.x) * (a.y + c.y))
	if nn.dot(fora) < 0.0:
		idx.reverse()
	f.append(idx)


## O ponto do mundo está dentro do furo (do prisma)? Serve aos testes e a quem quiser saber sem BSP.
static func dentro(b: Dictionary, ponto: Vector3, parede: Dictionary = {}) -> bool:
	var d := dados(b)
	if d.is_empty():
		return false
	var l := _planta_para_bloco(b).inverse() * (ponto - CMMapa.aabb_bloco(b).get_center())
	var u := l.x if int(d["eixo_u"]) == 0 else l.z
	var p := l.z if int(d["eixo_u"]) == 0 else l.x
	var alcance := alcance_furo(b, d, parede)
	return p >= float(alcance["de"]) and p <= float(alcance["ate"]) and Geometry2D.is_point_in_polygon(Vector2(u, l.y), d["pol"])


## O cortador no espaço LOCAL da parede, em metros (o de CMCsg.subtrair_caixas): o mesmo prisma de
## `cortador`, levado pelo centro e pelo giro do nó da parede. {} quando o bloco não recorta.
static func cortador_local(b: Dictionary, parede: Dictionary) -> Dictionary:
	var m := cortador(b, parede)
	if m.is_empty():
		return m
	var centro := CMMapa.aabb_bloco(parede).get_center()
	var inv := Basis(Vector3.UP, CMFormas.giro_no(parede)).inverse()
	var v: Array = []
	for p in m["v"]:
		var l := inv * (CMMapa.v3(p) - centro)
		v.append([l.x, l.y, l.z])
	return {"v": v, "f": m["f"]}


## `m` (CMMalha da parede, normalizada por `tam`) menos os `cortadores` (caixas {centro, base, meio} e
## malhas {v, f} como as de `cortador_local`, misturadas). Só repassa a CMCsg.subtrair.
static func subtrair(m: Dictionary, tam: Vector3, cortadores: Array) -> Dictionary:
	return CMCsg.subtrair(m, tam, cortadores)


# --- moldura -------------------------------------------------------------------
# Em peças, como no Tiny Glade: nada estica. O contorno do furo é dividido em módulos de ~MODULO; nos
# trechos retos verticais as pedras alternam curta e longa (ombreira), nos inclinados e curvos ficam de
# largura igual (aduelas), a pedra do alto sai mais (fecho), e embaixo de uma janela entra um peitoril.
# Janela maior = mais pedras do mesmo tamanho, nunca pedras maiores.

const MODULO := 0.32
const JUNTA := 0.012
const K_LONGA := 1.45
const K_FECHO := 1.35
const SALIENCIA_FECHO := 0.025
const PEITORIL_SOBRA := 0.05
const PEITORIL_SALIENCIA := 0.03
## Quanto um vértice pode virar sem quebrar o trecho (graus): acima disso é quina e a pedra para ali.
const QUINA := 30.0


## As peças da moldura, em 2D (u, y) da planta: [{"pol": PackedVector2Array anti-horário, "tipo":
## "ombreira" | "aduela" | "fecho" | "peitoril", "sai": saliência extra}]. Vazio quando o bloco não recorta.
static func pecas_moldura(b: Dictionary, parede: Dictionary = {}) -> Array:
	var d := dados(b)
	if d.is_empty():
		return []
	var pol: PackedVector2Array = d["pol"]
	var n := pol.size()
	var ymin := INF
	var ymax := -INF
	for q in pol:
		ymin = minf(ymin, q.y)
		ymax = maxf(ymax, q.y)
	var base_parede := -INF
	if not parede.is_empty():
		base_parede = CMMapa.aabb_bloco(parede).position.y - CMMapa.aabb_bloco(b).get_center().y
	var porta := ymin <= base_parede + 0.05
	var embaixo := func(i: int) -> bool: return absf(pol[i].y - ymin) < LARGURA_MOLDURA and absf(pol[(i + 1) % n].y - ymin) < LARGURA_MOLDURA
	# Contorno de fora (meia-esquadria), como base da largura de cada pedra.
	var fora := PackedVector2Array()
	for i in n:
		var a := pol[(i - 1 + n) % n]
		var c := pol[i]
		var e := pol[(i + 1) % n]
		var n1 := Vector2((c - a).y, -(c - a).x).normalized()
		var n2 := Vector2((e - c).y, -(e - c).x).normalized()
		var bis := n1 + n2
		bis = n1 if bis.length() < 1e-4 else bis.normalized()
		if absf(c.y - ymin) < LARGURA_MOLDURA and (embaixo.call(i) or embaixo.call((i - 1 + n) % n)):
			# Pé: a pedra desce reta, sem ir para baixo do furo.
			fora.append(Vector2(c.x + signf(bis.x) * LARGURA_MOLDURA, c.y))
		else:
			fora.append(c + bis * (LARGURA_MOLDURA / maxf(bis.dot(n1), 0.34)))
	# Caminho aberto: começa no fim do trecho de baixo e dá a volta até o começo dele.
	var inicio := -1
	for i in n:
		if embaixo.call((i - 1 + n) % n) and not embaixo.call(i):
			inicio = i
			break
	var fechado := inicio == -1
	if fechado:
		inicio = 0
		for i in n:
			if pol[i].y < pol[inicio].y:
				inicio = i
	var cam: Array = [inicio]   # índices dos vértices, em ordem
	var k := inicio
	while true:
		if not fechado and embaixo.call(k):
			break
		k = (k + 1) % n
		cam.append(k)
		if k == inicio:
			break
	# Trechos: quebram nas quinas.
	var trechos: Array = [[cam[0]]]
	for t in range(1, cam.size()):
		var v: int = cam[t]
		trechos[trechos.size() - 1].append(v)
		if t < cam.size() - 1:
			var a := pol[cam[t - 1]]
			var c := pol[v]
			var e := pol[cam[t + 1]]
			var v1 := absf((c - a).x) < 0.002 * maxf((c - a).length(), 1.0)
			var v2 := absf((e - c).x) < 0.002 * maxf((e - c).length(), 1.0)
			# Quina, ou onde o reto vertical vira curva (nascença do arco): a ombreira para ali.
			if rad_to_deg(absf((c - a).angle_to(e - c))) > QUINA or v1 != v2:
				trechos.append([v])
	var pecas: Array = []
	var topo_feito := false
	# Fusão (lote 5): o lado colado na janela vizinha é o pilar, sem ombreira.
	var mod: Dictionary = b.get("modelo", {})
	var umin := INF
	var umax := -INF
	for q in pol:
		umin = minf(umin, q.x)
		umax = maxf(umax, q.x)
	for tr: Array in trechos:
		var xm := (pol[tr[0]].x + pol[tr[tr.size() - 1]].x) * 0.5
		var reto_v := absf(pol[tr[0]].x - pol[tr[tr.size() - 1]].x) < 0.01
		if reto_v and ((float(mod.get("_dir", 0.0)) > 0.0 and absf(xm - umax) < 0.01) or (float(mod.get("_esq", 0.0)) > 0.0 and absf(xm - umin) < 0.01)):
			continue
		# E o alto do pilar (trecho todo dentro da faixa da fusão) também fica sem pedra.
		var fd := float(mod.get("_dir", 0.0))
		var fe := float(mod.get("_esq", 0.0))
		var na_faixa := true
		for v in tr:
			if not ((fd > 0.0 and pol[v].x >= umax - fd - 0.005) or (fe > 0.0 and pol[v].x <= umin + fe + 0.005)):
				na_faixa = false
		if na_faixa:
			continue
		var comp := [0.0]
		for t in range(1, tr.size()):
			comp.append(comp[t - 1] + pol[tr[t]].distance_to(pol[tr[t - 1]]))
		var L: float = comp[comp.size() - 1]
		if L < 1e-4:
			continue
		var vertical := absf(pol[tr[tr.size() - 1]].x - pol[tr[0]].x) < 0.02 * L + 0.01
		var tem_topo := false
		for v in tr:
			if absf(pol[v].y - ymax) < 0.01:
				tem_topo = true
		var qtd := maxi(1, int(round(L / MODULO)))
		var topo_no_meio := tem_topo and absf(pol[tr[0]].y - ymax) > 0.01 and absf(pol[tr[tr.size() - 1]].y - ymax) > 0.01
		if topo_no_meio and qtd % 2 == 0:
			qtd += 1   # arco: a pedra do meio fica no alto
		for p in qtd:
			var s0 := L * p / qtd + (JUNTA * 0.5 if p > 0 or not fechado else JUNTA * 0.5)
			var s1 := L * (p + 1) / qtd - JUNTA * 0.5
			var tipo := "ombreira" if vertical else "aduela"
			var kk := (K_LONGA if p % 2 == 1 else 1.0) if vertical else 1.0
			var sai := 0.0
			var fecho := false
			if not vertical and tem_topo:
				if topo_no_meio and p == qtd / 2:
					fecho = true
				elif not topo_no_meio and ((absf(pol[tr[0]].y - ymax) < 0.01 and p == 0) or (absf(pol[tr[tr.size() - 1]].y - ymax) < 0.01 and p == qtd - 1)):
					fecho = true
			if fecho:
				tipo = "fecho"
				kk = K_FECHO
				sai = SALIENCIA_FECHO
				topo_feito = true
			var dentro_l := _amostrar(pol, tr, comp, s0, s1)
			var fora_l := _amostrar(fora, tr, comp, s0, s1)
			var q := PackedVector2Array()
			for t in dentro_l.size():
				q.append(dentro_l[t])
			for t in range(fora_l.size() - 1, -1, -1):
				q.append(dentro_l[t] + (fora_l[t] - dentro_l[t]) * kk)
			if Geometry2D.is_polygon_clockwise(q):
				q.reverse()
			pecas.append({"pol": q, "tipo": tipo, "sai": sai})
	# Peitoril: só em janela (furo que não chega no chão), quando há trecho de baixo e se couber
	# (precisa de parede embaixo para a pedra e de uma janela com pelo menos 40 cm).
	var cabe := (ymin - LARGURA_MOLDURA * 1.2 >= base_parede) and (umax - umin) >= 0.4
	if not porta and not fechado and cabe:
		var x0 := INF
		var x1 := -INF
		for i in n:
			if embaixo.call(i):
				x0 = minf(x0, minf(pol[i].x, pol[(i + 1) % n].x))
				x1 = maxf(x1, maxf(pol[i].x, pol[(i + 1) % n].x))
		var m := LARGURA_MOLDURA + PEITORIL_SOBRA
		var y1 := ymin - JUNTA * 0.5
		var y0 := ymin - LARGURA_MOLDURA * 1.2
		pecas.append({"pol": PackedVector2Array([Vector2(x0 - m, y0), Vector2(x1 + m, y0), Vector2(x1 + m, y1), Vector2(x0 - m, y1)]), "tipo": "peitoril", "sai": PEITORIL_SALIENCIA})
	return pecas


## Pontos do caminho `tr` (índices em `pts`, com comprimentos acumulados `comp`) entre as distâncias s0 e s1.
static func _amostrar(pts: PackedVector2Array, tr: Array, comp: Array, s0: float, s1: float) -> PackedVector2Array:
	var r := PackedVector2Array()
	r.append(_ponto_em(pts, tr, comp, s0))
	for t in tr.size():
		if comp[t] > s0 + 1e-5 and comp[t] < s1 - 1e-5:
			r.append(pts[tr[t]])
	r.append(_ponto_em(pts, tr, comp, s1))
	return r


static func _ponto_em(pts: PackedVector2Array, tr: Array, comp: Array, s: float) -> Vector2:
	for t in range(1, tr.size()):
		if s <= comp[t] or t == tr.size() - 1:
			var l: float = comp[t] - comp[t - 1]
			var f := 0.0 if l < 1e-6 else clampf((s - comp[t - 1]) / l, 0.0, 1.0)
			return pts[tr[t - 1]].lerp(pts[tr[t]], f)
	return pts[tr[0]]


## A moldura em peças, nas duas faces da parede: cada peça sai SALIENCIA_MOLDURA (+ a dela) da face e
## entra ENTRADA_MOLDURA nela. Malha no espaço do NÓ do bloco do modelo (filho direto dele, transform
## identidade), cor plana com um leve tom diferente por pedra. Vazia quando o bloco não recorta.
static func moldura(b: Dictionary, parede: Dictionary = {}, cor: Color = COR_MOLDURA) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var d := dados(b)
	if d.is_empty():
		return mesh
	var pecas := pecas_moldura(b, parede)
	if pecas.is_empty():
		return mesh
	var giro := _planta_para_bloco(b)
	var faces: Array = alcance_furo(b, d, parede)["faces"]   # só onde o furo abre
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # cor plana: normal por face
	var idx := 0
	for pc in pecas:
		var tom := 1.0 + (float(hash(idx * 7919) % 9) - 4.0) * 0.012
		if CMAlvenaria.desgaste(parede):
			# Lote 6: com desgaste na parede, umas pedras da moldura escurecem (sorteio fixo por pedra).
			var sorte := float(posmod(hash(idx * 31337 + 5), 1000)) / 1000.0
			if sorte < 0.35:
				tom *= 1.0 - CMAlvenaria.DESGASTE_MAX * (0.4 + sorte)
		st.set_color(Color(cor.r * tom, cor.g * tom, cor.b * tom))
		idx += 1
		for lado: Vector2 in faces:
			var face := lado.x
			var s := lado.y
			_prisma(st, pc["pol"], face - s * ENTRADA_MOLDURA, face + s * (SALIENCIA_MOLDURA + float(pc["sai"])), d, giro)
	st.generate_normals()
	st.commit(mesh)
	if mesh.get_surface_count() > 0:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.9
		mesh.surface_set_material(0, mat)
	return mesh


## Prisma do polígono `q` (u, y) entre as profundidades p0 e p1, com as faces para fora.
static func _prisma(st: SurfaceTool, q: PackedVector2Array, p0: float, p1: float, d: Dictionary, giro: Basis) -> void:
	var P := func(v: Vector2, p: float) -> Vector3: return giro * _na_planta(d, v.x, v.y, p)
	var eixo := giro * _na_planta(d, 0, 0, 1) * signf(p1 - p0)
	var tri := Geometry2D.triangulate_polygon(q)
	for i in range(0, tri.size(), 3):
		_tri(st, P.call(q[tri[i]], p1), P.call(q[tri[i + 1]], p1), P.call(q[tri[i + 2]], p1), eixo)
		_tri(st, P.call(q[tri[i]], p0), P.call(q[tri[i + 1]], p0), P.call(q[tri[i + 2]], p0), -eixo)
	var n := q.size()
	for i in n:
		var j := (i + 1) % n
		var lado := Vector2(q[j].y - q[i].y, q[i].x - q[j].x)
		_quad(st, P.call(q[i], p0), P.call(q[j], p0), P.call(q[j], p1), P.call(q[i], p1), giro * _na_planta(d, lado.x, lado.y, 0))


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, fora: Vector3) -> void:
	if (b - a).cross(c - a).dot(fora) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Quadrado com a frente para `fora` (vira se precisar).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, fora: Vector3) -> void:
	var nn := (b - a).cross(c - a)
	if nn.length_squared() < 1e-12:
		nn = (c - a).cross(d - a)
	# Godot: frente = sentido horário visto de fora.
	if nn.dot(fora) > 0.0:
		var t := b
		b = d
		d = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)
