@tool
class_name CMMenuDeslizante
extends Control
## Fundo de destaque que desliza de um item para outro nos menus flutuantes (igual ao das barras).
## Fica como filho do PopupMenu, por cima dos itens e com pouca opacidade; o destaque padrão do
## menu é desligado. Segue o item "em foco" do menu, então vale para mouse e teclado.

const OPACIDADE := 0.24

var menu: PopupMenu
var _linhas := {}        # índice do item -> [y0, y1]
var _alvo := Rect2()
var _atual := Rect2()
var _tween: Tween
var _ultimo := -2
var _montado_com := ""


## Liga o fundo deslizante a um menu (uma vez só).
static func aplicar(m: PopupMenu) -> void:
	if m.has_meta("cm_deslizante"):
		return
	m.set_meta("cm_deslizante", true)
	m.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	var o := CMMenuDeslizante.new()
	o.menu = m
	m.add_child(o)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	show_behind_parent = false
	z_index = 1


func _ready() -> void:
	menu.about_to_popup.connect(_reiniciar)
	menu.popup_hide.connect(_reiniciar)
	set_process(true)


func _reiniciar() -> void:
	# Fechar o menu fecha também os submenus abertos: senão a janela do submenu fica na tela
	# como um retângulo cinza em branco.
	if menu != null and not menu.visible:
		for c in menu.get_children():
			if c is PopupMenu and c.visible:
				c.hide()
	_ultimo = -2
	_montado_com = ""
	_atual = Rect2()
	_alvo = Rect2()
	queue_redraw()


## Mede a faixa vertical de cada item como o PopupMenu da Godot (PopupMenu::_draw_items e
## _get_item_height): o primeiro item começa meia separação abaixo do topo da moldura; cada item tem a
## altura do maior entre texto, ícone e, se for de marcar, a caixinha ou o rádio; entre eles, a
## separação inteira. O destaque cobre a linha mais meia separação em cima e embaixo, como o hover.
func _medir() -> void:
	_linhas.clear()
	var panel := menu.get_theme_stylebox("panel", "PopupMenu")
	var fonte := menu.get_theme_font("font", "PopupMenu")
	var tam_fonte := menu.get_theme_font_size("font_size", "PopupMenu")
	var sep_v: float = menu.get_theme_constant("v_separation", "PopupMenu")
	var sep_altura := 1.0
	for nome in ["separator", "labeled_separator_left", "labeled_separator_right"]:
		sep_altura = maxf(sep_altura, menu.get_theme_stylebox(nome, "PopupMenu").get_minimum_size().y)
	var marca := 0.0
	for nome in ["checked", "unchecked", "radio_checked", "radio_unchecked"]:
		var t := menu.get_theme_icon(nome, "PopupMenu")
		if t:
			marca = maxf(marca, float(t.get_height()))
	var altura_texto: float = fonte.get_height(tam_fonte)
	var y: float = panel.get_offset().y
	for i in menu.item_count:
		y += sep_v if i > 0 else sep_v * 0.5
		var h: float
		if menu.is_item_separator(i):
			h = maxf(sep_altura, altura_texto if menu.get_item_text(i) != "" else 0.0)
		else:
			h = altura_texto
			var ic := menu.get_item_icon(i)
			if ic:
				var mx := menu.get_item_icon_max_width(i)
				h = maxf(h, float(ic.get_height()) * (minf(float(mx), float(ic.get_width())) / maxf(float(ic.get_width()), 1.0) if mx > 0 else 1.0))
			if menu.is_item_checkable(i) or menu.is_item_radio_checkable(i):
				h = maxf(h, marca)
		_linhas[i] = [y - sep_v * 0.5, y + h + sep_v * 0.5]
		y += h
	_montado_com = "%d|%s" % [menu.item_count, menu.size]


func _process(_d: float) -> void:
	if menu == null or not menu.visible:
		return
	var chave := "%d|%s" % [menu.item_count, menu.size]
	if chave != _montado_com:
		_medir()
	var i: int = menu.get_focused_item()
	if i == _ultimo:
		return
	_ultimo = i
	if i < 0 or not _linhas.has(i) or menu.is_item_separator(i) or menu.is_item_disabled(i):
		_ir_para(Rect2(), true)
		return
	var folga := 0.0
	var margem: float = CMTema.px(4)
	var y0: float = _linhas[i][0] - folga
	var y1: float = _linhas[i][1] + folga
	_ir_para(Rect2(margem, y0, menu.size.x - margem * 2.0, y1 - y0), false)


func _ir_para(r: Rect2, sumir: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	if sumir:
		_alvo = Rect2()
		_tween = create_tween()
		_tween.tween_method(_definir_opacidade, modulate.a, 0.0, 0.1)
		return
	if _alvo.size == Vector2.ZERO or modulate.a < 0.05:
		_atual = r   # aparece no lugar, sem vir de longe
	_alvo = r
	modulate.a = maxf(modulate.a, 0.0)
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_definir_retangulo, _atual, r, 0.14)
	_tween.tween_method(_definir_opacidade, modulate.a, 1.0, 0.08)


func _definir_retangulo(r: Rect2) -> void:
	_atual = r
	queue_redraw()


func _definir_opacidade(a: float) -> void:
	modulate.a = a
	queue_redraw()


func _draw() -> void:
	if _atual.size == Vector2.ZERO:
		return
	var sb := CMTema.caixa(Color(CMTema.DESTAQUE, OPACIDADE), Color(0, 0, 0, 0), 5, Vector4.ZERO)
	draw_style_box(sb, _atual)
