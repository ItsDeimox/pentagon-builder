@tool
class_name CMBarraDeslizante
extends HBoxContainer
## Fila de botões com um fundo de seleção que desliza até o botão marcado (sem borda, cor
## de destaque translúcida). O fundo é desenhado pelo próprio container, por baixo dos
## botões. Usada na barra de ferramentas, na barra do topo e nas opções da ferramenta.
##
## marcar(botao) move o fundo até ele; marcar(null) faz o fundo sumir.

var cor := Color(CMTema.DESTAQUE, 0.24)
var raio := 7.0
var alvo: Control = null
var _rect := Rect2()
var _alfa := 0.0
var _tween: Tween


func _ready() -> void:
	sort_children.connect(func(): if alvo: marcar(alvo, false))
	resized.connect(func(): if alvo: marcar(alvo, false))


func marcar(botao: Control, animar: bool = true) -> void:
	var novo := Rect2() if botao == null or not is_instance_valid(botao) else Rect2(botao.position, botao.size)
	var antes := alvo
	alvo = botao if botao != null and is_instance_valid(botao) else null
	if _tween and _tween.is_valid():
		_tween.kill()
	if not animar or not is_inside_tree():
		if alvo:
			_rect = novo
		_alfa = 1.0 if alvo else 0.0
		queue_redraw()
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if alvo == null:
		_tween.tween_property(self, "_alfa", 0.0, 0.12)
	elif antes == null or _alfa < 0.05:
		# Aparece no lugar, sem vir deslizando de longe.
		_rect = novo
		_tween.tween_property(self, "_alfa", 1.0, 0.12)
	else:
		_tween.tween_property(self, "_rect", novo, 0.18)
		_tween.tween_property(self, "_alfa", 1.0, 0.18)
	_tween.tween_method(func(_v): queue_redraw(), 0.0, 1.0, 0.2)


func _draw() -> void:
	if _alfa <= 0.001 or _rect.size == Vector2.ZERO:
		return
	var s := StyleBoxFlat.new()
	s.bg_color = Color(cor, cor.a * _alfa)
	s.set_corner_radius_all(int(CMTema.px(raio)))
	s.corner_detail = 16
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.75
	draw_style_box(s, _rect)
