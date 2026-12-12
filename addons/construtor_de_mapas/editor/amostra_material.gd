@tool
class_name CMAmostra
extends Button
## Amostra de material do painel: uma esfera iluminada (sombra embaixo, brilho em cima) com o nome
## no tooltip. A escolhida ganha um anel de destaque; passar o mouse cresce um pouco.

var cor := Color("8a8f98")
var escolhida := false
var _crescer := 0.0
var _tween: Tween


func _init(p_cor: Color = Color("8a8f98"), p_escolhida: bool = false, tam: float = 28.0) -> void:
	cor = p_cor
	escolhida = p_escolhida
	custom_minimum_size = CMTema.px(Vector2(tam, tam))
	focus_mode = Control.FOCUS_NONE
	flat = true
	for e in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		add_theme_stylebox_override(e, StyleBoxEmpty.new())
	mouse_entered.connect(func(): _animar(1.0))
	mouse_exited.connect(func(): _animar(0.0))


func _animar(alvo: float) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v): _crescer = v; queue_redraw(), _crescer, alvo, 0.1)


func _draw() -> void:
	var c := size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - CMTema.px(3.0) + _crescer * CMTema.px(1.5)
	if escolhida:
		draw_arc(c, r + CMTema.px(2.5), 0.0, TAU, 40, CMTema.DESTAQUE, CMTema.px(2.0), true)
	draw_circle(c + Vector2(0, CMTema.px(1.0)), r, Color(0, 0, 0, 0.25))   # sombra
	draw_circle(c, r, cor.darkened(0.32))                                  # lado de baixo
	draw_circle(c + Vector2(-r * 0.12, -r * 0.14), r * 0.88, cor)          # corpo
	draw_circle(c + Vector2(-r * 0.2, -r * 0.24), r * 0.62, cor.lightened(0.14))
	draw_circle(c + Vector2(-r * 0.34, -r * 0.4), r * 0.26, Color(1, 1, 1, 0.38))   # brilho
	draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.14), 1.0, true)
