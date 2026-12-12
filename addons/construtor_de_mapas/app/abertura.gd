class_name CMAbertura
extends Control
## Apresentação do programa ao abrir: o mesmo fundo low poly e a gema da tela de carregamento (boot splash),
## que ganha um brilho enquanto o nome e o subtítulo sobem; depois tudo some e o editor aparece.
## Qualquer tecla ou clique pula. O boot splash (publico/marca/splash.png) é este mesmo quadro parado,
## gerado por scripts/gerar_splash.gd: a troca do carregamento para a abertura não tem salto.

signal terminou

const FUNDO_A := Color("181d27")
const FUNDO_B := Color("26344b")
const TEXTO := Color("eef3f8")
const SUAVE := Color("9fb4c8")
const AZUL := Color("3f8fd0")
const LARANJA := Color("f2a25c")
const CLARO := Color("7cc0ef")
## Centro da gema e raio, em fração da altura da janela (vale para o splash também).
const CENTRO := Vector2(0.5, 0.42)
const RAIO := 0.15

var sons: Node   # CMSons da tela, para o "confirmar" quando o nome entra
var _vp: SubViewport
var _gema: Gema
var _quadro: TextureRect
var _nome: Label
var _sub: Label
var _preparando: Label
var _saindo := false
## Falso enquanto o aquecimento (CMAquecimento) roda por trás: a abertura só sai depois dele.
var pronto := true
var _quer_sair := false
var _quer_sair_dur := 0.45
var _tempos: Array[SceneTreeTimer] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# A gema em 2× com MSAA, reduzida com filtro linear: bordas lisas como no logotipo.
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.msaa_2d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_gema = Gema.new()
	_vp.add_child(_gema)
	_quadro = TextureRect.new()
	_quadro.texture = _vp.get_texture()
	_quadro.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_quadro.stretch_mode = TextureRect.STRETCH_SCALE
	_quadro.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_quadro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quadro)
	_nome = _rotulo("Pentagon Builder", 700, TEXTO)
	_sub = _rotulo("Editor de mapas", 400, SUAVE)
	# Só aparece se o aquecimento demorar (na primeira abertura, enquanto os shaders compilam).
	_preparando = _rotulo("Preparando o editor (só na primeira vez)…", 400, Color(SUAVE, 0.75))
	resized.connect(_posicionar)


static func fonte(peso: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI Variable Display", "Segoe UI", "Noto Sans", "Arial"])
	f.font_weight = peso
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


func _rotulo(t: String, peso: int, cor: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.label_settings = LabelSettings.new()
	l.label_settings.font = fonte(peso)
	l.label_settings.font_color = cor
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	add_child(l)
	return l


func _posicionar() -> void:
	var h := size.y
	var raio := h * RAIO
	var lado := ceili(raio * 2.2)
	_vp.size = Vector2i(lado * 2, lado * 2)
	_gema.centro = Vector2(lado, lado)
	_gema.raio = raio * 2.0
	_gema.queue_redraw()
	var c := size * Vector2(CENTRO.x, 0) + Vector2(0, h * CENTRO.y)
	_quadro.position = c - Vector2(lado, lado) * 0.5
	_quadro.size = Vector2(lado, lado)
	_nome.label_settings.font_size = maxi(18, roundi(h * 0.072))
	_sub.label_settings.font_size = maxi(12, roundi(h * 0.028))
	_nome.position = Vector2(0, c.y + raio * 1.08)
	_nome.size = Vector2(size.x, h * 0.11)
	_sub.position = Vector2(0, _nome.position.y + h * 0.1)
	_sub.size = Vector2(size.x, h * 0.05)
	_preparando.label_settings.font_size = maxi(11, roundi(h * 0.017))
	_preparando.position = Vector2(0, h * 0.9)
	_preparando.size = Vector2(size.x, h * 0.04)
	queue_redraw()


func _draw() -> void:
	desenhar_fundo(self, Rect2(Vector2.ZERO, size))


static func desenhar_fundo(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, FUNDO_A)
	CMArteLowPoly.grade(ci, r, 16, 9, func(uv: Vector2) -> Color:
		var d := (uv - Vector2(0.5, 0.42)).length()
		return FUNDO_A.lerp(FUNDO_B, clampf(1.0 - d * 1.5, 0.0, 1.0)), 23, 0.045)


## Toca a apresentação (cerca de 2 s) e some. Emite `terminou` no fim ou ao pular.
func tocar() -> void:
	_posicionar()
	_esperar(0.12, func(): _gema.brilho())
	_esperar(0.22, func():
		_surgir(_nome, 0.42)
		if sons:
			sons.tocar("confirmar"))
	_esperar(0.42, func(): _surgir(_sub, 0.36))
	_esperar(1.75, _pedir_saida)
	_esperar(2.4, func():
		if not pronto:
			_surgir(_preparando, 0.5))
	# Rede de segurança: se o aquecimento travar, a abertura sai assim mesmo.
	_esperar(12.0, func(): liberar())


## O aquecimento terminou: se o tempo da apresentação já passou (ou pediram para pular), sai.
func liberar() -> void:
	pronto = true
	if _quer_sair:
		sair(_quer_sair_dur)


func _pedir_saida(dur := 0.45) -> void:
	_quer_sair = true
	_quer_sair_dur = dur
	if pronto:
		sair(dur)


func _esperar(t: float, f: Callable) -> void:
	var tm := get_tree().create_timer(t)
	tm.timeout.connect(func():
		if not _saindo:
			f.call())
	_tempos.append(tm)


func _surgir(l: Label, dur: float) -> void:
	var y := l.position.y
	l.position.y = y + size.y * 0.025
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "position:y", y, dur)
	t.tween_property(l, "modulate:a", 1.0, dur * 0.8)


## Some (no fim ou ao pular). O editor já está montado por baixo.
func sair(dur := 0.45) -> void:
	if _saindo:
		return
	_saindo = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "modulate:a", 0.0, dur)
	await t.finished
	terminou.emit()
	queue_free()


func _input(e: InputEvent) -> void:
	if _saindo:
		return
	# F11 e Alt+Enter (tela cheia) passam: não pulam a apresentação.
	if CMTela.e_tecla_tela_cheia(e):
		return
	if (e is InputEventKey and e.pressed) or (e is InputEventMouseButton and e.pressed):
		get_viewport().set_input_as_handled()
		_pedir_saida(0.22)


## A gema do logotipo (a mesma de scripts/gerar_logo.py): pentágono regular, ponta para cima, mesa na metade
## do raio, uma fatia laranja. Desenhada em triângulos, numa SubViewport com MSAA.
class Gema:
	extends Node2D
	var centro := Vector2(100, 100)
	var raio := 80.0
	var tris: Array = []
	var _brilho := 0.0:
		set(v):
			_brilho = v
			queue_redraw()

	func _init() -> void:
		tris = gema()

	static func gema() -> Array:
		var luz := deg_to_rad(-110.0)
		var fora := []
		var dentro := []
		for i in 5:
			var a := deg_to_rad(-90.0 + 72.0 * i)
			fora.append(Vector2(cos(a), sin(a)))
			dentro.append(Vector2(cos(a), sin(a)) * 0.5)
		var r := []
		for i in 5:
			var j := (i + 1) % 5
			var A: Vector2 = fora[i]
			var B: Vector2 = fora[j]
			var a: Vector2 = dentro[i]
			var b: Vector2 = dentro[j]
			var m := (A + B) / 2.0
			var n := (a + b) / 2.0
			var lf := cos(m.angle() - luz)
			var k := 0
			for t in [[A, m, n], [A, n, a], [m, B, n], [B, b, n]]:
				r.append([PackedVector2Array(t), _hls(AZUL, 0.47 + 0.16 * lf + (0.025 if k < 2 else -0.025))])
				k += 1
			for kk in 2:
				var t: Array = [Vector2.ZERO, a, n] if kk == 0 else [Vector2.ZERO, n, b]
				var l := 0.74 + 0.05 * lf + (0.02 if kk == 0 else -0.02)
				r.append([PackedVector2Array(t), _hls(LARANJA, l - 0.1) if i == 1 else _hls(CLARO, l)])
		return r

	## A mesma conversão HLS do Python (colorsys): troca só a luminosidade.
	static func _hls(c: Color, l: float) -> Color:
		var mx := maxf(c.r, maxf(c.g, c.b))
		var mn := minf(c.r, minf(c.g, c.b))
		var l0 := (mx + mn) / 2.0
		var s := 0.0 if mx == mn else ((mx - mn) / (mx + mn) if l0 <= 0.5 else (mx - mn) / (2.0 - mx - mn))
		var hh := c.h
		l = clampf(l, 0.0, 1.0)
		var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
		var p := 2.0 * l - q
		return Color(_hue(p, q, hh + 1.0 / 3.0), _hue(p, q, hh), _hue(p, q, hh - 1.0 / 3.0))

	static func _hue(p: float, q: float, t: float) -> float:
		t = fposmod(t, 1.0)
		if t < 1.0 / 6.0:
			return p + (q - p) * 6.0 * t
		if t < 0.5:
			return q
		if t < 2.0 / 3.0:
			return p + (q - p) * (2.0 / 3.0 - t) * 6.0
		return p

	## Um brilho que passa pelas facetas, de cima para baixo.
	func brilho() -> void:
		var t := create_tween()
		t.tween_property(self, "_brilho", 1.0, 0.7).from(0.0)
		t.tween_callback(func(): _brilho = 0.0)

	func _draw() -> void:
		# Centro da caixa do pentágono (topo em -raio, base em raio·cos 36°): fica no centro óptico.
		var desce := raio * (1.0 - cos(deg_to_rad(36.0))) / 2.0
		for tri in tris:
			var pts: PackedVector2Array = tri[0]
			var q := PackedVector2Array()
			for v in pts:
				q.append(centro + Vector2(0, desce) + v * raio)
			var cor: Color = tri[1]
			if _brilho > 0.0:
				# Uma faixa clara desce pela gema (y de -1 a 1 no espaço da gema).
				var cy := (pts[0].y + pts[1].y + pts[2].y) / 3.0
				var frente := lerpf(-1.4, 1.4, _brilho)
				var f := clampf(1.0 - absf(cy - frente) / 0.45, 0.0, 1.0)
				cor = cor.lerp(Color.WHITE, f * 0.4)
			draw_primitive(q, PackedColorArray([cor, cor, cor]), PackedVector2Array())
