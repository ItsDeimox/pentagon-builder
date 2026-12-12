@tool
class_name CMPainelPincel
extends CMPainelFerramenta
## Painel do pincel de props: paleta (peso e colisão por modelo), tamanho, densidade, espaçamento,
## escala, alinhar à normal, giro, modo (uniforme ou ruído) e borracha.

var ferramenta: CMFerramentaPincel


func ligar(f: CMFerramentaPincel) -> void:
	ferramenta = f
	param = f.param
	f.mudou.connect(montar)
	montar()


func _valor_mudou(chave: String) -> void:
	if chave == "escala_min" and float(param["escala_max"]) < float(param["escala_min"]):
		param["escala_max"] = param["escala_min"]
	if chave == "escala_max" and float(param["escala_min"]) > float(param["escala_max"]):
		param["escala_min"] = param["escala_max"]


func montar() -> void:
	if ferramenta == null:
		return
	for c in _corpo.get_children():
		_corpo.remove_child(c)
		c.queue_free()
	_corpo.add_child(_rotulo("Pincel de props", false))
	var dica := _rotulo("Clique e arraste sobre os blocos. Ctrl apaga. Shift+roda muda o tamanho; [ e ] mudam a densidade.")
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = CMTema.px(250)
	_corpo.add_child(dica)
	_corpo.add_child(HSeparator.new())

	_corpo.add_child(_rotulo("Paleta"))
	if ferramenta.paleta.is_empty():
		var vazia := _rotulo("Vazia. Clique num modelo da biblioteca ao lado para colocar aqui.")
		vazia.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vazia.custom_minimum_size.x = CMTema.px(250)
		_corpo.add_child(vazia)
	for i in ferramenta.paleta.size():
		_corpo.add_child(_item(i))
	_corpo.add_child(HSeparator.new())

	_corpo.add_child(_rotulo("Pincel"))
	_linha("Tamanho", _deslizante("raio", 0.25, 30.0, 0.05, " m"))
	_linha("Densidade", _deslizante("densidade", 0.05, 40.0, 0.05, " /m²"))
	_linha("Espaçamento", _deslizante("espacamento", 0.0, 5.0, 0.05, " m"))
	_linha("Escala mín.", _deslizante("escala_min", 0.1, 5.0, 0.05, "×"))
	_linha("Escala máx.", _deslizante("escala_max", 0.1, 5.0, 0.05, "×"))
	_linha("Alinhar à face", _deslizante("alinhar_normal", 0.0, 100.0, 5.0, " %", 100.0))
	var giro := CheckButton.new()
	giro.button_pressed = bool(ferramenta.param["giro_aleatorio"])
	giro.toggled.connect(func(v): ferramenta.param["giro_aleatorio"] = v)
	giro.name = "Giro"
	_linha("Giro aleatório", giro)
	var modo := OptionButton.new()
	modo.add_item("Uniforme", 0)
	modo.add_item("Ruído (manchas)", 1)
	modo.select(1 if ferramenta.param["modo"] == "ruido" else 0)
	modo.item_selected.connect(func(i):
		ferramenta.param["modo"] = "ruido" if i == 1 else "uniforme"
		montar())
	modo.name = "Modo"
	_linha("Distribuição", modo)
	if ferramenta.param["modo"] == "ruido":
		_linha("Tamanho das manchas", _deslizante("ruido_escala", 0.5, 30.0, 0.5, " m"))
	_corpo.add_child(HSeparator.new())
	var apagar := CheckButton.new()
	apagar.text = "Borracha (ou segure Ctrl)"
	apagar.button_pressed = ferramenta.apagar
	apagar.toggled.connect(func(v): ferramenta.definir_apagar(v))
	apagar.name = "Borracha"
	_corpo.add_child(apagar)


func _item(i: int) -> Control:
	var it: Dictionary = ferramenta.paleta[i]
	var caixa := PanelContainer.new()
	caixa.add_theme_stylebox_override("panel", CMTema.caixa(CMTema.CAMPO, CMTema.BORDA, 6, Vector4(6, 6, 6, 6)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(4))
	caixa.add_child(v)
	var topo := HBoxContainer.new()
	topo.add_theme_constant_override("separation", CMTema.px(8))
	var tex := TextureRect.new()
	tex.custom_minimum_size = CMTema.px(Vector2(36, 36))
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if miniaturas:
		miniaturas.pedir(it["cena"], func(t):
			if is_instance_valid(tex):
				tex.texture = t)
	topo.add_child(tex)
	var nome := _rotulo(CMPainelModelos._nome(it["cena"]), false)
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nome.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	topo.add_child(nome)
	var x := Button.new()
	x.text = "✕"
	x.flat = true
	x.tooltip_text = "Tirar da paleta"
	x.focus_mode = Control.FOCUS_NONE
	x.name = "Tirar%d" % i
	x.pressed.connect(func(): ferramenta.tirar_modelo(i))
	topo.add_child(x)
	v.add_child(topo)
	var baixo := HBoxContainer.new()
	baixo.add_theme_constant_override("separation", CMTema.px(8))
	baixo.add_child(_rotulo("Peso"))
	var peso := SpinBox.new()
	peso.min_value = 0.0
	peso.max_value = 100.0
	peso.step = 0.5
	peso.value = float(it["peso"])
	peso.custom_minimum_size.x = CMTema.px(84)
	peso.value_changed.connect(func(p): ferramenta.paleta[i]["peso"] = p)
	peso.name = "Peso%d" % i
	baixo.add_child(peso)
	var col := CheckButton.new()
	col.text = "Colisão"
	col.button_pressed = bool(it["colisao"])
	col.toggled.connect(func(c): ferramenta.paleta[i]["colisao"] = c)
	col.tooltip_text = "Com colisão cada instância é uma cena inteira (mais pesado); sem, é só desenho"
	col.name = "Colisao%d" % i
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	baixo.add_child(col)
	v.add_child(baixo)
	return caixa
