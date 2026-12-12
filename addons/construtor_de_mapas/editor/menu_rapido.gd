@tool
class_name CMMenuRapido
extends Control
## Menu de contexto desenhado dentro da tela (X, M, botão direito), no lugar do PopupMenu: a janela nativa do
## popup no editor não tem transparência, então os cantos saíam quadrados. Aqui o painel é o CMTema.caixa de
## sempre, de canto redondo, e cada item mostra a letra de atalho em negrito, um pouco maior e com pontilhado
## embaixo: com o menu aberto, apertar a letra escolhe o item.
##
## A API imita a do PopupMenu (add_item, add_separator, add_submenu_node_item, set_item_icon, set_item_shortcut,
## item_count, get_item_text, get_item_id, id_pressed, about_to_popup, popup_hide; hide() fecha), para quem já monta o
## menu não mudar. "&" no texto marca a letra ("&Faces", "Dissolver a&restas"); sem "&", um atalho de uma tecla
## só (E, I, F…) que apareça no nome vira a letra. Submenus: um PopupMenu filho (add_submenu_node_item) é lido
## e mostrado do mesmo jeito, ao lado, e escolher nele emite o id_pressed dele.

signal id_pressed(id: int)
signal about_to_popup
signal popup_hide

const LARGURA_MIN := 150.0

## {texto, letra (índice no texto ou -1), tecla (Key da letra), id, icone: Texture2D, atalho: Shortcut,
## sub: PopupMenu, separador: bool, rotulo: String}
var _itens: Array = []
var item_count: int:
	get:
		return _itens.size()

var _painel: Panel            # o menu principal
var _sub: Panel               # o submenu aberto (ou null)
var _sub_de := -1             # item do menu principal cujo submenu está aberto
var _sub_itens: Array = []
var _hover := -1
var _hover_sub := -1
var _ponto := Vector2.ZERO
var _fonte: Font
var _negrito: FontVariation
var _tam := 14


var _foco_antes: WeakRef = null   # quem tinha o foco ao abrir (volta para ele ao fechar)

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	visible = false
	z_index = 100


# --- API do PopupMenu ----------------------------------------------------------------------------

func clear(_libera_subs: bool = false) -> void:
	_itens.clear()
	_fechar_sub()
	_hover = -1


func add_item(texto: String, id: int = -1, _accel: int = 0) -> void:
	var t := _sem_e(texto)
	_itens.append({"texto": t[0], "letra": t[1], "tecla": _tecla_de(t[0], t[1]), "id": id if id >= 0 else _itens.size()})


func add_separator(rotulo: String = "", _id: int = -1) -> void:
	_itens.append({"separador": true, "rotulo": rotulo, "texto": rotulo, "id": -1})


func add_submenu_node_item(texto: String, sub: PopupMenu, id: int = -1) -> void:
	if sub.get_parent() == null:
		add_child(sub)
	sub.visible = false
	add_item(texto, id)
	_itens[-1]["sub"] = sub


func set_item_icon(i: int, icone: Texture2D) -> void:
	_itens[i]["icone"] = icone


## O atalho mostrado à direita. Se for uma tecla só e a letra estiver no nome, ela vira a letra do item.
func set_item_shortcut(i: int, sc: Shortcut, _global: bool = false) -> void:
	var it: Dictionary = _itens[i]
	it["atalho"] = sc
	var e := _evento(sc)
	if e != null and not (e.ctrl_pressed or e.shift_pressed or e.alt_pressed):
		var letra := OS.get_keycode_string(e.keycode)
		if it["letra"] < 0 and letra.length() == 1:
			var k := _achar_letra(str(it["texto"]), letra)
			it["letra"] = k
		it["tecla"] = e.keycode


func get_item_text(i: int) -> String:
	return str(_itens[i]["texto"])


func get_item_id(i: int) -> int:
	return int(_itens[i]["id"])


func get_item_index(id: int) -> int:
	for i in _itens.size():
		if int(_itens[i]["id"]) == id:
			return i
	return -1


## A letra de atalho do item (maiúscula) ou "".
func letra_do_item(i: int) -> String:
	var it: Dictionary = _itens[i]
	return str(it["texto"])[it["letra"]].to_upper() if int(it.get("letra", -1)) >= 0 else ""


func popup(_r: Rect2i = Rect2i()) -> void:
	abrir(_ponto)


## Abre o menu com o canto em `pos` (coordenadas da tela do construtor), sem sair da tela.
func abrir(pos: Vector2) -> void:
	_ponto = pos
	if _itens.is_empty():
		return
	_preparar_fontes()
	_letras_automaticas()
	about_to_popup.emit()
	visible = true
	_hover = -1
	_fechar_sub()
	if _painel == null:
		_painel = _novo_painel(true)
	_painel.size = _tamanho(_itens)
	_painel.position = _dentro(pos, _painel.size)
	_painel.queue_redraw()
	var antes := get_viewport().gui_get_focus_owner()
	if antes != self and antes != null:
		_foco_antes = weakref(antes)
	grab_focus()


## Fecha (o hide() de sempre também serve: popup_hide sai quando o menu some).
func fechar() -> void:
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_fechar_sub()
		# Devolve o teclado a quem tinha (a vista): senão os atalhos depois do menu dependiam do mouse.
		var antes: Control = _foco_antes.get_ref() if _foco_antes else null
		_foco_antes = null
		if antes and antes.is_visible_in_tree() and (get_viewport().gui_get_focus_owner() == null or get_viewport().gui_get_focus_owner() == self):
			antes.grab_focus.call_deferred()
		popup_hide.emit()


# --- desenho -------------------------------------------------------------------------------------

func _preparar_fontes() -> void:
	_fonte = get_theme_font("font", "PopupMenu")
	_tam = get_theme_font_size("font_size", "PopupMenu")
	if _negrito == null or _negrito.base_font != _fonte:
		_negrito = FontVariation.new()
		_negrito.base_font = _fonte
		_negrito.variation_embolden = 0.9


func _altura_item() -> float:
	return _fonte.get_height(_tam) + get_theme_constant("v_separation", "PopupMenu")


func _altura_sep(it: Dictionary) -> float:
	return _px(18.0) if str(it.get("rotulo", "")) != "" else _px(9.0)


func _pad() -> Vector4:
	var sb := get_theme_stylebox("panel", "PopupMenu")
	return Vector4(sb.get_margin(SIDE_LEFT), sb.get_margin(SIDE_TOP), sb.get_margin(SIDE_RIGHT), sb.get_margin(SIDE_BOTTOM))


func _tamanho(lista: Array) -> Vector2:
	var p := _pad()
	var larg := _px(LARGURA_MIN)
	var alt := 0.0
	var ini := float(get_theme_constant("item_start_padding", "PopupMenu"))
	var fim := float(get_theme_constant("item_end_padding", "PopupMenu"))
	var tem_icone := lista.any(func(x): return x.has("icone"))
	for it in lista:
		if it.get("separador", false):
			alt += _altura_sep(it)
			continue
		var w := ini + _fonte.get_string_size(str(it["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _tam).x + _px(4.0) + fim
		if tem_icone:
			w += _px(24.0)
		var at := _texto_atalho(it)
		if at != "":
			w += _px(28.0) + _fonte.get_string_size(at, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam - 1).x
		if it.has("sub"):
			w += _px(22.0)
		larg = maxf(larg, w)
		alt += _altura_item()
	return Vector2(larg + p.x + p.z, alt + p.y + p.w)


func _dentro(pos: Vector2, tam: Vector2) -> Vector2:
	var r := pos
	if r.x + tam.x > size.x:
		r.x = maxf(0.0, size.x - tam.x)
	if r.y + tam.y > size.y:
		r.y = maxf(0.0, size.y - tam.y)
	return r


func _novo_painel(principal: bool) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "PopupMenu"))
	p.draw.connect(func(): _desenhar(p, _itens if principal else _sub_itens, _hover if principal else _hover_sub, principal))
	add_child(p)
	return p


## Retângulo de cada item (no painel), na ordem da lista.
func _retangulos(lista: Array, largura: float) -> Array:
	var p := _pad()
	var y := p.y
	var r: Array = []
	for it in lista:
		var h := _altura_sep(it) if it.get("separador", false) else _altura_item()
		r.append(Rect2(p.x, y, largura - p.x - p.z, h))
		y += h
	return r


func _desenhar(p: Panel, lista: Array, hover: int, principal: bool) -> void:
	if _fonte == null:
		return
	var rs := _retangulos(lista, p.size.x)
	var ini := float(get_theme_constant("item_start_padding", "PopupMenu"))
	var fim := float(get_theme_constant("item_end_padding", "PopupMenu"))
	var cor := get_theme_color("font_color", "PopupMenu")
	var cor_h := get_theme_color("font_hover_color", "PopupMenu")
	var cor_2 := get_theme_color("font_accelerator_color", "PopupMenu")
	var tem_icone := lista.any(func(x): return x.has("icone"))
	var asc := _fonte.get_ascent(_tam)
	for i in lista.size():
		var it: Dictionary = lista[i]
		var r: Rect2 = rs[i]
		if it.get("separador", false):
			var ym := r.position.y + r.size.y * (0.7 if str(it.get("rotulo", "")) != "" else 0.5)
			if str(it.get("rotulo", "")) != "":
				p.draw_string(_fonte, Vector2(r.position.x + ini, r.position.y + r.size.y - _px(5.0)), str(it["rotulo"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _tam - 2, get_theme_color("font_separator_color", "PopupMenu"))
			else:
				p.draw_line(Vector2(r.position.x + _px(4.0), ym), Vector2(r.end.x - _px(4.0), ym), CMTema.BORDA, 1.0)
			continue
		var sobre := i == hover or (principal and i == _sub_de)
		if sobre:
			p.draw_style_box(get_theme_stylebox("hover", "PopupMenu"), r)
		var c := cor_h if sobre else cor
		var x := r.position.x + ini
		var base := r.position.y + (r.size.y - _fonte.get_height(_tam)) * 0.5 + asc
		if tem_icone:
			if it.has("icone"):
				var ic: Texture2D = it["icone"]
				p.draw_texture(ic, Vector2(x, r.position.y + (r.size.y - ic.get_height()) * 0.5), Color(1, 1, 1, 0.9))
			x += _px(24.0)
		_texto_com_letra(p, Vector2(x, base), str(it["texto"]), int(it.get("letra", -1)), c)
		var dir := r.end.x - fim
		if it.has("sub"):
			var cy := r.position.y + r.size.y * 0.5
			var s := _px(3.5)
			p.draw_polyline(PackedVector2Array([Vector2(dir - s, cy - s * 1.4), Vector2(dir, cy), Vector2(dir - s, cy + s * 1.4)]), cor_2 if not sobre else c, 1.5, true)
			dir -= _px(18.0)
		var at := _texto_atalho(it)
		if at != "":
			var w := _fonte.get_string_size(at, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam - 1).x
			p.draw_string(_fonte, Vector2(dir - w, base), at, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam - 1, cor_2)


## O nome com a letra de atalho em negrito, um pouco maior e com pontilhado embaixo.
func _texto_com_letra(p: CanvasItem, pos: Vector2, texto: String, k: int, cor: Color) -> void:
	if k < 0 or k >= texto.length():
		p.draw_string(_fonte, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam, cor)
		return
	var antes := texto.substr(0, k)
	var letra := texto[k]
	var depois := texto.substr(k + 1)
	var x := pos.x
	p.draw_string(_fonte, Vector2(x, pos.y), antes, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam, cor)
	x += _fonte.get_string_size(antes, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam).x
	var tl := _tam + 2
	var wl := _negrito.get_string_size(letra, HORIZONTAL_ALIGNMENT_LEFT, -1, tl).x
	var cl := Color.WHITE if cor.get_luminance() > 0.5 else cor
	p.draw_string(_negrito, Vector2(x, pos.y), letra, HORIZONTAL_ALIGNMENT_LEFT, -1, tl, cl)
	# Pontilhado embaixo da letra.
	var yp := pos.y + _px(3.0)
	var d := _px(1.0)
	var xp := x + d * 0.5
	while xp < x + wl - d * 0.25:
		p.draw_rect(Rect2(xp, yp, d, d), Color(cl, 0.85))
		xp += d * 2.0
	x += wl
	p.draw_string(_fonte, Vector2(x, pos.y), depois, HORIZONTAL_ALIGNMENT_LEFT, -1, _tam, cor)


func _texto_atalho(it: Dictionary) -> String:
	var e := _evento(it.get("atalho"))
	if e == null:
		return ""
	var s := OS.get_keycode_string(e.get_keycode_with_modifiers())
	# Uma tecla só que já está marcada no nome não precisa repetir à direita.
	if not (e.ctrl_pressed or e.shift_pressed or e.alt_pressed) and int(it.get("letra", -1)) >= 0:
		return ""
	return s


## Item sem letra ganha uma: a inicial de uma palavra (ou outra letra do nome) que nenhum outro item usa.
func _letras_automaticas() -> void:
	var usadas := {}
	for it in _itens:
		if int(it.get("tecla", 0)) != 0:
			usadas[int(it["tecla"])] = true
	for it in _itens:
		if it.get("separador", false) or int(it.get("tecla", 0)) != 0:
			continue
		var t := str(it["texto"])
		var escolha := -1
		for fase in 2:
			for i in t.length():
				var c := _base(t[i].to_lower())
				if not (c >= "a" and c <= "z"):
					continue
				if fase == 0 and not (i == 0 or t[i - 1] == " "):
					continue
				var k := OS.find_keycode_from_string(c.to_upper())
				if not usadas.has(k):
					escolha = i
					break
			if escolha >= 0:
				break
		if escolha >= 0:
			it["letra"] = escolha
			it["tecla"] = _tecla_de(t, escolha)
			usadas[int(it["tecla"])] = true


static func _evento(sc) -> InputEventKey:
	if sc is Shortcut and not (sc as Shortcut).events.is_empty() and (sc as Shortcut).events[0] is InputEventKey:
		return (sc as Shortcut).events[0]
	return null


## "Dissolver a&restas" -> ["Dissolver arestas", 11].
static func _sem_e(texto: String) -> Array:
	var k := texto.find("&")
	if k < 0 or k == texto.length() - 1:
		return [texto, -1]
	return [texto.substr(0, k) + texto.substr(k + 1), k]


static func _achar_letra(texto: String, letra: String) -> int:
	# A primeira no começo de palavra, senão a primeira em qualquer lugar (sem acento conta igual).
	var t := texto.to_lower()
	var l := letra.to_lower()
	for i in t.length():
		if _base(t[i]) == l and (i == 0 or t[i - 1] == " "):
			return i
	for i in t.length():
		if _base(t[i]) == l:
			return i
	return -1


static func _base(c: String) -> String:
	var de := "áàâãéêíóôõúç"
	var para := "aaaaeeiooouc"
	var k := de.find(c)
	return para[k] if k >= 0 else c


static func _tecla_de(texto: String, k: int) -> int:
	if k < 0:
		return 0
	return OS.find_keycode_from_string(_base(texto[k].to_lower()).to_upper())


# --- uso: mouse e teclado --------------------------------------------------------------------------

func _item_em(p: Panel, lista: Array, pos: Vector2) -> int:
	if p == null or not p.visible or not Rect2(p.position, p.size).has_point(pos):
		return -1
	var rs := _retangulos(lista, p.size.x)
	for i in rs.size():
		if not lista[i].get("separador", false) and (rs[i] as Rect2).has_point(pos - p.position):
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventMouseMotion:
		var hs := _item_em(_sub, _sub_itens, e.position)
		if hs != _hover_sub:
			_hover_sub = hs
			if _sub:
				_sub.queue_redraw()
		var h := _item_em(_painel, _itens, e.position)
		if h != -1 and h != _hover:
			_hover = h
			if _itens[h].has("sub"):
				_abrir_sub(h)
			elif _sub_de != -1:
				_fechar_sub()
			_painel.queue_redraw()
		accept_event()
	elif e is InputEventMouseButton and e.pressed:
		accept_event()
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
		var hs := _item_em(_sub, _sub_itens, e.position)
		if hs >= 0:
			_escolher_sub(hs)
			return
		var h := _item_em(_painel, _itens, e.position)
		if h >= 0:
			ativar(h)
		elif not (_sub != null and _sub.visible and Rect2(_sub.position, _sub.size).has_point(e.position)) and not Rect2(_painel.position, _painel.size).has_point(e.position):
			fechar()   # clique fora fecha


func _input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k := e as InputEventKey
	match k.keycode:
		KEY_ESCAPE:
			if _sub_de != -1:
				_fechar_sub()
				_painel.queue_redraw()
			else:
				fechar()
			get_viewport().set_input_as_handled()
			return
		KEY_DOWN, KEY_UP:
			_mover_hover(1 if k.keycode == KEY_DOWN else -1)
			get_viewport().set_input_as_handled()
			return
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _sub_de != -1 and _hover_sub >= 0:
				_escolher_sub(_hover_sub)
			elif _hover >= 0:
				ativar(_hover)
			get_viewport().set_input_as_handled()
			return
		KEY_RIGHT:
			if _hover >= 0 and _itens[_hover].has("sub"):
				_abrir_sub(_hover)
				_hover_sub = 0
				_sub.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		KEY_LEFT:
			_fechar_sub()
			_painel.queue_redraw()
			get_viewport().set_input_as_handled()
			return
	var i := indice_da_tecla(k)
	if i >= 0:
		ativar(i)
		get_viewport().set_input_as_handled()


## O item que a tecla escolhe: a letra marcada (sem modificador) ou o atalho completo do item; -1 se nenhum.
func indice_da_tecla(k: InputEventKey) -> int:
	var sem_mod := not (k.ctrl_pressed or k.shift_pressed or k.alt_pressed or k.meta_pressed)
	for i in _itens.size():
		var it: Dictionary = _itens[i]
		if it.get("separador", false):
			continue
		if sem_mod and int(it.get("tecla", 0)) != 0 and int(it["tecla"]) == int(k.keycode):
			return i
		var e := _evento(it.get("atalho"))
		if e != null and e.keycode == k.keycode and e.ctrl_pressed == k.ctrl_pressed and e.shift_pressed == k.shift_pressed and e.alt_pressed == k.alt_pressed:
			return i
	return -1


func _mover_hover(passo: int) -> void:
	var lista := _sub_itens if _sub_de != -1 and _hover_sub >= 0 else _itens
	var atual := _hover_sub if lista == _sub_itens else _hover
	for n in lista.size():
		atual = posmod(atual + passo, lista.size())
		if not lista[atual].get("separador", false):
			break
	if lista == _sub_itens:
		_hover_sub = atual
		_sub.queue_redraw()
	else:
		_hover = atual
		_painel.queue_redraw()


## Escolhe o item i (como um clique): emite id_pressed e fecha; num item com submenu, abre o submenu.
func ativar(i: int) -> void:
	var it: Dictionary = _itens[i]
	if it.get("separador", false):
		return
	if it.has("sub"):
		_abrir_sub(i)
		_hover_sub = 0
		_sub.queue_redraw()
		return
	fechar()
	id_pressed.emit(int(it["id"]))


func _abrir_sub(i: int) -> void:
	if _sub_de == i and _sub != null and _sub.visible:
		return
	var pm: PopupMenu = _itens[i]["sub"]
	_sub_itens = []
	for k in pm.item_count:
		if pm.is_item_separator(k):
			_sub_itens.append({"separador": true, "rotulo": pm.get_item_text(k), "texto": pm.get_item_text(k), "id": -1})
			continue
		var t := pm.get_item_text(k)
		var item := {"texto": t, "letra": -1, "tecla": 0, "id": pm.get_item_id(k), "pm": pm}
		if pm.get_item_icon(k) != null:
			item["icone"] = pm.get_item_icon(k)
		if pm.is_item_checked(k):
			item["texto"] = "• " + t
		_sub_itens.append(item)
	_sub_de = i
	_hover_sub = -1
	if _sub == null:
		_sub = _novo_painel(false)
	_sub.visible = true
	_sub.size = _tamanho(_sub_itens)
	var rs := _retangulos(_itens, _painel.size.x)
	var r: Rect2 = rs[i]
	var pos := _painel.position + Vector2(_painel.size.x - _px(4.0), r.position.y - _pad().y)
	if pos.x + _sub.size.x > size.x:
		pos.x = _painel.position.x - _sub.size.x + _px(4.0)
	_sub.position = _dentro(pos, _sub.size)
	_sub.queue_redraw()
	_painel.queue_redraw()


func _escolher_sub(k: int) -> void:
	var it: Dictionary = _sub_itens[k]
	if it.get("separador", false):
		return
	var pm: PopupMenu = it["pm"]
	fechar()
	pm.id_pressed.emit(int(it["id"]))


func _fechar_sub() -> void:
	_sub_de = -1
	_hover_sub = -1
	if _sub != null:
		_sub.visible = false


static func _px(v: float) -> float:
	return float(CMTema.px(v))
