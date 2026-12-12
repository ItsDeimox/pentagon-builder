@tool
extends EditorPlugin
## Aba "Mapa" na tela principal do editor.

const TELA := preload("editor/tela.gd")

var tela: Control


func _enter_tree() -> void:
	tela = TELA.new()
	tela.name = "ConstrutorDeMapas"
	tela.visible = false
	EditorInterface.get_editor_main_screen().add_child(tela)
	tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tela.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _exit_tree() -> void:
	if is_instance_valid(tela):
		tela.queue_free()


func _has_main_screen() -> bool:
	return true


func _make_visible(visivel: bool) -> void:
	if is_instance_valid(tela):
		tela.visible = visivel


func _get_plugin_name() -> String:
	return "Mapa"


func _get_plugin_icon() -> Texture2D:
	# O logotipo do Pentagon Builder no tamanho dos ícones da barra do editor (16 px vezes a escala).
	var img := Image.new()
	var svg := FileAccess.get_file_as_string("res://addons/construtor_de_mapas/icone.svg")
	if svg.is_empty() or img.load_svg_from_string(svg, 16.0 * EditorInterface.get_editor_scale() / 256.0) != OK:
		return EditorInterface.get_editor_theme().get_icon("GridMap", "EditorIcons")
	return ImageTexture.create_from_image(img)
