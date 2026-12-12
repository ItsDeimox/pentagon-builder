@tool
class_name CMVinhetaEdicao
extends ColorRect
## Vinheta laranja suave nas quinas da vista no modo edição: lembra, de canto de olho, que Tab está ligado.
## Segue CMTema.fator_edicao (o mesmo fade de 150 ms do acento) e some de vez no modo objeto. Fica por cima da
## vista 3D e por baixo da interface, sem pegar o mouse; soma com a vinheta do clima (que é da cena).

const COR := Color("f2a25c")   # CMTema.LARANJA
const FORCA := 0.20            # opacidade nas quinas, no modo edição (era 0,28 nas bordas todas: densa demais)

const SHADER := """
shader_type canvas_item;
uniform vec4 cor : source_color;
uniform float forca = 0.0;
void fragment() {
	// Só nas 4 quinas, redondo: r = 0 no meio, ~0,71 no meio das bordas (fica limpo) e 1 nas quinas.
	vec2 q = abs(UV - 0.5) * 2.0;
	float r = length(q) * 0.70710678;
	float v = pow(smoothstep(0.66, 1.0, r), 1.5);
	COLOR = vec4(cor.rgb, v * forca);
}
"""

var _mat: ShaderMaterial
var _visto := -1.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("cor", COR)
	material = _mat
	visible = false


func _process(_dt: float) -> void:
	var f := CMTema.fator_edicao
	if is_equal_approx(f, _visto):
		return
	_visto = f
	visible = f > 0.001
	_mat.set_shader_parameter("forca", FORCA * f)


func forca_atual() -> float:
	return float(_mat.get_shader_parameter("forca"))
