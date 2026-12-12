@tool
class_name CMRoda
extends Control
## Roda de opções (pie menu, como no Blender): segurar a tecla abre a roda no ponto, apontar destaca
## a fatia e soltar escolhe. Uma fatia com `sub` troca a roda pelos itens dela; aí a roda fica parada
## ("fixa"): clique escolhe, clique direito favorita, Esc volta.
##
## Independe do mouse: `apontar(dir)` recebe a direção a partir do centro (em px). Com `usar_mouse`
## ligado a roda segue o mouse sozinha; para um analógico de controle, desligue e mande
## `apontar(eixo * raio_px())` a cada quadro, e `soltar()` / `voltar()` nos botões.
##
## Itens: {"id", "nome", "icone", "sub": Array (opcional), "fav": bool, "marcado": bool, "vazio": bool}.
## Fatia 0 em cima, as outras no sentido do relógio.

signal escolhido(id: String)
signal favoritar(id: String)
signal fatia_mudou(i: int)
signal entrou(nome: String)
signal fechada(cancelada: bool)

const RAIO := 104.0          # distância mínima do centro aos itens (px a 100%); cresce com o nº de itens
const RAIO_ITEM := 27.0      # raio do disco de cada item
const RAIO_ITEM_MINIATURA := 38.0   # disco maior quando a roda mostra miniaturas (presets, modelos)
const ZONA_MORTA := 24.0     # perto do centro não escolhe nada
const ICONE := 28.0
const DURACAO := 0.11        # abrir: pop com leve overshoot (escala 0,85 -> 1) e fade
const DURACAO_FECHAR := 0.08
const CASCATA := 0.012       # atraso entre fatias ao abrir (leque); a direção vale desde o 1º quadro
const ENTRADA := 0.08        # quanto cada fatia leva para entrar
const SAIDA_HOVER := 4.0     # px que o disco da fatia apontada anda para fora
const ESC_HOVER := 1.1       # quanto o disco apontado cresce (cabe entre o anel dos itens e o de fora)
const FOLGA_ANEL := 5.0      # px entre o disco apontado (já crescido) e o arco indicador de fora
const ROTULO_MAX := 116.0    # largura máxima de um rótulo (px a 100%): o resto vira "…"
const COR_FUNDO := Color(0.12, 0.13, 0.15, 0.8)
const COR_ITEM := Color("34373d")
## Realce da fatia: o acento do tema clareado (azul pastel no modo objeto, laranja pastel na edição).
static func cor_realce() -> Color:
	return CMTema.DESTAQUE.lerp(Color.WHITE, 0.45)


static func cor_realce_texto() -> Color:
	return CMTema.DESTAQUE.darkened(0.78)
const COR_FAV := Color("ffd98a")

var itens: Array = []
var titulo := ""
var centro := Vector2.ZERO
var atual := -1
var usar_mouse := true
var fixa := false
var _pilha: Array = []
var _icones: Array = []
var _esc := PackedFloat32Array()
var _anim := 0.0
var _fechando := false
var _tw: Tween
var _t := 0.0                # tempo desde que a roda (ou a categoria) abriu
var _saida := PackedFloat32Array()
var _ind_ang := 0.0          # o indicador desliza entre as fatias (ângulo suavizado)
var _ind_a := 0.0
var _escolhida := -1         # ao confirmar: a fatia que pulsa enquanto o resto some
var _cancelada := false
## Miniaturas renderizadas (as da Biblioteca): um item com "miniatura" (caminho da biblioteca) mostra a
## imagem no disco em vez do ícone. Sem `miniaturas` (ou sem imagem), fica o ícone.
var miniaturas: CMMiniaturas
var _texs := {}              # caminho -> Texture2D (ou null: não deu para renderizar)
var _raio := RAIO            # da roda aberta: cresce com o nº de itens, para os discos não se tocarem
var _r_item := RAIO_ITEM


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func aberta() -> bool:
	return visible and not _fechando


func raio_px() -> float:
	return CMTema.px(_raio)


## Raio do disco de cada item (px), sem o crescimento do hover.
func raio_item_px() -> float:
	return CMTema.px(_r_item)


## Raio do arco indicador de fora: depois do disco apontado já crescido e afastado (nunca o cobre).
func raio_anel_px() -> float:
	return raio_px() + raio_item_px() * ESC_HOVER + CMTema.px(SAIDA_HOVER + FOLGA_ANEL)


## Raio do fundo escuro da roda (o arco indicador fica dentro dele).
func raio_fundo_px() -> float:
	return raio_anel_px() + CMTema.px(7.0)


## Abre a roda com `p_itens` centrada em `pos` (coordenadas deste Control).
func abrir(p_itens: Array, p_titulo: String, pos: Vector2) -> void:
	_pilha.clear()
	fixa = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fechando = false
	_escolhida = -1
	_ind_a = 0.0
	centro = pos
	_montar(p_itens, p_titulo)
	visible = true
	_anim = 0.0
	_animar(1.0)


func _montar(p_itens: Array, p_titulo: String) -> void:
	itens = p_itens
	titulo = p_titulo
	atual = -1
	_t = 0.0
	for ic in _icones:
		ic.queue_free()
	_icones.clear()
	_esc.resize(itens.size())
	_esc.fill(1.0)
	_saida.resize(itens.size())
	_saida.fill(0.0)
	var com_miniatura := false
	for it in itens:
		var ic := CMIcone.new(str(it.get("icone", "mais")), ICONE)
		ic.size = ic.custom_minimum_size
		add_child(ic)
		_icones.append(ic)
		if it.has("miniatura") and miniaturas:
			com_miniatura = true
			_pedir_miniatura(str(it["miniatura"]))
	# Tamanho da roda: disco maior com miniaturas, e o raio cresce até os discos apontados (crescidos)
	# não encostarem nos vizinhos.
	_r_item = RAIO_ITEM_MINIATURA if com_miniatura else RAIO_ITEM
	var n := maxi(itens.size(), 1)
	var corda := 2.0 * _r_item * ESC_HOVER + 12.0
	_raio = maxf(RAIO, corda / (2.0 * sin(PI / n)) if n > 1 else RAIO)
	# A roda inteira, com os rótulos de fora, cabe na tela.
	var m: float = raio_fundo_px() + CMTema.px(40.0)
	centro = Vector2(clampf(centro.x, m, maxf(m, size.x - m)), clampf(centro.y, m, maxf(m, size.y - m)))
	_posicionar()
	queue_redraw()


func _pedir_miniatura(caminho: String) -> void:
	if _texs.has(caminho):
		return
	miniaturas.pedir(caminho, func(t):
		_texs[caminho] = t
		if is_instance_valid(self):
			queue_redraw())


## A miniatura pronta de um item, ou null (sem miniatura, ainda renderizando ou não deu).
func _tex(it: Dictionary) -> Texture2D:
	return _texs.get(str(it.get("miniatura", "")), null) if it.has("miniatura") else null


func _animar(alvo: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	if alvo > 0.0:
		_tw.tween_property(self, "_anim", alvo, DURACAO).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_tw.tween_property(self, "_anim", 0.0, DURACAO_FECHAR).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if alvo == 0.0:
		_tw.tween_callback(func():
			visible = false
			_fechando = false)


## Direção a partir do centro, em px: escolhe a fatia (ou nenhuma, perto do centro).
func apontar(dir: Vector2) -> void:
	var i := -1
	var n := itens.size()
	if n > 0 and dir.length() >= CMTema.px(ZONA_MORTA):
		var ang := fposmod(atan2(dir.x, -dir.y), TAU)   # 0 = em cima, sentido do relógio
		i = int(round(ang / (TAU / n))) % n
		if itens[i].get("vazio", false):
			i = -1
	if i != atual:
		atual = i
		if i >= 0:
			if _ind_a < 0.05:
				_ind_ang = _ang_fatia(i)   # o indicador nasce na fatia; depois desliza
			fatia_mudou.emit(i)
		queue_redraw()


## A tecla foi solta: escolhe a fatia destacada, entra na categoria ou cancela (no centro).
func soltar() -> void:
	if atual < 0:
		fechar(true)
		return
	ativar(atual)


func ativar(i: int) -> void:
	if i < 0 or i >= itens.size() or itens[i].get("vazio", false):
		return
	var it: Dictionary = itens[i]
	if it.has("sub"):
		_pilha.append([itens, titulo])
		_montar(it["sub"], str(it["nome"]))
		fixa = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		_ind_a = 0.0
		_anim = 0.5
		_animar(1.0)
		entrou.emit(str(it["nome"]))
		return
	_escolhida = i
	escolhido.emit(str(it["id"]))
	fechar(false)


## Esc: volta à roda anterior; na primeira, fecha.
func voltar() -> void:
	if _pilha.is_empty():
		fechar(true)
		return
	var p: Array = _pilha.pop_back()
	_montar(p[0], p[1])


func fechar(cancelada: bool) -> void:
	if not visible or _fechando:
		return
	_fechando = true
	_cancelada = cancelada
	if cancelada:
		_escolhida = -1
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fixa = false
	_animar(0.0)
	fechada.emit(cancelada)


## Liga ou desliga a estrela de um item (os da roda aberta e os das rodas de trás).
func marcar_favorito(id: String, fav: bool) -> void:
	for lista in [itens] + _pilha.map(func(p): return p[0]):
		for it in lista:
			if str(it.get("id", "")) == id:
				it["fav"] = fav
	queue_redraw()


func _ang_fatia(i: int) -> float:
	return TAU * i / maxf(itens.size(), 1) - PI * 0.5


## Entrada da fatia i (0..1): em cascata curta, como um leque.
func _entrada(i: int) -> float:
	if _fechando:
		return 1.0
	var k := clampf((_t - i * CASCATA) / ENTRADA, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0)


## Quanto a fatia i aparece agora (fade de abrir/fechar e a cascata).
func _alfa(i: int) -> float:
	var a := clampf(_anim, 0.0, 1.0) * _entrada(i)
	if _fechando and i == _escolhida:
		a = 1.0 if _anim > 0.25 else _anim * 4.0
	return a


## Posição de desenho: gira e afasta do centro ao entrar (leque) e anda para fora no hover.
func _pos_item(i: int) -> Vector2:
	var e := _entrada(i)
	var ang := _ang_fatia(i) - (1.0 - e) * 0.35
	var rr := raio_px() * lerpf(0.72, 1.0, e)
	if i < _saida.size():
		rr += _saida[i]
	if _fechando and not _cancelada and i != _escolhida:
		rr *= lerpf(0.8, 1.0, clampf(_anim, 0.0, 1.0))
	return centro + Vector2(cos(ang), sin(ang)) * rr


func _posicionar() -> void:
	for i in _icones.size():
		var ic: CMIcone = _icones[i]
		var s := _esc[i] if i < _esc.size() else 1.0
		ic.scale = Vector2(s, s)
		ic.pivot_offset = ic.size * 0.5
		ic.position = _pos_item(i) - ic.size * 0.5
		var vazio: bool = itens[i].get("vazio", false)
		ic.cor = cor_realce_texto() if i == atual else (CMTema.TEXTO_2 if vazio else CMTema.TEXTO)
		ic.modulate.a = _alfa(i) * (0.45 if vazio else 1.0)
		ic.visible = _tex(itens[i]) == null   # com a miniatura pronta, a imagem fica no lugar do ícone


func _process(dt: float) -> void:
	if not visible:
		return
	if usar_mouse and not _fechando:
		apontar(get_local_mouse_position() - centro)
	_t += dt
	var k := minf(1.0, dt * 22.0)
	for i in _esc.size():
		var alvo := ESC_HOVER if i == atual else 1.0
		if _fechando and i == _escolhida:
			# Pulso curto da escolhida: cresce e volta enquanto o resto some (sem passar do anel de fora).
			alvo = ESC_HOVER + 0.08 * sin(PI * clampf(1.0 - _anim, 0.0, 1.0))
			_esc[i] = alvo
		else:
			_esc[i] = lerpf(_esc[i], alvo, k)
		_saida[i] = lerpf(_saida[i], CMTema.px(SAIDA_HOVER) if i == atual else 0.0, k)
	if atual >= 0:
		_ind_ang = lerp_angle(_ind_ang, _ang_fatia(atual), minf(1.0, dt * 26.0))
	_ind_a = lerpf(_ind_a, 1.0 if atual >= 0 and not _fechando else 0.0, minf(1.0, dt * 24.0))
	pivot_offset = centro
	# Abrir: pop 0,85 -> 1 com overshoot (TRANS_BACK no _anim). Cancelar: tudo encolhe junto.
	# Confirmar: a roda fica e só as outras fatias encolhem e somem.
	var esc_g := lerpf(0.85, 1.0, _anim)
	if _fechando and not _cancelada:
		esc_g = 1.0
	scale = Vector2.ONE * esc_g
	_posicionar()
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if not fixa or not (e is InputEventMouseButton) or not e.pressed:
		return
	if e.button_index == MOUSE_BUTTON_LEFT:
		if atual >= 0:
			ativar(atual)
		else:
			voltar()
	elif e.button_index == MOUSE_BUTTON_RIGHT:
		if atual >= 0 and not itens[atual].has("sub"):
			favoritar.emit(str(itens[atual]["id"]))
		else:
			voltar()   # fora de um item: botão direito = Esc
	accept_event()


func _draw() -> void:
	if itens.is_empty():
		return
	var a := clampf(_anim, 0.0, 1.0)
	var fonte := _fonte()
	var tam_f := int(CMTema.px(12.0))
	var n := itens.size()
	draw_circle(centro, raio_fundo_px(), Color(COR_FUNDO, COR_FUNDO.a * a), true, -1.0, true)
	draw_arc(centro, raio_px(), 0.0, TAU, 96, Color(1, 1, 1, 0.06 * a), CMTema.px(1.0), true)
	# Indicador: arco pastel no anel de fora e traço do centro, deslizando suave entre as fatias. O anel
	# fica além do disco apontado já crescido: o destaque nunca passa por cima dele.
	if _ind_a > 0.02:
		var passo := TAU / n
		var a0 := _ind_ang - passo * 0.5
		var ai := _ind_a * a
		draw_arc(centro, raio_anel_px(), a0 + 0.04, a0 + passo - 0.04, 24, Color(cor_realce(), 0.9 * ai), CMTema.px(3.0), true)
		var d := Vector2.from_angle(_ind_ang)
		draw_line(centro + d * CMTema.px(14.0), centro + d * CMTema.px(30.0), Color(cor_realce(), ai), CMTema.px(2.0), true)
	# 1ª passada: os discos (com a miniatura, se houver).
	for i in n:
		var it: Dictionary = itens[i]
		var ai := _alfa(i)
		if ai <= 0.01:
			continue
		var p := _pos_item(i)
		var r: float = raio_item_px() * (_esc[i] if i < _esc.size() else 1.0)
		var vazio: bool = it.get("vazio", false)
		var cor := cor_realce() if i == atual or (_fechando and i == _escolhida) else COR_ITEM
		draw_circle(p, r, Color(cor, (0.4 if vazio else 1.0) * ai), true, -1.0, true)
		var tex := _tex(it)
		if tex:
			var lado := r * 1.62
			draw_texture_rect(tex, Rect2(p - Vector2(lado, lado) * 0.5, Vector2(lado, lado)), false, Color(1, 1, 1, ai))
		if it.get("marcado", false):
			draw_arc(p, r + CMTema.px(3.0), 0.0, TAU, 40, Color(cor_realce(), 0.8 * ai), CMTema.px(1.5), true)
		if it.has("sub"):
			# Categoria: três pontinhos embaixo do ícone.
			for k in 3:
				draw_circle(p + Vector2((k - 1) * CMTema.px(4.0), r * 0.62), CMTema.px(1.3), Color(cor_realce_texto() if i == atual else CMTema.TEXTO_2, ai), true, -1.0, true)
		if it.get("fav", false):
			_estrela(p + Vector2(r * 0.72, -r * 0.72), CMTema.px(5.0), Color(COR_FAV, ai))
	# 2ª passada: os rótulos, por cima de tudo. Cada um fica do lado de fora da roda, na direção da sua
	# fatia (à direita alinhado à esquerda, à esquerda alinhado à direita, em cima e embaixo centrado),
	# numa pastilha do fundo: não cai em cima de outro disco nem de outro rótulo, e lê em cena clara.
	var max_w: float = CMTema.px(ROTULO_MAX)
	var asc := fonte.get_ascent(tam_f)
	var alt := fonte.get_height(tam_f)
	var pad := Vector2(CMTema.px(6.0), CMTema.px(2.0))
	for i in n:
		var it: Dictionary = itens[i]
		var ai := _alfa(i)
		if ai <= 0.01:
			continue
		var nome := _cortar(str(it.get("nome", "")), fonte, tam_f, max_w)
		var w := fonte.get_string_size(nome, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_f).x
		var sb := _caixa_fora((_pos_item(i) - centro).normalized(), Vector2(w, alt) + pad * 2.0)
		var canto := sb.position
		var vazio: bool = it.get("vazio", false)
		var at := ai * (0.6 if vazio else 1.0)
		draw_rect(sb, Color(COR_FUNDO, 0.88 * at), true, -1.0, true)
		if i == atual:
			draw_rect(sb, Color(cor_realce(), 0.85 * at), false, CMTema.px(1.0), true)
		var cor_t := CMTema.TEXTO if i == atual else CMTema.TEXTO_2
		draw_string(fonte, canto + pad + Vector2(0, asc), nome, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_f, Color(cor_t, at))
	# Centro: o título da roda.
	draw_circle(centro, CMTema.px(10.0), Color(COR_ITEM, a), true, -1.0, true)
	var wt := fonte.get_string_size(titulo, HORIZONTAL_ALIGNMENT_CENTER, -1, tam_f).x
	draw_string_outline(fonte, centro + Vector2(-wt * 0.5, -CMTema.px(16.0)), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_f, int(CMTema.px(3.0)), Color(COR_FUNDO, 0.85 * a))
	draw_string(fonte, centro + Vector2(-wt * 0.5, -CMTema.px(16.0)), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_f, Color(CMTema.TEXTO_2, a))


## O nome cabendo em `max_w` px: o que sobra vira "…".
func _cortar(nome: String, fonte: Font, tam: int, max_w: float) -> String:
	if fonte.get_string_size(nome, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x <= max_w:
		return nome
	var s := nome
	while s.length() > 1 and fonte.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x > max_w:
		s = s.substr(0, s.length() - 1)
	return s.strip_edges() + "…"


## Retângulo do rótulo do item i (para o teste conferir que nenhum se sobrepõe).
func caixa_rotulo(i: int) -> Rect2:
	var fonte := _fonte()
	var tam_f := int(CMTema.px(12.0))
	var nome := _cortar(str(itens[i].get("nome", "")), fonte, tam_f, CMTema.px(ROTULO_MAX))
	var w := fonte.get_string_size(nome, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_f).x
	var pad := Vector2(CMTema.px(6.0), CMTema.px(2.0))
	return _caixa_fora(Vector2.from_angle(_ang_fatia(i)), Vector2(w, fonte.get_height(tam_f)) + pad * 2.0)


## Caixa de tamanho `caixa` na direção `dir`, o mais perto da roda sem entrar no fundo dela: o ponto
## da caixa mais perto do centro fica a uma folga do círculo de fundo (vale também nas diagonais).
func _caixa_fora(dir: Vector2, caixa: Vector2) -> Rect2:
	var minimo: float = raio_fundo_px() + CMTema.px(5.0)
	var t := minimo
	var r := Rect2(centro + dir * t - caixa * 0.5, caixa)
	for k in 40:
		var perto := Vector2(clampf(centro.x, r.position.x, r.end.x), clampf(centro.y, r.position.y, r.end.y))
		if perto.distance_to(centro) >= minimo:
			break
		t += CMTema.px(2.0)
		r = Rect2(centro + dir * t - caixa * 0.5, caixa)
	return r


## A fonte do tema, guardada (CMTema.fonte() cria uma nova a cada chamada: desenhar com ela a cada
## quadro deixava os glifos em branco, sem tempo de rasterizar).
var _f: Font
func _fonte() -> Font:
	if _f == null:
		_f = get_theme_default_font() if has_theme_font("font", "Label") == false else get_theme_font("font", "Label")
		if _f == null:
			_f = CMTema.fonte()
	return _f


func _estrela(c: Vector2, r: float, cor: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var ang := -PI * 0.5 + TAU * k / 10.0
		pts.append(c + Vector2(cos(ang), sin(ang)) * (r if k % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, cor)
