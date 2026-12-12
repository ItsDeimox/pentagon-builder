@tool
class_name CMTutorial
extends Control
## Tutorial de primeira abertura: um cartão no canto de baixo, à esquerda, com poucos passos curtos
## (sala, porta e janela, material, gatilho). Cada passo percebe sozinho quando foi feito (olha o mapa
## a cada mudança), marca o visto e avança. Dá para pular a qualquer momento; Arquivo > Tutorial reabre.
## Não bloqueia nada: só o cartão recebe o mouse.

signal fechado(concluido: bool)

var tela: Node   # CMTela
var _passos: Array = []
var _i := 0
var _inicio := {}   # o estado do mapa quando o passo começou
var _feito := false
var _cartao: PanelContainer
var _conta: Label
var _pontos: HBoxContainer
var _titulo: Label
var _texto: Label
var _teclas: HFlowContainer
var _estado: Label
var _bt_pular: Button
var _bt_voltar: Button
var _bt_prox: Button
var _tw: Tween


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_passos = [
		{"titulo": "Bem-vindo ao Pentagon Builder",
			"texto": "Um tour de um minuto pelo básico. Para andar pela cena: segure o botão direito e use WASD; a roda do mouse aproxima e o botão do meio gira.",
			"teclas": ["Botão direito + WASD", "Roda", "Botão do meio"]},
		{"titulo": "Crie uma sala",
			"texto": "Com o mouse sobre a vista, aperte Shift+A, abra Preset e escolha a Sala 8×8. Ou aperte 1 e desenhe um bloco: arraste a base, suba o mouse e clique.",
			"teclas": ["Shift+A", "1"], "feito": _mais_blocos},
		{"titulo": "Porta e janela",
			"texto": "Shift+A > Preset > Janela procedural (ou Porta) e aponte para uma parede: o furo é cortado sozinho. Arraste a peça pela parede e o recorte vai junto.",
			"teclas": ["Shift+A", "G"], "feito": _mais_aberturas},
		{"titulo": "Material",
			"texto": "Clique numa parede e troque o Material no painel da direita: tijolo, madeira, pedra, até lava e água animadas.",
			"teclas": ["Clique", "Painel ▸ Material"], "feito": _material_trocado},
		{"titulo": "Gatilho",
			"texto": "Aperte 4 e clique numa parede para pôr um botão. Arraste a bolinha azul dele até a porta. Depois aperte P e clique no botão: a porta abre.",
			"teclas": ["4", "Arrastar a bolinha", "P"], "feito": _mais_ligacoes},
		{"titulo": "Pronto!",
			"texto": "Ctrl+S salva o mapa; Arquivo > Exportar glTF leva para outros programas. Este tour fica em Arquivo > Tutorial.",
			"teclas": ["Ctrl+S"]},
	]
	_montar()


func _montar() -> void:
	_cartao = PanelContainer.new()
	var sb := CMTema.caixa(Color(CMTema.PAINEL, 0.97), CMTema.BORDA_POPUP, 10, Vector4(10, 14, 16, 14))
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = int(CMTema.px(14))
	sb.shadow_offset = CMTema.px(Vector2(0, 4))
	_cartao.add_theme_stylebox_override("panel", sb)
	_cartao.custom_minimum_size.x = CMTema.px(380)
	_cartao.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_cartao)
	# A faixa de acento à esquerda, como nas legendas do vídeo.
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(12))
	_cartao.add_child(h)
	var faixa := Panel.new()
	faixa.custom_minimum_size.x = CMTema.px(3)
	faixa.add_theme_stylebox_override("panel", CMTema.caixa(CMTema.AZUL, Color(0, 0, 0, 0), 2, Vector4.ZERO))
	h.add_child(faixa)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(8))
	h.add_child(v)
	var topo := HBoxContainer.new()
	v.add_child(topo)
	_conta = Label.new()
	_conta.add_theme_color_override("font_color", CMTema.TEXTO_2)
	_conta.add_theme_font_size_override("font_size", CMTema.px(12))
	_conta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topo.add_child(_conta)
	_pontos = HBoxContainer.new()
	_pontos.add_theme_constant_override("separation", CMTema.px(5))
	_pontos.alignment = BoxContainer.ALIGNMENT_END
	topo.add_child(_pontos)
	for i in _passos.size():
		var p := Panel.new()
		p.custom_minimum_size = CMTema.px(Vector2(7, 7))
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_pontos.add_child(p)
	_titulo = Label.new()
	_titulo.add_theme_color_override("font_color", Color("eef3f8"))
	_titulo.add_theme_font_size_override("font_size", CMTema.px(20))
	var negrito := CMTema.fonte() as SystemFont
	negrito.font_weight = 600
	_titulo.add_theme_font_override("font", negrito)
	v.add_child(_titulo)
	_texto = Label.new()
	_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texto.custom_minimum_size.x = CMTema.px(360)
	_texto.add_theme_color_override("font_color", CMTema.TEXTO)
	v.add_child(_texto)
	_teclas = HFlowContainer.new()
	_teclas.add_theme_constant_override("h_separation", CMTema.px(6))
	_teclas.add_theme_constant_override("v_separation", CMTema.px(6))
	v.add_child(_teclas)
	_estado = Label.new()
	_estado.add_theme_font_size_override("font_size", CMTema.px(12))
	v.add_child(_estado)
	var baixo := HBoxContainer.new()
	baixo.add_theme_constant_override("separation", CMTema.px(6))
	v.add_child(baixo)
	_bt_pular = Button.new()
	_bt_pular.flat = true
	_bt_pular.text = "Pular tutorial"
	_bt_pular.focus_mode = Control.FOCUS_NONE
	_bt_pular.add_theme_color_override("font_color", CMTema.TEXTO_2)
	_bt_pular.pressed.connect(func(): fechar(false))
	baixo.add_child(_bt_pular)
	var mola := Control.new()
	mola.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	baixo.add_child(mola)
	_bt_voltar = Button.new()
	_bt_voltar.text = "Voltar"
	_bt_voltar.focus_mode = Control.FOCUS_NONE
	_bt_voltar.pressed.connect(func(): _ir(_i - 1))
	baixo.add_child(_bt_voltar)
	_bt_prox = Button.new()
	_bt_prox.focus_mode = Control.FOCUS_NONE
	_bt_prox.custom_minimum_size.x = CMTema.px(92)
	_bt_prox.pressed.connect(func(): _ir(_i + 1))
	baixo.add_child(_bt_prox)
	_cartao.resized.connect(_posicionar)
	resized.connect(_posicionar)


func _ready() -> void:
	if tela and tela.cmd:
		tela.cmd.mudou.connect(_mapa_mudou)
	_ir(0, false)
	_cartao.modulate.a = 0.0
	_cartao.visible = false
	_posicionar()
	CMTema.animar_painel(_cartao, true)


## O cartão encolhe e cresce com o texto (o mínimo do Label com quebra só sai no quadro seguinte).
func _process(_d: float) -> void:
	if _cartao.size != _cartao.get_combined_minimum_size():
		_posicionar()


func _posicionar() -> void:
	_cartao.size = _cartao.get_combined_minimum_size()
	_cartao.position = Vector2(CMTema.px(16), size.y - _cartao.size.y - CMTema.px(52))


func passo() -> int:
	return _i


func _ir(n: int, som := true) -> void:
	if n >= _passos.size():
		fechar(true)
		return
	_i = clampi(n, 0, _passos.size() - 1)
	_feito = false
	_inicio = _estado_mapa()
	var p: Dictionary = _passos[_i]
	_conta.text = "Tutorial · %d de %d" % [_i + 1, _passos.size()]
	_titulo.text = p["titulo"]
	_texto.text = p["texto"]
	for c in _teclas.get_children():
		c.queue_free()
	for t in p.get("teclas", []):
		_teclas.add_child(_tecla(t))
	for k in _pontos.get_child_count():
		var cor := CMTema.AZUL if k == _i else (Color(CMTema.AZUL, 0.45) if k < _i else Color(1, 1, 1, 0.14))
		(_pontos.get_child(k) as Panel).add_theme_stylebox_override("panel", CMTema.caixa(cor, Color(0, 0, 0, 0), 4, Vector4.ZERO))
	var tem_tarefa := p.has("feito")
	_estado.visible = tem_tarefa
	_estado.text = "Faça na vista: o passo avança sozinho."
	_estado.add_theme_color_override("font_color", CMTema.TEXTO_2)
	_bt_voltar.visible = _i > 0
	_bt_pular.visible = _i < _passos.size() - 1
	if _i == 0:
		_bt_prox.text = "Começar"
	elif _i == _passos.size() - 1:
		_bt_prox.text = "Concluir"
	else:
		_bt_prox.text = "Próximo" if not tem_tarefa else "Pular passo"
	_estilo_prox(not tem_tarefa)
	if som and tela and tela.sons:
		tela.sons.tocar("menu_abrir")
	# O cartão troca de conteúdo com um pequeno deslize.
	if _tw and _tw.is_valid():
		_tw.kill()
	_cartao.pivot_offset = Vector2.ZERO
	var v := _cartao.get_child(0) as Control
	v.modulate.a = 0.0
	_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(v, "modulate:a", 1.0, 0.22)
	call_deferred("_posicionar")


## "Próximo" cheio quando o passo é só leitura (ou já foi feito); discreto quando ainda há o que fazer.
func _estilo_prox(cheio: bool) -> void:
	if cheio:
		for nome in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			_bt_prox.add_theme_color_override(nome, Color("10161f"))
		for nome in ["normal", "hover", "pressed", "focus"]:
			var cor := CMTema.AZUL.lightened(0.12) if nome == "hover" else (CMTema.AZUL.darkened(0.12) if nome == "pressed" else CMTema.AZUL)
			_bt_prox.add_theme_stylebox_override(nome, CMTema.caixa(cor, Color(0, 0, 0, 0), 6, Vector4(14, 5, 14, 5)))
	else:
		for nome in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			_bt_prox.add_theme_color_override(nome, CMTema.TEXTO_2 if nome == "font_color" else CMTema.TEXTO)
		for nome in ["normal", "hover", "pressed", "focus"]:
			var cor := CMTema.ELEVADO.lightened(0.05) if nome == "hover" else CMTema.ELEVADO
			_bt_prox.add_theme_stylebox_override(nome, CMTema.caixa(cor, CMTema.BORDA, 6, Vector4(14, 5, 14, 5)))


func _tecla(t: String) -> Control:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", CMTema.px(12))
	l.add_theme_color_override("font_color", CMTema.TEXTO)
	var sb := CMTema.caixa(CMTema.CAMPO, CMTema.BORDA_FORTE, 5, Vector4(7, 2, 7, 3))
	sb.border_width_bottom = int(CMTema.px(2))
	l.add_theme_stylebox_override("normal", sb)
	return l


func _mapa_mudou(_evento = null) -> void:
	if _feito:
		return
	var p: Dictionary = _passos[_i]
	if not p.has("feito"):
		return
	if (p["feito"] as Callable).call(_estado_mapa()):
		_concluir_passo()


func _concluir_passo() -> void:
	_feito = true
	_estado.text = "✓  Feito!"
	_estado.add_theme_color_override("font_color", CMTema.SUCESSO.lightened(0.15))
	_bt_prox.text = "Próximo"
	_estilo_prox(true)
	if tela and tela.sons:
		tela.sons.tocar("confirmar")
	var passo_feito := _i
	get_tree().create_timer(1.3).timeout.connect(func():
		if is_instance_valid(self) and _i == passo_feito and _feito:
			_ir(_i + 1))


func fechar(concluido: bool) -> void:
	if tela and tela.cmd and tela.cmd.mudou.is_connected(_mapa_mudou):
		tela.cmd.mudou.disconnect(_mapa_mudou)
	CMTema.animar_painel(_cartao, false)
	fechado.emit(concluido)
	get_tree().create_timer(0.3).timeout.connect(queue_free)


# ---------------------------------------------------------------- o que cada passo procura no mapa

func _estado_mapa() -> Dictionary:
	var e := {"blocos": 0, "aberturas": 0, "ligacoes": 0, "materiais": {}}
	if tela == null or tela.cmd == null or tela.cmd.mapa == null:
		return e
	var m: CMMapa = tela.cmd.mapa
	e["mapa"] = m
	for b in m.lista("blocos"):
		e["blocos"] += 1
		var cena := str(b.get("modelo", {}).get("cena", "")).to_lower() if b.get("modelo") is Dictionary else ""
		if cena.contains("porta") or cena.contains("janela") or cena.contains("door") or cena.contains("window"):
			e["aberturas"] += 1
		e["materiais"][str(b.get("id", ""))] = str(b.get("material", "")) + "|" + str(b.get("material_res", ""))
	e["ligacoes"] = m.lista("ligacoes").size()
	return e


func _mais_blocos(e: Dictionary) -> bool:
	return e["blocos"] > _inicio["blocos"] or (e.get("mapa") != _inicio.get("mapa") and e["blocos"] >= 3)


func _mais_aberturas(e: Dictionary) -> bool:
	return e["aberturas"] > _inicio["aberturas"]


func _material_trocado(e: Dictionary) -> bool:
	var antes: Dictionary = _inicio["materiais"]
	for id in e["materiais"]:
		if antes.has(id) and antes[id] != e["materiais"][id]:
			return true
	return false


func _mais_ligacoes(e: Dictionary) -> bool:
	return e["ligacoes"] > _inicio["ligacoes"]
