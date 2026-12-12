@tool
class_name CMProcedural
extends RefCounted
## Presets procedurais de porta, janela e arco (encaixes lote 4), como no Tiny Glade: o modelo é REFEITO
## no tamanho do bloco, nunca esticado. Caixilho, montantes e tábuas têm espessura fixa; o que cresce
## é a QUANTIDADE (mais vidros, mais tábuas, duas folhas), e o que não cabe some (o arco vira reto).
##
## No mapa: `bloco.modelo = {"cena": "procedural:janela" | "procedural:porta" | "procedural:arco",
## "topo": "reto" | "arco" | "ogiva"}`. A silhueta do furo sai exata daqui (CMRecorte).
## Espaço do nó gerado: base no chão do bloco (y = 0), centrado em X/Z, largura no eixo largo do
## bloco e profundidade no fino — quem usa só o desloca -tam.y/2 (não aplica o ajuste de esticar).

const PREFIXO := "procedural:"
const TIPOS := ["janela", "porta", "arco"]
const TOPOS := ["reto", "arco", "ogiva"]
const NOMES := {"janela": "Janela procedural", "porta": "Porta procedural", "arco": "Arco procedural"}
const TAMANHO_PADRAO := {"janela": [1.2, 2.0, 0.3], "porta": [1.2, 2.4, 0.3], "arco": [1.6, 2.6, 0.5]}

const CAIXILHO := 0.08       # largura do caixilho (todas as peças de madeira em volta)
const MONTANTE := 0.05       # largura de montantes e travessas
const VAO_COLUNA := 0.5      # um montante a cada ~0,5 m de vidro
const VAO_LINHA := 0.75      # uma travessa a cada ~0,75 m
const PROF_MAX := 0.16       # profundidade máxima do caixilho
const TABUA := 0.2           # largura de uma tábua da porta
const FOLHA_DUPLA := 1.3     # porta mais larga que isto vira duas folhas
const SEG_ARCO := 0.16       # comprimento alvo de cada segmento do arco (low poly)
const COR_MADEIRA := Color("482a3e")
const COR_MADEIRA_CLARA := Color("72535f")
const COR_PEDRA := Color("8c7dad")
const COR_VIDRO := Color("9b5cff")
const COR_FERRO := Color("2b2433")
## Lote 5: janela cuja base fica a menos disto da base da parede vira porta (e desce até o chão).
const LIMIAR_PORTA := 0.2
## Janelas na mesma parede, alinhadas, a menos disto uma da outra se fundem: o vão entre elas vira um
## pilar de pedra e as duas ficam num furo só (como as janelas duplas e triplas do Tiny Glade).
const FUSAO := 0.4
const FUSAO_ALINHAMENTO := 0.12


static func eh(cena: String) -> bool:
	return cena.begins_with(PREFIXO) and cena.trim_prefix(PREFIXO) in TIPOS


static func tipo(modelo: Dictionary) -> String:
	var t := str(modelo.get("cena", "")).trim_prefix(PREFIXO)
	if t == "janela" and bool(modelo.get("_porta", false)):
		return "porta"   # lote 5: janela arrastada até o chão vira porta
	return t


static func topo(modelo: Dictionary) -> String:
	var t := str(modelo.get("topo", "ogiva" if tipo(modelo) == "janela" else "arco"))
	return t if t in TOPOS else "reto"


## Largura, altura e profundidade do preset no bloco, e o eixo largo (0 = X, 2 = Z).
static func medidas(tam: Vector3) -> Dictionary:
	var eixo_u := 0 if tam.x >= tam.z else 2
	return {"l": tam[eixo_u], "a": tam.y, "p": tam[2 - eixo_u], "eixo_u": eixo_u}


## Topo que cabe: o arco precisa de meia largura de altura acima de um trecho reto mínimo; a ogiva de
## 0,8 × a largura. Sem espaço, cai para o mais baixo que couber.
static func topo_que_cabe(t: String, l: float, a: float) -> String:
	if t == "ogiva" and a < l * 0.8 + 0.4:
		t = "arco"
	if t == "arco" and a < l * 0.5 + 0.3:
		t = "reto"
	return t


## Contorno (x, y) anti-horário: base em y = 0, de -l/2 a l/2, topo conforme `t`.
static func contorno(l: float, a: float, t: String) -> PackedVector2Array:
	t = topo_que_cabe(t, l, a)
	var r := PackedVector2Array([Vector2(-l * 0.5, 0), Vector2(l * 0.5, 0)])
	match t:
		"reto":
			r.append(Vector2(l * 0.5, a))
			r.append(Vector2(-l * 0.5, a))
		"arco":
			var raio := l * 0.5
			var mola := a - raio   # nascença do arco
			var n := clampi(int(round(PI * raio / SEG_ARCO)), 6, 20)
			for i in n + 1:
				var ang := PI * i / n
				r.append(Vector2(raio * cos(ang), mola + raio * sin(ang)))
		"ogiva":
			# Arco quebrado equilátero achatado: dois arcos de raio 0,8·l que se encontram no alto.
			var raio := l * 0.8
			var alt := sqrt(raio * raio - (raio - l * 0.5) * (raio - l * 0.5))
			var mola := a - alt
			var ang0 := acos((raio - l * 0.5) / raio)
			var n := clampi(int(round(raio * ang0 / SEG_ARCO)), 3, 10)
			for i in n + 1:
				# lado direito: centro em (l/2 - raio, mola), de 0 até ang0
				var ang := ang0 * i / n
				r.append(Vector2(l * 0.5 - raio + raio * cos(ang), mola + raio * sin(ang)))
			for i in range(n - 1, -1, -1):
				var ang := ang0 * i / n
				r.append(Vector2(-(l * 0.5 - raio + raio * cos(ang)), mola + raio * sin(ang)))
	return _sem_repetidos(r)


## O contorno com as faixas da fusão (`_esq`, `_dir`) em toda a altura: o pilar as preenche.
static func _contorno_fundido(modelo: Dictionary, l: float, a: float) -> PackedVector2Array:
	var q := contorno(l, a, topo(modelo))
	var esq := float(modelo.get("_esq", 0.0))
	var dir := float(modelo.get("_dir", 0.0))
	if esq <= 0.0 and dir <= 0.0:
		return q
	var ret := PackedVector2Array([Vector2(-l * 0.5 - esq, 0), Vector2(l * 0.5 + dir, 0), Vector2(l * 0.5 + dir, a), Vector2(-l * 0.5 - esq, a)])
	var faixas: Array = []
	if dir > 0.0:
		faixas.append(PackedVector2Array([Vector2(l * 0.5 - 0.001, 0), Vector2(l * 0.5 + dir, 0), Vector2(l * 0.5 + dir, a), Vector2(l * 0.5 - 0.001, a)]))
	if esq > 0.0:
		faixas.append(PackedVector2Array([Vector2(-l * 0.5 - esq, 0), Vector2(-l * 0.5 + 0.001, 0), Vector2(-l * 0.5 + 0.001, a), Vector2(-l * 0.5 - esq, a)]))
	for f in faixas:
		var u := Geometry2D.merge_polygons(q, f)
		for x in u:
			if not Geometry2D.is_polygon_clockwise(x):
				q = x
				break
	return _sem_repetidos(q)


static func _sem_repetidos(q: PackedVector2Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for p in q:
		if r.is_empty() or r[r.size() - 1].distance_to(p) > 1e-4:
			r.append(p)
	if r.size() > 1 and r[0].distance_to(r[r.size() - 1]) < 1e-4:
		r.remove_at(r.size() - 1)
	return r


# --- lote 5: o preset conforme os vizinhos ------------------------------------

## Os recortadores de uma parede como o gerador deve usá-los: {id: bloco efetivo}. Só os presets
## procedurais mudam (os outros voltam iguais):
## - janela com a base a menos de LIMIAR_PORTA da base da parede vira porta e desce até ela;
## - janelas alinhadas a menos de FUSAO uma da outra se fundem: cada uma ganha `_esq`/`_dir` (metade do
##   vão até a vizinha, no eixo largo da parede), o furo das duas vira um só e o vão vira pilar.
## O bloco efetivo serve para tudo do recortador naquela parede: nó (CMProcedural.no), cortador e moldura.
static func efetivar(parede: Dictionary, recortadores: Array) -> Dictionary:
	var r := {}
	var pa := CMMapa.aabb_bloco(parede)
	var tp := CMFormas.tamanho_local(parede)
	var eixo_p := 0 if tp.x >= tp.z else 2   # eixo largo da parede (no mundo, giro em múltiplos de 90°)
	if CMFormas.giro_livre(parede) or CMFormas.quadrante_impar(parede):
		eixo_p = 2 - eixo_p
	var janelas: Array = []
	for b in recortadores:
		var e: Dictionary = b.duplicate(true)
		r[str(b["id"])] = e
		var m = e.get("modelo")
		if typeof(m) != TYPE_DICTIONARY or not eh(str(m.get("cena", ""))) or str(m["cena"]).trim_prefix(PREFIXO) != "janela":
			continue
		var ab := CMMapa.aabb_bloco(e)
		if ab.position.y - pa.position.y < LIMIAR_PORTA:
			m["_porta"] = true
			e["min"] = [ab.position.x, pa.position.y, ab.position.z]
			e["max"] = [ab.end.x, ab.end.y, ab.end.z]
			continue
		# A janela precisa estar de frente para a parede (largura no eixo largo dela).
		var tb := ab.size
		if (tb.x >= tb.z) != (eixo_p == 0):
			continue
		janelas.append(e)
	janelas.sort_custom(func(a, b): return CMMapa.aabb_bloco(a).position[eixo_p] < CMMapa.aabb_bloco(b).position[eixo_p])
	for i in range(janelas.size() - 1):
		var a: Dictionary = janelas[i]
		var b: Dictionary = janelas[i + 1]
		var aa := CMMapa.aabb_bloco(a)
		var bb := CMMapa.aabb_bloco(b)
		var vao := bb.position[eixo_p] - aa.end[eixo_p]
		if vao < -0.001 or vao > FUSAO:
			continue
		if absf(aa.position.y - bb.position.y) > FUSAO_ALINHAMENTO or absf(aa.end.y - bb.end.y) > FUSAO_ALINHAMENTO * 2.0:
			continue
		# Lado "dir" = sentido + do eixo largo da parede, já no 2D do preset (u cresce com o eixo).
		a["modelo"]["_dir"] = vao * 0.5
		b["modelo"]["_esq"] = vao * 0.5
	return r


## A silhueta do furo no 2D (u, y) da PLANTA do bloco (centrado em y) e a faixa de profundidade.
static func silhueta(modelo: Dictionary, tam: Vector3) -> Dictionary:
	var m := medidas(tam)
	var q := _contorno_fundido(modelo, m["l"], m["a"])
	var r := PackedVector2Array()
	for p in q:
		r.append(Vector2(p.x, p.y - m["a"] * 0.5))
	return {"pol": r, "eixo_u": m["eixo_u"], "prof": Vector2(-m["p"] * 0.5, m["p"] * 0.5)}


## Contagens do que foi montado (para testes e para a dica do painel).
static func resumo(modelo: Dictionary, tam: Vector3) -> Dictionary:
	var m := medidas(tam)
	var t := topo_que_cabe(topo(modelo), m["l"], m["a"])
	var dentro_l: float = m["l"] - 2.0 * CAIXILHO
	var r := {"topo": t, "colunas": 0, "linhas": 0, "tabuas": 0, "folhas": 0}
	match tipo(modelo):
		"janela":
			r["colunas"] = maxi(1, int(round(dentro_l / VAO_COLUNA)))
			r["linhas"] = maxi(1, int(round(_altura_reta(m["l"], m["a"], t) / VAO_LINHA)))
		"porta":
			r["folhas"] = 2 if dentro_l > FOLHA_DUPLA else 1
			r["tabuas"] = maxi(2, int(round(dentro_l / TABUA)))
	return r


static func _altura_reta(l: float, a: float, t: String) -> float:
	match t:
		"arco":
			return a - l * 0.5 - CAIXILHO
		"ogiva":
			var raio := l * 0.8
			return a - sqrt(raio * raio - (raio - l * 0.5) * (raio - l * 0.5)) - CAIXILHO
	return a - 2.0 * CAIXILHO


# --- montagem ------------------------------------------------------------------

## O nó do preset no tamanho `tam` (local do bloco: base em y = 0). Malhas por material.
static func no(modelo: Dictionary, tam: Vector3) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Procedural"
	var m := medidas(tam)
	var l: float = m["l"]
	var a: float = m["a"]
	var pr: float = minf(m["p"], PROF_MAX)
	var t := topo_que_cabe(topo(modelo), l, a)
	var fora := contorno(l, a, t)
	var dentro := _encolher_base(fora, CAIXILHO, tipo(modelo) != "janela")
	var mats := {}   # cor → SurfaceTool
	var tp := tipo(modelo)
	if tp == "arco":
		# Só a moldura de pedra: o furo e a moldura do CMRecorte fazem o resto.
		_anel(_st(mats, COR_PEDRA), fora, dentro, -m["p"] * 0.5, m["p"] * 0.5)
	else:
		_anel(_st(mats, COR_MADEIRA), fora, dentro, -pr * 0.5, pr * 0.5)
	if tp == "janela":
		var ext := _caixa2d(dentro)
		var vid := _st(mats, COR_VIDRO)
		_prisma(vid, dentro, -0.006, 0.006)
		var res := resumo(modelo, tam)
		var nc: int = res["colunas"]
		var nl: int = res["linhas"]
		var madeira := _st(mats, COR_MADEIRA)
		for k in range(1, nc):
			var x := ext.position.x + ext.size.x * k / nc
			_barra(madeira, dentro, Rect2(x - MONTANTE * 0.5, ext.position.y - 1, MONTANTE, ext.size.y + 2), -pr * 0.35, pr * 0.35)
		var alt_reta := _altura_reta(l, a, t)
		for k in range(1, nl):
			var y := ext.position.y + alt_reta * k / nl
			_barra(madeira, dentro, Rect2(ext.position.x - 1, y - MONTANTE * 0.5, ext.size.x + 2, MONTANTE), -pr * 0.35, pr * 0.35)
		# Nascença do arco: uma travessa onde o reto acaba (só com topo curvo).
		if t != "reto":
			_barra(madeira, dentro, Rect2(ext.position.x - 1, ext.position.y + alt_reta - MONTANTE * 0.5, ext.size.x + 2, MONTANTE), -pr * 0.35, pr * 0.35)
	elif tp == "porta":
		var ext := _caixa2d(dentro)
		var res := resumo(modelo, tam)
		var nt: int = res["tabuas"]
		var folhas: int = res["folhas"]
		for k in nt:
			var x0 := ext.position.x + ext.size.x * k / nt + 0.004
			var x1 := ext.position.x + ext.size.x * (k + 1) / nt - 0.004
			var cor := COR_MADEIRA_CLARA if k % 2 == 0 else COR_MADEIRA_CLARA.darkened(0.08)
			# Tábuas um pouco recuadas uma da outra dão o relevo das juntas.
			var z := 0.012 if k % 3 == 1 else 0.0
			_barra(_st(mats, cor), dentro, Rect2(x0, ext.position.y, x1 - x0, ext.size.y + 2), -pr * 0.25 + z, pr * 0.25 + z)
		# Travessas (atrás e na frente) a alturas fixas do chão e do alto do reto, e a junta das folhas.
		var madeira := _st(mats, COR_MADEIRA)
		var alt_reta := _altura_reta(l, a, t)
		for y in [0.35, alt_reta - 0.25]:
			if y > 0.2 and y < alt_reta:
				for s in [-1.0, 1.0]:
					_barra(madeira, dentro, Rect2(ext.position.x - 1, y - 0.06, ext.size.x + 2, 0.12), s * pr * 0.25, s * (pr * 0.25 + 0.025))
		var ferro := _st(mats, COR_FERRO)
		var xs: Array = [ext.position.x + ext.size.x * 0.82] if folhas == 1 else [-0.12, 0.12]
		if folhas == 2:
			_barra(madeira, dentro, Rect2(-MONTANTE * 0.5, ext.position.y - 1, MONTANTE, ext.size.y + 2), -pr * 0.3, pr * 0.3)
		for x in xs:
			# Argola: um quadrado de ferro fixo (tamanho fixo, a 1 m do chão).
			_prisma(ferro, PackedVector2Array([Vector2(x - 0.04, 0.96), Vector2(x + 0.04, 0.96), Vector2(x + 0.04, 1.04), Vector2(x - 0.04, 1.04)]), pr * 0.25, pr * 0.25 + 0.03)
	# Pilar da fusão: meia coluna de pedra em cada faixa, na profundidade toda do bloco.
	for lado: float in [-1.0, 1.0]:
		var larg := float(modelo.get("_dir" if lado > 0 else "_esq", 0.0))
		if larg > 0.0:
			var x0: float = l * 0.5 * lado
			var x1: float = x0 + larg * lado
			var q := PackedVector2Array([Vector2(minf(x0, x1), 0), Vector2(maxf(x0, x1), 0), Vector2(maxf(x0, x1), a), Vector2(minf(x0, x1), a)])
			_prisma(_st(mats, COR_PEDRA), q, -m["p"] * 0.5, m["p"] * 0.5)
	for cor in mats:
		var st: SurfaceTool = mats[cor]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = "Parte%d" % raiz.get_child_count()
		mi.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = cor
		mat.roughness = 0.9
		if cor == COR_VIDRO:
			mat.emission_enabled = true
			mat.emission = cor
			mi.name = "Vidro"
		mi.material_override = mat
		raiz.add_child(mi)
	if m["eixo_u"] == 2:
		raiz.rotation.y = -PI * 0.5   # largura em Z
	return raiz


static func _st(mats: Dictionary, cor: Color) -> SurfaceTool:
	if not mats.has(cor):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		mats[cor] = st
	return mats[cor]


static func _caixa2d(q: PackedVector2Array) -> Rect2:
	var r := Rect2(q[0], Vector2.ZERO)
	for p in q:
		r = r.expand(p)
	return r


## Encolhe o contorno (meia-esquadria); com `sem_pe`, a base fica no chão (porta e arco não têm soleira).
static func _encolher_base(q: PackedVector2Array, d: float, sem_pe: bool) -> PackedVector2Array:
	var r := CMAlvenaria._encolher(q, d)
	if sem_pe:
		for i in r.size():
			if q[i].y < 1e-4:
				r[i].y = 0.0
	return r


## Barra retangular cortada pelo contorno de dentro (montante, travessa, tábua).
static func _barra(st: SurfaceTool, dentro: PackedVector2Array, ret: Rect2, z0: float, z1: float) -> void:
	var q := PackedVector2Array([ret.position, Vector2(ret.end.x, ret.position.y), ret.end, Vector2(ret.position.x, ret.end.y)])
	for p in Geometry2D.intersect_polygons(q, dentro):
		if not Geometry2D.is_polygon_clockwise(p):
			_prisma(st, p, z0, z1)


## Prisma do polígono anti-horário (x, y) entre as profundidades z0 e z1 (z1 > z0).
static func _prisma(st: SurfaceTool, q: PackedVector2Array, z0: float, z1: float) -> void:
	var tri := Geometry2D.triangulate_polygon(q)
	for i in range(0, tri.size(), 3):
		CMRecorte._tri(st, Vector3(q[tri[i]].x, q[tri[i]].y, z1), Vector3(q[tri[i + 1]].x, q[tri[i + 1]].y, z1), Vector3(q[tri[i + 2]].x, q[tri[i + 2]].y, z1), Vector3.BACK)
		CMRecorte._tri(st, Vector3(q[tri[i]].x, q[tri[i]].y, z0), Vector3(q[tri[i + 1]].x, q[tri[i + 1]].y, z0), Vector3(q[tri[i + 2]].x, q[tri[i + 2]].y, z0), Vector3.FORWARD)
	var n := q.size()
	for i in n:
		var j := (i + 1) % n
		var nl := Vector3(q[j].y - q[i].y, q[i].x - q[j].x, 0)
		CMRecorte._quad(st, Vector3(q[i].x, q[i].y, z0), Vector3(q[j].x, q[j].y, z0), Vector3(q[j].x, q[j].y, z1), Vector3(q[i].x, q[i].y, z1), nl)


## Anel entre o contorno de fora e o de dentro (mesma contagem de pontos), de z0 a z1.
static func _anel(st: SurfaceTool, fora: PackedVector2Array, dentro: PackedVector2Array, z0: float, z1: float) -> void:
	var n := fora.size()
	for i in n:
		var j := (i + 1) % n
		var a := fora[i]
		var b := fora[j]
		var c := dentro[j]
		var d := dentro[i]
		if maxf(maxf(a.y, b.y), maxf(c.y, d.y)) < 1e-4:
			continue   # base de porta e arco: não há anel ali
		for z in [z0, z1]:
			var nz := Vector3.BACK if z == z1 else Vector3.FORWARD
			CMRecorte._quad(st, Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3(d.x, d.y, z), nz)
		var nf := Vector3(b.y - a.y, a.x - b.x, 0)
		CMRecorte._quad(st, Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1), nf)
		CMRecorte._quad(st, Vector3(d.x, d.y, z0), Vector3(c.x, c.y, z0), Vector3(c.x, c.y, z1), Vector3(d.x, d.y, z1), -nf)
