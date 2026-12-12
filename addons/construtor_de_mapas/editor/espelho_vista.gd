@tool
class_name CMEspelhoVista
extends Node
## O que mostra que o bloco está espelhado: plano translúcido com borda na cor do eixo e ícone, o pivô (ou a
## origem do mundo) por onde ele passa, o lado refletido com um tom leve e a faixa "Espelho" no alto da vista,
## com os chips X Y Z, a referência, Aplicar e Remover.
##
## Com o plano no pivô, o desenho fica preso ao nó do bloco (anda junto ao mover); na origem do mundo, fica solto.

const MARGEM := 0.35

var tela: CMTela
var barra: PanelContainer
var _nos: Array = []          # o que foi criado na cena 3D
var _lados: Array = []        # os tons do lado refletido (somem enquanto um gesto mostra a prévia)
var _assinatura := ""
var _esperando := ""          # bloco esperando o eixo (Ctrl+M)


func _init() -> void:
	name = "Espelho"


func preparar(p_tela: CMTela) -> void:
	tela = p_tela
	barra = PanelContainer.new()
	barra.name = "BarraEspelho"
	barra.add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.94), CMTema.BORDA, 8, Vector4(4, 3, 4, 3)))
	barra.visible = false
	tela.add_child(barra)


## O bloco de que a faixa fala: o que está em edição, ou o único selecionado.
func bloco() -> String:
	if tela.simulando:
		return ""
	if tela.modo_edicao:
		return tela.edicao_malha.bloco()
	var s: Array = tela.vista.selecao
	if s.size() == 1 and tela.cmd.mapa.tipo_de(str(s[0])) == "blocos":
		return str(s[0])
	return ""


func pedindo_eixo() -> bool:
	return _esperando != "" and _esperando == bloco()


## Ctrl+M: a faixa aparece e a próxima tecla X, Y ou Z liga ou desliga o espelho naquele eixo.
func pedir_eixo() -> bool:
	var id := bloco()
	if id == "":
		return false
	_esperando = id
	tela._atualizar_rodape()
	return true


func soltar_eixo() -> void:
	if _esperando != "":
		_esperando = ""
		tela._atualizar_rodape()


func alternar(eixo: String) -> void:
	comando({"alternar": eixo})


func comando(p: Dictionary) -> void:
	var id := bloco()
	if id == "":
		return
	_esperando = ""
	if tela.modo_edicao:
		tela.edicao_malha.materializar(id)
	p["id"] = id
	var antes := CMEspelho.eixos(tela.cmd.mapa.achar(id)).duplicate()
	var r: Dictionary = tela.executar("bloco_espelho", p)
	if r.get("ok", false):
		tela.sons.tocar("espelhar")
		var depois := CMEspelho.eixos(tela.cmd.mapa.achar(id))
		# A base mudou de índices: a seleção de vértices de antes já não vale.
		if tela.modo_edicao and antes != depois:
			tela.edicao_malha.limpar()
	else:
		tela._aviso_curto(str(r.get("erro", "Não deu para espelhar")))
	tela._desenhar_edicao()
	tela._atualizar_rodape()


# --- atualização -----------------------------------------------------------------

func _process(_dt: float) -> void:
	if tela == null or tela.vista == null or tela.cmd == null:
		return
	var id := bloco()
	if _esperando != "" and _esperando != id:
		_esperando = ""
	var b: Dictionary = tela.cmd.mapa.achar(id) if id != "" else {}
	var tem := not b.is_empty() and CMEspelho.tem(b)
	var no: Node3D = tela.vista.nos.get(id) if id != "" else null
	var assin := ""
	if tem or pedindo_eixo():
		assin = "%s|%s|%s|%s|%s|%s|%s|%s" % [id, str(b.get("espelho", {}).get("eixos", [])), CMEspelho.referencia(b),
				CMEspelho.assinatura(b), no.get_instance_id() if is_instance_valid(no) else 0,
				(b.get("malha", {}).get("v", []) as Array).hash(), pedindo_eixo(), CMEixos.z_acima]
	if assin != _assinatura:
		_assinatura = assin
		_montar(b if tem else {}, no)
		_montar_barra(b if assin != "" else {})
	var gesto := tela.modo_edicao and (tela.edicao_malha.interativo() or tela.edicao_malha.movendo or tela.transformar.ativo)
	for n in _lados:
		if is_instance_valid(n):
			n.visible = not gesto
	if barra.visible:
		barra.reset_size()
		# Logo abaixo da barra do topo, na linha dos painéis da direita.
		barra.position = Vector2(round((tela.size.x - barra.size.x) * 0.5), CMTema.px(58))


func _limpar() -> void:
	for n in _nos:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	_nos = []
	_lados = []


func _montar(b: Dictionary, no: Node3D) -> void:
	_limpar()
	if b.is_empty() or not b.has("malha"):
		return
	var q := CMEspelho.quadro(b)
	var rot: Basis = q["b"]
	var o: Vector3 = q["o"]
	var pai: Node3D = no if CMEspelho.referencia(b) == "pivo" and is_instance_valid(no) else tela.vista
	# A caixa da peça no referencial do plano, para o tamanho dos planos.
	var mundo := CMEspelho.mundo_de(b, b["malha"]["v"])
	var mn := Vector3.INF
	var mx := -Vector3.INF
	var inv := rot.inverse()
	for p in mundo:
		var l: Vector3 = inv * (p - o)
		mn = mn.min(l)
		mx = mx.max(l)
	mn = mn.min(Vector3.ZERO) - Vector3.ONE * MARGEM
	mx = mx.max(Vector3.ZERO) + Vector3.ONE * MARGEM
	for e in CMEspelho.eixos(b):
		_plano(pai, rot, o, mn, mx, str(e))
	_pivo(pai, rot, o, mn, mx)
	_lado_refletido(pai, b, mundo)


func _no(pai: Node3D, n: Node3D) -> void:
	n.set_meta("espelho_vista", true)
	pai.add_child(n)
	n.global_transform = Transform3D.IDENTITY   # os pontos já vêm no mundo; daqui em diante segue o pai
	_nos.append(n)


func _material(cor: Color, por_cima: bool, prioridade: int = 0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = cor
	m.no_depth_test = por_cima
	m.render_priority = prioridade
	return m


func _malha_de(pontos: PackedVector3Array, tipo: int, cor: Color, por_cima: bool = false, prioridade: int = 0) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pontos
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(tipo, arr)
	am.surface_set_material(0, _material(cor, por_cima, prioridade))
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Barra fina entre `a` e `b` (linhas de 1 px somem contra o cenário).
func _barra3d(tris: PackedVector3Array, a: Vector3, b: Vector3, r: float) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var v := d.cross(u).normalized() * r
	var la := [a + u, a + v, a - u, a - v]
	var lb := [b + u, b + v, b - u, b - v]
	for i in 4:
		var j := (i + 1) % 4
		tris.append_array([la[i], lb[i], lb[j], la[i], lb[j], la[j]])


func _plano(pai: Node3D, rot: Basis, o: Vector3, mn: Vector3, mx: Vector3, eixo: String) -> void:
	var k: int = CMEspelho.INDICE[eixo]
	var i := (k + 1) % 3
	var j := (k + 2) % 3
	var cantos: Array = []
	for c in [[mn[i], mn[j]], [mx[i], mn[j]], [mx[i], mx[j]], [mn[i], mx[j]]]:
		var p := Vector3.ZERO
		p[i] = c[0]
		p[j] = c[1]
		cantos.append(o + rot * p)
	var cor := CMEixos.cor(eixo)
	_no(pai, _malha_de(PackedVector3Array([cantos[0], cantos[1], cantos[2], cantos[0], cantos[2], cantos[3]]), Mesh.PRIMITIVE_TRIANGLES, Color(cor, 0.13), false, 2))
	var borda := PackedVector3Array()
	for n in 4:
		_barra3d(borda, cantos[n], cantos[(n + 1) % 4], 0.012)
	_no(pai, _malha_de(borda, Mesh.PRIMITIVE_TRIANGLES, Color(cor, 0.8), false, 3))
	# Ícone no canto de cima do plano (sem texto: a faixa já diz o eixo).
	var alto: Vector3 = cantos[0]
	for c in cantos:
		if c.y > alto.y + 0.001:
			alto = c
	var icone := Sprite3D.new()
	icone.texture = CMIcone.textura("espelho", 40, cor)
	icone.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icone.fixed_size = true
	icone.pixel_size = 0.0009
	icone.no_depth_test = true
	icone.render_priority = 6
	pai.add_child(icone)
	icone.set_meta("espelho_vista", true)
	icone.global_position = alto + Vector3.UP * 0.1 * (k + 1)
	_nos.append(icone)


## O ponto por onde os planos passam: três hastes nas cores dos eixos e um nó no meio.
func _pivo(pai: Node3D, rot: Basis, o: Vector3, mn: Vector3, mx: Vector3) -> void:
	var t := clampf((mx - mn).length() * 0.09, 0.25, 0.9)
	for e in CMEspelho.EIXOS:
		var k: int = CMEspelho.INDICE[e]
		var d: Vector3 = rot[k] * t
		var tris := PackedVector3Array()
		_barra3d(tris, o - d * 0.35, o + d, 0.016)
		_no(pai, _malha_de(tris, Mesh.PRIMITIVE_TRIANGLES, CMEixos.cor(e), true, 8))
	var miolo := PackedVector3Array()
	var r := t * 0.13
	var p := [o + Vector3(r, 0, 0), o + Vector3(0, r, 0), o + Vector3(0, 0, r), o - Vector3(r, 0, 0), o - Vector3(0, r, 0), o - Vector3(0, 0, r)]
	for f in [[0, 1, 2], [2, 1, 3], [3, 1, 5], [5, 1, 0], [2, 4, 0], [3, 4, 2], [5, 4, 3], [0, 4, 5]]:
		miolo.append_array([p[f[0]], p[f[1]], p[f[2]]])
	_no(pai, _malha_de(miolo, Mesh.PRIMITIVE_TRIANGLES, Color(1, 1, 1), true, 9))


## Um tom leve, na cor do eixo, nas faces que são reflexo.
func _lado_refletido(pai: Node3D, b: Dictionary, mundo: Array) -> void:
	var esp: Dictionary = b["espelho"]
	var q := CMEspelho.quadro(b)
	var inv: Basis = (q["b"] as Basis).inverse()
	var lado: Dictionary = esp.get("lado", {})
	var por_eixo := {}
	for f in b["malha"]["f"]:
		var c := Vector3.ZERO
		for v in f:
			c += mundo[v]
		c = inv * (c / f.size() - q["o"])
		for e in esp["eixos"]:
			if c[CMEspelho.INDICE[e]] * float(lado.get(e, 1)) < -0.001:
				if not por_eixo.has(e):
					por_eixo[e] = PackedVector3Array()
				var pts: PackedVector3Array = por_eixo[e]
				var normal := CMMalha._normal(PackedVector3Array(mundo), f).normalized() * 0.006
				var g := CMMalha.leque(mundo, f)
				for n in range(1, g.size() - 1):
					pts.append_array([mundo[g[0]] + normal, mundo[g[n]] + normal, mundo[g[n + 1]] + normal])
				por_eixo[e] = pts
				break
	for e in por_eixo:
		var mi := _malha_de(por_eixo[e], Mesh.PRIMITIVE_TRIANGLES, Color(CMEixos.cor(e), 0.2), false, 1)
		_no(pai, mi)
		_lados.append(mi)


# --- a faixa e a seção do painel ----------------------------------------------

func _montar_barra(b: Dictionary) -> void:
	for c in barra.get_children():
		barra.remove_child(c)
		c.queue_free()
	barra.visible = not b.is_empty()
	if b.is_empty():
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(2))
	barra.add_child(h)
	var ic := TextureRect.new()
	ic.texture = CMIcone.textura("espelho", 20)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.custom_minimum_size = CMTema.px(Vector2(30, 30))
	h.add_child(ic)
	var l := Label.new()
	l.text = "Espelho "
	h.add_child(l)
	h.add_child(VSeparator.new())
	h.add_child(chips(b, comando))
	if CMEspelho.tem(b):
		h.add_child(VSeparator.new())
		h.add_child(referencias(b, comando))
		h.add_child(VSeparator.new())
		h.add_child(botoes(comando))
	else:
		var dica := Label.new()
		dica.text = "  X, Y ou Z escolhe o eixo  "
		dica.theme_type_variation = "Secundario"
		h.add_child(dica)


## Botão de barra, como os do topo: chato, 30 px, e o marcado mostrado pelo fundo deslizante.
static func _botao(texto: String, dica: String, icone: String = "") -> Button:
	var bt := Button.new()
	bt.text = texto
	bt.tooltip_text = dica
	bt.focus_mode = Control.FOCUS_NONE
	bt.flat = true
	bt.custom_minimum_size = CMTema.px(Vector2(30, 30))
	if icone != "":
		bt.icon = CMIcone.textura(icone, 16)
	# Marcado, quem desenha o fundo é a faixa; a folga dos lados continua.
	var vazio := StyleBoxEmpty.new()
	vazio.content_margin_left = CMTema.px(8)
	vazio.content_margin_right = CMTema.px(8)
	for st in ["pressed", "hover_pressed", "focus"]:
		bt.add_theme_stylebox_override(st, vazio)
	return bt


static func _faixa() -> CMBarraDeslizante:
	var f := CMBarraDeslizante.new()
	f.add_theme_constant_override("separation", CMTema.px(2))
	return f


## Um chip por eixo (a letra na cor dele), com o fundo de marcado quando o espelho está ligado nele.
## `chamar` recebe {alternar: eixo}.
static func chips(b: Dictionary, chamar: Callable) -> Control:
	var h := HBoxContainer.new()
	h.name = "Chips"
	h.add_theme_constant_override("separation", CMTema.px(4))
	var ligados := CMEspelho.eixos(b)
	for e in CMEixos.ordem():
		var bt := _botao(CMEixos.rotulo(e), "Espelhar no eixo %s  Ctrl+M, %s" % [CMEixos.rotulo(e), CMEixos.rotulo(e)])
		bt.name = "Chip_" + e
		bt.toggle_mode = true
		bt.button_pressed = ligados.has(e)
		var cor := CMEixos.cor(e)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			bt.add_theme_color_override(c, cor.lightened(0.25))
		var eixo: String = e
		bt.pressed.connect(func(): chamar.call({"alternar": eixo}))
		# Cada eixo liga por si: um fundo deslizante para cada um.
		var faixa := _faixa()
		faixa.add_child(bt)
		if bt.button_pressed:
			faixa.marcar(bt, false)
		h.add_child(faixa)
	return h


## Por onde o plano passa. `chamar` recebe {ref: "pivo"|"mundo"}.
static func referencias(b: Dictionary, chamar: Callable) -> Control:
	var h := _faixa()
	h.name = "Referencia"
	var grupo := ButtonGroup.new()
	var dicas := {"pivo": "O plano passa pelo pivô do objeto e anda junto com ele", "mundo": "O plano passa pela origem do mundo e fica parado"}
	for r in CMEspelho.REFS:
		var bt := _botao("Pivô" if r == "pivo" else "Mundo", dicas[r])
		bt.name = "Ref_" + r
		bt.toggle_mode = true
		bt.button_group = grupo
		bt.button_pressed = CMEspelho.referencia(b) == r
		var ref: String = r
		bt.pressed.connect(func():
			if CMEspelho.referencia(b) != ref:
				chamar.call({"ref": ref}))
		h.add_child(bt)
		if bt.button_pressed:
			h.marcar(bt, false)
	return h


static func botoes(chamar: Callable) -> Control:
	var h := HBoxContainer.new()
	h.name = "Botoes"
	h.add_theme_constant_override("separation", CMTema.px(2))
	var a := _botao("Aplicar", "O reflexo vira geometria de verdade e o espelho sai", "certo")
	a.name = "Aplicar"
	a.pressed.connect(func(): chamar.call({"aplicar": true}))
	h.add_child(a)
	var r := _botao("Remover", "Desliga o espelho e tira o lado refletido", "lixeira")
	r.name = "Remover"
	r.pressed.connect(func(): chamar.call({"remover": true}))
	h.add_child(r)
	return h
