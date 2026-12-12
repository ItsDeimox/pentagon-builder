@tool
class_name CMIcone
extends Control
## Ícones de traço fino desenhados em código (iguais no editor e fora dele).

@export var nome: String = "":
	set(v):
		nome = v
		queue_redraw()
var cor: Color = CMTema.TEXTO:
	set(v):
		cor = v
		queue_redraw()
var espessura: float = 1.5
var _tam := 18.0
## Gravando: os traços viram SVG em vez de ir para a tela (ver textura()).
var _gravando := false
var _svg: Array = []
static var _texturas := {}


func _init(p_nome: String = "", tamanho: float = 18.0) -> void:
	nome = p_nome
	_tam = CMTema.px(tamanho)
	espessura = 1.5 * CMTema.escala
	custom_minimum_size = Vector2(_tam, _tam)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Põe o ícone centrado dentro de um botão (acompanha o tamanho do botão).
static func em(botao: Control, p_nome: String, tamanho: float) -> CMIcone:
	var i := CMIcone.new(p_nome, tamanho)
	i.name = "Icone"
	botao.add_child(i)
	i.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return i


## O mesmo ícone como textura, para os menus (PopupMenu.set_item_icon). Sai em SVG e é
## rasterizado já no tamanho da escala da interface, então fica nítido a 100% e a 150%.
static func textura(p_nome: String, tamanho: float = 16.0, p_cor: Color = CMTema.TEXTO) -> Texture2D:
	var chave := "%s|%s|%s|%s" % [p_nome, tamanho, CMTema.escala, p_cor.to_html()]
	if _texturas.has(chave):
		return _texturas[chave]
	var i := CMIcone.new(p_nome, tamanho)
	i.cor = p_cor
	i.size = Vector2(i._tam, i._tam)
	i._gravando = true
	i._desenhar()
	var s := int(i._tam)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [s, s, s, s, "".join(i._svg)]
	i.free()
	var img := Image.new()
	if img.load_svg_from_string(svg, 1.0) != OK:
		return null
	var t := ImageTexture.create_from_image(img)
	_texturas[chave] = t
	return t


func _n(v: float) -> String:
	return "%.2f" % v


func _traco_svg() -> String:
	return 'stroke="#%s" stroke-opacity="%s" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round"' % [cor.to_html(false), _n(cor.a), _n(espessura)]


func _pontos_svg(v: PackedVector2Array) -> String:
	var t := PackedStringArray()
	for p in v:
		t.append("%s,%s" % [_n(p.x), _n(p.y)])
	return " ".join(t)


func _lado() -> float:
	return minf(minf(size.x, size.y), _tam)


func _p(x: float, y: float) -> Vector2:
	var s := _lado()
	var o := (size - Vector2(s, s)) * 0.5
	return o + Vector2(x, y) * s


func _l(pts: Array, fechar: bool = false) -> void:
	var v := PackedVector2Array()
	for p in pts:
		v.append(_p(p.x, p.y))
	if _gravando:
		_svg.append('<%s points="%s" fill="none" %s/>' % ["polygon" if fechar else "polyline", _pontos_svg(v), _traco_svg()])
		return
	if fechar:
		v.append(v[0])
	draw_polyline(v, cor, espessura, true)


## Polígono cheio (cor própria, normalmente translúcida).
func _poli(pts: Array, c: Color) -> void:
	var v := PackedVector2Array()
	for p in pts:
		v.append(_p(p.x, p.y))
	if _gravando:
		_svg.append('<polygon points="%s" fill="#%s" fill-opacity="%s"/>' % [_pontos_svg(v), c.to_html(false), _n(c.a)])
		return
	draw_colored_polygon(v, c)


## Elipse (ou parte dela), em unidades do ícone.
func _elipse(cx: float, cy: float, rx: float, ry: float, a0: float = 0.0, a1: float = TAU) -> void:
	var pts := []
	for k in 25:
		var a := lerpf(a0, a1, k / 24.0)
		pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	_l(pts)


func _c(cx: float, cy: float, r: float, cheio: bool = false) -> void:
	var s := _lado()
	if _gravando:
		var c := _p(cx, cy)
		if cheio:
			_svg.append('<circle cx="%s" cy="%s" r="%s" fill="#%s" fill-opacity="%s"/>' % [_n(c.x), _n(c.y), _n(r * s), cor.to_html(false), _n(cor.a)])
		else:
			_svg.append('<circle cx="%s" cy="%s" r="%s" fill="none" %s/>' % [_n(c.x), _n(c.y), _n(r * s), _traco_svg()])
		return
	if cheio:
		draw_circle(_p(cx, cy), r * s, cor, true, -1.0, true)
	else:
		draw_arc(_p(cx, cy), r * s, 0, TAU, 32, cor, espessura, true)


func _arco(cx: float, cy: float, r: float, a0: float, a1: float) -> void:
	var s := _lado()
	if _gravando:
		_elipse(cx, cy, r, r, a0, a1)
		return
	draw_arc(_p(cx, cy), r * s, a0, a1, 24, cor, espessura, true)


func _draw() -> void:
	_desenhar()


func _desenhar() -> void:
	var V := func(x, y): return Vector2(x, y)
	match nome:
		"selecionar":
			_l([V.call(0.28, 0.18), V.call(0.28, 0.78), V.call(0.44, 0.63), V.call(0.56, 0.86), V.call(0.65, 0.82), V.call(0.53, 0.59), V.call(0.74, 0.59)], true)
		"bloco":
			_l([V.call(0.5, 0.15), V.call(0.85, 0.32), V.call(0.85, 0.7), V.call(0.5, 0.87), V.call(0.15, 0.7), V.call(0.15, 0.32)], true)
			_l([V.call(0.15, 0.32), V.call(0.5, 0.49), V.call(0.85, 0.32)])
			_l([V.call(0.5, 0.49), V.call(0.5, 0.87)])
		"modelo":
			_l([V.call(0.18, 0.82), V.call(0.18, 0.4), V.call(0.5, 0.18), V.call(0.82, 0.4), V.call(0.82, 0.82)], false)
			_l([V.call(0.1, 0.82), V.call(0.9, 0.82)])
			_l([V.call(0.42, 0.82), V.call(0.42, 0.6), V.call(0.58, 0.6), V.call(0.58, 0.82)])
		"ativador":
			_c(0.5, 0.5, 0.33)
			_c(0.5, 0.5, 0.12, true)
		"ouvinte":
			_c(0.3, 0.5, 0.07, true)
			_arco(0.3, 0.5, 0.22, -0.9, 0.9)
			_arco(0.3, 0.5, 0.38, -0.8, 0.8)
		"terreno":
			# Montanhas.
			_l([V.call(0.08, 0.78), V.call(0.34, 0.3), V.call(0.52, 0.56), V.call(0.64, 0.4), V.call(0.92, 0.78)], false)
			_l([V.call(0.08, 0.78), V.call(0.92, 0.78)])
		"pincel":
			# Folha com a nervura e o talo.
			_l([V.call(0.3, 0.74), V.call(0.22, 0.4), V.call(0.45, 0.2), V.call(0.78, 0.18), V.call(0.8, 0.5), V.call(0.58, 0.76)], true)
			_l([V.call(0.18, 0.88), V.call(0.62, 0.36)])
		"borracha":
			_l([V.call(0.2, 0.62), V.call(0.52, 0.3), V.call(0.8, 0.58), V.call(0.56, 0.82), V.call(0.38, 0.82)], true)
			_l([V.call(0.36, 0.46), V.call(0.66, 0.74)])
			_l([V.call(0.56, 0.86), V.call(0.88, 0.86)])
		"logica":
			_c(0.22, 0.3, 0.09)
			_c(0.78, 0.72, 0.09)
			_l([V.call(0.3, 0.33), V.call(0.5, 0.42), V.call(0.5, 0.6), V.call(0.7, 0.69)])
		"simular":
			_l([V.call(0.32, 0.2), V.call(0.8, 0.5), V.call(0.32, 0.8)], true)
		"parar":
			_l([V.call(0.28, 0.28), V.call(0.72, 0.28), V.call(0.72, 0.72), V.call(0.28, 0.72)], true)
		"menu":
			_l([V.call(0.2, 0.3), V.call(0.8, 0.3)])
			_l([V.call(0.2, 0.5), V.call(0.8, 0.5)])
			_l([V.call(0.2, 0.7), V.call(0.8, 0.7)])
		"vertice":
			_l([V.call(0.2, 0.78), V.call(0.2, 0.36), V.call(0.62, 0.36)], false)
			_l([V.call(0.2, 0.78), V.call(0.62, 0.78), V.call(0.62, 0.36)], false)
			_c(0.62, 0.36, 0.12, true)
		"aresta":
			_l([V.call(0.2, 0.78), V.call(0.2, 0.36)])
			_l([V.call(0.2, 0.78), V.call(0.62, 0.78)])
			var cor0 := cor
			espessura *= 2.2
			_l([V.call(0.62, 0.78), V.call(0.62, 0.32)])
			espessura /= 2.2
			cor = cor0
		"face":
			_poli([V.call(0.22, 0.38), V.call(0.62, 0.38), V.call(0.62, 0.78), V.call(0.22, 0.78)], Color(cor, 0.55))
			_l([V.call(0.22, 0.38), V.call(0.62, 0.38), V.call(0.62, 0.78), V.call(0.22, 0.78)], true)
			_l([V.call(0.22, 0.38), V.call(0.42, 0.2), V.call(0.82, 0.2), V.call(0.62, 0.38)])
			_l([V.call(0.82, 0.2), V.call(0.82, 0.6), V.call(0.62, 0.78)])
		"mover":
			_l([V.call(0.5, 0.14), V.call(0.5, 0.86)])
			_l([V.call(0.14, 0.5), V.call(0.86, 0.5)])
			_l([V.call(0.4, 0.24), V.call(0.5, 0.14), V.call(0.6, 0.24)])
			_l([V.call(0.4, 0.76), V.call(0.5, 0.86), V.call(0.6, 0.76)])
			_l([V.call(0.24, 0.4), V.call(0.14, 0.5), V.call(0.24, 0.6)])
			_l([V.call(0.76, 0.4), V.call(0.86, 0.5), V.call(0.76, 0.6)])
		"escalar":
			_l([V.call(0.16, 0.42), V.call(0.16, 0.84), V.call(0.58, 0.84), V.call(0.58, 0.42)], true)
			_l([V.call(0.46, 0.54), V.call(0.84, 0.16)])
			_l([V.call(0.6, 0.16), V.call(0.84, 0.16), V.call(0.84, 0.4)])
		"transformar":
			_c(0.5, 0.5, 0.3)
			_l([V.call(0.5, 0.08), V.call(0.5, 0.92)])
			_l([V.call(0.08, 0.5), V.call(0.92, 0.5)])
			_c(0.5, 0.08, 0.06, true)
			_c(0.92, 0.5, 0.06, true)
		"ima":
			# Ferradura em U cheia (o desenho de traço fino parecia um fone de ouvido), com as pontas retas
			# separadas por uma fresta, tudo na cor do ícone.
			var cy := 0.44
			var ro := 0.36
			var ri := 0.15
			var corpo := []
			corpo.append(Vector2(0.5 - ro, 0.66))
			for k in 17:
				var a := PI + PI * k / 16.0
				corpo.append(Vector2(0.5 + cos(a) * ro, cy + sin(a) * ro))
			corpo.append(Vector2(0.5 + ro, 0.66))
			corpo.append(Vector2(0.5 + ri, 0.66))
			for k in 17:
				var a := TAU - PI * k / 16.0
				corpo.append(Vector2(0.5 + cos(a) * ri, cy + sin(a) * ri))
			corpo.append(Vector2(0.5 - ri, 0.66))
			_poli(corpo, cor)
			for x0 in [0.5 - ro, 0.5 + ri]:
				_poli([Vector2(x0, 0.72), Vector2(x0 + ro - ri, 0.72), Vector2(x0 + ro - ri, 0.9), Vector2(x0, 0.9)], cor)
		"explorador":
			_l([V.call(0.18, 0.24), V.call(0.5, 0.24)])
			_l([V.call(0.3, 0.24), V.call(0.3, 0.76), V.call(0.5, 0.76)])
			_l([V.call(0.3, 0.5), V.call(0.5, 0.5)])
			_c(0.66, 0.5, 0.08, true)
			_c(0.66, 0.76, 0.08, true)
			_c(0.66, 0.24, 0.08, true)
		"olho":
			_arco(0.5, 0.78, 0.42, -2.45, -0.69)
			_arco(0.5, 0.22, 0.42, 0.69, 2.45)
			_c(0.5, 0.5, 0.11, true)
		"olho_fechado":
			_arco(0.5, 0.22, 0.42, 0.69, 2.45)
			_l([V.call(0.3, 0.6), V.call(0.24, 0.7)])
			_l([V.call(0.5, 0.64), V.call(0.5, 0.76)])
			_l([V.call(0.7, 0.6), V.call(0.76, 0.7)])
		"fechar":
			_l([V.call(0.28, 0.28), V.call(0.72, 0.72)])
			_l([V.call(0.72, 0.28), V.call(0.28, 0.72)])
		"mais":
			_l([V.call(0.5, 0.22), V.call(0.5, 0.78)])
			_l([V.call(0.22, 0.5), V.call(0.78, 0.5)])
		"girar":
			_arco(0.5, 0.52, 0.28, -2.6, 2.0)
			_l([V.call(0.66, 0.2), V.call(0.74, 0.36), V.call(0.57, 0.4)])
		"duplicar":
			_l([V.call(0.18, 0.32), V.call(0.62, 0.32), V.call(0.62, 0.82), V.call(0.18, 0.82)], true)
			_l([V.call(0.38, 0.32), V.call(0.38, 0.18), V.call(0.82, 0.18), V.call(0.82, 0.66), V.call(0.62, 0.66)])
		"lixeira":
			_l([V.call(0.2, 0.28), V.call(0.8, 0.28)])
			_l([V.call(0.4, 0.28), V.call(0.42, 0.18), V.call(0.58, 0.18), V.call(0.6, 0.28)])
			_l([V.call(0.27, 0.28), V.call(0.32, 0.84), V.call(0.68, 0.84), V.call(0.73, 0.28)])
		"som":
			_l([V.call(0.18, 0.4), V.call(0.32, 0.4), V.call(0.5, 0.24), V.call(0.5, 0.76), V.call(0.32, 0.6), V.call(0.18, 0.6)], true)
			_arco(0.5, 0.5, 0.2, -0.8, 0.8)
			_arco(0.5, 0.5, 0.34, -0.8, 0.8)
		"tocar":
			_poli([V.call(0.32, 0.2), V.call(0.82, 0.5), V.call(0.32, 0.8)], cor)
		"pausar":
			_poli([V.call(0.28, 0.22), V.call(0.43, 0.22), V.call(0.43, 0.78), V.call(0.28, 0.78)], cor)
			_poli([V.call(0.57, 0.22), V.call(0.72, 0.22), V.call(0.72, 0.78), V.call(0.57, 0.78)], cor)
		"anterior":
			_poli([V.call(0.76, 0.24), V.call(0.36, 0.5), V.call(0.76, 0.76)], cor)
			_poli([V.call(0.22, 0.24), V.call(0.32, 0.24), V.call(0.32, 0.76), V.call(0.22, 0.76)], cor)
		"proxima":
			_poli([V.call(0.24, 0.24), V.call(0.64, 0.5), V.call(0.24, 0.76)], cor)
			_poli([V.call(0.68, 0.24), V.call(0.78, 0.24), V.call(0.78, 0.76), V.call(0.68, 0.76)], cor)
		"nota":
			_l([V.call(0.42, 0.7), V.call(0.42, 0.2), V.call(0.76, 0.14), V.call(0.76, 0.62)])
			_l([V.call(0.42, 0.32), V.call(0.76, 0.26)])
			_c(0.32, 0.72, 0.1, true)
			_c(0.66, 0.64, 0.1, true)
		"clima":
			_c(0.4, 0.4, 0.16)
			for k in 6:
				var ang := TAU * k / 6.0 - PI * 0.75
				_l([V.call(0.4 + cos(ang) * 0.24, 0.4 + sin(ang) * 0.24), V.call(0.4 + cos(ang) * 0.32, 0.4 + sin(ang) * 0.32)])
			_l([V.call(0.38, 0.8), V.call(0.84, 0.8), V.call(0.84, 0.66), V.call(0.72, 0.56), V.call(0.58, 0.6), V.call(0.5, 0.68), V.call(0.38, 0.68)], true)
		"mudo":
			_l([V.call(0.18, 0.4), V.call(0.32, 0.4), V.call(0.5, 0.24), V.call(0.5, 0.76), V.call(0.32, 0.6), V.call(0.18, 0.6)], true)
			_l([V.call(0.64, 0.4), V.call(0.82, 0.6)])
			_l([V.call(0.82, 0.4), V.call(0.64, 0.6)])
		"pasta":
			_l([V.call(0.14, 0.28), V.call(0.4, 0.28), V.call(0.48, 0.36), V.call(0.86, 0.36), V.call(0.86, 0.78), V.call(0.14, 0.78)], true)
		"busca":
			_c(0.44, 0.44, 0.24)
			_l([V.call(0.62, 0.62), V.call(0.84, 0.84)])
		"seta_baixo":
			_l([V.call(0.3, 0.42), V.call(0.5, 0.62), V.call(0.7, 0.42)])
		"traco":
			_l([V.call(0.14, 0.78), V.call(0.38, 0.4), V.call(0.62, 0.62), V.call(0.86, 0.24)])
			_c(0.14, 0.78, 0.07, true)
			_c(0.38, 0.4, 0.07, true)
			_c(0.62, 0.62, 0.07, true)
			_c(0.86, 0.24, 0.07, true)
		"ligacao":
			_c(0.24, 0.5, 0.1)
			_c(0.76, 0.5, 0.1, true)
			_l([V.call(0.34, 0.5), V.call(0.66, 0.5)])
		"documento":
			_l([V.call(0.26, 0.14), V.call(0.6, 0.14), V.call(0.76, 0.3), V.call(0.76, 0.86), V.call(0.26, 0.86)], true)
			_l([V.call(0.6, 0.14), V.call(0.6, 0.3), V.call(0.76, 0.3)])
		"salvar":
			_l([V.call(0.18, 0.18), V.call(0.7, 0.18), V.call(0.82, 0.3), V.call(0.82, 0.82), V.call(0.18, 0.82)], true)
			_l([V.call(0.34, 0.18), V.call(0.34, 0.36), V.call(0.62, 0.36), V.call(0.62, 0.18)])
			_l([V.call(0.32, 0.82), V.call(0.32, 0.58), V.call(0.68, 0.58), V.call(0.68, 0.82)])
		"salvar_como":
			_l([V.call(0.14, 0.18), V.call(0.58, 0.18), V.call(0.68, 0.28), V.call(0.68, 0.5)])
			_l([V.call(0.14, 0.18), V.call(0.14, 0.78), V.call(0.44, 0.78)])
			_l([V.call(0.28, 0.18), V.call(0.28, 0.34), V.call(0.52, 0.34), V.call(0.52, 0.18)])
			_l([V.call(0.56, 0.86), V.call(0.58, 0.74), V.call(0.82, 0.5), V.call(0.92, 0.6), V.call(0.68, 0.84)], true)
		"exportar":
			_l([V.call(0.2, 0.5), V.call(0.2, 0.84), V.call(0.8, 0.84), V.call(0.8, 0.5)])
			_l([V.call(0.5, 0.64), V.call(0.5, 0.14)])
			_l([V.call(0.34, 0.3), V.call(0.5, 0.14), V.call(0.66, 0.3)])
		"verificar":
			_l([V.call(0.18, 0.52), V.call(0.4, 0.74), V.call(0.82, 0.28)])
		"preset":
			var est := []
			for k in 10:
				var a := -PI / 2 + k * PI / 5
				var r := 0.38 if k % 2 == 0 else 0.16
				est.append(V.call(0.5 + cos(a) * r, 0.54 + sin(a) * r))
			_l(est, true)
		"enquadrar":
			_l([V.call(0.16, 0.36), V.call(0.16, 0.16), V.call(0.36, 0.16)])
			_l([V.call(0.64, 0.16), V.call(0.84, 0.16), V.call(0.84, 0.36)])
			_l([V.call(0.84, 0.64), V.call(0.84, 0.84), V.call(0.64, 0.84)])
			_l([V.call(0.36, 0.84), V.call(0.16, 0.84), V.call(0.16, 0.64)])
			_c(0.5, 0.5, 0.08, true)
		"cunha":
			_l([V.call(0.14, 0.78), V.call(0.62, 0.78), V.call(0.62, 0.3)], true)
			_l([V.call(0.62, 0.78), V.call(0.86, 0.62), V.call(0.86, 0.16), V.call(0.62, 0.3)])
			_l([V.call(0.14, 0.78), V.call(0.38, 0.62)])
			_l([V.call(0.38, 0.62), V.call(0.86, 0.16)])
		"escada":
			_l([V.call(0.16, 0.82), V.call(0.16, 0.64), V.call(0.38, 0.64), V.call(0.38, 0.45), V.call(0.6, 0.45), V.call(0.6, 0.26), V.call(0.84, 0.26), V.call(0.84, 0.82)], true)
		"cilindro":
			_elipse(0.5, 0.26, 0.3, 0.11)
			_l([V.call(0.2, 0.26), V.call(0.2, 0.74)])
			_l([V.call(0.8, 0.26), V.call(0.8, 0.74)])
			_elipse(0.5, 0.74, 0.3, 0.11, 0.0, PI)
		"plano":
			_l([V.call(0.1, 0.68), V.call(0.36, 0.32), V.call(0.9, 0.32), V.call(0.64, 0.68)], true)
		"esfera":
			_c(0.5, 0.5, 0.34)
			_elipse(0.5, 0.5, 0.34, 0.12)
			_elipse(0.5, 0.5, 0.12, 0.34)
		"espelho":
			# O plano (tracejado) no meio, uma metade cheia e o reflexo só no contorno.
			for k in 4:
				_l([V.call(0.5, 0.08 + 0.23 * k), V.call(0.5, 0.08 + 0.23 * k + 0.13)])
			_l([V.call(0.34, 0.24), V.call(0.34, 0.76), V.call(0.08, 0.76)], true)
			_l([V.call(0.66, 0.24), V.call(0.66, 0.76), V.call(0.92, 0.76)], true)
		"certo":
			_l([V.call(0.18, 0.54), V.call(0.4, 0.76), V.call(0.84, 0.28)])
		"ajuda":
			# Círculo com o ponto de interrogação.
			_c(0.5, 0.5, 0.38)
			_arco(0.5, 0.4, 0.12, PI, TAU + 0.5)
			_l([V.call(0.6, 0.47), V.call(0.5, 0.55), V.call(0.5, 0.62)])
			_c(0.5, 0.74, 0.025, true)
		"vao":
			_l([V.call(0.14, 0.82), V.call(0.14, 0.2), V.call(0.86, 0.2), V.call(0.86, 0.82)])
			_l([V.call(0.14, 0.82), V.call(0.36, 0.82), V.call(0.36, 0.44), V.call(0.64, 0.44), V.call(0.64, 0.82), V.call(0.86, 0.82)])
		"botao":
			_l([V.call(0.16, 0.68), V.call(0.84, 0.68), V.call(0.84, 0.82), V.call(0.16, 0.82)], true)
			_arco(0.5, 0.68, 0.22, PI, TAU)
		"alavanca":
			_l([V.call(0.2, 0.82), V.call(0.8, 0.82)])
			_arco(0.5, 0.82, 0.18, PI, TAU)
			_l([V.call(0.5, 0.66), V.call(0.7, 0.26)])
			_c(0.72, 0.21, 0.08, true)
		"area":
			for seg in [[0.16, 0.16, 0.38, 0.16], [0.62, 0.16, 0.84, 0.16], [0.84, 0.16, 0.84, 0.38], [0.84, 0.62, 0.84, 0.84],
					[0.84, 0.84, 0.62, 0.84], [0.38, 0.84, 0.16, 0.84], [0.16, 0.84, 0.16, 0.62], [0.16, 0.38, 0.16, 0.16]]:
				_l([V.call(seg[0], seg[1]), V.call(seg[2], seg[3])])
			_c(0.5, 0.5, 0.1, true)
		"interagir":
			_l([V.call(0.36, 0.3), V.call(0.36, 0.86), V.call(0.5, 0.72), V.call(0.6, 0.92), V.call(0.68, 0.88), V.call(0.58, 0.68), V.call(0.78, 0.68)], true)
			_arco(0.36, 0.3, 0.2, -2.8, -0.35)
		"encostar":
			_l([V.call(0.12, 0.42), V.call(0.46, 0.42), V.call(0.46, 0.8), V.call(0.12, 0.8)], true)
			_l([V.call(0.54, 0.22), V.call(0.88, 0.22), V.call(0.88, 0.8), V.call(0.54, 0.8)], true)
		"porta":
			_l([V.call(0.28, 0.86), V.call(0.28, 0.14), V.call(0.72, 0.14), V.call(0.72, 0.86)])
			_l([V.call(0.14, 0.86), V.call(0.86, 0.86)])
			_c(0.62, 0.52, 0.05, true)
		"luz":
			_arco(0.5, 0.4, 0.26, 2.3, 7.12)
			_l([V.call(0.38, 0.62), V.call(0.38, 0.72), V.call(0.62, 0.72), V.call(0.62, 0.62)])
			_l([V.call(0.42, 0.84), V.call(0.58, 0.84)])
		"animacao":
			_c(0.5, 0.5, 0.36)
			_l([V.call(0.42, 0.34), V.call(0.66, 0.5), V.call(0.42, 0.66)], true)
		"grade":
			for k in [0.18, 0.5, 0.82]:
				_l([V.call(k, 0.18), V.call(k, 0.82)])
				_l([V.call(0.18, k), V.call(0.82, k)])
		"biblioteca":
			_l([V.call(0.16, 0.84), V.call(0.16, 0.2), V.call(0.32, 0.2), V.call(0.32, 0.84)], true)
			_l([V.call(0.38, 0.84), V.call(0.38, 0.3), V.call(0.54, 0.3), V.call(0.54, 0.84)], true)
			_l([V.call(0.6, 0.3), V.call(0.74, 0.24), V.call(0.88, 0.8), V.call(0.74, 0.86)], true)
		"placa":
			_l([V.call(0.12, 0.74), V.call(0.88, 0.74)])
			_l([V.call(0.2, 0.74), V.call(0.26, 0.62), V.call(0.74, 0.62), V.call(0.8, 0.74)])
			_l([V.call(0.5, 0.14), V.call(0.5, 0.44)])
			_l([V.call(0.38, 0.33), V.call(0.5, 0.45), V.call(0.62, 0.33)])
		"temporizador":
			_c(0.5, 0.54, 0.32)
			_l([V.call(0.5, 0.54), V.call(0.5, 0.36)])
			_l([V.call(0.5, 0.54), V.call(0.64, 0.62)])
			_l([V.call(0.42, 0.12), V.call(0.58, 0.12)])
		"estrela":
			var pts: Array = []
			for k in 10:
				var ang := -PI * 0.5 + TAU * k / 10.0
				var rr := 0.38 if k % 2 == 0 else 0.16
				pts.append(V.call(0.5 + cos(ang) * rr, 0.54 + sin(ang) * rr))
			_l(pts, true)
		# Modos de visualização da vista (esfera em cada estilo de luz).
		# Orientação da construção de blocos (tecla N): no chão, rente à face apontada, preso à grade.
		"orient_chao":
			_l([V.call(0.3, 0.3), V.call(0.7, 0.3), V.call(0.7, 0.7), V.call(0.3, 0.7)], true)
			_l([V.call(0.1, 0.84), V.call(0.9, 0.84)])
			_l([V.call(0.5, 0.7), V.call(0.5, 0.84)])
		"orient_normal":
			_l([V.call(0.18, 0.12), V.call(0.18, 0.88)])
			_l([V.call(0.18, 0.36), V.call(0.52, 0.36), V.call(0.52, 0.64), V.call(0.18, 0.64)])
			_l([V.call(0.52, 0.5), V.call(0.88, 0.5)])
			_l([V.call(0.76, 0.38), V.call(0.88, 0.5), V.call(0.76, 0.62)])
		"orient_grade":
			for k in [0.16, 0.5, 0.84]:
				_l([V.call(k, 0.16), V.call(k, 0.84)])
				_l([V.call(0.16, k), V.call(0.84, k)])
			_poli([V.call(0.5, 0.16), V.call(0.84, 0.16), V.call(0.84, 0.5), V.call(0.5, 0.5)], Color(cor, 0.55))
		"vista_normal":
			_c(0.5, 0.5, 0.34)
			_arco(0.5, 0.5, 0.2, 0.35, 2.8)
		"vista_sem_sombra":
			_c(0.5, 0.5, 0.34)
			_c(0.4, 0.4, 0.07, true)
		"vista_cel":
			_c(0.5, 0.5, 0.34)
			_l([V.call(0.19, 0.56), V.call(0.81, 0.56)])
			_l([V.call(0.27, 0.71), V.call(0.73, 0.71)])
		"vista_chapado":
			_c(0.5, 0.5, 0.34, true)
		"vista_raio_x":
			_l([V.call(0.18, 0.32), V.call(0.62, 0.32), V.call(0.62, 0.76), V.call(0.18, 0.76)], true)
			_l([V.call(0.38, 0.18), V.call(0.82, 0.18), V.call(0.82, 0.62), V.call(0.38, 0.62)], true)
		"cubo_cheio":
			_l([V.call(0.5, 0.15), V.call(0.85, 0.32), V.call(0.85, 0.7), V.call(0.5, 0.87), V.call(0.15, 0.7), V.call(0.15, 0.32)], true)
