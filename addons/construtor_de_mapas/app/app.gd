extends Control
## O construtor como programa: a mesma tela do plugin, numa janela própria, gravando na pasta do usuário.
## O plugin (plugin.gd) e esta cena são as duas cascas; o resto do código é um só.

const TELA := preload("../editor/tela.gd")
const TITULO := "Pentagon Builder"

var tela: CMTela
var _aviso_sair: AcceptDialog


func _ready() -> void:
	CMPastas.app = true
	CMPastas.preparar()
	_migrar_config()
	get_tree().auto_accept_quit = false
	var janela := get_window()
	janela.min_size = Vector2i(1100, 640)
	janela.title = TITULO
	# Tela com DPI alto (4K, notebook): a interface cresce junto, como a escala do editor.
	var escala := clampf(snappedf(DisplayServer.screen_get_dpi() / 96.0, 0.25), 1.0, 2.0)
	if not OS.has_environment("CM_ESCALA"):
		CMTema.definir_escala(escala)
	# O tema do app na janela inteira: qualquer diálogo, menu ou dica fora da tela também sai no estilo dele.
	get_tree().root.theme = CMTema.tema()
	tela = TELA.new()
	tela.name = "Tela"
	add_child(tela)
	tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Um mapa passado na linha de comando (ou arrastado sobre o .exe) já abre.
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a.ends_with(".mapa.json") and FileAccess.file_exists(a):
			tela.abrir(a)
	janela.files_dropped.connect(_soltos)
	# F11 e Alt+Enter: tela cheia em qualquer lugar da janela, antes dos atalhos da tela (o Enter das
	# ferramentas não vê o Alt+Enter).
	var teclas := TeclasGlobais.new()
	teclas.tela = tela
	add_child(teclas)
	# Diagnóstico (medir travadas no .exe, que ignora --script): um nó de script de fora, só se pedido.
	if OS.has_environment("CM_DIAGNOSTICO"):
		var diag = load(OS.get_environment("CM_DIAGNOSTICO"))
		if diag is GDScript:
			add_child(diag.new())
	# Apresentação por cima do editor já montado; na primeira vez, o tutorial em seguida.
	# CM_SEM_ABERTURA (testes, gravações) pula as duas.
	if OS.has_environment("CM_SEM_ABERTURA"):
		return
	var ab := CMAbertura.new()
	ab.sons = tela.sons
	add_child(ab)
	ab.terminou.connect(func():
		if not tela.tutorial_visto():
			tela.abrir_tutorial())
	ab.tocar()
	# Atrás da abertura: compila shaders e pipelines das primeiras interações (sem travadas depois).
	if not OS.has_environment("CM_SEM_AQUECIMENTO"):
		ab.pronto = false
		# A grade de todos os materiais só na primeira abertura de cada versão (depois vêm do cache).
		var versao := str(ProjectSettings.get_setting("application/config/version", ""))
		var c := ConfigFile.new()
		c.load(CMTela.CONFIG)
		var completo := str(c.get_value("geral", "aquecido", "")) != versao or versao == ""
		await CMAquecimento.aquecer(tela, completo)
		if completo:
			c.load(CMTela.CONFIG)
			c.set_value("geral", "aquecido", versao)
			c.save(CMTela.CONFIG)
		if is_instance_valid(ab):
			ab.liberar()


## A 0.1.0 guardava a config em %APPDATA%/Godot/app_userdata/Pentagon Builder; desde a 0.1.1 a pasta é
## %APPDATA%/Pentagon Builder (config/use_custom_user_dir). Na primeira abertura a config antiga vem junto.
static func _migrar_config() -> void:
	var nova := "user://construtor_de_mapas.cfg"
	if FileAccess.file_exists(nova) or not ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		return
	var antiga := OS.get_config_dir().path_join("Godot/app_userdata").path_join(TITULO).path_join("construtor_de_mapas.cfg")
	if FileAccess.file_exists(antiga):
		DirAccess.copy_absolute(antiga, ProjectSettings.globalize_path(nova))


## Arquivos arrastados para a janela: mapa abre; modelo e imagem entram na biblioteca.
func _soltos(arquivos: PackedStringArray) -> void:
	for a in arquivos:
		var c := a.replace("\\", "/")
		if c.ends_with(".mapa.json"):
			tela.abrir(c)
		else:
			tela.importar(c)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	if tela == null or not tela.sujo:
		get_tree().quit()
		return
	if _aviso_sair == null:
		_aviso_sair = _montar_aviso_sair()
	_aviso_sair.popup_centered()
	tela.sons.tocar("menu_abrir")


## "Sair com alterações não salvas": no estilo dos painéis do app. Salvar e sair (principal), Sair sem
## salvar e Cancelar; Esc cancela.
func _montar_aviso_sair() -> AcceptDialog:
	var d := AcceptDialog.new()
	d.ok_button_text = "Salvar e sair"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(CMTema.px(4.0)))
	var l := Label.new()
	l.text = "O mapa tem alterações que ainda não foram salvas."
	v.add_child(l)
	var l2 := Label.new()
	l2.text = "Se sair sem salvar, elas se perdem."
	l2.theme_type_variation = "Secundario"
	v.add_child(l2)
	CMTema.dialogo_painel(d, "Sair do Pentagon Builder?", v)
	var sem := d.add_button("Sair sem salvar", false, "sem_salvar")
	sem.set_meta("perigo", true)
	d.custom_action.connect(func(a: StringName):
		if a == &"sem_salvar":
			get_tree().quit())
	d.confirmed.connect(_salvar_e_sair)
	# Ordem: "Sair sem salvar" sozinho à esquerda (a saída destrutiva longe da principal); Cancelar e
	# Salvar e sair juntos à direita, a principal na ponta.
	var ok := d.get_ok_button()
	var linha := ok.get_parent()
	var cancelar: Button
	for c in linha.get_children():
		if c is Button and c != ok and c != sem:
			cancelar = c
		elif not (c is Button):
			c.hide()
	linha.add_theme_constant_override("separation", int(CMTema.px(8.0)))
	linha.move_child(sem, 0)
	var vao := Control.new()
	vao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vao.custom_minimum_size.x = CMTema.px(24.0)
	linha.add_child(vao)
	linha.move_child(vao, 1)
	if cancelar:
		linha.move_child(cancelar, 2)
	linha.move_child(ok, linha.get_child_count() - 1)
	add_child(d)
	return d


func _salvar_e_sair() -> void:
	tela._salvar()
	if not tela.sujo:
		get_tree().quit()
		return
	# Mapa sem arquivo ainda: o diálogo de salvar abriu; sai quando o arquivo for gravado.
	tela._dialogo.file_selected.connect(func(_c: String):
		if not tela.sujo:
			get_tree().quit(), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


## F11 e Alt+Enter alternam a tela cheia. Fica depois da tela na árvore: o _input dela chega antes.
class TeclasGlobais:
	extends Node
	var tela: CMTela

	func _input(e: InputEvent) -> void:
		if CMTela.e_tecla_tela_cheia(e):
			get_viewport().set_input_as_handled()
			tela.alternar_tela_cheia()
