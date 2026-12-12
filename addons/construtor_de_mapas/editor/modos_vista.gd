@tool
class_name CMModosVista
extends RefCounted
## Modos de visualização da vista, como o Viewport Shading do Blender: Normal, Sem sombras, Cel shading,
## Chapado e Raio-X. Tudo só no editor e por fora dos materiais: mexe na luz, no ambiente, no
## `debug_draw` do viewport, num passe de tela (cel) e na transparência das instâncias (raio-X). Os
## materiais do mapa e o mapa gerado para o jogo ficam como estão.

const MODOS := [
	{"id": "normal", "nome": "Normal", "icone": "vista_normal", "dica": "Luz e sombras"},
	{"id": "sem_sombras", "nome": "Sem sombras", "icone": "vista_sem_sombra", "dica": "Só a luz, sem sombra projetada"},
	{"id": "cel", "nome": "Cel shading", "icone": "vista_cel", "dica": "Luz em faixas e contorno leve"},
	{"id": "chapado", "nome": "Chapado", "icone": "vista_chapado", "dica": "Cor plana, sem luz"},
	{"id": "raio_x", "nome": "Raio-X", "icone": "vista_raio_x", "dica": "Tudo translúcido: dá para ver através"},
]
## Quanto o raio-X deixa transparente (GeometryInstance3D.transparency).
const RAIO_X := 0.6

## Passe de tela do cel shading: as cores da cena em poucas faixas de luz (num espaço próximo do que o
## olho vê, para as faixas ficarem iguais) e um contorno leve onde a profundidade ou a normal pulam.
## Um quadrado na frente da câmera, desenhado antes de todo o overlay (prioridade mínima).
const SHADER_CEL := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform sampler2D tela : hint_screen_texture, filter_nearest;
uniform sampler2D prof : hint_depth_texture, filter_nearest;
uniform sampler2D normais : hint_normal_roughness_texture, filter_nearest;
uniform float faixas = 4.0;
uniform float contorno = 0.45;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
float lin(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, texture(prof, uv).r, 1.0);
	return -v.z / v.w;
}
vec3 nrm(vec2 uv) {
	return normalize(texture(normais, uv).xyz * 2.0 - 1.0);
}
void fragment() {
	vec3 c = texture(tela, SCREEN_UV).rgb;
	float v = max(max(c.r, c.g), c.b);
	float vp = pow(max(v, 0.0), 1.0 / 2.2);
	float q = pow((floor(vp * faixas) + 0.5) / faixas, 2.2);
	c *= q / max(v, 0.0001);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float dc = lin(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 nc = nrm(SCREEN_UV);
	float dmax = 0.0;
	float nmin = 1.0;
	vec2 viz[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		dmax = max(dmax, abs(lin(SCREEN_UV + viz[i], INV_PROJECTION_MATRIX) - dc));
		nmin = min(nmin, dot(nc, nrm(SCREEN_UV + viz[i])));
	}
	float borda = max(step(0.03 * dc, dmax), 1.0 - smoothstep(0.7, 0.9, nmin));
	ALBEDO = mix(c, c * 0.3, borda * contorno);
}
"""


static func nome(id: String) -> String:
	for m in MODOS:
		if m["id"] == id:
			return m["nome"]
	return ""


static func icone(id: String) -> String:
	for m in MODOS:
		if m["id"] == id:
			return m["icone"]
	return "vista_normal"


## Põe a vista no modo `id` (um dos MODOS). Barato: só troca chaves; o raio-X passa pelas instâncias
## do mapa uma vez (e de novo a cada `reaplicar`, depois de reconstruir).
static func aplicar(vista: CMVista, id: String) -> void:
	if nome(id) == "":
		id = "normal"
	vista.set_meta("cm_modo_vista", id)
	var luzes: Array = []
	var env: WorldEnvironment = null
	for c in vista.get_children():
		if c is DirectionalLight3D:
			luzes.append(c)
		elif c is WorldEnvironment:
			env = c
	if not luzes.is_empty():
		# A primeira luz é o sol (a única com sombra); a sombra fica no normal e no cel.
		(luzes[0] as DirectionalLight3D).shadow_enabled = id in ["normal", "cel"]
	if env and env.environment:
		env.environment.ssao_enabled = id == "normal"
	var vp := vista.get_viewport()
	if vp:
		vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED if id == "chapado" else Viewport.DEBUG_DRAW_DISABLED
	var cel: MeshInstance3D = vista.camera.get_node_or_null("CMCel") if vista.camera else null
	if id == "cel" and cel == null and vista.camera:
		cel = MeshInstance3D.new()
		cel.name = "CMCel"
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		cel.mesh = q
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SHADER_CEL
		m.shader = sh
		m.render_priority = Material.RENDER_PRIORITY_MIN
		cel.material_override = m
		cel.extra_cull_margin = 16384.0
		cel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vista.camera.add_child(cel)
	if cel:
		cel.visible = id == "cel"
	reaplicar(vista)


static func modo(vista: CMVista) -> String:
	return str(vista.get_meta("cm_modo_vista", "normal"))


## Depois de reconstruir o mapa: as instâncias novas também ficam translúcidas no raio-X.
static func reaplicar(vista: CMVista) -> void:
	var t := RAIO_X if modo(vista) == "raio_x" else 0.0
	if t == 0.0 and not vista.get_meta("cm_raio_x_aplicado", false):
		return
	vista.set_meta("cm_raio_x_aplicado", t > 0.0)
	if vista.raiz_mapa:
		_transparencia(vista.raiz_mapa, t)


static func _transparencia(n: Node, t: float) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).transparency = t
		_transparencia(c, t)
