@tool
class_name CMItemModelo
extends PanelContainer
## Um modelo no painel: arrastável e clicável.

var caminho: String = ""
var painel: CMPainelModelos
var _normal: StyleBox
var _hover: StyleBox


func _ready() -> void:
	_normal = CMTema.caixa(CMTema.CAMPO, CMTema.BORDA, 6, Vector4(4, 4, 4, 4))
	_hover = CMTema.caixa(CMTema.ELEVADO, Color(CMTema.DESTAQUE, 0.6), 6, Vector4(4, 4, 4, 4))
	add_theme_stylebox_override("panel", _normal)
	mouse_entered.connect(func(): add_theme_stylebox_override("panel", _hover))
	mouse_exited.connect(func(): add_theme_stylebox_override("panel", _normal))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		if painel:
			painel.escolhido.emit(caminho)


func _get_drag_data(_pos: Vector2):
	var p := TextureRect.new()
	var tex := find_children("*", "TextureRect", true, false)
	if tex.size() > 0:
		p.texture = tex[0].texture
	p.custom_minimum_size = CMTema.px(Vector2(56, 56))
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.modulate.a = 0.8
	var c := Control.new()
	c.add_child(p)
	p.position = Vector2(-28, -28)
	set_drag_preview(c)
	return {"cm_modelo": caminho}
