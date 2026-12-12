@tool
class_name CMPainelTerreno
extends CMPainelFerramenta
## Painel do terreno: terrenos novos, esculpir blocos, pincéis, tamanho, força, detalhe da malha,
## perfil, direção, ruído e as camadas (cores ou texturas) do kit.

## Ações da interface: "criar" ({forma, caverna}) e "esculpir_selecao".
signal acao(nome: String, dados: Dictionary)

var ferramenta: CMFerramentaTerreno


func ligar(f: CMFerramentaTerreno) -> void:
	ferramenta = f
	param = f.param
	f.mudou.connect(montar)
	montar()


func _botao(texto: String, cb: Callable, nome: String = "") -> Button:
	var b := Button.new()
	b.text = texto
	b.theme_type_variation = "BotaoBorda"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	if nome != "":
		b.name = nome
	return b


func _opcoes(itens: Dictionary, atual: String, cb: Callable, nome: String) -> OptionButton:
	var o := OptionButton.new()
	var chaves := itens.keys()
	for i in chaves.size():
		o.add_item(str(itens[chaves[i]]), i)
		o.set_item_metadata(i, chaves[i])
		if str(chaves[i]) == atual:
			o.select(i)
	o.item_selected.connect(func(i): cb.call(o.get_item_metadata(i)))
	o.name = nome
	return o


func montar() -> void:
	if ferramenta == null:
		return
	for c in _corpo.get_children():
		_corpo.remove_child(c)
		c.queue_free()
	_corpo.add_child(_rotulo("Terreno e escultura", false))
	var dica := _rotulo("Arraste sobre um terreno para esculpir. Ctrl inverte (subir e baixar). Shift+roda muda o tamanho; [ e ] mudam a força.")
	dica.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dica.custom_minimum_size.x = CMTema.px(250)
	_corpo.add_child(dica)
	_corpo.add_child(HSeparator.new())

	_corpo.add_child(_rotulo("Novo"))
	var novos := HFlowContainer.new()
	novos.add_theme_constant_override("h_separation", CMTema.px(4))
	novos.add_theme_constant_override("v_separation", CMTema.px(4))
	for n in [["Plano", "plano", false], ["Disco", "disco", false], ["Caixa", "caixa", false], ["Esfera", "esfera", false], ["Caverna", "esfera", true]]:
		var forma: String = n[1]
		var caverna: bool = n[2]
		var b := _botao(n[0], func(): acao.emit("criar", {"forma": forma, "caverna": caverna}), "Novo_" + n[0])
		b.tooltip_text = "Esfera por dentro: baixe na parede para cavar" if caverna else "Cria no centro da vista"
		novos.add_child(b)
	_corpo.add_child(novos)
	var esc := _botao("Esculpir o bloco selecionado", func(): acao.emit("esculpir_selecao", {}), "Esculpir")
	esc.tooltip_text = "Vira o bloco ou modelo selecionado numa malha esculpível"
	_corpo.add_child(esc)
	_corpo.add_child(HSeparator.new())

	_corpo.add_child(_rotulo("Pincel"))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", CMTema.px(4))
	chips.add_theme_constant_override("v_separation", CMTema.px(4))
	var grupo := ButtonGroup.new()
	for f in CMFerramentaTerreno.FERRAMENTAS:
		var b := Button.new()
		b.text = f["nome"]
		b.toggle_mode = true
		b.button_group = grupo
		b.button_pressed = f["id"] == ferramenta.ferr
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "BotaoBorda"
		b.name = "Pincel_" + f["id"]
		var fid: String = f["id"]
		b.pressed.connect(func(): ferramenta.definir_ferramenta(fid))
		chips.add_child(b)
	_corpo.add_child(chips)
	_linha("Tamanho", _deslizante("raio", 0.25, 40.0, 0.05, " m"))
	_linha("Força", _deslizante("forca", 5.0, 100.0, 5.0, " %", 100.0))
	_linha("Detalhe", _deslizante("detalhe", 0.05, 0.6, 0.01, ""))
	var dd := _rotulo("Detalhe menor = malha mais fina onde o pincel passa.")
	dd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dd.custom_minimum_size.x = CMTema.px(250)
	_corpo.add_child(dd)
	_linha("Perfil", _opcoes(CMFerramentaTerreno.PERFIS, str(param["perfil"]), func(v): param["perfil"] = v, "Perfil"))
	if ferramenta.ferr in ["subir", "baixar", "ruido"]:
		_linha("Direção", _opcoes(CMFerramentaTerreno.DIRECOES, str(param["direcao"]), func(v): param["direcao"] = v, "Direcao"))
	if ferramenta.ferr == "ruido":
		_linha("Manchas", _deslizante("ruido_escala", 0.3, 30.0, 0.1, " m"))
	if ferramenta.ferr == "pintar":
		_corpo.add_child(HSeparator.new())
		_corpo.add_child(_rotulo("Camada"))
		_corpo.add_child(_camadas())
	_corpo.add_child(HSeparator.new())
	var simp := CheckButton.new()
	simp.text = "Simplificar ao soltar"
	simp.button_pressed = bool(param["simplificar"])
	simp.toggled.connect(func(v): param["simplificar"] = v)
	simp.tooltip_text = "Junta os triângulos pequenos onde o terreno voltou a ficar plano"
	simp.name = "Simplificar"
	_corpo.add_child(simp)


func _camadas() -> Control:
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", CMTema.px(6))
	fl.add_theme_constant_override("v_separation", CMTema.px(6))
	var kit: CMKit = ferramenta.tela._kit()
	var atual := ferramenta.camada_ativa()
	for c in kit.camadas():
		var cor := Color(str(c["cor"]))
		var b := Button.new()
		b.text = str(c["nome"])
		b.focus_mode = Control.FOCUS_NONE
		b.name = "Camada_" + str(c["id"])
		b.tooltip_text = str(c["nome"])
		var selecionada: bool = str(c["id"]) == atual
		var borda := CMTema.DESTAQUE if selecionada else CMTema.BORDA
		var normal := CMTema.caixa(cor, borda, 6, Vector4(8, 8, 8, 8))
		if selecionada:
			normal.set_border_width_all(maxi(2, int(CMTema.px(2.0))))
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", CMTema.caixa(cor.lightened(0.1), CMTema.DESTAQUE, 6, Vector4(8, 8, 8, 8)))
		b.add_theme_stylebox_override("pressed", normal)
		var claro := cor.get_luminance() > 0.45
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color(0.1, 0.1, 0.12) if claro else Color(0.95, 0.95, 0.97))
		b.custom_minimum_size = CMTema.px(Vector2(64, 40))
		var cid: String = str(c["id"])
		b.pressed.connect(func(): ferramenta.definir_camada(cid))
		fl.add_child(b)
	return fl
