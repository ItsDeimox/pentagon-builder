@tool
class_name CMBuscaComandos
extends PanelContainer
## Busca de comandos (F1 ou F3, como o F3 do Blender): digite parte do nome, setas escolhem, Enter executa.
## Cada comando mostra o atalho à direita.

signal executar_comando(cb: Callable)

const MAX_LINHAS := 12

var _campo: LineEdit
var _lista: VBoxContainer
var _vazio: Label
var _todos: Array = []        # [{nome, atalho, cb}]
var _visiveis: Array = []
var _sel := 0


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(460, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", CMTema.px(6))
	add_child(v)
	_campo = LineEdit.new()
	_campo.placeholder_text = "Buscar comando (Enter executa)"
	_campo.clear_button_enabled = true
	_campo.text_changed.connect(func(_t): _filtrar())
	_campo.gui_input.connect(_tecla_campo)
	v.add_child(_campo)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", CMTema.px(1))
	v.add_child(_lista)
	_vazio = Label.new()
	_vazio.theme_type_variation = "Secundario"
	_vazio.text = "Nenhum comando com esse nome."
	v.add_child(_vazio)


## `comandos`: [{nome: String, atalho: String, cb: Callable}] do que vale agora.
func abrir(comandos: Array) -> void:
	_todos = comandos
	_campo.text = ""
	_filtrar()


func focar() -> void:
	_campo.grab_focus()


const ACENTOS := {"á": "a", "à": "a", "â": "a", "ã": "a", "ä": "a", "é": "e", "ê": "e", "è": "e", "ë": "e", "í": "i", "î": "i", "ï": "i",
	"ó": "o", "ô": "o", "õ": "o", "ö": "o", "ú": "u", "û": "u", "ü": "u", "ç": "c"}


## Minúsculas e sem acento: "Edição" e "edicao" são a mesma busca.
static func _normal(s: String) -> String:
	var t := s.to_lower()
	for k in ACENTOS:
		t = t.replace(k, ACENTOS[k])
	return t


func _filtrar() -> void:
	var palavras := _normal(_campo.text).split(" ", false)
	var achados: Array = []
	for c in _todos:
		var nome := _normal(str(c["nome"]))
		var tudo := nome + " " + _normal(str(c.get("atalho", "")))
		var bate := true
		for p in palavras:
			if not tudo.contains(p):
				bate = false
				break
		if not bate:
			continue
		# Começa pela palavra buscada: sobe na lista.
		var peso := 0 if (palavras.is_empty() or nome.begins_with(palavras[0])) else 1
		achados.append([peso, achados.size(), c])
	achados.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	_visiveis = achados.slice(0, MAX_LINHAS).map(func(a): return a[2])
	_sel = 0
	_desenhar()


func _desenhar() -> void:
	for c in _lista.get_children():
		_lista.remove_child(c)
		c.queue_free()
	_vazio.visible = _visiveis.is_empty()
	for i in _visiveis.size():
		var cmdi: Dictionary = _visiveis[i]
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = str(cmdi["nome"])
		b.custom_minimum_size = CMTema.px(Vector2(0, 28))
		var sel := i == _sel
		if sel:
			b.add_theme_stylebox_override("normal", CMTema.caixa(Color(CMTema.DESTAQUE, 0.28), Color(0, 0, 0, 0), 6, Vector4(10, 4, 10, 4)))
		var atalho := Label.new()
		atalho.text = str(cmdi.get("atalho", ""))
		atalho.theme_type_variation = "Secundario"
		atalho.mouse_filter = Control.MOUSE_FILTER_IGNORE
		atalho.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		atalho.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		atalho.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		atalho.offset_right = -CMTema.px(10.0)
		b.add_child(atalho)
		var idx := i
		b.pressed.connect(func(): _executar(idx))
		b.mouse_entered.connect(func():
			if _sel != idx:
				_sel = idx
				_desenhar())
		_lista.add_child(b)
	_encolher.call_deferred()


## A janela do popup só encolhe se pedirmos: sem isso ela fica do tamanho da lista mais comprida.
func _encolher() -> void:
	var w := get_parent() as Window
	if w and w.visible:
		w.size = Vector2i(w.size.x, 40)


func _tecla_campo(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed:
		return
	match e.keycode:
		KEY_DOWN:
			if not _visiveis.is_empty():
				_sel = (_sel + 1) % _visiveis.size()
				_desenhar()
			_campo.accept_event()
		KEY_UP:
			if not _visiveis.is_empty():
				_sel = (_sel - 1 + _visiveis.size()) % _visiveis.size()
				_desenhar()
			_campo.accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			_executar(_sel)
			_campo.accept_event()


func _executar(i: int) -> void:
	if i < 0 or i >= _visiveis.size():
		return
	executar_comando.emit(_visiveis[i]["cb"])
