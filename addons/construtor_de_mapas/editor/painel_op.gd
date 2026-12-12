@tool
class_name CMPainelOp
extends PanelContainer
## "Ajustar última operação" (como o painel do Blender no canto de baixo à esquerda): uma operação já feita,
## com os campos para refazê-la com outros valores. Quem abre dá a lista de campos (`campos`), os valores e
## uma função `valido` (se ela diz que não vale mais, a seleção ou o histórico mudaram, o painel se fecha).

## Algum valor mudou: `valores` traz todos.
signal mudou(valores: Dictionary)
signal fechado

var valido: Callable = Callable()
var valores: Dictionary = {}
var _titulo: Label
var _corpo: VBoxContainer
var _linhas: Dictionary = {}   # nome → {"caixa": HBoxContainer, "rotulo": Label, "ctl": Control, "def": Dictionary}
var _recolhido := false
var _bt_recolher: Button
var _silencio := false


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(272, 0))
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.96), CMTema.BORDA_FORTE, 8, Vector4(10, 8, 10, 8)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(6))
	add_child(v)
	var cab := HBoxContainer.new()
	v.add_child(cab)
	_titulo = Label.new()
	_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(_titulo)
	_bt_recolher = Button.new()
	_bt_recolher.flat = true
	_bt_recolher.text = "▾"
	_bt_recolher.tooltip_text = "Recolher ou abrir"
	_bt_recolher.pressed.connect(func():
		_recolhido = not _recolhido
		_corpo.visible = not _recolhido
		_bt_recolher.text = "▸" if _recolhido else "▾"
		reset_size())
	cab.add_child(_bt_recolher)
	_corpo = VBoxContainer.new()
	_corpo.add_theme_constant_override("separation", CMTema.px(4))
	v.add_child(_corpo)
	visible = false


## `campos`: [{"nome", "rotulo", "tipo": "opcoes" | "inteiro" | "numero" | "marca", "opcoes": [[valor, texto]…],
## "min", "max", "passo", "modos": [valores de "modo" em que aparece], "rotulos": {modo: texto}, "dica"}].
func montar(titulo: String, campos: Array, vals: Dictionary) -> void:
	_silencio = true
	_titulo.text = titulo
	for c in _corpo.get_children():
		c.queue_free()
	_linhas.clear()
	valores = vals.duplicate()
	for d in campos:
		var caixa := HBoxContainer.new()
		caixa.add_theme_constant_override("separation", CMTema.px(8))
		_corpo.add_child(caixa)
		var rot := Label.new()
		rot.text = str(d["rotulo"])
		rot.theme_type_variation = "Secundario"
		rot.custom_minimum_size.x = CMTema.px(112)
		caixa.add_child(rot)
		var ctl: Control
		var nome: String = d["nome"]
		match str(d["tipo"]):
			"opcoes":
				var ob := OptionButton.new()
				for o in d["opcoes"]:
					ob.add_item(str(o[1]))
				for i in d["opcoes"].size():
					if d["opcoes"][i][0] == valores.get(nome):
						ob.select(i)
				ob.item_selected.connect(func(i: int): _alterar(nome, d["opcoes"][i][0]))
				ctl = ob
			"marca":
				var cb := CheckBox.new()
				cb.button_pressed = bool(valores.get(nome, false))
				cb.toggled.connect(func(b: bool): _alterar(nome, b))
				ctl = cb
			_:
				var sb := SpinBox.new()
				sb.min_value = float(d.get("min", 0))
				sb.max_value = float(d.get("max", 100))
				sb.step = float(d.get("passo", 1.0 if d["tipo"] == "inteiro" else 0.05))
				sb.allow_greater = false
				sb.value = float(valores.get(nome, 0))
				sb.value_changed.connect(func(x: float): _alterar(nome, int(round(x)) if d["tipo"] == "inteiro" else x))
				ctl = sb
		ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if d.has("dica"):
			ctl.tooltip_text = str(d["dica"])
			rot.tooltip_text = str(d["dica"])
			rot.mouse_filter = Control.MOUSE_FILTER_PASS
		caixa.add_child(ctl)
		_linhas[nome] = {"caixa": caixa, "rotulo": rot, "ctl": ctl, "def": d}
	_silencio = false
	_atualizar_linhas()
	visible = true
	reset_size()


func _alterar(nome: String, valor: Variant) -> void:
	if _silencio:
		return
	valores[nome] = valor
	_atualizar_linhas()
	mudou.emit(valores.duplicate())


## Mostra só os campos que valem para o modo atual e troca os rótulos que mudam com ele.
func _atualizar_linhas() -> void:
	var modo = valores.get("modo", "")
	for nome in _linhas:
		var l: Dictionary = _linhas[nome]
		var d: Dictionary = l["def"]
		l["caixa"].visible = not d.has("modos") or d["modos"].has(modo)
		var rs: Dictionary = d.get("rotulos", {})
		l["rotulo"].text = str(rs.get(modo, d["rotulo"]))
	reset_size()


func fechar() -> void:
	if visible:
		visible = false
		fechado.emit()


## Mantém o painel colado ao canto de baixo à esquerda do pai.
func _process(_d: float) -> void:
	if not visible:
		return
	if valido.is_valid() and not valido.call():
		fechar()
		return
	var pai := get_parent() as Control
	if pai:
		position = Vector2(CMTema.px(12.0), pai.size.y - size.y - CMTema.px(34.0))
