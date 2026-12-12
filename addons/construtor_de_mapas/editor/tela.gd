@tool
class_name CMTela
extends Control
## Tela principal do construtor: vista 3D, barra de ferramentas, painéis e atalhos.
## Funciona dentro do editor (aba "Mapa") e sozinha (editor/tela_teste.tscn).

## Ferramentas de construção (barra de baixo). Q abre a lista delas no cursor.
const FERRAMENTAS := [
	{"id": "bloco", "tecla": KEY_1, "icone": "bloco", "nome": "Bloco", "atalho": "1"},
	{"id": "traco", "tecla": KEY_2, "icone": "traco", "nome": "Muro, cerca, parede", "atalho": "2"},
	{"id": "modelo", "tecla": KEY_3, "icone": "modelo", "nome": "Biblioteca: primitivos, presets e modelos", "atalho": "3"},
	# Ativador e ouvinte não ficam na barra (estão no Shift+A, no botão direito e nos componentes);
	# as teclas 4 e 5 continuam valendo.
	{"id": "ativador", "tecla": KEY_4, "icone": "ativador", "nome": "Ativador", "atalho": "4", "barra": false},
	{"id": "ouvinte", "tecla": KEY_5, "icone": "ouvinte", "nome": "Ouvinte", "atalho": "5", "barra": false},
	{"id": "terreno", "tecla": KEY_7, "icone": "terreno", "nome": "Terreno e escultura: sobe, baixa, suaviza, aplaina, ruído e pinta camadas", "atalho": "7"},
	{"id": "pincel", "tecla": KEY_6, "icone": "pincel", "nome": "Pincel de props: espalha capim, pedras, flores sobre os blocos", "atalho": "6"},
	{"id": "borracha", "tecla": KEY_9, "icone": "borracha", "nome": "Borracha", "atalho": "9"},
]
## Ferramentas de transformação (barra do topo), como na caixa de ferramentas do Blender.
## W pega Selecionar (e de novo alterna o tipo de seleção); Shift+Espaço abre a lista.
const TRANSFORMACAO := [
	{"id": "selecionar", "icone": "selecionar", "nome": "Selecionar", "atalho": "W", "tecla": KEY_W},
	{"id": "mover", "icone": "mover", "nome": "Mover", "atalho": "G", "tecla": KEY_G},
	{"id": "girar", "icone": "girar", "nome": "Girar", "atalho": "R", "tecla": KEY_R},
	{"id": "escalar", "icone": "escalar", "nome": "Escalar", "atalho": "S", "tecla": KEY_S},
	{"id": "transformar", "icone": "transformar", "nome": "Transformar", "atalho": "Shift+Espaço", "tecla": KEY_NONE},
]
const MODOS_SELECAO := [
	{"id": "vertice", "icone": "vertice", "nome": "Vértice", "tecla": KEY_1},
	{"id": "aresta", "icone": "aresta", "nome": "Aresta", "tecla": KEY_2},
	{"id": "face", "icone": "face", "nome": "Face", "tecla": KEY_3},
]
const PASSOS_GRADE := [0.125, 0.25, 0.5, 1.0, 2.0, 3.0, 4.0, 8.0]
const CONFIG := "user://construtor_de_mapas.cfg"

var cmd: CMComandos
var vista: CMVista
var ponte: CMPonteMCP
var sons: CMSons
var miniaturas: CMMiniaturas

var ferramenta := "selecionar"
var opcao := {"bloco": "caixa", "traco": "", "ativador": "botao", "ouvinte": "porta_deslizante"}
var giro_pincel := 0
var snap := true
## Orientação da construção de blocos: "chao" (como sempre: na altura do que está embaixo), "normal" (rente à face
## apontada, parede, rampa de lado ou topo) ou "grade" (altura presa à grade global). Tecla N alterna; vai para a config.
var orient_colocar := "chao"
const ORIENTACOES := {"chao": "Chão", "normal": "Normal da superfície", "grade": "Grade"}
## A roda mudou a velocidade do voo: grava na configuração quando o botão direito soltar.
var _voo_vel_mudou := false
## Alvo do snap (como no Blender): vértice, aresta e face, no menu do ímã ou com Ctrl+Shift+Tab.
var snap_modos := {"vertice": true, "aresta": false, "face": false}
## Espaço dos eixos de mover, girar e escalar (botão da barra; a tecla do eixo de novo troca): "global" ou "local".
var espaco := "global"
var _bt_espaco: Button
var _bt_orient: Button        # orientação da construção (Chão, Normal, Grade), na barra do topo
var _icone_orient: CMIcone
## Modo edição (Tab): partes dos blocos em `editando`. modo_sel: vertice, aresta ou face.
var modo_edicao := false
var modo_sel := "vertice"
var editando: Array = []
var partes := {}            # {id: [cantos 0..7]}
## Atalhos de transformação: "Modelo" (Blender: G/R/S, W seleciona) ou "Godot" (Q seleciona, W move,
## E gira, R escala, como no editor da Godot). Clicar numa ferramenta de transformação da barra liga o Godot.
var atalhos_godot := false
var _bt_atalhos: Button
var transformar: CMTransformar
var edicao_malha: CMEdicaoMalha
var espelho_vista: CMEspelhoVista
var pincel: CMFerramentaPincel
var _painel_pincel: CMPainelPincel
var terreno: CMFerramentaTerreno
var _painel_terreno: CMPainelTerreno
var _sel_terreno: Array = []   # blocos que estavam selecionados ao entrar no terreno (para "Esculpir")
var sujo := false
var simulando := false

var _vp: SubViewport
var _superficie: CMSuperficie
var _barra: PanelContainer
var _bt_vista: MenuButton
## Rodas de opções (Z e Shift+A): abrem na hora; a tecla apertada fica aqui até ser solta.
const TOQUE_RODA := 0.18   # soltar antes disso, sem apontar, é um toque (Shift+A pega a recente)
var _roda: CMRoda
var _roda_espera := {}
## Roda de construção (Shift+A, o único jeito de adicionar): a última coisa colocada (fica em cima) e
## os favoritos (à esquerda), no config.
var _ultima_construcao := ""
var _favoritos: Array = []
var _icone_vista: CMIcone
var _menu_vista: PopupMenu
var _botoes := {}
var _barra_opcoes: PanelContainer
var _caixa_opcoes: HBoxContainer
var _bt_logica: Button
var _bt_simular: Button
var _topo: PanelContainer
var _nome_mapa: Label
var _ponto_sujo: Control
var _menu_arquivo: PopupMenu
var _estat: CMEstatisticas   # painel de estatísticas (Visualização > Estatísticas), escondido por padrão
var _rodape_dir: Label        # dica do que se está fazendo (e a lista de atalhos, se ligada)
## Lista de atalhos no rodapé quando nada está acontecendo (Visualização > Dicas de atalho).
var dicas_atalho := false
var _aviso: PanelContainer
var _aviso_texto: Label
var _aviso_tw: Tween
var _pill_sim: PanelContainer
var _painel_modelos: CMPainelModelos
var _explorador: CMExplorador
var _barra_topo: PanelContainer
var _bt_modo: Button
var _botoes_modo_sel := {}
var _bt_ima: Button
var _bt_subtrair: Button
var _barra_modos_sel: CMBarraDeslizante
var _deslizantes: Array = []   # barras com fundo deslizante (um botão marcado em cada)
var _menu_snap: PopupMenu
var _ret_sel: Panel
var _bt_explorador: Button
var _painel_props: CMPainelProps
## "Clima de jogo" da vista (céu, neblina, luz quente, vinheta, poeira) e a música de fundo; os dois se
## escolhem no painel de ambiente (CMPainelAmbiente), aberto pelo menu da vista.
var clima: CMClima
var musica: CMMusica
var ambiente: CMPainelAmbiente
const MENU_ESTAT := 90    # ids do menu da vista: 90 estatísticas, 91 dicas de atalho
const MENU_DICAS := 91
const MENU_TELA_CHEIA := 92   # só no programa: F11 ou Alt+Enter
const MENU_CLIMA := 100   # ids do menu da vista: 100 abre o painel de ambiente na aba Clima
const MENU_MUSICA := 200  # 200 abre o painel de ambiente na aba Música
## "Ajustar última operação" (canto de baixo à esquerda): refaz a ponte e outras operações com novos valores.
var painel_op: CMPainelOp
var _seletor: PopupPanel
var _seletor_lista: CMPainelModelos
var _seletor_ids: Array = []
var _busca_popup: PopupPanel
var _busca_cmd: CMBuscaComandos
var _seletor_mat: PopupPanel
var _painel_mat: CMPainelMateriais
var _mat_ids: Array = []
var _mat_faces: Array = []
var _vinheta: CMVinhetaEdicao
var _ponto_biblioteca = null   # Vector3 do "Colocar modelo aqui…" (o clique na Biblioteca põe a peça ali)
var _menu_ctx: CMMenuRapido   # X, M e botão direito: desenhado na tela (cantos redondos, letra de atalho)
var _menu_acoes: Array = []
var _dialogo: FileDialog
var _dialogo_acao := ""

var _arrasto := {}
var _mouse := Vector2.ZERO
var _ultimo_clique := {}   # {pos, ids}: clicar de novo no mesmo ponto passa ao objeto de trás
## Parte selecionada dentro do traço: {traco, indice} (portão/abertura) ou {traco, parte} ("p0" ponto, "s1" trecho).
var parte_sel: Dictionary = {}
var _menu_pos := Vector3.ZERO
var _som_cascata_t := 0
var _altura_ultima := {"caixa": 3.0, "cunha": 1.0, "escada": 3.0, "cilindro": 3.0, "esfera": 2.0, "plano": 0.02, "vao": 2.2}


func _ready() -> void:
	# O editor traduz sozinho os textos dos plugins ("Preset" virava "Predefinição").
	# A interface já é escrita em português: nada aqui passa pela tradução do editor.
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if OS.has_environment("CM_ESCALA"):
		CMTema.definir_escala(float(OS.get_environment("CM_ESCALA")))
	elif Engine.is_editor_hint():
		# Pelo singleton: o nome EditorInterface não existe no programa exportado e a tela nem compilava.
		CMTema.definir_escala(Engine.get_singleton("EditorInterface").get_editor_scale())
	theme = CMTema.tema()
	get_tree().node_added.connect(_no_adicionado)
	transformar = CMTransformar.new(self)
	edicao_malha = CMEdicaoMalha.new()
	edicao_malha.tela = self
	pincel = CMFerramentaPincel.new()
	pincel.tela = self
	terreno = CMFerramentaTerreno.new()
	terreno.tela = self
	clip_contents = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	focus_mode = Control.FOCUS_NONE
	cmd = CMComandos.new()
	cmd.mudou.connect(_mapa_mudou)
	sons = CMSons.new()
	add_child(sons)
	# O elástico dos arrastos só soa enquanto algo que estica está em andamento (soltar/confirmar/cancelar o encerra).
	sons.ainda_ativo = func(): return not _arrasto.is_empty() or (transformar != null and transformar.ativo) or (edicao_malha != null and edicao_malha.interativo())
	sons.passo_grade = _passo   # com snap, o elástico só avança quando o valor alinhado muda de casa
	miniaturas = CMMiniaturas.new()
	add_child(miniaturas)
	_montar_vista()
	_montar_interface()
	_montar_roda()
	ponte = CMPonteMCP.new()
	ponte.tratar = _tratar_mcp
	add_child(ponte)
	_carregar_config()
	_selecionar_ferramenta("selecionar")
	vista.reconstruir()
	_atualizar_tudo()


# --- montagem -------------------------------------------------------------------

func _montar_vista() -> void:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cont)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_vp.positional_shadow_atlas_size = 2048
	_vp.audio_listener_enable_3d = false
	cont.add_child(_vp)
	_vinheta = CMVinhetaEdicao.new()   # laranja nas bordas no modo edição (segue o fade do acento)
	add_child(_vinheta)
	vista = CMVista.new()
	vista.cmd = cmd
	_vp.add_child(vista)
	clima = CMClima.em(vista)
	musica = CMMusica.new()
	musica.name = "Musica"
	musica.sons = sons
	add_child(musica)
	musica.mudou.connect(_salvar_config)
	musica.mudou.connect(_atualizar_menu_musica)
	musica.visible = false   # sem botão na vista: o player fica no painel de ambiente
	vista.ativador_disparou.connect(func(_id): sons.tocar("disparo"))
	vista.peca_surgiu.connect(func(n):
		var agora := Time.get_ticks_msec()
		if agora - _som_cascata_t > 35:
			_som_cascata_t = agora
			sons.tocar("encaixar", 0.85 + minf(n, 24) * 0.025))
	_superficie = CMSuperficie.new()
	_superficie.tela = self
	_superficie.set_anchors_preset(Control.PRESET_FULL_RECT)
	_superficie.mouse_filter = Control.MOUSE_FILTER_STOP
	_superficie.focus_mode = Control.FOCUS_CLICK
	add_child(_superficie)


## Popups (menus, listas, dicas) da tela ganham fundo transparente: cantos arredondados sem preto.
func _no_adicionado(n: Node) -> void:
	if n is CMMenuRapido and is_ancestor_of(n):
		n.popup_hide.connect(_menu_fechou)
		n.id_pressed.connect(_menu_escolheu.unbind(1))
		return
	if not (n is Window) or n is AcceptDialog or n is FileDialog:
		return
	var nosso := is_ancestor_of(n)
	if not nosso and n.get_class() == "TooltipPanel" and is_visible_in_tree():
		nosso = get_global_rect().has_point(get_global_mouse_position())
	if nosso:
		CMTema.popup_transparente(n)
		if n is PopupMenu:
			CMMenuDeslizante.aplicar(n)
			n.about_to_popup.connect(sons.tocar.bind("menu_abrir")); n.popup_hide.connect(sons.tocar.bind("menu_fechar"))
			n.popup_hide.connect(_menu_fechou)
			n.id_pressed.connect(_menu_escolheu.unbind(1))


## Menu aberto (ou que acabou de fechar): o clique e a tecla que escolheram o item ficam só no menu. A
## hotbar, as barras, os atalhos e o clique na vista ignoram a entrada enquanto ele está aberto e logo
## depois: o clique por 150 ms depois de fechar, a tecla no quadro em que um item foi escolhido e no
## seguinte (com os menus em janela própria do editor, o clique e a tecla chegavam aqui também).
const MENU_FOLGA_MS := 150
var _menu_fechou_ms := -100000
var _menu_fechou_quadro := -100


func _menu_fechou() -> void:
	_menu_fechou_ms = Time.get_ticks_msec()


func _menu_escolheu() -> void:
	_menu_fechou_ms = Time.get_ticks_msec()
	_menu_fechou_quadro = Engine.get_process_frames()


## `tecla`: a pergunta é para uma tecla (só o quadro da escolha conta); senão, para um clique.
func _menu_ocupado(tecla: bool = false) -> bool:
	if tecla and Engine.get_process_frames() - _menu_fechou_quadro <= 1:
		return true
	if not tecla and Time.get_ticks_msec() - _menu_fechou_ms < MENU_FOLGA_MS:
		return true
	for m in find_children("*", "PopupMenu", true, false):
		if (m as Window).visible:
			return true
	for m in find_children("*", "CMMenuRapido", true, false):
		if (m as Control).visible:
			return true
	return false


func _montar_interface() -> void:
	# Topo: menu, nome do mapa.
	_topo = PanelContainer.new()
	_topo.add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.94), CMTema.BORDA, 8, Vector4(4, 4, 12, 4)))
	_topo.position = CMTema.px(Vector2(12, 12))
	add_child(_topo)
	var ht := HBoxContainer.new()
	ht.add_theme_constant_override("separation", CMTema.px(6))
	_topo.add_child(ht)
	var mb := MenuButton.new()
	mb.custom_minimum_size = CMTema.px(Vector2(30, 28))
	mb.tooltip_text = "Arquivo"
	CMIcone.em(mb, "menu", 16)
	ht.add_child(mb)
	_menu_arquivo = mb.get_popup()
	_menu_arquivo.add_item("Novo", 0)
	_menu_arquivo.add_item("Abrir…", 1)
	_menu_arquivo.add_separator()
	_menu_arquivo.add_item("Salvar", 2)
	_menu_arquivo.set_item_shortcut(_menu_arquivo.get_item_index(2), _atalho(KEY_S, true))
	_menu_arquivo.add_item("Salvar como…", 3)
	_menu_arquivo.add_item("Exportar glTF…", 4)
	if CMPastas.app:
		_menu_arquivo.add_item("Importar modelo ou textura…", 7)
		_menu_arquivo.add_item("Abrir a minha pasta", 8)
	_menu_arquivo.add_separator()
	_menu_arquivo.add_item("Verificar mapa", 5)
	_menu_arquivo.add_separator()
	_menu_arquivo.add_item("Sons ligados", 6)   # sem caixinha: um item de marcar sozinho empurra o menu todo
	_menu_arquivo.add_separator("Ajuda")
	_menu_arquivo.add_item("Tutorial", 9)
	_menu_arquivo.set_item_tooltip(_menu_arquivo.get_item_index(9), "Um tour curto: sala, porta e janela, material e gatilho")
	_icones_menu(_menu_arquivo, {0: "documento", 1: "pasta", 2: "salvar", 3: "salvar_como", 4: "exportar", 5: "verificar", 6: "som", 9: "ajuda"})
	if CMPastas.app:
		_icones_menu(_menu_arquivo, {7: "mais", 8: "pasta"})
	_menu_arquivo.id_pressed.connect(_menu_arquivo_escolhido)
	_bt_explorador = Button.new()
	_bt_explorador.flat = true
	_bt_explorador.toggle_mode = true
	_bt_explorador.focus_mode = Control.FOCUS_NONE
	_bt_explorador.custom_minimum_size = CMTema.px(Vector2(30, 28))
	_bt_explorador.tooltip_text = "Explorador  O"
	CMIcone.em(_bt_explorador, "explorador", 16)
	_bt_explorador.toggled.connect(func(v): _mostrar_explorador(v))
	ht.add_child(_bt_explorador)
	_nome_mapa = Label.new()
	_nome_mapa.text = "Sem título"
	ht.add_child(_nome_mapa)
	_ponto_sujo = Control.new()
	_ponto_sujo.custom_minimum_size = CMTema.px(Vector2(8, 8))
	_ponto_sujo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ponto_sujo.draw.connect(func(): _ponto_sujo.draw_circle(_ponto_sujo.size * 0.5, CMTema.px(3.0), CMTema.TEXTO_2, true, -1, true))
	_ponto_sujo.tooltip_text = "Alterações não salvas"
	ht.add_child(_ponto_sujo)
	_montar_barra_topo()
	espelho_vista = CMEspelhoVista.new()
	add_child(espelho_vista)
	espelho_vista.preparar(self)

	# Barra de ferramentas embaixo, no centro.
	_barra = PanelContainer.new()
	_barra.add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.95), CMTema.BORDA, 10, Vector4(6, 6, 6, 6)))
	add_child(_barra)
	var hb := CMBarraDeslizante.new()
	hb.add_theme_constant_override("separation", CMTema.px(2))
	_barra.add_child(hb)
	_deslizantes.append(hb)
	for f in FERRAMENTAS:
		if not f.get("barra", true):
			continue
		var b := _botao_ferramenta(f["icone"], "%s  %s · de novo desmarca" % [f["nome"], f["atalho"]])
		var fid: String = f["id"]
		b.pressed.connect(func(): _alternar_ferramenta(fid))
		hb.add_child(b)
		_botoes[fid] = b
	var sep := VSeparator.new()
	hb.add_child(sep)
	_bt_logica = _botao_ferramenta("logica", "Mostrar todas as ligações  L")
	_bt_logica.toggle_mode = true
	_estilo_alternar(_bt_logica)
	_bt_logica.toggled.connect(func(v): _definir_logica(v))
	hb.add_child(_bt_logica)
	_bt_simular = _botao_ferramenta("simular", "Simular gatilhos  P")
	_bt_simular.toggle_mode = true
	_estilo_alternar(_bt_simular)
	_bt_simular.toggled.connect(func(v): _definir_simulacao(v))
	hb.add_child(_bt_simular)

	# Opções da ferramenta (acima da barra).
	_barra_opcoes = PanelContainer.new()
	_barra_opcoes.add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.95), CMTema.BORDA, 8, Vector4(4, 4, 4, 4)))
	_barra_opcoes.visible = false
	add_child(_barra_opcoes)
	_caixa_opcoes = CMBarraDeslizante.new()
	_caixa_opcoes.add_theme_constant_override("separation", CMTema.px(2))
	_barra_opcoes.add_child(_caixa_opcoes)

	# Rodapé.
	var fundo_rodape := CMTema.caixa(Color(CMTema.FUNDO, 0.72), Color(0, 0, 0, 0), 6, Vector4(8, 2, 8, 2))
	_estat = CMEstatisticas.new()
	_estat.contar_triangulos = func(): return vista.triangulos_do_mapa() if vista else 0
	add_child(_estat)
	_rodape_dir = Label.new()
	_rodape_dir.theme_type_variation = "Secundario"
	_rodape_dir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rodape_dir.add_theme_stylebox_override("normal", fundo_rodape)
	add_child(_rodape_dir)

	# Painéis laterais.
	_explorador = CMExplorador.new()
	_explorador.cmd = cmd
	_explorador.visible = true
	_bt_explorador.set_pressed_no_signal(true)
	_explorador.selecionar.connect(func(ids: Array, somar: bool):
		if somar:
			var s2: Array = vista.selecao.duplicate()
			for x in ids:
				if s2.has(x):
					s2.erase(x)
				else:
					s2.append(x)
			_selecionar(s2)
		else:
			_selecionar(ids))
	_explorador.esconder.connect(func(id: String, v: bool):
		if v:
			_esconder([id])
		else:
			executar("esconder", {"ids": [id], "esconder": false}))
	_explorador.renomear.connect(func(id: String, nome: String): executar("objeto_editar", {"id": id, "campos": {"etiqueta": nome}}))
	_explorador.menu.connect(func(_id: String, pos: Vector2): _menu_contexto(pos - get_global_position(), false))
	_explorador.aninhar.connect(func(ids: Array, pai: String):
		var r := executar("aninhar", {"ids": ids, "pai": pai})
		if r.get("ok", false) and not r.get("ids", []).is_empty():
			sons.tocar("encaixar")
			_aviso_curto("Dentro de %s" % CMExplorador.nome_de(cmd, pai) if pai != "" else "Fora do grupo"))
	_explorador.mudou_tamanho.connect(_posicionar)
	add_child(_explorador)
	# Biblioteca: painel compacto logo acima da hotbar (abas, busca pequena e miniaturas). Na ferramenta
	# Biblioteca um clique coloca a peça no meio da vista e fecha; no pincel o clique liga e desliga o modelo.
	_painel_modelos = CMPainelModelos.new()
	_painel_modelos.miniaturas = miniaturas
	_painel_modelos.visible = false
	_painel_modelos.tornar_compacto()
	_painel_modelos.escolhido.connect(func(c):
		if ferramenta == "pincel":
			pincel.alternar_modelo(c)
		else:
			_colocar_da_biblioteca(c))
	add_child(_painel_modelos)
	_painel_pincel = CMPainelPincel.new()
	_painel_pincel.miniaturas = miniaturas
	_painel_pincel.visible = false
	add_child(_painel_pincel)
	_painel_pincel.ligar(pincel)
	_painel_terreno = CMPainelTerreno.new()
	_painel_terreno.visible = false
	add_child(_painel_terreno)
	_painel_terreno.ligar(terreno)
	_painel_terreno.acao.connect(_acao_terreno)
	_painel_props = CMPainelProps.new()
	_painel_props.cmd = cmd
	_painel_props.malha_param = edicao_malha.param
	_painel_props.visible = false
	_painel_props.pedir.connect(func(m, p):
		if m == "abertura_apagar":
			parte_sel = {}
		if m == "bloco_espelho":
			espelho_vista.comando(p)   # a metade muda de índices: a seleção do modo edição tem de acompanhar
			return
		executar(m, p))
	_painel_props.acao.connect(_acao_painel)
	add_child(_painel_props)
	painel_op = CMPainelOp.new()
	add_child(painel_op)

	# Aviso (topo, centro).
	_aviso = PanelContainer.new()
	_aviso.add_theme_stylebox_override("panel", CMTema.caixa(CMTema.ELEVADO, CMTema.BORDA_FORTE, 8, Vector4(12, 6, 12, 6)))
	_aviso.visible = false
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso_texto = Label.new()
	_aviso.add_child(_aviso_texto)
	add_child(_aviso)
	_pill_sim = PanelContainer.new()
	_pill_sim.add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.SUCESSO, 0.18), Color(CMTema.SUCESSO, 0.6), 12, Vector4(12, 4, 12, 4)))
	var ls := Label.new()
	ls.text = "Simulando · clique nos ativadores · P para sair"
	_pill_sim.add_child(ls)
	_pill_sim.visible = false
	_pill_sim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pill_sim)

	# Seletor de modelos (Substituir por modelo…).
	_seletor = PopupPanel.new()
	_seletor.size = Vector2i(440, 480)
	_seletor_lista = CMPainelModelos.new()
	_seletor_lista.miniaturas = miniaturas
	_seletor_lista.modo_seletor = true
	_seletor_lista.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_seletor_lista.escolhido.connect(_modelo_escolhido_no_seletor)
	_seletor.add_child(_seletor_lista)
	add_child(_seletor)

	# Busca de comandos (F1 / F3).
	_busca_popup = PopupPanel.new()
	_busca_cmd = CMBuscaComandos.new()
	_busca_cmd.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_busca_cmd.executar_comando.connect(func(cb: Callable):
		_busca_popup.hide()
		cb.call_deferred())
	_busca_popup.add_child(_busca_cmd)
	add_child(_busca_popup)

	# Seletor de material (busca, abas e esferas de amostra).
	_seletor_mat = PopupPanel.new()
	_painel_mat = CMPainelMateriais.new()
	_painel_mat.amostras = CMAmostrasMaterial.new()
	_painel_mat.add_child(_painel_mat.amostras)
	_painel_mat.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_painel_mat.escolhido.connect(_material_escolhido)
	_painel_mat.aplicado.connect(func(spec): _aplicar_material(_mat_ids, spec, _mat_faces))
	# A cor editada no seletor muda o .tres, não o mapa: ao fechar, o painel refaz a amostra.
	_seletor_mat.popup_hide.connect(func(): if _painel_props and not vista.selecao.is_empty(): _painel_props.mostrar(vista.selecao))
	_seletor_mat.add_child(_painel_mat)
	add_child(_seletor_mat)

	_menu_ctx = CMMenuRapido.new()
	_menu_ctx.id_pressed.connect(func(i): if i < _menu_acoes.size(): _menu_acoes[i].call())
	_menu_ctx.about_to_popup.connect(func(): sons.tocar("menu_abrir"))
	_menu_ctx.popup_hide.connect(func(): sons.tocar("menu_fechar"))
	add_child(_menu_ctx)

	_dialogo = FileDialog.new()
	_dialogo.access = FileDialog.ACCESS_FILESYSTEM if CMPastas.app else FileDialog.ACCESS_RESOURCES
	_dialogo.use_native_dialog = CMPastas.app
	_dialogo.size = Vector2i(760, 520)
	CMTema.dialogo_arquivo(_dialogo)
	_dialogo.file_selected.connect(_arquivo_escolhido)
	add_child(_dialogo)
	resized.connect(_posicionar)
	_posicionar()


## Barra do topo, à esquerda (como o cabeçalho e a caixa de ferramentas do Blender):
## modo Objeto/Edição, Vértice/Aresta/Face, Selecionar/Mover/Girar/Escalar/Transformar e o snap.
func _montar_barra_topo() -> void:
	_barra_topo = PanelContainer.new()
	_barra_topo.add_theme_stylebox_override("panel", CMTema.caixa(Color(CMTema.PAINEL, 0.94), CMTema.BORDA, 8, Vector4(4, 3, 4, 3)))
	add_child(_barra_topo)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", CMTema.px(2))
	_barra_topo.add_child(h)
	_bt_modo = Button.new()
	_bt_modo.flat = true
	_bt_modo.focus_mode = Control.FOCUS_NONE
	_bt_modo.text = "Objeto"
	_bt_modo.custom_minimum_size = CMTema.px(Vector2(74, 30))
	_bt_modo.tooltip_text = "Modo objeto / modo edição  Tab"
	_bt_modo.pressed.connect(func(): _definir_edicao(not modo_edicao))
	h.add_child(_bt_modo)
	_bt_atalhos = Button.new()
	_bt_atalhos.flat = true
	_bt_atalhos.focus_mode = Control.FOCUS_NONE
	_bt_atalhos.custom_minimum_size = CMTema.px(Vector2(66, 30))
	_bt_atalhos.pressed.connect(func(): _definir_atalhos(not atalhos_godot))
	h.add_child(_bt_atalhos)
	h.add_child(VSeparator.new())
	_barra_modos_sel = CMBarraDeslizante.new()
	_barra_modos_sel.add_theme_constant_override("separation", CMTema.px(2))
	h.add_child(_barra_modos_sel)
	_deslizantes.append(_barra_modos_sel)
	for m in MODOS_SELECAO:
		var b := _botao_ferramenta(m["icone"], "%s  %d (no modo edição)" % [m["nome"], m["tecla"] - KEY_0], 30)
		var mid: String = m["id"]
		b.pressed.connect(func(): _definir_modo_sel(mid))
		_barra_modos_sel.add_child(b)
		_botoes_modo_sel[mid] = b
	var sep_modos := VSeparator.new()
	h.add_child(sep_modos)
	_barra_modos_sel.set_meta("separador", sep_modos)
	_mostrar_controles_edicao(modo_edicao)
	var ht := CMBarraDeslizante.new()
	ht.add_theme_constant_override("separation", CMTema.px(2))
	h.add_child(ht)
	_deslizantes.append(ht)
	for f in TRANSFORMACAO:
		var dica := "%s  %s" % [f["nome"], "W" if f["id"] == "selecionar" else "Shift+Espaço, %s · %s faz na hora" % [f["atalho"], f["atalho"]]]
		if f["id"] == "transformar":
			dica = "Transformar: mover, girar e escalar no mesmo gizmo  Shift+Espaço"
		var b := _botao_ferramenta(f["icone"], dica, 30)
		var fid: String = f["id"]
		b.pressed.connect(func():
			if fid != "selecionar" and not atalhos_godot:
				_definir_atalhos(true)   # clicar numa ferramenta de gizmo liga os atalhos da Godot
			_selecionar_ferramenta(fid, true))
		ht.add_child(b)
		_botoes[fid] = b
	_atualizar_dicas_atalhos()
	h.add_child(VSeparator.new())
	_bt_ima = _botao_ferramenta("ima", "Snap  Shift+Tab", 30)
	_bt_ima.toggle_mode = true
	_estilo_alternar(_bt_ima)
	_bt_ima.button_pressed = snap
	_bt_ima.toggled.connect(func(v):
		snap = v
		_atualizar_rodape())
	h.add_child(_bt_ima)
	_bt_subtrair = _botao_ferramenta("vao", "Subtrair: o bloco que você criar, colocar ou mover recorta o bloco em que entrar", 30)
	_bt_subtrair.toggle_mode = true
	_estilo_alternar(_bt_subtrair)
	_bt_subtrair.toggled.connect(_definir_subtrair)
	h.add_child(_bt_subtrair)
	var alvo := MenuButton.new()
	alvo.flat = true
	alvo.focus_mode = Control.FOCUS_NONE
	alvo.custom_minimum_size = CMTema.px(Vector2(22, 30))
	alvo.tooltip_text = "Alvo do snap: vértice, aresta, face  Ctrl+Shift+Tab"
	CMIcone.em(alvo, "seta_baixo", 14)
	h.add_child(alvo)
	_menu_snap = alvo.get_popup()
	_menu_snap.hide_on_checkable_item_selection = false
	_menu_snap.add_separator("Encaixar em")
	_menu_snap.add_check_item("Grade (sem alvo por perto)", 0)
	_menu_snap.add_check_item("Vértice", 1)
	_menu_snap.add_check_item("Aresta", 2)
	_menu_snap.add_check_item("Face", 3)
	_icones_menu(_menu_snap, {0: "grade", 1: "vertice", 2: "aresta", 3: "face"})
	_menu_snap.about_to_popup.connect(_atualizar_menu_snap)
	# Espaço dos eixos: Global (os do mundo) ou Local (os do bloco). Dentro de G, R ou S a tecla do eixo de novo troca.
	_bt_espaco = Button.new()
	_bt_espaco.flat = true
	_bt_espaco.focus_mode = Control.FOCUS_NONE
	_bt_espaco.custom_minimum_size = CMTema.px(Vector2(62, 30))
	_bt_espaco.pressed.connect(_alternar_espaco)
	h.add_child(_bt_espaco)
	_atualizar_botao_espaco()
	# Orientação da construção de blocos (N): o ícone mostra o modo; fora do Chão fica no acento.
	_bt_orient = Button.new()
	_bt_orient.flat = true
	_bt_orient.focus_mode = Control.FOCUS_NONE
	_bt_orient.custom_minimum_size = CMTema.px(Vector2(30, 30))
	_bt_orient.pressed.connect(func():
		var ks: Array = ORIENTACOES.keys()
		_definir_orientacao(ks[(ks.find(orient_colocar) + 1) % ks.size()]))
	_icone_orient = CMIcone.em(_bt_orient, "orient_chao", 18)
	h.add_child(_bt_orient)
	_atualizar_botao_orient()
	h.add_child(VSeparator.new())
	# Modo de visualização da vista (como o Viewport Shading do Blender): Z abre o mesmo menu no cursor.
	_bt_vista = MenuButton.new()
	_bt_vista.flat = true
	_bt_vista.focus_mode = Control.FOCUS_NONE
	_bt_vista.custom_minimum_size = CMTema.px(Vector2(30, 30))
	_bt_vista.tooltip_text = "Visualização: Normal  Z"
	_icone_vista = CMIcone.em(_bt_vista, "vista_normal", 18)
	h.add_child(_bt_vista)
	_menu_vista = _bt_vista.get_popup()
	_menu_vista.add_separator("Visualização")
	var iv := {}
	for i in CMModosVista.MODOS.size():
		var mv: Dictionary = CMModosVista.MODOS[i]
		_menu_vista.add_radio_check_item(mv["nome"], i)
		_menu_vista.set_item_tooltip(_menu_vista.get_item_index(i), mv["dica"])
		iv[i] = mv["icone"]
	_icones_menu(_menu_vista, iv)
	_menu_vista.add_separator("Exibir")
	_menu_vista.add_check_item("Estatísticas", MENU_ESTAT)
	_menu_vista.set_item_tooltip(_menu_vista.get_item_index(MENU_ESTAT), "Painel no canto com blocos, ligações, triângulos, FPS, grade e snap")
	_menu_vista.add_check_item("Dicas de atalho", MENU_DICAS)
	_menu_vista.set_item_tooltip(_menu_vista.get_item_index(MENU_DICAS), "Lista de atalhos no rodapé quando nada está acontecendo (as dicas da ação em curso aparecem sempre)")
	if CMPastas.app:
		_menu_vista.add_check_item("Tela cheia", MENU_TELA_CHEIA)
		var it := _menu_vista.get_item_index(MENU_TELA_CHEIA)
		_menu_vista.set_item_accelerator(it, KEY_F11)
		_menu_vista.set_item_tooltip(it, "Alterna entre janela e tela cheia  F11 ou Alt+Enter")
	_menu_vista.add_separator("Ambiente")
	_menu_vista.add_icon_item(_ic("clima"), "Clima…", MENU_CLIMA)
	_menu_vista.add_icon_item(_ic("nota"), "Música e sons…", MENU_MUSICA)
	_menu_vista.id_pressed.connect(func(i):
		if i == MENU_ESTAT:
			definir_estatisticas(not _estat.visible)
		elif i == MENU_DICAS:
			definir_dicas_atalho(not dicas_atalho)
		elif i == MENU_TELA_CHEIA:
			alternar_tela_cheia()
		elif i == MENU_MUSICA:
			abrir_ambiente("musica")
		elif i == MENU_CLIMA:
			abrir_ambiente("clima")
		else:
			_definir_modo_vista(CMModosVista.MODOS[i]["id"]))
	_menu_snap.id_pressed.connect(func(i):
		if i == 0:
			snap = not snap
		else:
			var chave: String = ["", "vertice", "aresta", "face"][i]
			snap_modos[chave] = not snap_modos[chave]
		_atualizar_menu_snap()
		_atualizar_rodape()
		if transformar.ativo:
			transformar.atualizar())
	# Retângulo da seleção por caixa.
	_ret_sel = Panel.new()
	_ret_sel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := CMTema.caixa(Color(CMTema.DESTAQUE, 0.12), Color(CMTema.DESTAQUE, 0.8), 2, Vector4.ZERO)
	_ret_sel.add_theme_stylebox_override("panel", sb)
	_ret_sel.visible = false
	add_child(_ret_sel)


## Troca o espaço dos eixos (mover, girar e escalar) e lembra a escolha.
## Tecla T e botão da barra: troca o espaço dos eixos (Global do mundo, Local do bloco).
func _alternar_espaco() -> void:
	definir_espaco("global" if espaco == "local" else "local")
	if transformar.ativo:
		transformar.espaco_mudou()
	elif _arrasto.get("tipo", "") == "mover":
		_arrastando_mover()


func definir_espaco(novo: String, salvar: bool = true) -> void:
	espaco = "local" if novo == "local" else "global"
	_atualizar_botao_espaco()
	_atualizar_gizmo()
	if salvar:
		_aviso_curto("Espaço dos eixos: %s" % ("Local (os do bloco)" if espaco == "local" else "Global (os do mundo)"))
		_salvar_config()


## Os controles que só servem na edição (vértice, aresta e face na barra do topo) somem no modo objeto.
func _mostrar_controles_edicao(v: bool) -> void:
	if _barra_modos_sel == null:
		return
	_barra_modos_sel.visible = v
	(_barra_modos_sel.get_meta("separador") as Control).visible = v


func _atualizar_botao_orient() -> void:
	if _bt_orient == null:
		return
	_icone_orient.nome = "orient_" + orient_colocar
	_icone_orient.cor = CMTema.TEXTO if orient_colocar == "chao" else CMTema.DESTAQUE
	_bt_orient.tooltip_text = "Orientação da construção: %s. Clique ou N troca; segure C para a roda (Chão, Normal da superfície, Grade)." % ORIENTACOES[orient_colocar]


func _atualizar_botao_espaco() -> void:
	if _bt_espaco == null:
		return
	var local := espaco == "local"
	_bt_espaco.text = "Local" if local else "Global"
	_bt_espaco.tooltip_text = "Espaço dos eixos: %s. Clique ou T troca. Em G, R ou S, apertar X/Y/Z de novo também troca." % ("Local (os do bloco)" if local else "Global (os do mundo)")
	for estado in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_bt_espaco.add_theme_color_override(estado, CMTema.DESTAQUE if local else CMTema.TEXTO)


## A orientação do primeiro bloco de `alvo` (o giro dele em Y): os eixos do Local. É o giro do objeto
## (`giro`), inclusive em caixa e vão girados de 90° em 90°, cujo nó não gira (a planta já troca X por Z).
func base_local(alvo: Array) -> Basis:
	for id in alvo:
		if cmd.mapa.tipo_de(id) == "blocos":
			return Basis(Vector3.UP, deg_to_rad(CMFormas.giro_graus(cmd.mapa.achar(id))))
	return Basis.IDENTITY


func _atualizar_menu_snap() -> void:
	_menu_snap.set_item_checked(_menu_snap.get_item_index(0), snap)
	for i in 3:
		var chave: String = ["vertice", "aresta", "face"][i]
		_menu_snap.set_item_checked(_menu_snap.get_item_index(i + 1), snap_modos[chave])
	if _bt_ima:
		_bt_ima.set_pressed_no_signal(snap)
		_bt_ima.get_node("Icone").cor = CMTema.DESTAQUE if snap else CMTema.TEXTO


func _definir_subtrair(ligado: bool) -> void:
	cmd.subtrair = ligado
	_bt_subtrair.set_pressed_no_signal(ligado)
	_bt_subtrair.get_node("Icone").cor = CMTema.DESTAQUE if ligado else CMTema.TEXTO
	_aviso_curto("Subtrair ligado: o que entrar num bloco recorta" if ligado else "Subtrair desligado")


func _botao_ferramenta(icone: String, dica: String, lado: float = 38.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = CMTema.px(Vector2(lado, lado))
	b.tooltip_text = dica
	b.focus_mode = Control.FOCUS_NONE
	# Clique que era do menu (aberto ou fechando agora) não aperta o botão de baixo.
	b.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and _menu_ocupado():
			b.accept_event())
	var i := CMIcone.em(b, icone, 20.0 * lado / 38.0)
	b.mouse_entered.connect(func(): i.cor = Color.WHITE)
	b.mouse_exited.connect(func(): i.cor = CMTema.DESTAQUE if (b.button_pressed or b.get_meta("marcado", false)) else CMTema.TEXTO)
	_estilo_deslizante(b)
	return b


## Botões liga/desliga (lógica, simular, snap) mostram o próprio fundo quando ligados.
static func _estilo_alternar(b: Button) -> void:
	for st in ["pressed", "hover_pressed"]:
		b.remove_theme_stylebox_override(st)


## Botão de barra com fundo deslizante: o marcado é mostrado pelo fundo da barra, então o
## botão em si não desenha fundo de "apertado".
static func _estilo_deslizante(b: Button) -> void:
	var vazio := StyleBoxEmpty.new()
	for st in ["pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, vazio)


func _atalho(tecla: Key, ctrl: bool = false) -> Shortcut:
	var s := Shortcut.new()
	var e := InputEventKey.new()
	e.keycode = tecla
	e.ctrl_pressed = ctrl
	s.events = [e]
	return s


func _posicionar() -> void:
	var tam := size
	_barra.reset_size()
	var bs := _barra.get_combined_minimum_size()
	_barra.position = Vector2(round((tam.x - bs.x) * 0.5), tam.y - bs.y - CMTema.px(30))
	_barra_opcoes.reset_size()
	var os := _barra_opcoes.get_combined_minimum_size()
	_barra_opcoes.position = Vector2(round((tam.x - os.x) * 0.5), _barra.position.y - os.y - CMTema.px(8))
	_estat.reset_size()
	_estat.position = Vector2(CMTema.px(12), tam.y - _estat.size.y - CMTema.px(12))
	_rodape_dir.reset_size()
	_rodape_dir.position = Vector2(tam.x - _rodape_dir.size.x - CMTema.px(10), tam.y - _rodape_dir.size.y - CMTema.px(6))
	var alto := maxf(200.0, _barra.position.y - CMTema.px(70))
	_explorador.position = CMTema.px(Vector2(12, 58))
	_explorador.size = Vector2(_explorador.custom_minimum_size.x, _explorador.altura_para(alto))
	if _explorador.recolhido:
		_explorador.size.y = 0
		_explorador.reset_size()
		_explorador.size.x = _explorador.custom_minimum_size.x
	# Biblioteca compacta: centrada logo acima da hotbar (e da barra de opções, se houver).
	var topo_barra := _barra.position.y
	if _barra_opcoes.visible:
		topo_barra = _barra_opcoes.position.y
	var lb := minf(CMTema.px(640), tam.x - CMTema.px(24))
	var ab := clampf(CMTema.px(250), CMTema.px(140), topo_barra - CMTema.px(70))
	_painel_modelos.size = Vector2(lb, ab)
	_painel_modelos.position = Vector2(round((tam.x - lb) * 0.5), topo_barra - ab - CMTema.px(8))
	_painel_terreno.position = Vector2(tam.x - _painel_terreno.custom_minimum_size.x - CMTema.px(12), CMTema.px(58))
	_painel_terreno.size = Vector2(_painel_terreno.custom_minimum_size.x, maxf(200.0, _barra.position.y - CMTema.px(70)))
	_painel_pincel.position = Vector2(tam.x - _painel_pincel.custom_minimum_size.x - CMTema.px(12), CMTema.px(58))
	_painel_pincel.size = Vector2(_painel_pincel.custom_minimum_size.x, maxf(200.0, _barra.position.y - CMTema.px(70)))
	_painel_props.reset_size()
	var ps := _painel_props.get_combined_minimum_size()
	_painel_props.size = Vector2(ps.x, minf(ps.y, tam.y - CMTema.px(118)))
	_painel_props.position = Vector2(tam.x - ps.x - CMTema.px(12), CMTema.px(58))
	if musica and _painel_props:
		# Música (oculta): topo à direita, abaixo da barra e à esquerda do painel aberto desse lado.
		var dir: float = tam.x - CMTema.px(12)
		for pn in [_painel_props, _painel_terreno, _painel_pincel]:
			if pn.visible:
				dir = minf(dir, pn.position.x - CMTema.px(8))
		musica.reset_size()
		musica.position = Vector2(dir - musica.size.x, CMTema.px(58))
	_topo.reset_size()
	_barra_topo.reset_size()
	_barra_topo.position = Vector2(_topo.position.x + _topo.size.x + CMTema.px(8), _topo.position.y + round((_topo.size.y - _barra_topo.size.y) * 0.5))
	_aviso.reset_size()
	_aviso.position = Vector2(round((tam.x - _aviso.get_combined_minimum_size().x) * 0.5), CMTema.px(14))
	_pill_sim.reset_size()
	_pill_sim.position = Vector2(round((tam.x - _pill_sim.get_combined_minimum_size().x) * 0.5), CMTema.px(52))


# --- ferramentas ----------------------------------------------------------------

## Clique num botão da barra (ou o número): a ferramenta que já está ativa desmarca e volta
## para Selecionar.
func _alternar_ferramenta(id: String) -> void:
	_selecionar_ferramenta("selecionar" if id == ferramenta else id, true)


func _selecionar_ferramenta(id: String, do_clique: bool = false) -> void:
	_diag_log("ferramenta=%s" % id)
	if simulando:
		_definir_simulacao(false)
	# Nada pendente pode sobrar de uma ferramenta para a outra (um G esquecido engolia o clique).
	if transformar.ativo:
		transformar.cancelar(false, true)
	if edicao_malha.movendo:
		edicao_malha.cancelar()
	var opcoes := _opcoes_de(id)
	if opcao.has(id) and not opcoes.is_empty() and not opcoes.has(opcao[id]):
		opcao[id] = opcoes.keys()[0]
	ferramenta = id
	if do_clique: sons.tocar("ferramenta")
	_cancelar_arrasto()
	for f in _botoes:
		var b: Button = _botoes[f]
		b.set_meta("marcado", f == id)
		var ic: CMIcone = b.get_node("Icone")
		ic.cor = CMTema.DESTAQUE if f == id else CMTema.TEXTO
	# O fundo deslizante vai até o botão da ferramenta, em cada barra; sem botão, some.
	for d in _deslizantes:
		if d == _barra_modos_sel:
			continue
		var alvo: Control = null
		if _botoes.has(id) and _botoes[id].get_parent() == d:
			alvo = _botoes[id]
		d.marcar(alvo)
	_montar_opcoes()
	if pincel.pintando:
		pincel.terminar()
	if terreno.pintando:
		terreno.terminar()
	vista.limpar_pincel()
	if id == "terreno":
		_sel_terreno = vista.selecao.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos")
	if id == "pincel" or id == "terreno":
		_selecionar([])
	CMTema.animar_painel(_painel_pincel, id == "pincel")
	if id == "terreno":
		_painel_terreno.montar()
	CMTema.animar_painel(_painel_terreno, id == "terreno")
	if id == "modelo" or id == "pincel":
		_painel_modelos.definir_itens(_kit().biblioteca())
		CMTema.animar_painel(_painel_modelos, true)
	else:
		CMTema.animar_painel(_painel_modelos, false)
	vista.limpar_fantasma()
	vista.definir_cursor(null, false)
	vista.mostrar_alcas = id == "selecionar"
	vista.atualizar_alcas()
	_atualizar_gizmo()
	_atualizar_rodape()
	sons.tocar("selecionar")


## Selecionar, Mover, Girar, Escalar e Transformar clicam igual (selecionam); as quatro
## últimas mostram o gizmo.
func _ferr() -> String:
	return "selecionar" if _e_transformacao(ferramenta) else ferramenta


static func _e_transformacao(id: String) -> bool:
	return id in ["selecionar", "mover", "girar", "escalar", "transformar"]


# --- modo edição (Tab) ------------------------------------------------------------

func _definir_edicao(v: bool) -> void:
	if v == modo_edicao:
		return
	if transformar.ativo:
		transformar.cancelar(false, true)
	if v:
		var blocos: Array = vista.selecao.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos")
		if blocos.is_empty():
			_aviso_curto("Selecione um ou mais blocos para editar as partes (Tab)")
			return
		editando = blocos
		partes = {}
		if not _e_transformacao(ferramenta):
			_selecionar_ferramenta("selecionar", true)
	else:
		editando = []
		partes = {}
	edicao_malha.limpar()
	edicao_malha.limpar_pivo()
	modo_edicao = v
	_atualizar_dicas_atalhos()   # na edição os atalhos são sempre os do Modelo
	vista.modo_edicao = v
	_painel_props.em_edicao = v
	_mostrar_controles_edicao(v)
	if not vista.selecao.is_empty():
		_painel_props.mostrar(vista.selecao)
	vista.atualizar_alcas()
	_bt_modo.text = "Edição" if v else "Objeto"
	_bt_modo.add_theme_color_override("font_color", CMTema.DESTAQUE if v else CMTema.TEXTO)
	CMTema.animar_acento(v, self)   # toda a interface: azul no objeto, laranja pastel na edição (fade)
	_atualizar_botoes_modo_sel()
	_desenhar_edicao()
	_atualizar_rodape()
	sons.tocar("encaixar")


func _definir_modo_sel(m: String) -> void:
	if not modo_edicao:
		_definir_edicao(true)
		if not modo_edicao:
			return
	if m != modo_sel:
		# Como no Blender: ao trocar de modo, a escolha vira o que está todo escolhido no modo novo.
		for id in partes.keys():
			var sel: Array = partes[id]
			var nova: Array = []
			var grupos: Array = [[0], [1], [2], [3], [4], [5], [6], [7]] if m == "vertice" else (CMEdicao.ARESTAS if m == "aresta" else CMEdicao.FACES)
			for g in grupos:
				if g.all(func(i): return sel.has(i)):
					for i in g:
						if not nova.has(i):
							nova.append(i)
			if nova.is_empty():
				partes.erase(id)
			else:
				partes[id] = nova
	if m != modo_sel:
		edicao_malha.limpar()
	modo_sel = m
	_atualizar_botoes_modo_sel()
	_desenhar_edicao()
	_atualizar_rodape()


func _atualizar_botoes_modo_sel() -> void:
	var marcado: Control = null
	for m in _botoes_modo_sel:
		var b: Button = _botoes_modo_sel[m]
		var ligado: bool = modo_edicao and m == modo_sel
		b.set_meta("marcado", ligado)
		(b.get_node("Icone") as CMIcone).cor = CMTema.DESTAQUE if ligado else (CMTema.TEXTO if modo_edicao else CMTema.TEXTO_2)
		if ligado:
			marcado = b
	_barra_modos_sel.marcar(marcado)


## Caixas dos blocos em edição (as que existem ainda), com `previa` por cima.
func _caixas_edicao(previa: Dictionary = {}) -> Dictionary:
	var r := {}
	for id in editando:
		if cmd.mapa.tipo_de(id) == "blocos" and not edicao_malha.cobre(id):
			r[id] = previa.get(id, CMMapa.aabb_bloco(cmd.mapa.achar(id)))
	return r


func _desenhar_edicao(previa: Dictionary = {}) -> void:
	if not modo_edicao:
		vista.desenhar_edicao({}, {}, "")
		_atualizar_gizmo()
		return
	editando = editando.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos")
	if editando.is_empty():
		# O bloco editado sumiu (apagado, desfeito): sem ele o modo edição não tem o que clicar e
		# deixava a seleção parada, com a barra mostrando a ferramenta de seleção.
		_definir_edicao(false)
		return
	for id in partes.keys():
		if not editando.has(id):
			partes.erase(id)
	vista.desenhar_edicao(_caixas_edicao(previa), partes, modo_sel)
	edicao_malha.desenhar(vista._edicao)
	if previa.is_empty():
		_sig_edicao = _assinatura_edicao()
		_atualizar_gizmo()


## Resumo barato do que o desenho da edição mostra (caixa, giro e pontas da malha de cada bloco): se mudar sem que
## `_desenhar_edicao` tenha rodado (um caminho que esqueceu de avisar), o `_process` refaz o overlay, para ele nunca
## ficar preso na posição antiga.
var _sig_edicao := ""


func _assinatura_edicao() -> String:
	var t := ""
	for id in editando:
		var b: Dictionary = cmd.mapa.achar(id)
		if b.is_empty():
			continue
		t += "%s|%s|%s|%s|" % [id, str(b.get("min")), str(b.get("max")), str(b.get("giro", 0))]
		var m: Dictionary = b.get("malha", {})
		if not m.is_empty():
			var vs: Array = m["v"]
			t += "%d,%d,%s,%s;" % [vs.size(), (m["f"] as Array).size(), str(vs[0]) if not vs.is_empty() else "", str(vs[-1]) if not vs.is_empty() else ""]
	return t


func _clique_edicao(e: InputEventMouseButton) -> void:
	var antes := edicao_malha.escolha_guardar() if edicao_malha.ativo() else {}
	if edicao_malha.clique(e):
		# Clicou num elemento: se o mouse arrastar, o clique é desfeito e vira seleção por caixa (como no Blender).
		if _arrasto.is_empty() and not e.alt_pressed and not antes.is_empty():
			_arrasto = {"tipo": "clique_sel", "inicio": e.position, "somar": e.shift_pressed, "tirar": e.ctrl_pressed, "malha": antes}
		return
	var h := CMEdicao.escolher(vista.camera, e.position, _caixas_edicao(), modo_sel, CMEdicao.RAIO_PX * CMTema.escala)
	if h.is_empty():
		# Vazio: seleção por caixa (sem arrastar, só limpa).
		_arrasto = {"tipo": "caixa_sel", "inicio": e.position, "somar": e.shift_pressed, "tirar": e.ctrl_pressed}
		return
	var id: String = h["id"]
	_arrasto = {"tipo": "clique_sel", "inicio": e.position, "somar": e.shift_pressed, "tirar": e.ctrl_pressed, "partes": partes.duplicate(true)}
	if e.shift_pressed:
		CMEdicao.alternar(partes, id, h["cantos"])
	elif e.ctrl_pressed:
		var atual: Array = partes.get(id, [])
		for i in h["cantos"]:
			atual.erase(i)
		if atual.is_empty():
			partes.erase(id)
	else:
		partes = {id: h["cantos"].duplicate()}
	sons.tocar("selecionar")
	_desenhar_edicao()
	# Tweak: clicar e arrastar a parte já move (como no Blender).
	if partes.has(id):
		_arrasto = {"tipo": "tweak_edicao", "inicio": e.position}


func _selecionar_tudo_edicao(tudo: bool) -> void:
	if edicao_malha.ativo():
		edicao_malha.tudo(tudo)
		return
	partes = {}
	if tudo:
		for id in editando:
			partes[id] = [0, 1, 2, 3, 4, 5, 6, 7]
	_desenhar_edicao()


# --- gizmo --------------------------------------------------------------------------

func _atualizar_gizmo() -> void:
	if vista == null:
		return
	var tipo := ferramenta if ferramenta in ["mover", "girar", "escalar", "transformar"] else ""
	if simulando or (transformar and transformar.ativo):
		tipo = ""
	var pos := Vector3.ZERO
	var sem_giro := false
	var base_g := Basis.IDENTITY
	if modo_edicao:
		if partes.is_empty() or tipo == "girar" or edicao_malha.ativo():
			tipo = ""
		else:
			pos = CMEdicao.centro(_caixas_edicao(), partes)
			sem_giro = true
	elif vista.selecao.is_empty():
		tipo = ""
	else:
		pos = vista.caixa_selecao().get_center()
		if espaco == "local":
			base_g = base_local(cmd.com_filhos(vista.selecao))
	vista.definir_gizmo(tipo, pos, sem_giro, base_g)
	_pedir_redesenho()


var _redesenho_pedido := false
var redesenhos := 0   # quantas vezes um redesenho foi forçado (o teste confere)


## Toda mudança do plugin (seleção, destaque, alças, malha, painel) tem de aparecer na hora, sem
## precisar mexer a câmera: o editor da Godot só redesenha quando algo "avisa" que mudou.
func _pedir_redesenho() -> void:
	if vista == null:
		return
	vista.atualizar_visual()
	_superficie.queue_redraw()
	if _redesenho_pedido:
		return
	_redesenho_pedido = true
	_redesenhar_agora.call_deferred()


func _redesenhar_agora() -> void:
	_redesenho_pedido = false
	redesenhos += 1
	if DisplayServer.get_name() != "headless" and is_visible_in_tree():
		RenderingServer.force_draw(true)


## Começa G/R/S (pela tecla ou pelo gizmo). No modo edição, sobre as partes escolhidas.
func _iniciar_transformar(m: String, eixo: String = "", pelo_arrasto: bool = false) -> bool:
	var ok := false
	if modo_edicao and edicao_malha.ativo():
		return edicao_malha.iniciar_modal(m)
	if modo_edicao:
		if partes.is_empty():
			_aviso_curto("Escolha vértices, arestas ou faces primeiro")
			return false
		ok = transformar.iniciar(m, [], partes)
	elif not vista.selecao.is_empty():
		ok = transformar.iniciar(m, vista.selecao)
	if ok:
		transformar.pelo_arrasto = pelo_arrasto
		if eixo != "":
			transformar.definir_eixo(eixo, espaco == "local")   # "t" = trackball
		_atualizar_gizmo()
	return ok


# --- seleção por caixa ------------------------------------------------------------

func _arrastando_caixa_sel() -> void:
	var a: Vector2 = _arrasto["inicio"]
	var r := Rect2(a, Vector2.ZERO).expand(_mouse).abs()
	_ret_sel.visible = r.size.length() > 4.0
	_ret_sel.position = r.position
	_ret_sel.size = r.size


func _terminar_caixa_sel() -> void:
	var a: Vector2 = _arrasto["inicio"]
	var somar: bool = _arrasto.get("somar", false)
	var tirar: bool = _arrasto.get("tirar", false)
	_arrasto = {}
	_ret_sel.visible = false
	var r := Rect2(a, Vector2.ZERO).expand(_mouse).abs()
	if modo_edicao and edicao_malha.ativo():
		if r.size.length() <= 4.0:
			if not somar and not tirar:
				edicao_malha.limpar()
			_desenhar_edicao()
		else:
			edicao_malha.caixa(r, somar, tirar)
		return
	if modo_edicao:
		if r.size.length() <= 4.0:
			if not somar and not tirar:
				partes = {}
		else:
			var dentro := CMEdicao.na_caixa(vista.camera, r, _caixas_edicao(), modo_sel)
			if not somar and not tirar:
				partes = {}
			for id in dentro:
				var atual: Array = partes.get(id, [])
				for i in dentro[id]:
					if tirar:
						atual.erase(i)
					elif not atual.has(i):
						atual.append(i)
				if atual.is_empty():
					partes.erase(id)
				else:
					partes[id] = atual
		_desenhar_edicao()
		return
	if r.size.length() <= 4.0:
		# Só clicar (sem arrastar) seleciona o objeto sob o mouse, também com a seleção por caixa:
		# antes limpava a seleção e parecia que a ferramenta tinha parado de clicar.
		var h := vista.escolher(a)
		if not h.is_empty():
			var hid: String = h["id"]
			var atual := vista.selecao.duplicate()
			if tirar:
				atual.erase(hid)
			elif somar:
				if not atual.has(hid):
					atual.append(hid)
			else:
				atual = [hid]
			_selecionar(atual)
			return
		if not somar and not tirar:
			_selecionar([])
		return
	var ids: Array = []
	for p in vista._pegaveis:
		if vista.escondidos.has(p["id"]) or ids.has(p["id"]):
			continue
		var c: Vector3 = p["aabb"].get_center()
		if not vista.camera.is_position_behind(c) and r.has_point(vista.camera.unproject_position(c)):
			ids.append(p["id"])
	var sel: Array = vista.selecao.duplicate() if (somar or tirar) else []
	for id in ids:
		if tirar:
			sel.erase(id)
		elif not sel.has(id):
			sel.append(id)
	_selecionar(sel)


## As letras de cada ferramenta de transformação no modo de atalhos atual.
func _tecla_transformacao(id: String) -> Key:
	if godot_agora():
		return {"selecionar": KEY_Q, "mover": KEY_W, "girar": KEY_E, "escalar": KEY_R, "transformar": KEY_NONE}[id]
	return TRANSFORMACAO.filter(func(f): return f["id"] == id)[0]["tecla"]


## O mapa de atalhos que vale agora. Dentro do modo edição vale sempre o "Modelo" (estilo Blender: E extruda,
## G/R/S transformam, I inset, K faca…), qualquer que seja a escolha global; Q/W/E/R não trocam de ferramenta lá.
func godot_agora() -> bool:
	return atalhos_godot and not modo_edicao


func _definir_atalhos(godot: bool, salvar: bool = true) -> void:
	atalhos_godot = godot
	_atualizar_dicas_atalhos()
	if salvar:
		_salvar_config()
		_aviso_curto("Atalhos %s" % ("da Godot: Q seleciona, W move, E gira, R escala (Alt+E extruda na malha)" if godot else "do modelo: G/R/S, W seleciona, Q constrói"))
	_atualizar_rodape()


func _atualizar_dicas_atalhos() -> void:
	if _bt_atalhos == null:
		return
	_bt_atalhos.text = "Godot" if godot_agora() else "Modelo"
	_bt_atalhos.tooltip_text = "Atalhos: Modelo (G/R/S como no Blender) ou Godot (Q/W/E/R como no editor). Clique para trocar. Na edição de partes vale sempre o Modelo."
	for f in TRANSFORMACAO:
		if not _botoes.has(f["id"]):
			continue
		var letra := OS.get_keycode_string(_tecla_transformacao(f["id"]))
		var dica := "%s  %s" % [f["nome"], letra]
		if f["id"] == "selecionar":
			dica = "Selecionar  %s: clique escolhe, arrastar um objeto move, arrastar no vazio desenha a caixa de seleção" % letra
		if f["id"] == "transformar":
			dica = "Transformar: mover, girar e escalar no mesmo gizmo  Shift+Espaço"
		elif f["id"] != "selecionar":
			dica = "%s  Shift+Espaço, %s · %s faz na hora" % [f["nome"], letra, letra]
		_botoes[f["id"]].tooltip_text = dica


## Q: as ferramentas de construção no cursor (como os favoritos rápidos do Blender).
func _menu_construir(pos: Vector2) -> void:
	var m := PopupMenu.new()
	m.add_separator("Construir")
	for i in FERRAMENTAS.size():
		var f: Dictionary = FERRAMENTAS[i]
		var nome: String = f["nome"]
		m.add_icon_item(_ic(f["icone"]), nome.get_slice(":", 0), i)
		if ":" in nome:
			m.set_item_tooltip(m.get_item_index(i), nome.get_slice(":", 1).strip_edges())   # a explicação vira dica
		m.set_item_shortcut(m.get_item_index(i), _atalho(f["tecla"]))
	m.id_pressed.connect(func(i): _selecionar_ferramenta(FERRAMENTAS[i]["id"], true))
	m.popup_hide.connect(m.queue_free)
	add_child(m)
	m.reset_size()
	m.position = Vector2i(get_screen_position() + pos)
	m.popup()


## Shift+Espaço: as ferramentas de transformação no cursor, com as letras do Blender.
func _menu_ferramentas(pos: Vector2) -> void:
	var m := PopupMenu.new()
	m.add_separator("Ferramentas")
	for i in TRANSFORMACAO.size():
		var f: Dictionary = TRANSFORMACAO[i]
		m.add_icon_item(_ic(f["icone"]), f["nome"], i)
		var tecla := _tecla_transformacao(f["id"])
		if tecla != KEY_NONE:   # sem tecla, sem atalho (senão a Godot escreve "(unset)")
			m.set_item_shortcut(m.get_item_index(i), _atalho(tecla))
	m.id_pressed.connect(func(i): _selecionar_ferramenta(TRANSFORMACAO[i]["id"], true))
	m.popup_hide.connect(m.queue_free)
	add_child(m)
	m.reset_size()
	m.position = Vector2i(get_screen_position() + pos)
	m.popup()


func _opcoes_de(id: String) -> Dictionary:
	match id:
		"bloco":
			return CMFormas.NOMES
		"traco":
			var d := {}
			var e := CMTracos.estilos(_kit())
			for k in e:
				d[k] = e[k].get("nome", k)
			return d
		"ativador":
			var d := {}
			for k in CMPresets.ATIVADORES:
				if k != "objeto":
					d[k] = CMPresets.ATIVADORES[k]["nome"]
			return d
		"ouvinte":
			var d := {}
			for k in CMPresets.OUVINTES:
				if not CMPresets.OUVINTES[k].get("so_portao", false):
					d[k] = CMPresets.OUVINTES[k]["nome"]
			return d
	return {}


func _montar_opcoes() -> void:
	# Tira da árvore antes de soltar: com os botões velhos ainda lá, a barra media o dobro
	# (era o menu de formas "esticado").
	for c in _caixa_opcoes.get_children():
		_caixa_opcoes.remove_child(c)
		c.queue_free()
	var opcoes := _opcoes_de(ferramenta)
	if opcoes.is_empty():
		_caixa_opcoes.marcar(null, false)
		CMTema.animar_painel(_barra_opcoes, false)
		return
	var marcado: Control = null
	for k in opcoes:
		var b: Button
		var chave: String = k
		if ferramenta == "bloco":
			# Formas como ícones, compactas; o nome fica na dica.
			b = _botao_ferramenta("bloco" if chave == "caixa" else chave, opcoes[k], 34)
		else:
			b = Button.new()
			b.text = opcoes[k]
			b.focus_mode = Control.FOCUS_NONE
		b.name = "Op_" + chave
		_estilo_deslizante(b)
		if opcao[ferramenta] == k:
			marcado = b
			if b.has_node("Icone"):
				(b.get_node("Icone") as CMIcone).cor = CMTema.DESTAQUE
		b.pressed.connect(func():
			opcao[ferramenta] = chave
			for o in _caixa_opcoes.get_children():
				if o.has_node("Icone"):
					(o.get_node("Icone") as CMIcone).cor = CMTema.DESTAQUE if o == b else CMTema.TEXTO
			_caixa_opcoes.marcar(b)
			_atualizar_rodape())
		_caixa_opcoes.add_child(b)
	_caixa_opcoes.marcar(marcado, false)
	if not _barra_opcoes.visible:
		CMTema.animar_painel(_barra_opcoes, true)
	await get_tree().process_frame
	_posicionar()


func _definir_logica(v: bool) -> void:
	vista.mostrar_todas_ligacoes = v
	_bt_logica.button_pressed = v
	(_bt_logica.get_node("Icone") as CMIcone).cor = CMTema.DESTAQUE if v else CMTema.TEXTO
	vista.atualizar_linhas()


func _definir_simulacao(v: bool) -> void:
	if v == simulando:
		return
	simulando = v
	if v and modo_edicao:
		_definir_edicao(false)
	_bt_simular.set_pressed_no_signal(v)
	(_bt_simular.get_node("Icone") as CMIcone).nome = "parar" if v else "simular"
	(_bt_simular.get_node("Icone") as CMIcone).cor = CMTema.SUCESSO if v else CMTema.TEXTO
	_cancelar_arrasto()
	vista.limpar_fantasma()
	vista.definir_simulacao(v)
	CMTema.animar_painel(_pill_sim, v)
	_posicionar()
	_atualizar_gizmo()
	_atualizar_rodape()


# --- operações ------------------------------------------------------------------

## Executa um comando e avisa em caso de erro.
func executar(metodo: String, p: Dictionary = {}) -> Dictionary:
	var r := cmd.executar(metodo, p)
	if not r.get("ok", false):
		_aviso_curto(str(r.get("erro", "Erro")), true)
		sons.tocar("erro")
	return r


## Maior dimensão (m) do que foi criado no evento, de qualquer tipo (bloco, traço, preset, modelo, ativador...): define o tom
## do som de colocar (pequeno agudo, grande grave). Várias peças: a maior delas (não a distância entre elas).
func _tamanho_criado(evento: Dictionary) -> float:
	var maior := 0.0
	for id_v in evento.get("ids", []):
		var id := str(id_v)
		var tipo := cmd.mapa.tipo_de(id)
		var caixa := AABB()
		if tipo == "blocos":
			caixa = CMMapa.aabb_bloco(cmd.mapa.achar(id))
		elif tipo == "tracos":
			caixa = CMTracos.aabb(cmd.mapa.achar(id), 2.0)
		elif tipo != "grupos" and tipo != "ligacoes" and vista.nos.has(id):
			caixa = vista._aabb_global(vista.nos[id])
		maior = maxf(maior, maxf(caixa.size.x, maxf(caixa.size.y, caixa.size.z)))
	return maior if maior > 0.0 else 2.0


func _mapa_mudou(evento: Dictionary) -> void:
	vista.reconstruir(evento)
	_atualizar_explorador()
	if modo_edicao:
		_desenhar_edicao()
	sujo = true
	var tipo := str(evento.get("tipo", ""))
	match tipo:
		"criado":
			sons.tocar("colocar", CMSons.tom_colocar(_tamanho_criado(evento)))
		"removido":
			sons.tocar("apagar")
		"trocado":
			sons.tocar("trocar")
		"alterado":
			sons.tocar("encaixar", 1.2)
		"recarregado":
			pass   # desfazer/refazer tocam o próprio som; abrir arquivo é silencioso
	_selecionar(vista.selecao.filter(func(x): return cmd.mapa.tipo_de(x) != ""), false)
	_atualizar_tudo()


func _selecionar(ids: Array, com_som: bool = true) -> void:
	if not parte_sel.is_empty() and ids != [parte_sel.get("traco", "")]:
		parte_sel = {}
	if parte_sel.has("indice") and cmd.mapa.achar(parte_sel["traco"]).get("aberturas", []).size() <= int(parte_sel["indice"]):
		parte_sel = {}
	vista.parte_sel = parte_sel
	_painel_props.parte_sel = parte_sel
	if com_som and ids.is_empty() and not vista.selecao.is_empty(): sons.tocar("desselecionar")
	vista.definir_selecao(ids)
	if _explorador:
		_explorador.marcar_selecao(ids)
	_atualizar_gizmo()
	if ids.is_empty():
		CMTema.animar_painel(_painel_props, false)
	else:
		_painel_props.mostrar(ids)
		if not _painel_props.visible:
			CMTema.animar_painel(_painel_props, true)
		await get_tree().process_frame
		_posicionar()
	if com_som and not ids.is_empty():
		sons.tocar("selecionar")


func _atualizar_tudo() -> void:
	_nome_mapa.text = cmd.mapa.caminho.get_file().trim_suffix(".mapa.json") if cmd.mapa.caminho != "" else "Sem título"
	_ponto_sujo.visible = sujo
	_atualizar_rodape()


func _atualizar_rodape() -> void:
	var m := cmd.mapa
	var elementos: Array = []
	for k in ["vertice", "aresta", "face"]:
		if snap_modos[k]:
			elementos.append({"vertice": "vértice", "aresta": "aresta", "face": "face"}[k])
	var txt_snap := ("grade" + ("" if elementos.is_empty() else " + " + " + ".join(elementos))) if snap else "desligado"
	if _estat.visible:
		_estat.mostrar({"blocos": m.lista("blocos").size(), "ativadores": m.lista("ativadores").size(),
			"ligacoes": m.lista("ligacoes").size(), "grade": "%s m" % CMVista._num(m.grade_passo()), "snap": txt_snap,
			"mcp": (":%d" % ponte.porta) if ponte and ponte.ativo() else ""})
	_rodape_dir.text = _dica()
	_rodape_dir.visible = _rodape_dir.text != ""
	_posicionar()


## Liga/desliga o painel de estatísticas (e lembra a escolha).
func definir_estatisticas(v: bool, salvar: bool = true) -> void:
	_estat.visible = v
	_menu_vista.set_item_checked(_menu_vista.get_item_index(MENU_ESTAT), v)
	_atualizar_rodape()
	if salvar:
		_salvar_config()


func definir_dicas_atalho(v: bool, salvar: bool = true) -> void:
	dicas_atalho = v
	_menu_vista.set_item_checked(_menu_vista.get_item_index(MENU_DICAS), v)
	_atualizar_rodape()
	if salvar:
		_salvar_config()


## Tela cheia do programa (F11 ou Alt+Enter, e Visualização > Tela cheia). Fica lembrada na config.
## No plugin não existe: a janela é a do editor da Godot.
var _modo_janela: Window.Mode = Window.MODE_WINDOWED   # o modo para voltar ao sair da tela cheia
## A janela que vira tela cheia (nula: a da tela). O teste usa uma subjanela embutida, para não cobrir o monitor.
var janela_tela_cheia: Window


## F11, ou Alt+Enter (sem Ctrl nem Shift): a tecla da tela cheia.
static func e_tecla_tela_cheia(e: InputEvent) -> bool:
	if not (e is InputEventKey) or not e.pressed or e.echo or e.ctrl_pressed or e.shift_pressed or e.meta_pressed:
		return false
	return (e.keycode == KEY_F11 and not e.alt_pressed) or (e.keycode in [KEY_ENTER, KEY_KP_ENTER] and e.alt_pressed)


func tela_cheia() -> bool:
	var m := (janela_tela_cheia if janela_tela_cheia else get_window()).mode
	return m == Window.MODE_FULLSCREEN or m == Window.MODE_EXCLUSIVE_FULLSCREEN


func alternar_tela_cheia() -> void:
	definir_tela_cheia(not tela_cheia())


func definir_tela_cheia(v: bool, salvar: bool = true) -> void:
	if not CMPastas.app:
		return
	var w := janela_tela_cheia if janela_tela_cheia else get_window()
	if v and not tela_cheia():
		_modo_janela = w.mode if w.mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED] else Window.MODE_WINDOWED
		w.mode = Window.MODE_FULLSCREEN
	elif not v and tela_cheia():
		w.mode = _modo_janela
	var it := _menu_vista.get_item_index(MENU_TELA_CHEIA)
	if it >= 0:
		_menu_vista.set_item_checked(it, v)
	if salvar:
		var c := ConfigFile.new()
		c.load(CONFIG)
		c.set_value("geral", "tela_cheia", v)
		c.save(CONFIG)


func _dica() -> String:
	if modo_edicao and edicao_malha.interativo():
		return edicao_malha.dica_interativa()
	if transformar and transformar.ativo:
		return transformar.dica()
	if simulando:
		return "Clique num ativador para disparar"
	match _ferr():
		"selecionar":
			if not dicas_atalho:
				return ""   # parado: a lista de atalhos só com Visualização > Dicas de atalho
			if modo_edicao and edicao_malha.ativo():
				return "Malha · %s · 1 vértice, 2 aresta, 3 face · clique escolhe (Shift soma) · G move · S escala · R gira · E extrude · I inset · F preenche · B ponte · M funde · K faca · Shift+O arco · Shift+Q divide em grade · Insert pivô · Ctrl+M espelha · Ctrl+J junta colados · Shift+N inverte normais · X apaga · Ctrl+R corte em anel · Ctrl+B chanfro · Alt+clique laço · Ctrl+Alt+clique anel · A tudo · Tab sai" % {"vertice": "vértices", "aresta": "arestas", "face": "faces"}[modo_sel]
			if modo_edicao:
				return "Edição · %s · 1 vértice, 2 aresta, 3 face · clique escolhe (Shift soma) · arraste no vazio: caixa · A tudo · G move · S escala · Tab sai" % {"vertice": "vértices", "aresta": "arestas", "face": "faces"}[modo_sel]
			if ferramenta != "selecionar":
				return "%s: arraste o gizmo (seta trava o eixo, %s) · clique seleciona · Tab edita as partes" % [str(ferramenta).capitalize(), "anel gira" if ferramenta in ["girar", "transformar"] else "centro livre"]
			return "Clique seleciona · arraste no vazio: caixa · %s seleciona · Shift+A: roda de adicionar (toque repete o último) · %s · Tab edita · alças: Alt proporcional, Shift extruda%s" % ["Q" if godot_agora() else "W", "W move, E gira, R escala" if atalhos_godot else "G/R/S", " · F11 tela cheia" if CMPastas.app else ""]
		"bloco":
			if opcao["bloco"] == "plano":
				return "Plano: arraste e solte para criar · numa parede, sai em pé (C roda de orientação) · Ctrl sem snap"
			return "%s: arraste a base, solte e suba o mouse · R gira · X/Y/Z trava o eixo (Shift ignora) · C roda de orientação (N troca): %s · Ctrl sem snap" % [CMFormas.NOMES[opcao["bloco"]], ORIENTACOES[orient_colocar]]
		"traco":
			if _arrasto.get("tipo", "") == "traco_desenho":
				return "Clique para pôr pontos · clique no primeiro ponto para fechar · Enter ou clique direito termina · Backspace desfaz o ponto"
			return "%s: clique ponto a ponto; ele se adapta sozinho nos cantos e junções" % _opcoes_de("traco").get(opcao["traco"], "Traço")
		"terreno":
			return "Terreno: arraste para esculpir · Ctrl inverte · Shift+roda tamanho · [ ] força"
		"pincel":
			return "Pincel: arraste para espalhar · Ctrl apaga · Shift+roda tamanho · [ ] densidade"
		"modelo":
			return "Clique numa peça para pôr no meio da vista, ou arraste até o chão (ou até um bloco, para trocar) · Esc fecha"
		"ativador":
			return "Arraste para desenhar a área" if opcao["ativador"] == "area" else "Clique numa superfície para colocar"
		"ouvinte":
			return "Clique para colocar a luz" if opcao["ouvinte"] == "luz" else "Clique num bloco para ele reagir"
		"borracha":
			return "Clique para apagar"
	return ""


func _aviso_curto(texto: String, erro: bool = false, duracao: float = 2.2) -> void:
	_aviso_texto.text = texto
	_aviso_texto.add_theme_color_override("font_color", CMTema.PERIGO.lightened(0.25) if erro else CMTema.TEXTO)
	if _aviso_tw and _aviso_tw.is_valid():
		_aviso_tw.kill()
	_aviso.modulate.a = 0.0
	_aviso.visible = true
	_posicionar()
	_aviso_tw = create_tween()
	_aviso_tw.tween_property(_aviso, "modulate:a", 1.0, 0.14)
	_aviso_tw.tween_interval(duracao)
	_aviso_tw.tween_property(_aviso, "modulate:a", 0.0, 0.3)
	_aviso_tw.tween_callback(func(): _aviso.visible = false)


func _kit() -> CMKit:
	return CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))


func _passo() -> float:
	return cmd.mapa.grade_passo() if snap and not Input.is_key_pressed(KEY_CTRL) else 0.0


func _passo_altura() -> float:
	var p := _passo()
	return 0.0 if p == 0.0 else maxf(p * 0.25, 0.125)


static func _sn(v: float, p: float) -> float:
	return v if p <= 0.0 else snappedf(v, p)


static func _sn3(v: Vector3, p: float) -> Vector3:
	return v if p <= 0.0 else Vector3(snappedf(v.x, p), snappedf(v.y, p), snappedf(v.z, p))


# --- entrada --------------------------------------------------------------------

func _mouse_sobre_painel() -> bool:
	var m := get_global_mouse_position()
	for c in [_topo, _barra_topo, _barra, _barra_opcoes, _painel_modelos, _painel_props, _explorador, painel_op]:
		if c.visible and c.get_global_rect().has_point(m):
			return true
	return false


func _mouse_entrou() -> void:
	# Pega o foco do teclado ao entrar na vista (sem roubar de um campo de texto).
	var foco := get_viewport().gui_get_focus_owner()
	if not (foco is LineEdit or foco is TextEdit):
		_superficie.grab_focus()


func _mouse_saiu() -> void:
	if _arrasto.is_empty():
		vista.definir_hover("")
		vista.definir_cursor(null, false)


func _entrada_vista(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_mouse = e.position
		_movimento(e)
	elif e is InputEventMouseButton:
		_mouse = e.position
		if e.pressed and _menu_ocupado():
			_superficie.accept_event()   # o clique que escolheu no menu não seleciona nem constrói
			return
		_botao_mouse(e)
	_superficie.accept_event()


func _botao_mouse(e: InputEventMouseButton) -> void:
	if not (DIAG_CLIQUE and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		_botao_mouse_interno(e)
		return
	_diag_chegou = true
	var antes := vista.selecao.duplicate()
	var estado := _diag_estado(e)
	_botao_mouse_interno(e)
	var depois_arrasto := str(_arrasto.get("tipo", ""))
	_diag_log("clique(%s) arrasto=%s sel=%s" % [estado["texto"].get_slice(" arrasto_antes", 0), depois_arrasto if depois_arrasto != "" else "-", str(vista.selecao)])
	if vista.selecao != antes or not _e_transformacao(ferramenta):
		return
	var h := vista.escolher(e.position)
	var acertou := str(h.get("id", ""))
	# Suspeito: sobrou algo pendente (arrasto, G, simulação, Alt) ou o raio acertou um objeto que
	# não foi selecionado e nenhum arrasto ficou aguardando o soltar.
	var suspeito: bool = estado["pendente"] or estado["arrasto"] != ""
	if not modo_edicao and acertou != "" and not antes.has(acertou) and depois_arrasto == "" and not e.shift_pressed and not e.ctrl_pressed:
		suspeito = true
	if not suspeito:
		return
	print("[Mapa·diag] clique esquerdo SEM EFEITO | %s | arrasto_depois=%s | raio=%s | foco=%s | sob_o_mouse=%s | sel=%s | últimos=%s" % [
		estado["texto"], depois_arrasto, acertou if acertou != "" else "(nada)", _diag_nome(get_viewport().gui_get_focus_owner()),
		_diag_nome(get_viewport().gui_get_hovered_control()), str(vista.selecao), str(_diag_hist)])


func _botao_mouse_interno(e: InputEventMouseButton) -> void:
	# Apertou o botão esquerdo com um arraste de esticar/mover ainda de pé: o soltar se perdeu (a janela perdeu o
	# foco, o mouse soltou fora). Cancela o velho e deixa este clique valer como clique novo.
	if e.pressed and e.button_index == MOUSE_BUTTON_LEFT and str(_arrasto.get("tipo", "")) in ["alca", "mover", "caixa_sel", "clique_sel", "abertura", "dim"]:
		_cancelar_arrasto()
	if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed and _roda and _roda.aberta():
		_roda.voltar()   # botão direito = Esc
		return
	if modo_edicao and edicao_malha.interativo() and edicao_malha.botao_interativo(e):
		return
	if edicao_malha.movendo and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if e.button_index == MOUSE_BUTTON_LEFT:
			edicao_malha.confirmar()
		else:
			edicao_malha.cancelar()
		return
	if transformar.ativo and transformar.pelo_arrasto and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		# Arrastando o gizmo: soltar confirma, botão direito cancela.
		if e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			transformar.confirmar()
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			transformar.cancelar()
		return
	if transformar.ativo and transformar.modo in ["chanfro", "arco", "ponte"] and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed:
			transformar.roda(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1, e.ctrl_pressed)
		return
	if transformar.ativo and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if e.button_index == MOUSE_BUTTON_LEFT:
			transformar.confirmar()
		else:
			transformar.cancelar()
		return
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not e.pressed:
				return
			var dir := 1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if _voando():
				# Botão direito segurado + roda: velocidade do voo (multiplicativa). Já não é um clique: sem menu ao soltar.
				_arrasto = {"tipo": "voo"}
				var vel := vista.camera.ajustar_velocidade(dir)
				_aviso_curto("Velocidade do voo ×%.2f" % vel, false, 1.0)
				_voo_vel_mudou = true
				return
			if ferramenta == "pincel" and e.shift_pressed:
				pincel.ajustar_raio(dir)
				return
			if ferramenta == "terreno" and e.shift_pressed:
				terreno.ajustar_raio(dir)
				return
			if _arrasto.get("tipo", "") == "bloco_altura":
				_arrasto["altura"] = maxf(_passo_altura() if _passo_altura() > 0 else 0.1, _arrasto["altura"] + dir * maxf(_passo_altura(), 0.25))
				_arrasto["altura_roda"] = true
				_atualizar_fantasma_bloco()
				sons.tocar("encaixar")
				return
			var alvo = vista.escolher(e.position).get("pos", vista.no_plano(e.position, 0.0))
			vista.camera.zoom(0.88 if dir > 0 else 1.0 / 0.88, alvo)
		MOUSE_BUTTON_MIDDLE:
			if e.pressed:
				_arrasto = {"tipo": "pan" if e.shift_pressed else "orbitar"}
			elif _arrasto.get("tipo", "") in ["pan", "orbitar"]:
				_arrasto = {}
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				if _arrasto.get("tipo", "") == "traco_desenho":
					_terminar_traco(false)
					return
				# Qualquer gesto de pé (mover, alça, caixa de seleção, desenhar bloco...): cancela, como o Esc.
				if str(_arrasto.get("tipo", "")) not in ["", "direito", "voo", "orbitar", "pan"]:
					_cancelar_arrasto()
					return
				_arrasto = {"tipo": "direito", "inicio": e.position}
			else:
				if _arrasto.get("tipo", "") == "direito":
					# Clique sem arrastar = Esc. Sem mais nada para o Esc fazer (ou com Shift), o menu da vista.
					_arrasto = {}
					if e.shift_pressed or not _cancelar_um_passo():
						_menu_contexto(e.position)
				elif _arrasto.get("tipo", "") == "voo":
					_arrasto = {}
					if _voo_vel_mudou:
						_voo_vel_mudou = false
						_salvar_config()   # a velocidade do voo fica lembrada
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				_superficie.grab_focus()
				# Alt orbita, menos em cima de uma alça (aí é redimensionar proporcional).
				if e.alt_pressed and not (modo_edicao and edicao_malha.ativo()) and (ferramenta != "selecionar" or vista.alca_em(e.position) < 0):
					_arrasto = {"tipo": "orbitar"}
					return
				if e.double_click and _ferr() == "selecionar" and not vista.selecao.is_empty() and not modo_edicao:
					# Duplo clique no muro selecionado: ponto novo ali, já pegando para arrastar.
					var hd := vista.escolher(e.position, ["tracos"])
					if vista.selecao.size() == 1 and hd.get("id", "") == vista.selecao[0] and int(hd.get("abertura", -1)) < 0:
						_inserir_ponto_aqui(hd["id"], hd["pos"], true)
						return
					_enquadrar_selecao()
					return
				_clique(e)
			else:
				_soltou(e)


## DIAGNÓSTICO TEMPORÁRIO: imprime no Output da Godot os cliques da vista que não selecionaram
## (para achar o "ferramenta de seleção ativa mas não clica"). Tirar depois de achar a causa.
const DIAG_CLIQUE := true
var _diag_chegou := false
## Os últimos eventos que mudam o estado (ferramenta, tipo de seleção, cliques), para o diagnóstico mostrar o caminho até aqui.
var _diag_hist: Array = []


func _diag_log(texto: String) -> void:
	_diag_hist.append(texto)
	if _diag_hist.size() > 10:
		_diag_hist.pop_front()


func _diag_nome(c: Node) -> String:
	if c == null:
		return "(nenhum)"
	return "%s '%s' %s" % [c.get_class(), c.name, str(c.get_path()) if c.is_inside_tree() else ""]


func _diag_estado(e: InputEventMouseButton) -> Dictionary:
	var arrasto := str(_arrasto.get("tipo", ""))
	var pendente := transformar.ativo or edicao_malha.movendo or simulando or e.alt_pressed or e.double_click
	var t := "ferr=%s(tipo=%s) edicao=%s/%s arrasto_antes=%s transformar=%s G_malha=%s simulando=%s alt=%s shift=%s ctrl=%s duplo=%s pos=%s" % [
		ferramenta, "tweak", modo_edicao, modo_sel, arrasto if arrasto != "" else "-", transformar.ativo, edicao_malha.movendo,
		simulando, e.alt_pressed, e.shift_pressed, e.ctrl_pressed, e.double_click, str(e.position)]
	return {"texto": t, "arrasto": arrasto, "pendente": pendente}


## O clique caiu sobre a área da vista no mundo todo, mas a vista não o recebeu: algo por cima o engoliu.
func _diag_ao_clicar(e: InputEventMouseButton) -> void:
	if not _superficie.get_global_rect().has_point(e.position):
		return
	_diag_chegou = false
	var sob := _diag_nome(get_viewport().gui_get_hovered_control())
	var foco := _diag_nome(get_viewport().gui_get_focus_owner())
	var pos := e.position
	await get_tree().process_frame
	if not _diag_chegou:
		print("[Mapa·diag] clique NÃO CHEGOU na vista em %s | sob_o_mouse=%s | foco=%s | ferr=%s arrasto=%s" % [str(pos), sob, foco, ferramenta, str(_arrasto.get("tipo", "-"))])


func _movimento(e: InputEventMouseMotion) -> void:
	if modo_edicao and edicao_malha.interativo() and _arrasto.is_empty():
		edicao_malha.movimento_interativo(e.position)
		return
	if transformar.ativo and _arrasto.is_empty():
		transformar.atualizar()
		return
	var tipo := str(_arrasto.get("tipo", ""))
	match tipo:
		"orbitar":
			vista.camera.orbitar(e.relative)
			return
		"pan":
			vista.camera.pan(e.relative, size.y)
			return
		"direito":
			if e.position.distance_to(_arrasto["inicio"]) > 4.0:
				_arrasto = {"tipo": "voo"}
			return
		"voo":
			vista.camera.olhar(e.relative)
			return
		"mover_pendente":
			if e.position.distance_to(_arrasto["inicio"]) > 4.0:
				_arrasto["tipo"] = "mover"
				if e.shift_pressed:
					_arrasto["copiar"] = true   # Shift apertado depois do clique, antes de arrastar
			return
		"caixa_sel":
			_arrastando_caixa_sel()
			return
		"clique_sel":
			if e.position.distance_to(_arrasto["inicio"]) > 4.0:
				var cs: Dictionary = _arrasto
				_arrasto = {"tipo": "caixa_sel", "inicio": cs["inicio"], "somar": cs["somar"], "tirar": cs["tirar"]}
				if cs.has("malha"):
					edicao_malha.escolha_voltar(cs["malha"])
				else:
					partes = cs["partes"]
					_desenhar_edicao()
				_arrastando_caixa_sel()
			return

		"pincel":
			pincel.mover(e.position)
			return
		"terreno":
			terreno.mover(e.position)
			return
		"tweak_edicao":
			if e.position.distance_to(_arrasto["inicio"]) > 4.0:
				var ini: Vector2 = _arrasto["inicio"]
				_arrasto = {}
				var agora := _mouse
				_mouse = ini
				if _iniciar_transformar("mover", "", true):
					_mouse = agora
					transformar.atualizar()
				else:
					_mouse = agora
			return
		"mover":
			_arrastando_mover()
			return
		"alca":
			_arrastando_alca()
			return
		"abertura":
			_arrastando_abertura()
			return
		"dim":
			_arrastando_dim()
			return
		"bloco_base", "area_base":
			_arrastando_base()
			return
		"bloco_altura":
			_arrastando_altura()
			return
		"ligar":
			_arrastando_ligar()
			return
		"traco_ponto":
			_arrastando_ponto()
			return
	_hover()


func _hover() -> void:
	if vista.gizmo_tipo != "":
		# Gizmo: a peça sob o mouse acende (enquanto nada está sendo arrastado).
		var gh: Dictionary = vista.gizmo_em(_mouse) if (_arrasto.is_empty() and not transformar.ativo and not simulando) else {}
		vista.gizmo_realcar(gh)
	if simulando:
		var h := vista.escolher(_mouse, ["ativadores"])
		vista.definir_hover(h.get("id", ""))
		_superficie.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not h.is_empty() else Control.CURSOR_ARROW
		return
	match _ferr():
		"traco":
			var q = _ponto_traco(_mouse)
			vista.definir_cursor(Vector3(q[0], _arrasto.get("y", 0.0), q[1]) if q != null else null, q != null)
			if _arrasto.get("tipo", "") == "traco_desenho":
				var pts: Array = _arrasto["pontos"].duplicate()
				var fecha := false
				if q != null:
					if pts.size() >= 3 and Vector2(q[0], q[1]).distance_to(Vector2(pts[0][0], pts[0][1])) < 0.01:
						fecha = true
					else:
						pts.append(q)
				vista.previa_traco(_traco_temp(pts, fecha), "", q)
			return
		"selecionar":
			var pt := vista.ponto_em(_mouse)
			vista.realcar_ponto(pt)
			if not pt.is_empty():
				vista.definir_hover("")
				_superficie.mouse_default_cursor_shape = Control.CURSOR_MOVE if (pt.has("indice") or pt.has("mover_abertura")) else Control.CURSOR_CROSS
				return
			var alca := vista.alca_em(_mouse)
			vista.realcar_alca(alca)
			var tomada := vista.tomada_em(_mouse)
			if alca >= 0 or tomada != "":
				vista.definir_hover("")
				_superficie.mouse_default_cursor_shape = Control.CURSOR_DRAG if tomada != "" else Control.CURSOR_MOVE
				return
			var h := vista.escolher(_mouse)
			vista.definir_hover(h.get("id", ""))
			_superficie.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not h.is_empty() else Control.CURSOR_ARROW
		"bloco":
			_atualizar_cursor_base()
			vista.definir_hover("")
		"ativador":
			var h := vista.escolher(_mouse, ["blocos"])
			if opcao["ativador"] == "area":
				var p = _ponto_base(_mouse)
				vista.definir_cursor(p["ponto"] if p else null, p != null)
			elif opcao["ativador"] in ["placa", "temporizador", "logica"]:
				var p = _ponto_base(_mouse)
				if p:
					vista.fantasma_ativador(opcao["ativador"], p["ponto"], Vector3.UP)
			elif not h.is_empty():
				vista.fantasma_ativador(opcao["ativador"], _sn3(h["pos"], _passo() * 0.25 if _passo() > 0 else 0.0), h["normal"])
			else:
				var p = vista.no_plano(_mouse, 0.0)
				if p is Vector3:
					vista.fantasma_ativador(opcao["ativador"], _sn3(p, _passo()), Vector3.UP)
		"ouvinte":
			var h := vista.escolher(_mouse, ["blocos"])
			vista.definir_hover(h.get("id", "") if CMPresets.OUVINTES[opcao["ouvinte"]]["precisa_alvo"] else "")
		"borracha":
			var h := vista.escolher(_mouse)
			vista.definir_hover(h.get("id", ""))
		"modelo":
			var h := vista.escolher(_mouse, ["blocos"])
			vista.definir_hover(h.get("id", ""))
		"pincel":
			vista.definir_hover("")
			pincel.hover()
		"terreno":
			vista.definir_hover("")
			terreno.hover()


## O anel do cursor ao colocar: no chão e na Grade deitado; na orientação Normal sobre a face sob o mouse (o quadro de
## uma parede, ou a face inclinada), de frente para a normal dela.
func _atualizar_cursor_base() -> void:
	var p = _ponto_base(_mouse, true)
	if p == null:
		vista.definir_cursor(null, false)
		return
	var pos: Vector3 = p["ponto"]
	var n := Vector3.UP
	if orient_colocar == "normal":
		if p.has("quadro"):
			n = p["quadro"]["n"]
		else:
			var h := vista.escolher(_mouse, ["blocos"])
			if not h.is_empty() and h["normal"].y > 0.5 and h["normal"].y < 0.999:
				n = h["normal"]
				pos = h["pos"]
	vista.definir_cursor(pos, true, n)


## Ponto da grade sob o mouse: sobre o topo de um bloco ou no chão. {ponto, altura} ou null.
func _ponto_base(tela: Vector2, com_quadro: bool = false):
	var h := vista.escolher(tela, ["blocos"])
	if com_quadro and orient_colocar == "normal" and not h.is_empty() and absf(h["normal"].y) < 0.5:
		var q := _quadro_parede(h)
		return {"ponto": _quadro_ponto(q, q["a0"], q["b0"]), "altura": h["pos"].y, "quadro": q}
	var altura := 0.0
	if not h.is_empty() and h["normal"].y > 0.5:
		altura = h["pos"].y
	if orient_colocar == "grade":
		altura = _sn(altura, cmd.mapa.grade_passo())
	var p = vista.no_plano(tela, altura)
	if p == null:
		return null
	var s := _passo()
	return {"ponto": Vector3(_sn(p.x, s), altura, _sn(p.z, s)), "altura": altura}


## O quadro de construção rente a uma face vertical `h` (resultado de vista.escolher): n = a normal para fora, u = o
## eixo horizontal ao longo da face, `ref`/`d` = de onde medir (a grade vale no mundo quando a face é alinhada).
func _quadro_parede(h: Dictionary) -> Dictionary:
	var n: Vector3 = h["normal"]
	n.y = 0.0
	n = n.normalized()
	var u := Vector3.UP.cross(n).normalized()
	var b := cmd.mapa.achar(h["id"])
	var centro := CMMapa.aabb_bloco(b).get_center()
	var alinhada := maxf(absf(u.x), absf(u.z)) > 0.999
	var ref := Vector3.ZERO if alinhada else Vector3(centro.x, 0.0, centro.z)
	var d: float = ((h["pos"] as Vector3) - ref).dot(n)
	var s := _passo()
	var pos: Vector3 = h["pos"]
	return {"n": n, "u": u, "ref": ref, "d": d, "a0": _sn((pos - ref).dot(u), s), "b0": _sn(pos.y, s),
		"giro": rad_to_deg(atan2(-u.z, u.x)), "eixo_u": "x" if absf(u.x) >= absf(u.z) else "z"}


## O ponto do mundo no quadro, na coordenada `a` (ao longo de u) e `b` (altura).
func _quadro_ponto(q: Dictionary, a: float, b: float) -> Vector3:
	return q["ref"] + q["u"] * a + Vector3.UP * b + q["n"] * q["d"] - Vector3.UP * (q["ref"] as Vector3).y


## A caixa (AABB guardada) e o giro do bloco no quadro, com a profundidade `prof` para fora da face.
func _caixa_quadro(q: Dictionary, a1: float, b1: float, prof: float) -> Dictionary:
	var s := _passo() if _passo() > 0 else 0.05
	var amin := minf(q["a0"], a1)
	var bmin := minf(q["b0"], b1)
	var w := maxf(absf(a1 - q["a0"]), s)
	var h := maxf(absf(b1 - q["b0"]), s)
	var centro: Vector3 = _quadro_ponto(q, amin + w * 0.5, bmin + h * 0.5) + q["n"] * (prof * 0.5)
	var giro := fposmod(snappedf(float(q["giro"]) + float(giro_pincel), 0.01), 360.0)
	var impar := int(round(giro / 90.0)) % 2 == 1
	var tam := Vector3(prof, h, w) if impar else Vector3(w, h, prof)
	return {"aabb": AABB(centro - tam * 0.5, tam), "giro": giro}


## O bloco em construção como (AABB, giro), pelo quadro de parede ou pela base no chão.
func _bloco_em_construcao(altura: float) -> Dictionary:
	if _arrasto.has("quadro"):
		return _caixa_quadro(_arrasto["quadro"], float(_arrasto["a1"]), float(_arrasto["b1"]), altura)
	return {"aabb": _aabb_base(altura), "giro": _giro_do_bloco()}


## Travas de eixo na construção: X, Y ou Z (de novo solta); Shift+eixo ignora só aquele eixo e deixa os outros.
func _eixo_livre(eixo: String) -> bool:
	var t: Dictionary = _arrasto.get("trava", {})
	var lock := str(t.get("eixo", ""))
	if lock == "":
		return true
	return eixo != lock if bool(t.get("excluir", false)) else eixo == lock


func _travar_eixo(eixo: String, excluir: bool) -> void:
	var t: Dictionary = _arrasto.get("trava", {})
	if str(t.get("eixo", "")) == eixo and bool(t.get("excluir", false)) == excluir:
		_arrasto.erase("trava")
		_aviso_curto("Eixos livres", false, 1.2)
	else:
		_arrasto["trava"] = {"eixo": eixo, "excluir": excluir}
		_aviso_curto(("Ignorando %s: move nos outros eixos" if excluir else "Travado em %s") % CMEixos.rotulo(eixo), false, 1.2)
	if _arrasto.get("tipo", "") == "bloco_base":
		_arrastando_base()
	elif _arrasto.get("tipo", "") == "bloco_altura":
		_arrasto["altura_roda"] = false
		_arrastando_altura()


## Liga ou desliga "Z para cima": só troca o que as teclas e os rótulos chamam de Y e Z (os dados não mudam).
## "largura × altura × profundidade" na ordem dos eixos do usuário (com Z para cima: x × y(prof.) × z(altura)).
func _medidas(t: Vector3) -> String:
	var partes := PackedStringArray()
	for e in CMEixos.ordem():
		partes.append(CMVista._num(t[["x", "y", "z"].find(e)]))
	return " × ".join(partes)


func definir_z_acima(ligado: bool, salvar: bool = true) -> void:
	CMEixos.definir(ligado)
	# As cores dos eixos seguem o rótulo: refaz o gizmo e as alças com as novas.
	if vista != null:
		vista.atualizar_alcas()
		if vista.gizmo_tipo != "":
			vista.definir_gizmo(vista.gizmo_tipo, vista.gizmo_pos, vista.gizmo_sem_giro, vista.gizmo_base)
	if salvar:
		_aviso_curto("Z para cima ligado: Z é o vertical, Y a profundidade" if ligado else "Z para cima desligado: Y é o vertical")
		_salvar_config()
	_atualizar_rodape()


func _definir_orientacao(o: String, avisar: bool = true) -> void:
	orient_colocar = o if ORIENTACOES.has(o) else "chao"
	if avisar:
		_aviso_curto("Orientação da construção: %s" % ORIENTACOES[orient_colocar])
		_salvar_config()
	_atualizar_botao_orient()
	_atualizar_rodape()


## Como vista.escolher, mas um clique simples no mesmo ponto em que já está selecionado
## o objeto da frente passa ao seguinte sob o cursor (como no Blender).
func _escolher_ciclando(e: InputEventMouseButton) -> Dictionary:
	var todos := vista.escolher_todos(e.position)
	if todos.is_empty():
		_ultimo_clique = {}
		return {}
	var ids := todos.map(func(x): return x["id"])
	var i := 0
	# Portão: o clique de novo nele abre e fecha, em vez de passar ao objeto de trás.
	if int(todos[0].get("abertura", -1)) >= 0:
		_ultimo_clique = {}
		return todos[0]
	# Traço inteiro selecionado: o clique de novo nele desce para a parte (pilar ou trecho).
	if str(todos[0].get("parte", "")) != "" and vista.selecao == [todos[0]["id"]] and parte_sel.is_empty() \
			and not e.ctrl_pressed and not e.shift_pressed:
		_ultimo_clique = {"pos": e.position, "ids": ids, "parte": true}
		return todos[0]
	if not e.ctrl_pressed and not e.shift_pressed and vista.selecao.size() == 1 \
			and _ultimo_clique.get("pos", Vector2(-999, -999)).distance_to(e.position) < 4.0 \
			and Array(_ultimo_clique.get("ids", [])) == ids:
		var j := ids.find(vista.selecao[0])
		if j >= 0 and ids.size() > 1:
			# Apertar de novo no mesmo ponto passa ao objeto de trás, mas só se for um CLIQUE: se o
			# botão virar arraste, é o objeto escolhido que se move (senão arrastar o que acabou de
			# escolher pegava o chão atrás dele). Quem chama escolhe o de trás ao soltar sem mexer.
			_ultimo_clique = {"pos": e.position, "ids": ids}
			var atual: Dictionary = todos[j].duplicate()
			atual["ciclar_para"] = todos[(j + 1) % ids.size()]
			_diag_log("aperto repetido no mesmo ponto: %s segue escolhido; passa a %s se soltar sem arrastar" % [ids[j], ids[(j + 1) % ids.size()]])
			return atual
	_ultimo_clique = {"pos": e.position, "ids": ids}
	return todos[i]


func _agrupar() -> void:
	var r := executar("agrupar", {"ids": vista.selecao})
	if r.get("ok", false):
		sons.tocar("agrupar")
		_selecionar([r["id"]])
		_aviso_curto("Grupo criado: arraste no explorador para pôr ou tirar coisas dele")


func _desagrupar() -> void:
	var r := executar("desagrupar", {"ids": vista.selecao})
	if r.get("ok", false):
		_selecionar(r["ids"])


func _selecionar_abertura(traco: String, indice: int) -> void:
	parte_sel = {"traco": traco, "indice": indice}
	_selecionar([traco])


## Ponto novo no traço onde o mouse está (projetado no trecho mais perto, com snap ao longo dele).
## `arrastar`: já começa a arrastar o ponto novo.
func _inserir_ponto_aqui(id: String, onde: Vector3, arrastar: bool = false) -> bool:
	var t := cmd.mapa.achar(id)
	var perto := CMTracos.mais_perto(t, Vector2(onde.x, onde.z))
	if perto.is_empty():
		return false
	var pts := CMTracos.pontos(t)
	var sg := int(perto["segmento"])
	var a: Vector2 = pts[sg]
	var b: Vector2 = pts[(sg + 1) % pts.size()]
	var l := a.distance_to(b)
	var u := float(perto["t"])
	if _passo() > 0.0 and l > 0.01:
		u = snappedf(u * l, _passo()) / l
	if u * l < 0.3 or (1.0 - u) * l < 0.3:
		_aviso_curto("Perto demais de um ponto: arraste o ponto que já existe")
		return false
	var q := a.lerp(b, u)
	var r := executar("traco_ponto_inserir", {"id": id, "segmento": sg, "pos": [q.x, q.y]})
	if not r.get("ok", false):
		return false
	parte_sel = {}
	_selecionar([id], false)
	sons.tocar("encaixar")
	vista.pulso(Vector3(q.x, float(t.get("y", 0.0)), q.y), CMTema.DESTAQUE, 0.5)
	if arrastar:
		_arrasto = {"tipo": "traco_ponto", "id": id, "indice": int(r["indice"]), "t": cmd.mapa.achar(id).duplicate(true)}
	return true


func _selecionar_parte(traco: String, parte: String) -> void:
	parte_sel = {"traco": traco, "parte": parte}
	_selecionar([traco])
	sons.tocar("selecionar")


func _arrastando_abertura() -> void:
	if not _arrasto["movido"] and _mouse.distance_to(_arrasto["inicio"]) < 5.0:
		return
	_arrasto["movido"] = true
	var t: Dictionary = cmd.mapa.achar(_arrasto["traco"]).duplicate(true)
	var p = vista.no_plano(_mouse, float(_arrasto["y"]))
	if p == null:
		return
	var alvo: Vector3 = _arrasto["centro"] + (p - _arrasto["pega"])
	var perto := CMTracos.mais_perto(t, Vector2(alvo.x, alvo.z))
	var ab: Dictionary = t["aberturas"][_arrasto["indice"]]
	var novo := ab.duplicate()
	novo["segmento"] = int(perto["segmento"])
	novo["t"] = snappedf(float(perto["t"]), 0.001)
	# Snap: o centro do portão anda em passos da grade ao longo do trecho.
	var pts := CMTracos.pontos(t)
	var l: float = pts[novo["segmento"]].distance_to(pts[(novo["segmento"] + 1) % pts.size()])
	if _passo() > 0.0 and l > 0.01:
		novo["t"] = clampf(snappedf(novo["t"] * l, _passo()) / l, 0.0, 1.0)
	var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
	if cmd.abertura_sobrepoe(t, novo, _arrasto["indice"], est):
		return
	t["aberturas"][_arrasto["indice"]] = novo
	_arrasto["novo"] = novo
	if vista.nos.has(t["id"]):
		vista.nos[t["id"]].visible = false
	# Snap suave: o portão desliza até o passo (trocando de trecho ele vai direto).
	var i_ab: int = _arrasto["indice"]
	var desenhar := func(x: Transform3D):
		var t2 := t.duplicate(true)
		t2["aberturas"][i_ab]["t"] = x.origin.x
		vista.previa_traco(t2)
	vista.suavizar_para("portao%d" % int(novo["segmento"]), Transform3D(Basis.IDENTITY, Vector3(float(novo["t"]), 0, 0)), desenhar)


func _terminar_abertura() -> void:
	var a := _arrasto
	_arrasto = {}
	vista.limpar_previa(a["traco"])
	if a["movido"]:
		if a.has("novo"):
			executar("abertura_editar", {"traco": a["traco"], "indice": a["indice"], "segmento": a["novo"]["segmento"], "t": a["novo"]["t"]})
			sons.tocar("encaixar")
	elif a["ja"]:
		var ab: Dictionary = cmd.mapa.achar(a["traco"])["aberturas"][a["indice"]]
		executar("abertura_editar", {"traco": a["traco"], "indice": a["indice"], "aberto": not bool(ab.get("aberto", false))})
	_selecionar_abertura(a["traco"], a["indice"])


## Alça de tamanho do portão ou da parte: calcula os campos novos e mostra a prévia.
func _arrastando_dim() -> void:
	var d: Dictionary = _arrasto["dim"]
	var sel: Dictionary = _arrasto["sel"]
	var p := vista.na_reta(_mouse, d["pos"], d["eixo"])
	var delta: float = (p - _arrasto["p0"]).dot(d["eixo"].normalized())
	var tam: Vector3 = d["tam"]
	var campo: String = d["campo"]
	var atual: float = tam.y if campo == "altura" else (tam.x if campo == "largura" else tam.z)
	var t: Dictionary = _arrasto["t"].duplicate(true)
	var mudar := {}
	if sel.has("indice"):
		# Portão: altura em metros; largura move só o lado puxado (o outro fica parado).
		var ab: Dictionary = t["aberturas"][sel["indice"]]
		var novo := maxf(0.5, atual + delta)
		if _passo() > 0.0:
			novo = maxf(0.5, snappedf(novo, _passo()))
		delta = novo - atual
		mudar[campo] = novo
		if campo == "largura":
			var pts := CMTracos.pontos(t)
			var sg := int(ab.get("segmento", 0))
			var l: float = pts[sg].distance_to(pts[(sg + 1) % pts.size()])
			mudar["t"] = clampf(float(ab.get("t", 0.5)) + float(d["lado"]) * delta * 0.5 / maxf(l, 0.01), 0.0, 1.0)
		for k in mudar:
			ab[k] = mudar[k]
		var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
		if cmd.abertura_sobrepoe(t, ab, sel["indice"], est):
			return
	else:
		# Parte: multiplicador sobre o atual; largura e espessura crescem para os dois lados.
		var fator := 2.0 if campo != "altura" else 1.0
		var novo := maxf(0.1, atual + delta * fator)
		if _passo() > 0.0 and campo == "altura":
			novo = maxf(0.1, snappedf(novo, _passo()))
		var o: Dictionary = t.get("partes", {}).get(sel["parte"], {})
		mudar[campo] = snappedf(float(o.get(campo, 1.0)) * novo / maxf(atual, 0.01), 0.001)
		if not t.has("partes"):
			t["partes"] = {}
		var o2 := o.duplicate()
		o2[campo] = mudar[campo]
		t["partes"][sel["parte"]] = o2
	_arrasto["mudar"] = mudar
	sons.elastico(atual + delta)
	var tid: String = t["id"]
	var desenhar := func(x: Transform3D):
		var t2 := t.duplicate(true)
		var onde: Dictionary = t2["aberturas"][sel["indice"]] if sel.has("indice") else t2["partes"][sel["parte"]]
		onde[campo] = x.origin.x
		if mudar.has("t"):
			onde["t"] = x.origin.y
		vista.previa_traco(t2, tid)
	vista.suavizar_para("dim", Transform3D(Basis.IDENTITY, Vector3(float(mudar[campo]), float(mudar.get("t", 0.0)), 0)), desenhar)
	_aviso_curto("%s: %s m" % [campo.capitalize(), CMVista._num(snappedf(atual + delta * (1.0 if sel.has("indice") or campo == "altura" else 2.0), 0.01))])


func _terminar_dim() -> void:
	var a := _arrasto
	_arrasto = {}
	var sel: Dictionary = a["sel"]
	vista.limpar_previa(sel["traco"])
	if a.get("mudar", {}).is_empty():
		return
	var p: Dictionary = a["mudar"].duplicate()
	p["traco"] = sel["traco"]
	if sel.has("indice"):
		p["indice"] = sel["indice"]
		executar("abertura_editar", p)
		_selecionar_abertura(sel["traco"], sel["indice"])
	else:
		p["parte"] = sel["parte"]
		executar("traco_parte_editar", p)
		_selecionar_parte(sel["traco"], sel["parte"])
	sons.tocar("encaixar")


func _clique(e: InputEventMouseButton) -> void:
	if simulando:
		var h := vista.escolher(e.position, ["ativadores"])
		if not h.is_empty():
			vista.simular_clique(h["id"])
			return
		# Clicar no próprio objeto vale como "interagir" com os componentes dele.
		h = vista.escolher(e.position, ["blocos", "tracos"])
		if int(h.get("abertura", -1)) >= 0 and vista.nos.has(h["id"]):
			var por = vista.nos[h["id"]].get_node_or_null("Portao%d" % int(h["abertura"]))
			if por:
				por.interagir(null)
				return
		if not h.is_empty():
			for a in cmd.mapa.lista("ativadores"):
				if a.get("dono", "") == h["id"] and Array(a.get("gatilhos", [])).has("interagir"):
					vista.simular_clique(a["id"])
		return
	if _arrasto.get("tipo", "") == "bloco_altura":
		_criar_bloco_pendente()
		return
	if _ferr() == "selecionar":
		# Gizmo das ferramentas Mover, Girar, Escalar e Transformar.
		var g := vista.gizmo_em(e.position)
		if not g.is_empty():
			_arrasto = {}
			_mouse = e.position
			_iniciar_transformar(g["modo"], g["eixo"], true)
			return
		if modo_edicao:
			_clique_edicao(e)
			return
	match _ferr():
		"traco":
			_clique_traco(e)
			return
		"selecionar":
			var pt := vista.ponto_em(e.position)
			if pt.has("mover_abertura") and parte_sel.has("indice"):
				var tr: String = parte_sel["traco"]
				var pos_m: Vector3 = pt["mover_abertura"]
				var por_m = vista.nos[tr].get_node_or_null("Portao%d" % int(parte_sel["indice"])) if vista.nos.has(tr) else null
				_arrasto = {"tipo": "abertura", "traco": tr, "indice": int(parte_sel["indice"]), "inicio": e.position, "movido": false, "ja": false,
					"y": pos_m.y, "pega": pos_m, "centro": por_m.global_position if por_m else pos_m}
				return
			if pt.has("dim"):
				var d: Dictionary = pt["dim"]
				_arrasto = {"tipo": "dim", "dim": d, "p0": vista.na_reta(e.position, d["pos"], d["eixo"]), "sel": parte_sel.duplicate(),
					"t": cmd.mapa.achar(parte_sel["traco"]).duplicate(true)}
				return
			if not pt.is_empty():
				var id: String = vista.selecao[0]
				var indice: int = pt.get("indice", -1)
				if pt.has("meio"):
					var r := executar("traco_ponto_inserir", {"id": id, "segmento": pt["meio"]})
					if not r.get("ok", false):
						return
					indice = r["indice"]
				_arrasto = {"tipo": "traco_ponto", "id": id, "indice": indice, "t": cmd.mapa.achar(id).duplicate(true)}
				return
			var tomada := vista.tomada_em(e.position)
			if tomada != "":
				_arrasto = {"tipo": "ligar", "de": tomada}
				return
			var alca := vista.alca_em(e.position)
			if alca >= 0:
				var id: String = vista.selecao[0]
				var varios := vista.selecao.size() > 1
				_arrasto = {"tipo": "alca", "id": id, "ids": vista.selecao.duplicate(), "varios": varios, "alca": alca,
					"extrudar": e.shift_pressed, "aabb": vista.caixa_alcas()}
				_arrasto["base"] = vista.base_alcas()
				_arrasto["p0"] = vista.na_reta(e.position, vista.posicao_alca(_arrasto["aabb"], alca), _arrasto["base"] * CMVista.EIXOS[alca])
				return
			var h := _escolher_ciclando(e)
			if h.is_empty():
				# Vazio: arrastar faz seleção por caixa; só clicar limpa.
				_arrasto = {"tipo": "caixa_sel", "inicio": e.position, "somar": e.shift_pressed, "tirar": e.ctrl_pressed}
				return
			var id: String = h["id"]
			if int(h.get("abertura", -1)) >= 0 and not e.ctrl_pressed and not e.shift_pressed:
				# Portão: seleciona só ele; arrastar move ao longo do traço; clicar de novo abre/fecha.
				var ja: bool = parte_sel.get("traco", "") == id and int(parte_sel.get("indice", -1)) == int(h["abertura"]) and vista.selecao == [id]
				_selecionar_abertura(id, int(h["abertura"]))
				# Guarda onde o clique pegou (altura e ponto): o portão anda junto, sem pular para o mouse.
				var por = vista.nos[id].get_node_or_null("Portao%d" % int(h["abertura"]))
				_arrasto = {"tipo": "abertura", "traco": id, "indice": int(h["abertura"]), "inicio": e.position, "movido": false, "ja": ja,
					"y": h["pos"].y, "pega": h["pos"], "centro": por.global_position if por else h["pos"]}
				return
			var parte := str(h.get("parte", ""))
			if parte != "" and not h.has("ciclar_para") and not e.ctrl_pressed and not e.shift_pressed and vista.selecao == [id] \
					and (parte_sel.is_empty() or parte_sel.get("parte", "") != parte or parte_sel.has("indice")):
				# Clique no traço já selecionado: seleciona a parte (pilar ou trecho) sob o mouse.
				_selecionar_parte(id, parte)
				return
			var sel := vista.selecao.duplicate()
			if e.ctrl_pressed:
				if sel.has(id):
					sel.erase(id)
				else:
					sel.append(id)
			elif e.shift_pressed:
				if not sel.has(id):
					sel.append(id)
			elif not sel.has(id):
				sel = [id]
			_selecionar(sel)
			if sel.has(id):
				_comecar_mover(e.position, h, e.shift_pressed)
				if h.has("ciclar_para") and _arrasto.get("tipo", "") == "mover_pendente":
					_arrasto["ciclar_para"] = h["ciclar_para"]
		"bloco":
			var p = _ponto_base(e.position, true)
			if p == null:
				return
			_arrasto = {"tipo": "bloco_base", "p0": p["ponto"], "p1": p["ponto"], "altura_base": p["altura"], "inicio": e.position}
			if p.has("quadro"):
				_arrasto["quadro"] = p["quadro"]
				_arrasto["a1"] = p["quadro"]["a0"]
				_arrasto["b1"] = p["quadro"]["b0"]
			_atualizar_fantasma_bloco()
		"ativador":
			if opcao["ativador"] == "area":
				var p = _ponto_base(e.position)
				if p:
					_arrasto = {"tipo": "area_base", "p0": p["ponto"], "p1": p["ponto"], "altura_base": p["altura"], "inicio": e.position}
					_atualizar_fantasma_bloco()
				return
			var h := vista.escolher(e.position, ["blocos"])
			var pos: Vector3
			var normal := Vector3.UP
			if opcao["ativador"] in ["placa", "temporizador", "logica"]:
				var pb = _ponto_base(e.position)
				if pb == null:
					return
				pos = pb["ponto"]
			elif not h.is_empty():
				pos = _sn3(h["pos"], _passo() * 0.25 if _passo() > 0 else 0.0)
				normal = h["normal"]
			else:
				var pp = vista.no_plano(e.position, 0.0)
				if pp == null:
					return
				pos = _sn3(pp, _passo())
			var r := executar("ativador_criar", {"preset": opcao["ativador"], "pos": CMMapa.arr(pos), "normal": CMMapa.arr(normal)})
			if r.get("ok", false):
				_selecionar([r["id"]])
				_aviso_curto("Arraste a bolinha azul até um bloco para ligar")
		"ouvinte":
			if not CMPresets.OUVINTES[opcao["ouvinte"]]["precisa_alvo"]:
				var h := vista.escolher(e.position)
				var pos: Vector3
				if not h.is_empty():
					pos = h["pos"] + h["normal"] * 0.4
				else:
					var pp = vista.no_plano(e.position, 0.0)
					if pp == null:
						return
					pos = pp + Vector3(0, 2.5 if opcao["ouvinte"] == "luz" else 1.0, 0)
				var r := executar("ouvinte_criar", {"preset": opcao["ouvinte"], "pos": CMMapa.arr(pos)})
				if r.get("ok", false):
					_selecionar([r["id"]])
				return
			var h := vista.escolher(e.position, ["blocos"])
			if h.is_empty():
				_aviso_curto("Clique num bloco")
				return
			var r := executar("ouvinte_criar", {"preset": opcao["ouvinte"], "alvo": h["id"]})
			if r.get("ok", false):
				_selecionar([r["id"]])
		"borracha":
			var h := vista.escolher(e.position)
			if not h.is_empty():
				executar("objeto_apagar", {"ids": [h["id"]]})
		"modelo":
			var h := vista.escolher(e.position, ["blocos"])
			if not h.is_empty():
				_abrir_seletor([h["id"]])
		"pincel":
			pincel.iniciar(e.position, e.ctrl_pressed)
		"terreno":
			terreno.iniciar(e.position, e.ctrl_pressed)


func _soltou(_e: InputEventMouseButton) -> void:
	var tipo := str(_arrasto.get("tipo", ""))
	vista.suavizar_fim()   # soltar assenta na hora
	match tipo:
		"pincel":
			pincel.terminar()
		"terreno":
			terreno.terminar()
		"orbitar":
			_arrasto = {}
		"mover_pendente":
			# Soltou sem arrastar: era um clique. Apertar de novo no mesmo ponto passa ao objeto de trás.
			var ciclar: Dictionary = _arrasto.get("ciclar_para", {})
			_arrasto = {}
			if not ciclar.is_empty():
				_selecionar([ciclar["id"]])
		"tweak_edicao":
			_arrasto = {}
		"caixa_sel":
			_terminar_caixa_sel()
		"clique_sel":
			_arrasto = {}
		"mover":
			_terminar_mover()
		"alca":
			_terminar_alca()
		"abertura":
			_terminar_abertura()
		"dim":
			_terminar_dim()
		"bloco_base":
			# Solta a base; agora a altura segue o mouse até o próximo clique.
			_arrasto["tipo"] = "bloco_altura"
			_arrasto["mouse_altura"] = _mouse
			var forma: String = opcao["bloco"]
			if forma == "plano":   # não tem altura: soltar a base já cria
				_arrasto["altura"] = CMFormas.ESPESSURA_PLANO
				_criar_bloco_pendente()
				return
			_arrasto["altura"] = maxf(_passo() * 4.0, 0.5) if _arrasto.has("quadro") else _altura_ultima.get(forma, 3.0)
			_atualizar_fantasma_bloco()
		"area_base":
			var a := _aabb_base(2.0)
			var centro := Vector3(a.get_center().x, a.position.y, a.get_center().z)
			_arrasto = {}
			vista.limpar_fantasma()
			var r := executar("ativador_criar", {"preset": "area", "pos": CMMapa.arr(centro), "tamanho": CMMapa.arr(a.size)})
			if r.get("ok", false):
				_selecionar([r["id"]])
		"ligar":
			_terminar_ligar()
		"traco_ponto":
			_terminar_ponto()


## Um passo da cascata do Esc e do botão direito (um clique, um passo): o gesto de pé, a simulação, no modo edição as
## partes escolhidas e depois o próprio modo, a seleção e a ferramenta. Falso quando não sobrou nada.
func _cancelar_um_passo() -> bool:
	if not _arrasto.is_empty():
		_cancelar_arrasto()
	elif simulando:
		_definir_simulacao(false)
	elif modo_edicao:
		var escolhido: bool = not (edicao_malha.sel_v.is_empty() and edicao_malha.sel_a.is_empty() and edicao_malha.sel_f.is_empty()) \
			or partes.values().any(func(p): return not p.is_empty())
		if escolhido:
			_selecionar_tudo_edicao(false)
		else:
			_definir_edicao(false)
	elif not vista.selecao.is_empty():
		_selecionar([])
	elif ferramenta != "selecionar":
		_selecionar_ferramenta("selecionar", true)
	else:
		return false
	return true


func _cancelar_arrasto() -> void:
	if not _arrasto.is_empty() and _arrasto.get("tipo", "") != "direito": sons.tocar("cancelar")
	var tipo := str(_arrasto.get("tipo", ""))
	if tipo in ["mover", "alca"]:
		vista.fim_previa_transformar()
		vista._rotulo.visible = false
		vista.reconstruir()
	if tipo == "traco_ponto":
		vista.limpar_previa(_arrasto["id"])
	_arrasto = {}
	vista.suavizar_fim()
	vista.limpar_previa()
	_atualizar_rodape()


# --- mover ----------------------------------------------------------------------

## `copiar` (Shift): arrastar solta cópias no destino; os originais ficam onde estão.
func _comecar_mover(tela: Vector2, h: Dictionary, copiar: bool = false) -> void:
	sons.tocar("pegar")
	var altura: float = h["pos"].y
	if cmd.mapa.tipo_de(h["id"]) == "blocos":
		altura = CMMapa.aabb_bloco(cmd.mapa.achar(h["id"])).position.y
	var p = vista.no_plano(tela, altura)
	if p == null:
		return
	var origens := {}
	for id in cmd.com_filhos(vista.selecao):
		if vista.nos.has(id):
			origens[id] = vista.nos[id].position
	_arrasto = {"tipo": "mover_pendente", "inicio": tela, "altura": altura, "p0": p, "origens": origens, "delta": Vector3.ZERO,
		"copiar": copiar}


func _arrastando_mover() -> void:
	var p = vista.no_plano(_mouse, _arrasto["altura"])
	if p == null:
		return
	var d: Vector3 = p - _arrasto["p0"]
	d.y = 0.0
	# A grade do arrasto corre pelos eixos do espaço escolhido (T): no Local, pelos do bloco.
	var quadro_e := base_local(cmd.com_filhos(vista.selecao)) if espaco == "local" else Basis.IDENTITY
	var passos := _sn3(quadro_e.inverse() * d, _passo())
	d = quadro_e * passos
	if not d.is_equal_approx(_arrasto["delta"]):
		_arrasto["delta"] = d
		sons.tocar("encaixar")
		var ids: Array = _arrasto["origens"].keys()
		if _arrasto.get("copiar", false):
			vista.limpar_fantasma()
			if d.length() > 0.0001:
				for id in ids:
					vista.fantasma_copia(id, Transform3D(Basis.IDENTITY, d), true, false)
		else:
			# Mesma prévia do G e do gizmo: snap suave, silhueta e contorno pontilhado.
			vista.previa_transformar(ids, Transform3D(Basis.IDENTITY, d))
		var rotulo := "%s, %s" % [CMVista._num(passos.x), CMVista._num(passos.z)]
		if _arrasto.get("copiar", false):
			rotulo = "cópia  " + rotulo
		vista.mostrar_rotulo(p + Vector3(0, 0.6, 0), rotulo)
	vista.definir_cursor(p, true)


func _terminar_mover() -> void:
	var d: Vector3 = _arrasto.get("delta", Vector3.ZERO)
	var ids: Array = _arrasto["origens"].keys()
	var copiar: bool = _arrasto.get("copiar", false)
	_arrasto = {}
	vista.fim_previa_transformar()
	vista.limpar_fantasma()
	vista.definir_cursor(null, false)
	vista._rotulo.visible = false
	if d.length() <= 0.0001:
		return
	sons.tocar("soltar")
	if copiar:
		var r := executar("objeto_duplicar", {"ids": vista.selecao, "delta": CMMapa.arr(d)})
		if r.get("ok", false):
			_selecionar(r["ids"].filter(func(x): return cmd.mapa.tipo_de(x) != "ligacoes"))
	else:
		executar("objeto_mover", {"ids": ids, "delta": CMMapa.arr(d)})


func _mover_teclado(d: Vector3) -> void:
	if vista.selecao.is_empty():
		return
	executar("objeto_mover", {"ids": vista.selecao, "delta": CMMapa.arr(d)})


# --- alças (redimensionar e extrudar) --------------------------------------------

## `shift` vem da tecla que acabou de mudar (Input.is_key_pressed ainda tem o valor antigo
## durante o evento); sem ela, vale o estado atual do teclado.
func _arrastando_alca(shift = null, espaco = null) -> void:
	var a: AABB = _arrasto["aabb"]
	var i: int = _arrasto["alca"]
	var eixo: Vector3 = CMVista.EIXOS[i]
	var base := vista.posicao_alca(a, i)
	# Bloco com giro livre: as alças e o arraste seguem os eixos dele (`quadro_b`); a conta é feita no
	# retângulo antes do giro e `_no_mundo` leva o resultado para o lugar certo.
	var quadro_b: Basis = _arrasto.get("base", Basis.IDENTITY)
	var girado := not quadro_b.is_equal_approx(Basis.IDENTITY)
	var p := vista.na_reta(_mouse, base, quadro_b * eixo)
	var k := int(absf(eixo.y) > 0.5) * 1 + int(absf(eixo.z) > 0.5) * 2
	var s := _passo() if k != 1 else _passo_altura()
	var nova := a
	# Conta o quanto o mouse andou desde o clique: a face não pula até a alça.
	var face0: float = a.end[k] if eixo[k] > 0 else a.position[k]
	var andou: float = (p - (_arrasto["p0"] as Vector3)).dot(quadro_b[k])
	var valor: float = face0 + _sn(andou, s) if girado else _sn(face0 + andou, s)
	# Snap por vértice/aresta/face: a face arrastada encosta no alvo sob o mouse.
	var alvo := {}
	if _passo() > 0.0 and snap_modos.values().has(true):
		alvo = CMSnap.procurar(vista.camera, _mouse, vista.alvos_snap(_arrasto["ids"]), snap_modos)
		if not alvo.is_empty():
			var c_a := a.get_center()
			valor = (c_a + quadro_b.inverse() * ((alvo["pos"] as Vector3) - c_a))[k]
	vista.marcar_snap(alvo)
	var proporcional: bool = Input.is_key_pressed(KEY_ALT) and not _arrasto["extrudar"]
	# Shift com o arraste já começado: os dois lados se mexem juntos (simétrico, pelo centro).
	# Shift antes de clicar continua sendo o extrudar (bloco novo colado na face).
	var com_shift: bool = Input.is_key_pressed(KEY_SHIFT) if shift == null else bool(shift)
	var simetrico: bool = com_shift and not _arrasto["extrudar"] and not proporcional
	# Vários objetos: Espaço (segurado) muda só o espaçamento entre eles, sem esticar nenhum.
	var so_espaco: bool = _arrasto["varios"] and (Input.is_key_pressed(KEY_SPACE) if espaco == null else bool(espaco))
	_arrasto["espaco"] = so_espaco
	var ext := a
	if _arrasto["extrudar"]:
		# Extrudar: bloco novo colado na face.
		var face := a.end[k] if eixo[k] > 0 else a.position[k]
		var comp := maxf(absf(valor - face), s if s > 0 else 0.05)
		var mn := a.position
		var mx := a.end
		if eixo[k] > 0:
			mn[k] = face
			mx[k] = face + comp
		else:
			mx[k] = face
			mn[k] = face - comp
		ext = _no_mundo(AABB(mn, mx - mn), a, quadro_b)
		_arrasto["nova"] = ext
		if _arrasto["varios"]:
			_fantasmas_multi(a, ext, so_espaco)
			vista.alcas_na_caixa(ext, i)
			return
		var b := cmd.mapa.achar(_arrasto["id"])
		vista.gesto_base = b
		vista.gesto_substitui = false
		if not _fantasma_malha(b, a, ext):
			vista.fantasma_bloco(str(b.get("forma", "caixa")), ext, float(b.get("giro", 0)))
		vista.alcas_na_caixa(ext, i)
		return
	var mn := a.position
	var mx := a.end
	var minimo := s if s > 0 else 0.05
	if proporcional:
		# Alt: cresce igual em todas as direções (proporcional), pelo centro e sem sair do chão.
		var c := a.get_center()
		var novo_l := maxf(minimo, (valor - a.position.y) if k == 1 and eixo[k] > 0 else (2.0 * absf(valor - c[k]) if k != 1 else a.end.y - valor))
		var f := novo_l / maxf(a.size[k], 0.001)
		var t := a.size * f
		nova = AABB(Vector3(c.x - t.x * 0.5, a.position.y if not (k == 1 and eixo[k] < 0) else a.end.y - t.y, c.z - t.z * 0.5), t)
	elif simetrico:
		var c := a.get_center()
		var meia := maxf(absf(valor - c[k]), minimo * 0.5)
		mn[k] = c[k] - meia
		mx[k] = c[k] + meia
		nova = AABB(mn, mx - mn)
	else:
		if eixo[k] > 0:
			mx[k] = maxf(valor, mn[k] + minimo)
		else:
			mn[k] = minf(valor, mx[k] - minimo)
		nova = AABB(mn, mx - mn)
	nova = _no_mundo(nova, a, quadro_b)
	sons.elastico(nova.size.length())
	if not nova.is_equal_approx(_arrasto.get("nova", AABB())):
		sons.tocar("encaixar")
	_arrasto["nova"] = nova
	vista.mostrar_rotulo(nova.get_center() + Vector3(0, nova.size.y * 0.5 + 0.4, 0), "%s m%s" % [_medidas(nova.size), "  · proporcional" if proporcional else ("  · simétrico" if simetrico else "")], CMEixos.cor(["x", "y", "z"][k]))
	if _arrasto["varios"]:
		# A prévia é o resultado: cada objeto com a mesma transformação que o comando vai aplicar.
		var xfs := _xfs_multi(_arrasto["ids"], a, nova, so_espaco)
		vista.previa_transformar(xfs.keys(), Transform3D.IDENTITY, xfs)
		vista.alcas_na_caixa(nova, i)
		return
	var b := cmd.mapa.achar(_arrasto["id"])
	if vista.nos.has(_arrasto["id"]):
		vista.nos[_arrasto["id"]].visible = false
	vista.gesto_base = b
	vista.gesto_substitui = true
	if not _fantasma_malha(b, a, nova):
		vista.fantasma_bloco(str(b.get("forma", "caixa")), nova, float(b.get("giro", 0)))
	vista.alcas_na_caixa(nova, i)


## `r` foi calculada nos eixos do bloco em volta do centro de `a`: o centro dela anda girado junto (a caixa
## continua sendo o retângulo antes do giro, agora no lugar certo).
func _no_mundo(r: AABB, a: AABB, quadro_b: Basis) -> AABB:
	var c := a.get_center()
	var novo_c := c + quadro_b * (r.get_center() - c)
	return AABB(novo_c - r.size * 0.5, r.size)


## Para cada objeto de `ids` (com os filhos), a transformação do mundo que o leva de onde está para onde fica quando o
## grupo `a` vira `nova`: bloco com o centro levado e as dimensões nos eixos dele (como objeto_transformar), o resto
## escalado em torno do próprio ponto. `so_espaco`: só o centro anda, nada estica.
func _xfs_multi(ids: Array, a: AABB, nova: AABB, so_espaco: bool) -> Dictionary:
	var esc := Vector3(nova.size.x / maxf(a.size.x, 0.001), nova.size.y / maxf(a.size.y, 0.001), nova.size.z / maxf(a.size.z, 0.001))
	var r := {}
	for id in cmd.com_filhos(ids):
		var o := cmd.mapa.achar(id)
		if o.is_empty() or not vista.nos.has(id) or not is_instance_valid(vista.nos[id]):
			continue
		if cmd.mapa.tipo_de(id) == "blocos":
			var c := CMMapa.aabb_bloco(o).get_center()
			var c2 := nova.position + (c - a.position) * esc
			if so_espaco:
				r[id] = Transform3D(Basis.IDENTITY, c2 - c)
				continue
			# O nó gira por giro_no (0 numa caixa de giro múltiplo de 90°: aí o referencial é o do mundo); com o nó girado
			# num quadrante ímpar (cunha, escada...), o X dele é o Z do mundo.
			var g := Basis(Vector3.UP, CMFormas.giro_no(o))
			var el := Vector3(esc.z, esc.y, esc.x) if (CMFormas.quadrante_impar(o) and CMFormas.giro_no(o) != 0.0) else esc
			var bs := g * Basis.from_scale(el) * g.inverse()
			r[id] = Transform3D(bs, c2 - bs * c)
		else:
			var p0: Vector3 = (vista.nos[id] as Node3D).global_position
			var p2 := nova.position + (p0 - a.position) * esc
			var bs2 := Basis.IDENTITY if so_espaco else Basis.from_scale(esc)
			r[id] = Transform3D(bs2, p2 - bs2 * p0)
	return r


## Shift+arrastar vários: as cópias (fantasmas) esticadas na caixa nova, com os originais onde estão.
func _fantasmas_multi(a: AABB, ext: AABB, so_espaco: bool) -> void:
	vista._limpar_nos_fantasma()
	var xfs := _xfs_multi(_arrasto["ids"], a, ext, so_espaco)
	for id in xfs:
		vista.fantasma_copia(id, xfs[id], true, false)
	vista.mostrar_rotulo(ext.get_center() + Vector3(0, ext.size.y * 0.5 + 0.4, 0), "%d cópias%s" % [_arrasto["ids"].size(), " (só espaçamento)" if so_espaco else ""])


## Aplica o esticar de vários: escala o grupo (objeto_transformar) ou, com `so_espaco`, só move cada um; `copiar`
## faz isso nas cópias, e tudo é um Ctrl+Z só.
func _aplicar_multi(ids: Array, a: AABB, nova: AABB, copiar: bool, so_espaco: bool) -> void:
	var esc := Vector3(nova.size.x / maxf(a.size.x, 0.001), nova.size.y / maxf(a.size.y, 0.001), nova.size.z / maxf(a.size.z, 0.001))
	cmd.grupo_desfazer(true)
	var alvo: Array = ids
	if copiar:
		var r := executar("objeto_duplicar", {"ids": ids, "delta": [0, 0, 0]})
		if not r.get("ok", false):
			cmd.grupo_desfazer(false)
			return
		alvo = r["ids"]
	if so_espaco:
		for id in alvo:
			var c := cmd.caixa_de([id]).get_center()
			var c2 := nova.position + (c - a.position) * esc
			executar("objeto_mover", {"ids": [id], "delta": CMMapa.arr(c2 - c)})
	else:
		executar("objeto_transformar", {"ids": alvo, "pivo": CMMapa.arr(a.position), "delta": CMMapa.arr(nova.position - a.position), "escala": CMMapa.arr(esc)})
	cmd.grupo_desfazer(false)
	if copiar:
		_selecionar(alvo)


## Prévia do esticar/copiar de um bloco com MALHA editada: o modelo de verdade, esticado de `a` para `nova`, em azul
## translúcido (e não uma caixa). Falso se o bloco não tem malha (aí vale o fantasma da forma).
func _fantasma_malha(b: Dictionary, a: AABB, nova: AABB) -> bool:
	if not b.has("malha") or not vista.nos.has(str(b.get("id", ""))):
		return false
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var esc := Vector3(nova.size.x / maxf(a.size.x, 0.001), nova.size.y / maxf(a.size.y, 0.001), nova.size.z / maxf(a.size.z, 0.001))
	var bs := rot * Basis.from_scale(esc) * rot.inverse()
	var xf := Transform3D(bs, nova.get_center() - bs * a.get_center())
	# A caixa nova (extrudar) ou o próprio bloco (esticar): o modelo nunca "some" na prévia.
	if not vista.fantasma_copia(str(b["id"]), xf):
		return false
	vista.mostrar_rotulo(nova.get_center() + Vector3(0, nova.size.y * 0.5 + 0.4, 0), "%s m" % _medidas(nova.size))
	return true


func _terminar_alca() -> void:
	var id: String = _arrasto["id"]
	var nova = _arrasto.get("nova")
	var extrudar: bool = _arrasto["extrudar"]
	var varios: bool = _arrasto["varios"]
	var a: AABB = _arrasto["aabb"]
	var ids: Array = _arrasto["ids"]
	var so_espaco: bool = bool(_arrasto.get("espaco", false))
	_arrasto = {}
	vista.limpar_fantasma()
	vista.marcar_snap({})
	vista._rotulo.visible = false
	if varios:
		vista.fim_previa_transformar()
		if nova is AABB and not nova.is_equal_approx(a):
			_aplicar_multi(ids, a, nova, extrudar, so_espaco)
		return
	if vista.nos.has(id):
		vista.nos[id].visible = true
	if not nova is AABB:
		return
	var b := cmd.mapa.achar(id)
	if extrudar:
		# Shift+arrastar copia o bloco INTEIRO (malha editada, material, materiais por face, recortes...) esticado
		# na nova caixa, num Ctrl+Z só; antes saía um bloco reto só com forma e material.
		cmd.grupo_desfazer(true)
		var r := executar("objeto_duplicar", {"ids": [id], "delta": [0, 0, 0]})
		if r.get("ok", false):
			var novo: String = r["ids"][0]
			var r2 := executar("bloco_editar", {"id": novo, "min": CMMapa.arr(nova.position), "max": CMMapa.arr(nova.end)})
			if not r2.get("ok", false):
				cmd.grupo_desfazer(false)
				executar("desfazer")
				return
			_selecionar([novo])
		cmd.grupo_desfazer(false)
	elif not nova.is_equal_approx(CMMapa.aabb_bloco(b)):
		executar("bloco_editar", {"id": id, "min": CMMapa.arr(nova.position), "max": CMMapa.arr(nova.end)})


# --- criar blocos e áreas ----------------------------------------------------------

func _arrastando_base() -> void:
	if _arrasto.has("quadro"):
		_arrastando_base_quadro()
		return
	var p = vista.no_plano(_mouse, _arrasto["altura_base"])
	if p == null:
		return
	var s := _passo()
	var q := Vector3(_sn(p.x, s), _arrasto["altura_base"], _sn(p.z, s))
	var p0: Vector3 = _arrasto["p0"]
	if not _eixo_livre("x"):
		q.x = p0.x
	if not _eixo_livre("z"):
		q.z = p0.z
	if q != _arrasto["p1"]:
		_arrasto["p1"] = q
		sons.tocar("encaixar")
	sons.elastico(Vector2(q.x - _arrasto["p0"].x, q.z - _arrasto["p0"].z).length())
	vista.definir_cursor(q, true)
	_atualizar_fantasma_bloco()


## A base sobre o quadro de uma parede: o mouse corre no plano da face (largura ao longo dela e altura).
func _arrastando_base_quadro() -> void:
	var q: Dictionary = _arrasto["quadro"]
	var o: Vector3 = _quadro_ponto(q, q["a0"], q["b0"])
	var r := vista.raio(_mouse)
	var p = Plane(q["n"], (q["n"] as Vector3).dot(o)).intersects_ray(r[0], r[1])
	if p == null:
		return
	var s := _passo()
	var a1 := _sn(((p as Vector3) - q["ref"]).dot(q["u"]), s)
	var b1 := _sn((p as Vector3).y, s)
	if not _eixo_livre(str(q["eixo_u"])):
		a1 = q["a0"]
	if not _eixo_livre("y"):
		b1 = q["b0"]
	if a1 != _arrasto["a1"] or b1 != _arrasto["b1"]:
		_arrasto["a1"] = a1
		_arrasto["b1"] = b1
		sons.tocar("encaixar")
	vista.definir_cursor(_quadro_ponto(q, a1, b1), true, q["n"])
	_atualizar_fantasma_bloco()


func _arrastando_altura() -> void:
	if _arrasto.get("altura_roda", false):
		return
	if _arrasto.has("quadro"):
		var q: Dictionary = _arrasto["quadro"]
		var eixo_n := "z" if q["eixo_u"] == "x" else "x"
		if not _eixo_livre(eixo_n):
			return
		var cb: Vector3 = _caixa_quadro(q, float(_arrasto["a1"]), float(_arrasto["b1"]), 0.0)["aabb"].get_center()
		var pr := vista.na_reta(_mouse, cb, q["n"])
		var sq := _passo_altura()
		var prof := maxf(_sn((pr - cb).dot(q["n"]), sq), sq if sq > 0 else 0.05)
		if not is_equal_approx(prof, _arrasto["altura"]):
			_arrasto["altura"] = prof
			sons.tocar("encaixar")
			_atualizar_fantasma_bloco()
		return
	var a := _aabb_base(0.0)
	var centro := Vector3(a.get_center().x, a.position.y, a.get_center().z)
	var p := vista.na_reta(_mouse, centro, Vector3.UP)
	var s := _passo_altura()
	var h := maxf(_sn(p.y - centro.y, s), s if s > 0 else 0.05)
	if not _eixo_livre("y"):
		h = _arrasto["altura"]
	sons.elastico(h)
	if not is_equal_approx(h, _arrasto["altura"]):
		_arrasto["altura"] = h
		sons.tocar("encaixar")
		_atualizar_fantasma_bloco()


## AABB da base sendo desenhada, com a altura dada.
func _aabb_base(altura: float) -> AABB:
	var p0: Vector3 = _arrasto["p0"]
	var p1: Vector3 = _arrasto["p1"]
	var s := _passo() if _passo() > 0 else 0.5
	var mn := Vector3(minf(p0.x, p1.x), p0.y, minf(p0.z, p1.z))
	var mx := Vector3(maxf(p0.x, p1.x), p0.y + altura, maxf(p0.z, p1.z))
	if mx.x - mn.x < 0.01:
		mx.x = mn.x + s
	if mx.z - mn.z < 0.01:
		mx.z = mn.z + s
	return AABB(mn, mx - mn)


func _atualizar_fantasma_bloco() -> void:
	var tipo := str(_arrasto.get("tipo", ""))
	if tipo == "area_base":
		vista.fantasma_bloco("caixa", _aabb_base(2.0), 0, true, "espaco")
		return
	var fino := CMFormas.ESPESSURA_PLANO if opcao["bloco"] == "plano" else 0.05
	var altura: float = _arrasto.get("altura", fino) if tipo == "bloco_altura" else fino
	if _arrasto.has("quadro"):
		var cq := _bloco_em_construcao(altura)
		vista.fantasma_bloco(opcao["bloco"], cq["aabb"], cq["giro"])
		return
	vista.fantasma_bloco(opcao["bloco"], _aabb_base(altura), _giro_do_bloco())


## Rampa e escada sobem de A para B: o giro vem da direção do arrasto (eixo dominante) somado ao
## que o R girou. As outras formas só usam o R.
func _giro_do_bloco() -> float:
	var g := float(giro_pincel)
	if opcao["bloco"] in ["cunha", "escada"] and _arrasto.has("p0") and _arrasto.has("p1"):
		var d: Vector3 = _arrasto["p1"] - _arrasto["p0"]
		if absf(d.x) > 0.001 or absf(d.z) > 0.001:
			# O modelo sobe para +Z com giro 0; +X = 90°, -Z = 180°, -X = 270°.
			if absf(d.x) > absf(d.z):
				g += 90.0 if d.x > 0 else 270.0
			else:
				g += 0.0 if d.z > 0 else 180.0
	return fposmod(g, 360.0)


func _criar_bloco_pendente() -> void:
	var cq := _bloco_em_construcao(_arrasto["altura"])
	var a: AABB = cq["aabb"]
	var forma: String = opcao["bloco"]
	var giro_ab: float = cq["giro"]
	if not _arrasto.has("quadro"):
		_altura_ultima[forma] = a.size.y
	_arrasto = {}
	vista.limpar_fantasma()
	var r := executar("bloco_criar", {"forma": forma, "min": CMMapa.arr(a.position), "max": CMMapa.arr(a.end), "giro": giro_ab})
	if r.get("ok", false):
		vista.selecao = [r["id"]]
		_selecionar([r["id"]], false)


# --- traços --------------------------------------------------------------------

## Traço aberto com uma ponta solta em `q` (começar ali é continuar aquele muro), ou {}.
## Encostar no meio de um trecho é uma junção em T e mantém o estilo escolhido.
func _traco_em(q: Vector2) -> Dictionary:
	for t in cmd.mapa.lista("tracos"):
		var pts := CMTracos.pontos(t)
		if pts.size() < 2 or t.get("fechado", false):
			continue
		if pts[0].distance_to(q) < 0.01 or pts[-1].distance_to(q) < 0.01:
			return t
	return {}


func _traco_temp(pts: Array, fechado: bool) -> Dictionary:
	return {"id": "_novo", "estilo": _arrasto.get("estilo", opcao["traco"]), "pontos": pts, "y": _arrasto.get("y", 0.0), "fechado": fechado, "aberturas": [], "semente": 0}


## Ponto [x, z] para o traço: na grade, puxado para pontos e trechos que já existem (ímã).
func _ponto_traco(tela: Vector2):
	var y := float(_arrasto.get("y", 0.0))
	var p = vista.no_plano(tela, y) if _arrasto.get("tipo", "") == "traco_desenho" else null
	if p == null:
		var b = _ponto_base(tela)
		if b == null:
			return null
		p = b["ponto"]
	var q := Vector2(p.x, p.z)
	var ima := maxf(0.35, cmd.mapa.grade_passo() * 0.4)
	# Pontos do próprio desenho (fechar) e de outros traços.
	var alvos: Array = []
	for pt in _arrasto.get("pontos", []):
		alvos.append(Vector2(pt[0], pt[1]))
	for t in cmd.mapa.lista("tracos"):
		if t["id"] == _arrasto.get("id", ""):
			continue
		alvos.append_array(CMTracos.pontos(t))
	for a: Vector2 in alvos:
		if a.distance_to(q) < ima:
			return [a.x, a.y]
	var s := _passo()
	var grade := Vector2(_sn(q.x, s), _sn(q.y, s))
	# Encostar num trecho existente faz uma junção T.
	for t in cmd.mapa.lista("tracos"):
		if t["id"] == _arrasto.get("id", ""):
			continue
		var perto := CMTracos.mais_perto(t, q)
		if not perto.is_empty() and perto["dist"] < ima * 0.8:
			var c: Vector2 = perto["pos"]
			return [snappedf(c.x, 0.001), snappedf(c.y, 0.001)]
	return [grade.x, grade.y]


func _clique_traco(e: InputEventMouseButton) -> void:
	if _arrasto.get("tipo", "") != "traco_desenho":
		var b = _ponto_base(e.position)
		if b == null:
			return
		_arrasto = {"tipo": "traco_desenho", "pontos": [], "y": b["altura"]}
	var q = _ponto_traco(e.position)
	if q == null:
		return
	var pts: Array = _arrasto["pontos"]
	if e.double_click and pts.size() >= 2:
		_terminar_traco(false)
		return
	if pts.size() >= 3 and Vector2(q[0], q[1]).distance_to(Vector2(pts[0][0], pts[0][1])) < 0.01:
		_terminar_traco(true)
		return
	if not pts.is_empty() and Vector2(q[0], q[1]).distance_to(Vector2(pts[-1][0], pts[-1][1])) < 0.01:
		return
	if pts.is_empty():
		# Começar na ponta solta de outro traço continua o estilo e a altura dele.
		var dono := _traco_em(Vector2(q[0], q[1]))
		if not dono.is_empty() and str(dono.get("estilo", "")) != opcao["traco"]:
			_arrasto["estilo"] = str(dono["estilo"])
			_arrasto["y"] = float(dono.get("y", 0.0))
			_aviso_curto("Continua: %s" % _opcoes_de("traco").get(dono["estilo"], dono["estilo"]))
	pts.append(q)
	sons.tocar("encaixar", 1.0 + pts.size() * 0.04)
	vista.pulso(Vector3(q[0], _arrasto["y"] + 0.03, q[1]), CMTema.DESTAQUE, 0.6)
	_atualizar_rodape()


func _terminar_traco(fechado: bool) -> void:
	var pts: Array = _arrasto.get("pontos", [])
	var y: float = _arrasto.get("y", 0.0)
	var estilo: String = _arrasto.get("estilo", opcao["traco"])
	_arrasto = {}
	vista.limpar_previa()
	_atualizar_rodape()
	if pts.size() < 2:
		return
	var r := executar("traco_criar", {"estilo": estilo, "pontos": pts, "y": y, "fechado": fechado})
	if r.get("ok", false):
		_selecionar([r["id"]], false)


func _arrastando_ponto() -> void:
	var t: Dictionary = _arrasto["t"]
	_arrasto["y"] = float(t.get("y", 0.0))
	var q = _ponto_traco(_mouse)
	_arrasto.erase("y")
	if q == null:
		return
	var i: int = _arrasto["indice"]
	if t["pontos"][i] != q:
		t["pontos"][i] = q
		_arrasto["movido"] = true
		sons.tocar("encaixar")
	# Snap suave: o ponto desliza até a casa da grade.
	var tid: String = _arrasto["id"]
	var desenhar := func(x: Transform3D):
		var t2 := t.duplicate(true)
		t2["pontos"][i] = [x.origin.x, x.origin.z]
		vista.previa_traco(t2, tid)
	vista.suavizar_para("ponto", Transform3D(Basis.IDENTITY, Vector3(float(q[0]), 0, float(q[1]))), desenhar)


func _terminar_ponto() -> void:
	var id: String = _arrasto["id"]
	var i: int = _arrasto["indice"]
	var q: Array = _arrasto["t"]["pontos"][i]
	var movido: bool = _arrasto.get("movido", false)
	_arrasto = {}
	vista.limpar_previa(id)
	if movido:
		executar("traco_ponto_mover", {"id": id, "indice": i, "pos": q})


# --- ligar ----------------------------------------------------------------------

func _arrastando_ligar() -> void:
	var a := cmd.mapa.achar(_arrasto["de"])
	var origem := vista.tomada_ativador(a)
	var h := vista.escolher(_mouse, ["blocos", "ouvintes", "ativadores", "tracos"])
	if h.get("tipo", "") == "ativadores" and not CMPresets.RECEPTORES.has(str(cmd.mapa.achar(h["id"]).get("preset", ""))):
		h = {}
	# Muro só vale como destino se for um portão (abre e fecha).
	if h.get("tipo", "") == "tracos" and (int(h.get("abertura", -1)) < 0 or not vista.nos[h["id"]].has_node("Portao%d" % int(h["abertura"]))):
		h = {}
	_arrasto.erase("abertura")
	var alvo: Vector3
	var valido := false
	if not h.is_empty() and h["id"] != _arrasto["de"]:
		valido = true
		vista.definir_hover(h["id"])
		if h["tipo"] == "ouvintes":
			alvo = vista.posicao_ouvinte(cmd.mapa.achar(h["id"]))
		elif h["tipo"] == "ativadores":
			alvo = vista.posicao_ativador(cmd.mapa.achar(h["id"]))
		elif h["tipo"] == "tracos":
			var por: Node3D = vista.nos[h["id"]].get_node("Portao%d" % int(h["abertura"]))
			alvo = por.global_position + Vector3(0, por.tamanho.y + 0.35, 0)
			_arrasto["abertura"] = int(h["abertura"])
		else:
			var ab := CMMapa.aabb_bloco(cmd.mapa.achar(h["id"]))
			alvo = Vector3(ab.get_center().x, ab.end.y + 0.35, ab.get_center().z)
		_arrasto["para"] = h["id"]
	else:
		vista.definir_hover("")
		_arrasto.erase("para")
		var p = vista.no_plano(_mouse, origem.y)
		if p == null:
			p = vista.no_plano(_mouse, 0.0)
		alvo = p if p is Vector3 else origem
	vista.fantasma_linha(origem, alvo, valido)


var _arrasto_abertura_ligar := -1


func _terminar_ligar() -> void:
	var de: String = _arrasto["de"]
	var para := str(_arrasto.get("para", ""))
	_arrasto_abertura_ligar = int(_arrasto.get("abertura", -1))
	_arrasto = {}
	vista.limpar_fantasma()
	vista.definir_hover("")
	if para == "":
		return
	var p := {"de": de, "para": para}
	if _arrasto_abertura_ligar >= 0:
		p["abertura"] = _arrasto_abertura_ligar
	if cmd.mapa.tipo_de(para) == "blocos":
		var b := cmd.mapa.achar(para)
		if typeof(b.get("modelo")) == TYPE_DICTIONARY and not _animacoes(b).is_empty():
			p["preset_ouvinte"] = "animacao"
	var r := executar("ligar", p)
	if r.get("ok", false):
		sons.tocar("ligar")
		var o := cmd.mapa.achar(r["ouvinte"])
		vista.pulso(vista.posicao_ativador(o) if cmd.mapa.tipo_de(o["id"]) == "ativadores" else vista.posicao_ouvinte(o), CMTema.DESTAQUE, 0.7)
		_aviso_curto("Ligado: %s → %s" % [de, o.get("alvo", o["id"])])
		_selecionar([de], false)


func _animacoes(b: Dictionary) -> Array:
	var inst := CMGerador.instanciar_modelo(str(b["modelo"].get("cena", "")))
	if inst == null:
		return []
	var r := inst.find_children("*", "AnimationPlayer", true, false)
	inst.free()
	return r


# --- modelos: soltar e seletor ----------------------------------------------------

func _caminho_dos_dados(dados) -> String:
	if typeof(dados) != TYPE_DICTIONARY:
		return ""
	if dados.has("cm_modelo"):
		return str(dados["cm_modelo"])
	if dados.get("type", "") == "files":
		for f in dados.get("files", []):
			if str(f).get_extension().to_lower() in ["tscn", "scn", "glb", "gltf"]:
				return str(f)
	return ""


## Material arrastado do painel de arquivos da Godot (.tres de material, .gdshader): o caminho, ou "".
func _material_dos_dados(dados) -> String:
	if typeof(dados) != TYPE_DICTIONARY or dados.get("type", "") != "files":
		return ""
	for f in dados.get("files", []):
		if CMMateriais.eh_material(str(f)):
			return str(f)
	return ""


func _pode_soltar(pos: Vector2, dados) -> bool:
	var mat := _material_dos_dados(dados)
	if mat != "" and not simulando:
		# Material solto em cima de um bloco: troca o material dele (ou das faces escolhidas, se for o
		# bloco em edição de malha).
		_mouse = pos
		var hm := vista.escolher(pos, ["blocos"])
		if hm.is_empty() or CMFormas.negativo(cmd.mapa.achar(hm["id"])):
			if _arrasto.has("soltar_cena"):
				_fim_arrasto_externo()
			return false
		if str(_arrasto.get("soltar_alvo", "")) != hm["id"] or _arrasto.get("soltar_cena") != mat:
			_arrasto = {"soltar_alvo": hm["id"], "soltar_cena": mat, "soltar_material": true}
			vista.definir_hover(hm["id"])
			sons.tocar("encaixar")
		return true
	var c := _caminho_dos_dados(dados)
	if c == "" or simulando:
		return false
	_mouse = pos
	# Primitivos e presets vão para onde o mouse aponta (chão ou topo de um bloco); modelos trocam o bloco.
	var so_colocar := c.begins_with("primitivo:") or c.begins_with("preset:") or CMProcedural.eh(c)
	var h := {} if so_colocar else vista.escolher(pos, ["blocos"])
	if not h.is_empty():
		var b := cmd.mapa.achar(h["id"])
		if not _arrasto.has("soltar_alvo") or _arrasto["soltar_alvo"] != h["id"] or _arrasto.get("soltar_cena") != c:
			_arrasto = {"soltar_alvo": h["id"], "soltar_cena": c}
			vista.definir_hover(h["id"])
			var enc: String = b.get("modelo", {}).get("encaixe", "esticar") if typeof(b.get("modelo")) == TYPE_DICTIONARY else "esticar"
			vista.fim_cortes()
			vista.fantasma_modelo(c, CMMapa.aabb_bloco(b), CMFormas.giro_no(b), enc)
			if vista.nos.has(h["id"]):
				vista.nos[h["id"]].visible = false
			sons.tocar("encaixar")
		return true
	if _arrasto.has("soltar_alvo") and _arrasto["soltar_alvo"] != "" and vista.nos.has(_arrasto["soltar_alvo"]):
		vista.nos[_arrasto["soltar_alvo"]].visible = true
	var p = _ponto_base(pos)
	if p == null:
		return false
	var inst := CMGerador.instanciar_modelo(c)
	if inst == null:
		return false
	var a := CMGerador.aabb_de(inst, inst.transform)
	inst.free()
	var base: Vector3 = p["ponto"]
	var caixa := AABB(base - Vector3(a.size.x * 0.5, 0, a.size.z * 0.5), a.size)
	_arrasto = {"soltar_alvo": "", "soltar_cena": c, "soltar_pos": base}
	vista.definir_hover("")
	vista.definir_cursor(base, true)
	vista.fantasma_modelo(c, caixa, 0.0, "original")
	vista.cortes.atualizar_colocacao(c, base)   # o furo aparece já no lugar onde a peça vai ficar
	return true


func _soltar(pos: Vector2, dados) -> void:
	var mat := _material_dos_dados(dados)
	if mat != "":
		var alvo_m := str(_arrasto.get("soltar_alvo", ""))
		_fim_arrasto_externo()
		if alvo_m != "":
			var faces: Array = []
			if modo_edicao and edicao_malha.ativo() and edicao_malha.bloco() == alvo_m:
				faces = edicao_malha.sel_f.duplicate()
			_aplicar_material([alvo_m], mat, faces)
			_selecionar([alvo_m], false)
		return
	var c := _caminho_dos_dados(dados)
	var alvo := str(_arrasto.get("soltar_alvo", ""))
	var base = _arrasto.get("soltar_pos")
	_fim_arrasto_externo()
	if c == "":
		return
	if alvo != "":
		var r := executar("substituir_por_modelo", {"ids": [alvo], "cena": c})
		if r.get("ok", false):
			_selecionar([alvo], false)
	elif base is Vector3:
		_colocar_caminho(c, base)
	else:
		return
	_fechar_biblioteca()   # soltar um item da Biblioteca também é escolher


## A Biblioteca compacta (ferramenta 3) está aberta. No pincel ela fica junto da ferramenta e não fecha sozinha.
func _biblioteca_aberta() -> bool:
	return ferramenta == "modelo" and _painel_modelos != null and _painel_modelos.visible


func _fechar_biblioteca() -> void:
	if ferramenta == "modelo":
		_selecionar_ferramenta("selecionar", true)


## Clique numa miniatura da Biblioteca: põe a peça no ponto do "Colocar modelo aqui…" ou no meio da vista,
## escolhe a peça e fecha a Biblioteca (arrastar até a vista continua valendo para pôr noutro lugar).
func _colocar_da_biblioteca(c: String) -> void:
	var base = _ponto_biblioteca
	_ponto_biblioteca = null
	if base == null:
		var p = _ponto_base(_superficie.position + _superficie.size * 0.5)
		base = p["ponto"] if p != null else Vector3.ZERO
	_fechar_biblioteca()
	_colocar_caminho(c, base)


## Põe primitivo, preset ou modelo em `base` e escolhe o que nasceu.
func _colocar_caminho(c: String, base: Vector3) -> void:
	if c.begins_with("primitivo:"):
		var r := executar("primitivo_colocar", {"forma": c.trim_prefix("primitivo:"), "pos": CMMapa.arr(base)})
		if r.get("ok", false):
			_selecionar([r["id"]], false)
	elif c.begins_with("preset:"):
		var r := executar("fragmento_inserir", {"fragmento": c.trim_prefix("preset:"), "pos": CMMapa.arr(base)})
		if r.get("ok", false):
			_selecionar(r["raizes"].filter(func(x): return cmd.mapa.tipo_de(x) != "ligacoes"), false)
	else:
		var r := executar("modelo_colocar", {"cena": c, "pos": CMMapa.arr(base)})
		if r.get("ok", false):
			_selecionar([r["id"]], false)


func _fim_arrasto_externo() -> void:
	if _arrasto.has("soltar_cena"):
		var alvo := str(_arrasto.get("soltar_alvo", ""))
		if alvo != "" and vista.nos.has(alvo):
			vista.nos[alvo].visible = true
		_arrasto = {}
		vista.limpar_fantasma()
		vista.definir_hover("")
		vista.definir_cursor(null, false)


func _abrir_seletor(ids: Array) -> void:
	_seletor_ids = ids
	# Todas as categorias da biblioteca (primitivos, presets, modelos, bibliotecas).
	_seletor_lista.definir_itens(_kit().biblioteca())
	_seletor_lista._titulo.text = "Substituir %s" % ("bloco" if ids.size() == 1 else "%d blocos" % ids.size())
	_seletor.popup_centered(Vector2i(440, 480))
	_seletor_lista.focar_busca()


## Ações do painel do terreno: criar um terreno no centro da vista ou esculpir o bloco selecionado.
func _acao_terreno(nome: String, dados: Dictionary) -> void:
	match nome:
		"criar":
			var forma := str(dados["forma"])
			var c := vista.camera.pivo
			var p := {"forma": forma, "pos": [snappedf(c.x, 1.0), 0.0, snappedf(c.z, 1.0)]}
			match forma:
				"plano", "disco":
					p["tamanho"] = [20, 0, 20]
					p["resolucao"] = 40
				"caixa":
					p["tamanho"] = [6, 6, 6]
					p["resolucao"] = 12
					p["pos"][1] = 3.0
				"esfera":
					p["tamanho"] = [10, 10, 10]
					p["resolucao"] = 4
					p["pos"][1] = 5.0
					p["invertida"] = bool(dados.get("caverna", false))
			p["camada"] = terreno.camada_ativa()
			p["etiqueta"] = "Caverna" if bool(dados.get("caverna", false)) else "Terreno"
			executar("escultura_criar", p)
			_aviso_curto("Arraste sobre ele para esculpir")
		"esculpir_selecao":
			var ids: Array = _sel_terreno.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos")
			if ids.is_empty():
				_aviso_curto("Selecione um bloco, depois escolha o terreno (7) e use Esculpir", true)
				return
			var r := executar("escultura_converter", {"ids": ids, "detalhe": 0.5})
			if r.get("ok", false):
				_aviso_curto("Pronto: arraste sobre o bloco para esculpir")


func _modelo_escolhido_no_seletor(c: String) -> void:
	_seletor.hide()
	if _seletor_ids.is_empty():
		return
	if c.begins_with("preset:"):
		# Preset: entra no lugar dos blocos (centro da base) e os blocos saem. Dois passos no desfazer.
		var caixa := cmd.caixa_de(_seletor_ids)
		var base := Vector3(caixa.get_center().x, caixa.position.y, caixa.get_center().z)
		var r := executar("fragmento_inserir", {"fragmento": c.trim_prefix("preset:"), "pos": CMMapa.arr(base)})
		if r.get("ok", false):
			executar("objeto_apagar", {"ids": _seletor_ids})
			_selecionar(r["raizes"].filter(func(x): return cmd.mapa.tipo_de(x) != "ligacoes"))
		return
	executar("substituir_por_modelo", {"ids": _seletor_ids, "cena": c})


## Comandos que valem agora (objeto ou edição de malha): [{nome, atalho, cb}].
func _lista_comandos() -> Array:
	var r: Array = []
	var add := func(texto: String, cb: Callable):
		var p := texto.split("\t")
		r.append({"nome": p[0], "atalho": p[1] if p.size() > 1 else "", "cb": cb})
	if modo_edicao and edicao_malha.ativo():
		for a in _acoes_malha():
			if a != null:
				add.call(a[0], a[1])
		add.call("Escolher vértices\t1", func(): _definir_modo_sel("vertice"))
		add.call("Escolher arestas\t2", func(): _definir_modo_sel("aresta"))
		add.call("Escolher faces\t3", func(): _definir_modo_sel("face"))
		add.call("Selecionar tudo\tA", func(): _selecionar_tudo_edicao(true))
		add.call("Mover\tG", func(): _iniciar_transformar("mover"))
		add.call("Girar\tR", func(): _iniciar_transformar("girar"))
		add.call("Escalar\tS", func(): _iniciar_transformar("escalar"))
		add.call("Sair da edição de malha\tTab", func(): _definir_edicao(false))
	else:
		add.call("Selecionar\t%s" % OS.get_keycode_string(_tecla_transformacao("selecionar")), func(): _selecionar_ferramenta("selecionar", true))
		add.call("Mover\t%s" % OS.get_keycode_string(_tecla_transformacao("mover")), func(): _selecionar_ferramenta("mover", true))
		add.call("Girar\t%s" % OS.get_keycode_string(_tecla_transformacao("girar")), func(): _selecionar_ferramenta("girar", true))
		add.call("Escalar\t%s" % OS.get_keycode_string(_tecla_transformacao("escalar")), func(): _selecionar_ferramenta("escalar", true))
		add.call("Transformar", func(): _selecionar_ferramenta("transformar", true))
		add.call("Editar malha (vértices, arestas, faces)\tTab", func(): _definir_edicao(true))
		add.call("Duplicar\tCtrl+D", func(): _duplicar())
		add.call("Juntar objetos numa malha\tCtrl+J", func(): _juntar_objetos())
		add.call("Apagar\tX", func():
			if not vista.selecao.is_empty():
				executar("objeto_apagar", {"ids": vista.selecao}))
		add.call("Agrupar\tCtrl+G", func(): _agrupar())
		add.call("Desagrupar\tCtrl+Alt+G", func(): _desagrupar())
		add.call("Esconder\tH", func(): _esconder(vista.selecao))
		add.call("Mostrar tudo\tU", func(): executar("esconder", {"esconder": false}))
		add.call("Enquadrar a seleção\tF", func(): _enquadrar_selecao())
		add.call("Repetir a última ação\tShift+G", func(): executar("repetir"))
		add.call("Bloco\tB", func(): _selecionar_ferramenta("bloco"))
		add.call("Muro / traço", func(): _selecionar_ferramenta("traco", true))
		add.call("Pincel", func(): _selecionar_ferramenta("pincel", true))
		add.call("Terreno", func(): _selecionar_ferramenta("terreno", true))
	add.call("Desfazer\tCtrl+Z", func(): executar("desfazer"))
	add.call("Refazer\tCtrl+Shift+Z", func(): executar("refazer"))
	add.call("Salvar\tCtrl+S", func(): _salvar())
	add.call("Salvar como…\tCtrl+Shift+S", func(): _abrir_dialogo("salvar"))
	add.call("Vista em perspectiva\tNum 5", func(): vista.camera.definir_vista("perspectiva"))
	add.call("Vista de topo\tNum 7", func(): vista.camera.definir_vista("topo"))
	add.call("Vista de frente\tNum 1", func(): vista.camera.definir_vista("frente"))
	add.call("Vista de lado\tNum 3", func(): vista.camera.definir_vista("lado"))
	add.call("Grade menor\t[", func(): _mudar_grade(-1))
	add.call("Grade maior\t]", func(): _mudar_grade(1))
	add.call("Simular o jogo\tP", func(): _definir_simulacao(not simulando))
	if CMPastas.app:
		add.call("Tela cheia: " + ("sair" if tela_cheia() else "entrar") + "\tF11", func(): alternar_tela_cheia())
	add.call("Mostrar todas as ligações\tL", func(): _definir_logica(not vista.mostrar_todas_ligacoes))
	add.call("Atalhos: " + ("voltar ao modo Modelo (G/R/S, W)" if atalhos_godot else "usar os da Godot (Q/W/E/R)"), func(): _definir_atalhos(not atalhos_godot))
	add.call("Z para cima (estilo Blender): " + ("desligar" if CMEixos.z_acima else "ligar"), func(): definir_z_acima(not CMEixos.z_acima))
	add.call("Orientação da construção: " + ORIENTACOES[orient_colocar] + " (C roda, N troca)", func(): _definir_orientacao(ORIENTACOES.keys()[(ORIENTACOES.keys().find(orient_colocar) + 1) % ORIENTACOES.size()]))
	add.call("Modo Subtrair: " + ("desligar" if cmd.subtrair else "ligar (o que criar ou mover recorta o bloco em que entrar)"), func(): _definir_subtrair(not cmd.subtrair))
	add.call("Encaixe automático: " + ("desligar (portas e janelas não furam)" if bool(cmd.mapa.dados.get("encaixe", true)) else "ligar (portas e janelas furam a parede)"), func():
		var r_e := executar("encaixe_automatico", {})
		if r_e.get("ok", false):
			_aviso_curto("Encaixe automático %s" % ("ligado" if r_e["ligado"] else "desligado")))
	return r


func _abrir_busca_comandos() -> void:
	if simulando or not _arrasto.is_empty() or transformar.ativo or edicao_malha.interativo():
		return
	sons.tocar("busca")
	_busca_cmd.abrir(_lista_comandos())
	_busca_popup.popup_centered(Vector2i(480, 40))
	_busca_cmd.focar()


## Abre o seletor de material para `ids` (ou só para as `faces` do bloco, na edição de malha).
func _abrir_seletor_material(ids: Array, faces: Array = []) -> void:
	if ids.is_empty():
		return
	_mat_ids = ids
	_mat_faces = faces
	var b := cmd.mapa.achar(ids[0])
	var atual := CMMateriais.spec_do_bloco(b)
	if not faces.is_empty() and typeof(b.get("mat_faces")) == TYPE_DICTIONARY:
		atual = str(b["mat_faces"].get(str(faces[0]), atual))
	_painel_mat.abrir(_kit(), atual, "Material das faces" if not faces.is_empty() else ("Material" if ids.size() == 1 else "Material de %d blocos" % ids.size()), cmd.mapa.caminho, cmd.mapa)
	_seletor_mat.popup_centered(Vector2i(CMTema.px(CMPainelMateriais.TAMANHO)))
	_painel_mat.focar_busca()


## O último material escolhido no seletor: Shift+T o aplica nas faces escolhidas (como no Hammer).
var material_ativo := ""


func _material_escolhido(spec: String) -> void:
	material_ativo = spec
	_seletor_mat.hide()
	_aplicar_material(_mat_ids, spec, _mat_faces)


func _aplicar_material(ids: Array, spec: String, faces: Array = []) -> void:
	var p := {"ids": ids}
	if CMPastas.eh_arquivo(spec):
		p["material_res"] = spec
	else:
		p["material"] = spec
	if not faces.is_empty():
		p["faces"] = faces
	var r := executar("material_aplicar", p)
	if r.get("ok", false):
		sons.tocar("material")
	else:
		_aviso_curto(str(r.get("erro", "Não deu para aplicar o material")))


func _acao_painel(nome: String, dados: Dictionary) -> void:
	match nome:
		"material":
			_abrir_seletor_material(dados["ids"], edicao_malha.sel_f.duplicate() if dados.get("faces", false) and modo_edicao and edicao_malha.ativo() else [])
		"material_limpar_faces":
			executar("material_aplicar", {"ids": dados["ids"], "faces": "limpar"})
		"trocar_modelo":
			_abrir_seletor(dados["ids"])
		"selecionar":
			_selecionar(dados["ids"])
		"ferramenta":
			_selecionar_ferramenta(str(dados["id"]))
		"malha_converter":
			var r := executar("malha_converter", {"ids": dados["ids"]})
			if r.get("ok", false) and not (r["ids"] as Array).is_empty():
				_definir_edicao(true)
				_definir_modo_sel("vertice")
		"malha_descartar":
			edicao_malha.limpar()
			executar("malha_descartar", {"ids": dados["ids"]})
			_desenhar_edicao()
		"malha_op":
			match str(dados.get("op", "")):
				"cortar":
					edicao_malha.cortar()
				"inset":
					edicao_malha.inset()
				"chanfro":
					edicao_malha.chanfro()
		"malha_param":
			edicao_malha.param[dados["chave"]] = dados["valor"]
			if dados["chave"] == "auto_juntar":
				_salvar_config()
		"testar":
			_definir_simulacao(true)
			vista.simular_clique(dados["id"])


# --- menu de contexto ----------------------------------------------------------------

func _menu_contexto(pos: Vector2, escolher: bool = true) -> void:
	if simulando:
		return
	_menu_ctx.clear()
	_menu_acoes.clear()
	for sm in _menu_ctx.get_children():
		if sm is PopupMenu:
			sm.queue_free()
	if modo_edicao and edicao_malha.ativo():
		_menu_malha(pos)
		return
	var h := vista.escolher(pos) if escolher else {}
	if str(h.get("parte", "")) != "" and int(h.get("abertura", -1)) < 0:
		# Clique direito numa parte do muro: seleciona a parte e oferece trocar o preset.
		_selecionar_parte(h["id"], str(h["parte"]))
	elif not h.is_empty() and not vista.selecao.has(h["id"]):
		_selecionar([h["id"]])
	var ids: Array = vista.selecao.duplicate()
	var pt := vista.ponto_em(pos)
	if ids.size() == 1 and cmd.mapa.tipo_de(ids[0]) == "tracos":
		var t := cmd.mapa.achar(ids[0])
		var tid: String = ids[0]
		if parte_sel.has("parte") and parte_sel["traco"] == tid:
			_itens_parte(t, str(parte_sel["parte"]))
		if pt.has("indice"):
			var indice: int = pt["indice"]
			_item_ctx("Apagar este ponto", func(): executar("traco_ponto_apagar", {"id": tid, "indice": indice}), "lixeira")
			_menu_ctx.add_separator()
		var onde = h.get("pos") if h.get("id", "") == tid else null
		if onde is Vector3:
			var onde_v: Vector3 = onde
			_item_ctx("Inserir ponto aqui", func(): _inserir_ponto_aqui(tid, onde_v), "mais")
			var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
			var tipos: Dictionary = est.get("aberturas", {})
			for k in tipos:
				var tipo: String = k
				var xz := [onde.x, onde.z]
				_item_ctx("Abrir aqui: %s" % tipos[k].get("nome", k), func(): executar("abertura_criar", {"traco": tid, "tipo": tipo, "pos": xz}), "vao")
			_menu_ctx.add_separator()
		if CMTracos.pontos(t).size() >= 3:
			_item_ctx("Abrir o contorno" if t.get("fechado", false) else "Fechar o contorno", func(): executar("traco_editar", {"id": tid, "fechado": not t.get("fechado", false)}), "traco")
	if ids.is_empty():
		_item_ctx("Colocar modelo aqui…", func():
			var pb = _ponto_base(pos)
			ferramenta = "modelo"
			_selecionar_ferramenta("modelo", true)
			_ponto_biblioteca = pb["ponto"] if pb != null else null, "modelo")
		_item_ctx("Mostrar tudo\tU", func(): executar("esconder", {"esconder": false}), "olho")
	else:
		var blocos := ids.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos" and not CMFormas.negativo(cmd.mapa.achar(x)))
		if ids.size() == 1 and cmd.mapa.tipo_de(ids[0]) == "tracos":
			blocos = []
		var macicos := ids.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos" and str(cmd.mapa.achar(x).get("forma", "")) != "vao" \
			and (cmd.mapa.achar(x).get("modelo", {}) as Dictionary).is_empty())
		if ids.size() == 1 and macicos.size() == 1:
			var cortando := CMFormas.negativo(cmd.mapa.achar(macicos[0]))
			_item_ctx("Voltar a ser sólido" if cortando else "Usar como subtração", func():
				executar("bloco_editar", {"id": macicos[0], "negativo": not cortando, "corta_tudo": not cortando}), "vao")
		if not blocos.is_empty():
			_item_ctx("Substituir por modelo…", func(): _abrir_seletor(blocos), "modelo")
			var com_modelo := blocos.filter(func(x): return typeof(cmd.mapa.achar(x).get("modelo")) == TYPE_DICTIONARY)
			if not com_modelo.is_empty():
				_item_ctx("Voltar para gray box", func(): executar("voltar_para_graybox", {"ids": com_modelo}), "bloco")
			if blocos.size() == 1:
				var iguais := cmd.blocos_iguais(blocos[0])
				if iguais.size() > 1:
					_item_ctx("Substituir os %d iguais…" % iguais.size(), func(): _abrir_seletor(iguais), "duplicar")
				_menu_ctx.add_separator()
				_submenus_componentes(blocos[0])
				if CMRecorte.recorta(cmd.mapa.achar(blocos[0])):
					_submenu_furo(blocos[0])   # depois: os componentes limpam os submenus antigos ao começar
		if ids.size() == 1 and cmd.mapa.tipo_de(ids[0]) == "ativadores":
			_item_ctx("Testar", func():
				_definir_simulacao(true)
				vista.simular_clique(ids[0]), "simular")
		_menu_ctx.add_separator()
		_item_ctx("Duplicar\tCtrl+D", func(): _duplicar(), "duplicar")
		if blocos_juntaveis(ids).size() >= 2:
			_item_ctx("Juntar objetos numa malha\tCtrl+J", func(): _juntar_objetos(), "bloco")
		if ids.any(func(x): return cmd.mapa.tipo_de(x) in CMComandos.ANINHAVEIS):
			_item_ctx("Agrupar\tCtrl+G", func(): _agrupar(), "explorador")
		if ids.any(func(x): return cmd.mapa.tipo_de(x) == "grupos"):
			_item_ctx("Desagrupar\tCtrl+Alt+G", func(): _desagrupar(), "explorador")
		if ids.any(func(x): return str(cmd.mapa.achar(x).get("pai", "")) != ""):
			_item_ctx("Tirar do grupo", func(): executar("aninhar", {"ids": vista.selecao, "pai": ""}), "explorador")
		_item_ctx("Girar 90°", func(): sons.tocar("girar"); executar("objeto_girar", {"ids": ids, "graus": 90}), "girar")
		_item_ctx("Salvar como preset…", func(): _salvar_preset(ids), "preset")
		_item_ctx("Esconder\tH", func(): _esconder(ids), "olho_fechado")
		_item_ctx("Enquadrar\tF", func(): _enquadrar_selecao(), "enquadrar")
		_menu_ctx.add_separator()
		_item_ctx("Apagar\tX", func(): executar("objeto_apagar", {"ids": ids}), "lixeira")
	_menu_ctx.abrir(pos)


## Pega a ferramenta `id` já com a sub-opção (forma, preset) escolhida.
func _usar_ferramenta_com(id: String, op: String) -> void:
	_lembrar_construcao(id + ":" + op)
	opcao[id] = op
	_selecionar([])
	_selecionar_ferramenta(id, true)


var _ponto_add := Vector3.ZERO


## "Adicionar ativador ▸" e "Adicionar ouvinte ▸" no menu do botão direito de um objeto.
## Itens do menu de uma parte do traço: trocar o preset, sortear, voltar ao estilo.
func _itens_parte(t: Dictionary, chave: String) -> void:
	var tid: String = t["id"]
	var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
	var presets := CMTracos.presets_parte(est, "no" if chave.begins_with("p") else "trecho")
	var atual := str(t.get("partes", {}).get(chave, {}).get("preset", ""))
	var mp := PopupMenu.new()
	for k in presets:
		var pr: String = k
		mp.add_radio_check_item(str(presets[k].get("nome", k)), _menu_acoes.size())
		mp.set_item_checked(mp.item_count - 1, pr == atual)
		_menu_acoes.append(func():
			executar("traco_parte_editar", {"traco": tid, "parte": chave, "preset": pr})
			_selecionar_parte(tid, chave))
	mp.id_pressed.connect(func(i): _menu_ctx.hide(); _menu_acoes[i].call())
	_menu_ctx.add_submenu_node_item("Trocar preset", mp)
	_menu_ctx.set_item_icon(_menu_ctx.item_count - 1, _ic("preset"))
	_item_ctx("Sortear", func():
		executar("traco_parte_editar", {"traco": tid, "parte": chave, "sortear": true, "aleatorio": true})
		_selecionar_parte(tid, chave), "duplicar")
	if t.get("partes", {}).has(chave):
		_item_ctx("Voltar ao estilo\tX", func():
			executar("traco_parte_editar", {"traco": tid, "parte": chave, "limpar": true})
			_selecionar_parte(tid, chave), "girar")
	_menu_ctx.add_separator()


## "Profundidade do furo ▸" no menu de uma porta ou janela: até as costas da peça, atravessando ou numa medida.
func _submenu_furo(id: String) -> void:
	var atual = CMRecorte.modo_furo(cmd.mapa.achar(id))
	var mf := PopupMenu.new()
	var opcoes: Array = [["peca", "Peça (até as costas dela)"], ["atravessar", "Atravessar"], [0.25, "0,25 m"], [0.5, "0,5 m"], [1.0, "1 m"]]
	for o in opcoes:
		var v = o[0]
		mf.add_radio_check_item(o[1], _menu_acoes.size())
		mf.set_item_checked(mf.item_count - 1, typeof(v) == typeof(atual) and v == atual)
		_menu_acoes.append(func(): executar("bloco_editar", {"id": id, "furo": v}))
	mf.id_pressed.connect(func(i): _menu_ctx.hide(); _menu_acoes[i].call())
	_menu_ctx.add_submenu_node_item("Profundidade do furo", mf)
	_menu_ctx.set_item_icon(_menu_ctx.item_count - 1, _ic("vao"))


func _submenus_componentes(dono: String) -> void:
	for sm in _menu_ctx.get_children():
		if sm is PopupMenu:
			sm.queue_free()
	var ma := PopupMenu.new()
	for g in CMPresets.COMPONENTES_ATIVADOR:
		var gat: Array = g
		ma.add_icon_item(_ic(icone_gatilhos(gat)), CMPresets.nome_gatilhos(gat), _menu_acoes.size())
		_menu_acoes.append(func():
			var r := executar("componente_adicionar", {"id": dono, "tipo": "ativador", "gatilhos": gat})
			if r.get("ok", false):
				_selecionar([r["id"]]))
	ma.id_pressed.connect(func(i): _menu_ctx.hide(); _menu_acoes[i].call())
	_menu_ctx.add_submenu_node_item("Adicionar ativador", ma)
	_menu_ctx.set_item_icon(_menu_ctx.item_count - 1, _ic("ativador"))
	var mo := PopupMenu.new()
	for k in CMPresets.OUVINTES:
		if CMPresets.OUVINTES[k]["precisa_alvo"] and not CMPresets.OUVINTES[k].get("so_portao", false):
			var preset: String = k
			mo.add_icon_item(_ic(icone_ouvinte(preset)), CMPresets.OUVINTES[k]["nome"], _menu_acoes.size())
			_menu_acoes.append(func():
				var r := executar("componente_adicionar", {"id": dono, "tipo": "ouvinte", "preset": preset})
				if r.get("ok", false):
					_selecionar([r["id"]]))
	mo.id_pressed.connect(func(i): _menu_ctx.hide(); _menu_acoes[i].call())
	_menu_ctx.add_submenu_node_item("Adicionar ouvinte", mo)
	_menu_ctx.set_item_icon(_menu_ctx.item_count - 1, _ic("ouvinte"))


## Ícone de item de menu: o mesmo desenho dos botões, já na escala da interface.
static func _ic(nome: String) -> Texture2D:
	return CMIcone.textura(nome, 16)


## "Sons" no menu Arquivo: o texto e o ícone dizem se está ligado (no lugar de uma caixinha sozinha, que
## abria uma coluna vazia à esquerda de todos os outros itens).
func _atualizar_item_sons() -> void:
	var i := _menu_arquivo.get_item_index(6)
	_menu_arquivo.set_item_text(i, "Sons ligados" if sons.ligado else "Sons desligados")
	_menu_arquivo.set_item_icon(i, _ic("som" if sons.ligado else "mudo"))


static func _icones_menu(m: PopupMenu, icones: Dictionary) -> void:
	for id in icones:
		m.set_item_icon(m.get_item_index(id), _ic(icones[id]))


static func icone_gatilhos(g: Array) -> String:
	return {"interagir": "interagir", "encostar": "encostar", "area": "area"}.get(g[0] if not g.is_empty() else "", "ativador")


static func icone_ouvinte(preset: String) -> String:
	return {"porta_deslizante": "porta", "mostrar_esconder": "olho", "animacao": "animacao", "luz": "luz", "flag": "verificar"}.get(preset, "ouvinte")


## X: menu de apagar e dissolver (como no Blender) no lugar do mouse.
func _menu_apagar() -> void:
	_menu_ctx.clear()
	_menu_acoes.clear()
	for sm in _menu_ctx.get_children():
		if sm is PopupMenu:
			sm.queue_free()
	var em := edicao_malha
	# "&" marca a letra: com o menu aberto, V/A/F apagam e D/R/C dissolvem.
	_item_ctx("&Vértices", func(): em.apagar("vertice"))
	_item_ctx("&Arestas", func(): em.apagar("aresta"))
	_item_ctx("&Faces", func(): em.apagar("face"))
	_menu_ctx.add_separator()
	_item_ctx("&Dissolver vértices", func(): em.dissolver("vertice"))
	_item_ctx("Dissolver a&restas", func(): em.dissolver("aresta"))
	_item_ctx("Dissolver fa&ces", func(): em.dissolver("face"))
	_menu_ctx.abrir(_mouse)


## M: menu de fusão (como no Blender) no lugar do mouse.
func _menu_fundir() -> void:
	_menu_ctx.clear()
	_menu_acoes.clear()
	for sm in _menu_ctx.get_children():
		if sm is PopupMenu:
			sm.queue_free()
	_item_ctx("No &centro", func(): edicao_malha.fundir("centro"))
	_item_ctx("C&olapsar", func(): edicao_malha.fundir("colapsar"))
	_item_ctx("No &primeiro", func(): edicao_malha.fundir("primeiro"))
	_item_ctx("No &último", func(): edicao_malha.fundir("ultimo"))
	_item_ctx("Por &distância", func(): edicao_malha.fundir("distancia"))
	_menu_ctx.abrir(_mouse)


## Menu de clique direito da edição de malha: as mesmas operações dos atalhos.
## As ferramentas da edição de malha: [[texto com atalho ("Extrudar\tE"), Callable]]; null separa grupos.
## Servem ao menu de clique direito e à busca de comandos.
func _acoes_malha() -> Array:
	var em := edicao_malha
	return [
		["Extrudar\tE", func(): em.extrudar()],
		["Inset\tI", func(): em.iniciar_inset()],
		["Chanfro\tCtrl+B", func(): em.chanfro()],
		["Chanfro de vértice\tCtrl+Shift+B", func(): em.chanfro_vertices()],
		["Corte em anel\tCtrl+R", func(): em.cortar()],
		["Arco de arestas\tShift+O", func(): em.iniciar_arco()],
		["Editar pivô\tP", func(): em.iniciar_pivo()],
		["Espelho (modificador)…\tCtrl+M", func(): em.iniciar_espelho()],
		["Inverter normais\tShift+N", func(): em.inverter_normais()],
		["Recalcular normais\tCtrl+Shift+N", func(): em.inverter_normais(true)],
		["Faca\tK", func(): em.iniciar_faca("dividir")],
		["Clipping\tShift+X", func(): em.iniciar_faca("positivo")],
		null,
		["Ponte (Bridge)\tB", func(): em.ponte()],
		["Sombreado suave", func(): em.sombrear(true)],
		["Sombreado plano", func(): em.sombrear(false)],
		["Combinar faces\tCtrl+X", func(): em.combinar()],
		["Dissolver\tCtrl+Delete", func(): em.dissolver()],
		["Fundir vértices…\tM", func(): call_deferred("_menu_fundir")],
		["Juntar vértices colados\tCtrl+J", func(): em.juntar_proximos()],
		["Conectar vértices em ordem\tJ", func(): em.conectar_caminho()],
		["Preencher\tF", func(): em.preencher()],
		["Apagar…\tX", func(): call_deferred("_menu_apagar")],
	]


func _menu_malha(pos: Vector2) -> void:
	for a in _acoes_malha():
		if a == null:
			_menu_ctx.add_separator()
		else:
			_item_ctx(a[0], a[1])
	_menu_ctx.abrir(pos)


func _item_ctx(texto: String, cb: Callable, icone: String = "", atalho: int = 0) -> void:
	# "Duplicar\tCtrl+D": o que vem depois do tab vira o atalho mostrado à direita.
	if "\t" in texto:
		var partes := texto.split("\t")
		texto = partes[0]
		for t in partes[1].split("+"):
			match t:
				"Ctrl": atalho |= KEY_MASK_CTRL
				"Shift": atalho |= KEY_MASK_SHIFT
				"Alt": atalho |= KEY_MASK_ALT
				"Del": atalho |= KEY_DELETE
				_: atalho |= OS.find_keycode_from_string(t)
	_menu_ctx.add_item(texto, _menu_acoes.size())
	if icone != "":
		_menu_ctx.set_item_icon(_menu_ctx.item_count - 1, _ic(icone))
	if atalho != 0:
		# Como atalho (e não "accel"), para a Godot reservar o espaço e o texto não grudar no nome.
		var e := InputEventKey.new()
		e.keycode = atalho & KEY_CODE_MASK
		e.ctrl_pressed = atalho & KEY_MASK_CTRL != 0
		e.shift_pressed = atalho & KEY_MASK_SHIFT != 0
		e.alt_pressed = atalho & KEY_MASK_ALT != 0
		var sc := Shortcut.new()
		sc.events = [e]
		_menu_ctx.set_item_shortcut(_menu_ctx.item_count - 1, sc, false)
	_menu_acoes.append(cb)


## Guarda a seleção como preset do usuário (pasta presets/ ao lado do kit.json).
func _salvar_preset(ids: Array) -> void:
	var d := AcceptDialog.new()
	d.ok_button_text = "Salvar"
	var campo := LineEdit.new()
	campo.placeholder_text = "Nome do preset"
	campo.custom_minimum_size = CMTema.px(Vector2(280, 0))
	CMTema.dialogo_painel(d, "Salvar como preset", campo)
	d.register_text_enter(campo)
	add_child(d)
	d.confirmed.connect(func():
		var nome := campo.text.strip_edges()
		if nome == "":
			nome = "Preset"
		var f: Dictionary = cmd.executar("fragmento_de", {"ids": ids, "nome": nome})["fragmento"]
		var pasta := _kit().pasta_presets()
		DirAccess.make_dir_recursive_absolute(pasta)
		var arq := pasta.path_join(nome.to_lower().validate_filename().replace(" ", "_") + ".preset.json")
		var fa := FileAccess.open(arq, FileAccess.WRITE)
		if fa:
			fa.store_string(JSON.stringify(f, "\t"))
			fa.close()
			_aviso_curto("Preset salvo: %s" % nome)
			if _painel_modelos.visible:
				_painel_modelos.definir_itens(_kit().biblioteca())
		d.queue_free())
	d.canceled.connect(d.queue_free)
	d.popup_centered()
	campo.grab_focus()


# --- teclado ----------------------------------------------------------------------

var _ctrl_antes := false


## Botão direito segurado = câmera livre: nenhuma tecla vira atalho (WASD/QE movem a câmera),
## mesmo antes de o mouse se mexer (aí o arrasto ainda é "direito", não "voo").
func _voando() -> bool:
	return _arrasto.get("tipo", "") in ["voo", "direito"]


## Perdeu o foco com uma tecla de roda (Z, Shift+A) apertada: o soltar nunca chega. Sem isto a roda ficava
## aberta (ou a tecla "esperando") e engolia as teclas seguintes, como o W.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		soltar_teclas_presas()


## Perdeu o foco no meio de um arraste ou de uma operação modal (esticar, G/R/S, extrude, faca, corte em anel): o
## soltar do mouse nunca chega, então tudo é cancelado como no Esc (nada gravado, prévia e cursor de volta).
func _abortar_operacoes() -> void:
	if not _arrasto.is_empty() and str(_arrasto.get("tipo", "")) not in ["voo", "direito", "orbitar", "pan"]:
		_diag_log("foco perdido no meio do arraste %s: cancelando" % str(_arrasto.get("tipo", "")))
		_cancelar_arrasto()
		vista.limpar_fantasma()
		vista.marcar_snap({})
		if is_instance_valid(vista):
			vista.reconstruir()
	if transformar != null and transformar.ativo:
		_diag_log("foco perdido no meio de %s: cancelando" % transformar.modo)
		transformar.cancelar()
	if edicao_malha != null and modo_edicao:
		edicao_malha.abortar_modal()


func soltar_teclas_presas() -> void:
	_abortar_operacoes()
	if not _roda_espera.is_empty() or (_roda != null and _roda.aberta()):
		_diag_log("foco perdido com a roda pendente: soltando")
		_roda_espera = {}
		if _roda != null and _roda.aberta():
			_roda.fechar(true)


func _process(dt: float) -> void:
	if terreno != null and terreno.golpe != null:
		terreno.bombear()
	var ctrl_agora := Input.is_key_pressed(KEY_CTRL)
	if ctrl_agora != _ctrl_antes:
		_ctrl_antes = ctrl_agora
		if transformar and transformar.ativo:
			transformar.atualizar()
	if _voando():
		var d := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W): d.z -= 1
		if Input.is_physical_key_pressed(KEY_S): d.z += 1
		if Input.is_physical_key_pressed(KEY_A): d.x -= 1
		if Input.is_physical_key_pressed(KEY_D): d.x += 1
		if Input.is_physical_key_pressed(KEY_E): d.y += 1
		if Input.is_physical_key_pressed(KEY_Q): d.y -= 1
		if d != Vector3.ZERO:
			if _arrasto.get("tipo", "") == "direito":
				_arrasto = {"tipo": "voo"}   # voou sem mexer o mouse: soltar o botão não é um clique
			vista.camera.mover_voo(d.normalized(), dt, Input.is_key_pressed(KEY_SHIFT))
	if modo_edicao and not transformar.ativo and _arrasto.is_empty() and not edicao_malha.interativo() \
			and not edicao_malha.movendo and _assinatura_edicao() != _sig_edicao:
		_desenhar_edicao()   # o bloco mudou sem passar por aqui: o overlay não pode ficar na posição antiga
	if _arrasto.get("tipo", "") == "bloco_altura" and _arrasto.get("altura_roda", false):
		# Depois de usar a roda, voltar a mexer o mouse retoma a altura pelo mouse.
		if _mouse.distance_to(_arrasto["mouse_altura"]) > 30.0:
			_arrasto["altura_roda"] = false


func _input(e: InputEvent) -> void:
	if DIAG_CLIQUE and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and is_visible_in_tree():
		_diag_ao_clicar(e)
	if _biblioteca_aberta() and is_visible_in_tree():
		# Biblioteca aberta: Esc (mesmo digitando na busca) e clique fora dela (fora da hotbar) fecham.
		if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
			_fechar_biblioteca()
			get_viewport().set_input_as_handled()
			return
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var m: Vector2 = e.global_position if e is InputEventMouseButton else get_global_mouse_position()
			if not _painel_modelos.get_global_rect().has_point(m) and not _barra.get_global_rect().has_point(m):
				_fechar_biblioteca()
				if e.button_index == MOUSE_BUTTON_RIGHT:
					get_viewport().set_input_as_handled()   # fechar já foi o "Esc" deste clique
	if not is_visible_in_tree() or not (e is InputEventKey):
		return
	# Shift apertado ou solto no meio de um arraste de alça liga/desliga o modo simétrico na hora.
	if e.keycode == KEY_SHIFT and not e.echo and _arrasto.get("tipo", "") == "alca":
		_arrastando_alca(e.pressed)
	# Espaço segurado no esticar de vários: só o espaçamento entre eles muda.
	if e.keycode == KEY_SPACE and not e.echo and _arrasto.get("tipo", "") == "alca" and _arrasto.get("varios", false):
		_arrastando_alca(null, e.pressed)
		get_viewport().set_input_as_handled()
		return
	# Soltar a tecla da roda: escolhe a fatia apontada; num toque rápido sem apontar, o Shift+A pega a
	# fatia de cima (a recente) e o Z só fecha; segurado e solto no meio, cancela.
	if not e.pressed and not _roda_espera.is_empty() and e.keycode == _roda_espera["tecla"]:
		var esp: Dictionary = _roda_espera
		_roda_espera = {}
		if _roda.aberta() and not _roda.fixa:
			var toque := (Time.get_ticks_msec() - int(esp["t"])) / 1000.0 < TOQUE_RODA
			if _roda.atual < 0 and toque and esp["tipo"] == "construir":
				_construir_recente()
			else:
				_roda.soltar()
		get_viewport().set_input_as_handled()
		return
	if not e.pressed:
		return
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit:
		return
	# No editor o foco costuma ficar em outro painel da Godot: vale o mouse estar sobre a vista.
	var mouse_na_vista := _superficie.get_global_rect().has_point(get_global_mouse_position()) and not _mouse_sobre_painel()
	if not mouse_na_vista and foco != _superficie:
		return
	if _voando():
		get_viewport().set_input_as_handled()
		return
	if _tecla(e):
		get_viewport().set_input_as_handled()


func _tecla(e: InputEventKey) -> bool:
	if _menu_ocupado(true):
		return true   # a tecla que escolheu o item é do menu: nada de atalho por baixo
	var ctrl := e.ctrl_pressed or e.meta_pressed
	var k := e.keycode
	# Roda aberta: só o Esc vale (volta ou fecha); a tecla segurada repete e é ignorada.
	if _roda and _roda.aberta():
		if k == KEY_ESCAPE and not e.echo:
			_roda.voltar()
		return true
	if not _roda_espera.is_empty() and k == _roda_espera["tecla"]:
		return true
	# Ctrl+Shift+Tab: menu do alvo do snap no cursor (como no Blender).
	if ctrl and e.shift_pressed and k == KEY_TAB and not e.echo:
		_atualizar_menu_snap()
		_menu_snap.reset_size()
		_menu_snap.position = Vector2i(get_screen_position() + _mouse)
		_menu_snap.popup()
		return true
	if e.shift_pressed and not ctrl and not e.echo:
		if modo_edicao and k in [KEY_1, KEY_2, KEY_3] and not transformar.ativo:
			_definir_modo_sel(["vertice", "aresta", "face"][k - KEY_1])
			return true
		if k == KEY_TAB:
			snap = not snap
			_aviso_curto("Snap %s" % ("ligado" if snap else "desligado"))
			_atualizar_menu_snap()
			_atualizar_rodape()
			if transformar.ativo:
				transformar.atualizar()
			return true
	if godot_agora() and not ctrl and not e.shift_pressed and not e.alt_pressed and not e.echo and k in [KEY_Q, KEY_W, KEY_E, KEY_R] \
			and not transformar.ativo and _arrasto.is_empty() and not simulando and not edicao_malha.interativo() and not edicao_malha.movendo:
		# Atalhos da Godot: Q seleciona, W move, E gira, R escala. Apertar a tecla da ferramenta que já está ativa
		# não muda nada (antes alternava tweak/caixa sem avisar, e o botão parecia ativo sem estar).
		if ferramenta != {KEY_Q: "selecionar", KEY_W: "mover", KEY_E: "girar", KEY_R: "escalar"}[k]:
			_selecionar_ferramenta({KEY_Q: "selecionar", KEY_W: "mover", KEY_E: "girar", KEY_R: "escalar"}[k], true)
		return true
	# Fora do modo edição, o Ctrl+M e a tecla do eixo ligam o espelho do bloco selecionado.
	if not modo_edicao and not transformar.ativo and _arrasto.is_empty():
		if ctrl and k == KEY_M and not e.shift_pressed and not e.alt_pressed and espelho_vista.pedir_eixo():
			return true
		if not ctrl and espelho_vista.pedindo_eixo():
			var eixo := CMEixos.da_tecla(k)
			if eixo != "":
				espelho_vista.alternar(eixo)
				return true
			if k == KEY_ESCAPE:
				espelho_vista.soltar_eixo()
				return true
	if edicao_malha.ativo() and edicao_malha.tecla(e):
		return true
	if transformar.ativo:
		return true if ctrl else transformar.tecla(e)
	if k == KEY_C and not ctrl and not e.shift_pressed and not e.alt_pressed and not e.echo and not modo_edicao and _roda_pode_abrir():
		# C: a roda da orientação da construção (Chão, Normal da superfície, Grade); segure e aponte. N troca em ordem.
		_roda_comecar("orientacao", KEY_C)
		return true
	if k == KEY_Z and not ctrl and not e.shift_pressed and not e.alt_pressed and not e.echo and _roda_pode_abrir():
		# Z: a roda abre na hora (Normal, Sem sombras, Cel, Chapado, Raio-X); segure e aponte. Toque só fecha.
		_roda_comecar("vista", KEY_Z)
		return true
	if ctrl:
		match k:
			KEY_Z:
				if executar("refazer" if e.shift_pressed else "desfazer").get("ok", false): sons.tocar("refazer" if e.shift_pressed else "desfazer")
				return true
			KEY_Y:
				if executar("refazer").get("ok", false): sons.tocar("refazer")
				return true
			KEY_S:
				if e.shift_pressed:
					_abrir_dialogo("salvar")
				else:
					_salvar()
				return true
			KEY_D:
				_duplicar()
				return true
			KEY_J:
				if not modo_edicao:
					_juntar_objetos()
				return true
			KEY_K:
				_abrir_busca_comandos()
				return true
			KEY_G:
				if e.alt_pressed:
					_desagrupar()
				else:
					_agrupar()
				return true
			KEY_H:
				var todos: Array = []
				for lista in ["blocos", "ativadores"]:
					for o in cmd.mapa.lista(lista):
						if not vista.selecao.has(o["id"]):
							todos.append(o["id"])
				_esconder(todos)
				return true
			KEY_A:
				var todos: Array = []
				for lista in ["blocos", "ativadores", "ouvintes"]:
					for o in cmd.mapa.lista(lista):
						todos.append(o["id"])
				_selecionar(todos)
				return true
		return false
	if e.echo and k not in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN]:
		return false
	if k in [KEY_X, KEY_Y, KEY_Z] and not ctrl and not e.alt_pressed and _arrasto.get("tipo", "") in ["bloco_base", "bloco_altura"]:
		_travar_eixo(CMEixos.da_tecla(k), e.shift_pressed)
		return true
	if k == KEY_N and not ctrl and not e.shift_pressed and not e.alt_pressed and not modo_edicao and not simulando \
			and (ferramenta == "bloco" or _arrasto.get("tipo", "") in ["bloco_base", "bloco_altura"]):
		var ks: Array = ORIENTACOES.keys()
		_definir_orientacao(ks[(ks.find(orient_colocar) + 1) % ks.size()])
		return true
	if k == KEY_TAB and not e.shift_pressed and not simulando and _arrasto.is_empty():
		_definir_edicao(not modo_edicao)
		return true
	if modo_edicao and _arrasto.is_empty():
		match k:
			KEY_1, KEY_2, KEY_3:
				_definir_modo_sel(["vertice", "aresta", "face"][k - KEY_1])
				return true
			KEY_A:
				if not e.shift_pressed:
					_selecionar_tudo_edicao(not e.alt_pressed)
					return true
			KEY_G, KEY_R, KEY_S:
				if not e.shift_pressed:
					_iniciar_transformar({KEY_G: "mover", KEY_R: "girar", KEY_S: "escalar"}[k])
					return true
			KEY_DELETE, KEY_X:
				_aviso_curto("Partes não se apagam: o bloco é uma caixa. Saia do modo edição (Tab) para apagar o bloco.")
				return true
			KEY_4, KEY_5, KEY_9, KEY_B:
				_aviso_curto("Saia do modo edição (Tab) para usar as ferramentas de construção")
				return true
	if k == KEY_SPACE and e.shift_pressed:
		_menu_ferramentas(_mouse)
		return true
	if k == KEY_Q and (e.shift_pressed if godot_agora() else not e.shift_pressed):
		_menu_construir(_mouse)
		return true
	if k == KEY_W and not e.shift_pressed and not godot_agora():
		if ferramenta != "selecionar":
			_selecionar_ferramenta("selecionar", true)
		return true
	if k == KEY_T and not e.shift_pressed and not ctrl:
		if e.alt_pressed:
			_barra_topo.visible = not _barra_topo.visible   # Alt+T: mostra e esconde a barra do topo
		else:
			_alternar_espaco()   # T: eixos Global ⇄ Local (rotação, mover, escalar e o gizmo)
		return true
	if k == KEY_A and not e.shift_pressed and not simulando:
		if e.alt_pressed:
			_selecionar([])
		else:
			var todos: Array = []
			for lista in ["blocos", "tracos", "ativadores", "ouvintes"]:
				for o in cmd.mapa.lista(lista):
					if not vista.escondidos.has(o["id"]):
						todos.append(o["id"])
			_selecionar(todos)
		return true
	if k == KEY_B and not e.shift_pressed:
		_selecionar_ferramenta("bloco")
		return true
	if k == KEY_A and e.shift_pressed and not ctrl and not e.alt_pressed and _roda_pode_abrir():
		# Shift+A: a roda de construção abre na hora; um toque repete o último colocado.
		_roda_comecar("construir", KEY_A)
		return true
	# G e S (Modelo) só valem no mapa de atalhos Modelo; no Godot a ferramenta vem de Q/W/E/R (e na edição vale o Modelo).
	if k in [KEY_G, KEY_S] and not godot_agora() and not e.shift_pressed and not vista.selecao.is_empty() and _arrasto.is_empty():
		_iniciar_transformar("mover" if k == KEY_G else "escalar")
		return true
	for f in FERRAMENTAS:
		if k == f["tecla"]:
			_alternar_ferramenta(f["id"])
			return true
	if _arrasto.get("tipo", "") == "traco_desenho":
		if k in [KEY_ENTER, KEY_KP_ENTER]:
			_terminar_traco(false)
			return true
		if k == KEY_BACKSPACE:
			var pts: Array = _arrasto["pontos"]
			if not pts.is_empty():
				pts.pop_back()
				vista.limpar_previa()
				_hover()
			return true
	match k:
		KEY_ESCAPE:
			if not _cancelar_um_passo():
				_selecionar_ferramenta("selecionar", true)
			return true
		KEY_DELETE, KEY_BACKSPACE, KEY_X:
			if k == KEY_X and (e.ctrl_pressed or e.shift_pressed or e.alt_pressed):
				return false
			if parte_sel.has("parte") and vista.selecao == [parte_sel["traco"]]:
				# Parte selecionada: X volta a parte ao padrão do estilo.
				var pa := parte_sel
				executar("traco_parte_editar", {"traco": pa["traco"], "parte": pa["parte"], "limpar": true})
				_selecionar_parte(pa["traco"], pa["parte"])
				return true
			if parte_sel.has("indice") and vista.selecao == [parte_sel["traco"]]:
				# Portão selecionado: apaga só ele (o muro fecha no lugar).
				var a := parte_sel
				parte_sel = {}
				executar("abertura_apagar", {"traco": a["traco"], "indice": a["indice"]})
				_selecionar([a["traco"]])
				return true
			if not vista.selecao.is_empty():
				executar("objeto_apagar", {"ids": vista.selecao})
			return true
		KEY_R:
			if ferramenta in ["bloco"] or _arrasto.get("tipo", "") in ["bloco_base", "bloco_altura"]:
				giro_pincel = (giro_pincel + 90) % 360
				if not _arrasto.is_empty():
					_atualizar_fantasma_bloco()
				_aviso_curto("Giro %d°" % giro_pincel)
				sons.tocar("encaixar")
			elif not vista.selecao.is_empty() and _arrasto.is_empty():
				_iniciar_transformar("girar")
			return true
		KEY_F:
			_enquadrar_selecao()
			return true
		KEY_F1, KEY_F3:
			_abrir_busca_comandos()
			return true
		KEY_KP_5, KEY_F5:
			vista.camera.definir_vista("perspectiva")
			return true
		KEY_KP_7, KEY_F6:
			vista.camera.definir_vista("topo")
			return true
		KEY_KP_1, KEY_F7:
			vista.camera.definir_vista("frente")
			return true
		KEY_KP_3, KEY_F8:
			vista.camera.definir_vista("lado")
			return true
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			if ferramenta == "terreno":
				terreno.ajustar_forca(-1.0 if k == KEY_BRACKETLEFT else 1.0)
			elif ferramenta == "pincel":
				pincel.ajustar_densidade(-1.0 if k == KEY_BRACKETLEFT else 1.0)
			else:
				_mudar_grade(-1 if k == KEY_BRACKETLEFT else 1)
			return true
		KEY_H:
			_esconder(vista.selecao)
			return true
		KEY_U:
			executar("esconder", {"esconder": false})
			return true
		KEY_O:
			_mostrar_explorador(not _explorador.visible)
			return true
		KEY_L:
			_definir_logica(not vista.mostrar_todas_ligacoes)
			return true
		KEY_P:
			_definir_simulacao(not simulando)
			return true
		KEY_G:
			if e.shift_pressed:
				executar("repetir")
				return true
		KEY_W:
			if e.shift_pressed:
				snap = not snap
				_aviso_curto("Snap %s" % ("ligado" if snap else "desligado"))
				_atualizar_menu_snap()
				_atualizar_rodape()
				return true
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
			var p := maxf(cmd.mapa.grade_passo(), 0.125)
			var dir := {KEY_UP: Vector3(0, 0, -p), KEY_DOWN: Vector3(0, 0, p), KEY_LEFT: Vector3(-p, 0, 0), KEY_RIGHT: Vector3(p, 0, 0)}
			_mover_teclado(_direcao_camera(dir[k]))
			return true
		KEY_PAGEUP, KEY_PAGEDOWN:
			var p := maxf(cmd.mapa.grade_passo() * 0.25, 0.125)
			_mover_teclado(Vector3(0, p if k == KEY_PAGEUP else -p, 0))
			return true
	return false


## Converte uma direção da tela (setas) para o eixo do mundo mais próximo da câmera.
func _direcao_camera(d: Vector3) -> Vector3:
	var ang := vista.camera.guinada
	var r := d.rotated(Vector3.UP, roundf(ang / (PI * 0.5)) * PI * 0.5)
	return Vector3(snappedf(r.x, 0.001), r.y, snappedf(r.z, 0.001))


func _mudar_grade(direcao: int) -> void:
	var atual := cmd.mapa.grade_passo()
	var i := 0
	for k in PASSOS_GRADE.size():
		if PASSOS_GRADE[k] <= atual + 0.0001:
			i = k
	i = clampi(i + direcao, 0, PASSOS_GRADE.size() - 1)
	cmd.mapa.dados["grade"]["passo"] = PASSOS_GRADE[i]
	_aviso_curto("Grade %s m" % CMVista._num(PASSOS_GRADE[i]))
	sons.tocar("encaixar", 0.8 + i * 0.08)
	_atualizar_rodape()


## Blocos (sem os negativos) que o Ctrl+J junta.
func blocos_juntaveis(ids: Array) -> Array:
	return ids.filter(func(x): return cmd.mapa.tipo_de(x) == "blocos" and not CMFormas.negativo(cmd.mapa.achar(x)))


## Ctrl+J no modo objeto: os blocos escolhidos viram uma malha só, com os vértices colados soldados.
func _juntar_objetos() -> void:
	var ids := blocos_juntaveis(vista.selecao)
	if ids.size() < 2:
		_aviso_curto("Juntar: escolha 2 ou mais blocos (negativos não entram)")
		return
	var r := executar("malha_juntar_objetos", {"ids": ids})
	if r.get("ok", false):
		sons.tocar("agrupar")
		_selecionar([r["id"]])
		_aviso_curto("%d blocos viraram uma malha (%d vértices soldados)" % [ids.size(), r["juntados"]])
	else:
		_aviso_curto(str(r.get("erro", "Não deu para juntar")))


func _duplicar() -> void:
	if vista.selecao.is_empty():
		return
	var r := executar("objeto_duplicar", {"ids": vista.selecao, "delta": CMMapa.arr(_direcao_camera(Vector3(maxf(cmd.mapa.grade_passo(), 0.5), 0, 0)))})
	if r.get("ok", false):
		_selecionar(r["ids"].filter(func(x): return cmd.mapa.tipo_de(x) != "ligacoes"))


## Explorador à esquerda (O ou o botão do topo).
func _mostrar_explorador(v: bool) -> void:
	_bt_explorador.set_pressed_no_signal(v)
	if v:
		_atualizar_explorador(true)
	CMTema.animar_painel(_explorador, v)
	await get_tree().process_frame
	_posicionar()
	if not v:
		await get_tree().create_timer(0.3).timeout
		_posicionar()


var _explorador_pendente := false


## Reconstrói a lista no fim do quadro (várias mudanças seguidas viram uma só).
func _atualizar_explorador(agora: bool = false) -> void:
	if _explorador == null or (not _explorador.visible and not agora):
		return
	_explorador.escondidos = vista.escondidos
	if agora:
		_explorador.atualizar()
		return
	if _explorador_pendente:
		return
	_explorador_pendente = true
	await get_tree().process_frame
	_explorador_pendente = false
	_explorador.escondidos = vista.escondidos
	_explorador.atualizar()


func _esconder(ids: Array) -> void:
	if ids.is_empty():
		return
	# Entra no desfazer (Ctrl+Z) e mantém a seleção.
	var r := executar("esconder", {"ids": ids})
	if r.get("ok", false) and not r.get("ids", []).is_empty():
		_aviso_curto("%d escondidos · U mostra tudo · Ctrl+Z desfaz" % r["ids"].size())


func _enquadrar_selecao() -> void:
	var total := AABB()
	var primeiro := true
	var ids: Array = vista.selecao
	if ids.is_empty():
		for b in cmd.mapa.lista("blocos"):
			ids.append(b["id"])
	for id in ids:
		var o := cmd.mapa.achar(id)
		var a: AABB
		if cmd.mapa.tipo_de(id) == "blocos":
			a = CMMapa.aabb_bloco(o)
		elif o.has("pos"):
			a = AABB(CMMapa.v3(o["pos"]) - Vector3.ONE * 0.5, Vector3.ONE)
		else:
			continue
		total = a if primeiro else total.merge(a)
		primeiro = false
	if not primeiro:
		vista.camera.enquadrar(total)


# --- arquivo --------------------------------------------------------------------

func _menu_arquivo_escolhido(id: int) -> void:
	match id:
		0:
			executar("mapa_novo", {"kit": str(cmd.mapa.dados.get("kit", "res://kits/generico/kit.json"))})
			sujo = false
			_atualizar_tudo()
		1:
			_abrir_dialogo("abrir")
		2:
			_salvar()
		3:
			_abrir_dialogo("salvar")
		4:
			_abrir_dialogo("gltf")
		5:
			var v := cmd.verificar()
			if v["problemas"].is_empty():
				_aviso_curto("Nenhum problema encontrado")
			else:
				var p: Dictionary = v["problemas"][0]
				_aviso_curto("%d erros, %d avisos · %s" % [v["erros"], v["avisos"], p["msg"]], v["erros"] > 0)
				_selecionar(p["ids"].filter(func(x): return cmd.mapa.tipo_de(x) in ["blocos", "ativadores", "ouvintes"]))
		6:
			sons.ligado = not sons.ligado
			_atualizar_item_sons()
			_salvar_config()
		7:
			_abrir_dialogo("importar")
		8:
			OS.shell_open(CMPastas.base())
		9:
			abrir_tutorial()


## O tour de primeira abertura (CMTutorial). O programa abre sozinho na primeira vez; Arquivo > Tutorial reabre.
## Fechar (concluindo ou pulando) grava "tutorial_visto" na config.
func abrir_tutorial() -> CMTutorial:
	for t in find_children("*", "CMTutorial", false, false):
		t.queue_free()
	var t := CMTutorial.new()
	t.tela = self
	t.fechado.connect(func(_concluido: bool):
		var c := ConfigFile.new()
		c.load(CONFIG)
		c.set_value("geral", "tutorial_visto", true)
		c.save(CONFIG))
	add_child(t)
	return t


func tutorial_visto() -> bool:
	var c := ConfigFile.new()
	c.load(CONFIG)
	return bool(c.get_value("geral", "tutorial_visto", false))


## Modelo (.glb) ou imagem do disco: entra na Biblioteca ou nos Materiais (só no programa; no editor é o dock de
## arquivos da Godot). Devolve o caminho dentro da pasta do usuário ("" se não deu).
func importar(origem: String) -> String:
	var ext := origem.get_extension().to_lower()
	var destino := ""
	if ext == "glb":
		destino = CMPastas.copiar_para(origem, CMPastas.modelos())
		if destino != "" and CMPastas.ler_modelo(destino) == null:
			DirAccess.remove_absolute(destino)
			destino = ""
	elif ext in ["png", "jpg", "jpeg", "webp"]:
		destino = CMPastas.material_de_imagem(origem)
		if destino != "":
			CMMateriais.listar_recursos(true)
	if destino == "":
		_aviso_curto("Não deu para importar %s (use .glb, .png, .jpg ou .webp)" % origem.get_file(), true)
		return ""
	if _painel_modelos.visible:
		_painel_modelos.definir_itens(_kit().biblioteca())
	_aviso_curto("Importado: %s · está %s" % [origem.get_file(), "na Biblioteca" if ext == "glb" else "nos Materiais"])
	return destino


func _abrir_dialogo(acao: String) -> void:
	_dialogo_acao = acao
	_dialogo.clear_filters()
	if CMPastas.app and _dialogo.current_dir.begins_with("res://"):
		_dialogo.current_dir = CMPastas.mapas()
	if acao == "importar":
		_dialogo.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialogo.add_filter("*.glb, *.png, *.jpg, *.jpeg, *.webp", "Modelo ou textura")
		_dialogo.title = "Importar"
	elif acao == "gltf":
		_dialogo.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_dialogo.add_filter("*.glb", "glTF binário")
		_dialogo.title = "Exportar glTF"
	else:
		_dialogo.file_mode = FileDialog.FILE_MODE_OPEN_FILE if acao == "abrir" else FileDialog.FILE_MODE_SAVE_FILE
		_dialogo.add_filter("*.mapa.json", "Mapa")
		_dialogo.title = "Abrir mapa" if acao == "abrir" else "Salvar mapa"
	_dialogo.popup_centered()


func _arquivo_escolhido(caminho: String) -> void:
	match _dialogo_acao:
		"importar":
			importar(caminho)
		"abrir":
			abrir(caminho)
		"salvar":
			if not caminho.ends_with(".mapa.json"):
				caminho = caminho.get_basename() + ".mapa.json"
			_salvar(caminho)
		"gltf":
			var r := executar("exportar", {"formato": "glb", "caminho": caminho})
			if r.get("ok", false):
				_aviso_curto("Exportado: %s" % caminho.get_file())
				_rescan()


func abrir(caminho: String) -> void:
	var r := executar("mapa_abrir", {"caminho": caminho})
	if r.get("ok", false):
		sujo = false
		_selecionar([])
		_atualizar_tudo()
		_enquadrar_selecao()
		_salvar_config()


func _salvar(caminho: String = "") -> void:
	if caminho == "" and cmd.mapa.caminho == "":
		_abrir_dialogo("salvar")
		return
	var r := executar("mapa_salvar", {"caminho": caminho} if caminho != "" else {})
	if r.get("ok", false):
		sujo = false
		_atualizar_tudo()
		_aviso_curto("Salvo · %s" % str(r.get("cena", r["caminho"])).get_file())
		_salvar_config()
		_rescan()


func _rescan() -> void:
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var ei = Engine.get_singleton("EditorInterface")
		ei.get_resource_filesystem().scan()


# --- roda de opções (segurar a tecla) ----------------------------------------------

func _montar_roda() -> void:
	_roda = CMRoda.new()
	_roda.name = "Roda"
	_roda.miniaturas = miniaturas   # presets e modelos com a mesma miniatura da Biblioteca
	add_child(_roda)
	add_child(CMCursorTransf.new(self))   # indicador da transformação modal (cursor_transformar.gd)
	add_child(CMEtiquetaMedida.new(self))   # medidas das prévias com fundo (etiqueta_medida.gd)
	_roda.escolhido.connect(_roda_escolheu)
	_roda.favoritar.connect(_alternar_favorito)
	_roda.fatia_mudou.connect(func(_i): sons.tocar("roda_fatia"))
	_roda.entrou.connect(func(_n):
		sons.tocar("roda_abrir")
		_aviso_curto("Clique escolhe · clique direito favorita · Esc volta"))
	_roda.fechada.connect(func(cancelada):
		if cancelada:
			sons.tocar("roda_fechar"))


## A roda não abre no meio de uma operação (G/R/S, extrudar, faca, arraste) nem simulando.
func _roda_pode_abrir() -> bool:
	return _arrasto.is_empty() and not transformar.ativo and not edicao_malha.interativo() and not edicao_malha.movendo and not simulando


## Tecla da roda apertada: a roda abre no mesmo quadro (sem esperar segurar); soltar decide.
func _roda_comecar(tipo: String, tecla: Key) -> void:
	_roda_espera = {"tipo": tipo, "tecla": tecla, "pos": _mouse, "t": Time.get_ticks_msec()}
	_abrir_roda(tipo, _mouse)


## Toque no Shift+A: pega a fatia de cima (a última coisa colocada); sem nenhuma ainda, o 1º primitivo.
func _construir_recente() -> void:
	if not _roda.itens.is_empty() and not _roda.itens[0].get("vazio", false):
		_roda.ativar(0)   # pulso da fatia e o mesmo caminho de escolher na roda
		return
	_roda.fechar(false)
	_roda_escolheu("bloco:" + str(CMFormas.FORMAS[0]))


func _abrir_roda(tipo: String, pos: Vector2) -> void:
	var itens: Array = []
	var titulo := ""
	match tipo:
		"vista":
			titulo = "Visualização"
			var modo_atual := CMModosVista.modo(vista)
			for m in CMModosVista.MODOS:
				itens.append({"id": "vista:" + m["id"], "nome": m["nome"], "icone": m["icone"], "marcado": m["id"] == modo_atual})
		"orientacao":
			titulo = "Orientação"
			for o in ORIENTACOES:
				itens.append({"id": "orient:" + o, "nome": ORIENTACOES[o], "icone": "orient_" + o, "marcado": o == orient_colocar})
		"construir":
			titulo = "Construir"
			itens = _itens_roda_construir(pos)
	if itens.is_empty():
		return
	_roda.abrir(itens, titulo, pos)
	sons.tocar("roda_abrir")


func _roda_escolheu(id: String) -> void:
	sons.tocar("roda_confirmar")
	if id.begins_with("vista:"):
		_definir_modo_vista(id.trim_prefix("vista:"))
	elif id.begins_with("orient:"):
		_definir_orientacao(id.trim_prefix("orient:"))
	else:
		_acao_construir(id)


## Roda de construção (8 fatias, a 0 em cima e no sentido do relógio): Última, Primitivo, Muro ou
## cerca, Ativador, Modelo (embaixo), Preset, Favoritos (à esquerda) e Biblioteca. As categorias
## abrem os itens numa roda fixa (clique escolhe, clique direito favorita, Esc volta).
func _itens_roda_construir(pos: Vector2) -> Array:
	var base = _ponto_base(pos)
	_ponto_add = base["ponto"] if base != null else Vector3.ZERO
	var bib := _kit().biblioteca()
	var folha := func(chave: String) -> Dictionary:
		var inf := _info_construir(chave, bib)
		var f := {"id": chave, "nome": inf["nome"], "icone": inf["icone"], "fav": _favoritos.has(chave)}
		# Preset e modelo: a miniatura renderizada da Biblioteca (o ícone fica só onde não der).
		if chave.begins_with("fragmento:"):
			f["miniatura"] = "preset:" + chave.trim_prefix("fragmento:")
		elif chave.begins_with("modelo:"):
			f["miniatura"] = chave.trim_prefix("modelo:")
		return f
	var lista := func(chaves: Array) -> Array:
		var r: Array = []
		for c in chaves.slice(0, 11):
			r.append(folha.call(c))
		if chaves.size() > 11:
			r.append({"id": "biblioteca", "nome": "Mais…", "icone": "biblioteca"})
		return r
	var cat := func(nome: String, icone: String, chaves: Array) -> Dictionary:
		if chaves.is_empty():
			return {"id": "", "nome": nome, "icone": icone, "vazio": true}
		return {"id": "cat:" + nome, "nome": nome, "icone": icone, "sub": lista.call(chaves)}
	var formas: Array = CMFormas.FORMAS.map(func(f): return "bloco:" + str(f))
	var ativ: Array = CMPresets.ATIVADORES.keys().filter(func(k): return k != "objeto").map(func(k): return "ativador:" + str(k))
	var presets: Array = bib.filter(func(it): return it["categoria"] == "Presets").map(func(it): return ("modelo:" if CMProcedural.eh(str(it["caminho"])) else "fragmento:") + str(it["caminho"]).trim_prefix("preset:"))
	var modelos: Array = bib.filter(func(it): return it["categoria"] in ["Modelos", "Bibliotecas"]).map(func(it): return "modelo:" + str(it["caminho"]))
	var favs: Array = _favoritos.filter(func(c): return _info_construir(c, bib)["ok"])
	var ult: Dictionary = {"id": "", "nome": "Última", "icone": "girar", "vazio": true}
	if _ultima_construcao != "" and _info_construir(_ultima_construcao, bib)["ok"]:
		ult = folha.call(_ultima_construcao)
	return [ult, cat.call("Primitivo", "bloco", formas), folha.call("traco"), cat.call("Ativador", "ativador", ativ),
		cat.call("Modelo", "modelo", modelos), cat.call("Preset", "cubo_cheio", presets), cat.call("Favoritos", "estrela", favs), folha.call("biblioteca")]


## Nome e ícone de uma chave da roda ("bloco:cunha", "ativador:botao", "fragmento:…", "modelo:res://…",
## "traco", "biblioteca"); ok = ainda existe (um modelo ou preset pode ter saído da biblioteca).
func _info_construir(chave: String, bib: Array) -> Dictionary:
	var partes := chave.split(":", true, 1)
	var v := partes[1] if partes.size() > 1 else ""
	match partes[0]:
		"bloco":
			if CMFormas.NOMES.has(v):
				return {"ok": true, "nome": CMFormas.NOMES[v], "icone": "bloco" if v == "caixa" else v}
		"ativador":
			if CMPresets.ATIVADORES.has(v):
				return {"ok": true, "nome": CMPresets.ATIVADORES[v]["nome"], "icone": v}
		"fragmento", "modelo":
			var caminho := ("preset:" + v) if partes[0] == "fragmento" else v
			for it in bib:
				if it["caminho"] == caminho:
					return {"ok": true, "nome": it["nome"], "icone": "cubo_cheio" if partes[0] == "fragmento" else "modelo"}
		"traco":
			return {"ok": true, "nome": "Muro ou cerca", "icone": "traco"}
		"biblioteca":
			return {"ok": true, "nome": "Biblioteca", "icone": "biblioteca"}
	return {"ok": false, "nome": chave, "icone": "mais"}


func _acao_construir(chave: String) -> void:
	var partes := chave.split(":", true, 1)
	var v := partes[1] if partes.size() > 1 else ""
	match partes[0]:
		"bloco", "ativador":
			_usar_ferramenta_com(partes[0], v)
			_salvar_config()
		"fragmento":
			var r := executar("fragmento_inserir", {"fragmento": v, "pos": CMMapa.arr(_ponto_add)})
			if r.get("ok", false):
				_selecionar(r["raizes"].filter(func(x): return cmd.mapa.tipo_de(x) != "ligacoes"))
				_lembrar_construcao(chave, true)
		"modelo":
			var r := executar("modelo_colocar", {"cena": v, "pos": CMMapa.arr(_ponto_add)})
			if r.get("ok", false):
				_selecionar([r["id"]])
				_lembrar_construcao(chave, true)
		"traco":
			_selecionar_ferramenta("traco")
			_lembrar_construcao(chave, true)
		"biblioteca":
			_selecionar_ferramenta("modelo")


## Guarda a última coisa colocada; vai para o config ao escolher na roda (pelo menu, no próximo
## salvar do config, para os testes que usam o menu não regravarem o config a cada passo).
func _lembrar_construcao(chave: String, salvar: bool = false) -> void:
	if chave == _ultima_construcao:
		return
	_ultima_construcao = chave
	if salvar:
		_salvar_config()


## Clique direito num item da roda: entra ou sai dos favoritos.
func _alternar_favorito(chave: String) -> void:
	if chave == "" or chave == "biblioteca":
		return
	var fav := not _favoritos.has(chave)
	if fav:
		_favoritos.append(chave)
	else:
		_favoritos.erase(chave)
	_roda.marcar_favorito(chave, fav)
	_aviso_curto("%s %s os favoritos" % [_info_construir(chave, _kit().biblioteca())["nome"], "entrou para" if fav else "saiu de"])
	_salvar_config()


## Troca o modo de visualização da vista e lembra a escolha (vale na próxima vez que abrir).
func _definir_modo_vista(id: String, salvar: bool = true) -> void:
	CMModosVista.aplicar(vista, id)
	id = CMModosVista.modo(vista)
	if _icone_vista:
		_icone_vista.nome = CMModosVista.icone(id)
		_icone_vista.queue_redraw()
		_bt_vista.tooltip_text = "Visualização: %s  Z (segure e aponte na roda)" % CMModosVista.nome(id)
	for i in CMModosVista.MODOS.size():
		_menu_vista.set_item_checked(_menu_vista.get_item_index(i), CMModosVista.MODOS[i]["id"] == id)
	if salvar:
		_aviso_curto("Visualização: %s" % CMModosVista.nome(id))
		_salvar_config()


## Painel de ambiente (clima e música, com o volume dos sons), centrado na tela, na aba pedida.
func abrir_ambiente(aba: String) -> void:
	if ambiente == null:
		ambiente = CMPainelAmbiente.new()
		ambiente.musica = musica
		ambiente.sons = sons
		ambiente.clima = clima
		ambiente.definir_clima = func(liga: bool, preset: String): _definir_clima(liga, preset)
		ambiente.mudou.connect(func():
			_atualizar_item_sons()
			_salvar_config())
		add_child(ambiente)
	ambiente.abrir(aba)


## O que antes era o painel Áudio agora é a aba Música do painel de ambiente.
func abrir_audio() -> void:
	abrir_ambiente("musica")


## O estado da música mudou: o painel de ambiente aberto acompanha.
func _atualizar_menu_musica() -> void:
	if ambiente and ambiente.visible:
		ambiente.atualizar()


func _definir_clima(liga: bool, preset: String = "", salvar: bool = true) -> void:
	clima.definir(liga, preset, not salvar)   # ao abrir, já no clima salvo; no painel, com fade
	if ambiente and ambiente.visible:
		ambiente.atualizar()
	if salvar:
		_aviso_curto("Clima de jogo: %s" % (CMClima.PRESETS[clima.preset]["nome"] if clima.ligado else "desligado"))
		_salvar_config()


func _carregar_config() -> void:
	var c := ConfigFile.new()
	if c.load(CONFIG) != OK:
		_definir_modo_vista("normal", false)
		_definir_clima(true, CMClima.PRESET_PADRAO, false)
		musica.definir(true, false)
		_atualizar_menu_musica()
		return
	_definir_clima(bool(c.get_value("geral", "clima", true)), str(c.get_value("geral", "clima_preset", CMClima.PRESET_PADRAO)), false)
	definir_estatisticas(bool(c.get_value("geral", "estatisticas", false)), false)
	definir_dicas_atalho(bool(c.get_value("geral", "dicas_atalho", false)), false)
	_definir_orientacao(str(c.get_value("geral", "orient_colocar", "chao")), false)
	CMEixos.definir(bool(c.get_value("geral", "z_acima", false)))
	vista.camera.velocidade_voo = clampf(float(c.get_value("geral", "voo_velocidade", 1.0)), CMCamera.VELOCIDADE_MIN, CMCamera.VELOCIDADE_MAX)
	musica.definir_volume(float(c.get_value("geral", "musica_volume", 0.5)))
	if str(c.get_value("geral", "musica_estilo", "")) != "":
		musica.definir_estilo(str(c.get_value("geral", "musica_estilo", "")), false)
	musica.faixa = int(c.get_value("geral", "musica_faixa", 0))
	musica.definir(bool(c.get_value("geral", "musica_ligada", true)), false)
	_atualizar_menu_musica()
	_definir_modo_vista(str(c.get_value("geral", "modo_vista", "normal")), false)
	_ultima_construcao = str(c.get_value("geral", "ultima_construcao", ""))
	_favoritos = Array(c.get_value("geral", "favoritos", []))
	sons.ligado = c.get_value("geral", "sons", true)
	sons.volume = c.get_value("geral", "sons_volume", 0.6)
	edicao_malha.param["auto_juntar"] = bool(c.get_value("geral", "auto_juntar", false))
	definir_espaco(str(c.get_value("geral", "espaco", "global")), false)
	_definir_atalhos(bool(c.get_value("geral", "atalhos_godot", false)), false)
	definir_tela_cheia(bool(c.get_value("geral", "tela_cheia", false)), false)
	_atualizar_item_sons()
	var ultimo := str(c.get_value("geral", "ultimo_mapa", ""))
	if ultimo != "" and FileAccess.file_exists(ultimo):
		var m := CMMapa.carregar(ultimo)
		if m:
			cmd.mapa = m
			vista.reconstruir()
			call_deferred("_enquadrar_selecao")


func _salvar_config() -> void:
	var c := ConfigFile.new()
	c.load(CONFIG)
	c.set_value("geral", "sons", sons.ligado)
	c.set_value("geral", "sons_volume", sons.volume)
	c.set_value("geral", "auto_juntar", bool(edicao_malha.param.get("auto_juntar", false)))
	c.set_value("geral", "espaco", espaco)
	c.set_value("geral", "atalhos_godot", atalhos_godot)
	c.set_value("geral", "modo_vista", CMModosVista.modo(vista))
	c.set_value("geral", "estatisticas", _estat.visible)
	c.set_value("geral", "dicas_atalho", dicas_atalho)
	c.set_value("geral", "voo_velocidade", vista.camera.velocidade_voo)
	c.set_value("geral", "orient_colocar", orient_colocar)
	c.set_value("geral", "z_acima", CMEixos.z_acima)
	c.set_value("geral", "clima", clima.ligado)
	c.set_value("geral", "clima_preset", clima.preset)
	c.set_value("geral", "musica_ligada", musica.ligado)
	c.set_value("geral", "musica_volume", musica.volume)
	c.set_value("geral", "musica_faixa", musica.faixa)
	c.set_value("geral", "musica_estilo", musica.estilo)
	c.set_value("geral", "ultima_construcao", _ultima_construcao)
	c.set_value("geral", "favoritos", _favoritos)
	c.set_value("geral", "ultimo_mapa", cmd.mapa.caminho)
	c.save(CONFIG)


# --- MCP ------------------------------------------------------------------------

func _tratar_mcp(metodo: String, p) -> Dictionary:
	if typeof(p) != TYPE_DICTIONARY:
		p = {}
	match metodo:
		"captura":
			return await capturar(str(p.get("caminho", "user://captura.png")), p)
		"estado_editor":
			return {"ok": true, "caminho": cmd.mapa.caminho, "selecao": vista.selecao, "ferramenta": ferramenta, "sujo": sujo, "espaco": espaco,
				"camera": {"pivo": CMMapa.arr(vista.camera.pivo), "distancia": vista.camera.distancia}}
		"selecionar":
			_selecionar(Array(p.get("ids", [])))
			return {"ok": true}
		"espaco_transformar":
			if p.has("espaco"):
				definir_espaco(str(p["espaco"]))
			return {"ok": true, "espaco": espaco}
		"camera":
			if p.get("enquadrar", false):
				_enquadrar_selecao()
			if p.has("vista"):
				vista.camera.definir_vista(str(p["vista"]))
			if p.has("pivo"):
				vista.camera.pivo = CMMapa.v3(p["pivo"])
			if p.has("distancia"):
				vista.camera.distancia = float(p["distancia"])
			if p.has("guinada"):
				vista.camera.guinada = deg_to_rad(float(p["guinada"]))
			if p.has("arfagem"):
				vista.camera.arfagem = deg_to_rad(float(p["arfagem"]))
			vista.camera.aplicar()
			return {"ok": true}
		"simular_ao_vivo":
			_definir_simulacao(true)
			vista.simular_clique(str(p.get("ativador", "")))
			return {"ok": true}
	var r := cmd.executar(metodo, p)
	if metodo in ["mapa_salvar", "mapa_abrir", "mapa_novo"] and r.get("ok", false):
		sujo = metodo == "mapa_novo"
		_atualizar_tudo()
		_salvar_config()
		_rescan()
	return r


## Salva um PNG da vista atual.
func capturar(caminho: String, p: Dictionary = {}) -> Dictionary:
	var antes := _vp.render_target_update_mode
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await get_tree().create_timer(float(p.get("espera", 0.35))).timeout
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	_vp.render_target_update_mode = antes
	if img == null:
		return {"ok": false, "erro": "Sem imagem da vista"}
	var dir := caminho.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var e := img.save_png(caminho)
	if e != OK:
		return {"ok": false, "erro": "Erro %d ao salvar %s" % [e, caminho]}
	return {"ok": true, "caminho": ProjectSettings.globalize_path(caminho), "tamanho": [img.get_width(), img.get_height()]}
