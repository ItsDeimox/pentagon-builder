@tool
class_name CMPainelModelos
extends PanelContainer
## Biblioteca: Primitivos, Presets, Modelos do kit e Bibliotecas (MeshLibrary), com miniatura,
## categorias e busca. Arraste um item para a vista, ou clique (no modo seletor) para escolher.

const CATEGORIAS := ["Tudo", "Primitivos", "Presets", "Modelos", "Bibliotecas"]

signal escolhido(caminho: String)

var miniaturas: CMMiniaturas
var modo_seletor := false
var _busca: LineEdit
var _grade: VBoxContainer
var _rolagem: ScrollContainer
var _titulo: Label
var _itens: Array = []   # [{caminho, nome, categoria, grupo?}]
var _categoria := "Tudo"
var _chips: HFlowContainer
var _botoes_chip := {}
var compacto := false      # a Biblioteca da hotbar: abas e busca numa linha só, miniaturas menores
var _lado_miniatura := 72.0


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(268, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(8))
	add_child(v)
	var topo := HBoxContainer.new()
	_titulo = Label.new()
	_titulo.text = "Biblioteca"
	_titulo.theme_type_variation = "Titulo"
	_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(_titulo)
	v.add_child(topo)
	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar"
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t): _preencher())
	v.add_child(_busca)
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", CMTema.px(4))
	_chips.add_theme_constant_override("v_separation", CMTema.px(4))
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
		_chips.add_child(b)
		_botoes_chip[c] = b
	v.add_child(_chips)
	_rolagem = ScrollContainer.new()
	_rolagem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_rolagem)
	_grade = VBoxContainer.new()
	_grade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grade.add_theme_constant_override("separation", CMTema.px(10))
	_rolagem.add_child(_grade)


## Versão compacta (acima da hotbar): sem título, abas à esquerda e uma busca pequena à direita na mesma
## linha, miniaturas de 60 px em fileiras que rolam na vertical.
func tornar_compacto() -> void:
	if compacto:
		return
	compacto = true
	_lado_miniatura = 60.0
	custom_minimum_size = Vector2.ZERO
	var v := _busca.get_parent()
	_titulo.get_parent().visible = false
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", CMTema.px(8))
	v.add_child(linha)
	v.move_child(linha, 0)
	_chips.reparent(linha)
	_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_busca.reparent(linha)
	_busca.custom_minimum_size = CMTema.px(Vector2(150, 0))
	_busca.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(v as VBoxContainer).add_theme_constant_override("separation", CMTema.px(6))
	_grade.add_theme_constant_override("separation", CMTema.px(6))


## Só caminhos de modelos (o seletor de "Substituir por modelo").
func definir_modelos(lista: Array) -> void:
	var itens: Array = []
	for c in lista:
		if typeof(c) == TYPE_DICTIONARY:
			itens.append(c)
		else:
			itens.append({"caminho": c, "nome": _nome(c), "categoria": "Modelos"})
	definir_itens(itens)


func definir_itens(lista: Array) -> void:
	_itens = lista
	# Só mostra as categorias que têm algo.
	var tem := {"Tudo": true}
	for it in _itens:
		tem[it["categoria"]] = true
	for c in _botoes_chip:
		_botoes_chip[c].visible = tem.has(c)
	_chips.visible = tem.size() > 2 or compacto
	if not tem.has(_categoria):
		definir_categoria("Tudo")
	else:
		_preencher()


func definir_categoria(c: String) -> void:
	_categoria = c
	for k in _botoes_chip:
		_botoes_chip[k].set_pressed_no_signal(k == c)
	_preencher()


func focar_busca() -> void:
	_busca.grab_focus()
	_busca.select_all()


func _preencher() -> void:
	for c in _grade.get_children():
		c.queue_free()
	var filtro := _busca.text.strip_edges().to_lower()
	var n := 0
	var secoes := {}
	for it in _itens:
		var caminho: String = it["caminho"]
		var nome: String = it["nome"]
		if _categoria != "Tudo" and it["categoria"] != _categoria:
			continue
		if filtro != "" and not nome.to_lower().contains(filtro) and not caminho.to_lower().contains(filtro):
			continue
		var titulo: String = it["categoria"] + ("  ·  " + it["grupo"] if it.has("grupo") else "")
		if not secoes.has(titulo):
			var l := Label.new()
			l.text = titulo
			l.theme_type_variation = "Secundario"
			_grade.add_child(l)
			var f := HFlowContainer.new()
			f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			f.add_theme_constant_override("h_separation", CMTema.px(6))
			f.add_theme_constant_override("v_separation", CMTema.px(6))
			_grade.add_child(f)
			secoes[titulo] = f
		secoes[titulo].add_child(_item(caminho, nome))
		n += 1
	if n == 0:
		var l := Label.new()
		l.text = "Nada encontrado" if _itens.size() > 0 else "Nenhum modelo nas pastas do kit"
		l.theme_type_variation = "Secundario"
		_grade.add_child(l)


static func _nome(caminho: String) -> String:
	if caminho.begins_with("primitivo:"):
		return CMFormas.NOMES.get(caminho.trim_prefix("primitivo:"), caminho)
	if CMProcedural.eh(caminho):
		return CMProcedural.NOMES[caminho.trim_prefix(CMProcedural.PREFIXO)]
	if "::" in caminho:
		var partes := caminho.split("::")
		if ResourceLoader.exists(partes[0]):
			var lib = load(partes[0])
			if lib is MeshLibrary and lib.get_item_name(int(partes[1])) != "":
				return "%s  ·  %s" % [lib.get_item_name(int(partes[1])), partes[0].get_file().get_basename().capitalize()]
	return caminho.get_file().get_basename().replace("_", " ").replace(".preset", "").capitalize()


func _item(caminho: String, nome: String) -> Control:
	var it := CMItemModelo.new()
	it.caminho = caminho
	it.painel = self
	it.tooltip_text = "%s\n%s" % [nome, caminho]
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", CMTema.px(2))
	it.add_child(v)
	var tex := TextureRect.new()
	tex.custom_minimum_size = CMTema.px(Vector2(_lado_miniatura, _lado_miniatura))
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tex)
	var l := Label.new()
	l.text = nome
	l.theme_type_variation = "Secundario"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size = CMTema.px(Vector2(_lado_miniatura, 0))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	if miniaturas:
		miniaturas.pedir(caminho, func(t):
			if is_instance_valid(tex):
				tex.texture = t
				tex.modulate.a = 0.0
				tex.create_tween().tween_property(tex, "modulate:a", 1.0, 0.15))
	return it
