@tool
class_name CMEstatisticas
extends PanelContainer
## Painel pequeno de estatísticas no canto de baixo à esquerda da vista: ícone, nome e número
## alinhado à direita. Começa escondido; liga em Visualização > Estatísticas (salvo na config).
## Os números do mapa chegam por mostrar(); FPS e os triângulos do mapa são lidos a cada meio segundo.

const INTERVALO := 0.5
const OPACIDADE := 0.86

## [chave, ícone, nome]
const LINHAS := [
	["blocos", "cubo_cheio", "Blocos"],
	["ativadores", "ativador", "Ativadores"],
	["ligacoes", "ligacao", "Ligações"],
	["triangulos", "face", "Triângulos"],
	["fps", "animacao", "FPS"],
	["grade", "grade", "Grade"],
	["snap", "ima", "Snap"],
	["mcp", "logica", "MCP"],
]

var contar_triangulos := Callable()   # a geometria do mapa (quem tem a vista preenche)
var _valores := {}   # chave -> Label do número
var _icones := {}    # chave -> [CMIcone, Label do nome, Label do número]
var _t := 0.0


func _init() -> void:
	name = "Estatisticas"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, OPACIDADE), CMTema.BORDA, 8, Vector4(10, 8, 12, 8)))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", CMTema.px(8))
	g.add_theme_constant_override("v_separation", CMTema.px(3))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(g)
	for l in LINHAS:
		var ic := CMIcone.new(l[1], 14)
		ic.cor = CMTema.TEXTO_2
		g.add_child(ic)
		var n := Label.new()
		n.text = l[2]
		n.theme_type_variation = "Secundario"
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(n)
		var v := Label.new()
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.custom_minimum_size.x = CMTema.px(64)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(v)
		_valores[l[0]] = v
		_icones[l[0]] = [ic, n, v]
	_linha("mcp", false)


## `dados`: blocos, ativadores, ligacoes (int), grade (String), snap (String), mcp (String, "" esconde).
func mostrar(dados: Dictionary) -> void:
	for k in dados:
		if _valores.has(k):
			_valores[k].text = str(dados[k])
	if dados.has("mcp"):
		_linha("mcp", str(dados["mcp"]) != "")
	_medir()


func _linha(chave: String, ver: bool) -> void:
	for c in _icones[chave]:
		c.visible = ver


func _process(delta: float) -> void:
	if not visible:
		return
	_t -= delta
	if _t <= 0.0:
		_t = INTERVALO
		_medir()


func _medir() -> void:
	_valores["fps"].text = "%d" % Engine.get_frames_per_second()
	_valores["triangulos"].text = _milhar(int(contar_triangulos.call()) if contar_triangulos.is_valid() else 0)


static func _milhar(n: int) -> String:
	if n >= 1000000:
		return "%.1f mi" % (n / 1000000.0)
	if n >= 10000:
		return "%d mil" % (n / 1000)
	return str(n)
