@tool
class_name CMPainelFerramenta
extends PanelContainer
## Base dos painéis das ferramentas de pintar (pincel de props, terreno): rolagem, rótulos, linhas e
## controles deslizantes que escrevem direto em `param` (o dicionário da ferramenta).

var miniaturas: CMMiniaturas
var param: Dictionary = {}
var _corpo: VBoxContainer
var _rolagem: ScrollContainer


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(288, 0))
	_rolagem = ScrollContainer.new()
	_rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_rolagem)
	var margem := MarginContainer.new()
	margem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margem.add_theme_constant_override("margin_right", CMTema.px(8))
	_rolagem.add_child(margem)
	_corpo = VBoxContainer.new()
	_corpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_corpo.add_theme_constant_override("separation", CMTema.px(8))
	margem.add_child(_corpo)


## Quem herda reage a um valor que mudou (para manter min e max coerentes, por exemplo).
func _valor_mudou(_chave: String) -> void:
	pass


func _rotulo(t: String, secundario: bool = true) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = "Secundario" if secundario else "Titulo"
	return l


func _linha(rotulo: String, controle: Control) -> void:
	var h := HBoxContainer.new()
	var l := _rotulo(rotulo)
	l.custom_minimum_size.x = CMTema.px(92)
	h.add_child(l)
	controle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(controle)
	_corpo.add_child(h)


## Controle deslizante com o valor escrito ao lado.
func _deslizante(chave: String, minimo: float, maximo: float, passo: float, sufixo: String, fator: float = 1.0) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(8))
	var s := HSlider.new()
	s.min_value = minimo
	s.max_value = maximo
	s.step = passo
	s.value = float(param[chave]) * fator
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.name = "Sl_" + chave
	var v := _rotulo("")
	v.custom_minimum_size.x = CMTema.px(52)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var texto := func(x: float): v.text = ("%s%s" % [str(int(round(x))) if passo >= 1.0 else str(snappedf(x, passo)), sufixo]).replace(".", ",")
	texto.call(s.value)
	s.value_changed.connect(func(x):
		texto.call(x)
		param[chave] = x / fator
		_valor_mudou(chave))
	h.add_child(s)
	h.add_child(v)
	return h
