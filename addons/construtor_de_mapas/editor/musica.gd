@tool
class_name CMMusica
extends PanelContainer
## Música de fundo do construtor (a UI é o painel de ambiente; o widget próprio abaixo fica escondido). Antes: um clique
## liga e abre a barrinha (tocar/pausar, próxima, volume) e outro clique desliga e recolhe. As faixas
## (as que vierem em sons/musica/ e as que o usuário puser na pasta dele, "Minhas músicas") tocam em sequência e voltam ao começo da lista.
## Respeita os sons de UI (CMSons): com os sons mudos a música também cala, e o volume geral deles
## multiplica o da música. A tela grava `ligado` e `volume` na config ("geral/musica*").

const PASTA := "res://addons/construtor_de_mapas/sons/musica/"
## A categoria com os .ogg/.mp3/.wav do próprio usuário (a pasta está em `pasta_do_usuario`).
const ID_MINHAS := "minhas"
const EXT_AUDIO := ["ogg", "mp3", "wav"]
## [arquivo, título]. Ordem de tocar.
const FAIXAS := []
## Estilos por sensação: [{id, nome, dica, faixas: [[arquivo, título], …]}]. Vazio = só FAIXAS, sem seletor.
## O botão com o nome do estilo, na barrinha, abre um menu (CMMenuRapido, com letra de atalho) para trocar.
const ESTILOS := [
	{"id": "outono", "nome": "Outono", "dica": "Suave e aconchegante: piano, rhodes, vassourinha e chuva na janela",
		"faixas": [["vela_1.ogg", "Vela I"], ["vela_2.ogg", "Vela II"], ["chuva_1.ogg", "Chuva I"],
			["chuva_2.ogg", "Chuva II"], ["lanterna_1.ogg", "Lanterna I"], ["lanterna_2.ogg", "Lanterna II"],
			["neblina_1.ogg", "Neblina I"], ["neblina_2.ogg", "Neblina II"], ["vagalume_1.ogg", "Vagalume I"],
			["vagalume_2.ogg", "Vagalume II"]]},
]
## Categorias que ainda não têm faixas no addon: o menu mostra apagadas, com a dica do que falta.
const ESTILOS_EM_BREVE := [
	{"id": "nebulosa", "nome": "Nebulosa", "dica": "Cordas e pads devagar, em tom menor: calmo e espacial (faixas ainda não baixadas)"},
]
var estilos: Array = ESTILOS.duplicate()
var estilo := ""
## Lista em uso (os testes trocam por faixas próprias; um item pode trazer o AudioStream pronto no lugar do arquivo).
var faixas: Array = FAIXAS.duplicate()

const BUS := "Musica"
## Passa-baixa do bus: corta os agudos acima disto (o "abafado" de rádio lo-fi).
const CORTE_HZ := 4000.0
const REVERB_WET := 0.15
const FADE := 1.2         # ligar, desligar e subir depois de trocar
const FADE_TROCA := 0.8   # descer antes de trocar de faixa
const FADE_PAUSA := 0.4
## Reforço fixo: as faixas lo-fi são baixinhas (média −16 dB) e o passa-baixa ainda tira brilho.
const GANHO_DB := 2.0

signal mudou   # ligado, volume ou faixa: a tela grava a config
## Para a UI do player: começou a tocar outra faixa (categoria = id do estilo, indice na lista dela).
signal faixa_mudou(categoria: String, indice: int, titulo: String)
## Tocando/pausado/desligado mudou (a UI troca o ícone de tocar/pausar).
signal estado_mudou(tocando: bool)

var sons: CMSons
var ligado := false
var volume := 0.5
var tocando := false
var faixa := 0
var player: AudioStreamPlayer
var _bt_nota: Button
var _bt_rotulo: Button
var _barra: HBoxContainer
var _bt_tocar: Button
var _titulo: Label
var _slider: HSlider
var _bt_estilo: Button
var _menu_estilo: CMMenuRapido
var _mudo_antes := false
var _tocando_avisado := false
## 0..1: multiplica o volume nos fades de ligar, desligar, pausar e trocar de faixa.
var _fade := 0.0
var _tw: Tween
var _bus_criado := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.92), CMTema.BORDA, 14, Vector4(4, 3, 8, 3)))
	player = AudioStreamPlayer.new()
	player.name = "Player"
	_bus_criado = AudioServer.get_bus_index(BUS) < 0
	garantir_bus()
	player.bus = BUS
	player.finished.connect(proxima.bind(true))
	add_child(player)
	_so_o_que_existe()
	_varrer_minhas()
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 4)
	add_child(linha)
	_bt_nota = _botao("nota", "Música (liga e desliga)")
	_bt_nota.pressed.connect(func(): definir(not ligado))
	linha.add_child(_bt_nota)
	# Desligado, a nota sozinha passava despercebida: o nome ao lado deixa claro que é o rádio.
	_bt_rotulo = Button.new()
	_bt_rotulo.flat = true
	_bt_rotulo.focus_mode = Control.FOCUS_NONE
	_bt_rotulo.text = "Música"
	_bt_rotulo.tooltip_text = "Liga a música"
	_bt_rotulo.add_theme_font_size_override("font_size", 13)
	_bt_rotulo.pressed.connect(func(): definir(true))
	linha.add_child(_bt_rotulo)
	_barra = HBoxContainer.new()
	_barra.add_theme_constant_override("separation", 2)
	linha.add_child(_barra)
	_bt_estilo = Button.new()
	_bt_estilo.flat = true
	_bt_estilo.focus_mode = Control.FOCUS_NONE
	_bt_estilo.add_theme_font_size_override("font_size", 12)
	_bt_estilo.add_theme_color_override("font_color", CMTema.TEXTO)
	_bt_estilo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bt_estilo.pressed.connect(abrir_estilos)
	_barra.add_child(_bt_estilo)
	_titulo = Label.new()
	_titulo.custom_minimum_size.x = 110
	_titulo.clip_text = true
	_titulo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_titulo.add_theme_color_override("font_color", CMTema.TEXTO_2)
	_titulo.add_theme_font_size_override("font_size", 12)
	_titulo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_barra.add_child(_titulo)
	_bt_tocar = _botao("pausar", "Tocar / pausar")
	_bt_tocar.pressed.connect(func(): pausar(tocando))
	_barra.add_child(_bt_tocar)
	var bt_prox := _botao("proxima", "Próxima faixa")
	bt_prox.pressed.connect(proxima)
	_barra.add_child(bt_prox)
	_slider = HSlider.new()
	_slider.custom_minimum_size = Vector2(70, 0)
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.01
	_slider.tooltip_text = "Volume da música"
	_slider.value = volume
	_slider.value_changed.connect(func(v):
		volume = v
		_aplicar_volume()
		mudou.emit())
	_barra.add_child(_slider)
	_atualizar()


## Troca o estilo: as faixas passam a ser as dele, do começo; tocando, desce o volume, troca e sobe.
func definir_estilo(id: String, avisar: bool = true) -> void:
	var e := _estilo_por_id(id)
	if e.is_empty():
		return
	estilo = str(e["id"])
	faixas = (e.get("faixas", []) as Array).duplicate()
	faixa = 0
	if ligado and player and player.playing:
		_fade_para(0.0, FADE_TROCA, func():
			_tocar_faixa(0)
			_fade_para(1.0, FADE))
	elif ligado and faixas.is_empty():
		definir(false, false)
	_atualizar()
	if avisar:
		mudou.emit()


## Onde o usuário põe as músicas dele: a pasta do programa (Documentos) ou, no editor, res://minhas_musicas/.
static func pasta_do_usuario() -> String:
	return CMPastas.musicas() if CMPastas.app else "res://minhas_musicas"


## Tira da lista os estilos embutidos cujas faixas não vieram (o pacote público não traz músicas).
func _so_o_que_existe() -> void:
	estilos = estilos.filter(func(e): return (e.get("faixas", []) as Array).any(
		func(f): return f[0] is AudioStream or ResourceLoader.exists(PASTA + str(f[0])) or FileAccess.file_exists(PASTA + str(f[0]))))


## A categoria "Minhas músicas": entra quando há arquivos na pasta do usuário, ou quando não sobrou mais nada
## (aí aparece vazia, com o caminho da pasta na dica).
func _varrer_minhas() -> void:
	var pasta := pasta_do_usuario()
	var lista: Array = []
	for a in CMPastas.listar(pasta):
		var nome: String = a["nome"]
		if not a["pasta"] and nome.get_extension().to_lower() in EXT_AUDIO:
			lista.append([pasta.path_join(nome), nome.get_basename().replace("_", " ")])
	lista.sort_custom(func(x, y): return str(x[1]).naturalnocasecmp_to(str(y[1])) < 0)
	var outros := estilos.filter(func(e): return str(e.get("id", "")) != ID_MINHAS)
	if not lista.is_empty() or outros.is_empty():
		outros.append({"id": ID_MINHAS, "nome": "Minhas músicas",
			"dica": "Os seus .ogg, .mp3 e .wav. Pasta: %s" % ProjectSettings.globalize_path(pasta) if pasta.begins_with("res://") else "Os seus .ogg, .mp3 e .wav. Pasta: %s" % pasta,
			"faixas": lista})
	estilos = outros
	if estilo == ID_MINHAS:
		faixas = lista.duplicate()
		faixa = clampi(faixa, 0, maxi(faixas.size() - 1, 0))


## Sem estilo escolhido (ou um que saiu da lista), fica o primeiro.
func _garantir_estilo() -> void:
	if not estilos.is_empty() and _estilo_por_id(estilo).is_empty():
		estilo = str(estilos[0]["id"])
		faixas = (estilos[0].get("faixas", []) as Array).duplicate()
		faixa = 0


func _estilo_por_id(id: String) -> Dictionary:
	for e in estilos:
		if str(e.get("id", "")) == id:
			return e
	return {}


func nome_do_estilo() -> String:
	return str(_estilo_por_id(estilo).get("nome", ""))


## Menu de estilos logo abaixo do botão (o ponto marca o estilo em uso; a letra sublinhada escolhe).
func abrir_estilos() -> void:
	if estilos.is_empty() or get_parent() == null:
		return
	if _menu_estilo == null:
		_menu_estilo = CMMenuRapido.new()
		_menu_estilo.name = "MenuEstilo"
		_menu_estilo.id_pressed.connect(func(i): definir_estilo(str(estilos[i]["id"])))
		if sons:
			_menu_estilo.about_to_popup.connect(func(): sons.tocar("menu_abrir"))
			_menu_estilo.popup_hide.connect(func(): sons.tocar("menu_fechar"))
		get_parent().add_child(_menu_estilo)
	_menu_estilo.clear()
	_menu_estilo.add_separator("Estilo de música")
	for i in estilos.size():
		_menu_estilo.add_item(str(estilos[i]["nome"]), i)
		if str(estilos[i]["id"]) == estilo:
			_menu_estilo.set_item_icon(_menu_estilo.item_count - 1, _ponto())
	var pai := get_parent() as Control
	var pos := _bt_estilo.global_position - pai.global_position + Vector2(0, _bt_estilo.size.y + 4)
	_menu_estilo.abrir(pos)


static var _tex_ponto: Texture2D
static func _ponto() -> Texture2D:
	if _tex_ponto == null:
		var n := 12
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
				img.set_pixel(x, y, Color(1, 1, 1, clampf(3.2 - d, 0.0, 1.0)))
		_tex_ponto = ImageTexture.create_from_image(img)
	return _tex_ponto


## Liga (começa a tocar subindo o volume) ou desliga (desce o volume e só então para).
func definir(liga: bool, avisar: bool = true) -> void:
	_garantir_estilo()
	var antes := ligado
	ligado = liga and not faixas.is_empty()
	if player == null:
		return
	if ligado and not (antes and player.playing):
		_tocar_faixa(faixa)
		_fade_para(1.0, FADE)
	elif not ligado:
		tocando = false
		_fade_para(0.0, FADE, func(): player.stop())
	_atualizar()
	if avisar:
		mudou.emit()


func definir_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	if _slider:
		_slider.set_value_no_signal(volume)
	_aplicar_volume()


## pausa=true pausa, false continua (as duas com um fade curto).
func pausar(pausa: bool) -> void:
	if not ligado:
		return
	tocando = not pausa
	if pausa:
		_fade_para(0.0, FADE_PAUSA, func(): player.stream_paused = true)
	else:
		player.stream_paused = false
		if not player.playing:
			player.play()
		_fade_para(1.0, FADE_PAUSA)
	_atualizar()


## Próxima faixa: desce o volume, troca e sobe de novo. `do_fim`: a faixa acabou sozinha (sem descer).
func proxima(do_fim: bool = false) -> void:
	if not ligado or faixas.is_empty():
		return
	faixa = (faixa + 1) % faixas.size()
	var trocar := func():
		_tocar_faixa(faixa)
		_fade_para(1.0, FADE)
	if do_fim or not player.playing:
		_fade = 0.0
		trocar.call()
	else:
		_fade_para(0.0, FADE_TROCA, trocar)
	_atualizar()
	mudou.emit()


## API do player para a UI ------------------------------------------------------------------------------

## Categorias e faixas, para as capas: [{id, nome, dica, em_breve, faixas: [{indice, titulo}]}].
## As "em breve" (sem faixas no addon) vêm no fim com faixas vazias.
func categorias() -> Array:
	var r: Array = []
	_varrer_minhas()
	for e in estilos:
		var fs: Array = []
		var lista: Array = e.get("faixas", [])
		for i in lista.size():
			fs.append({"indice": i, "titulo": str(lista[i][1])})
		r.append({"id": str(e["id"]), "nome": str(e["nome"]), "dica": str(e.get("dica", "")), "em_breve": false, "faixas": fs})
	# "Em breve" só faz sentido ao lado das faixas que vêm junto.
	var com_faixas_proprias := estilos.any(func(x): return str(x.get("id", "")) != ID_MINHAS)
	for e in (ESTILOS_EM_BREVE if com_faixas_proprias else []):
		r.append({"id": str(e["id"]), "nome": str(e["nome"]), "dica": str(e.get("dica", "")), "em_breve": true, "faixas": []})
	return r


## Toca a faixa `indice` da categoria (troca de categoria se precisar), com o fade de troca. Liga se desligado.
func tocar_faixa(categoria: String, indice: int) -> void:
	var e := _estilo_por_id(categoria)
	if e.is_empty() or (e.get("faixas", []) as Array).is_empty():
		return
	estilo = categoria
	faixas = (e["faixas"] as Array).duplicate()
	faixa = clampi(indice, 0, faixas.size() - 1)
	_trocar_para(faixa)


## Anterior: com mais de 3 s tocados volta ao começo da faixa; senão vai para a de antes (dá a volta).
func anterior() -> void:
	if faixas.is_empty():
		return
	if ligado and player.playing and player.get_playback_position() > 3.0:
		player.seek(0.0)
		return
	_trocar_para((faixa - 1 + faixas.size()) % faixas.size())


## Tocar/pausar num botão só: desligado liga; tocando pausa; pausado continua.
func alternar_tocar() -> void:
	alternar_pausa()


## Clique numa faixa da lista da capa (mesmo que tocar_faixa).
func tocar_faixa_de(estilo_id: String, i: int) -> void:
	tocar_faixa(estilo_id, i)


func alternar_pausa() -> void:
	if not ligado:
		definir(true)
	else:
		pausar(tocando)


## Posição e duração da faixa atual em segundos (barra de progresso).
func posicao() -> float:
	return player.get_playback_position() if player and player.playing else 0.0


func duracao() -> float:
	return player.stream.get_length() if player and player.stream else 0.0


func _trocar_para(i: int) -> void:
	faixa = i
	var antes := ligado
	ligado = true
	if antes and player.playing and not player.stream_paused:
		_fade_para(0.0, FADE_TROCA, func():
			_tocar_faixa(faixa)
			_fade_para(1.0, FADE))
	else:
		_fade = 0.0
		_tocar_faixa(faixa)
		_fade_para(1.0, FADE)
	_atualizar()
	mudou.emit()


func titulo_atual() -> String:
	return str(faixas[faixa][1]) if faixa < faixas.size() else ""


## Independente dos sons de UI: cada um tem o seu slider e o seu mudo no painel Áudio.
func volume_efetivo() -> float:
	return volume


## Bus "Musica": passa-baixa (abafa: corta os agudos acima de CORTE_HZ) e reverb ambiente leve.
## Criado só em tempo de execução, se o projeto não tiver um; sai junto com o player.
static func garantir_bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = CORTE_HZ
	lp.resonance = 0.5
	AudioServer.add_bus_effect(i, lp)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.85
	rv.damping = 0.6
	rv.spread = 1.0
	rv.hipass = 0.2
	rv.dry = 1.0
	rv.wet = REVERB_WET
	rv.predelay_msec = 40.0
	AudioServer.add_bus_effect(i, rv)
	return i


func _exit_tree() -> void:
	if _bus_criado:
		var i := AudioServer.get_bus_index(BUS)
		if i >= 0:
			AudioServer.remove_bus(i)
		_bus_criado = false


func _fade_para(alvo: float, dur: float, depois: Callable = Callable()) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	set_process(true)
	_tw = create_tween()
	_tw.tween_property(self, "_fade", alvo, dur * absf(alvo - _fade) if dur > 0.0 else 0.0)
	_tw.tween_callback(func():
		if depois.is_valid():
			depois.call()
		_aplicar_volume()
		set_process(ligado))


func _tocar_faixa(i: int) -> void:
	if faixas.is_empty():
		return
	faixa = clampi(i, 0, faixas.size() - 1) if i < faixas.size() else 0
	player.stream = _carregar(faixas[faixa][0])
	player.stream_paused = false
	_aplicar_volume()
	player.play()
	tocando = true
	faixa_mudou.emit(estilo, faixa, titulo_atual())


func _carregar(item) -> AudioStream:
	if item is AudioStream:
		return item
	var arquivo := str(item)
	var caminho := arquivo if CMPastas.eh_arquivo(arquivo) else PASTA + arquivo
	if ResourceLoader.exists(caminho):
		return load(caminho)
	if not FileAccess.file_exists(caminho):
		return null
	# Ainda não importado pelo editor: lê o arquivo cru.
	match caminho.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(caminho)
		"wav":
			return AudioStreamWAV.load_from_file(caminho)
	return AudioStreamOggVorbis.load_from_file(caminho)


func _aplicar_volume() -> void:
	if player == null:
		return
	var v := volume_efetivo()
	player.volume_db = linear_to_db(maxf(v * _fade, 0.0001)) + GANHO_DB
	# Mudo dos sons: a música pausa sem perder o ponto e volta junto.
	var mudo := v <= 0.0001
	if ligado and mudo != _mudo_antes:
		player.stream_paused = mudo or not tocando
	_mudo_antes = mudo


func _process(_dt: float) -> void:
	_aplicar_volume()


func faixas_vazias() -> bool:
	return faixas.is_empty() and estilos.is_empty()


func _atualizar() -> void:
	if _barra == null:
		return
	_barra.visible = ligado
	_bt_rotulo.visible = not ligado and not faixas_vazias()
	_garantir_estilo()
	_bt_estilo.visible = not estilos.is_empty()
	_bt_estilo.text = nome_do_estilo() + "  ▾"
	_bt_estilo.tooltip_text = "Estilo de música: %s\n%s" % [nome_do_estilo(), str(_estilo_por_id(estilo).get("dica", ""))]
	_titulo.text = titulo_atual()
	_titulo.tooltip_text = _titulo.text
	(_bt_tocar.get_child(0) as _Desenho).nome = "pausar" if tocando else "tocar"
	(_bt_nota.get_child(0) as _Desenho).ativo = ligado
	if not (_tw and _tw.is_running()):
		set_process(ligado)
	reset_size()
	var t := ligado and tocando
	if t != _tocando_avisado:
		_tocando_avisado = t
		estado_mudou.emit(t)


func _botao(icone: String, dica: String) -> Button:
	var b := Button.new()
	b.flat = true
	b.tooltip_text = dica
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(24, 24)
	var d := _Desenho.new()
	d.nome = icone
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(d)
	return b


## Ícones do player desenhados à mão (nota, tocar, pausar, próxima).
class _Desenho extends Control:
	var nome := "":
		set(v):
			nome = v
			queue_redraw()
	var ativo := false:
		set(v):
			ativo = v
			queue_redraw()

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := (size - Vector2(s, s)) * 0.5
		var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * s
		var c := CMTema.DESTAQUE if ativo else CMTema.TEXTO
		match nome:
			"nota":
				draw_circle(P.call(0.36, 0.7), s * 0.11, c)
				draw_circle(P.call(0.68, 0.62), s * 0.11, c)
				draw_line(P.call(0.46, 0.7), P.call(0.46, 0.26), c, 1.6, true)
				draw_line(P.call(0.78, 0.62), P.call(0.78, 0.2), c, 1.6, true)
				draw_line(P.call(0.46, 0.26), P.call(0.78, 0.2), c, 2.4, true)
			"tocar":
				draw_colored_polygon(PackedVector2Array([P.call(0.36, 0.28), P.call(0.36, 0.72), P.call(0.72, 0.5)]), c)
			"pausar":
				draw_rect(Rect2(P.call(0.34, 0.3), Vector2(0.1, 0.4) * s), c)
				draw_rect(Rect2(P.call(0.56, 0.3), Vector2(0.1, 0.4) * s), c)
			"proxima":
				draw_colored_polygon(PackedVector2Array([P.call(0.3, 0.3), P.call(0.3, 0.7), P.call(0.6, 0.5)]), c)
				draw_rect(Rect2(P.call(0.62, 0.3), Vector2(0.08, 0.4) * s), c)
