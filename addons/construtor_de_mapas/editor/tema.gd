@tool
class_name CMTema
extends RefCounted
## Tema da interface: escuro neutro, bordas de 1 px, cantos de 8 px nos painéis e 6 px nos controles.
## O overlay 3D (arestas, vértices, alças, gizmo) segue a mesma direção em CMOverlay.

const FUNDO := Color("1e1f22")
const PAINEL := Color("2b2d31")
const ELEVADO := Color("313338")
const CAMPO := Color("232428")
const BORDA := Color(1, 1, 1, 0.08)
const BORDA_FORTE := Color(1, 1, 1, 0.16)
## Borda dos menus flutuantes: cor sólida (o branco translúcido vira um aro claro quando o fundo
## da janela não é transparente de verdade).
const BORDA_POPUP := Color("3f4147")
const TEXTO := Color("dbdee1")
const TEXTO_2 := Color("949ba4")
## Acento da interface, num ponto só: azul no modo objeto, laranja pastel na edição de malha
## (vértice, aresta, face). Todo uso de DESTAQUE segue o modo; a troca é um fade (animar_acento).
const AZUL := Color("5aa9e6")
const LARANJA := Color("f2a25c")
static var DESTAQUE: Color = AZUL
## 0 no modo objeto, 1 na edição, no meio durante o fade (para quem mistura outra cor junto).
static var fator_edicao := 0.0
const PERIGO := Color("d9774b")
const SUCESSO := Color("4fb477")
const RAIO := 8
const DURACAO := 0.16

static var _tema: Theme
## Caixas feitas com o acento (no tema e fora dele): [WeakRef, alfa do fundo ou -1, alfa da borda ou -1,
## largura da barra da esquerda]. definir_acento retinge todas no lugar, sem recriar o tema.
static var _tingidos: Array = []
## O fade do acento em andamento: {"raiz", "de", "alvo", "t", "dur"} (vazio = parado).
static var _fade := {}
## Só para testes: trata o ambiente como o editor (popups nativos de canto reto).
static var simular_editor := false
## Escala da interface: a do editor (EditorInterface.get_editor_scale) ou CM_ESCALA nos testes.
static var escala := 1.0


static func px(v):
	if v is float or v is int:
		return round(float(v) * escala)
	return (v * escala).round()


static func definir_escala(e: float) -> void:
	if not is_equal_approx(e, escala):
		escala = e
		_tema = null


## Deixa o fundo da janela do popup transparente para os cantos arredondados não ficarem pretos.
## No editor a Godot não deixa janela nativa transparente (o editor roda sem janelas "layered"): aí os
## cantos são recortados pela região da janela (mouse_passthrough_polygon, que no Windows também corta o
## desenho), no mesmo raio do painel. Fica arredondado, só sem a suavização da borda.
static func popup_transparente(w: Window) -> void:
	w.transparent_bg = true
	w.transparent = true
	if w.is_inside_tree() and w.is_embedded():
		return   # janela embutida no editor: desenhada na própria viewport, a transparência é de verdade
	var pode := bool(ProjectSettings.get_setting("display/window/per_pixel_transparency/allowed", false))
	if pode and not (Engine.is_editor_hint() or simular_editor):
		return
	var tipo := "TooltipPanel" if w.get_class() == "TooltipPanel" else ("PopupMenu" if w is PopupMenu else ("AcceptDialog" if w is AcceptDialog else "PopupPanel"))
	var sb = w.get_theme_stylebox("panel", tipo) if w.has_theme_stylebox_override("panel") else tema().get_stylebox("panel", tipo)
	var raio := RAIO
	if sb is StyleBoxFlat:
		raio = sb.corner_radius_top_left
		var liso: StyleBoxFlat = sb.duplicate()
		liso.anti_aliasing = false   # a borda suavizada clarearia sobre o fundo opaco da janela
		w.add_theme_stylebox_override("panel", liso)
	arredondar_janela(w, raio)


## Recorta a janela nativa num retângulo de cantos redondos (refeito a cada abrir e a cada novo tamanho).
static func arredondar_janela(w: Window, raio: float) -> void:
	w.set_meta("cm_raio", raio)
	if w.has_meta("cm_arredondada"):
		return
	w.set_meta("cm_arredondada", true)
	# Pelo id (não pela janela): um menu que se apaga ao fechar não deixa chamada pendurada num objeto livre.
	var refazer := _refazer_recorte.bind(w.get_instance_id())
	w.about_to_popup.connect(refazer.call_deferred)
	w.visibility_changed.connect(refazer.call_deferred)
	w.size_changed.connect(refazer.call_deferred)
	refazer.call_deferred()


static func _refazer_recorte(id: int) -> void:
	var w := instance_from_id(id) as Window
	if w and w.visible and not w.is_embedded():
		w.mouse_passthrough_polygon = retangulo_redondo(Vector2(w.size), float(w.get_meta("cm_raio", RAIO)))


## Contorno de um retângulo de cantos redondos (sentido horário, 8 passos por canto).
static func retangulo_redondo(tam: Vector2, raio: float) -> PackedVector2Array:
	var r := minf(raio, minf(tam.x, tam.y) * 0.5)
	var pts := PackedVector2Array()
	var cantos := [[Vector2(tam.x - r, r), -PI * 0.5], [Vector2(tam.x - r, tam.y - r), 0.0], [Vector2(r, tam.y - r), PI * 0.5], [Vector2(r, r), PI]]
	for c in cantos:
		for k in 9:
			var a: float = c[1] + PI * 0.5 * k / 8.0
			pts.append((c[0] as Vector2) + Vector2(cos(a), sin(a)) * r)
	return pts


## Janela de arquivos no padrão do construtor: lista compacta (sem as pastas grandes brancas), sem
## Favoritos/Recentes, ícones de pasta na cor do tema e os textos da Godot em português (o editor em
## inglês os deixaria em inglês). Os textos são refeitos a cada abrir: o modo troca o do botão OK.
static func dialogo_arquivo(d: FileDialog) -> void:
	d.display_mode = FileDialog.DISPLAY_LIST
	for f in [FileDialog.CUSTOMIZATION_FAVORITES, FileDialog.CUSTOMIZATION_RECENT]:
		d.set_customization_flag_enabled(f, false)
	d.add_theme_color_override("folder_icon_color", AZUL)
	d.add_theme_color_override("file_icon_color", TEXTO_2)
	d.mode_overrides_title = false
	d.about_to_popup.connect(func(): traduzir(d))


## Dicionário dos textos padrão da Godot que aparecem nas nossas janelas.
const TEXTOS_GODOT := {
	"Path:": "Pasta:", "Directories & Files:": "Pastas e arquivos:", "File:": "Arquivo:", "Filter:": "Filtro:",
	"Name:": "Nome:", "Open": "Abrir", "Save": "Salvar", "Cancel": "Cancelar", "OK": "OK",
	"Select Current Folder": "Escolher esta pasta", "Select This Folder": "Escolher esta pasta",
	"All Files (*.*)": "Todos os arquivos (*.*)", "All Files": "Todos os arquivos",
	"Go to previous folder.": "Pasta anterior", "Go to next folder.": "Próxima pasta",
	"Go to parent folder.": "Pasta de cima", "Refresh files.": "Atualizar", "Create a new folder.": "Nova pasta",
	"Toggle the visibility of hidden files.": "Mostrar arquivos ocultos",
	"View items as a grid of thumbnails.": "Ver em grade", "View items as a list.": "Ver em lista",
	"Toggle the visibility of the filter for file names.": "Filtrar por nome", "Sort files": "Ordenar",
	"Could not create folder.": "Não deu para criar a pasta.", "Invalid extension, or empty filename.": "Extensão inválida ou nome vazio.",
	"Create Folder": "Nova pasta", "Alert!": "Atenção",
}


static func traduzir(n: Node) -> void:
	if n is Label or n is Button:
		if TEXTOS_GODOT.has(n.text):
			n.text = TEXTOS_GODOT[n.text]
	if n is Control and TEXTOS_GODOT.has(n.tooltip_text):
		n.tooltip_text = TEXTOS_GODOT[n.tooltip_text]
	if n is Window and TEXTOS_GODOT.has(n.title):
		n.title = TEXTOS_GODOT[n.title]
	for f in n.get_children(true):
		traduzir(f)


## Diálogo curto (salvar preset, confirmar) com cara de painel: sem a barra de título do sistema, o
## título dentro, cantos redondos e o botão de cancelar ao lado.
static func dialogo_painel(d: AcceptDialog, titulo: String, conteudo: Control, cancelar := "Cancelar") -> void:
	d.borderless = true
	d.title = titulo
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(px(12)))
	var t := Label.new()
	t.text = titulo
	t.theme_type_variation = "Titulo"
	var forte := FontVariation.new()   # o título do diálogo maior e em negrito, acima do texto
	forte.base_font = fonte()
	forte.variation_embolden = 0.6
	t.add_theme_font_override("font", forte)
	t.add_theme_font_size_override("font_size", int(px(15)))
	v.add_child(t)
	v.add_child(conteudo)
	d.add_child(v)
	if cancelar != "":
		d.add_cancel_button(cancelar)
	d.about_to_popup.connect(func():
		traduzir(d)
		botoes_dialogo(d))
	popup_transparente(d)


## Botões de um diálogo com hierarquia: o OK cheio (principal), os outros com borda; um botão com a
## meta "perigo" (ex.: "Sair sem salvar") fica com o vermelho no hover.
static func botoes_dialogo(d: AcceptDialog) -> void:
	var ok := d.get_ok_button()
	for b in ok.get_parent().get_children():
		if b is Button:
			b.theme_type_variation = "BotaoPrimario" if b == ok else ("BotaoPerigo" if b.has_meta("perigo") else "BotaoBorda")
			b.custom_minimum_size.x = px(96.0)


## Linha escolhida de uma lista (explorador, árvores): fundo no destaque a 22% e uma barra de 2 px à
## esquerda, como a seleção do Outliner do Blender 4.
static func linha_selecionada(pad: Vector4 = Vector4(4, 2, 4, 2)) -> StyleBoxFlat:
	var s := caixa(Color(DESTAQUE, 0.22), Color(0, 0, 0, 0), 4, pad)
	s.border_color = DESTAQUE
	s.border_width_left = maxi(2, int(px(2)))
	_registrar(s, 0.22, 1.0)
	return s


## Uma caixa: fundo e borda no MESMO StyleBox, com o mesmo raio. A borda é a cor dela já composta
## sobre o fundo: uma borda translúcida (o branco a 8%) deixava ver o que está atrás pelo anel da
## borda, que só aparecia nas curvas, onde o antialias da borda e o do fundo se sobrepõem, e o canto
## parecia ter uma camada de trás com outro arredondamento ("furo"). Com a cor composta o anel é
## sólido e emenda no fundo sem fresta.
static func caixa(cor: Color, borda: Color = BORDA, raio: int = RAIO, pad: Vector4 = Vector4(10, 6, 10, 6)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.border_color = borda_sobre(cor, borda)
	s.set_border_width_all(maxi(1, floori(escala)) if borda.a > 0.0 else 0)
	s.set_corner_radius_all(int(px(raio)))
	s.corner_detail = 16
	s.content_margin_left = px(pad.x)
	s.content_margin_top = px(pad.y)
	s.content_margin_right = px(pad.z)
	s.content_margin_bottom = px(pad.w)
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.75
	var fa := cor.a if _e_acento(cor) else -1.0
	var ba := borda.a if (borda.a > 0.0 and _e_acento(borda)) else -1.0
	if fa >= 0.0 or ba >= 0.0:
		_registrar(s, fa, ba)
	return s


static func _e_acento(c: Color) -> bool:
	return absf(c.r - DESTAQUE.r) + absf(c.g - DESTAQUE.g) + absf(c.b - DESTAQUE.b) < 0.004


static func _registrar(s: StyleBoxFlat, fundo_a: float, borda_a: float) -> void:
	_tingidos.append([weakref(s), fundo_a, borda_a])


## Entra/sai da edição de malha: o acento desliza até o laranja (ou de volta ao azul) em `dur` s.
## `raiz` é a interface (a tela): ícones e cores de fonte no acento são retingidos junto.
static func animar_acento(edicao: bool, raiz: Node, dur: float = 0.15) -> void:
	var alvo := 1.0 if edicao else 0.0
	if raiz == null or not raiz.is_inside_tree() or dur <= 0.0:
		_parar_fade()
		definir_fator(alvo, raiz)
		return
	_fade = {"raiz": raiz, "de": fator_edicao, "alvo": alvo, "t": 0.0, "dur": dur}
	var arvore := raiz.get_tree()
	if not arvore.process_frame.is_connected(_passo_fade):
		arvore.process_frame.connect(_passo_fade)


## Um passo do fade por quadro. O passo é limitado a 1/30 s: um quadro lento (entrar na edição monta o
## overlay) não engole o fade inteiro, ele só fica um pouco mais longo.
static func _passo_fade() -> void:
	var raiz: Node = _fade.get("raiz")
	if raiz == null or not is_instance_valid(raiz) or not raiz.is_inside_tree():
		_parar_fade()
		return
	_fade["t"] = float(_fade["t"]) + minf(raiz.get_process_delta_time(), 1.0 / 30.0)
	var k := clampf(float(_fade["t"]) / float(_fade["dur"]), 0.0, 1.0)
	var suave := 0.5 - 0.5 * cos(k * PI)   # seno entra e sai
	definir_fator(lerpf(float(_fade["de"]), float(_fade["alvo"]), suave), raiz)
	if k >= 1.0:
		_parar_fade()


static func _parar_fade() -> void:
	var raiz: Node = _fade.get("raiz")
	_fade = {}
	if raiz != null and is_instance_valid(raiz) and raiz.is_inside_tree() and raiz.get_tree().process_frame.is_connected(_passo_fade):
		raiz.get_tree().process_frame.disconnect(_passo_fade)


## Acento no ponto `t` entre o azul (0) e o laranja (1).
static func definir_fator(t: float, raiz: Node = null) -> void:
	fator_edicao = clampf(t, 0.0, 1.0)
	var c := AZUL if fator_edicao <= 0.0 else (LARANJA if fator_edicao >= 1.0 else AZUL.lerp(LARANJA, fator_edicao))
	definir_acento(c, raiz)


## Troca o acento já: caixas registradas, cores do tema e, sob `raiz`, ícones (CMIcone.cor) e
## sobrescritas de cor de fonte que estavam no acento antigo.
static func definir_acento(c: Color, raiz: Node = null) -> void:

	c.a = 1.0
	if DESTAQUE == c:
		return
	DESTAQUE = c
	var vivos: Array = []
	for t in _tingidos:
		var s: StyleBoxFlat = t[0].get_ref()
		if s == null:
			continue
		vivos.append(t)
		# Sem o sinal "changed": ele faz o Theme avisar toda a interface (relayout de ~250 ms).
		# Só a cor muda, então basta redesenhar (o queue_redraw do _retingir).
		s.set_block_signals(true)
		if t[1] >= 0.0:
			s.bg_color = Color(c, t[1])
		if t[2] >= 0.0:
			s.border_color = borda_sobre(s.bg_color, Color(c, t[2]))
		s.set_block_signals(false)
	_tingidos = vivos
	if raiz:
		_retingir(raiz, c, c == AZUL or c == LARANJA)


const _FONTES := ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_pressed_color"]

## `final`: no último passo do fade também troca o cursor e a seleção de texto dos campos e a bolinha
## dos deslizantes (sobrescrita por controle: mexer no Theme relayouta a interface inteira).
static func _retingir(n: Node, novo: Color, final: bool = false) -> void:
	if n is Node3D:
		return   # a cena 3D tem cores próprias (seleção, eixos); e é a parte grande da árvore
	# No meio do fade só o que está à vista; o passo final passa por tudo (painéis e menus fechados).
	if not final and ((n is CanvasItem and not n.visible) or (n is Window and not n.visible)):
		return
	if final and n is LineEdit:
		n.add_theme_color_override("caret_color", novo)
		n.add_theme_color_override("selection_color", Color(novo, 0.35))
	if final and n is HSlider:
		n.add_theme_icon_override("grabber", _bolinha(novo.lightened(0.15)))
		n.add_theme_icon_override("grabber_highlight", _bolinha(novo.lightened(0.4)))
	if n is CanvasItem:
		if "cor" in n and n.get("cor") is Color:
			var k: Color = n.get("cor")
			if _no_acento(k):
				n.set("cor", Color(novo, k.a))
		if n is Control:
			for nome in _FONTES:
				if n.has_theme_color_override(nome):
					var f: Color = n.get_theme_color(nome)
					if _no_acento(f):
						n.add_theme_color_override(nome, Color(novo, f.a))
		(n as CanvasItem).queue_redraw()
	for f in n.get_children(true):   # com os filhos internos (o conteúdo dos PopupMenu)
		_retingir(f, novo, final)


## A cor está no caminho azul -> laranja (o acento em qualquer ponto do fade)? Assim um nó que
## ficou escondido no meio do fade e guardou um tom intermediário também é achado no passo final.
static func _no_acento(c: Color) -> bool:
	var a := Vector3(AZUL.r, AZUL.g, AZUL.b)
	var d := Vector3(LARANJA.r, LARANJA.g, LARANJA.b) - a
	var p := Vector3(c.r, c.g, c.b)
	var t := clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
	return p.distance_to(a + d * t) < 0.006


## A cor da borda composta sobre o fundo: opaca quando o fundo é opaco; sobre um fundo translúcido
## (realces, seleção) fica pelo menos tão opaca quanto ele, para o anel não ser mais vazado que o miolo.
static func borda_sobre(fundo: Color, borda: Color) -> Color:
	if borda.a <= 0.0 or borda.a >= 1.0:
		return borda
	return fundo.blend(borda) if fundo.a > 0.0 else borda


## Bolinha lisa (o pegador dos controles deslizantes).
static func _bolinha(cor: Color) -> Texture2D:
	var d := maxi(int(px(14.0)), 8)
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := Vector2(d, d) * 0.5 - Vector2(0.5, 0.5)
	for y in d:
		for x in d:
			var dist := Vector2(x, y).distance_to(c)
			var a := clampf(d * 0.5 - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(cor, a))
	return ImageTexture.create_from_image(img)


static func fonte() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Inter", "Segoe UI Variable Text", "Segoe UI", "Helvetica Neue", "Arial"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	# Glifos alinhados ao pixel: mais nítidos em tamanhos pequenos.
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.generate_mipmaps = false
	return f


static func tema() -> Theme:
	if _tema:
		return _tema
	var t := Theme.new()
	t.default_font = fonte()
	t.default_font_size = int(px(13))

	for tipo in ["Label", "Button", "OptionButton", "LineEdit", "CheckButton", "CheckBox", "PopupMenu", "MenuButton", "TooltipLabel"]:
		t.set_color("font_color", tipo, TEXTO)
	t.set_color("font_color", "TooltipLabel", TEXTO)
	t.set_font_size("font_size", "TooltipLabel", int(px(12)))
	t.set_stylebox("panel", "TooltipPanel", caixa(ELEVADO, BORDA_POPUP, 6, Vector4(8, 4, 8, 4)))

	t.set_stylebox("panel", "PanelContainer", caixa(PAINEL, BORDA, RAIO, Vector4(10, 10, 10, 10)))
	t.set_stylebox("panel", "Panel", caixa(PAINEL))

	# Botões: planos, ganham fundo ao passar o mouse.
	var vazio := caixa(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5))
	t.set_stylebox("normal", "Button", vazio)
	t.set_stylebox("hover", "Button", caixa(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))
	# Marcado: só o fundo azulado, sem borda clara.
	t.set_stylebox("pressed", "Button", caixa(Color(DESTAQUE, 0.24), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))
	t.set_stylebox("hover_pressed", "Button", caixa(Color(DESTAQUE, 0.30), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))
	t.set_stylebox("disabled", "Button", vazio)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(TEXTO_2, 0.5))
	t.set_color("icon_normal_color", "Button", TEXTO)

	# Variação: botão com borda (ações em painéis).
	t.set_type_variation("BotaoBorda", "Button")
	t.set_stylebox("normal", "BotaoBorda", caixa(CAMPO, BORDA, 6, Vector4(10, 5, 10, 5)))
	t.set_stylebox("hover", "BotaoBorda", caixa(ELEVADO, BORDA_FORTE, 6, Vector4(10, 5, 10, 5)))
	t.set_stylebox("pressed", "BotaoBorda", caixa(Color(DESTAQUE, 0.25), Color(DESTAQUE, 0.6), 6, Vector4(10, 5, 10, 5)))

	t.set_type_variation("BotaoPerigo", "Button")
	t.set_stylebox("normal", "BotaoPerigo", caixa(CAMPO, BORDA, 6, Vector4(10, 5, 10, 5)))
	t.set_stylebox("hover", "BotaoPerigo", caixa(Color(PERIGO, 0.18), Color(PERIGO, 0.5), 6, Vector4(10, 5, 10, 5)))
	t.set_color("font_hover_color", "BotaoPerigo", PERIGO.lightened(0.3))

	# Variação: a ação principal de um diálogo (cheia, no azul do app).
	t.set_type_variation("BotaoPrimario", "Button")
	t.set_stylebox("normal", "BotaoPrimario", caixa(AZUL, Color(0, 0, 0, 0), 6, Vector4(14, 5, 14, 5)))
	t.set_stylebox("hover", "BotaoPrimario", caixa(AZUL.lightened(0.12), Color(0, 0, 0, 0), 6, Vector4(14, 5, 14, 5)))
	t.set_stylebox("pressed", "BotaoPrimario", caixa(AZUL.darkened(0.12), Color(0, 0, 0, 0), 6, Vector4(14, 5, 14, 5)))
	t.set_stylebox("focus", "BotaoPrimario", StyleBoxEmpty.new())
	for nome in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(nome, "BotaoPrimario", Color("10161f"))

	# Campos.
	var campo := caixa(CAMPO, BORDA, 6, Vector4(8, 4, 8, 4))
	var campo_foco := caixa(CAMPO, Color(DESTAQUE, 0.7), 6, Vector4(8, 4, 8, 4))
	t.set_stylebox("normal", "LineEdit", campo)
	t.set_stylebox("focus", "LineEdit", campo_foco)
	t.set_stylebox("read_only", "LineEdit", campo)
	t.set_color("caret_color", "LineEdit", DESTAQUE)
	t.set_color("selection_color", "LineEdit", Color(DESTAQUE, 0.35))
	t.set_color("font_placeholder_color", "LineEdit", Color(TEXTO_2, 0.7))

	t.set_stylebox("normal", "OptionButton", campo)
	t.set_stylebox("hover", "OptionButton", caixa(ELEVADO, BORDA_FORTE, 6, Vector4(8, 4, 8, 4)))
	t.set_stylebox("pressed", "OptionButton", campo_foco)
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	t.set_color("font_hover_color", "OptionButton", Color.WHITE)

	t.set_stylebox("normal", "MenuButton", vazio)
	t.set_stylebox("hover", "MenuButton", caixa(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))
	t.set_stylebox("pressed", "MenuButton", caixa(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))

	# Menus.
	t.set_stylebox("panel", "PopupMenu", caixa(ELEVADO, BORDA_POPUP, RAIO, Vector4(4, 4, 4, 4)))
	t.set_stylebox("hover", "PopupMenu", caixa(Color(DESTAQUE, 0.22), Color(0, 0, 0, 0), 5, Vector4(6, 3, 6, 3)))
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color(TEXTO_2, 0.5))
	t.set_color("font_separator_color", "PopupMenu", TEXTO_2)
	t.set_constant("v_separation", "PopupMenu", int(px(6)))
	t.set_constant("item_start_padding", "PopupMenu", int(px(10)))
	t.set_constant("item_end_padding", "PopupMenu", int(px(12)))
	t.set_constant("h_separation", "PopupMenu", int(px(12)))
	t.set_color("font_accelerator_color", "PopupMenu", TEXTO_2)
	var sep := StyleBoxLine.new()
	sep.color = BORDA
	sep.thickness = 1
	t.set_stylebox("separator", "PopupMenu", sep)
	t.set_stylebox("labeled_separator_left", "PopupMenu", sep)
	t.set_stylebox("labeled_separator_right", "PopupMenu", sep)
	t.set_stylebox("panel", "PopupPanel", caixa(ELEVADO, BORDA_POPUP, RAIO, Vector4(8, 8, 8, 8)))

	# Diálogos (salvar preset, abrir/salvar mapa): mesmo fundo escuro e cantos dos painéis, em vez do
	# cinza claro padrão da Godot. Listas e árvores dos diálogos também.
	var fundo_dialogo := caixa(PAINEL, BORDA_POPUP, RAIO + 2, Vector4(16, 14, 16, 14))
	for tipo in ["AcceptDialog", "ConfirmationDialog", "FileDialog", "Window"]:
		t.set_stylebox("panel", tipo, fundo_dialogo)
		t.set_stylebox("embedded_border", tipo, fundo_dialogo)
		t.set_stylebox("embedded_unfocused_border", tipo, fundo_dialogo)
	var lista_fundo := caixa(CAMPO, BORDA, 6, Vector4(6, 6, 6, 6))
	var sel := linha_selecionada()
	var pairar := caixa(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 4, Vector4(4, 2, 4, 2))
	t.set_stylebox("panel", "Tree", lista_fundo)
	t.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	# Botão de cor (Cor do seletor de materiais): moldura de campo, a amostra 3 px para dentro.
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var c := caixa(CAMPO if st != "hover" else ELEVADO, BORDA_FORTE if st == "hover" else BORDA, 6, Vector4(3, 3, 3, 3))
		if st == "focus":
			c = caixa(Color(0, 0, 0, 0), Color(DESTAQUE, 0.6), 6, Vector4(3, 3, 3, 3))
		t.set_stylebox(st, "ColorPickerButton", c)
	t.set_color("guide_color", "ItemList", Color(0, 0, 0, 0))   # sem as linhas entre os itens (janela de arquivos)
	for tipo in ["ItemList", "Tree"]:
		t.set_color("font_color", tipo, TEXTO)
		t.set_color("font_selected_color", tipo, Color.WHITE)
		t.set_color("font_hovered_color", tipo, Color.WHITE)
	t.set_stylebox("selected", "Tree", sel)
	t.set_stylebox("selected_focus", "Tree", sel)
	t.set_stylebox("hovered", "Tree", pairar)
	t.set_stylebox("cursor", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "Tree", StyleBoxEmpty.new())

	# Separadores.
	var linha := StyleBoxLine.new()
	linha.color = BORDA
	linha.thickness = 1
	t.set_stylebox("separator", "HSeparator", linha)
	var linha_v := StyleBoxLine.new()
	linha_v.color = BORDA
	linha_v.thickness = 1
	linha_v.vertical = true
	t.set_stylebox("separator", "VSeparator", linha_v)
	t.set_constant("separation", "HSeparator", int(px(9)))
	t.set_constant("separation", "VSeparator", int(px(9)))

	# Rótulos secundários.
	t.set_type_variation("Secundario", "Label")
	t.set_color("font_color", "Secundario", TEXTO_2)
	t.set_font_size("font_size", "Secundario", int(px(12)))
	t.set_type_variation("Titulo", "Label")
	t.set_color("font_color", "Titulo", TEXTO)
	t.set_font_size("font_size", "Titulo", int(px(13)))

	# Rolagem fina.
	var trilho := StyleBoxEmpty.new()
	var pega := caixa(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 3, Vector4(3, 3, 3, 3))
	var pega_h := caixa(Color(1, 1, 1, 0.22), Color(0, 0, 0, 0), 3, Vector4(3, 3, 3, 3))
	for tipo in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", tipo, trilho)
		t.set_stylebox("grabber", tipo, pega)
		t.set_stylebox("grabber_highlight", tipo, pega_h)
		t.set_stylebox("grabber_pressed", tipo, pega_h)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	# Controles deslizantes: trilho_sl fino, parte cheia no destaque e uma bolinha.
	var trilho_sl := caixa(CAMPO, Color(0, 0, 0, 0), 3, Vector4(0, 2, 0, 2))
	trilho_sl.content_margin_top = px(2)
	trilho_sl.content_margin_bottom = px(2)
	var cheio_sl := caixa(Color(DESTAQUE, 0.85), Color(0, 0, 0, 0), 3, Vector4(0, 2, 0, 2))
	cheio_sl.content_margin_top = px(2)
	cheio_sl.content_margin_bottom = px(2)
	for tipo in ["HSlider"]:
		t.set_stylebox("slider", tipo, trilho_sl)
		t.set_stylebox("grabber_area", tipo, cheio_sl)
		t.set_stylebox("grabber_area_highlight", tipo, cheio_sl)
		t.set_icon("grabber", tipo, _bolinha(DESTAQUE.lightened(0.15)))
		t.set_icon("grabber_highlight", tipo, _bolinha(DESTAQUE.lightened(0.4)))
		t.set_icon("grabber_disabled", tipo, _bolinha(TEXTO_2))
		t.set_constant("center_grabber", tipo, 0)

	# Caixas de seleção como interruptores discretos.
	t.set_color("font_color", "CheckButton", TEXTO)
	t.set_stylebox("normal", "CheckButton", vazio)
	t.set_stylebox("hover", "CheckButton", caixa(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))
	t.set_stylebox("pressed", "CheckButton", vazio)
	t.set_stylebox("hover_pressed", "CheckButton", caixa(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 6, Vector4(8, 5, 8, 5)))
	t.set_stylebox("focus", "CheckButton", StyleBoxEmpty.new())

	t.set_stylebox("panel", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("hovered", "ItemList", caixa(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 6))
	t.set_stylebox("selected", "ItemList", caixa(Color(DESTAQUE, 0.22), Color(DESTAQUE, 0.5), 6))
	t.set_stylebox("selected_focus", "ItemList", caixa(Color(DESTAQUE, 0.22), Color(DESTAQUE, 0.5), 6))
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_font_size("font_size", "ItemList", int(px(12)))
	# SpinBox: setas com respiro, sem encostar no campo vizinho.
	t.set_constant("field_and_buttons_separation", "SpinBox", int(px(2)))
	t.set_constant("buttons_width", "SpinBox", int(px(14)))
	_tema = t
	return t


## Esmaece e aproxima um painel ao abrir; o contrário ao fechar.
static func animar_painel(c: Control, abrir: bool) -> void:
	if c.has_meta("_cm_tw"):
		var antigo = c.get_meta("_cm_tw")
		if antigo is Tween and antigo.is_valid():
			antigo.kill()
	c.pivot_offset = c.size * 0.5
	if abrir:
		if not c.visible:
			c.modulate.a = 0.0
			c.scale = Vector2(0.97, 0.97)
			c.visible = true
		var tw := c.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "modulate:a", 1.0, DURACAO)
		tw.tween_property(c, "scale", Vector2.ONE, DURACAO)
		c.set_meta("_cm_tw", tw)
	else:
		if not c.visible:
			return
		var tw := c.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(c, "modulate:a", 0.0, DURACAO * 0.8)
		tw.tween_property(c, "scale", Vector2(0.97, 0.97), DURACAO * 0.8)
		tw.chain().tween_callback(func():
			c.visible = false
			c.modulate.a = 1.0
			c.scale = Vector2.ONE)
		c.set_meta("_cm_tw", tw)
