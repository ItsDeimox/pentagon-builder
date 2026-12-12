@tool
class_name CMAlvenaria
extends RefCounted
## Alvenaria geométrica em volta dos furos (encaixes lote 3). Nada de textura: cada pedra é um bloco
## de verdade em relevo na face da parede, com chanfro reto de 1 segmento e tom próprio. As fiadas se
## ajustam à altura da parede (nunca meia fiada), as pedras ao comprimento (nunca esticam mais que um
## pouco), as fiadas alternam (aparelho corrido) e se amarram nas quatro quinas. Perto de um
## furo as pedras são CORTADAS pelo contorno da moldura, como no Tiny Glade.
##
## Interruptor por parede: `bloco.alvenaria = "contorno"` (só uma faixa de pedras em volta dos furos e
## as quinas) ou `"parede"` (a face inteira). Sem o campo, nada. Só vale em caixa sem malha editada
## (o chamador confere: a cópia furada pelo encaixe já chega com "malha").
## A malha sai no espaço da PLANTA da parede (centro da AABB, sem o giro): quem usa põe num
## MeshInstance3D filho do nó da parede com rotation.y = CMFormas.giro_no(parede), como a "Malha".

const MODOS := ["contorno", "parede"]
const FIADA := 0.24          # altura alvo de uma fiada (m)
const PEDRA := 0.48          # comprimento alvo de uma pedra (m)
const JUNTA := 0.014
const RELEVO := 0.022        # quanto a pedra sai da face
const CHANFRO := 0.008
const BANDA := 0.55          # "contorno": até onde as pedras vão a partir da moldura
const FACE_CHEIA := 1.3      # "contorno": face até esta largura (ponta de parede) leva a fiada toda
const MEIO_MINIMO := 0.18    # sobra menor que isto entre as quinas não vira pedra do meio
const SOBRA_FURO := 0.01     # folga entre a pedra cortada e a moldura
const AREA_MINIMA := 0.003   # lascas menores que isso não viram pedra
const MAX_TRIANGULOS := 24000   # "parede" acima disto volta a "contorno"
const COR_PEDRA := Color("6e5c8a")
const VARIACAO := 0.07       # ± no tom de cada pedra
## Lote 6, desgaste (desligado por padrão; `bloco.desgaste = true` liga por parede): perto dos furos
## algumas pedras escurecem, mais quanto mais perto. Só o tom de cada pedra muda (cor plana).
const DESGASTE_ALCANCE := 0.9   # até onde o desgaste chega a partir do contorno do furo + moldura
const DESGASTE_MAX := 0.22      # o quanto uma pedra colada no furo pode escurecer
const DESGASTE_CHANCE := 0.65   # nem toda pedra perto desgasta (fica irregular)


static func desgaste(parede: Dictionary) -> bool:
	return bool(parede.get("desgaste", false))


## Fator de tom pelo desgaste de uma pedra de centro `c` (2D da face), com sorteio fixo pela `semente`.
static func fator_desgaste(c: Vector2, proib: Array, semente: int) -> float:
	var dist := INF
	for o: PackedVector2Array in proib:
		if Geometry2D.is_point_in_polygon(c, o):
			dist = 0.0
			break
		for i in o.size():
			var p := Geometry2D.get_closest_point_to_segment(c, o[i], o[(i + 1) % o.size()])
			dist = minf(dist, c.distance_to(p))
	if dist >= DESGASTE_ALCANCE:
		return 1.0
	var sorte := float(posmod(hash(semente * 92821 + 17), 1000)) / 1000.0
	var perto := 1.0 - dist / DESGASTE_ALCANCE
	if sorte > DESGASTE_CHANCE * (0.4 + 0.6 * perto):
		return 1.0
	return 1.0 - DESGASTE_MAX * perto * (0.6 + 0.4 * sorte / DESGASTE_CHANCE)


static func modo(parede: Dictionary) -> String:
	var m := str(parede.get("alvenaria", ""))
	return m if m in MODOS else ""


## As quatro faces de pé da caixa: as duas compridas ("-", "+") e as duas pontas ("p-", "p+").
const FACES := ["-", "+", "p-", "p+"]


## Referencial de uma face no espaço da planta da parede: {"ao_longo": índice do eixo do 2D, "normal": índice do
## eixo da face, "s": lado (±1), "plano": onde a face está no eixo normal, "largura": medida ao longo}.
static func face_info(parede: Dictionary, face: String) -> Dictionary:
	var tam := CMFormas.tamanho_local(parede)
	var eixo_u := 0 if tam.x >= tam.z else 2
	var s := -1.0 if face.ends_with("-") else 1.0
	if face.begins_with("p"):
		return {"ao_longo": 2 - eixo_u, "normal": eixo_u, "s": s, "plano": tam[eixo_u] * 0.5, "largura": tam[2 - eixo_u]}
	return {"ao_longo": eixo_u, "normal": 2 - eixo_u, "s": s, "plano": tam[2 - eixo_u] * 0.5, "largura": tam[eixo_u]}


## Contornos que as pedras não podem invadir, no 2D (ao longo, y) de uma face da parede: furo + moldura de cada
## recortador (CMRecorte, só os de frente para a parede, nas faces compridas) e a SEÇÃO de cada vão no plano da
## face (AABB ou caixa orientada): um vão que não chega à face não tira pedra dela, e o vão girado tira só o que
## corta de verdade. `face` vazio: a união das duas faces compridas.
static func proibidos(parede: Dictionary, recortadores: Array, vaos: Array = [], face: String = "") -> Array:
	if face == "":
		var ambas: Array = _brutos(parede, recortadores, vaos, "-")
		ambas.append_array(_brutos(parede, recortadores, vaos, "+"))
		return _juntar(ambas)
	return _juntar(_brutos(parede, recortadores, vaos, face))


static func _brutos(parede: Dictionary, recortadores: Array, vaos: Array, face: String) -> Array:
	var r: Array = []
	var cp := CMMapa.aabb_bloco(parede).get_center()
	var giro_p := CMFormas.giro_no(parede)
	var inv := Basis(Vector3.UP, giro_p).inverse()
	var fi := face_info(parede, face)
	var al: int = fi["ao_longo"]
	var nr: int = fi["normal"]
	var tam := CMFormas.tamanho_local(parede)
	var eixo_u := 0 if tam.x >= tam.z else 2
	if not face.begins_with("p"):
		var normal_p := Basis(Vector3.UP, giro_p) * (Vector3.BACK if eixo_u == 0 else Vector3.RIGHT)
		for b in recortadores:
			var d := CMRecorte.dados(b)
			if d.is_empty() or absf(CMRecorte.normal(b).dot(normal_p)) < 0.98:
				continue
			var cb := CMMapa.aabb_bloco(b).get_center()
			var gb := Basis(Vector3.UP, CMFormas.giro_no(b))
			var partes: Array = [d["pol"]]
			for pc in CMRecorte.pecas_moldura(b, parede):
				partes.append(pc["pol"])
			for q: PackedVector2Array in partes:
				var w := PackedVector2Array()
				for v in q:
					var p3 := CMRecorte._na_planta(d, v.x, v.y, 0.0)
					var l := inv * (cb + gb * p3 - cp)
					w.append(Vector2(l[al], l.y))
				if Geometry2D.is_polygon_clockwise(w):
					w.reverse()
				r.append(w)
	# Plano da face um pouco para dentro: o vão precisa entrar na parede para abrir a face.
	var plano: float = float(fi["s"]) * (float(fi["plano"]) - 0.005)
	var tira := PackedVector2Array([Vector2(-1.0e4, plano - 0.001), Vector2(1.0e4, plano - 0.001), Vector2(1.0e4, plano + 0.001), Vector2(-1.0e4, plano + 0.001)])
	for a in vaos:
		var c: Vector3
		var h: Vector3
		var g: float
		if typeof(a) == TYPE_DICTIONARY:
			c = a["c"]
			h = a["h"]
			g = float(a["g"])
		else:
			c = (a as AABB).get_center()
			h = (a as AABB).size * 0.5
			g = 0.0
		var cl: Vector3 = inv * (c - cp)
		var base_l := Basis(Vector3.UP, g - giro_p)
		# A pegada do vão na planta, no 2D (ao longo, normal), cortada pela linha da face.
		var pe := PackedVector2Array()
		for k in 4:
			var sx := -1.0 if k == 0 or k == 3 else 1.0
			var sz := -1.0 if k < 2 else 1.0
			var lp: Vector3 = cl + base_l * Vector3(sx * h.x, 0, sz * h.z)
			pe.append(Vector2(lp[al], lp[nr]))
		if Geometry2D.is_polygon_clockwise(pe):
			pe.reverse()
		var u0 := INF
		var u1 := -INF
		for q in Geometry2D.intersect_polygons(pe, tira):
			for pt: Vector2 in q:
				u0 = minf(u0, pt.x)
				u1 = maxf(u1, pt.x)
		if u0 < u1:
			r.append(PackedVector2Array([Vector2(u0, cl.y - h.y), Vector2(u1, cl.y - h.y), Vector2(u1, cl.y + h.y), Vector2(u0, cl.y + h.y)]))
	return r


## Dá a folga (que também fecha as juntas da moldura) e junta os que se tocam.
static func _juntar(r: Array) -> Array:
	var com_folga: Array = []
	for q in r:
		for g in Geometry2D.offset_polygon(q, SOBRA_FURO, Geometry2D.JOIN_MITER):
			if not Geometry2D.is_polygon_clockwise(g):
				com_folga.append(g)
	var juntos: Array = []
	for q in com_folga:
		var atual: PackedVector2Array = q
		var resto: Array = []
		for o in juntos:
			var m := Geometry2D.merge_polygons(o, atual)
			var fora: Array = m.filter(func(x): return not Geometry2D.is_polygon_clockwise(x))
			if fora.size() == 1:
				atual = fora[0]
			else:
				resto.append(o)
		resto.append(atual)
		juntos = resto
	return juntos


## A faixa do "contorno" numa face: retângulos alinhados às fiadas em volta de cada contorno proibido (uma
## fiada inteira acima e abaixo, BANDA para os lados), e os que ficam perto se juntam num só retângulo: a faixa
## sai coesa, sem pedaço solto.
static func _faixas(proib: Array, hf: float, lp: float, H: float, W: float) -> Array:
	var rs: Array = []
	for o: PackedVector2Array in proib:
		var bb := Rect2(o[0], Vector2.ZERO)
		for v in o:
			bb = bb.expand(v)
		var y0 := floorf((bb.position.y + H * 0.5) / hf - 0.001) * hf - H * 0.5 - hf
		var y1 := ceilf((bb.end.y + H * 0.5) / hf + 0.001) * hf - H * 0.5 + hf
		rs.append(Rect2(bb.position.x - BANDA, y0, bb.size.x + 2.0 * BANDA, y1 - y0))
	var mudou := true
	while mudou:
		mudou = false
		for i in rs.size():
			for k in range(i + 1, rs.size()):
				if (rs[i] as Rect2).grow(lp * 0.5).intersects(rs[k]):
					rs[i] = (rs[i] as Rect2).merge(rs[k])
					rs.remove_at(k)
					mudou = true
					break
			if mudou:
				break
	# Perto da ponta (menos de uma pedra e meia), a faixa emenda na quina: sem tira lisa entre as duas.
	for i in rs.size():
		var rr: Rect2 = rs[i]
		if rr.position.x - (-W * 0.5) < lp * 1.5:
			rr = rr.expand(Vector2(-W * 0.5, rr.position.y))
		if W * 0.5 - rr.end.x < lp * 1.5:
			rr = rr.expand(Vector2(W * 0.5, rr.position.y))
		rs[i] = rr
	return rs


## As pedras da parede, em 2D (ao longo, y) de cada face: [{"pol", "tom", "quina": bool, "face": "-"|"+"|"p-"|"p+"}].
## As faces compridas vêm primeiro ("-" e depois "+"), as pontas por último (as quinas que dobram a esquina).
static func pedras(parede: Dictionary, recortadores: Array, vaos: Array = [], forcar_modo: String = "") -> Array:
	var md := forcar_modo if forcar_modo != "" else modo(parede)
	# Caixa sem malha EDITADA: quem chama garante (o gerador passa a cópia já furada pelo encaixe, que tem
	# "malha", e confere a malha editada antes do corte).
	if md == "" or str(parede.get("forma", "caixa")) != "caixa":
		return []
	var tam := CMFormas.tamanho_local(parede)
	var eixo_u := 0 if tam.x >= tam.z else 2
	var W: float = tam[eixo_u]
	var T: float = tam[2 - eixo_u]
	var H := tam.y
	var usa_desgaste := desgaste(parede)
	var nf := maxi(1, int(round(H / FIADA)))
	var hf := H / nf
	var r: Array = []
	# As quatro faces de pé são tratadas igual: a fiada é sempre a da face inteira e o "contorno" só escolhe quais pedras
	# ficam (os cunhais e as que caem na faixa de um furo). A beirada sai dentada, meia pedra de uma fiada para a outra.
	for face in FACES:
		var ponta: bool = face.begins_with("p")
		var L: float = T if ponta else W
		var proib := proibidos(parede, [] if ponta else recortadores, vaos, face)
		var l := L / maxi(1, int(round(L / PEDRA)))
		var faixas := _faixas(proib, hf, l, H, L)
		for f in nf:
			var y0 := -H * 0.5 + f * hf + JUNTA * 0.5
			var y1 := -H * 0.5 + (f + 1) * hf - JUNTA * 0.5
			# Na quina as fiadas se amarram: onde uma face leva a pedra inteira, a vizinha leva meia; na de cima troca.
			var pecas := _fiada(L, l, (f % 2 == 0) != ponta)
			for k in pecas.size():
				var quina: bool = k == 0 or k == pecas.size() - 1
				# Nas faces compridas a quina passa o relevo da borda e fecha a esquina com a pedra da face ao lado.
				var x0: float = pecas[k].x + ((0.0 if ponta else -RELEVO) if k == 0 else JUNTA * 0.5)
				var x1: float = pecas[k].y - ((0.0 if ponta else -RELEVO) if k == pecas.size() - 1 else JUNTA * 0.5)
				var ret := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])
				if md == "contorno" and not quina and L > FACE_CHEIA and not _no_retangulo(Vector2((x0 + x1) * 0.5, (y0 + y1) * 0.5), faixas):
					continue
				var tom := 1.0 + (float(posmod(hash(Vector3i(f, k, FACES.find(face))), 1000)) / 1000.0 - 0.5) * 2.0 * VARIACAO
				if usa_desgaste and not proib.is_empty():
					tom *= fator_desgaste(Vector2((x0 + x1) * 0.5, (y0 + y1) * 0.5), proib, f * 1009 + k)
				for q in _cortar(ret, proib):
					r.append({"pol": q, "tom": tom * (1.05 if quina else 1.0), "quina": quina, "face": face})
	return r


## As peças de uma fiada numa face de largura `L` com pedra de comprimento `l`, cada uma em Vector2(de, até) a partir do
## meio da face. As pontas levam a pedra inteira (`inteira`) ou meia, e o miolo se divide em pedras iguais (aparelho
## corrido). Face estreita demais para duas quinas e um miolo vira uma pedra só ou duas metades, alternando.
static func _fiada(L: float, l: float, inteira: bool) -> Array:
	var q := l if inteira else l * 0.5
	if L - 2.0 * q < MEIO_MINIMO:
		if inteira and L <= PEDRA * 1.6:
			return [Vector2(-L * 0.5, L * 0.5)]
		return [Vector2(-L * 0.5, 0.0), Vector2(0.0, L * 0.5)]
	var r: Array = [Vector2(-L * 0.5, -L * 0.5 + q)]
	var x0 := -L * 0.5 + q
	var vao := L - 2.0 * q
	var n := maxi(1, int(round(vao / l)))
	for i in n:
		r.append(Vector2(x0 + vao * i / n, x0 + vao * (i + 1) / n))
	r.append(Vector2(L * 0.5 - q, L * 0.5))
	return r


static func _no_retangulo(c: Vector2, rs: Array) -> bool:
	for rr: Rect2 in rs:
		if rr.has_point(c):
			return true
	return false


## A pedra menos os contornos proibidos: os pedaços que sobram (sem buracos e sem lascas).
static func _cortar(q: PackedVector2Array, proib: Array) -> Array:
	var pedacos: Array = [q]
	for o in proib:
		var novos: Array = []
		for p in pedacos:
			if Geometry2D.intersect_polygons(p, o).is_empty():
				novos.append(p)
				continue
			var res := Geometry2D.clip_polygons(p, o)
			if res.any(func(x): return Geometry2D.is_polygon_clockwise(x)):
				continue   # o furo ficou dentro da pedra: ela some (é a moldura que aparece ali)
			novos.append_array(res)
		pedacos = novos
	return pedacos.filter(func(x): return absf(_area(x)) >= AREA_MINIMA)


static func _area(q: PackedVector2Array) -> float:
	var a := 0.0
	for i in q.size():
		a += q[i].cross(q[(i + 1) % q.size()])
	return a * 0.5


## A malha das pedras nas quatro faces de pé da parede (espaço da planta da parede). Vazia sem alvenaria.
static func malha(parede: Dictionary, recortadores: Array, vaos: Array = [], cor: Color = COR_PEDRA) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var lista := pedras(parede, recortadores, vaos)
	if lista.is_empty():
		return mesh
	if modo(parede) == "parede" and _triangulos(lista) > MAX_TRIANGULOS:
		lista = pedras(parede, recortadores, vaos, "contorno")
	var infos := {}
	for fc in FACES:
		infos[fc] = face_info(parede, fc)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for pd in lista:
		var t: float = pd["tom"]
		st.set_color(Color(cor.r * t, cor.g * t, cor.b * t))
		var fi: Dictionary = infos[pd["face"]]
		_pedra(st, pd["pol"], fi["ao_longo"], float(fi["s"]) * float(fi["plano"]), fi["s"])
	st.generate_normals()
	st.commit(mesh)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	return mesh


## Triângulos da lista: tampa (n-2) + chanfro (2n) + lados (2n) por pedra.
static func _triangulos(lista: Array) -> int:
	var t := 0
	for pd in lista:
		var n: int = (pd["pol"] as PackedVector2Array).size()
		t += n - 2 + 4 * n
	return t


static func _p(eixo_u: int, u: float, y: float, prof: float) -> Vector3:
	return Vector3(u, y, prof) if eixo_u == 0 else Vector3(prof, y, u)


## Uma pedra em relevo: lados da face (afundados 5 mm) até RELEVO - CHANFRO, chanfro de 1 segmento e tampa.
static func _pedra(st: SurfaceTool, q: PackedVector2Array, eixo_u: int, face: float, s: float) -> void:
	var dentro := _encolher(q, CHANFRO)
	var p0 := face - s * 0.005
	var p1 := face + s * (RELEVO - CHANFRO)
	var p2 := face + s * RELEVO
	var fora := _p(eixo_u, 0, 0, s)
	var tri := Geometry2D.triangulate_polygon(dentro)
	for i in range(0, tri.size(), 3):
		CMRecorte._tri(st, _p(eixo_u, dentro[tri[i]].x, dentro[tri[i]].y, p2), _p(eixo_u, dentro[tri[i + 1]].x, dentro[tri[i + 1]].y, p2), _p(eixo_u, dentro[tri[i + 2]].x, dentro[tri[i + 2]].y, p2), fora)
	var n := q.size()
	for i in n:
		var j := (i + 1) % n
		var lado := Vector2(q[j].y - q[i].y, q[i].x - q[j].x)
		var nl := _p(eixo_u, lado.x, lado.y, 0).normalized()
		CMRecorte._quad(st, _p(eixo_u, q[i].x, q[i].y, p0), _p(eixo_u, q[j].x, q[j].y, p0), _p(eixo_u, q[j].x, q[j].y, p1), _p(eixo_u, q[i].x, q[i].y, p1), nl)
		CMRecorte._quad(st, _p(eixo_u, q[i].x, q[i].y, p1), _p(eixo_u, q[j].x, q[j].y, p1), _p(eixo_u, dentro[j].x, dentro[j].y, p2), _p(eixo_u, dentro[i].x, dentro[i].y, p2), (nl + fora).normalized())


## Encolhe o polígono anti-horário `d` para dentro, vértice a vértice (mantém a contagem de pontos).
static func _encolher(q: PackedVector2Array, d: float) -> PackedVector2Array:
	var r := PackedVector2Array()
	var n := q.size()
	for i in n:
		var a := q[(i - 1 + n) % n]
		var c := q[i]
		var e := q[(i + 1) % n]
		var n1 := Vector2((c - a).y, -(c - a).x).normalized()
		var n2 := Vector2((e - c).y, -(e - c).x).normalized()
		var bis := n1 + n2
		bis = n1 if bis.length() < 1e-4 else bis.normalized()
		r.append(c - bis * (d / maxf(bis.dot(n1), 0.5)))
	return r
