@tool
class_name CMSuperficie
extends Control
## Camada transparente sobre a vista 3D: recebe mouse, teclado e o soltar de modelos.

var tela


func _gui_input(e: InputEvent) -> void:
	if tela:
		tela._entrada_vista(e)


func _can_drop_data(pos: Vector2, dados) -> bool:
	return tela != null and tela._pode_soltar(pos, dados)


func _drop_data(pos: Vector2, dados) -> void:
	if tela:
		tela._soltar(pos, dados)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and tela:
		tela._fim_arrasto_externo()
	elif what == NOTIFICATION_MOUSE_ENTER and tela:
		tela._mouse_entrou()
	elif what == NOTIFICATION_MOUSE_EXIT and tela:
		tela._mouse_saiu()
