@tool
class_name CMPainelMateriais
extends PanelContainer
## Seletor de material, no meio da tela (no estilo da Biblioteca): busca, categorias (Pedra, Madeira,
## Metal, Brilho, Líquidos, Natureza, Do jogo, Meus / Godot) e esferas de amostra. À direita, o
## visualizador e o material em uso: cor, rugosidade e brilho de uma cópia do mapa, "Duplicar e editar"
## (o original nunca muda) e "+ Material da Godot…". Soltar um .tres/.material do FileSystem aplica.
## Os presets ficam em addons/construtor_de_mapas/materiais/<categoria>/ (scripts/gerar_materiais.gd).

const PRESETS := "res://addons/construtor_de_mapas/materiais/"
const CATEGORIAS := ["Tudo", "Pedra", "Madeira", "Metal", "Brilho", "Líquidos", "Natureza", "Do jogo", "Meus / Godot"]
const PASTA_CATEGORIA := {"pedra": "Pedra", "madeira": "Madeira", "metal": "Metal", "brilho": "Brilho",
	"liquidos": "Líquidos", "natureza": "Natureza"}
const ITEM := Vector2(92, 100)
const TAMANHO := Vector2(940, 640)

## Escolher um material: aplica e fecha.
signal escolhido(spec: String)
## Aplicar sem fechar (a cópia nova de "Duplicar e editar").
signal aplicado(spec: String)

var amostras: CMAmostrasMaterial
var caminho_mapa := ""
var mapa: CMMapa
var _kit: CMKit
var _atual := ""
var _busca: LineEdit
var _grade: VBoxContainer
var _rolagem: ScrollContainer
var _titulo: Label
var _contagem: Label
var _categoria := "Tudo"
var _itens: Array = []   # [{spec, nome, cat}]
var _botoes_chip := {}
var _botoes_itens: Array = []
var _previa: CMPrevisaoMaterial
var _previa_nome: Label
var _previa_spec: Label
var _botoes_previa := {}
var _ed_cor: ColorPickerButton
var _ed_rug: SpinBox
var _ed_brilho: SpinBox
var _ed_caixa: VBoxContainer
var _ed_aviso: Label
var _bt_duplicar: Button
var _dialogo: FileDialog
var _mudando := false


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(TAMANHO.x - 20, 0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(14))
	add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", CMTema.px(8))
	h.add_child(v)
	var topo := HBoxContainer.new()
	topo.add_theme_constant_override("separation", CMTema.px(8))
	_titulo = Label.new()
	_titulo.text = "Material"
	_titulo.theme_type_variation = "Titulo"
	topo.add_child(_titulo)
	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar material"
	_busca.clear_button_enabled = true
	_busca.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_busca.text_changed.connect(func(_t): _preencher())
	topo.add_child(_busca)
	v.add_child(topo)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", CMTema.px(4))
	chips.add_theme_constant_override("v_separation", CMTema.px(4))
	var grupo := ButtonGroup.new()
	for c in CATEGORIAS:
		var b := Button.new()
		b.text = c
		b.toggle_mode = true
		b.button_group = grupo
		b.button_pressed = c == _categoria
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "BotaoBorda"
		var cat: String = c
		b.pressed.connect(func(): definir_categoria(cat))
		chips.add_child(b)
		_botoes_chip[c] = b
	v.add_child(chips)
	_rolagem = ScrollContainer.new()
	_rolagem.custom_minimum_size = CMTema.px(Vector2(0, 420))
	_rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rolagem.set_drag_forwarding(Callable(), _pode_soltar, _soltar)
	v.add_child(_rolagem)
	_grade = VBoxContainer.new()
	_grade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grade.add_theme_constant_override("separation", CMTema.px(8))
	_rolagem.add_child(_grade)
	var rodape := HBoxContainer.new()
	_contagem = Label.new()
	_contagem.theme_type_variation = "Secundario"
	_contagem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rodape.add_child(_contagem)
	var dica := Label.new()
	dica.theme_type_variation = "Secundario"
	dica.text = "Arraste uma imagem para a janela" if CMPastas.app else "Arraste um .tres do FileSystem para cá"
	rodape.add_child(dica)
	var atualizar := Button.new()
	atualizar.text = "Atualizar"
	atualizar.theme_type_variation = "BotaoBorda"
	atualizar.focus_mode = Control.FOCUS_NONE
	atualizar.tooltip_text = "Procura de novo os materiais do projeto (depois de criar ou editar um .tres)."
	atualizar.pressed.connect(func():
		CMMateriais.limpar_recursos()
		_montar_itens()
		_preencher())
	rodape.add_child(atualizar)
	v.add_child(rodape)
	h.add_child(_montar_lateral())


## A coluna da direita: o visualizador (como o do inspetor da Godot) e o material em uso, editável.
func _montar_lateral() -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = CMTema.px(Vector2(250, 0))
	col.add_theme_constant_override("separation", CMTema.px(6))
	_previa = CMPrevisaoMaterial.new()
	_previa.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_previa)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", CMTema.px(4))
	linha.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(linha)
	var grupo := ButtonGroup.new()
	for f in CMPrevisaoMaterial.FORMAS:
		var b := _botao_previa(f.capitalize(), "Mostra o material numa %s (arraste a prévia para girar)." % f)
		b.button_group = grupo
		b.button_pressed = f == "esfera"
		var forma: String = f
		b.pressed.connect(func(): _previa.definir_forma(forma))
		linha.add_child(b)
		_botoes_previa[f] = b
	for n in [1, 2]:
		var bl := _botao_previa("Luz %d" % n, "Liga e desliga a luz %d da prévia." % n)
		bl.button_pressed = true
		var num: int = n
		bl.toggled.connect(func(on): _previa.definir_luz(num, on))
		linha.add_child(bl)
		_botoes_previa["luz%d" % n] = bl
	var bx := _botao_previa("Xadrez", "Mostra um fundo xadrez (para ver transparência).")
	bx.button_pressed = true
	bx.toggled.connect(func(on): _previa.definir_xadrez(on))
	linha.add_child(bx)
	_botoes_previa["xadrez"] = bx
	_previa_nome = Label.new()
	_previa_nome.theme_type_variation = "Titulo"
	_previa_nome.clip_text = true
	col.add_child(_previa_nome)
	_previa_spec = Label.new()
	_previa_spec.theme_type_variation = "Secundario"
	_previa_spec.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_previa_spec.custom_minimum_size = CMTema.px(Vector2(250, 0))   # sem largura, o texto quebrado mede 1 px e estica a janela
	col.add_child(_previa_spec)
	col.add_child(HSeparator.new())

	# Edição do material em uso (só a cópia do mapa muda; o resto pede "Duplicar e editar").
	_ed_caixa = VBoxContainer.new()
	_ed_caixa.add_theme_constant_override("separation", CMTema.px(4))
	col.add_child(_ed_caixa)
	_ed_cor = ColorPickerButton.new()
	_ed_cor.edit_alpha = false
	# Sem as partes em inglês do seletor da Godot (Swatches, Recent Colors, Linear): só o quadro, as barras e o hex.
	var picker := _ed_cor.get_picker()
	picker.presets_visible = false
	picker.color_modes_visible = false
	picker.can_add_swatches = false
	_ed_cor.get_popup().about_to_popup.connect(func(): CMTema.popup_transparente(_ed_cor.get_popup()))
	_ed_cor.custom_minimum_size = CMTema.px(Vector2(0, 26))
	_ed_cor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ed_cor.color_changed.connect(func(c): _editar("cor", c))
	_ed_caixa.add_child(_linha_ed("Cor", _ed_cor))
	_ed_rug = _numero(0.0, 1.0, 0.01)
	_ed_rug.value_changed.connect(func(x): _editar("rugosidade", x))
	_ed_caixa.add_child(_linha_ed("Rugosidade", _ed_rug))
	_ed_brilho = _numero(0.0, 16.0, 0.1)
	_ed_brilho.value_changed.connect(func(x): _editar("forca", x))
	_ed_caixa.add_child(_linha_ed("Brilho", _ed_brilho))
	_ed_aviso = Label.new()
	_ed_aviso.theme_type_variation = "Secundario"
	_ed_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ed_aviso.custom_minimum_size = CMTema.px(Vector2(250, 0))
	col.add_child(_ed_aviso)
	_bt_duplicar = Button.new()
	_bt_duplicar.text = "Duplicar e editar"
	_bt_duplicar.theme_type_variation = "BotaoBorda"
	_bt_duplicar.focus_mode = Control.FOCUS_NONE
	_bt_duplicar.tooltip_text = "Faz uma cópia só deste mapa (na pasta materiais ao lado do mapa) e aplica: aí a cor, a rugosidade e o brilho mudam sem mexer no original."
	_bt_duplicar.pressed.connect(duplicar_atual)
	col.add_child(_bt_duplicar)
	var esp := Control.new()
	esp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(esp)
	var bg := Button.new()
	bg.text = "+ Importar textura…" if CMPastas.app else "+ Material da Godot…"
	bg.theme_type_variation = "BotaoBorda"
	bg.focus_mode = Control.FOCUS_NONE
	bg.tooltip_text = "Escolhe uma imagem (.png, .jpg, .webp) ou um .tres e aplica." if CMPastas.app else "Escolhe um .tres, .material ou .gdshader do projeto e aplica."
	bg.pressed.connect(_abrir_dialogo)
	col.add_child(bg)
	return col


func _linha_ed(rotulo: String, campo: Control) -> Control:
	var h := HBoxContainer.new()
	# A mesma linha do painel de propriedades: rótulo "Secundario" de 92 px e o campo esticado.
	var l := Label.new()
	l.text = rotulo
	l.theme_type_variation = "Secundario"
	l.custom_minimum_size.x = 92
	h.add_child(l)
	campo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(campo)
	return h


func _numero(a: float, b: float, passo: float) -> SpinBox:
	var s := SpinBox.new()   # como o _numero do painel de propriedades
	s.min_value = a
	s.max_value = b
	s.step = passo
	s.select_all_on_focus = true
	return s


func _botao_previa(texto: String, dica: String) -> Button:
	var b := Button.new()
	b.text = texto
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "BotaoBorda"
	b.tooltip_text = dica
	return b


## Põe `spec` no visualizador (o nome e o caminho aparecem embaixo).
func mostrar_previa(spec: String) -> void:
	if spec == "":
		spec = _atual
	if spec == "":
		_previa_nome.text = "Sem material"
		_previa_spec.text = ""
		return
	_previa.mostrar(spec, _kit)
	_previa_nome.text = CMMaterialMapa.nome(spec)
	if CMMaterialMapa.eh_do_mapa(spec, caminho_mapa):
		_previa_spec.text = "Cópia deste mapa"
	elif spec.begins_with(PRESETS):
		_previa_spec.text = "Pronto do construtor · %s" % _categoria_de(spec)
	else:
		_previa_spec.text = spec if CMPastas.eh_arquivo(spec) else "Cor do kit"


## Abre o seletor para `kit`; `atual` é a especificação do material em uso (realçada na grade).
func abrir(kit: CMKit, atual: String, titulo: String = "Material", caminho: String = "", o_mapa: CMMapa = null) -> void:
	_kit = kit
	_atual = atual
	caminho_mapa = caminho
	mapa = o_mapa
	_titulo.text = titulo
	_busca.text = ""
	_montar_itens()
	_preencher()
	mostrar_previa(atual)
	_atualizar_edicao()


func definir_categoria(c: String) -> void:
	_categoria = c
	for k in _botoes_chip:
		_botoes_chip[k].set_pressed_no_signal(k == c)
	_preencher()


func focar_busca() -> void:
	_busca.grab_focus()


## Os botões de material à vista (para os testes e o teclado).
func botoes_itens() -> Array:
	return _botoes_itens.filter(func(b): return is_instance_valid(b) and not b.is_queued_for_deletion())


func _categoria_de(spec: String) -> String:
	if spec.begins_with(PRESETS):
		var pasta := spec.trim_prefix(PRESETS).get_slice("/", 0)
		return PASTA_CATEGORIA.get(pasta, "Meus / Godot")
	if not CMPastas.eh_arquivo(spec) or spec.begins_with("res://kits/"):
		return "Do jogo"
	return "Meus / Godot"


func _montar_itens() -> void:
	_itens = []
	for r in CMMateriais.listar_recursos():
		var spec := str(r["spec"])
		if spec.begins_with(PRESETS) and spec.get_extension() == "gdshader":
			continue   # o shader dos líquidos: os presets já usam
		var nome_r := CMMaterialMapa.nome(spec) + (" (shader)" if spec.get_extension() == "gdshader" else "")
		_itens.append({"spec": spec, "nome": nome_r, "cat": _categoria_de(spec)})
	if _kit:
		for nome in _kit.materiais:
			_itens.append({"spec": str(nome), "nome": str(nome).capitalize(), "cat": "Do jogo"})
	# A ordem das categorias, e dentro delas a do nome (as cores do kit por último no "Do jogo").
	_itens.sort_custom(func(a, b):
		var ia := CATEGORIAS.find(a["cat"])
		var ib := CATEGORIAS.find(b["cat"])
		if ia != ib:
			return ia < ib
		var ca: bool = CMPastas.eh_arquivo(str(a["spec"]))
		var cb: bool = CMPastas.eh_arquivo(str(b["spec"]))
		if ca != cb:
			return ca
		return str(a["nome"]).naturalnocasecmp_to(str(b["nome"])) < 0)


func _preencher() -> void:
	for c in _grade.get_children():
		c.queue_free()
	_botoes_itens = []
	var q := _busca.text.strip_edges().to_lower()
	var n := 0
	var secoes := {}
	for it in _itens:
		if _categoria != "Tudo" and it["cat"] != _categoria:
			continue
		if q != "" and not (str(it["nome"]).to_lower().contains(q) or str(it["spec"]).to_lower().contains(q)):
			continue
		var cat: String = it["cat"]
		if not secoes.has(cat):
			if _categoria == "Tudo":
				var l := Label.new()
				l.text = cat
				l.theme_type_variation = "Secundario"
				_grade.add_child(l)
			var f := HFlowContainer.new()
			f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			f.add_theme_constant_override("h_separation", CMTema.px(6))
			f.add_theme_constant_override("v_separation", CMTema.px(6))
			_grade.add_child(f)
			secoes[cat] = f
		var b := _botao_item(it)
		secoes[cat].add_child(b)
		_botoes_itens.append(b)
		n += 1
	_contagem.text = "1 material" if n == 1 else "%d materiais" % n
	if n == 0:
		var l := Label.new()
		l.theme_type_variation = "Secundario"
		l.text = "Nada encontrado." if q != "" else "Nenhum material nesta categoria."
		_grade.add_child(l)


func _botao_item(it: Dictionary) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = str(it["spec"]) == _atual
	b.focus_mode = Control.FOCUS_NONE
	b.text = it["nome"]
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size = CMTema.px(ITEM)
	b.add_theme_constant_override("icon_max_width", CMTema.px(68))
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # amostra em 2×, reduzida sem serrilhar
	b.tooltip_text = "%s\n%s" % [it["nome"], it["spec"]] if CMPastas.eh_arquivo(str(it["spec"])) else str(it["nome"])
	if not CMPastas.eh_arquivo(str(it["spec"])):
		b.icon = CMMateriais.amostra_cor(_kit.cor(str(it["spec"])) if _kit else Color("8a8f98"), 64)
	elif amostras != null:
		var ref := weakref(b)
		var tex := CMAmostrasMaterial.pronta(str(it["spec"]))
		if tex != null:
			b.icon = tex
		else:
			amostras.pedir(str(it["spec"]), _kit, func(t: Texture2D):
				var alvo = ref.get_ref()
				if alvo != null:
					alvo.icon = t)
	var spec: String = it["spec"]
	b.pressed.connect(func(): escolhido.emit(spec))
	b.mouse_entered.connect(func(): mostrar_previa(spec))
	b.mouse_exited.connect(func(): mostrar_previa(_atual))
	b.set_drag_forwarding(Callable(), _pode_soltar, _soltar)
	return b


# --- edição -----------------------------------------------------------------------

## Liga os campos ao material em uso: editáveis só numa cópia do mapa; senão, o aviso e "Duplicar e editar".
func _atualizar_edicao() -> void:
	_mudando = true
	var do_mapa := _atual != "" and CMMaterialMapa.eh_do_mapa(_atual, caminho_mapa) and CMMaterialMapa.editavel(_atual, _kit)
	var pode_copiar := _atual != "" and CMMaterialMapa.editavel(_atual, _kit)
	var val := CMMaterialMapa.valores(_atual, _kit) if pode_copiar else {}
	if not val.is_empty():
		_ed_cor.color = val["cor"]
		_ed_rug.value = val["rugosidade"]
		_ed_brilho.value = val["forca"]
	for c in [_ed_cor, _ed_rug, _ed_brilho]:
		if c is BaseButton:
			c.disabled = not do_mapa
		else:
			c.editable = do_mapa
	_bt_duplicar.visible = pode_copiar and not do_mapa
	if _atual == "":
		_ed_aviso.text = "Vários materiais: escolha um para todos."
	elif not pode_copiar:
		_ed_aviso.text = "Este material se edita no inspetor da Godot."
	elif do_mapa:
		var n := CMMaterialMapa.usos(mapa, _atual) if mapa else 0
		_ed_aviso.text = "Muda em todos os %d blocos que usam esta cópia." % n if n > 1 else "Cópia só deste mapa."
	else:
		_ed_aviso.text = "Para mudar a cor, duplique: o original continua igual."
	_mudando = false


func duplicar_atual() -> void:
	if _atual == "":
		return
	var novo := CMMaterialMapa.duplicar(_atual, _kit, caminho_mapa)
	if novo == "":
		return
	_atual = novo
	CMMateriais.limpar_recursos()
	aplicado.emit(novo)
	_montar_itens()
	_preencher()
	mostrar_previa(novo)
	_atualizar_edicao()


func _editar(campo: String, valor) -> void:
	if _mudando or _atual == "" or not CMMaterialMapa.eh_do_mapa(_atual, caminho_mapa):
		return
	if campo == "forca" and float(valor) > 0.0:
		var v := CMMaterialMapa.valores(_atual, _kit)
		if Color(v.get("emissao", Color.BLACK)).v <= 0.0:
			CMMaterialMapa.editar(_atual, _kit, "emissao", _ed_cor.color)
	CMMaterialMapa.editar(_atual, _kit, campo, valor)
	if campo == "cor" and float(CMMaterialMapa.valores(_atual, _kit).get("forca", 0.0)) > 0.0:
		CMMaterialMapa.editar(_atual, _kit, "emissao", valor)
	_previa.mostrar(_atual, _kit)
	for b in botoes_itens():
		if b.button_pressed and amostras != null:
			var ref := weakref(b)
			amostras.pedir(_atual, _kit, func(t: Texture2D):
				var alvo = ref.get_ref()
				if alvo != null:
					alvo.icon = t)


# --- material de fora -------------------------------------------------------------

func _abrir_dialogo() -> void:
	if _dialogo == null:
		_dialogo = FileDialog.new()
		_dialogo.access = FileDialog.ACCESS_FILESYSTEM if CMPastas.app else FileDialog.ACCESS_RESOURCES
		_dialogo.use_native_dialog = CMPastas.app
		_dialogo.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialogo.title = "Importar textura" if CMPastas.app else "Material da Godot"
		CMTema.dialogo_arquivo(_dialogo)
		_dialogo.filters = PackedStringArray(["*.tres, *.res, *.material ; Materiais", "*.gdshader ; Shaders"])
		if CMPastas.app:
			_dialogo.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Imagens", "*.tres ; Materiais"])
		_dialogo.file_selected.connect(func(c: String):
			if CMPastas.app and c.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"]:
				c = CMPastas.material_de_imagem(c)   # a imagem vira um material na pasta do usuário
			if CMMateriais.eh_material(c):
				CMMateriais.limpar_recursos()
				escolhido.emit(c))
		add_child(_dialogo)
	_dialogo.popup_centered(Vector2i(CMTema.px(Vector2(720, 480))))


static func materiais_de(dados) -> Array:
	if typeof(dados) != TYPE_DICTIONARY or str(dados.get("type", "")) != "files":
		return []
	return Array(dados.get("files", [])).filter(func(c): return CMMateriais.eh_material(str(c)))


func _pode_soltar(_pos: Vector2, dados) -> bool:
	return not materiais_de(dados).is_empty()


func _soltar(_pos: Vector2, dados) -> void:
	var lista := materiais_de(dados)
	if not lista.is_empty():
		CMMateriais.limpar_recursos()
		escolhido.emit(str(lista[0]))
