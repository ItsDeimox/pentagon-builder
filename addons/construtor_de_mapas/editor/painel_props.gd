@tool
class_name CMPainelProps
extends PanelContainer
## Propriedades da seleção, com controles simples (listas, interruptores, números).

## Pede uma operação: tela.executar(metodo, params).
signal pedir(metodo: String, params: Dictionary)
## Ações da interface: "trocar_modelo", "testar".
signal acao(nome: String, dados: Dictionary)

var cmd: CMComandos
var bloqueado := false
var _ids: Array = []
var _corpo: VBoxContainer
var _rolagem: ScrollContainer


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(288, 0))
	_rolagem = ScrollContainer.new()
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_rolagem)
	var margem := MarginContainer.new()
	margem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margem.add_theme_constant_override("margin_right", CMTema.px(8))
	_rolagem.add_child(margem)
	_corpo = VBoxContainer.new()
	_corpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_corpo.add_theme_constant_override("separation", CMTema.px(8))
	margem.add_child(_corpo)


var _assinatura := ""
## Portão selecionado no traço ({traco, indice}): o painel mostra ele, não o muro todo.
var em_edicao := false   # modo edição (Tab) ligado: mostra as ferramentas de malha mesmo sem malha ainda
var malha_param := {}   # valores de corte, inset, extrusão e chanfro (vêm da tela)
var parte_sel: Dictionary = {}


func mostrar(ids: Array) -> void:
	_ids = ids.duplicate()
	if bloqueado:
		return
	# Toda ação no mapa reapresenta a seleção; refazer o painel igual custava ~20 ms.
	var assin := _assinatura_de(ids)
	if assin == _assinatura and _corpo.get_child_count() > 0:
		return
	_assinatura = assin
	for c in _corpo.get_children():
		_corpo.remove_child(c)
		c.queue_free()
	if ids.is_empty() or cmd == null:
		return
	if ids.size() > 1:
		_multi(ids)
	else:
		var id: String = ids[0]
		match cmd.mapa.tipo_de(id):
			"blocos": _bloco(cmd.mapa.achar(id))
			"tracos":
				if parte_sel.get("traco", "") == id and parte_sel.has("indice"):
					_portao(cmd.mapa.achar(id), int(parte_sel["indice"]))
				elif parte_sel.get("traco", "") == id and parte_sel.has("parte"):
					_parte(cmd.mapa.achar(id), str(parte_sel["parte"]))
				else:
					_traco(cmd.mapa.achar(id))
			"ativadores": _ativador(cmd.mapa.achar(id))
			"ouvintes": _ouvinte(cmd.mapa.achar(id))
			"grupos": _grupo(cmd.mapa.achar(id))
			"esculturas": _escultura(cmd.mapa.achar(id))
			"pinceladas": _pincelada(cmd.mapa.achar(id))
	# Altura cabe no conteúdo, até um limite.
	await get_tree().process_frame
	await get_tree().process_frame   # textos com quebra de linha só sabem a altura depois de ter largura
	if is_instance_valid(_corpo):
		_rolagem.custom_minimum_size.y = minf(_corpo.get_combined_minimum_size().y + 4.0, CMTema.px(620.0))
		size.y = 0.0   # encolhe quando o conteúdo diminui


func _editar(id: String, campos: Dictionary, juntar: String = "") -> void:
	bloqueado = true
	var p := {"id": id, "campos": campos}
	if juntar != "":
		p["juntar"] = id + ":" + juntar
	pedir.emit("objeto_editar", p)
	bloqueado = false


func _pedir(metodo: String, p: Dictionary) -> void:
	pedir.emit(metodo, p)


# --- seções ---------------------------------------------------------------------

func _cabecalho(titulo: String, sub: String, id: String) -> void:
	var h := HBoxContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(0))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := Label.new()
	t.text = titulo
	t.theme_type_variation = "Titulo"
	v.add_child(t)
	var s := Label.new()
	s.text = sub
	s.theme_type_variation = "Secundario"
	v.add_child(s)
	h.add_child(v)
	h.add_child(_botao_icone("duplicar", "Duplicar  Ctrl+D", func(): _pedir("objeto_duplicar", {"ids": [id]})))
	h.add_child(_botao_icone("lixeira", "Apagar  Del", func(): _pedir("objeto_apagar", {"ids": [id]})))
	_corpo.add_child(h)
	_corpo.add_child(HSeparator.new())


func _secao(titulo: String) -> void:
	var l := Label.new()
	l.text = titulo
	l.theme_type_variation = "Secundario"
	_corpo.add_child(l)


## O modificador Espelho do bloco: os mesmos controles da faixa no alto da vista.
func _secao_espelho(id: String, b: Dictionary) -> void:
	var chamar := func(p: Dictionary):
		p["id"] = id
		pedir.emit("bloco_espelho", p)
	_linha("Espelho", CMEspelhoVista.chips(b, chamar))
	if CMEspelho.tem(b):
		_linha("Plano em", CMEspelhoVista.referencias(b, chamar))
		_linha("", CMEspelhoVista.botoes(chamar))
	_corpo.add_child(HSeparator.new())


func _linha(rotulo: String, controle: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = rotulo
	l.theme_type_variation = "Secundario"
	l.custom_minimum_size.x = 92
	h.add_child(l)
	controle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(controle)
	_corpo.add_child(h)


func _opcoes(itens: Dictionary, atual: String, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	var chaves := itens.keys()
	for i in chaves.size():
		o.add_item(str(itens[chaves[i]]), i)
		o.set_item_metadata(i, chaves[i])
		if str(chaves[i]) == atual:
			o.select(i)
	o.item_selected.connect(func(i): cb.call(o.get_item_metadata(i)))
	o.fit_to_longest_item = false
	return o


func _numero(valor: float, minimo: float, maximo: float, passo: float, sufixo: String, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = passo
	s.value = valor
	s.suffix = sufixo
	s.allow_greater = true
	s.select_all_on_focus = true
	s.value_changed.connect(cb)
	return s


func _interruptor(valor: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = valor
	c.toggled.connect(cb)
	return c


func _botao(texto: String, cb: Callable, variacao: String = "BotaoBorda") -> Button:
	var b := Button.new()
	b.text = texto
	b.theme_type_variation = variacao
	b.pressed.connect(cb)
	return b


func _botao_icone(icone: String, dica: String, cb: Callable) -> Button:
	var b := Button.new()
	b.tooltip_text = dica
	b.custom_minimum_size = CMTema.px(Vector2(30, 30))
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var i := CMIcone.em(b, icone, 16)
	i.cor = CMTema.TEXTO_2
	b.mouse_entered.connect(func(): i.cor = CMTema.TEXTO)
	b.mouse_exited.connect(func(): i.cor = CMTema.TEXTO_2)
	b.pressed.connect(cb)
	return b


func _vetor(v: Vector3, minimo: float, passo: float, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(8))
	var atual := [v]
	for i in 3:
		var s := _numero(v[i], minimo, 9999, passo, "", func(x):
			var n: Vector3 = atual[0]
			n[i] = x
			atual[0] = n
			cb.call(n))
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size.x = 0
		s.get_line_edit().custom_minimum_size.x = 0
		h.add_child(s)
	return h


# --- bloco ------------------------------------------------------------------------

func _bloco(b: Dictionary) -> void:
	var id: String = b["id"]
	var forma := str(b.get("forma", "caixa"))
	_cabecalho("Bloco", "%s · %s" % [id, CMFormas.NOMES.get(forma, forma)], id)
	_linha("Forma", _opcoes(CMFormas.NOMES, forma, func(f): _pedir("bloco_editar", {"id": id, "forma": f})))
	var a := CMMapa.aabb_bloco(b)
	_linha("Tamanho", _vetor(a.size, 0.05, 0.05, func(t: Vector3):
		var base := Vector3(a.get_center().x, a.position.y, a.get_center().z)
		var mn := base - Vector3(t.x * 0.5, 0, t.z * 0.5)
		bloqueado = true
		pedir.emit("bloco_editar", {"id": id, "min": CMMapa.arr(mn), "max": CMMapa.arr(mn + t), "juntar": id + ":tam"})
		bloqueado = false))
	if not CMFormas.negativo(b):
		_linha("Material", _materiais(id, str(b.get("material", "cinza"))))
	if forma == "escada":
		var gd := SpinBox.new()
		gd.min_value = 0
		gd.max_value = 64
		gd.step = 1
		gd.value = int(b.get("degraus", 0))
		gd.suffix = " (0 = automático)"
		gd.tooltip_text = "Quantidade de degraus. 0 deixa um degrau a cada 25 cm de altura."
		gd.value_changed.connect(func(v): _editar(id, {"degraus": int(v)}))
		_linha("Degraus", gd)
	if forma != "vao":
		var ng := _interruptor(bool(b.get("negativo", false)), func(v): _editar(id, {"negativo": v}))
		ng.tooltip_text = "Forma negativa: não aparece no jogo, só recorta os blocos e muros que ela atravessa"
		_linha("Negativo (recorta)", ng)
	if forma == "caixa" and not b.has("malha") and not bool(b.get("negativo", false)) and not b.has("modelo"):
		var alv := _opcoes({"nenhuma": "Nenhuma", "contorno": "Contorno", "parede": "Parede inteira"}, CMAlvenaria.modo(b) if CMAlvenaria.modo(b) != "" else "nenhuma",
			func(v): _pedir("bloco_editar", {"id": id, "alvenaria": str(v)}))
		alv.tooltip_text = "Alvenaria em relevo (pedras de verdade, sem textura): só em volta dos furos e nas quinas (Contorno) ou na face inteira (Parede inteira)"
		_linha("Alvenaria", alv)
		var des := _interruptor(bool(b.get("desgaste", false)), func(v): _pedir("bloco_editar", {"id": id, "desgaste": v}))
		des.tooltip_text = "Desgaste: as pedras em volta do furo ganham tons mais gastos (só no tom, a forma não muda)"
		_linha("Desgaste", des)
	if forma != "vao":
		var su: Dictionary = b["suave"] if typeof(b.get("suave")) == TYPE_DICTIONARY else {}
		var parcial: bool = typeof(su.get("faces")) == TYPE_DICTIONARY
		var sombra := HBoxContainer.new()
		sombra.add_theme_constant_override("separation", CMTema.px(4))
		var op_s := _opcoes({"plano": "Plano", "suave": "Suave" if not parcial else "Suave (só em faces)"}, "suave" if not su.is_empty() else "plano",
			func(v): _pedir("bloco_sombra", {"ids": [id], "modo": str(v)}))
		op_s.tooltip_text = "Sombreado: plano mostra cada face chapada; suave arredonda a luz entre faces vizinhas (o Cel shading fica liso). Na edição de malha, Shade Smooth/Flat valem para as faces escolhidas"
		sombra.add_child(op_s)
		if not su.is_empty():
			var ang := _numero(float(su.get("angulo", CMMalha.ANGULO_SUAVE)), 0, 180, 1, "°", func(v): _pedir("bloco_sombra", {"ids": [id], "modo": "suave", "angulo": v}))
			ang.tooltip_text = "Auto Smooth: só suaviza entre faces que formam até este ângulo; acima disso a quina continua dura"
			sombra.add_child(ang)
		_linha("Sombreado", sombra)
	var giro := HBoxContainer.new()
	var gl := Label.new()
	gl.text = "%s°" % CMVista._num(CMFormas.giro_graus(b))
	gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	giro.add_child(gl)
	giro.add_child(_botao_icone("girar", "Girar 90°  R", func(): _pedir("objeto_girar", {"ids": [id], "graus": 90})))
	_linha("Giro", giro)
	var et := LineEdit.new()
	et.text = str(b.get("etiqueta", ""))
	et.placeholder_text = "Opcional"
	et.text_submitted.connect(func(t): _editar(id, {"etiqueta": t}))
	et.focus_exited.connect(func(): if et.text != str(b.get("etiqueta", "")): _editar(id, {"etiqueta": et.text}))
	_linha("Etiqueta", et)
	if forma != "vao" and not cmd.mapa.lista("tracos").is_empty():
		var fu := _interruptor(CMTracos.funde(b), func(v): _editar(id, {"fundir": v}))
		fu.tooltip_text = "Quando atravessa um muro, o muro abre espaço para ele (modelos já fazem isso sozinhos)"
		_linha("Fundir com muros", fu)

	if forma != "vao" and not b.has("modelo"):
		_corpo.add_child(HSeparator.new())
		_secao_espelho(id, b)
		_secao("Malha")
		# A malha é criada sozinha na primeira operação (Tab, G, Ctrl+R, I, Ctrl+B): sem botão à parte.
		# Fora do modo edição os controles de edição (cortes, inset, extrusão, chanfro, auto-juntar, material das
		# faces, botões) ficam escondidos: só a contagem da malha, a dica do Tab e "Descartar malha".
		if not em_edicao:
			if b.has("malha"):
				var info0 := Label.new()
				info0.theme_type_variation = "Secundario"
				info0.text = "%d vértices · %d faces" % [b["malha"]["v"].size(), b["malha"]["f"].size()]
				_corpo.add_child(info0)
			var dica0 := Label.new()
			dica0.theme_type_variation = "Secundario"
			dica0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dica0.custom_minimum_size.x = 240
			dica0.text = "Tab edita vértices, arestas e faces (G move, Ctrl+R corta, I inset, Ctrl+B chanfro)."
			_corpo.add_child(dica0)
			if b.has("malha"):
				_corpo.add_child(_botao("Descartar malha", func(): acao.emit("malha_descartar", {"ids": [id]})))
		else:
			var info := Label.new()
			info.theme_type_variation = "Secundario"
			if b.has("malha"):
				var m: Dictionary = b["malha"]
				info.text = "%d vértices · %d faces" % [m["v"].size(), m["f"].size()]
			else:
				info.text = "Caixa simples: vira malha editável ao primeiro uso"
			_corpo.add_child(info)
			_linha("Cortes", _numero(float(malha_param.get("cortes", 1)), 1, 16, 1, "", func(v): acao.emit("malha_param", {"chave": "cortes", "valor": int(v)})))
			_linha("Inset", _numero(float(malha_param.get("fator", 0.25)) * 100.0, 2, 95, 1, " %", func(v): acao.emit("malha_param", {"chave": "fator", "valor": v / 100.0})))
			_linha("Extrusão", _numero(float(malha_param.get("altura", 0.0)), -20, 20, 0.05, " m", func(v): acao.emit("malha_param", {"chave": "altura", "valor": v})))
			_linha("Chanfro", _numero(float(malha_param.get("largura", 0.15)), 0.01, 10, 0.01, " m", func(v): acao.emit("malha_param", {"chave": "largura", "valor": v})))
			_linha("Auto-juntar vértices", _interruptor(bool(malha_param.get("auto_juntar", false)), func(v): acao.emit("malha_param", {"chave": "auto_juntar", "valor": v})))
			if b.has("malha"):
				var mat_f: Dictionary = b["mat_faces"] if typeof(b.get("mat_faces")) == TYPE_DICTIONARY else {}
				var linha_f := HBoxContainer.new()
				linha_f.add_theme_constant_override("separation", CMTema.px(4))
				var bf := _botao_material([id], CMMateriais.spec_do_bloco(b), true)
				linha_f.add_child(bf)
				if not mat_f.is_empty():
					var lp := _botao("Limpar", func(): acao.emit("material_limpar_faces", {"ids": [id]}))
					lp.tooltip_text = "Tira os materiais por face (%d faces com material próprio)" % mat_f.size()
					linha_f.add_child(lp)
				_linha("Material das faces", linha_f)
			var ops := HBoxContainer.new()
			ops.add_theme_constant_override("separation", CMTema.px(4))
			for op in [["Corte  Ctrl+R", "cortar"], ["Inset  I", "inset"], ["Chanfro  Ctrl+B", "chanfro"]]:
				var chave: String = op[1]
				var bt := _botao(op[0], func(): acao.emit("malha_op", {"op": chave}))
				bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ops.add_child(bt)
			_corpo.add_child(ops)
			var dica := Label.new()
			dica.theme_type_variation = "Secundario"
			dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dica.custom_minimum_size.x = 240
			dica.text = "Tab entra na edição: 1 vértice, 2 aresta, 3 face. Escolha e use os botões (ou as teclas); G move."
			_corpo.add_child(dica)
			if b.has("malha"):
				_corpo.add_child(_botao("Descartar malha", func(): acao.emit("malha_descartar", {"ids": [id]})))

	if forma != "vao":
		_corpo.add_child(HSeparator.new())
		_secao("Modelo")
		var modelo = b.get("modelo")
		if typeof(modelo) == TYPE_DICTIONARY and not modelo.is_empty():
			var nome := Label.new()
			nome.text = CMPainelModelos._nome(str(modelo.get("cena", "")))
			nome.tooltip_text = str(modelo.get("cena", ""))
			_corpo.add_child(nome)
			if CMProcedural.eh(str(modelo.get("cena", ""))):
				# Preset procedural: sempre no tamanho do bloco; só o topo muda.
				var topo_l := {"reto": "Reto", "arco": "Arco", "ogiva": "Ogiva"}
				_linha("Topo", _opcoes(topo_l, str(modelo.get("topo", "reto")), func(t): _editar(id, {"modelo": {"topo": str(t)}})))
			else:
				_linha("Encaixe", _opcoes({"esticar": "Esticar", "caber": "Caber", "original": "Original"}, str(modelo.get("encaixe", "esticar")),
					func(e): _editar(id, {"modelo": {"encaixe": e}})))
			if CMRecorte.recorta(b):
				# Profundidade do furo na parede: até as costas da peça, atravessando ou numa medida.
				var fu = CMRecorte.modo_furo(b)
				_linha("Profundidade", _opcoes({"peca": "Peça", "atravessar": "Atravessar", "valor": "Valor"},
					"valor" if typeof(fu) == TYPE_FLOAT else str(fu), func(v): _editar(id, {"modelo": {"furo": 0.5 if str(v) == "valor" else str(v)}})))
				if typeof(fu) == TYPE_FLOAT:
					_linha("Fundo", _numero(float(fu), CMRecorte.RECUO_MINIMO, 20.0, 0.05, " m", func(v): _editar(id, {"modelo": {"furo": v}}, "furo")))
			var gm := HBoxContainer.new()
			var gml := Label.new()
			gml.text = "%d°" % int(modelo.get("giro", 0))
			gml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gm.add_child(gml)
			gm.add_child(_botao_icone("girar", "Girar o modelo 90°", func(): _editar(id, {"modelo": {"giro": (int(modelo.get("giro", 0)) + 90) % 360}})))
			_linha("Giro", gm)
			var h := HBoxContainer.new()
			h.add_child(_botao("Trocar…", func(): acao.emit("trocar_modelo", {"ids": [id]})))
			h.add_child(_botao("Voltar para gray box", func(): _pedir("voltar_para_graybox", {"ids": [id]})))
			_corpo.add_child(h)
		else:
			_corpo.add_child(_botao("Substituir por modelo…", func(): acao.emit("trocar_modelo", {"ids": [id]})))
		var iguais := cmd.blocos_iguais(id)
		if iguais.size() > 1:
			_corpo.add_child(_botao("Substituir os %d iguais…" % iguais.size(), func(): acao.emit("trocar_modelo", {"ids": iguais})))

		_corpo.add_child(HSeparator.new())
		_componentes(id)


## Ativadores e ouvintes do objeto, cada um com selecionar e tirar, e os botões de adicionar.
func _componentes(id: String) -> void:
	_secao("Componentes")
	var comps: Array = cmd._componentes_de(id)
	for cid in comps:
		var c := cmd.mapa.achar(cid)
		var ativ := cmd.mapa.tipo_de(cid) == "ativadores"
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", CMTema.px(4))
		var l := Button.new()
		var nome: String
		if ativ:
			nome = "Ativador: " + CMPresets.nome_gatilhos(Array(c.get("gatilhos", [])))
		else:
			nome = "Ouvinte: " + CMPresets.OUVINTES.get(c["preset"], {}).get("nome", c["preset"])
		l.text = nome
		l.tooltip_text = "%s · selecionar" % cid
		l.alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", CMTema.DESTAQUE.lightened(0.3) if ativ else CMTema.TEXTO)
		var x: String = cid
		l.pressed.connect(func(): acao.emit("selecionar", {"ids": [x]}))
		h.add_child(l)
		h.add_child(_botao_icone("fechar", "Tirar este componente", func(): _pedir("objeto_apagar", {"ids": [x]})))
		_corpo.add_child(h)
	if comps.is_empty():
		var dica := Label.new()
		dica.text = "Nada ainda. Um ativador faz o objeto disparar algo; um ouvinte faz ele reagir."
		dica.theme_type_variation = "Secundario"
		dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_corpo.add_child(dica)
	var botoes := HBoxContainer.new()
	botoes.add_theme_constant_override("separation", CMTema.px(6))
	var ma := _menu_botao("Adicionar ativador")
	for g in CMPresets.COMPONENTES_ATIVADOR:
		ma.get_popup().add_icon_item(CMIcone.textura(CMTela.icone_gatilhos(g), 16), CMPresets.nome_gatilhos(g))
	ma.get_popup().index_pressed.connect(func(i): _pedir("componente_adicionar", {"id": id, "tipo": "ativador", "gatilhos": CMPresets.COMPONENTES_ATIVADOR[i]}))
	botoes.add_child(ma)
	if cmd.mapa.tipo_de(id) == "blocos":
		var mo := _menu_botao("Adicionar ouvinte")
		var chaves: Array = []
		for k in CMPresets.OUVINTES:
			if CMPresets.OUVINTES[k]["precisa_alvo"] and not CMPresets.OUVINTES[k].get("so_portao", false):
				mo.get_popup().add_icon_item(CMIcone.textura(CMTela.icone_ouvinte(k), 16), CMPresets.OUVINTES[k]["nome"])
				chaves.append(k)
		mo.get_popup().index_pressed.connect(func(i): _pedir("componente_adicionar", {"id": id, "tipo": "ouvinte", "preset": chaves[i]}))
		botoes.add_child(mo)
	_corpo.add_child(botoes)


func _menu_botao(texto: String) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = texto
	mb.theme_type_variation = "BotaoBorda"
	mb.flat = false
	mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return mb


var _amostras: CMAmostrasMaterial


func _materiais(id: String, atual: String) -> Control:
	return _botao_material([id], CMMateriais.spec_do_bloco(cmd.mapa.achar(id)))


## Uma linha com a esfera do material atual e o nome: clicar abre o seletor flutuante.
func _botao_material(ids: Array, atual: String, faces: bool = false) -> Control:
	var kit := CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))
	var b := Button.new()
	b.theme_type_variation = "BotaoBorda"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", CMTema.px(22))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.text = ("Vários" if atual == "" else _nome_material(atual)) + "   ▾"
	b.tooltip_text = "Trocar o material" if not faces else "Trocar o material das faces escolhidas"
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if faces:
		b.text = "Escolher…   ▾"
	elif atual == "":
		pass
	elif CMPastas.eh_arquivo(atual):
		var tex := CMAmostrasMaterial.pronta(atual)
		if tex != null:
			b.icon = tex
		else:
			if _amostras == null:
				_amostras = CMAmostrasMaterial.new()
				add_child(_amostras)
			var ref := weakref(b)
			_amostras.pedir(atual, kit, func(t: Texture2D):
				var alvo = ref.get_ref()
				if alvo != null:
					alvo.icon = t)
	else:
		b.icon = CMMateriais.amostra_cor(kit.cor(atual), 48)
	var lista: Array = ids.duplicate()
	b.pressed.connect(func(): acao.emit("material", {"ids": lista, "faces": faces}))
	return b


func _nome_material(spec: String) -> String:
	return CMMaterialMapa.nome(spec)


## Grade de esferas, uma por material do kit, com o nome do material à vista embaixo.
func _grade_materiais(atual: String, ao_escolher: Callable) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(4))
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", CMTema.px(2))
	h.add_theme_constant_override("v_separation", CMTema.px(2))
	v.add_child(h)
	var kit := CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))
	var nome_l := Label.new()
	nome_l.theme_type_variation = "Secundario"
	nome_l.text = atual.capitalize() if atual != "" else "Vários"
	for nome in kit.materiais:
		var a := CMAmostra.new(kit.cor(nome), nome == atual)
		a.tooltip_text = nome.capitalize()
		var n: String = nome
		a.mouse_entered.connect(func(): nome_l.text = n.capitalize())
		a.mouse_exited.connect(func(): nome_l.text = atual.capitalize() if atual != "" else "Vários")
		a.pressed.connect(func(): ao_escolher.call(n))
		h.add_child(a)
	v.add_child(nome_l)
	return v


# --- ativador ---------------------------------------------------------------------

func _ativador(a: Dictionary) -> void:
	var id: String = a["id"]
	var preset := str(a.get("preset", "botao"))
	if preset == "objeto":
		var dono := str(a.get("dono", ""))
		_cabecalho("Ativador no objeto", "%s · componente de %s" % [id, dono], id)
		var gat: Array = Array(a.get("gatilhos", ["interagir"]))
		for g in CMPresets.GATILHOS:
			var chave: String = g
			_linha(CMPresets.GATILHOS[g], _interruptor(gat.has(g), func(v):
				var novo: Array = gat.duplicate()
				if v and not novo.has(chave):
					novo.append(chave)
				elif not v:
					novo.erase(chave)
				if not novo.is_empty():
					_editar(id, {"gatilhos": novo})))
		_corpo.add_child(_botao("Ir para o objeto %s" % dono, func(): acao.emit("selecionar", {"ids": [dono]})))
	else:
		_cabecalho(CMPresets.ATIVADORES.get(preset, {}).get("nome", preset), "%s · ativador" % id, id)
		var nomes := {}
		for k in CMPresets.ATIVADORES:
			if k != "objeto":
				nomes[k] = CMPresets.ATIVADORES[k]["nome"]
		_linha("Tipo", _opcoes(nomes, preset, func(p): _editar(id, {"preset": p})))
	var modo: Dictionary = a.get("modo", {})
	var tipo := str(modo.get("tipo", "instantaneo"))
	_linha("Modo", _opcoes(CMPresets.MODOS, tipo, func(t): _editar(id, {"modo": {"tipo": t}})))
	match tipo:
		"atraso":
			_linha("Atraso", _numero(float(modo.get("atraso", 1.0)), 0, 600, 0.1, " s", func(v): _editar(id, {"modo": {"atraso": v}}, "atraso")))
		"repeticao":
			_linha("Intervalo", _numero(float(modo.get("intervalo", 1.0)), 0.05, 600, 0.05, " s", func(v): _editar(id, {"modo": {"intervalo": v}}, "intervalo")))
			var vz := _numero(float(modo.get("vezes", 3)), 0, 9999, 1, "", func(v): _editar(id, {"modo": {"vezes": int(v)}}, "vezes"))
			vz.tooltip_text = "0 = enquanto estiver ativo"
			_linha("Vezes", vz)
	_linha("Uma vez só", _interruptor(bool(a.get("uma_vez", false)), func(v): _editar(id, {"uma_vez": v})))
	_linha("Recarga", _numero(float(a.get("recarga", 0.3)), 0, 600, 0.1, " s", func(v): _editar(id, {"recarga": v}, "recarga")))
	if preset == "objeto" and (Array(a.get("gatilhos", [])).has("encostar") or Array(a.get("gatilhos", [])).has("area")):
		_linha("Quem ativa", _opcoes({"jogador": "Jogador", "qualquer": "Qualquer corpo"}, str(a.get("filtro", "jogador")), func(f): _editar(id, {"filtro": f})))
	if preset in ["area", "placa"]:
		_linha("Tamanho", _vetor(CMMapa.v3(a.get("tamanho", [2, 2, 2])), 0.1, 0.1, func(t: Vector3): _editar(id, {"tamanho": CMMapa.arr(t)}, "tamanho")))
		_linha("Quem ativa", _opcoes({"jogador": "Jogador", "qualquer": "Qualquer corpo"}, str(a.get("filtro", "jogador")), func(f): _editar(id, {"filtro": f})))
	if preset == "temporizador":
		_linha("Começa ligado", _interruptor(bool(a.get("inicia_ligado", true)), func(v): _editar(id, {"inicia_ligado": v})))
	if preset == "logica":
		_linha("Operação", _opcoes(CMPresets.OPERACOES, str(a.get("operacao", "e")), func(op): _editar(id, {"operacao": op})))
	if CMPresets.RECEPTORES.has(preset):
		_corpo.add_child(HSeparator.new())
		_secao("Entradas" if preset == "logica" else "Quem liga e desliga")
		var n_ent := 0
		for l in cmd.mapa.lista("ligacoes"):
			if l.get("para") != id:
				continue
			n_ent += 1
			var de := str(l.get("de", ""))
			var src := cmd.mapa.achar(de)
			var he := HBoxContainer.new()
			var be := Button.new()
			be.text = "← %s  %s  ·  %s" % [CMPresets.ATIVADORES.get(src.get("preset", ""), {}).get("nome", "?"), de, CMPresets.ACOES.get(str(l.get("acao", "")), l.get("acao"))]
			be.alignment = HORIZONTAL_ALIGNMENT_LEFT
			be.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			be.pressed.connect(func(): acao.emit("selecionar", {"ids": [de]}))
			he.add_child(be)
			var lid2: String = l["id"]
			he.add_child(_botao_icone("fechar", "Remover ligação", func(): _pedir("desligar", {"id": lid2})))
			_corpo.add_child(he)
		if n_ent == 0:
			var d0 := Label.new()
			d0.text = "Arraste a bolinha de outro ativador até este para ligar." if preset == "logica" else "Começa sozinho, ou ligue outro ativador a ele."
			d0.theme_type_variation = "Secundario"
			d0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_corpo.add_child(d0)

	_corpo.add_child(HSeparator.new())
	_secao("Ligações")
	var tem := false
	for l in cmd.mapa.lista("ligacoes"):
		if l.get("de") != id:
			continue
		tem = true
		_linha_ligacao(l, preset)
	if not tem:
		var dica := Label.new()
		dica.text = "Arraste a bolinha azul até um bloco ou ouvinte."
		dica.theme_type_variation = "Secundario"
		dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_corpo.add_child(dica)
	_corpo.add_child(_botao("Testar  P", func(): acao.emit("testar", {"id": id})))


## Grupo do explorador: nome, o que tem dentro e desagrupar.
func _grupo(g: Dictionary) -> void:
	var id: String = g["id"]
	var dentro: Array = cmd.com_filhos([id])
	dentro.erase(id)
	_cabecalho(CMExplorador.nome_de(cmd, id), "%s · %d objetos dentro" % [id, dentro.size()], id)
	var et := LineEdit.new()
	et.text = str(g.get("etiqueta", ""))
	et.placeholder_text = "Grupo"
	et.text_submitted.connect(func(t): _editar(id, {"etiqueta": t}))
	et.focus_exited.connect(func(): if et.text != str(g.get("etiqueta", "")): _editar(id, {"etiqueta": et.text}))
	_linha("Nome", et)
	for x in cmd.filhos_de(id):
		var l := _botao(CMExplorador.nome_de(cmd, x), func(): acao.emit("selecionar", {"ids": [x]}), "")
		l.alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.flat = true
		_corpo.add_child(l)
	_corpo.add_child(_botao("Desagrupar  Ctrl+Alt+G", func(): _pedir("desagrupar", {"ids": [id]})))
	var dica := Label.new()
	dica.text = "Mover, girar, duplicar ou esconder o grupo leva tudo o que está dentro. Arraste linhas no explorador para pôr ou tirar."
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = 240
	_corpo.add_child(dica)


## Props espalhados com o pincel: nome, quantidade e o que tem na paleta.
func _pincelada(pin: Dictionary) -> void:
	var id: String = pin["id"]
	_cabecalho(CMExplorador.nome_de(cmd, id), "%s · %d props" % [id, (pin["instancias"] as Array).size()], id)
	var et := LineEdit.new()
	et.text = str(pin.get("etiqueta", ""))
	et.placeholder_text = "Props"
	et.text_submitted.connect(func(t): _editar(id, {"etiqueta": t}))
	et.focus_exited.connect(func(): if et.text != str(pin.get("etiqueta", "")): _editar(id, {"etiqueta": et.text}))
	_linha("Nome", et)
	var modelos := PackedStringArray()
	for it in pin.get("paleta", []):
		modelos.append(CMPainelModelos._nome(str(it.get("cena", ""))))
	var dica := Label.new()
	dica.text = "Modelos: %s. Entra num grupo e vai junto ao mover ou girar o grupo. Para pintar mais, use o pincel (6)." % ", ".join(modelos)
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = 240
	_corpo.add_child(dica)


## Terreno ou escultura de malha: nome, tamanho da malha e atalho para esculpir.
func _escultura(e: Dictionary) -> void:
	var id: String = e["id"]
	_cabecalho(CMExplorador.nome_de(cmd, id), "%s · %d triângulos" % [id, (e["t"] as Array).size() / 3], id)
	var et := LineEdit.new()
	et.text = str(e.get("etiqueta", ""))
	et.placeholder_text = "Terreno"
	et.text_submitted.connect(func(t): _editar(id, {"etiqueta": t}))
	et.focus_exited.connect(func(): if et.text != str(e.get("etiqueta", "")): _editar(id, {"etiqueta": et.text}))
	_linha("Nome", et)
	var b := _botao("Esculpir  7", func(): acao.emit("ferramenta", {"id": "terreno"}))
	b.name = "Esculpir"
	_corpo.add_child(b)
	_corpo.add_child(_botao("Virar o lado de fora", func(): _pedir("escultura_virar", {"ids": [id]})))
	var dica := Label.new()
	dica.text = "Camadas: " + ", ".join((e.get("camadas", []) as Array).map(func(c): return str(c))) + ". Mover (G) leva o terreno todo."
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = 240
	_corpo.add_child(dica)


## Uma parte do traço: um ponto ("p<i>", pilar ou torre) ou um trecho ("s<i>", o muro entre dois pontos).
func _parte(t: Dictionary, chave: String) -> void:
	var id: String = t["id"]
	var kit := CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))
	var est := CMTracos.estilo_de(kit, str(t.get("estilo", "")))
	var no := chave.begins_with("p")
	var tipo := "no" if no else "trecho"
	var o: Dictionary = t.get("partes", {}).get(chave, {})
	var presets := CMTracos.presets_parte(est, tipo)
	var titulo := ("Ponto %d" if no else "Trecho %d") % (int(chave.substr(1)) + 1)
	_cabecalho(titulo, "%s · %s" % [id, "pilar ou torre" if no else "muro entre dois pontos"], id)
	var nomes := {"": "Do estilo"}
	for k in presets:
		nomes[k] = presets[k].get("nome", k)
	_linha("Preset", _opcoes(nomes, str(o.get("preset", "")), func(v): _pedir("traco_parte_editar", {"traco": id, "parte": chave, "preset": v})))
	var alt_base := float(est.get("altura", 3.0))
	_linha("Altura", _numero(float(o.get("altura", 1.0)) * alt_base, 0.1, 50, 0.1, " m", func(v):
		_pedir("traco_parte_editar", {"traco": id, "parte": chave, "altura": v / alt_base, "juntar": id + chave + ":a"})))
	if no:
		_linha("Largura", _numero(float(o.get("largura", 1.0)) * 100.0, 10, 500, 5, " %", func(v):
			_pedir("traco_parte_editar", {"traco": id, "parte": chave, "largura": v / 100.0, "juntar": id + chave + ":l"})))
	else:
		var esp := float(est.get("espessura", 0.25))
		_linha("Espessura", _numero(float(o.get("espessura", 1.0)) * esp, 0.05, 10, 0.05, " m", func(v):
			_pedir("traco_parte_editar", {"traco": id, "parte": chave, "espessura": v / esp, "juntar": id + chave + ":e"})))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var b1 := _botao("Sortear", func(): _pedir("traco_parte_editar", {"traco": id, "parte": chave, "sortear": true}))
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b1.tooltip_text = "Outra variação de modelos e enfeites só nesta parte"
	h.add_child(b1)
	var b2 := _botao("Do estilo  X", func(): _pedir("traco_parte_editar", {"traco": id, "parte": chave, "limpar": true}))
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(b2)
	_corpo.add_child(h)
	var dica := Label.new()
	dica.text = "Arraste as alças para mudar altura e largura. Clique direito para trocar o preset. Clique fora para voltar ao muro todo."
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = 240
	_corpo.add_child(dica)


## Uma abertura do traço (portão, porta, passagem): tipo, aberta/fechada e tirar.
func _portao(t: Dictionary, k: int) -> void:
	var id: String = t["id"]
	var ab: Dictionary = t["aberturas"][k]
	var kit := CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))
	var est := CMTracos.estilo_de(kit, str(t.get("estilo", "")))
	var tipos: Dictionary = est.get("aberturas", {})
	var def: Dictionary = tipos.get(str(ab.get("tipo", "")), {})
	_cabecalho(str(def.get("nome", ab.get("tipo", "Abertura"))), "%s · abertura %d · trecho %d" % [id, k + 1, int(ab.get("segmento", 0)) + 1], id)
	var nomes := {}
	for tk in tipos:
		nomes[tk] = tipos[tk].get("nome", tk)
	_linha("Tipo", _opcoes(nomes, str(ab.get("tipo", "")), func(v): _pedir("abertura_editar", {"traco": id, "indice": k, "tipo": v})))
	var tem_folha := false
	for pc in def.get("pecas", []):
		if pc.get("folha", false):
			tem_folha = true
	if tem_folha:
		_linha("Aberto", _interruptor(bool(ab.get("aberto", false)), func(v): _pedir("abertura_editar", {"traco": id, "indice": k, "aberto": v})))
	var larg := _numero(float(ab.get("largura", def.get("largura", 1.5))), 0.5, 20, 0.25, " m", func(v): _pedir("abertura_editar", {"traco": id, "indice": k, "largura": v, "juntar": id + ":larg%d" % k}))
	_linha("Largura", larg)
	_corpo.add_child(_botao("Tirar abertura  X", func(): _pedir("abertura_apagar", {"traco": id, "indice": k})))
	var dica := Label.new()
	dica.text = "Arraste o portão para movê-lo ao longo do muro. Clique de novo nele para abrir e fechar. Ligue um botão ou alavanca a ele como numa porta."
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = 240
	_corpo.add_child(dica)


func _traco(t: Dictionary) -> void:
	var id: String = t["id"]
	var kit := CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))
	var estilos := CMTracos.estilos(kit)
	var est := CMTracos.estilo_de(kit, str(t.get("estilo", "")))
	var pts: Array = t.get("pontos", [])
	var comp := 0.0
	for i in pts.size() - (0 if t.get("fechado", false) else 1):
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % pts.size()]
		comp += Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1]))
	_cabecalho(str(est.get("nome", t.get("estilo", "Traço"))), "%s · %d pontos · %s m" % [id, pts.size(), CMVista._num(snappedf(comp, 0.1))], id)
	var nomes := {}
	for k in estilos:
		nomes[k] = estilos[k].get("nome", k)
	_linha("Estilo", _opcoes(nomes, str(t.get("estilo", "")), func(e): _pedir("traco_editar", {"id": id, "estilo": e})))
	_linha("Fechado", _interruptor(bool(t.get("fechado", false)), func(v): _pedir("traco_editar", {"id": id, "fechado": v})))
	_linha("Altura do chão", _numero(float(t.get("y", 0.0)), -100, 100, 0.25, " m", func(v): _pedir("traco_editar", {"id": id, "y": v, "juntar": id + ":y"})))
	var sem := _numero(float(t.get("semente", 0)), 0, 9999, 1, "", func(v): _pedir("traco_editar", {"id": id, "semente": int(v), "juntar": id + ":semente"}))
	sem.tooltip_text = "Muda os enfeites e as variações, sempre do mesmo jeito para o mesmo número"
	_linha("Variação", sem)
	_corpo.add_child(HSeparator.new())
	_secao("Aberturas")
	var lista: Array = t.get("aberturas", [])
	var tipos: Dictionary = est.get("aberturas", {})
	for i in lista.size():
		var ab: Dictionary = lista[i]
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = "%s  ·  trecho %d" % [tipos.get(str(ab.get("tipo", "")), {}).get("nome", ab.get("tipo")), int(ab.get("segmento", 0)) + 1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var indice := i
		h.add_child(_botao_icone("fechar", "Tirar abertura", func(): _pedir("abertura_apagar", {"traco": id, "indice": indice})))
		_corpo.add_child(h)
	var dica := Label.new()
	dica.text = "Clique direito no traço para abrir um portão ou passagem ali. Vãos do gray box abrem sozinhos."
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = 240
	_corpo.add_child(dica)


func _linha_ligacao(l: Dictionary, preset_ativador: String) -> void:
	var lid: String = l["id"]
	var o := cmd.mapa.achar(str(l.get("para", "")))
	var caixa := PanelContainer.new()
	caixa.add_theme_stylebox_override("panel", CMTema.caixa(CMTema.CAMPO, CMTema.BORDA, 6, Vector4(8, 6, 6, 6)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(4))
	caixa.add_child(v)
	var topo := HBoxContainer.new()
	var nome := Button.new()
	var nome_dest: String = CMPresets.OUVINTES.get(o.get("preset", ""), CMPresets.ATIVADORES.get(o.get("preset", ""), {})).get("nome", "?")
	nome.text = "→ %s  %s" % [nome_dest, o.get("alvo", o.get("id", ""))]
	nome.alignment = HORIZONTAL_ALIGNMENT_LEFT
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var oid := str(o.get("id", ""))
	nome.pressed.connect(func(): acao.emit("selecionar", {"ids": [oid]}))
	topo.add_child(nome)
	topo.add_child(_botao_icone("fechar", "Remover ligação", func(): _pedir("desligar", {"id": lid})))
	v.add_child(topo)
	var h := HBoxContainer.new()
	var eventos := {}
	for e in CMPresets.eventos_de(preset_ativador):
		eventos[e] = CMPresets.EVENTOS[e]
	var oe := _opcoes(eventos, str(l.get("evento", "ao_ativar")), func(e): _editar(lid, {"evento": e}))
	oe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(oe)
	var acoes := {}
	for ac in CMPresets.acoes_de(str(o.get("preset", ""))):
		acoes[ac] = CMPresets.ACOES[ac]
	var oa := _opcoes(acoes, str(l.get("acao", "")), func(ac): _editar(lid, {"acao": ac}))
	oa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(oa)
	v.add_child(h)
	var h2 := HBoxContainer.new()
	var at := Label.new()
	at.text = "Atraso"
	at.theme_type_variation = "Secundario"
	at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(at)
	var s := _numero(float(l.get("atraso", 0.0)), 0, 600, 0.1, " s", func(x): _editar(lid, {"atraso": x}, "atraso"))
	h2.add_child(s)
	v.add_child(h2)
	_corpo.add_child(caixa)


# --- ouvinte ----------------------------------------------------------------------

func _ouvinte(o: Dictionary) -> void:
	var id: String = o["id"]
	var preset := str(o.get("preset", ""))
	_cabecalho(CMPresets.OUVINTES.get(preset, {}).get("nome", preset), "%s · ouvinte%s" % [id, (" de " + str(o["alvo"])) if o.get("alvo", "") != "" else ""], id)
	var nomes := {}
	var precisa: bool = CMPresets.OUVINTES.get(preset, {}).get("precisa_alvo", false)
	for k in CMPresets.OUVINTES:
		if CMPresets.OUVINTES[k]["precisa_alvo"] == precisa:
			nomes[k] = CMPresets.OUVINTES[k]["nome"]
	_linha("Tipo", _opcoes(nomes, preset, func(p): _editar(id, {"preset": p, "params": CMPresets.ouvinte_padrao(p)})))
	var p: Dictionary = o.get("params", {})
	match preset:
		"porta_deslizante":
			_linha("Desloca", _vetor(CMMapa.v3(p.get("deslocamento", [0, 2.5, 0])), -999, 0.1, func(v: Vector3): _editar(id, {"params": {"deslocamento": CMMapa.arr(v)}}, "desl")))
			_linha("Duração", _numero(float(p.get("duracao", 0.8)), 0.05, 60, 0.05, " s", func(v): _editar(id, {"params": {"duracao": v}}, "dur")))
		"mostrar_esconder":
			_linha("Visível no início", _interruptor(bool(p.get("visivel_inicio", true)), func(v): _editar(id, {"params": {"visivel_inicio": v}})))
		"animacao":
			var anims := _animacoes_do_alvo(str(o.get("alvo", "")))
			if anims.is_empty():
				var l := Label.new()
				l.text = "O modelo do bloco não tem animações."
				l.theme_type_variation = "Secundario"
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_corpo.add_child(l)
			else:
				var d := {"": "Primeira"}
				for a in anims:
					d[a] = a
				_linha("Animação", _opcoes(d, str(p.get("animacao", "")), func(a): _editar(id, {"params": {"animacao": a}})))
		"luz":
			var cp := ColorPickerButton.new()
			cp.color = Color(str(p.get("cor", "ffd9a0")))
			cp.edit_alpha = false
			cp.custom_minimum_size = CMTema.px(Vector2(0, 26))
			cp.color_changed.connect(func(c): _editar(id, {"params": {"cor": c.to_html(false)}}, "cor"))
			_linha("Cor", cp)
			_linha("Energia", _numero(float(p.get("energia", 2.0)), 0, 64, 0.1, "", func(v): _editar(id, {"params": {"energia": v}}, "en")))
			_linha("Alcance", _numero(float(p.get("raio", 6.0)), 0.5, 200, 0.5, " m", func(v): _editar(id, {"params": {"raio": v}}, "raio")))
			_linha("Ligada no início", _interruptor(bool(p.get("ligada_inicio", false)), func(v): _editar(id, {"params": {"ligada_inicio": v}})))
	_corpo.add_child(HSeparator.new())
	_secao("Recebe de")
	var tem := false
	for l in cmd.mapa.lista("ligacoes"):
		if l.get("para") != id:
			continue
		tem = true
		var b := Button.new()
		b.text = "← %s · %s · %s" % [l["de"], CMPresets.EVENTOS.get(l.get("evento"), ""), CMPresets.ACOES.get(l.get("acao"), "")]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var de: String = l["de"]
		b.pressed.connect(func(): acao.emit("selecionar", {"ids": [de]}))
		_corpo.add_child(b)
	if not tem:
		var l := Label.new()
		l.text = "Nenhuma ligação."
		l.theme_type_variation = "Secundario"
		_corpo.add_child(l)


func _animacoes_do_alvo(alvo: String) -> Array:
	var b := cmd.mapa.achar(alvo)
	var m = b.get("modelo")
	if typeof(m) != TYPE_DICTIONARY:
		return []
	var inst := CMGerador.instanciar_modelo(str(m.get("cena", "")))
	if inst == null:
		return []
	var r: Array = []
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		for a in ap.get_animation_list():
			if a != "RESET":
				r.append(a)
	inst.free()
	return r


# --- vários ---------------------------------------------------------------------

func _multi(ids: Array) -> void:
	var t := Label.new()
	t.text = "%d selecionados" % ids.size()
	t.theme_type_variation = "Titulo"
	_corpo.add_child(t)
	_corpo.add_child(HSeparator.new())
	var blocos := ids.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos")
	if not blocos.is_empty():
		_corpo.add_child(_botao("Substituir por modelo…", func(): acao.emit("trocar_modelo", {"ids": blocos})))
		_linha("Material", _materiais_multi(blocos))
	var h := HBoxContainer.new()
	h.add_child(_botao("Duplicar", func(): _pedir("objeto_duplicar", {"ids": ids})))
	h.add_child(_botao("Girar 90°", func(): _pedir("objeto_transformar", {"ids": ids, "graus": 90})))
	h.add_child(_botao("Apagar", func(): _pedir("objeto_apagar", {"ids": ids}), "BotaoPerigo"))
	_corpo.add_child(h)
	var dica := Label.new()
	dica.text = "G move, R gira e S escala o grupo em volta do centro. As alças mudam o tamanho de tudo junto; com Alt, proporcional."
	dica.theme_type_variation = "Secundario"
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_corpo.add_child(dica)


func _materiais_multi(ids: Array) -> Control:
	var primeiro := CMMateriais.spec_do_bloco(cmd.mapa.achar(ids[0]))
	var igual := ids.all(func(x): return CMMateriais.spec_do_bloco(cmd.mapa.achar(x)) == primeiro)
	return _botao_material(ids, primeiro if igual else "")


func _assinatura_de(ids: Array) -> String:
	if cmd == null:
		return ""
	var p := PackedStringArray([str(ids), str(parte_sel), str(em_edicao)])
	for id in ids:
		var o := cmd.mapa.achar(id)
		if cmd.mapa.tipo_de(id) == "esculturas":   # a malha tem dezenas de milhares de números: só o que o painel mostra
			p.append("%s|%d|%d|%s|%s" % [id, (o["v"] as Array).size(), (o["t"] as Array).size(), str(o.get("etiqueta", "")), str(o.get("camadas", []))])
		elif cmd.mapa.tipo_de(id) == "pinceladas":
			p.append("%s|%d|%s|%s" % [id, (o["instancias"] as Array).size(), str(o.get("etiqueta", "")), str(o.get("paleta", []))])
		else:
			p.append(JSON.stringify(o))
	for lista in ["ativadores", "ouvintes", "ligacoes"]:
		p.append(JSON.stringify(cmd.mapa.lista(lista)))
	return "|".join(p)

