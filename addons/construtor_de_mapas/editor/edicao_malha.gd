@tool
class_name CMEdicaoMalha
extends RefCounted
## Edição de malha no modo edição: escolher vértices, arestas ou faces de um bloco com malha
## editável, movê-los (G) e aplicar corte em anel (Ctrl+R), inset (I) e chanfro (Ctrl+B).
## A tela chama este objeto antes do caminho das caixas (que só entende os 8 cantos).

const COR_SEL := CMOverlay.SEL
const COR_FRACA := Color("8fb4d9")
const COR_ARESTA := CMOverlay.ARESTA
const COR_PONTO := CMOverlay.VERTICE
const COR_FACE := CMOverlay.FACE_SEL
const COR_CORTE := Color("ffe033")

var tela: Control   # CMTela
var sel_v: Array = []
var sel_a: Array = []   # [[a, b], …]
var sel_f: Array = []
## Há um G, S ou R de vértices em andamento (quem calcula é o CMTransformar, no modo malha).
var movendo: bool:
	get:
		return tela != null and tela.transformar != null and tela.transformar.ativo and not tela.transformar.malha.is_empty()
## Blocos simples ganham a edição de malha ao Tab (a malha nasce na primeira operação). Os testes
## da edição de caixa (cantos) desligam isto.
var automatica := true
var param := {"fator": 0.25, "altura": 0.0, "largura": 0.15, "cortes": 1}
## Blocos que estão sendo transformados: {id: [MeshInstance3D, malha original]}. A malha visível
## acompanha o mouse a cada quadro (só o desenho; dados, colisão e desfazer ficam para a confirmação).
var _previas := {}
## Extrude em andamento: a malha com a extrusão ainda não gravada ({id: malha}) e o que escolher de
## volta se cancelar. Só ao confirmar o comando malha_extrudar grava (um passo no desfazer).
var _virtual := {}
## Operação interativa em andamento (extrude, inset, chanfro…): {tipo, id, base, faces, arestas, antes}.
var _extrusao := {}


# --- estado ---------------------------------------------------------------------

## Vários blocos podem estar em edição de malha ao mesmo tempo. `bloco()` é o ATIVO (o último em que se
## clicou): `sel_v`, `sel_a` e `sel_f` são a escolha dele, e as operações interativas (extrudar, inset, chanfro,
## cortes…) agem nele. A escolha dos outros fica guardada aqui ({id: [vértices, arestas, faces]}) e vale para
## G, R e S, para o desenho e para a seleção por caixa.
var _ativo := ""
var _guardadas := {}


## Id do bloco ativo da edição de malha, ou "".
func bloco() -> String:
	if not tela.modo_edicao:
		return ""
	if _ativo != "" and tela.editando.has(_ativo) and cobre(_ativo):
		return _ativo
	for id in tela.editando:
		if cobre(id):
			_ativo = id
			return id
	return ""


## Todos os blocos em edição de malha, na ordem de `tela.editando`.
func blocos() -> Array:
	var r: Array = []
	if not tela.modo_edicao:
		return r
	for id in tela.editando:
		if cobre(id):
			r.append(id)
	return r


## Passa a cuidar do bloco `id`: guarda a escolha do que estava ativo e traz a do novo.
func _ativar(id: String) -> void:
	var atual := bloco()
	if id == atual or id == "":
		return
	if atual != "":
		_guardadas[atual] = [sel_v, sel_a, sel_f]
	var g: Array = _guardadas.get(id, [[], [], []])
	_guardadas.erase(id)
	sel_v = g[0]
	sel_a = g[1]
	sel_f = g[2]
	_ativo = id


## Os blocos com algo escolhido e os vértices que valem para mover em cada um: {id: [vértices]}.
func _alvos_movimento() -> Dictionary:
	var r := {}
	var volta := bloco()
	for id in blocos():
		_ativar(id)
		var vs := vertices_efetivos()
		if not vs.is_empty():
			r[id] = vs
	_ativar(volta)
	return r


## A edição de malha cuida deste bloco: ele já tem malha, ou é uma forma simples sem modelo
## (aí a malha é criada sozinha na primeira operação).
func cobre(id: String) -> bool:
	var b: Dictionary = tela.cmd.mapa.achar(id)
	if b.is_empty() or tela.cmd.mapa.tipo_de(id) != "blocos":
		return false
	if b.has("malha"):
		return CMMalha.valida(b["malha"])
	if not automatica or not tela.modo_edicao:
		return false
	var m = b.get("modelo")
	if typeof(m) == TYPE_DICTIONARY and not m.is_empty():
		return false
	return str(b.get("forma", "caixa")) in ["caixa", "cunha", "escada", "cilindro", "esfera", "plano"]


## Cria a malha do bloco se ainda não tem (um passo de desfazer próprio).
func materializar(id: String) -> void:
	if not tela.cmd.mapa.achar(id).has("malha"):
		tela.executar("malha_converter", {"ids": [id]})


func ativo() -> bool:
	return bloco() != ""


func limpar() -> void:
	if tela.painel_op != null:
		tela.painel_op.fechar()
	_guardadas.clear()
	_corte = {}
	_qs = {}
	_faca = {}
	_virtual.clear()
	_extrusao = {}
	sel_v = []
	sel_a = []
	sel_f = []
	fim_previa()


## A malha do bloco; se ainda não foi criada, a que ela teria (igual à que a conversão faz).
func _malha(id: String) -> Dictionary:
	if _virtual.has(id):
		return _virtual[id]
	var b: Dictionary = tela.cmd.mapa.achar(id)
	if b.has("malha"):
		return CMEspelho.malha_editavel(b)   # com espelho, edita-se a base; o outro lado é o reflexo
	return CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), CMFormas.dims_locais(b))


## Posição no mundo de cada vértice normalizado.
func pontos_mundo(id: String) -> PackedVector3Array:
	var b: Dictionary = tela.cmd.mapa.achar(id)
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var centro := CMMapa.aabb_bloco(b).get_center()
	var r := PackedVector3Array()
	for p in CMMalha.pontos(_malha(id)):
		r.append(centro + rot * (p * tam))
	return r


## Vértices que valem para mover: os escolhidos, mais as pontas das arestas e os cantos das faces.
func vertices_efetivos() -> Array:
	var r: Array = []
	var vistos := {}   # `Array.has` era quadrático: numa malha grande custava dezenas de ms por quadro
	for v in sel_v:
		if not vistos.has(v):
			vistos[v] = true
			r.append(v)
	for a in sel_a:
		for v in a:
			if not vistos.has(v):
				vistos[v] = true
				r.append(v)
	var id := bloco()
	if id != "":
		var faces: Array = _malha(id)["f"]
		for f in sel_f:
			if int(f) < faces.size():
				for v in faces[f]:
					if not vistos.has(v):
						vistos[v] = true
						r.append(v)
	return r


func _limpar_invalidos(id: String) -> void:
	var m := _malha(id)
	var nv: int = m["v"].size()
	sel_v = sel_v.filter(func(v): return int(v) < nv)
	sel_a = sel_a.filter(func(a): return int(a[0]) < nv and int(a[1]) < nv)
	sel_f = sel_f.filter(func(f): return int(f) < m["f"].size())


# --- escolher -------------------------------------------------------------------

func _na_frente(p: Vector3) -> bool:
	return not tela.vista.camera.is_position_behind(p)


## Raio-X ligado (modo de vista): dá para escolher o que está atrás, vértices, arestas e faces de qualquer lado.
func raio_x() -> bool:
	return CMModosVista.modo(tela.vista) == "raio_x"


## Os triângulos (no mundo) de todos os blocos em edição, para saber o que tapa o quê: [[a, b, c, id, vértices da face, face]].
## Montado uma vez por clique ou por caixa de seleção e jogado fora no fim.
var _ocl := {}


func _montar_oclusor() -> Dictionary:
	var tris: Array = []
	for id in blocos():
		var pts := pontos_mundo(id)
		var m := _malha(id)
		for fi in m["f"].size():
			var f: Array = m["f"][fi]
			var g := CMMalha.leque(pts, f)
			for k in range(1, g.size() - 1):
				tris.append([pts[g[0]], pts[g[k]], pts[g[k + 1]], id, f, fi])
	return {"tris": tris}


## O ponto `p` (do bloco `id`, junto dos vértices `vs` ou da face `fi`) fica atrás de alguma face vista da câmera?
## As faces que tocam o próprio vértice/aresta/face não contam. Sem oclusor (Raio-X ou nada em edição), nunca.
func _ocluido(p: Vector3, id: String, vs: Array, fi := -1) -> bool:
	if _ocl.is_empty():
		return false
	var origem: Vector3 = tela.vista.camera.global_position
	var d := p - origem
	var dist := d.length()
	if dist < 0.0001:
		return false
	d /= dist
	for t in _ocl["tris"]:
		if t[3] == id:
			if fi >= 0 and t[5] == fi:
				continue
			var toca := false
			for v in vs:
				if (t[4] as Array).has(v):
					toca = true
					break
			if toca:
				continue
		var h = Geometry3D.ray_intersects_triangle(origem, d, t[0], t[1], t[2])
		if h != null and origem.distance_to(h) < dist - 0.03:
			return true
	return false


func _escolher(pos: Vector2, modo: String, id: String) -> Dictionary:
	var montou := _ocl.is_empty() and not raio_x()
	if montou:
		_ocl = _montar_oclusor()
	var r := _escolher_im(pos, modo, id)
	if montou:
		_ocl = {}
	return r


func _escolher_im(pos: Vector2, modo: String, id: String) -> Dictionary:
	var cam: Camera3D = tela.vista.camera
	var pts := pontos_mundo(id)
	var m := _malha(id)
	var raio := 12.0 * CMTema.escala
	var tela_pts := PackedVector2Array()
	tela_pts.resize(pts.size())
	var inv := cam.global_transform.affine_inverse()
	var corte_z := -cam.near
	for i in pts.size():
		# atrás da câmera = z local depois do plano próximo (o mesmo que `is_position_behind`, sem a chamada por ponto)
		tela_pts[i] = cam.unproject_position(pts[i]) if (inv * pts[i]).z < corte_z else Vector2(-1e6, -1e6)
	if modo == "vertice":
		# Dentro do raio, vence o vértice mais perto da câmera quando a diferença na tela é pequena:
		# visto de cima, o vértice de cima e o de baixo caem quase no mesmo pixel, e o clique
		# tem que pegar o que se vê (o da frente), não o de baixo.
		var xr := raio_x()
		var cands: Array = []
		for i in tela_pts.size():
			var d: float = tela_pts[i].distance_to(pos)
			if d > raio:
				continue
			# Raio-X: vale a bolinha mais perto do cursor (a profundidade só desempata); sem ele, o da frente.
			var nota := d + cam.global_position.distance_to(pts[i]) * (0.05 if xr else 3.0) * CMTema.escala
			cands.append([nota, i])
		cands.sort_custom(func(x, y): return x[0] < y[0])
		for c in cands:
			# Sem Raio-X só se pega o que se vê: o vértice do outro lado do modelo fica atrás das faces da frente.
			if not xr and _ocluido(pts[c[1]], id, [c[1]]):
				continue
			return {"v": c[1], "nota": c[0]}
		return {}
	if modo == "aresta":
		var melhor_a := []
		var d_melhor_a := raio
		var ap := _arestas_planas_de(m)
		var xr_a := raio_x()
		var cands_a: Array = []
		for i in ap.size() / 2:
			var a: Vector2 = tela_pts[ap[i * 2]]
			var b: Vector2 = tela_pts[ap[i * 2 + 1]]
			if a.x < -1e5 or b.x < -1e5:
				continue
			var q := Geometry2D.get_closest_point_to_segment(pos, a, b)
			var d := q.distance_to(pos)
			if d < raio:
				cands_a.append([d, ap[i * 2], ap[i * 2 + 1]])
		cands_a.sort_custom(func(x, y): return x[0] < y[0])
		for c in cands_a:
			# Sem Raio-X a aresta do outro lado do modelo (atrás das faces da frente) não é escolhida.
			if not xr_a and _ocluido((pts[c[1]] + pts[c[2]]) * 0.5, id, [c[1], c[2]]):
				continue
			melhor_a = [c[1], c[2]]
			d_melhor_a = c[0]
			break
		if melhor_a.is_empty():
			return {}
		# Com vários blocos, a aresta mais perto da câmera vence o empate de distância na tela.
		var prof_a := cam.global_position.distance_to((pts[melhor_a[0]] + pts[melhor_a[1]]) * 0.5)
		return {"a": melhor_a, "nota": d_melhor_a + prof_a * 0.0005 * CMTema.escala}
	var melhor_f := -1
	var prof := INF
	if raio_x():
		# Raio-X: a bolinha (o centro) da face mais perto do cursor, mesmo atrás de outras; só depois a face sob o mouse.
		var d_bolinha := raio * 1.5
		for fi in m["f"].size():
			var cf := _centro_mundo(pts, m["f"][fi])
			if (inv * cf).z >= corte_z:
				continue
			var dd := cam.unproject_position(cf).distance_to(pos)
			if dd < d_bolinha:
				d_bolinha = dd
				melhor_f = fi
		if melhor_f >= 0:
			return {"f": melhor_f, "nota": d_bolinha + cam.global_position.distance_to(_centro_mundo(pts, m["f"][melhor_f])) * 0.0005}
	melhor_f = _face_na_tela(pos, pts, tela_pts, m)
	if melhor_f >= 0:
		prof = cam.global_position.distance_to(_centro_mundo(pts, m["f"][melhor_f]))
	return {"f": melhor_f, "nota": prof} if melhor_f >= 0 else {}


## A face de frente que cobre o ponto `pos` da tela (a mais perto da câmera), ou -1. `tela_pts` com x < -1e5 = atrás.
func _face_na_tela(pos: Vector2, pts: PackedVector3Array, tela_pts: PackedVector2Array, m: Dictionary) -> int:
	var cam: Camera3D = tela.vista.camera
	var melhor := -1
	var prof := INF
	for fi in m["f"].size():
		var poli := PackedVector2Array()
		var visivel := true
		for i in m["f"][fi]:
			if tela_pts[i].x < -1e5:
				visivel = false
				break
			poli.append(tela_pts[i])
		if not visivel or not Geometry2D.is_point_in_polygon(pos, poli):
			continue
		var c := _centro_mundo(pts, m["f"][fi])
		if _normal_mundo(pts, m["f"][fi]).dot(cam.global_position - c) <= 0.0:
			continue   # de costas
		var d := cam.global_position.distance_to(c)
		if d < prof:
			prof = d
			melhor = fi
	return melhor


## A aresta que o Loop Cut usa: a apontada (dentro do raio de clique) e, sem nenhuma perto, a mais próxima do cursor
## entre as da face sob ele: não precisa estar colado nela. [] = nada.
func _aresta_do_corte(pos: Vector2, id: String) -> Array:
	var h := _escolher(pos, "aresta", id)
	if h.has("a"):
		return h["a"]
	var cam: Camera3D = tela.vista.camera
	var pts := pontos_mundo(id)
	var m := _malha(id)
	var tela_pts := PackedVector2Array()
	for p in pts:
		tela_pts.append(Vector2(-1e6, -1e6) if cam.is_position_behind(p) else cam.unproject_position(p))
	var fi := _face_na_tela(pos, pts, tela_pts, m)
	if fi < 0:
		return []
	var f: Array = m["f"][fi]
	var melhor: Array = []
	var d_melhor := INF
	for k in f.size():
		var a := int(f[k])
		var b := int(f[(k + 1) % f.size()])
		var d := Geometry2D.get_closest_point_to_segment(pos, tela_pts[a], tela_pts[b]).distance_to(pos)
		if d < d_melhor:
			d_melhor = d
			melhor = [a, b]
	return melhor


## O que está sob o mouse em QUALQUER bloco em edição (o mais perto vence): como `_escolher`, mais "id".
func _escolher_todos(pos: Vector2, modo: String) -> Dictionary:
	var melhor := {}
	var nota := INF
	var montou := _ocl.is_empty() and not raio_x()
	if montou:
		_ocl = _montar_oclusor()
	for id in blocos():
		var h := _escolher(pos, modo, id)
		if h.is_empty():
			continue
		var n: float = h.get("nota", 0.0)
		if n < nota:
			nota = n
			melhor = h
			melhor["id"] = id
	if montou:
		_ocl = {}
	return melhor


static func _centro_mundo(pts: PackedVector3Array, f: Array) -> Vector3:
	var c := Vector3.ZERO
	for i in f:
		c += pts[i]
	return c / f.size()


static func _normal_mundo(pts: PackedVector3Array, f: Array) -> Vector3:
	var n := Vector3.ZERO
	for k in f.size():
		var a := pts[f[k]]
		var b := pts[f[(k + 1) % f.size()]]
		n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	return n.normalized()


## Clique do mouse no modo edição. Devolve true se tratou (a tela não precisa fazer mais nada).
func clique(e: InputEventMouseButton) -> bool:
	var id := bloco()
	if id == "":
		return false
	if e.alt_pressed:
		var hl := _escolher_todos(e.position, "face" if tela.modo_sel == "face" else "aresta")
		if hl.has("id"):
			_ativar(hl["id"])
			return _clique_laco(e, hl["id"])
		return _clique_laco(e, id)
	var h := _escolher_todos(e.position, tela.modo_sel)
	if h.is_empty():
		tela._arrasto = {"tipo": "caixa_sel", "inicio": e.position, "somar": e.shift_pressed, "tirar": e.ctrl_pressed}
		return true
	_ativar(h["id"])
	var tipo := "v" if h.has("v") else ("a" if h.has("a") else "f")
	var lista: Array = sel_v if tipo == "v" else (sel_a if tipo == "a" else sel_f)
	var valor = h[tipo]
	if not e.shift_pressed and not e.ctrl_pressed:
		limpar()
		lista = sel_v if tipo == "v" else (sel_a if tipo == "a" else sel_f)
	var achou := lista.has(valor)
	if e.ctrl_pressed:
		lista.erase(valor)
	elif e.shift_pressed and achou:
		lista.erase(valor)
	elif not achou:
		lista.append(valor)
	tela.sons.tocar("selecionar")
	tela._desenhar_edicao()
	return true


## Alt+clique escolhe o laço (arestas/vértices) ou a faixa de faces; Ctrl+Alt+clique, o anel
## (a direção perpendicular); Shift soma ao que já está escolhido. A aresta mais perto do mouse
## dá a direção, como no Blender.
func _clique_laco(e: InputEventMouseButton, id: String) -> bool:
	var m := _malha(id)
	var aresta: Array = []
	var cam: Camera3D = tela.vista.camera
	var pts := pontos_mundo(id)
	if tela.modo_sel == "face":
		var h := _escolher(e.position, "face", id)
		if h.is_empty():
			return true
		var f: Array = m["f"][h["f"]]
		var melhor := INF
		var k_melhor := 0
		for k in f.size():
			var pa := cam.unproject_position(pts[f[k]])
			var pb := cam.unproject_position(pts[f[(k + 1) % f.size()]])
			var d := Geometry2D.get_closest_point_to_segment(e.position, pa, pb).distance_to(e.position)
			if d < melhor:
				melhor = d
				k_melhor = k
		if e.ctrl_pressed:
			k_melhor = (k_melhor + 1) % f.size()
		aresta = [f[k_melhor], f[(k_melhor + 1) % f.size()]]
	else:
		var h := _escolher(e.position, "aresta", id)
		if h.is_empty():
			return true
		aresta = h["a"]
	if not e.shift_pressed:
		limpar()
	var por_ring: bool = e.ctrl_pressed and tela.modo_sel != "face"
	var r: Dictionary = CMMalha.anel(m, aresta[0], aresta[1]) if (por_ring or tela.modo_sel == "face") else CMMalha.laco(m, aresta[0], aresta[1])
	match tela.modo_sel:
		"aresta":
			for a in r["arestas"]:
				if not sel_a.has(a):
					sel_a.append(a)
		"vertice":
			for v in r["vertices"]:
				if not sel_v.has(v):
					sel_v.append(v)
		"face":
			for fi in r["faces"]:
				if not sel_f.has(fi):
					sel_f.append(fi)
	tela.sons.tocar("selecionar")
	tela._desenhar_edicao()
	return true


## A escolha como está agora, para um arrasto que começa em cima de um elemento desfazer o clique e virar caixa.
func escolha_guardar() -> Dictionary:
	return {"ativo": bloco(), "v": sel_v.duplicate(), "a": sel_a.duplicate(true), "f": sel_f.duplicate(), "outros": _guardadas.duplicate(true)}


func escolha_voltar(e: Dictionary) -> void:
	_ativo = e["ativo"]
	sel_v = e["v"]
	sel_a = e["a"]
	sel_f = e["f"]
	_guardadas = e["outros"]
	tela._desenhar_edicao()


## Seleção por caixa (retângulo na tela), em todos os blocos em edição.
func caixa(r: Rect2, somar: bool, tirar: bool) -> void:
	var volta := bloco()
	if volta == "":
		return
	if not somar and not tirar:
		limpar()
	var com_algo := ""
	if not raio_x():
		_ocl = _montar_oclusor()
	for id in blocos():
		_ativar(id)
		_caixa_bloco(id, r, somar, tirar)
		if com_algo == "" and not (sel_v.is_empty() and sel_a.is_empty() and sel_f.is_empty()):
			com_algo = id
	_ocl = {}
	_ativar(com_algo if com_algo != "" else volta)
	tela._desenhar_edicao()


func _caixa_bloco(id: String, r: Rect2, somar: bool, tirar: bool) -> void:
	var cam: Camera3D = tela.vista.camera
	var pts := pontos_mundo(id)
	var dentro := {}
	var m := _malha(id)
	# Sem Raio-X a caixa só pega o que se vê (vértices atrás das faces da frente ficam de fora); com ele, tudo.
	var testar := not _ocl.is_empty() and (_ocl["tris"] as Array).size() * pts.size() <= 600000
	for i in pts.size():
		if _na_frente(pts[i]) and r.has_point(cam.unproject_position(pts[i])):
			if testar and _ocluido(pts[i], id, [i]):
				continue
			dentro[i] = true
	match tela.modo_sel:
		"vertice":
			for i in dentro:
				if tirar:
					sel_v.erase(i)
				elif not sel_v.has(i):
					sel_v.append(i)
		"aresta":
			for e in CMMalha.arestas(m):
				if dentro.has(e[0]) and dentro.has(e[1]):
					if tirar:
						sel_a = sel_a.filter(func(x): return x != e)
					elif not sel_a.has(e):
						sel_a.append(e)
		_:
			for fi in m["f"].size():
				if m["f"][fi].all(func(i): return dentro.has(i)):
					# Sem Raio-X uma face de costas não entra, mesmo com os cantos todos à vista.
					if testar and _normal_mundo(pts, m["f"][fi]).dot(cam.global_position - _centro_mundo(pts, m["f"][fi])) <= 0.0:
						continue
					if tirar:
						sel_f.erase(fi)
					elif not sel_f.has(fi):
						sel_f.append(fi)


func tudo(sim: bool) -> void:
	var volta := bloco()
	var ids := blocos()
	limpar()
	if sim:
		for id in ids:
			_ativar(id)
			match tela.modo_sel:
				"vertice":
					for i in _malha(id)["v"].size():
						sel_v.append(i)
				"aresta":
					sel_a = CMMalha.arestas(_malha(id))
				_:
					for i in _malha(id)["f"].size():
						sel_f.append(i)
		_ativar(volta)
	tela._desenhar_edicao()


# --- G, S e R -----------------------------------------------------------------------

## Começa G, R ou S sobre o que está escolhido (a conta e o teclado são do CMTransformar).
func iniciar_modal(modo: String) -> bool:
	var id := bloco()
	var alvos := _alvos_movimento()
	if id == "" or alvos.is_empty():
		tela._aviso_curto("Escolha vértices, arestas ou faces primeiro")
		return false
	fim_previa()
	var ok: bool = tela.transformar.iniciar_malha(modo, alvos)
	if ok:
		tela.transformar.pelo_arrasto = false
		tela._atualizar_rodape()
	return ok


func confirmar() -> void:
	if movendo:
		tela.transformar.confirmar()


func cancelar() -> void:
	if movendo:
		tela.transformar.cancelar()


## Mostra a malha de cada bloco em transformação como ficaria com `xf` (no mundo): só o desenho.
func previa_malha(xf: Transform3D) -> void:
	for id in tela.transformar.malha:
		if not tela.vista.nos.has(id) or not is_instance_valid(tela.vista.nos[id]):
			continue
		var no: Node = tela.vista.nos[id]
		if not _previas.has(id) or not is_instance_valid(_previas[id][0]):
			var mi := no.get_node_or_null("Malha") as MeshInstance3D
			if mi == null:
				continue
			_previas[id] = [mi, mi.mesh]
		var b: Dictionary = tela.cmd.mapa.achar(id)
		var tam := CMFormas.dims_locais(b)
		var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
		var centro := CMMapa.aabb_bloco(b).get_center()
		# Só as posições mudam (cada vértice é trocado, não mexido por dentro): cópia rasa das listas.
		var base_m := _malha(id)
		var nova := {"v": base_m["v"].duplicate(), "f": base_m["f"]}
		var pts := pontos_mundo(id)
		for v in tela.transformar.malha[id]:
			var l: Vector3 = rot.inverse() * (xf * pts[int(v)] - centro) / tam.max(Vector3.ONE * 0.001)
			nova["v"][int(v)] = [l.x, l.y, l.z]
		_previas[id][0].mesh = _malha_previa(id, CMEspelho.previa(b, nova), tam)   # o outro lado acompanha


## Devolve o desenho original dos blocos (depois de confirmar ou cancelar; a regravação refaz o resto).
func fim_previa() -> void:
	for id in _previas:
		var mi: MeshInstance3D = _previas[id][0]
		if is_instance_valid(mi):
			mi.mesh = _previas[id][1]
	_previas.clear()


# --- operações --------------------------------------------------------------------

func _arestas_escolhidas(id: String) -> Array:
	if not sel_a.is_empty():
		return sel_a.duplicate()
	var r: Array = []
	if sel_v.size() >= 2:
		for e in CMMalha.arestas(_malha(id)):
			if sel_v.has(e[0]) and sel_v.has(e[1]):
				r.append(e)
	return r


## Ctrl+R: corte em anel interativo (como no Blender). Passando o mouse numa aresta aparece o anel
## amarelo; a roda muda a quantidade de cortes; o clique fixa e o mouse desliza os cortes ao longo
## do anel; clicar de novo grava; botão direito grava no meio (como no Blender); Esc cancela.
var _corte := {}


func corte_ativo() -> bool:
	return not _corte.is_empty()


func faca_ativa() -> bool:
	return not _faca.is_empty()


## Corte em anel, faca, escolha do pivô ou do eixo do espelho em andamento (o mouse e as teclas são deles).
## Perdeu o foco (Alt+Tab) no meio de uma operação: cancela o que estiver em andamento, como o Esc, para nada ficar
## preso (prévia, cursor, faca, corte em anel, espelho). O soltar do mouse não chega com a janela fora de foco.
func abortar_modal() -> void:
	if esperando_eixo:
		esperando_eixo = false
		tela.espelho_vista.soltar_eixo()
	if corte_ativo():
		corte_cancelar()
	if qs_ativo():
		qs_cancelar()
	if faca_ativa():
		faca_cancelar()
	if editando_pivo:
		editando_pivo = false
		tela._desenhar_edicao()
	tela._atualizar_rodape()


func interativo() -> bool:
	return corte_ativo() or faca_ativa() or qs_ativo() or editando_pivo or esperando_eixo


func botao_interativo(e: InputEventMouseButton) -> bool:
	if esperando_eixo:
		if e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			esperando_eixo = false
			tela.espelho_vista.soltar_eixo()
			tela._atualizar_rodape()
		return e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if corte_ativo():
		return corte_botao(e)
	if qs_ativo():
		return qs_botao(e)
	return pivo_botao(e) if editando_pivo else faca_botao(e)


func movimento_interativo(pos: Vector2) -> void:
	if esperando_eixo:
		return
	if corte_ativo():
		corte_movimento(pos)
	elif qs_ativo():
		qs_movimento(pos)
	elif editando_pivo:
		_pivo_cursor = _ponto_malha(pos, bloco(), _malha(bloco()))
		tela._desenhar_edicao()
	else:
		faca_movimento(pos)


func tecla_interativa(e: InputEventKey) -> bool:
	if esperando_eixo:
		if e.keycode in [KEY_X, KEY_Y, KEY_Z]:
			esperando_eixo = false
			if e.shift_pressed:
				tela.espelho_vista.soltar_eixo()
				espelhar(CMEixos.da_tecla(e.keycode))   # vira o que está escolhido, uma vez
			else:
				tela.espelho_vista.alternar(CMEixos.da_tecla(e.keycode))
		elif e.keycode == KEY_ESCAPE:
			esperando_eixo = false
			tela.espelho_vista.soltar_eixo()
			tela._atualizar_rodape()
		return true
	if corte_ativo():
		return corte_tecla(e)
	if qs_ativo():
		return qs_tecla(e)
	return pivo_tecla(e) if editando_pivo else faca_tecla(e)


func dica_interativa() -> String:
	if esperando_eixo:
		return "Espelho · X, Y ou Z liga ou desliga o modificador · Shift + eixo vira só o que está escolhido, uma vez · Esc cancela"
	if corte_ativo():
		return dica_corte()
	if qs_ativo():
		return dica_qs()
	if editando_pivo:
		return "Editar pivô · clique onde fica o pivô de G, R e S (gruda no vértice; Ctrl no meio da aresta) · Shift+Insert volta ao centro da seleção · Esc sai"
	return dica_faca()


# --- Ctrl+M: espelho (ver CMEspelho); Shift+N: inverter normais -----------------------------------
var esperando_eixo := false


func iniciar_espelho() -> void:
	if bloco() == "" or interativo() or tela.transformar.ativo:
		return
	esperando_eixo = true
	tela.espelho_vista.pedir_eixo()
	tela._atualizar_rodape()


func espelhar(eixo: String) -> void:
	var id := bloco()
	if id == "":
		return
	materializar(id)
	var p := {"id": id, "vertices": vertices_efetivos(), "eixo": eixo}
	if pivo_custom != null:
		p["pivo"] = CMMapa.arr(pivo_custom)
	var r: Dictionary = tela.executar("malha_espelhar", p)
	if r.get("ok", false):
		tela.sons.tocar("espelhar")
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para espelhar")))
	tela._desenhar_edicao()
	tela._atualizar_rodape()


## Shift+N: inverte as faces escolhidas (ou todas, se nenhuma). Ctrl+Shift+N recalcula para fora.
func inverter_normais(recalcular: bool = false) -> void:
	var id := bloco()
	if id == "":
		return
	materializar(id)
	var r: Dictionary
	if recalcular:
		r = tela.executar("malha_recalcular_normais", {"id": id})
	else:
		r = tela.executar("malha_inverter", {"id": id, "faces": sel_f.duplicate()})
	if not r.get("ok", false):
		tela._aviso_curto(str(r.get("erro", "Não deu para inverter")))
	tela._desenhar_edicao()


# --- Insert: pivô de edição -------------------------------------------------------------
# O pivô de girar e escalar normalmente é o centro do que está escolhido; com Insert dá para pôr em
# qualquer ponto da malha (Edit Pivot do Hammer, Insert). Vale até sair da edição ou Shift+Insert.
var pivo_custom = null   # Vector3 do mundo, ou null
var editando_pivo := false
var _pivo_cursor := Vector3.ZERO


func iniciar_pivo() -> void:
	if bloco() == "" or interativo() or tela.transformar.ativo:
		return
	editando_pivo = true
	_pivo_cursor = pivo_custom if pivo_custom != null else centro()
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func pivo_botao(e: InputEventMouseButton) -> bool:
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			pivo_custom = _ponto_malha(e.position, bloco(), _malha(bloco()))
			editando_pivo = false
			tela._desenhar_edicao()
			tela._atualizar_rodape()
		return true
	if e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			editando_pivo = false
			tela._desenhar_edicao()
			tela._atualizar_rodape()
		return true
	return false


func pivo_tecla(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		editando_pivo = false
		tela._desenhar_edicao()
		tela._atualizar_rodape()
	return true


func limpar_pivo() -> void:
	pivo_custom = null
	editando_pivo = false


# --- K: faca e clipping -----------------------------------------------------------
# Dois cliques definem uma linha sobre a malha (gruda no vértice perto; Ctrl gruda no meio da
# aresta); o plano passa pela linha e pela direção da câmera. K só corta; Shift+X (clipping) joga
# fora um lado e tampa. C troca entre dividir e manter cada lado; Enter ou o segundo clique grava.
var _faca := {}


func iniciar_faca(modo: String) -> void:
	var id := bloco()
	if id == "" or tela.transformar.ativo or interativo():
		return
	_faca = {"id": id, "modo": modo, "fase": "A", "base": _malha(id).duplicate(true), "a": Vector3.ZERO, "b": Vector3.ZERO, "tem_b": false, "linhas": PackedVector3Array()}
	if modo == "dividir":
		# K: a faca do Blender, um caminho de pontos (cada ponto {"p": mundo, "cam": câmera}).
		_faca.merge({"caminho": true, "cortes": [], "atual": [], "movel": {}, "atraves": false, "angulo": false})
	fim_previa()
	tela._desenhar_edicao()
	tela._atualizar_rodape()


## O ponto do mundo sob o mouse: vértice perto (grudado), meio de aresta com Ctrl, ou a superfície da malha.
func _ponto_faca(pos: Vector2) -> Vector3:
	return _ponto_malha(pos, _faca["id"], _faca["base"])


func _ponto_malha(pos: Vector2, id: String, m: Dictionary) -> Vector3:
	var guardado = _virtual.get(id)
	_virtual[id] = m
	var pts := pontos_mundo(id)
	var sem_grude := Input.is_key_pressed(KEY_SHIFT)   # Shift: sem grudar
	var h := _escolher(pos, "vertice", id) if not sem_grude else {}
	var ha := _escolher(pos, "aresta", id) if not sem_grude else {}
	if guardado == null:
		_virtual.erase(id)
	else:
		_virtual[id] = guardado
	if h.has("v"):
		return pts[h["v"]]
	if ha.has("a"):
		# Gruda na aresta, no ponto dela mais perto do mouse na tela; Ctrl vai ao meio.
		var cam_a: Camera3D = tela.vista.camera
		var pa: Vector3 = pts[ha["a"][0]]
		var pb: Vector3 = pts[ha["a"][1]]
		var sa := cam_a.unproject_position(pa)
		var sb := cam_a.unproject_position(pb)
		var t := 0.5
		if not Input.is_key_pressed(KEY_CTRL) and sa.distance_to(sb) > 0.5:
			t = clampf((pos - sa).dot(sb - sa) / (sb - sa).length_squared(), 0.0, 1.0)
		return pa.lerp(pb, t)
	var cam: Camera3D = tela.vista.camera
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	var melhor_t := INF
	for face in m["f"]:
		var f := CMMalha.leque(pts, face)
		for k in range(1, f.size() - 1):
			var t = Geometry3D.ray_intersects_triangle(o, d, pts[f[0]], pts[f[k]], pts[f[k + 1]])
			if t != null and (t - o).length() < melhor_t:
				melhor_t = (t - o).length()
	if melhor_t < INF:
		return o + d * melhor_t
	# Fora da malha: o plano que passa pelo meio do bloco, de frente para a câmera.
	var c := CMMapa.aabb_bloco(tela.cmd.mapa.achar(id)).get_center()
	var fw: Vector3 = -cam.global_transform.basis.z
	var den := d.dot(fw)
	return o + d * ((c - o).dot(fw) / den) if absf(den) > 0.0001 else c


## O plano da faca no espaço do mundo: ponto e normal (ou vazio se as duas pontas coincidem).
func _plano_faca() -> Array:
	var ab: Vector3 = _faca["b"] - _faca["a"]
	var fw: Vector3 = -tela.vista.camera.global_transform.basis.z
	var n := ab.cross(fw)
	if ab.length() < 0.001 or n.length() < 0.0001:
		return []
	return [_faca["a"], n.normalized()]


## Prévia leve: as linhas onde o plano atravessa cada bloco em edição; o corte de verdade é na confirmação.
func _faca_previa() -> void:
	var plano := _plano_faca() if _faca["tem_b"] else []
	var linhas := PackedVector3Array()
	if not plano.is_empty():
		for id in blocos():
			var b: Dictionary = tela.cmd.mapa.achar(id)
			var tam := CMFormas.dims_locais(b)
			var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
			var centro := CMMapa.aabb_bloco(b).get_center()
			var l := CMMalha.linhas_plano(_malha(id), rot.inverse() * (plano[0] - centro), rot.inverse() * plano[1], tam)
			linhas.append_array(_linhas_para_mundo(id, l))
	_faca["linhas"] = linhas
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func faca_movimento(pos: Vector2) -> void:
	if _faca.get("caminho", false):
		_kn_movimento(pos)
		return
	var p := _ponto_faca(pos)
	if _faca["fase"] == "A":
		_faca["a"] = p
		_faca["b"] = p
		tela._desenhar_edicao()
	else:
		_faca["b"] = p
		_faca["tem_b"] = true
		_faca_previa()


func faca_botao(e: InputEventMouseButton) -> bool:
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	if not e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	if not e.pressed:
		return true
	if e.button_index == MOUSE_BUTTON_RIGHT:
		faca_cancelar()
		return true
	if _faca.get("caminho", false):
		_kn_clique(e.position)
		return true
	var p := _ponto_faca(e.position)
	if _faca["fase"] == "A":
		_faca["a"] = p
		_faca["b"] = p
		_faca["fase"] = "B"
		tela._atualizar_rodape()
	else:
		_faca["b"] = p
		_faca["tem_b"] = true
		faca_confirmar()
	return true


func faca_tecla(e: InputEventKey) -> bool:
	if _faca.get("caminho", false):
		return _kn_tecla(e)
	if e.keycode == KEY_ESCAPE:
		faca_cancelar()
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		faca_confirmar()
	elif e.keycode == KEY_C and not e.ctrl_pressed:
		var ordem := ["dividir", "positivo", "negativo"]
		_faca["modo"] = ordem[(ordem.find(_faca["modo"]) + 1) % 3]
		if _faca["fase"] == "B":
			_faca_previa()
		else:
			tela._atualizar_rodape()
	return true


func faca_cancelar() -> void:
	_faca = {}
	fim_previa()
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func faca_confirmar() -> void:
	if _faca.get("caminho", false):
		_kn_confirmar()
		return
	var c := _faca
	var plano := _plano_faca() if c["tem_b"] else []
	if plano.is_empty():
		faca_cancelar()
		tela._aviso_curto("Faca: marque dois pontos diferentes")
		return
	_faca = {}
	fim_previa()
	# A faca corta todos os blocos em edição (um passo só no Ctrl+Z).
	var ids := blocos()
	tela.cmd.grupo_desfazer(true)
	for id in ids:
		materializar(id)
	var resultados := {}
	var ultimo_erro := ""
	for id in ids:
		var r: Dictionary = tela.executar("malha_cortar_plano", {"id": id, "ponto": CMMapa.arr(plano[0]), "normal": CMMapa.arr(plano[1]), "modo": c["modo"]})
		if r.get("ok", false):
			resultados[id] = r
		else:
			ultimo_erro = str(r.get("erro", "Não deu para cortar"))
	tela.cmd.grupo_desfazer(false)
	if not resultados.is_empty():
		tela.sons.tocar("cortar")
		limpar()
		for id in resultados:
			_ativar(id)
			sel_v = resultados[id]["novos"].duplicate()
	else:
		tela._aviso_curto(ultimo_erro if ultimo_erro != "" else "Não deu para cortar")
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func dica_faca() -> String:
	if _faca.get("caminho", false):
		var f := _faca
		var pts: int = (f["atual"] as Array).size()
		var inicio := "clique marca o primeiro ponto" if pts == 0 and (f["cortes"] as Array).is_empty() else "clique marca o próximo ponto"
		return "Faca · %s (gruda na aresta e no vértice; Ctrl no meio; Shift não gruda) · E nova linha · C ângulo %s · Z corta através %s · Enter corta · Esc cancela" % [
			inicio, "ligado" if f["angulo"] else "livre", "ligado" if f["atraves"] else "desligado"]
	var nome: String = {"dividir": "só corta", "positivo": "clipping: guarda a frente", "negativo": "clipping: guarda o fundo"}[_faca["modo"]]
	if _faca["fase"] == "A":
		return "Faca · %s · clique o primeiro ponto (grudado no vértice; Ctrl no meio da aresta) · C muda o modo · Esc cancela" % nome
	return "Faca · %s · clique o segundo ponto para cortar (o plano segue a direção da câmera) · C muda o modo · Enter grava · Esc cancela" % nome


# --- K: faca do Blender (caminho de pontos) ---------------------------------------

func _kn_camera() -> Vector3:
	return tela.vista.camera.global_position


## Os segmentos {a, b, cam} em coordenadas do mundo dos pontos marcados (e, na prévia, do trecho até o mouse).
func _kn_segmentos(com_movel: bool) -> Array:
	var segs: Array = []
	var linhas: Array = (_faca["cortes"] as Array).duplicate()
	var atual: Array = (_faca["atual"] as Array).duplicate()
	if com_movel and not (_faca["movel"] as Dictionary).is_empty() and not atual.is_empty():
		atual.append(_faca["movel"])
	linhas.append(atual)
	for corte in linhas:
		for i in range((corte as Array).size() - 1):
			var p0: Vector3 = corte[i]["p"]
			var p1: Vector3 = corte[i + 1]["p"]
			if p0.distance_to(p1) > 0.0005:
				segs.append({"a": p0, "b": p1, "camera": corte[i + 1]["cam"]})
	return segs


func _kn_ponto(pos: Vector2) -> Vector3:
	var alvo := pos
	var atual: Array = _faca["atual"]
	if _faca["angulo"] and not atual.is_empty():
		# C: o trecho segue múltiplos de 45° na tela a partir do último ponto.
		var origem: Vector2 = tela.vista.camera.unproject_position(atual[atual.size() - 1]["p"])
		var dv: Vector2 = pos - origem
		if dv.length() > 1.0:
			var ang := roundf(dv.angle() / (PI / 4.0)) * (PI / 4.0)
			alvo = origem + Vector2.from_angle(ang) * dv.length()
	return _ponto_faca(alvo)


func _kn_movimento(pos: Vector2) -> void:
	_faca["movel"] = {"p": _kn_ponto(pos), "cam": _kn_camera()}
	_kn_previa()


func _kn_clique(pos: Vector2) -> void:
	var pt := {"p": _kn_ponto(pos), "cam": _kn_camera()}
	var atual: Array = _faca["atual"]
	if not atual.is_empty() and atual[atual.size() - 1]["p"].distance_to(pt["p"]) < 0.0005:
		return
	atual.append(pt)
	_faca["movel"] = pt
	_kn_previa()
	tela._atualizar_rodape()


func _kn_tecla(e: InputEventKey) -> bool:
	if e.echo:
		return true
	match e.keycode:
		KEY_ESCAPE:
			faca_cancelar()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_kn_confirmar()
		KEY_E:
			# Nova linha: fecha a atual (se tem 2 pontos ou mais) e começa outra.
			var atual: Array = _faca["atual"]
			if atual.size() >= 2:
				(_faca["cortes"] as Array).append(atual)
			_faca["atual"] = []
			_kn_previa()
			tela._atualizar_rodape()
		KEY_C:
			_faca["angulo"] = not _faca["angulo"]
			tela._aviso_curto("Faca: ângulo %s" % ("travado em múltiplos de 45° na tela" if _faca["angulo"] else "livre"))
			tela._atualizar_rodape()
		KEY_Z:
			_faca["atraves"] = not _faca["atraves"]
			tela._aviso_curto("Faca: corta %s" % ("através (também o que está atrás)" if _faca["atraves"] else "só o que se vê"))
			_kn_previa()
			tela._atualizar_rodape()
	return true


## Prévia leve: só as linhas onde cada segmento cruza as faces; a malha é cortada ao confirmar.
func _kn_previa() -> void:
	var linhas := PackedVector3Array()
	var segs := _kn_segmentos(true)
	if not segs.is_empty():
		for id in blocos():
			var b: Dictionary = tela.cmd.mapa.achar(id)
			var tam := CMFormas.dims_locais(b)
			var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
			var centro := CMMapa.aabb_bloco(b).get_center()
			var locais: Array = []
			for s in segs:
				locais.append({"a": rot.inverse() * (s["a"] - centro), "b": rot.inverse() * (s["b"] - centro), "cam": rot.inverse() * (s["camera"] - centro)})
			var r := CMMalha.faca_caminho(_malha(id), tam, locais, _faca["atraves"], true)
			if r.has("linhas"):
				linhas.append_array(_linhas_para_mundo(id, r["linhas"]))
	_faca["linhas"] = linhas
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func _kn_confirmar() -> void:
	var c := _faca
	var segs := _kn_segmentos(false)
	if segs.is_empty():
		faca_cancelar()
		tela._aviso_curto("Faca: marque pelo menos dois pontos diferentes")
		return
	_faca = {}
	fim_previa()
	var ids := blocos()
	tela.cmd.grupo_desfazer(true)
	for id in ids:
		materializar(id)
	var resultados := {}
	var ultimo_erro := ""
	var mundo: Array = []
	for s in segs:
		mundo.append({"a": CMMapa.arr(s["a"]), "b": CMMapa.arr(s["b"]), "camera": CMMapa.arr(s["camera"])})
	for id in ids:
		var r: Dictionary = tela.executar("malha_faca", {"id": id, "segmentos": mundo, "atraves": c["atraves"]})
		if r.get("ok", false):
			resultados[id] = r
		else:
			ultimo_erro = str(r.get("erro", "Não deu para cortar"))
	tela.cmd.grupo_desfazer(false)
	if not resultados.is_empty():
		tela.sons.tocar("cortar")
		limpar()
		for id in resultados:
			_ativar(id)
			sel_v = resultados[id]["novos"].duplicate()
	else:
		tela._aviso_curto(ultimo_erro if ultimo_erro != "" else "Não deu para cortar")
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func cortar() -> void:
	var id := bloco()
	if id == "" or tela.transformar.ativo or corte_ativo():
		return
	var arestas := _arestas_escolhidas(id)
	var base_c := _malha(id).duplicate(true)
	_corte = {"id": id, "cortes": int(param["cortes"]), "deslize": 0.0, "fase": "pairar", "aresta": [], "base": base_c, "pa": CMMalha._faces_por_aresta(base_c)}
	if not arestas.is_empty():
		_corte["aresta"] = [mini(arestas[0][0], arestas[0][1]), maxi(arestas[0][0], arestas[0][1])]
	fim_previa()
	if _corte["aresta"].is_empty():
		corte_movimento(tela._mouse)   # a prévia já aparece sob o cursor, sem esperar o mouse mexer
	_corte_previa()
	tela._atualizar_rodape()


## Durante o arrasto só a linha do corte é desenhada (leve, cabe num quadro); o corte de verdade é feito
## ao confirmar (`malha_cortar`).
func _corte_previa() -> void:
	var id: String = _corte["id"]
	_corte.erase("linhas")
	var a: Array = _corte["aresta"]
	var r := {"erro": "sem aresta"}
	if not a.is_empty():
		r = CMMalha.corte_em_anel_linhas(_corte["base"], a[0], a[1], _corte["cortes"], _corte["deslize"], _corte["pa"])
	if not r.has("erro"):
		_corte["linhas"] = _linhas_para_mundo(id, r["linhas"])
	tela._desenhar_edicao()
	tela._atualizar_rodape()


## Pontos de linha em coordenadas normalizadas do bloco `id` → mundo.
func _linhas_para_mundo(id: String, linhas: PackedVector3Array) -> PackedVector3Array:
	var b: Dictionary = tela.cmd.mapa.achar(id)
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var centro := CMMapa.aabb_bloco(b).get_center()
	var r := PackedVector3Array()
	r.resize(linhas.size())
	for i in linhas.size():
		r[i] = centro + rot * (linhas[i] * tam)
	return r


## Pontos do bloco na tela como eram antes do corte (a base, sem a prévia).
func _pts_base(id: String) -> PackedVector3Array:
	var guardado = _virtual.get(id)
	_virtual[id] = _corte["base"]
	var pts := pontos_mundo(id)
	if guardado == null:
		_virtual.erase(id)
	else:
		_virtual[id] = guardado
	return pts


func corte_movimento(pos: Vector2) -> void:
	var id: String = _corte["id"]
	if _corte["fase"] == "pairar":
		var guardado = _virtual.get(id)
		_virtual[id] = _corte["base"]
		var nova := _aresta_do_corte(pos, id)
		if guardado == null:
			_virtual.erase(id)
		else:
			_virtual[id] = guardado
		if not nova.is_empty():
			nova = [mini(nova[0], nova[1]), maxi(nova[0], nova[1])]
		if nova != _corte["aresta"]:
			_corte["aresta"] = nova
			_corte["deslize"] = 0.0
			_corte_previa()
		return
	var d: float = (pos - _corte["m0"]).dot(_corte["dir"]) / maxf(_corte["comp"] * 0.5, 20.0)
	d = clampf(d, -0.98, 0.98)
	if absf(d - _corte["deslize"]) > 0.001:
		_corte["deslize"] = d
		_corte_previa()


## Botões do mouse durante o corte. Devolve true se usou o botão (o meio, da câmera, passa).
func corte_botao(e: InputEventMouseButton) -> bool:
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed:
			corte_roda(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return true
	if not e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	if not e.pressed:
		return true
	if e.button_index == MOUSE_BUTTON_RIGHT:
		# Como no Blender: escolhendo o anel, o direito desiste da ferramenta; já deslizando, ele é a exceção do
		# "botão direito = Esc" e grava o corte na posição padrão (no meio).
		if _corte["fase"] == "pairar":
			corte_cancelar()
		else:
			_corte["deslize"] = 0.0
			corte_confirmar()
		return true
	if _corte["aresta"].is_empty():
		return true
	if _corte["fase"] == "pairar":
		var a: Array = _corte["aresta"]
		var pts := _pts_base(_corte["id"])
		var cam: Camera3D = tela.vista.camera
		var pa := cam.unproject_position(pts[a[0]])
		var pb := cam.unproject_position(pts[a[1]])
		_corte["fase"] = "deslizar"
		_corte["m0"] = e.position
		_corte["dir"] = (pb - pa).normalized() if pa.distance_to(pb) > 0.5 else Vector2.RIGHT
		_corte["comp"] = pa.distance_to(pb)
		tela._atualizar_rodape()
	else:
		corte_confirmar()
	return true


func corte_roda(dir: int) -> void:
	_corte["cortes"] = clampi(int(_corte["cortes"]) + dir, 1, 16)
	param["cortes"] = _corte["cortes"]
	_corte_previa()


func corte_tecla(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		corte_cancelar()
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if _corte["aresta"].is_empty():
			corte_cancelar()
		else:
			corte_confirmar()
	return true


func corte_cancelar() -> void:
	var id: String = _corte["id"]
	_corte = {}
	_virtual.erase(id)
	fim_previa()
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func corte_confirmar() -> void:
	var c := _corte
	_corte = {}
	var id: String = c["id"]
	_virtual.erase(id)
	fim_previa()
	materializar(id)
	var r: Dictionary = tela.executar("malha_cortar", {"id": id, "a": c["aresta"][0], "b": c["aresta"][1], "cortes": c["cortes"], "deslize": c["deslize"]})
	if r.get("ok", false):
		tela.sons.tocar("cortar")
		limpar()
		sel_v = r["novos"].duplicate()
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func dica_corte() -> String:
	var n: int = _corte["cortes"]
	var cortes := "%d corte%s" % [n, "" if n == 1 else "s"]
	if _corte["fase"] == "pairar":
		return "Corte em anel · %s (roda muda) · passe o mouse numa aresta · clique fixa · botão direito ou Esc cancela" % cortes
	return "Corte em anel · %s · deslize %d%% · mexa o mouse para deslizar · clique grava · botão direito grava no meio · Esc cancela" % [cortes, roundi(_corte["deslize"] * 100.0)]


# --- Shift+Q: Quad Slice (grade de colunas × linhas nas faces escolhidas, como no Hammer) ---------
var _qs := {}
const QS_PX := 36.0   # pixels de mouse por linha ou coluna


func qs_ativo() -> bool:
	return not _qs.is_empty()


func iniciar_quad_slice() -> void:
	var id := bloco()
	if id == "" or tela.transformar.ativo or interativo():
		return
	if sel_f.is_empty():
		tela._aviso_curto("Quad Slice: escolha faces quadradas (modo 3)")
		return
	_qs = {"id": id, "faces": sel_f.duplicate(), "base": _malha(id).duplicate(true), "colunas": 2, "linhas": 2, "m0": tela._mouse, "sel_antes": sel_f.duplicate()}
	fim_previa()
	_qs_previa()
	tela._atualizar_rodape()


func _qs_previa() -> void:
	var id: String = _qs["id"]
	var r := CMMalha.quad_slice(_qs["base"], _qs["faces"], int(_qs["colunas"]), int(_qs["linhas"]))
	if r.has("erro"):
		_virtual.erase(id)
		sel_f = _qs["sel_antes"].duplicate()
		fim_previa()
	else:
		_virtual[id] = {"v": r["v"], "f": r["f"]}
		sel_f = r["faces"].duplicate()
		_mostrar(id, _virtual[id])
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func qs_movimento(pos: Vector2) -> void:
	var d: Vector2 = pos - _qs["m0"]
	var c := clampi(2 + roundi(d.x / (QS_PX * CMTema.escala)), 1, 32)
	var l := clampi(2 + roundi(-d.y / (QS_PX * CMTema.escala)), 1, 32)
	if c != _qs["colunas"] or l != _qs["linhas"]:
		_qs["colunas"] = c
		_qs["linhas"] = l
		_qs_previa()


func qs_botao(e: InputEventMouseButton) -> bool:
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed:
			var d := 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			_qs["colunas"] = clampi(int(_qs["colunas"]) + d, 1, 32)
			_qs["linhas"] = clampi(int(_qs["linhas"]) + d, 1, 32)
			# O mouse recomeça daqui: senão o próximo movimento desfaz o ajuste da roda.
			_qs["m0"] = tela._mouse - Vector2((int(_qs["colunas"]) - 2) * QS_PX * CMTema.escala, -(int(_qs["linhas"]) - 2) * QS_PX * CMTema.escala)
			_qs_previa()
		return true
	if not e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	if e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			qs_confirmar()
		else:
			qs_cancelar()
	return true


func qs_tecla(e: InputEventKey) -> bool:
	if e.keycode == KEY_ESCAPE:
		qs_cancelar()
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		qs_confirmar()
	elif e.keycode in [KEY_UP, KEY_RIGHT, KEY_KP_ADD, KEY_EQUAL] or (e.keycode == KEY_DOWN or e.keycode == KEY_LEFT or e.keycode == KEY_KP_SUBTRACT or e.keycode == KEY_MINUS):
		var d := 1 if e.keycode in [KEY_UP, KEY_RIGHT, KEY_KP_ADD, KEY_EQUAL] else -1
		_qs["colunas"] = clampi(int(_qs["colunas"]) + d, 1, 32)
		_qs["linhas"] = clampi(int(_qs["linhas"]) + d, 1, 32)
		_qs["m0"] = tela._mouse - Vector2((int(_qs["colunas"]) - 2) * QS_PX * CMTema.escala, -(int(_qs["linhas"]) - 2) * QS_PX * CMTema.escala)
		_qs_previa()
	return true


func qs_cancelar() -> void:
	var id: String = _qs["id"]
	sel_f = _qs["sel_antes"].duplicate()
	_qs = {}
	_virtual.erase(id)
	fim_previa()
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func qs_confirmar() -> void:
	var c := _qs
	var id: String = c["id"]
	sel_f = c["sel_antes"].duplicate()
	_qs = {}
	_virtual.erase(id)
	fim_previa()
	materializar(id)
	var r: Dictionary = tela.executar("malha_quad_slice", {"id": id, "faces": c["faces"], "colunas": c["colunas"], "linhas": c["linhas"]})
	if r.get("ok", false):
		tela.sons.tocar("cortar")
		limpar()
		sel_f = r["faces"].duplicate()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para dividir")))
	tela._desenhar_edicao()
	tela._atualizar_rodape()


func dica_qs() -> String:
	return "Quad Slice · %d colunas × %d linhas · mouse: ← → colunas, ↑ ↓ linhas · roda muda as duas · clique ou Enter grava · botão direito ou Esc cancela" % [_qs["colunas"], _qs["linhas"]]


## X / Delete: apaga o que está escolhido no modo atual (vértices, arestas ou faces) e as faces que dependem.
func apagar(tipo: String = "") -> void:
	var id := bloco()
	if id == "":
		return
	var p := {"id": id}
	match tipo if tipo != "" else tela.modo_sel:
		"vertice":
			p["vertices"] = sel_v.duplicate()
		"aresta":
			p["arestas"] = sel_a.duplicate()
		"face":
			p["faces"] = sel_f.duplicate()
	if p.size() == 1 or p.values()[1].is_empty():
		tela._aviso_curto("Apagar: escolha vértices, arestas ou faces")
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_apagar", p)
	if r.get("ok", false):
		limpar()
		tela._desenhar_edicao()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para apagar")))


## Sombreado das faces escolhidas (ou do bloco inteiro, sem faces escolhidas): suave ou plano, como o Shade Smooth e o
## Shade Flat do Blender; o ângulo do Auto Smooth fica no painel do bloco.
func sombrear(suave: bool) -> void:
	var id := bloco()
	if id == "":
		return
	var faces := _faces_escolhidas(id)
	materializar(id)
	var p := {"ids": [id], "modo": "suave" if suave else "plano"}
	if not faces.is_empty() and tela.modo_sel == "face":
		p["faces"] = faces
	var r: Dictionary = tela.executar("bloco_sombra", p)
	if r.get("ok", false):
		tela._aviso_curto("Sombreado %s%s" % ["suave" if suave else "plano", " nas faces escolhidas" if p.has("faces") else ""])
		tela._desenhar_edicao()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para mudar o sombreado")))


## Ctrl+Delete (e X → Dissolver): dissolve o que está escolhido no modo de seleção atual, ou `tipo` ("vertice", "aresta"
## ou "face") dado pelo menu do X, sem abrir buraco: as faces em volta viram uma só.
func dissolver(tipo: String = "") -> void:
	var id := bloco()
	if id == "":
		return
	if tipo == "":
		tipo = tela.modo_sel
	var p := {"id": id}
	match tipo:
		"vertice":
			p["vertices"] = sel_v.duplicate()
		"aresta":
			p["arestas"] = sel_a.duplicate()
			if p["arestas"].is_empty() and sel_v.size() >= 2:
				p["arestas"] = _arestas_escolhidas(id)
		_:
			p["faces"] = _faces_escolhidas(id)
	if p.size() == 1 or p.values()[1].is_empty():
		tela._aviso_curto("Dissolver: escolha vértices, arestas ou faces")
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_dissolver", p)
	if r.get("ok", false):
		limpar()
		sel_f = r["faces"].duplicate()
		tela.sons.tocar("fundir", 0.9)
		tela._desenhar_edicao()
		if int(r.get("ignorados", 0)) > 0:
			tela._aviso_curto("%d ficaram como estavam (de borda ou sem face dos dois lados)" % int(r["ignorados"]))
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para dissolver")))


## M: funde os vértices escolhidos (centro, primeiro, último, colapsar) ou os que estão colados.
func fundir(modo: String) -> void:
	var id := bloco()
	if id == "":
		return
	var vs := vertices_efetivos()
	if vs.size() < 2 and modo != "distancia":
		tela._aviso_curto("Fundir: escolha 2 ou mais vértices")
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_fundir", {"id": id, "vertices": vs, "modo": modo, "limite": 0.01})
	if r.get("ok", false):
		limpar()
		sel_v = r["vertices"].duplicate()
		tela.sons.tocar("fundir")
		tela._aviso_curto("%d vértice%s fundido%s" % [r["juntados"], "" if r["juntados"] == 1 else "s", "" if r["juntados"] == 1 else "s"])
		tela._desenhar_edicao()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para fundir")))


## Ctrl+J: junta os vértices que estão colados (a 1 cm ou menos), só os escolhidos ou a malha toda.
func juntar_proximos() -> void:
	var id := bloco()
	if id == "":
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_fundir", {"id": id, "vertices": vertices_efetivos(), "modo": "distancia", "limite": 0.01})
	if r.get("ok", false):
		limpar()
		sel_v = r["vertices"].duplicate()
		tela.sons.tocar("fundir", 1.15)
		tela._aviso_curto("%d vértice%s juntado%s" % [r["juntados"], "" if r["juntados"] == 1 else "s", "" if r["juntados"] == 1 else "s"])
		tela._desenhar_edicao()
	else:
		tela._aviso_curto("Nada para juntar: nenhum vértice colado a outro" if str(r.get("erro", "")) == "Nenhum vértice para fundir" else str(r.get("erro", "Não deu para juntar")))


## Ctrl+X: combina as faces escolhidas (ou as duas faces de cada aresta escolhida) numa face só.
func combinar() -> void:
	var id := bloco()
	if id == "":
		return
	var p := {"id": id, "faces": sel_f.duplicate(), "arestas": sel_a.duplicate()}
	if sel_f.size() < 2 and sel_a.is_empty():
		tela._aviso_curto("Combinar: escolha 2 ou mais faces vizinhas (ou arestas entre faces)")
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_combinar", p)
	if r.get("ok", false):
		limpar()
		sel_f = r["faces"].duplicate()
		tela.sons.tocar("fundir", 0.9)
		tela._desenhar_edicao()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para combinar")))


## B: ponte (Bridge Edge Loops) interativa entre duas faces ou dois laços de borda escolhidos, como o chanfro: a
## prévia aparece ao vivo, o mouse para cima/para baixo dá a Curvatura (fator do perfil, de -2 a 2), a roda muda o
## número de cortes (Ctrl+roda troca a forma da curva), um número digitado dá a curvatura exata, Enter ou clique
## confirma e Esc ou o botão direito cancela. Faces ou laços em blocos DIFERENTES juntam os blocos numa malha só
## (como um Ctrl+J automático) e fazem a ponte, num passo só no Ctrl+Z. Depois de confirmar o painel de ajustar a
## última operação segue aberto, para o ajuste fino com números.
func ponte() -> void:
	if interativo() or tela.transformar.ativo:
		return
	var volta := bloco()
	if volta == "":
		return
	var alvos := _coletar(Callable(self, "_dados_ponte"))
	var n_itens := 0
	for id in alvos:
		n_itens += (alvos[id]["faces"] as Array).size() + (alvos[id]["arestas"] as Array).size()
	if alvos.is_empty() or (tela.modo_sel == "face" and n_itens < 2):
		tela._aviso_curto("Ponte: escolha duas faces (modo 3) ou dois laços de arestas de borda")
		return
	var unir: Array = []
	var primeiro: String = alvos.keys()[0]
	var entrada: Dictionary = alvos[primeiro]
	if alvos.size() > 1:
		unir = alvos.keys()
		for id in unir:
			if CMFormas.negativo(tela.cmd.mapa.achar(id)):
				tela._aviso_curto("Ponte entre objetos: o bloco negativo (vão) %s não entra, ele só corta" % id)
				return
		var jt: Dictionary = tela.cmd._malha_juntada(unir)
		var faces: Array = []
		var arestas: Array = []
		for k in unir.size():
			var dv: int = jt["desloc_v"][k]
			var df: int = jt["desloc_f"][k]
			for fi in alvos[unir[k]]["faces"]:
				faces.append(int(fi) + df)
			for a in alvos[unir[k]]["arestas"]:
				arestas.append([int(a[0]) + dv, int(a[1]) + dv])
		entrada = {"faces": faces, "arestas": arestas, "base": {"v": jt["v"], "f": jt["f"]}, "antes": alvos[primeiro]["antes"]}
	var vs: Array = []
	var vistos := {}
	var malha_base: Dictionary = entrada["base"]
	for fi in entrada["faces"]:
		for v in malha_base["f"][int(fi)]:
			if not vistos.has(v):
				vistos[v] = true
				vs.append(v)
	for a in entrada["arestas"]:
		for v in a:
			if not vistos.has(v):
				vistos[v] = true
				vs.append(v)
	entrada["vertices"] = vs
	# Antes de começar, o que a ponte vai dizer se não der: sem prévia o usuário só via a instrução genérica.
	var teste := CMMalha.ponte_loops(malha_base, entrada["faces"], entrada["arestas"], _opc_ponte(CMFormas.dims_locais(tela.cmd.mapa.achar(primeiro)), 0.0, 1, param_ponte["forma"]))
	if teste.has("erro"):
		tela._aviso_curto(str(teste["erro"]))
		return
	var extras := {}
	for id in alvos:
		if id != primeiro:
			extras[id] = alvos[id]["antes"]
	for id in alvos:
		_ativar(id)
		sel_v = []
		sel_a = []
		sel_f = alvos[id]["faces"].duplicate()
	_ativar(volta)
	_extrusao = {"tipo": "ponte", "id": primeiro, "blocos": {primeiro: entrada}, "unir": unir, "extras": extras}
	if not unir.is_empty():
		_virtual[primeiro] = malha_base   # os vértices dos outros blocos já entram na conta (pontos_mundo, prévia)
	fim_previa()
	if not tela.transformar.iniciar_malha("ponte", {primeiro: vs}):
		descartar_extrusao()
		return
	tela.transformar.pelo_arrasto = false
	tela.transformar.segmentos = int(param_ponte["cortes"]) + 1
	tela.transformar.forma_ponte = str(param_ponte["forma"])
	tela.transformar.param = float(param_ponte["perfil"])
	tela.transformar.atualizar()
	tela._atualizar_rodape()


func _dados_ponte(id: String) -> Dictionary:
	if tela.modo_sel == "face":
		if sel_f.is_empty():
			return {}
		return {"faces": sel_f.duplicate(), "arestas": []}
	var arestas := _arestas_escolhidas(id)
	if arestas.is_empty():
		return {}
	return {"faces": [], "arestas": arestas}


## As opções da ponte para a malha `tam` com a curvatura, os cortes (`segmentos` = cortes + 1) e a forma dadas.
func _opc_ponte(tam: Vector3, curvatura: float, segmentos: int, forma: String) -> Dictionary:
	var opc := param_ponte.duplicate()
	opc["tam"] = tam
	opc["perfil"] = curvatura
	opc["cortes"] = maxi(segmentos - 1, 0)
	opc["forma"] = forma
	return opc


## Por que a ponte da prévia não saiu (vazio se saiu), para o rótulo do mouse.
var erro_ponte := ""


## Faz a ponte de verdade (e a junção dos blocos de `unir`, se houver), tudo num passo só no desfazer. Devolve o
## resultado de malha_ponte; se a ponte falhar depois de juntar, desfaz a junção.
func _ponte_executar(id: String, base: Dictionary, unir: Array, opc: Dictionary) -> Dictionary:
	var p := {"id": id, "faces": base.get("faces", []), "arestas": base.get("arestas", [])}
	for k in ["torcao", "modo", "cortes", "suavidade", "perfil", "forma", "altura", "invertido", "dir"]:
		if opc.has(k):
			p[k] = opc[k]
	var n0: int = tela.cmd.tamanho_historico()
	tela.cmd.grupo_desfazer(true)
	for bid in (unir if not unir.is_empty() else [id]):
		materializar(bid)
	var r := {"ok": true}
	if not unir.is_empty():
		r = tela.executar("malha_juntar_objetos", {"ids": unir, "limite": 0.0})
	if r.get("ok", false):
		r = tela.executar("malha_ponte", p)
	tela.cmd.grupo_desfazer(false)
	if not r.get("ok", false) and tela.cmd.tamanho_historico() > n0:
		tela.executar("desfazer")
	return r


# --- Ajustar última operação: Bridge Edge Loops --------------------------------------

## Opções da ponte (as do Bridge Edge Loops do Blender): lembradas entre as pontes.
var param_ponte := {"modo": "reto", "cortes": 0, "torcao": 0, "suavidade": 1.0, "perfil": 0.0, "forma": "liso", "dir": "radial", "altura": 0.0, "invertido": false}
## A ponte que o painel ajusta: {id, base (faces ou arestas escolhidas), n (passos no histórico), sel (as faces novas), aplicada}.
var _ponte_op := {}


func _ponte_painel(id: String, base: Dictionary, aplicada: bool, _r: Dictionary, unir: Array = []) -> void:
	_ponte_op = {"id": id, "base": base, "n": tela.cmd.tamanho_historico(), "sel": sel_f.duplicate(), "aplicada": aplicada, "unir": unir}
	var painel: CMPainelOp = tela.painel_op
	painel.montar("Bridge Edge Loops", [
		{"nome": "modo", "rotulo": "Conexão", "tipo": "opcoes", "opcoes": [["reto", "Reto"], ["suave", "Suave"], ["escada", "Escada"]], "dica": "Reto liga em linha; Suave curva saindo na direção das faces vizinhas; Escada faz degraus entre o laço menor e o maior"},
		{"nome": "cortes", "rotulo": "Número de cortes", "tipo": "inteiro", "min": 0, "max": 32, "rotulos": {"escada": "Degraus"}, "dica": "Anéis intermediários entre os dois laços (em Escada, o número de degraus)"},
		{"nome": "torcao", "rotulo": "Torção", "tipo": "inteiro", "min": -64, "max": 64, "dica": "Gira a ligação entre os laços"},
		{"nome": "suavidade", "rotulo": "Suavidade", "tipo": "numero", "min": 0, "max": 2, "passo": 0.05, "modos": ["suave"], "dica": "Força da curva que sai de cada laço"},
		{"nome": "perfil", "rotulo": "Curvatura", "tipo": "numero", "min": -2, "max": 2, "passo": 0.05, "modos": ["reto", "suave"], "dica": "Fator do perfil: arqueia o meio da ponte para fora (+) ou para dentro (-); só aparece com cortes"},
		{"nome": "forma", "rotulo": "Forma da curva", "tipo": "opcoes", "opcoes": [["liso", "Suave"], ["esfera", "Esfera"], ["raiz", "Raiz"], ["quadrado", "Quadrado inverso"], ["agudo", "Afiado"]], "modos": ["reto", "suave"]},
		{"nome": "dir", "rotulo": "Direção da curva", "tipo": "opcoes", "opcoes": [["radial", "Para fora do laço"], ["cima", "Para cima"]], "modos": ["reto", "suave"], "dica": "Para fora do laço é o Bridge do Blender (barril); Para cima faz arco de ponte e abóbada"},
		{"nome": "altura", "rotulo": "Altura do degrau (m)", "tipo": "numero", "min": 0, "max": 20, "passo": 0.05, "modos": ["escada"], "dica": "0 divide o espaço por igual pelo número de degraus; maior que 0 manda a altura e o número de degraus segue"},
		{"nome": "invertido", "rotulo": "Começa pelo tread", "tipo": "marca", "modos": ["escada"], "dica": "O degrau começa para o lado (tread) em vez de para a frente (riser)"},
	], param_ponte)
	if not painel.mudou.is_connected(_ponte_ajustar):
		painel.mudou.connect(_ponte_ajustar)
	painel.valido = _ponte_valida


func _ponte_valida() -> bool:
	if _ponte_op.is_empty() or not tela.modo_edicao or bloco() != _ponte_op["id"]:
		return false
	if _ponte_op["aplicada"] and (tela.cmd.tamanho_historico() != _ponte_op["n"] or sel_f != _ponte_op["sel"]):
		return false
	return true


func _ponte_ajustar(vals: Dictionary) -> void:
	if not _ponte_valida():
		tela.painel_op.fechar()
		return
	param_ponte.merge(vals, true)
	if _ponte_op["aplicada"]:
		tela.executar("desfazer")
	var r: Dictionary = _ponte_executar(_ponte_op["id"], _ponte_op["base"], _ponte_op.get("unir", []), param_ponte)
	if r.get("ok", false):
		sel_f = r["faces"].duplicate()
		_ponte_op["aplicada"] = true
		_ponte_op["sel"] = sel_f.duplicate()
	else:
		sel_f = []
		_ponte_op["aplicada"] = false
		_ponte_op["sel"] = []
		tela._aviso_curto(str(r.get("erro", "Não deu para fazer a ponte com essas opções")))
	_ponte_op["n"] = tela.cmd.tamanho_historico()
	tela._desenhar_edicao()


## J: liga os vértices escolhidos na ORDEM dos cliques (sel_v guarda a ordem), cortando as faces por onde o caminho passa.
func conectar_caminho() -> void:
	var id := bloco()
	if id == "":
		return
	if sel_v.size() < 2:
		tela._aviso_curto("J: escolha 2 ou mais vértices (modo 1), na ordem em que o caminho passa")
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_conectar_caminho", {"id": id, "vertices": sel_v.duplicate()})
	if r.get("ok", false):
		limpar()
		sel_a = r["arestas"].duplicate()
		tela.sons.tocar("ligar")
		tela._desenhar_edicao()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para ligar os vértices")))


## F: preenche com uma face o contorno de um buraco ou os vértices escolhidos (3 ou mais).
func preencher() -> void:
	var id := bloco()
	if id == "":
		return
	var vs := sel_v.duplicate()
	for a in sel_a:
		for v in a:
			if not vs.has(v):
				vs.append(v)
	if vs.size() < 3:
		tela._aviso_curto("Preencher: escolha 3 ou mais vértices (ou o contorno de um buraco)")
		return
	materializar(id)
	var r: Dictionary = tela.executar("malha_preencher", {"id": id, "vertices": vs})
	if r.get("ok", false):
		limpar()
		sel_f = r["faces"].duplicate()
		tela._desenhar_edicao()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para preencher")))


## Faces escolhidas, ou as que têm todos os vértices escolhidos.
func _faces_escolhidas(id: String) -> Array:
	var faces := sel_f.duplicate()
	if faces.is_empty() and not sel_v.is_empty():
		var m := _malha(id)
		for fi in m["f"].size():
			if m["f"][fi].all(func(i): return sel_v.has(i)):
				faces.append(fi)
	return faces


# --- extrude (E) ------------------------------------------------------------------

func extrudando() -> bool:
	return not _extrusao.is_empty()


func tipo_operacao() -> String:
	return str(_extrusao.get("tipo", ""))


## As operações interativas (extrudar, inset, chanfro, bevel de vértice, arco) agem na escolha de TODOS os
## blocos em edição, como no Blender: `_extrusao` = {tipo, id (o primeiro), blocos: {id: {base, faces, arestas,
## vertices, antes, …}}}. Cada bloco guarda a malha de antes (`base`) e a escolha de antes (`antes`).

## Junta o que cada bloco em edição tem para a operação: `dados` (método do bloco ativo) devolve {} se o bloco não
## participa, ou os campos dele. Devolve {id: campos + "antes" + "base"}; um "erro" num bloco aborta tudo.
func _coletar(dados: Callable) -> Dictionary:
	var r := {}
	var volta := bloco()
	for id in blocos():
		_ativar(id)
		var d: Dictionary = dados.call(id)
		if d.is_empty():
			continue
		d["antes"] = [sel_v.duplicate(), sel_a.duplicate(), sel_f.duplicate()]
		d["base"] = _malha(id).duplicate(true)
		r[id] = d
	_ativar(volta)
	return r


func _erro_coletado(alvos: Dictionary) -> String:
	for id in alvos:
		if alvos[id].has("erro"):
			return str(alvos[id]["erro"])
	return ""


func _dados_extrudar(id: String) -> Dictionary:
	var faces := _faces_escolhidas(id)
	var arestas: Array = [] if not faces.is_empty() else _arestas_escolhidas(id)
	if faces.is_empty() and arestas.is_empty():
		return {}
	var m := _malha(id)
	var r := CMMalha.extrudar(m, faces, arestas)
	if r.has("erro"):
		return {"erro": r["erro"]}
	var normal := Vector3.ZERO
	if not faces.is_empty():
		normal = CMMalha.normal_media(pontos_mundo(id), m, faces)
	return {"faces": faces, "arestas": arestas, "r": r, "normal": normal}


func _dados_inset(id: String) -> Dictionary:
	var faces := _faces_escolhidas(id)
	if faces.is_empty():
		return {}
	var vs: Array = []
	var vistos := {}
	for fi in faces:
		for v in _malha(id)["f"][fi]:
			if not vistos.has(v):
				vistos[v] = true
				vs.append(v)
	return {"faces": faces, "arestas": [], "vertices": vs}


func _dados_chanfro(id: String) -> Dictionary:
	var arestas := _arestas_escolhidas(id)
	if arestas.is_empty() and not sel_f.is_empty():
		var m := _malha(id)
		var vistas := {}
		for fi in sel_f:
			var f: Array = m["f"][fi]
			for k in f.size():
				var e := [mini(f[k], f[(k + 1) % f.size()]), maxi(f[k], f[(k + 1) % f.size()])]
				if not vistas.has(e):
					vistas[e] = true
					arestas.append(e)
	if arestas.is_empty():
		return {}
	var vs: Array = []
	var vistos := {}
	for e in arestas:
		for v in e:
			if not vistos.has(v):
				vistos[v] = true
				vs.append(v)
	return {"faces": [], "arestas": arestas, "vertices": vs}


func _dados_bevel_vertice(id: String) -> Dictionary:
	var vs := vertices_efetivos()
	if vs.is_empty():
		return {}
	return {"faces": [], "arestas": [], "vertices": vs.duplicate()}


func _vertices_alvo(alvos: Dictionary) -> Dictionary:
	var r := {}
	for id in alvos:
		r[id] = alvos[id]["vertices"]
	return r


## E: extruda as faces (ou arestas) escolhidas em cada bloco em edição e já anda com elas pela normal (faces) ou
## livre (arestas), ao vivo; X/Y/Z, números, S e R valem como no Blender. Enter ou clique confirma;
## Esc cancela só o movimento (a geometria extrudada fica, um Ctrl+Z remove).
func extrudar() -> void:
	var volta := bloco()
	if volta == "" or tela.transformar.ativo:
		return
	var alvos := _coletar(Callable(self, "_dados_extrudar"))
	if alvos.is_empty():
		tela._aviso_curto("Extrude: escolha faces (modo 3) ou arestas (modo 2)")
		return
	var erro := _erro_coletado(alvos)
	if erro != "":
		tela._aviso_curto(erro)
		return
	var novos := {}
	var normal := Vector3.ZERO
	var n_normais := 0
	for id in alvos:
		var r: Dictionary = alvos[id]["r"]
		_virtual[id] = {"v": r["v"], "f": r["f"]}
		_ativar(id)
		sel_v = []
		sel_a = r["arestas"].duplicate()
		sel_f = r["faces"].duplicate()
		novos[id] = r["novos"]
		if not alvos[id]["faces"].is_empty():
			normal += alvos[id]["normal"]
			n_normais += 1
	_ativar(volta)
	_extrusao = {"tipo": "extrudar", "id": alvos.keys()[0], "blocos": alvos}
	fim_previa()
	if not tela.transformar.iniciar_malha("mover", novos, (normal / n_normais) if n_normais > 0 else Vector3.ZERO):
		descartar_extrusao()
		return
	tela.transformar.pelo_arrasto = false
	tela._atualizar_rodape()


## "extrudar", "inset", "chanfro", "chanfro_v" ou "arco" (vazio se nada está em andamento).
func tipo_extrusao() -> String:
	return str(_extrusao.get("tipo", ""))


func descartar_extrusao() -> void:
	if _extrusao.is_empty():
		return
	var e := _extrusao
	var volta := bloco()
	_virtual.clear()
	_extrusao = {}
	for id in e["blocos"]:
		_ativar(id)
		var antes: Array = e["blocos"][id]["antes"]
		sel_v = antes[0]
		sel_a = antes[1]
		sel_f = antes[2]
	for id in e.get("extras", {}):
		_ativar(id)
		var antes_x: Array = e["extras"][id]
		sel_v = antes_x[0]
		sel_a = antes_x[1]
		sel_f = antes_x[2]
	_ativar(volta)
	erro_ponte = ""


## Grava a operação (extrude, inset, chanfro, bevel de vértice, arco) em todos os blocos, num passo só do
## Ctrl+Z. `xf`: pivo, delta, graus, eixo, escala (extrude) e param, individual, segmentos, limitar.
func confirmar_extrusao(xf: Dictionary) -> void:
	if _extrusao.is_empty():
		return
	var e := _extrusao
	_virtual.clear()
	_extrusao = {}
	if e["tipo"] == "ponte":
		_confirmar_ponte(e, xf)
		return
	tela.cmd.grupo_desfazer(true)
	for id in e["blocos"]:
		materializar(id)
	var resultados := {}
	for id in e["blocos"]:
		var d: Dictionary = e["blocos"][id]
		var r: Dictionary
		if e["tipo"] == "inset":
			r = tela.executar("malha_inset", {"id": id, "faces": d["faces"], "espessura": xf["param"], "individual": xf["individual"], "colar_espelho": xf.get("colar_espelho", false)})
		elif e["tipo"] == "chanfro":
			r = tela.executar("malha_chanfro", {"id": id, "arestas": d["arestas"], "largura": xf["param"], "segmentos": xf["segmentos"], "limitar": xf.get("limitar", false)})
		elif e["tipo"] == "chanfro_v":
			r = tela.executar("malha_chanfro_vertices", {"id": id, "vertices": d["vertices"], "largura": xf["param"], "segmentos": xf["segmentos"], "limitar": xf.get("limitar", false)})
		elif e["tipo"] == "arco":
			r = tela.executar("malha_arco", {"id": id, "caminho": d["caminho"], "sagita": xf["param"], "segmentos": xf["segmentos"] if xf["segmentos"] > 1 else 0})
		elif e["tipo"] == "deslizar":
			r = tela.executar("malha_deslizar", _params_deslizar(id, d, float(xf["param"]), bool(xf.get("even", false)), bool(xf.get("flip", false)), bool(xf.get("clamp", true))))
		else:
			var p := {"id": id, "faces": d["faces"], "arestas": d["arestas"]}
			p.merge(xf)
			r = tela.executar("malha_extrudar", p)
		resultados[id] = r
	tela.cmd.grupo_desfazer(false)
	limpar()
	var algum_ok := false
	for id in resultados:
		var r: Dictionary = resultados[id]
		if not r.get("ok", false):
			continue
		algum_ok = true
		_ativar(id)
		if e["tipo"] == "arco":
			sel_v = r["caminho"].duplicate()
		elif e["tipo"] == "deslizar":
			# Mesma seleção de antes: a topologia não mudou, os índices valem.
			var ant: Array = e["blocos"][id]["antes"]
			sel_v = ant[0].duplicate()
			sel_a = ant[1].duplicate()
			sel_f = ant[2].duplicate()
		elif not e["tipo"] in ["chanfro", "chanfro_v"]:
			sel_f = r["faces"].duplicate()
			sel_a = r["arestas"].duplicate() if r.has("arestas") else []
	if algum_ok: tela.sons.tocar(str(e["tipo"]).trim_suffix("_v") if e["tipo"] in ["inset", "chanfro", "chanfro_v"] else ("encaixar" if e["tipo"] == "deslizar" else "extrudar"))
	if algum_ok and e["tipo"] == "deslizar":
		param_desl = {"t": float(xf["param"]), "even": bool(xf.get("even", false)), "flip": bool(xf.get("flip", false)), "clamp": bool(xf.get("clamp", true))}
		_deslizar_painel(e["blocos"])
	tela._desenhar_edicao()


## Grava a ponte da prévia (curvatura `param`, cortes `segmentos - 1`, forma) e deixa o painel de ajustar aberto.
func _confirmar_ponte(e: Dictionary, xf: Dictionary) -> void:
	var id: String = e["id"]
	var d: Dictionary = e["blocos"][id]
	param_ponte["perfil"] = float(xf["param"])
	param_ponte["cortes"] = maxi(int(xf["segmentos"]) - 1, 0)
	param_ponte["forma"] = str(xf.get("forma", param_ponte["forma"]))
	var unir: Array = e.get("unir", [])
	var base := {"faces": d["faces"], "arestas": d["arestas"]}
	var r := _ponte_executar(id, base, unir, param_ponte)
	erro_ponte = ""
	limpar()
	if r.get("ok", false):
		_ativar(id)
		sel_f = r["faces"].duplicate()
		tela.sons.tocar("ponte")
		tela._desenhar_edicao()
		_ponte_painel(id, base, true, r, unir)
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para fazer a ponte")))
		tela._desenhar_edicao()


## I: inset interativo. O mouse (para o centro das faces) dá a espessura, I alterna "individual",
## um número dá a espessura exata em metros, Enter ou clique confirma, Esc ou direito cancela.
## Vale para as faces escolhidas de todos os blocos em edição.
func iniciar_inset() -> void:
	var volta := bloco()
	if volta == "" or tela.transformar.ativo:
		return
	var alvos := _coletar(Callable(self, "_dados_inset"))
	if alvos.is_empty():
		tela._aviso_curto("Inset: escolha uma face (modo 3)")
		return
	for id in alvos:
		_ativar(id)
		sel_v = []
		sel_a = []
		sel_f = alvos[id]["faces"].duplicate()
	_ativar(volta)
	_extrusao = {"tipo": "inset", "id": alvos.keys()[0], "blocos": alvos}
	fim_previa()
	if not tela.transformar.iniciar_malha("inset", _vertices_alvo(alvos)):
		descartar_extrusao()
		return
	tela.transformar.pelo_arrasto = false
	tela._atualizar_rodape()


## Mostra o resultado da operação interativa com os parâmetros de agora (só o desenho), em cada bloco.
func previa_operacao(param: float, individual: bool, segmentos: int = 1) -> void:
	if _extrusao.is_empty() or not _extrusao["tipo"] in ["inset", "chanfro", "chanfro_v", "arco", "ponte", "deslizar"]:
		return
	var tipo: String = _extrusao["tipo"]
	for id in _extrusao["blocos"]:
		var d: Dictionary = _extrusao["blocos"][id]
		var tam := CMFormas.dims_locais(tela.cmd.mapa.achar(id))
		var r: Dictionary
		if tipo == "inset":
			var planos := CMEspelho.planos_locais(tela.cmd.mapa.achar(id)) if tela.transformar.colar_espelho else []
			r = CMMalha.inset_regiao(d["base"], d["faces"], param, 0.0, individual, tam, planos)
		elif tipo == "arco":
			r = CMMalha.arco(d["base"], d["caminho"], param, segmentos if segmentos > 1 else 0, tam)
		elif tipo == "ponte":
			r = CMMalha.ponte_loops(d["base"], d["faces"], d["arestas"], _opc_ponte(tam, param, segmentos, tela.transformar.forma_ponte))
			erro_ponte = str(r.get("erro", ""))
		elif tipo == "chanfro_v":
			r = CMMalha.chanfro_vertices(d["base"], d["vertices"], param, segmentos, tam, tela.transformar.limitar)
		elif tipo == "deslizar":
			r = CMDeslizar.calcular(d["base"], tam, d["vertices"], d["arestas"], d["faces"], _opc_deslizar(param))
		else:
			r = CMMalha.chanfro_geral(d["base"], d["arestas"], param, segmentos, tam, tela.transformar.limitar)
		if r.has("erro") or (param <= 0.0001 and tipo in ["inset", "chanfro", "chanfro_v"]) or (tipo == "deslizar" and absf(param) < 0.0001) or (tipo == "arco" and absf(param) < 0.0001 and segmentos <= 1):
			_virtual[id] = d["base"]
		else:
			_virtual[id] = {"v": r["v"], "f": r["f"]}
		_mostrar(id, _virtual[id])


## Malha da prévia: com materiais por face, uma superfície por material como no gerador.
func _malha_previa(id: String, malha: Dictionary, tam: Vector3) -> ArrayMesh:
	var b: Dictionary = tela.cmd.mapa.achar(id)
	if not CMGerador.tem_mat_faces(b):
		return CMMalha.malha_3d(malha, tam, b["suave"] if typeof(b.get("suave")) == TYPE_DICTIONARY else {})
	return CMGerador.malha_do_bloco(b, tela._kit(), tela.cmd.mapa.grade_passo(), tam, malha)


func _mostrar(id: String, malha: Dictionary) -> void:
	if not tela.vista.nos.has(id) or not is_instance_valid(tela.vista.nos[id]):
		return
	if not _previas.has(id) or not is_instance_valid(_previas[id][0]):
		var mi := tela.vista.nos[id].get_node_or_null("Malha") as MeshInstance3D
		if mi == null:
			return
		_previas[id] = [mi, mi.mesh]
	var b: Dictionary = tela.cmd.mapa.achar(id)
	_previas[id][0].mesh = _malha_previa(id, CMEspelho.previa(b, malha), CMFormas.dims_locais(b))


## Shift+O: arco de arestas (Edge Arc). Escolha arestas que formem um caminho aberto; o mouse estufa
## o arco, a roda muda os segmentos (cria vértices), número exato em metros, Enter confirma.
func iniciar_arco() -> void:
	var id := bloco()
	if id == "" or interativo() or tela.transformar.ativo:
		return
	var arestas := _arestas_escolhidas(id)
	var c := CMMalha.ciclos(arestas)
	if arestas.is_empty() or c["caminhos"].size() != 1 or not c["fechados"].is_empty():
		tela._aviso_curto("Arco: escolha arestas que formem um caminho aberto (modo 2)")
		return
	var caminho: Array = c["caminhos"][0]
	var antes := [sel_v.duplicate(), sel_a.duplicate(), sel_f.duplicate()]
	_extrusao = {"tipo": "arco", "id": id, "blocos": {id: {"base": _malha(id).duplicate(true), "faces": [], "arestas": arestas, "caminho": caminho, "antes": antes}}}
	fim_previa()
	if not tela.transformar.iniciar_malha("arco", {id: caminho}):
		descartar_extrusao()
		return
	tela.transformar.pelo_arrasto = false
	tela._atualizar_rodape()


## G G: Edge Slide / Vertex Slide (a seleção desliza pelas arestas vizinhas, sem sair da superfície). O mouse dá o
## t (-1 a 1), E liga o even, F inverte os lados, Alt liga/desliga o clamp, número exato, Enter confirma. Quem chama
## (o segundo G do modo mover) já cancelou o mover. Devolve false (e avisa) se não há por onde deslizar.
func deslizar() -> bool:
	if bloco() == "" or tela.transformar.ativo:
		return false
	var alvos := _coletar(Callable(self, "_dados_deslizar"))
	if alvos.is_empty():
		tela._aviso_curto("Deslizar: escolha vértices, arestas ou faces (modos 1, 2 ou 3)")
		return false
	var erro := _erro_coletado(alvos)
	if erro != "":
		tela._aviso_curto(erro)
		return false
	_extrusao = {"tipo": "deslizar", "id": alvos.keys()[0], "blocos": alvos}
	var dirs := {}
	for flip in [false, true]:
		var soma := Vector3.ZERO
		for id in alvos:
			var b: Dictionary = tela.cmd.mapa.achar(id)
			var r := CMDeslizar.calcular(alvos[id]["base"], CMFormas.dims_locais(b), alvos[id]["vertices"], alvos[id]["arestas"], alvos[id]["faces"], {"t": 1.0, "flip": flip})
			if not r.has("erro"):
				soma += Basis(Vector3.UP, CMFormas.giro_no(b)) * (r["dir"] as Vector3)
		dirs[flip] = soma
	_extrusao["dirs"] = dirs
	fim_previa()
	if not tela.transformar.iniciar_malha("deslizar", _vertices_alvo(alvos)):
		descartar_extrusao()
		return false
	tela.transformar.pelo_arrasto = false
	tela._atualizar_rodape()
	return true


## A direção, no mundo, em que t = 1 leva a seleção (para o mouse medir o t na tela).
func direcao_deslize(flip: bool) -> Vector3:
	var d: Dictionary = _extrusao.get("dirs", {})
	var v: Vector3 = d.get(flip, Vector3.ZERO)
	return v if v.length() > 0.0001 else Vector3.RIGHT


func _dados_deslizar(id: String) -> Dictionary:
	var vs := vertices_efetivos()
	if vs.is_empty():
		return {}
	var arestas := _arestas_escolhidas(id)
	var faces: Array = sel_f.duplicate() if arestas.is_empty() else []
	var teste := CMDeslizar.calcular(_malha(id), CMFormas.dims_locais(tela.cmd.mapa.achar(id)), vs, arestas, faces, {"t": 1.0})
	if teste.has("erro"):
		return {"erro": teste["erro"]}
	return {"faces": faces, "arestas": arestas, "vertices": vs}


func _opc_deslizar(param: float) -> Dictionary:
	return {"t": param, "flip": tela.transformar.desl_flip, "even": tela.transformar.desl_even, "clamp": tela.transformar.desl_clamp}


func _params_deslizar(id: String, d: Dictionary, t: float, even: bool, flip: bool, segurar: bool) -> Dictionary:
	return {"id": id, "vertices": d["vertices"], "arestas": d["arestas"], "faces": d["faces"], "t": t, "even": even, "flip": flip, "clamp": segurar}


## Valores do painel de ajustar o último deslize.
var param_desl := {"t": 0.0, "even": false, "flip": false, "clamp": true}
var _desl_op := {}


func _deslizar_painel(blocos: Dictionary) -> void:
	_desl_op = {"blocos": blocos, "n": tela.cmd.tamanho_historico(), "sel": [sel_v.duplicate(), sel_a.duplicate(), sel_f.duplicate()], "aplicada": true}
	var painel: CMPainelOp = tela.painel_op
	painel.montar("Edge/Vertex Slide", [
		{"nome": "t", "rotulo": "Fator", "tipo": "numero", "min": -CMDeslizar.T_MAX, "max": CMDeslizar.T_MAX, "passo": 0.05, "dica": "-1 a 1: de um vizinho ao outro (acima de 1 só sem clamp)"},
		{"nome": "even", "rotulo": "Even", "tipo": "marca", "dica": "Todos os vértices andam a mesma distância (a menor aresta lateral), mantendo o laço paralelo"},
		{"nome": "flip", "rotulo": "Inverter lado", "tipo": "marca", "dica": "Troca o lado positivo e o negativo"},
		{"nome": "clamp", "rotulo": "Clamp", "tipo": "marca", "dica": "Segura o deslize entre os vizinhos; desligado passa do vizinho pela mesma reta"},
	], param_desl)
	if not painel.mudou.is_connected(_deslizar_ajustar):
		painel.mudou.connect(_deslizar_ajustar)
	painel.valido = _deslizar_valido


func _deslizar_valido() -> bool:
	if _desl_op.is_empty() or not tela.modo_edicao:
		return false
	if _desl_op["aplicada"] and (tela.cmd.tamanho_historico() != _desl_op["n"] or [sel_v, sel_a, sel_f] != _desl_op["sel"]):
		return false
	return true


func _deslizar_ajustar(vals: Dictionary) -> void:
	if not _deslizar_valido():
		tela.painel_op.fechar()
		return
	param_desl.merge(vals, true)
	if _desl_op["aplicada"]:
		tela.executar("desfazer")
	var blocos: Dictionary = _desl_op["blocos"]
	tela.cmd.grupo_desfazer(true)
	var ok_algum := false
	for id in blocos:
		materializar(id)   # o Ctrl+Z do passo anterior desfez também a conversão para malha editável
	for id in blocos:
		var r: Dictionary = tela.executar("malha_deslizar", _params_deslizar(id, blocos[id], float(param_desl["t"]), bool(param_desl["even"]), bool(param_desl["flip"]), bool(param_desl["clamp"])))
		ok_algum = ok_algum or r.get("ok", false)
	tela.cmd.grupo_desfazer(false)
	_desl_op["aplicada"] = ok_algum
	_desl_op["n"] = tela.cmd.tamanho_historico()
	if not ok_algum:
		tela._aviso_curto("Não deu para deslizar com essas opções")
	tela._desenhar_edicao()


## Ctrl+B: chanfro interativo. Afastar o mouse dá a largura (sem teto), a roda dá os segmentos, C liga o Clamp
## Overlap, número exato em metros, Enter confirma, Esc cancela. Vale para as arestas escolhidas (ou as das
## faces escolhidas) de todos os blocos em edição.
func chanfro() -> void:
	_iniciar_chanfro("chanfro", Callable(self, "_dados_chanfro"), "Chanfro: escolha uma ou mais arestas (modo 2)")


## Ctrl+Shift+B: bevel de vértice (Vertex Bevel do Blender). Largura pelo mouse, segmentos pela roda, C liga o
## Clamp Overlap, número exato em metros, Enter confirma. Vale para os vértices escolhidos (ou os das
## arestas/faces) de todos os blocos em edição.
func chanfro_vertices() -> void:
	_iniciar_chanfro("chanfro_v", Callable(self, "_dados_bevel_vertice"), "Chanfro de vértice: escolha vértices (modo 1)")


func _iniciar_chanfro(tipo: String, dados: Callable, aviso: String) -> void:
	if bloco() == "" or tela.transformar.ativo:
		return
	var alvos := _coletar(dados)
	if alvos.is_empty():
		tela._aviso_curto(aviso)
		return
	_extrusao = {"tipo": tipo, "id": alvos.keys()[0], "blocos": alvos}
	fim_previa()
	if not tela.transformar.iniciar_malha("chanfro", _vertices_alvo(alvos)):
		descartar_extrusao()
		return
	tela.transformar.pelo_arrasto = false
	tela._atualizar_rodape()


## Teclas do modo malha. Devolve true se usou a tecla.
func tecla(e: InputEventKey) -> bool:
	if not ativo():
		return false
	var k := e.keycode
	var ctrl := e.ctrl_pressed or e.meta_pressed
	if interativo():
		return tecla_interativa(e)
	if movendo:
		return false
	if ctrl and k == KEY_R:
		cortar()
		return true
	if ctrl and k == KEY_B and e.shift_pressed:
		chanfro_vertices()
		return true
	if ctrl and k == KEY_B:
		chanfro()
		return true
	if ctrl and not e.alt_pressed and k == KEY_M and not e.shift_pressed:
		iniciar_espelho()
		return true
	if k == KEY_T and e.shift_pressed and not ctrl and not e.alt_pressed:
		# Shift+T (Hammer): põe o material ativo (o último escolhido no seletor) nas faces escolhidas.
		var idm := bloco()
		if idm == "" or sel_f.is_empty():
			tela._aviso_curto("Escolha faces (modo 3) para aplicar o material")
		elif tela.material_ativo == "":
			tela._aviso_curto("Escolha um material no painel antes (ele vira o material ativo)")
		else:
			tela._aplicar_material([idm], tela.material_ativo, sel_f.duplicate())
		return true
	if k == KEY_N and not e.alt_pressed and (e.shift_pressed or ctrl):
		inverter_normais(ctrl and e.shift_pressed)
		return true
	if not ctrl and not e.alt_pressed and k == KEY_INSERT:   # Edit Pivot do Hammer; o P fica livre (Separar do Blender)
		if e.shift_pressed:
			limpar_pivo()
			tela._desenhar_edicao()
			tela._aviso_curto("Pivô de volta ao centro da seleção")
		else:
			iniciar_pivo()
		return true
	if not ctrl and not e.alt_pressed and k == KEY_O and e.shift_pressed:
		iniciar_arco()
		return true
	if not ctrl and not e.alt_pressed and k == KEY_K and not e.shift_pressed:
		iniciar_faca("dividir")
		return true
	if not ctrl and not e.alt_pressed and k == KEY_X and e.shift_pressed:
		iniciar_faca("positivo")
		return true
	if not ctrl and not e.alt_pressed and k == KEY_Q and e.shift_pressed:
		iniciar_quad_slice()   # vence o menu de construção do modo Godot (Shift+Q) dentro da edição de malha
		return true
	if not ctrl and k == KEY_I:
		iniciar_inset()
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_E:
		extrudar()
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_DELETE:
		apagar()   # Delete apaga direto pelo modo de seleção; o X abre o menu (Apagar / Dissolver)
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_X:
		tela._menu_apagar()
		return true
	if ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_DELETE:
		dissolver()
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_F:
		preencher()
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_B:
		ponte()
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_M:
		tela._menu_fundir()
		return true
	if ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_J:
		juntar_proximos()
		return true
	if not ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_J:
		conectar_caminho()
		return true
	if ctrl and not e.shift_pressed and not e.alt_pressed and k == KEY_X:
		combinar()
		return true
	return false


# --- desenho ----------------------------------------------------------------------

func _redesenhar() -> void:
	tela._desenhar_edicao()


## Desenha as arestas, os vértices e as faces escolhidas por cima da vista (sem teste de
## profundidade, para ver o outro lado). `pai` é o nó de edição da vista.
var _arestas_cache_malha: Dictionary
var _arestas_cache: Array = []


## `CMMalha.arestas` guardado enquanto a malha for a mesma (movendo vértices a malha não muda).
var _arestas_planas_cache_f: Array = []
var _arestas_planas_cache_n := -1
var _arestas_planas_cache := PackedInt32Array()


## `CMMalha.arestas_planas` guardado enquanto a lista de faces for a mesma (mexer só nas posições não muda as arestas).
func _arestas_planas_de(m: Dictionary) -> PackedInt32Array:
	var faces: Array = m["f"]
	var n: int = faces.size() * 100003 + m["v"].size()
	if not is_same(faces, _arestas_planas_cache_f) or n != _arestas_planas_cache_n:
		_arestas_planas_cache = CMMalha.arestas_planas(m)
		_arestas_planas_cache_f = faces
		_arestas_planas_cache_n = n
	return _arestas_planas_cache


func _arestas_de(m: Dictionary) -> Array:
	if not is_same(m, _arestas_cache_malha):
		_arestas_cache = CMMalha.arestas(m)
		_arestas_cache_malha = m
	return _arestas_cache


func desenhar(pai: Node3D) -> void:
	var inicial := bloco()
	if inicial == "":
		return
	for id in blocos():
		_ativar(id)
		_desenhar_bloco(pai, id, id == inicial)
	_ativar(inicial)


## O desenho de um bloco (o ativo agora); só o `principal` leva o pivô, a faca e as prévias de corte.
func _desenhar_bloco(pai: Node3D, id: String, principal: bool) -> void:
	_limpar_invalidos(id)
	var pts := pontos_mundo(id)
	var m := _malha(id)
	var vs := vertices_efetivos()
	var vs_set := {}   # `Array.has` por ponto era quadrático numa malha grande
	for v in vs:
		vs_set[v] = true
	var sel_f_set := {}
	for f in sel_f:
		sel_f_set[f] = true
	var sel_v_set := {}
	for v in sel_v:
		sel_v_set[v] = true
	if movendo:
		var xf_m: Transform3D = tela.transformar.xf()
		for v in vs:
			pts[v] = xf_m * pts[v]
	var vista: CMVista = tela.vista
	var arestas_sel := {}
	for a in sel_a:
		arestas_sel[(mini(a[0], a[1]) << 24) | maxi(a[0], a[1])] = true
	var ar := _arestas_planas_de(m)
	var n_ar := ar.size() / 2
	var la := PackedVector3Array()
	var lb := PackedVector3Array()
	var lc := PackedColorArray()
	var lw := PackedFloat32Array()
	la.resize(n_ar)
	lb.resize(n_ar)
	lc.resize(n_ar)
	lw.resize(n_ar)
	lc.fill(COR_ARESTA)
	lw.fill(CMOverlay.LARGURA)
	var por_face: bool = tela.modo_sel != "vertice"
	var sem_sel: bool = arestas_sel.is_empty() and (sel_v_set.is_empty() or not por_face)
	for i in n_ar:
		var a: int = ar[i * 2]
		var b: int = ar[i * 2 + 1]
		la[i] = pts[a]
		lb[i] = pts[b]
		if not sem_sel and (arestas_sel.has((a << 24) | b) or (por_face and sel_v_set.has(a) and sel_v_set.has(b))):
			lc[i] = COR_SEL
			lw[i] = CMOverlay.LARGURA_SEL
	# Faces escolhidas: laranja translúcido sobre a face, com profundidade (como no Blender).
	if not sel_f.is_empty():
		var tp := PackedVector3Array()
		for fi in sel_f:
			var f := CMMalha.leque(pts, m["f"][fi])
			for k in range(1, f.size() - 1):
				tp.append(pts[f[0]])
				tp.append(pts[f[k]])
				tp.append(pts[f[k + 1]])
		var tc := PackedColorArray()
		tc.resize(tp.size())
		tc.fill(COR_FACE)
		CMOverlay.adicionar(pai, CMOverlay.malha_faces(tp, tc), "face", false, 0.35, 4)
	# Arestas: faixas de largura fixa na tela, finas e escuras; escolhidas em laranja e mais grossas.
	# Com profundidade: o que está atrás do bloco fica só um fantasma fraco (CMOverlay).
	CMOverlay.adicionar(pai, CMOverlay.malha_faixas(la, lb, lc, lw), "linha", false, CMOverlay.FANTASMA, 5)
	# Vértices só no modo vértice e pontos de face só no modo face (como no Blender); o último
	# escolhido é o ativo, em branco.
	if tela.modo_sel == "vertice":
		var n_pts := pts.size()
		var cores_p := PackedColorArray()
		var raios_p := PackedVector2Array()
		cores_p.resize(n_pts)
		raios_p.resize(n_pts)
		cores_p.fill(COR_PONTO)
		raios_p.fill(Vector2(CMOverlay.RAIO_VERTICE, 0.0))
		for i in vs:
			cores_p[i] = COR_SEL
			raios_p[i] = Vector2(CMOverlay.RAIO_VERTICE_SEL, CMOverlay.HALO)
		if not sel_v.is_empty() and int(sel_v[-1]) < n_pts:
			cores_p[int(sel_v[-1])] = CMOverlay.ATIVO
		vista._pontos_edicao_lote(pts, cores_p, raios_p)
	elif tela.modo_sel == "face":
		var cs := PackedVector3Array()
		var cc := PackedColorArray()
		var cr := PackedVector2Array()
		var faces_m: Array = m["f"]
		cs.resize(faces_m.size())
		cc.resize(faces_m.size())
		cr.resize(faces_m.size())
		cr.fill(Vector2(CMOverlay.RAIO_FACE, 0.0))
		for fi in faces_m.size():
			var fq: Array = faces_m[fi]
			var c := Vector3.ZERO
			for q in fq:
				c += pts[q]
			cs[fi] = c / fq.size()
			if sel_f_set.has(fi):
				cc[fi] = COR_SEL
				cr[fi] = Vector2(CMOverlay.RAIO_FACE, CMOverlay.HALO)
			else:
				cc[fi] = COR_PONTO
		if not sel_f.is_empty() and int(sel_f[-1]) < faces_m.size():
			cc[int(sel_f[-1])] = CMOverlay.ATIVO
		vista._pontos_edicao_lote(cs, cc, cr)
	vista._escalar_pontos_edicao()
	if not principal:
		return
	if pivo_custom != null or editando_pivo:
		vista._ponto_edicao(_pivo_cursor if editando_pivo else pivo_custom, Color("4da6ff"), 6.0)
		vista._escalar_pontos_edicao()
	if faca_ativa() and _faca.get("caminho", false):
		# Faca do Blender: as linhas já marcadas, o trecho que segue o mouse e os pontos.
		var ka := PackedVector3Array()
		var kb := PackedVector3Array()
		var todos: Array = (_faca["cortes"] as Array).duplicate()
		todos.append(_faca["atual"])
		for corte in todos:
			for i in range((corte as Array).size() - 1):
				ka.append(corte[i]["p"])
				kb.append(corte[i + 1]["p"])
			for pt in corte:
				vista._ponto_edicao(pt["p"], COR_CORTE, 4.5)
		var atual_k: Array = _faca["atual"]
		if not atual_k.is_empty() and not (_faca["movel"] as Dictionary).is_empty():
			ka.append(atual_k[atual_k.size() - 1]["p"])
			kb.append(_faca["movel"]["p"])
		if not (_faca["movel"] as Dictionary).is_empty():
			vista._ponto_edicao(_faca["movel"]["p"], COR_CORTE, 3.5)
		if not ka.is_empty():
			vista._retas_lote(pai, ka, kb, COR_CORTE)
		vista._escalar_pontos_edicao()
	elif faca_ativa():
		# Linha amarela da faca e os pontos grudados.
		var fa: Vector3 = _faca["a"]
		var fb: Vector3 = _faca["b"]
		if _faca["fase"] == "B" and fa.distance_to(fb) > 0.001:
			vista._retas_lote(pai, PackedVector3Array([fa]), PackedVector3Array([fb]), COR_CORTE)
		vista._ponto_edicao(fa, COR_CORTE, 4.5)
		if _faca["fase"] == "B":
			vista._ponto_edicao(fb, COR_CORTE, 4.5)
		vista._escalar_pontos_edicao()
	# Prévia leve do corte em anel e da faca: só as linhas do corte e os pontos nas pontas.
	var linhas_c: PackedVector3Array = _corte.get("linhas", _faca.get("linhas", PackedVector3Array()))
	if not linhas_c.is_empty():
		var na := PackedVector3Array()
		var nb := PackedVector3Array()
		for i in range(0, linhas_c.size() - 1, 2):
			na.append(linhas_c[i])
			nb.append(linhas_c[i + 1])
			vista._ponto_edicao(linhas_c[i], COR_CORTE, 4.5)
			vista._ponto_edicao(linhas_c[i + 1], COR_CORTE, 4.5)
		vista._retas_lote(pai, na, nb, COR_CORTE)
		vista._escalar_pontos_edicao()


## Centro das partes escolhidas (para o gizmo).
func centro() -> Vector3:
	var alvos := _alvos_movimento()
	var c := Vector3.ZERO
	var n := 0
	for id in alvos:
		var pts := pontos_mundo(id)
		for v in alvos[id]:
			c += pts[v]
			n += 1
	return c / n if n > 0 else Vector3.ZERO
