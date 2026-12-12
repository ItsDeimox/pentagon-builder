@tool
class_name CMPainelAmbiente
extends PopupPanel
## Painel de ambiente, como a tela de opções de um jogo: duas abas com ícone.
## - Clima: um cartão ilustrado (low poly) por clima, o ativo destacado, e um interruptor para ligar.
## - Música: um player (anterior, tocar/pausar, próxima), o volume da música e dos sons, as categorias
##   como capas de álbum e, ao clicar numa capa, as faixas dela (a que toca, destacada).
## A tela liga `musica`, `sons`, `clima` e `definir_clima(liga, preset)`; `mudou` pede para gravar a config.

signal mudou

const CARTAO := Vector2(150, 100)
const CAPA := Vector2(96, 96)
## Largura das duas abas (três cartões de clima e o espaço entre eles): trocar de aba não muda o tamanho.
const LARGURA := 470.0
const CAPA_GRANDE := Vector2(104, 104)

var musica: CMMusica
var sons: CMSons
var clima: CMClima
var definir_clima: Callable

var aba := "clima"
var _abas := {}
var _paginas := {}
var _interruptor: Interruptor
var _cartoes_clima := {}
var _capa_atual: Arte
var _titulo_faixa: Label
var _nome_categoria: Label
var _bt_tocar: Button
var _ic_tocar: CMIcone
var _volumes := {}
var _capas := {}
var _lista_faixas: GridContainer
var _categoria_aberta := ""
var _progresso: Progresso
var _bt_ant: Button
var _bt_prox: Button
var _rol: ScrollContainer
var _vazio: Label
var _caixa_capas: HBoxContainer


func _init() -> void:
	name = "PainelAmbiente"
	transparent_bg = true
	add_theme_stylebox_override("panel", CMTema.caixa(CMTema.PAINEL, CMTema.BORDA_POPUP, 12, Vector4(14, 12, 14, 14)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(12))
	add_child(v)
	var abas := HBoxContainer.new()
	abas.add_theme_constant_override("separation", CMTema.px(6))
	v.add_child(abas)
	var grupo := ButtonGroup.new()
	for a in [["clima", "clima", "Clima"], ["musica", "nota", "Música"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "BotaoBorda"
		b.text = a[2]
		b.icon = CMIcone.textura(a[1], 18)
		b.custom_minimum_size.y = CMTema.px(34)
		var id: String = a[0]
		b.pressed.connect(func(): mostrar_aba(id))
		abas.add_child(b)
		_abas[id] = b
	_paginas["clima"] = _montar_clima()
	_paginas["musica"] = _montar_musica()
	for k in _paginas:
		_paginas[k].custom_minimum_size.x = CMTema.px(LARGURA)
		v.add_child(_paginas[k])


## Abre na aba pedida, no centro da janela (como a tela de opções de um jogo).
func abrir(qual: String) -> void:
	mostrar_aba(qual)
	atualizar()
	popup_centered()
	_centrar()


func mostrar_aba(qual: String) -> void:
	aba = qual
	for k in _paginas:
		_paginas[k].visible = k == qual
		_abas[k].set_pressed_no_signal(k == qual)
	reset_size()
	if visible:
		_centrar()


## Trocar de aba muda o tamanho: volta ao centro de quem o abriu.
func _centrar() -> void:
	reset_size()
	var r: Rect2i
	if is_embedded():
		r = Rect2i(Vector2i.ZERO, Vector2i(get_parent().get_viewport().get_visible_rect().size))
	else:
		var pai := get_parent().get_window() if get_parent() else null
		if pai == null:
			return
		r = Rect2i(pai.position, pai.size)
	position = r.position + (r.size - size) / 2


## Põe tudo no estado atual (clima, faixa, volumes), sem disparar nada.
func atualizar() -> void:
	if clima:
		_interruptor.definir(clima.ligado, false)
		for p in _cartoes_clima:
			(_cartoes_clima[p] as Cartao).definir(p == clima.preset, clima.ligado)
	if musica:
		if _categoria_aberta == "" or not _existe_categoria(_categoria_aberta):
			_categoria_aberta = musica.estilo
		var e := _estilo(musica.estilo)
		if _capa_atual.id != musica.estilo:
			_capa_atual.id = musica.estilo
			_capa_atual.redesenhar()
		# Sem faixas (alguém apagou a pasta): o título diz, e os controles ficam apagados em vez de mudos.
		var sem := musica.faixas.is_empty()
		_titulo_faixa.text = "Sem faixas" if sem else musica.titulo_atual()
		for b in [_bt_ant, _bt_tocar, _bt_prox]:
			b.disabled = sem
			b.modulate.a = 0.4 if sem else 1.0
		_nome_categoria.text = str(e.get("nome", ""))
		var tocando := musica.ligado and musica.tocando
		_ic_tocar.nome = "pausar" if tocando else "tocar"
		_bt_tocar.tooltip_text = "Pausar" if tocando else "Tocar"
		for id in _capas:
			(_capas[id] as Cartao).definir(id == _categoria_aberta, true)
		_preencher_faixas()
		_mostrar_volume("musica", musica.volume)
	if sons:
		_mostrar_volume("sons", sons.volume if sons.ligado else 0.0)


# --- Clima --------------------------------------------------------------------------

func _montar_clima() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(12))
	var topo := HBoxContainer.new()
	var t := Label.new()
	t.text = "Clima do jogo"
	t.theme_type_variation = "Titulo"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(t)
	_interruptor = Interruptor.new()
	_interruptor.tooltip_text = "Liga e desliga o clima"
	_interruptor.mudou.connect(func(on: bool):
		if definir_clima.is_valid():
			definir_clima.call(on, "")
		atualizar())
	topo.add_child(_interruptor)
	v.add_child(topo)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(10))
	v.add_child(h)
	for p in CMClima.PRESETS:
		var preset: Dictionary = CMClima.PRESETS[p]
		var nome := str(preset["nome"]).get_slice(" ", 0)
		var c := Cartao.new(CMTema.px(CARTAO), nome, func(ci: CanvasItem, r: Rect2): CMArteLowPoly.clima(ci, r, p, preset))
		c.tooltip_text = str(preset["nome"])
		var id: String = p
		c.pressed.connect(func():
			if definir_clima.is_valid():
				definir_clima.call(true, id)
			atualizar())
		h.add_child(c)
		_cartoes_clima[p] = c
	return v


# --- Música -------------------------------------------------------------------------

func _montar_musica() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(12))
	var topo := HBoxContainer.new()
	topo.add_theme_constant_override("separation", CMTema.px(14))
	v.add_child(topo)
	var moldura := _moldura(CMTema.px(CAPA_GRANDE))
	_capa_atual = Arte.new(func(ci: CanvasItem, r: Rect2): CMArteLowPoly.capa(ci, r, _capa_atual.id))
	moldura.add_child(_capa_atual)
	topo.add_child(moldura)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", CMTema.px(4))
	topo.add_child(col)
	_titulo_faixa = Label.new()
	_titulo_faixa.theme_type_variation = "Titulo"
	_titulo_faixa.clip_text = true
	col.add_child(_titulo_faixa)
	_nome_categoria = Label.new()
	_nome_categoria.theme_type_variation = "Secundario"
	col.add_child(_nome_categoria)
	var ctr := HBoxContainer.new()
	ctr.add_theme_constant_override("separation", CMTema.px(10))
	ctr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctr.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_child(ctr)
	_bt_ant = _botao_redondo("anterior", "Faixa anterior", 36, false, _anterior)
	ctr.add_child(_bt_ant)
	_bt_tocar = _botao_redondo("tocar", "Tocar", 48, true, _alternar_tocar)
	_ic_tocar = _bt_tocar.get_node("Icone")
	ctr.add_child(_bt_tocar)
	_bt_prox = _botao_redondo("proxima", "Próxima faixa", 36, false, _proxima)
	ctr.add_child(_bt_prox)
	_progresso = Progresso.new()
	col.add_child(_progresso)
	for chave in ["musica", "sons"]:
		v.add_child(_linha_volume(chave))
	_caixa_capas = HBoxContainer.new()
	_caixa_capas.add_theme_constant_override("separation", CMTema.px(10))
	v.add_child(_caixa_capas)
	var rol := ScrollContainer.new()
	rol.custom_minimum_size = CMTema.px(Vector2(0, 168))   # cinco linhas de duas faixas
	rol.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(rol)
	_lista_faixas = GridContainer.new()
	_lista_faixas.columns = 2
	_lista_faixas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista_faixas.add_theme_constant_override("h_separation", CMTema.px(6))
	_lista_faixas.add_theme_constant_override("v_separation", CMTema.px(2))
	rol.add_child(_lista_faixas)
	_rol = rol
	_vazio = Label.new()
	_vazio.text = "Nenhuma faixa nesta categoria."
	_vazio.theme_type_variation = "Secundario"
	_vazio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vazio.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vazio.custom_minimum_size = CMTema.px(Vector2(0, 168))   # o mesmo lugar da lista: o painel não pula
	_vazio.visible = false
	v.add_child(_vazio)
	return v


## As capas vêm da música (categorias()), por isso só depois que a tela liga `musica`.
func _ready() -> void:
	_montar_capas()
	if musica:
		musica.faixa_mudou.connect(func(_c, _i, _t): _se_aberto())
		musica.estado_mudou.connect(func(_t): _se_aberto())
	visibility_changed.connect(func(): set_process(visible))
	set_process(false)
	atualizar()


func _se_aberto() -> void:
	if visible:
		atualizar()


## Barra de progresso da faixa (só enquanto o painel está aberto).
func _process(_dt: float) -> void:
	if musica and _progresso and _progresso.is_visible_in_tree():
		var d := musica.duracao()
		_progresso.definir(musica.posicao() / d if d > 0.0 else 0.0)


func _montar_capas() -> void:
	if _caixa_capas == null:
		return
	for c in _caixa_capas.get_children():
		c.queue_free()
	_capas.clear()
	if musica == null:
		return
	for e in musica.categorias():
		var id := str(e["id"])
		var c := Cartao.new(CMTema.px(CAPA), str(e["nome"]), func(ci: CanvasItem, r: Rect2): CMArteLowPoly.capa(ci, r, id))
		c.name = "Capa_" + id
		if e["em_breve"]:
			c.em_breve = true
			c.tooltip_text = "Em breve"
			c.disabled = true
		else:
			c.tooltip_text = "Ver as faixas"
			c.pressed.connect(func():
				_categoria_aberta = id
				atualizar())
			_capas[id] = c
		_caixa_capas.add_child(c)


func _existe_categoria(id: String) -> bool:
	return musica != null and not _estilo(id).is_empty()


func _estilo(id: String) -> Dictionary:
	if musica == null:
		return {}
	for e in musica.estilos:
		if str(e.get("id", "")) == id:
			return e
	return {}


## Lista de faixas da capa aberta: refeita só quando a capa muda; depois, só o destaque acompanha.
var _faixas_de := ""


func _preencher_faixas() -> void:
	var e := _estilo(_categoria_aberta)
	var lista: Array = e.get("faixas", []) if not e.is_empty() else []
	_rol.visible = not lista.is_empty()
	_vazio.visible = lista.is_empty()
	if _faixas_de != _categoria_aberta or _lista_faixas.get_child_count() != lista.size():
		_faixas_de = _categoria_aberta
		for c in _lista_faixas.get_children():
			_lista_faixas.remove_child(c)
			c.queue_free()
		for i in lista.size():
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text = "%02d   %s" % [i + 1, str(lista[i][1])]
			b.custom_minimum_size = CMTema.px(Vector2(0, 32))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.clip_text = true
			b.add_theme_constant_override("h_separation", CMTema.px(10))
			var n: int = i
			var cat := _categoria_aberta
			b.pressed.connect(func(): _tocar_faixa(cat, n))
			b.name = "Faixa_%d" % i
			b.set_meta("faixa", i)
			_lista_faixas.add_child(b)
	for b in _lista_faixas.get_children():
		var i: int = b.get_meta("faixa")
		var atual: bool = musica.ligado and musica.estilo == _categoria_aberta and musica.faixa == i
		b.set_meta("atual", atual)
		var pad := Vector4(10, 4, 10, 4)
		var nada := Color(0, 0, 0, 0)
		var normal := CMTema.caixa(Color(CMTema.DESTAQUE, 0.2), Color(CMTema.DESTAQUE, 0.55), 8, pad) if atual else CMTema.caixa(nada, nada, 8, pad)
		var em_cima := normal if atual else CMTema.caixa(Color(1, 1, 1, 0.06), nada, 8, pad)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", em_cima)
		b.add_theme_stylebox_override("pressed", em_cima)
		b.add_theme_stylebox_override("hover_pressed", em_cima)
		for st in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(st, Color.WHITE if atual else CMTema.TEXTO)
		b.icon = CMIcone.textura("som" if atual else "tocar", 14, CMTema.DESTAQUE if atual else CMTema.TEXTO_2)


func _botao_redondo(icone: String, dica: String, lado: float, principal: bool, acao: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = dica
	b.custom_minimum_size = CMTema.px(Vector2(lado, lado))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var r := int(CMTema.px(lado * 0.5))
	var base := CMTema.DESTAQUE if principal else CMTema.ELEVADO
	b.add_theme_stylebox_override("normal", CMTema.caixa(base, Color(0, 0, 0, 0), r, Vector4.ZERO))
	b.add_theme_stylebox_override("hover", CMTema.caixa(base.lightened(0.12), Color(0, 0, 0, 0), r, Vector4.ZERO))
	b.add_theme_stylebox_override("pressed", CMTema.caixa(base.darkened(0.12), Color(0, 0, 0, 0), r, Vector4.ZERO))
	var ic := CMIcone.em(b, icone, lado * 0.42)
	ic.name = "Icone"
	ic.cor = CMTema.FUNDO if principal else CMTema.TEXTO
	b.pressed.connect(acao)
	return b


func _linha_volume(chave: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(8))
	var ic := CMIcone.new("nota" if chave == "musica" else "som", 18)
	ic.custom_minimum_size = CMTema.px(Vector2(28, 28))
	ic.cor = CMTema.TEXTO_2
	ic.tooltip_text = "Música" if chave == "musica" else "Sons da interface"
	ic.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(ic)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.tooltip_text = "Volume da música" if chave == "musica" else "Volume dos sons"
	s.value_changed.connect(_mover_volume.bind(chave))
	h.add_child(s)
	var val := Label.new()
	val.custom_minimum_size.x = CMTema.px(40)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.theme_type_variation = "Secundario"
	h.add_child(val)
	_volumes[chave] = {"icone": ic, "slider": s, "valor": val}
	return h


## Volume no zero é o mudo (sem botão à parte): o ícone vira "mudo".
func _mostrar_volume(chave: String, vol: float) -> void:
	var l: Dictionary = _volumes[chave]
	(l["slider"] as HSlider).set_value_no_signal(roundf(vol * 100.0))
	(l["valor"] as Label).text = "%d%%" % roundi(vol * 100.0)
	(l["icone"] as CMIcone).nome = ("nota" if chave == "musica" else "som") if vol > 0.004 else "mudo"


func _mover_volume(v: float, chave: String) -> void:
	if chave == "musica":
		musica.definir_volume(v / 100.0)
	else:
		sons.volume = v / 100.0
		sons.ligado = v > 0.0
		sons.tocar("selecionar")   # uma amostra do volume novo
	atualizar()
	mudou.emit()


## Tocar/pausar é o único controle de ligar: desligada, começa a tocar; tocando, pausa; pausada, continua.
func _alternar_tocar() -> void:
	musica.alternar_tocar()
	atualizar()
	mudou.emit()


func _proxima() -> void:
	if not musica.ligado:
		musica.definir(true)
	else:
		musica.proxima()
	atualizar()


func _anterior() -> void:
	musica.anterior()
	atualizar()


func _tocar_faixa(categoria: String, i: int) -> void:
	musica.tocar_faixa_de(categoria, i)
	atualizar()


static func _moldura(tam: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = tam
	p.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", CMTema.caixa(Color.WHITE, Color(0, 0, 0, 0), int(CMTema.px(10)), Vector4.ZERO))
	return p


## Desenho low poly dentro de uma moldura arredondada, sem serrilhado: pintado uma vez num SubViewport
## com o dobro da resolução e MSAA 4× (as bordas dos triângulos suavizadas e as vizinhas sem fresta) e
## mostrado reduzido com filtro linear. Só é pintado de novo quando muda de tamanho ou de desenho.
class Arte extends Control:
	const ESCALA := 2
	var desenhar: Callable
	var id := ""
	var _vp: SubViewport
	var _pintor: Control

	func _init(d: Callable) -> void:
		desenhar = d
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_vp = SubViewport.new()
		_vp.disable_3d = true
		_vp.transparent_bg = false
		_vp.msaa_2d = Viewport.MSAA_4X
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_vp)
		_pintor = Control.new()
		_pintor.draw.connect(func():
			if desenhar.is_valid():
				desenhar.call(_pintor, Rect2(Vector2.ZERO, _pintor.size)))
		_vp.add_child(_pintor)
		resized.connect(redesenhar)

	func redesenhar() -> void:
		var tam := Vector2i((size * ESCALA).ceil())
		if tam.x < 2 or tam.y < 2:
			return
		_vp.size = tam
		_pintor.size = Vector2(tam)
		_pintor.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		queue_redraw()

	var _visto := false

	func _draw() -> void:
		# Na primeira vez que aparece de verdade, pinta de novo: se o painel estava fechado quando o
		# tamanho chegou, a primeira pintura pode ter saído sem o desenho (só o fundo cinza).
		if not _visto:
			_visto = true
			redesenhar.call_deferred()
		draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, size), false)


## Cartão de jogo: a ilustração com cantos redondos e o nome curto embaixo. O ativo ganha a borda do
## destaque; passar o mouse levanta um pouco; desligado (clima apagado) fica sem cor.
class Cartao extends Button:
	var ativo := false
	var aceso := true
	var em_breve := false
	var _arte: Arte
	var _moldura: PanelContainer
	var _nome: Label

	func _init(tam: Vector2, nome: String, d: Callable) -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		var vazio := StyleBoxEmpty.new()
		for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(s, vazio)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", CMTema.px(6))
		add_child(v)
		_moldura = CMPainelAmbiente._moldura(tam)
		_arte = Arte.new(d)
		_moldura.add_child(_arte)
		v.add_child(_moldura)
		_nome = Label.new()
		_nome.text = nome
		_nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_nome.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(_nome)
		custom_minimum_size = tam + Vector2(0, CMTema.px(28))
		mouse_entered.connect(func(): _levantar(true))
		mouse_exited.connect(func(): _levantar(false))

	func _ready() -> void:
		_aplicar()

	func definir(e_ativo: bool, e_aceso: bool) -> void:
		ativo = e_ativo
		aceso = e_aceso
		_aplicar()

	func _aplicar() -> void:
		if _nome == null:
			return
		_nome.add_theme_color_override("font_color", Color.WHITE if ativo else CMTema.TEXTO_2)
		_moldura.self_modulate = Color.WHITE
		modulate = Color(1, 1, 1, 0.55) if em_breve else (Color.WHITE if aceso else Color(0.62, 0.62, 0.68))
		queue_redraw()

	func _levantar(sim: bool) -> void:
		if disabled:
			return
		var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_moldura, "position:y", -CMTema.px(3.0) if sim else 0.0, 0.12)

	func _draw() -> void:
		if ativo and _moldura:
			# Um anel só, 3 px fora da moldura, com o raio dela + 3 (concêntrico: a folga é igual em volta).
			var folga: float = CMTema.px(3.0)
			var r := Rect2(_moldura.position, _moldura.size).grow(folga)
			var sb := StyleBoxFlat.new()
			sb.draw_center = false
			sb.border_color = CMTema.DESTAQUE
			sb.set_border_width_all(maxi(2, roundi(CMTema.px(2.0))))
			sb.set_corner_radius_all(roundi(CMTema.px(10.0) + folga))
			sb.corner_detail = 16
			sb.anti_aliasing = true
			sb.anti_aliasing_size = 0.75
			draw_style_box(sb, r)
		if em_breve and _moldura:
			var t := "em breve"
			var f := get_theme_font("font", "Label")
			var fs := int(CMTema.px(11))
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var c := _moldura.position + _moldura.size * 0.5
			draw_style_box(CMTema.caixa(Color(0, 0, 0, 0.7), Color(0, 0, 0, 0), int(CMTema.px(8)), Vector4.ZERO), Rect2(c - Vector2(w * 0.5 + CMTema.px(8), CMTema.px(11)), Vector2(w + CMTema.px(16), CMTema.px(22))))
			draw_string(f, c + Vector2(-w * 0.5, CMTema.px(4)), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Interruptor de jogo: pílula que acende na cor do destaque, bolinha que desliza.
class Interruptor extends Control:
	signal mudou(ligado: bool)
	var ligado := false
	var _t := 0.0
	var _tw: Tween

	func _init() -> void:
		custom_minimum_size = CMTema.px(Vector2(48, 26))
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func definir(v: bool, animar := true) -> void:
		ligado = v
		if _tw and _tw.is_valid():
			_tw.kill()
		if animar and is_inside_tree():
			_tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_tw.tween_method(func(x): _t = x; queue_redraw(), _t, 1.0 if v else 0.0, 0.22)
		else:
			_t = 1.0 if v else 0.0
			queue_redraw()

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			definir(not ligado)
			mudou.emit(ligado)
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var raio := int(r.size.y * 0.5)
		var fundo := Color("4a4d55").lerp(CMTema.DESTAQUE, clampf(_t, 0.0, 1.0))
		draw_style_box(CMTema.caixa(fundo, Color(0, 0, 0, 0), raio, Vector4.ZERO), r)
		var m := r.size.y * 0.5
		var x := lerpf(m, r.size.x - m, _t)
		draw_circle(Vector2(x, m + 1.0), m - CMTema.px(3.0), Color(0, 0, 0, 0.25), true, -1.0, true)
		draw_circle(Vector2(x, m), m - CMTema.px(3.0), Color.WHITE, true, -1.0, true)


## Barrinha fina do quanto da faixa já tocou.
class Progresso extends Control:
	var valor := 0.0

	func _init() -> void:
		custom_minimum_size = CMTema.px(Vector2(0, 6))
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func definir(v: float) -> void:
		v = clampf(v, 0.0, 1.0)
		if absf(v - valor) > 0.0005:
			valor = v
			queue_redraw()

	func _draw() -> void:
		var r := int(size.y * 0.5)
		draw_style_box(CMTema.caixa(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), r, Vector4.ZERO), Rect2(Vector2.ZERO, size))
		if valor > 0.0:
			draw_style_box(CMTema.caixa(CMTema.DESTAQUE, Color(0, 0, 0, 0), r, Vector4.ZERO), Rect2(Vector2.ZERO, Vector2(maxf(size.y, size.x * valor), size.y)))
