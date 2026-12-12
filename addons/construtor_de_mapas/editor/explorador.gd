@tool
class_name CMExplorador
extends PanelContainer
## Explorador: os objetos do mapa em árvore (grupos, blocos e traços com "pai"), com os
## componentes de cada um (ativadores e ouvintes) recuados embaixo. Clique seleciona (Ctrl soma),
## duplo clique renomeia (a etiqueta), o olho esconde e o botão direito abre o menu do objeto.
## Arrastar uma linha para cima de outra põe dentro; para o vazio da lista, tira de dentro.
## A seta da linha recolhe os filhos; a do topo recolhe o painel; a borda direita muda a largura.

signal selecionar(ids: Array, somar: bool)
signal esconder(id: String, esconder: bool)
signal renomear(id: String, nome: String)
signal menu(id: String, pos: Vector2)
signal aninhar(ids: Array, pai: String)
signal mudou_tamanho

const LARGURA_MIN := 200.0
const LARGURA_MAX := 520.0
const CONFIG := "user://construtor_de_mapas.cfg"

var cmd: CMComandos
var escondidos: Dictionary = {}
var selecao: Array = []
var _lista: VBoxContainer
var _busca: LineEdit
var _contagem: Label
var _linhas := {}   # id -> Button
var _editando := ""
## Painel recolhido: só o título fica à mostra.
var recolhido := false
var _recolhidos := {}   # id -> true: linhas com os filhos escondidos
var _corpo: Control
var _bt_recolher: Button
var _rol: ScrollContainer
var _borda: Control


func _init() -> void:
	var cfg := ConfigFile.new()
	var largura := 250.0
	if cfg.load(CONFIG) == OK:
		largura = clampf(float(cfg.get_value("explorador", "largura", 250.0)), LARGURA_MIN, LARGURA_MAX)
		recolhido = bool(cfg.get_value("explorador", "recolhido", false))
	custom_minimum_size = CMTema.px(Vector2(largura, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(8))
	add_child(v)
	var topo := HBoxContainer.new()
	topo.add_theme_constant_override("separation", CMTema.px(4))
	_bt_recolher = Button.new()
	_bt_recolher.flat = true
	_bt_recolher.focus_mode = Control.FOCUS_NONE
	_bt_recolher.custom_minimum_size = CMTema.px(Vector2(22, 22))
	_bt_recolher.tooltip_text = "Recolher o explorador"
	CMIcone.em(_bt_recolher, "seta_baixo", 14)
	_bt_recolher.pressed.connect(func(): definir_recolhido(not recolhido))
	topo.add_child(_bt_recolher)
	var t := Label.new()
	t.text = "Explorador"
	t.theme_type_variation = "Titulo"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(t)
	_contagem = Label.new()
	_contagem.theme_type_variation = "Secundario"
	topo.add_child(_contagem)
	v.add_child(topo)
	var corpo := VBoxContainer.new()
	corpo.add_theme_constant_override("separation", CMTema.px(8))
	corpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(corpo)
	_corpo = corpo
	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar"
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t): atualizar())
	corpo.add_child(_busca)
	var rol := ScrollContainer.new()
	rol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rol.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	corpo.add_child(rol)
	_rol = rol
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", CMTema.px(1))
	rol.add_child(_lista)
	# Soltar no vazio da lista tira de dentro do grupo.
	_lista.set_drag_forwarding(Callable(), func(_p, d): return _pode_soltar(d, ""), func(_p, d): _soltar(d, ""))
	# Borda direita: arrastar muda a largura.
	var borda := Control.new()
	borda.name = "Borda"
	borda.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	borda.gui_input.connect(_arrastar_borda)
	add_child(borda)
	_borda = borda
	_aplicar_recolhido()


## O explorador é um container: ele estica todo filho para cobrir o painel inteiro e ignora
## âncoras. Sem este ajuste a alça de largura virava uma camada sobre a lista e os botões
## (comendo os cliques). Depois da arrumação normal, encolhe a alça para uma faixa na borda direita.
func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN and _borda != null:
		var f: float = CMTema.px(5.0)
		fit_child_in_rect(_borda, Rect2(size.x - f, 0.0, f + float(CMTema.px(3.0)), size.y))


func _arrastar_borda(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		definir_largura(custom_minimum_size.x / CMTema.escala + e.relative.x / CMTema.escala)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		_guardar()


## Largura em pixels lógicos (sem a escala da interface), entre LARGURA_MIN e LARGURA_MAX.
func definir_largura(l: float) -> void:
	custom_minimum_size.x = CMTema.px(clampf(l, LARGURA_MIN, LARGURA_MAX))
	size.x = custom_minimum_size.x
	mudou_tamanho.emit()


func definir_recolhido(v: bool) -> void:
	recolhido = v
	_aplicar_recolhido()
	_guardar()
	mudou_tamanho.emit()


func _aplicar_recolhido() -> void:
	_corpo.visible = not recolhido
	_bt_recolher.rotation_degrees = -90.0 if recolhido else 0.0
	_bt_recolher.pivot_offset = _bt_recolher.custom_minimum_size * 0.5
	_bt_recolher.tooltip_text = "Abrir o explorador" if recolhido else "Recolher o explorador"


func _guardar() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG)
	cfg.set_value("explorador", "largura", custom_minimum_size.x / CMTema.escala)
	cfg.set_value("explorador", "recolhido", recolhido)
	cfg.save(CONFIG)


## Nome mostrado de um objeto: a etiqueta, se tiver; senão o tipo e o id.
static func nome_de(cmd: CMComandos, id: String) -> String:
	var o := cmd.mapa.achar(id)
	var et := str(o.get("etiqueta", ""))
	match cmd.mapa.tipo_de(id):
		"blocos":
			var base: String = CMFormas.NOMES.get(str(o.get("forma", "caixa")), "Bloco")
			if typeof(o.get("modelo")) == TYPE_DICTIONARY:
				base = CMPainelModelos._nome(str(o["modelo"].get("cena", "")))
			return et if et != "" else "%s  %s" % [base, id]
		"tracos":
			return et if et != "" else "Traço  %s" % id
		"grupos":
			return et if et != "" else "Grupo  %s" % id
		"pinceladas":
			return "%s  ·  %d props" % [et if et != "" else "Props", o["instancias"].size()]
		"esculturas":
			return "%s  ·  %d vértices" % [et if et != "" else "Terreno", o["v"].size() / 3]
		"ativadores":
			var nome: String
			if o.get("preset") == "objeto":
				nome = "Ativador: " + CMPresets.nome_gatilhos(Array(o.get("gatilhos", [])))
			else:
				nome = CMPresets.ATIVADORES.get(str(o.get("preset", "")), {}).get("nome", "Ativador")
			return et if et != "" else "%s  %s" % [nome, id]
		"ouvintes":
			var nome: String = "Ouvinte: " + str(CMPresets.OUVINTES.get(str(o.get("preset", "")), {}).get("nome", ""))
			return et if et != "" else nome
	return id


static func icone_de(cmd: CMComandos, id: String) -> String:
	match cmd.mapa.tipo_de(id):
		"blocos":
			return "modelo" if typeof(cmd.mapa.achar(id).get("modelo")) == TYPE_DICTIONARY else "bloco"
		"tracos":
			return "traco"
		"grupos":
			return "pasta"
		"pinceladas":
			return "cubo_cheio"
		"esculturas":
			return "terreno"
		"ativadores":
			return "ativador"
		"ouvintes":
			return "ouvinte"
	return "cubo_cheio"


var _assinatura := ""


func atualizar() -> void:
	if cmd == null:
		return
	var filtro := _busca.text.strip_edges().to_lower()
	var raizes: Array = []
	for lista in ["grupos", "blocos", "tracos", "pinceladas", "esculturas"]:
		for o in cmd.mapa.lista(lista):
			var pai := str(o.get("pai", ""))
			if pai == "" or cmd.mapa.tipo_de(pai) == "":
				raizes.append(o["id"])
	for a in cmd.mapa.lista("ativadores"):
		if str(a.get("dono", "")) == "":
			raizes.append(a["id"])
	for o in cmd.mapa.lista("ouvintes"):
		if str(o.get("alvo", "")) == "":
			raizes.append(o["id"])
	# Mover, girar, mudar material… não mudam a lista: refazer as linhas a cada ação custava caro.
	var partes_a := PackedStringArray([filtro, str(_recolhidos.keys())])
	for id in cmd.com_filhos(raizes):
		partes_a.append(id + "=" + nome_de(cmd, id) + ":" + icone_de(cmd, id) + "<" + str(cmd.mapa.achar(id).get("pai", "")))
		if cmd.mapa.tipo_de(id) in ["blocos", "tracos"]:
			for c in cmd._componentes_de(id):
				partes_a.append(">" + c + "=" + nome_de(cmd, c))
	var assin := "|".join(partes_a)
	if assin == _assinatura and not _linhas.is_empty():
		# Só o esconder pode ter mudado: acerta as linhas no lugar.
		for id in _linhas:
			_marcar_escondido(id)
		marcar_selecao(selecao)
		return
	_assinatura = assin
	for c in _lista.get_children():
		c.queue_free()
	_linhas.clear()
	var n := 0
	for id in raizes:
		n += _arvore(id, 0, filtro)
	if n == 0:
		var l := Label.new()
		l.text = "Nada encontrado" if filtro != "" else "Mapa vazio. Shift+A adiciona algo."
		l.theme_type_variation = "Secundario"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lista.add_child(l)
	_contagem.text = str(raizes.size())
	marcar_selecao(selecao)
	# O painel acompanha o tamanho da lista: a altura nova só existe depois que as linhas entram.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_avisar_tamanho):
		get_tree().process_frame.connect(_avisar_tamanho, CONNECT_ONE_SHOT)


func _avisar_tamanho() -> void:
	mudou_tamanho.emit()


## Altura que o painel pede para mostrar todas as linhas, até `alto` (dali em diante a lista rola):
## o explorador não fica esticado e vazio até a barra de baixo num mapa pequeno.
func altura_para(alto: float) -> float:
	var fixo := get_combined_minimum_size().y   # título, busca e margens (a rolagem não pede altura)
	var linhas := _lista.get_combined_minimum_size().y
	return clampf(fixo + linhas + CMTema.px(6), minf(CMTema.px(140), alto), alto)


## Põe a linha de `id`, os componentes e os filhos (recuados). Devolve quantas linhas de objeto pôs.
func _arvore(id: String, nivel: int, filtro: String) -> int:
	var comps: Array = cmd._componentes_de(id) if cmd.mapa.tipo_de(id) in ["blocos", "tracos"] else []
	var filhos: Array = cmd.filhos_de(id)
	var bate: bool = filtro == "" or nome_de(cmd, id).to_lower().contains(filtro) or id.to_lower().contains(filtro)
	var comps_batem: Array = comps.filter(func(c): return filtro == "" or nome_de(cmd, c).to_lower().contains(filtro))
	var desc_batem := filtro != "" and cmd.com_filhos(filhos).any(func(x): return nome_de(cmd, x).to_lower().contains(filtro))
	if not bate and comps_batem.is_empty() and not desc_batem:
		return 0
	_lista.add_child(_linha(id, nivel, not filhos.is_empty()))
	var n := 1
	if _recolhidos.has(id) and filtro == "":
		return n
	for c in (comps if bate else comps_batem):
		_lista.add_child(_linha(c, nivel + 1))
	for f in filhos:
		n += _arvore(f, nivel + 1, filtro)
	return n


func _linha(id: String, nivel: int, tem_filhos: bool = false) -> Control:
	var b := Button.new()
	b.name = id
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = CMTema.px(Vector2(0, 26))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.text = nome_de(cmd, id)
	b.tooltip_text = "%s · clique seleciona, Ctrl soma, duplo clique renomeia, F enquadra" % id
	var esq: float = CMTema.px(44 + nivel * 16)
	var normal := StyleBoxEmpty.new()
	normal.content_margin_left = esq
	normal.content_margin_right = CMTema.px(30)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var hover := CMTema.caixa(CMTema.ELEVADO, Color.TRANSPARENT, 6, Vector4(esq, 0, CMTema.px(30), 0) / CMTema.escala)
	b.add_theme_stylebox_override("hover", hover)
	# Escolhida: fundo no destaque com a barra de 2 px à esquerda (como o Outliner do Blender 4).
	var marcado := CMTema.linha_selecionada(Vector4(esq, 0, CMTema.px(30), 0) / CMTema.escala)
	b.add_theme_stylebox_override("pressed", marcado)
	b.add_theme_stylebox_override("hover_pressed", marcado)
	var componente := cmd.mapa.tipo_de(id) in ["ativadores", "ouvintes"] and nivel > 0
	if componente:
		b.add_theme_color_override("font_color", CMTema.TEXTO_2)
	if tem_filhos:
		# Seta: recolhe ou abre os filhos desta linha.
		var seta := Button.new()
		seta.flat = true
		seta.focus_mode = Control.FOCUS_NONE
		seta.custom_minimum_size = CMTema.px(Vector2(16, 26))
		seta.position = Vector2(esq - CMTema.px(40), 0)
		seta.size = CMTema.px(Vector2(16, 26))
		seta.tooltip_text = "Abrir" if _recolhidos.has(id) else "Recolher"
		var isx := CMIcone.em(seta, "seta_baixo", 12)
		isx.cor = CMTema.TEXTO_2
		seta.pivot_offset = seta.size * 0.5
		seta.rotation_degrees = -90.0 if _recolhidos.has(id) else 0.0
		seta.name = "Seta"
		seta.pressed.connect(func():
			if _recolhidos.has(id):
				_recolhidos.erase(id)
			else:
				_recolhidos[id] = true
			atualizar())
		b.add_child(seta)
	if escondidos.has(id):
		b.modulate.a = 0.45
	var ic := CMIcone.new(icone_de(cmd, id), 15)
	ic.cor = CMTema.DESTAQUE if cmd.mapa.tipo_de(id) in ["ativadores", "ouvintes"] else CMTema.TEXTO_2
	ic.position = Vector2(esq - CMTema.px(22), CMTema.px(5.5))
	b.add_child(ic)
	if not componente:
		var olho := Button.new()
		olho.flat = true
		olho.focus_mode = Control.FOCUS_NONE
		olho.custom_minimum_size = CMTema.px(Vector2(24, 24))
		olho.tooltip_text = "Mostrar" if escondidos.has(id) else "Esconder"
		var io := CMIcone.em(olho, "olho_fechado" if escondidos.has(id) else "olho", 15)
		b.set_meta("olho", olho)
		b.set_meta("olho_icone", io)
		io.cor = CMTema.TEXTO_2
		olho.anchor_left = 1.0
		olho.anchor_right = 1.0
		olho.anchor_top = 0.0
		olho.anchor_bottom = 1.0
		olho.offset_left = -CMTema.px(28)
		olho.offset_right = -CMTema.px(2)
		olho.offset_top = 0
		olho.offset_bottom = 0
		olho.pressed.connect(func(): esconder.emit(id, not escondidos.has(id)))
		b.add_child(olho)
	b.gui_input.connect(func(e: InputEvent): _entrada_linha(id, b, e))
	if cmd.mapa.tipo_de(id) in CMComandos.ANINHAVEIS:
		b.set_drag_forwarding(func(_p): return _arrastar_linha(id, b), func(_p, d): return _pode_soltar(d, id), func(_p, d): _soltar(d, id))
	_linhas[id] = b
	return b


# --- arrastar para aninhar ---------------------------------------------------------------

func _arrastar_linha(id: String, b: Button) -> Variant:
	var ids: Array = selecao.duplicate() if selecao.has(id) else [id]
	ids = ids.filter(func(x): return cmd.mapa.tipo_de(x) in CMComandos.ANINHAVEIS)
	var previa := Label.new()
	previa.text = nome_de(cmd, id) if ids.size() == 1 else "%d objetos" % ids.size()
	previa.add_theme_stylebox_override("normal", CMTema.caixa(CMTema.ELEVADO, Color(CMTema.DESTAQUE, 0.6), 6, Vector4(8, 4, 8, 4)))
	b.set_drag_preview(previa)
	return {"cm_ids": ids}


func _pode_soltar(d: Variant, pai: String) -> bool:
	if typeof(d) != TYPE_DICTIONARY or not d.has("cm_ids"):
		return false
	if pai != "" and not (cmd.mapa.tipo_de(pai) in ["blocos", "tracos", "grupos"]):
		return false
	for x in d["cm_ids"]:
		if pai != "" and cmd.com_filhos([x]).has(pai):
			return false
	return true


func _soltar(d: Variant, pai: String) -> void:
	if _pode_soltar(d, pai):
		aninhar.emit(Array(d["cm_ids"]), pai)


func _entrada_linha(id: String, b: Button, e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.double_click:
				renomear_selecionado()
			else:
				selecionar.emit([id], e.ctrl_pressed or e.shift_pressed)
			b.accept_event()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if not selecao.has(id):
				selecionar.emit([id], false)
			menu.emit(id, b.get_global_mouse_position())
			b.accept_event()


func _marcar_escondido(id: String) -> void:
	var b: Button = _linhas[id]
	var esc := escondidos.has(id)
	b.modulate.a = 0.45 if esc else 1.0
	if b.has_meta("olho"):
		b.get_meta("olho").tooltip_text = "Mostrar" if esc else "Esconder"
		b.get_meta("olho_icone").nome = "olho_fechado" if esc else "olho"


func marcar_selecao(ids: Array) -> void:
	selecao = ids.duplicate()
	for id in _linhas:
		_linhas[id].set_pressed_no_signal(selecao.has(id))


## Renomeia o primeiro selecionado (a etiqueta do objeto), ali na linha.
func renomear_selecionado() -> void:
	if selecao.is_empty() or not _linhas.has(selecao[0]):
		return
	var id: String = selecao[0]
	var b: Button = _linhas[id]
	var campo := LineEdit.new()
	campo.text = str(cmd.mapa.achar(id).get("etiqueta", ""))
	campo.placeholder_text = nome_de(cmd, id)
	campo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	campo.offset_left = CMTema.px(26)
	b.add_child(campo)
	campo.grab_focus()
	campo.select_all()
	var feito := [false]
	var terminar := func(salvar: bool):
		if feito[0]:
			return
		feito[0] = true
		if salvar:
			renomear.emit(id, campo.text.strip_edges())
		campo.queue_free()
	campo.text_submitted.connect(func(_t): terminar.call(true))
	campo.focus_exited.connect(func(): terminar.call(true))
	campo.gui_input.connect(func(e):
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			terminar.call(false))
