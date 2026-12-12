@tool
class_name CMEtiquetaMedida
extends Control
## Etiqueta das medidas das prévias ("1 × 2,25 × 2", "3,5 m", "Girar 30°"): pequena, com fundo escuro
## arredondado e texto claro, legível sobre qualquer cena. Segue o rótulo da vista (CMVista._rotulo:
## texto, posição 3D, visibilidade e cor do eixo), que fica invisível; aqui só se desenha.

const PAD := Vector2(7.0, 3.0)
const COR_FUNDO := Color(0.1, 0.11, 0.14, 0.86)

var tela   # CMTela
var _visto := {}


func _init(p_tela = null) -> void:
	tela = p_tela
	name = "EtiquetaMedida"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 9


func _process(_d: float) -> void:
	var e := _estado()
	if e != _visto:
		_visto = e
		queue_redraw()


func _estado() -> Dictionary:
	if tela == null or not is_instance_valid(tela) or tela.vista == null:
		return {}
	var r: Label3D = tela.vista._rotulo
	if r == null or not r.is_visible_in_tree() or r.text == "":
		return {}
	var cam: Camera3D = tela.vista.camera
	if cam == null or cam.is_position_behind(r.global_position):
		return {}
	return {"texto": r.text, "pos": cam.unproject_position(r.global_position).round(), "cor": r.modulate}


func _draw() -> void:
	if _visto.is_empty():
		return
	var f := get_theme_default_font()
	var tam := int(CMTema.px(12.0))
	var txt: String = _visto["texto"]
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam)
	var pad := Vector2(CMTema.px(PAD.x), CMTema.px(PAD.y))
	var r := Rect2(_visto["pos"] - Vector2(w.x * 0.5 + pad.x, w.y + pad.y * 2.0), Vector2(w.x + pad.x * 2.0, w.y + pad.y * 2.0))
	var sb := CMTema.caixa(COR_FUNDO, Color(0, 0, 0, 0), 5, Vector4.ZERO)
	draw_style_box(sb, r)
	var cor: Color = _visto["cor"]
	# Branco no geral; a cor do eixo (esticar pela alça) clareada para ler no fundo escuro.
	var ct := Color("eef2f7") if cor.is_equal_approx(Color.WHITE) else cor.lightened(0.15)
	draw_string(f, r.position + Vector2(pad.x, pad.y + f.get_ascent(tam)), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, ct)
