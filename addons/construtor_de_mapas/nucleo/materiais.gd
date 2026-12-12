@tool
class_name CMMateriais
extends RefCounted
## Materiais de gray box, fantasma e realce. Um por cor, guardados em cache.

const COR_DESTAQUE := Color("5aa9e6")

const SHADER_GRAYBOX := """
shader_type spatial;
uniform vec3 cor : source_color = vec3(0.55);
uniform float passo = 1.0;
uniform float alfa = 1.0;
instance uniform float realce = 0.0;
instance uniform float selecao = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float linha(vec2 p, float s) {
	vec2 q = p / s;
	vec2 g = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-4));
	return 1.0 - min(min(g.x, g.y), 1.0);
}
void fragment() {
	vec3 n = abs(wnorm);
	vec2 uv = n.y > 0.5 ? wpos.xz : (n.x > 0.5 ? wpos.zy : wpos.xy);
	float l = max(linha(uv, passo) * 0.5, linha(uv, passo * 4.0) * 0.8);
	vec3 c = cor * (1.0 - l * 0.22);
	c *= n.y > 0.5 ? 1.0 : (n.x > 0.5 ? 0.84 : 0.92);
	// Mais volume: o pé de cada parede escurece de leve (oclusão falsa) e a borda de cima clareia.
	float pe = clamp(1.0 - wpos.y * 0.9, 0.0, 1.0) * (1.0 - n.y);
	c *= 1.0 - pe * 0.16;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	c += vec3(0.05, 0.06, 0.08) * rim;
	vec3 azul = vec3(0.35, 0.66, 0.9);
	c = mix(c, azul, clamp(selecao * 0.35 + realce * 0.18, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.92;
	EMISSION = azul * (selecao * 0.10 + realce * 0.06);
	//ALPHA
}
"""

const SHADER_REALCE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
instance uniform float realce = 0.0;
instance uniform float selecao = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float k = realce * 0.45 + selecao;
	ALBEDO = vec3(0.35, 0.66, 0.9) * (f * 0.9 + 0.12) * k;
}
"""

## Terreno (escultura): a cor vem do vértice e o realce de seleção é o mesmo dos outros objetos.
const SHADER_TERRENO := """
shader_type spatial;
instance uniform float realce = 0.0;
instance uniform float selecao = 0.0;
vec3 srgb_linear(vec3 c) {
	return mix(pow((c + 0.055) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}
void fragment() {
	vec3 c = srgb_linear(COLOR.rgb);
	vec3 azul = vec3(0.35, 0.66, 0.9);
	c = mix(c, azul, clamp(selecao * 0.06 + realce * 0.03, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
	EMISSION = azul * (selecao * 0.06 + realce * 0.03);
}
"""

static var _terreno: ShaderMaterial
static var _graybox := {}
static var _shader_gb: Shader
static var _realce: ShaderMaterial
static var _fantasma: StandardMaterial3D
static var _fantasma_ruim: StandardMaterial3D
static var _vao: ShaderMaterial
static var _area: StandardMaterial3D


static func graybox(cor: Color, passo: float = 1.0) -> ShaderMaterial:
	var chave := "%s|%s" % [cor.to_html(false), passo]
	if _graybox.has(chave):
		return _graybox[chave]
	if _shader_gb == null:
		_shader_gb = Shader.new()
		_shader_gb.code = SHADER_GRAYBOX
	var m := ShaderMaterial.new()
	m.shader = _shader_gb
	m.set_shader_parameter("cor", cor)
	m.set_shader_parameter("passo", passo)
	_graybox[chave] = m
	return m


static var _por_caminho := {}


## A especificação de material do bloco: um recurso do projeto ("res://…") ou o nome de um material do kit.
static func spec_do_bloco(b: Dictionary) -> String:
	var r := str(b.get("material_res", ""))
	return r if r != "" else str(b.get("material", "cinza"))


## Especificação → Material. "res://….tres/.material/.res" (qualquer Material, inclusive ShaderMaterial),
## "res://….gdshader" (vira um ShaderMaterial) ou o nome de um material do kit (gray box).
## Recurso que não abre vira o cinza do kit.
static func resolver(spec: String, kit: CMKit, passo: float = 1.0) -> Material:
	if CMPastas.eh_arquivo(spec):
		if _por_caminho.has(spec):
			return _por_caminho[spec]
		var m: Material = null
		if ResourceLoader.exists(spec):
			var rec = load(spec)
			if rec is Material:
				m = rec
			elif rec is Shader:
				var sm := ShaderMaterial.new()
				sm.shader = rec
				m = sm
		if m == null:
			return graybox(kit.cor("cinza") if kit else Color("8a8f98"), passo)
		_por_caminho[spec] = m
		return m
	return graybox(kit.cor(spec) if kit else Color("8a8f98"), passo)


## Esquece os recursos já abertos e a lista de materiais do projeto (depois de editar um .tres).
static func limpar_recursos() -> void:
	_por_caminho.clear()
	_lista_recursos.clear()


static var _lista_recursos: Array = []
static var _amostras_cor := {}


## O arquivo é um material? .gdshader sempre; .tres/.material pelo tipo no cabeçalho do texto.
static func eh_material(caminho: String) -> bool:
	return tipo_de_recurso(caminho) != ""


## "material" (Standard/ORM), "shader" (ShaderMaterial ou .gdshader) ou "" (não é material 3D).
static func tipo_de_recurso(caminho: String) -> String:
	var ext := caminho.get_extension().to_lower()
	if ext == "gdshader":
		return "shader"
	if ext != "tres" and ext != "material" and ext != "res":
		return ""
	# No projeto exportado o .tres vira binário (e some da pasta): aí só carregando para saber o que é.
	if OS.has_feature("template") and caminho.begins_with("res://"):
		var r: Resource = load(caminho) if ResourceLoader.exists(caminho) else null
		if r is ShaderMaterial:
			return "shader"
		return "material" if r is BaseMaterial3D else ""
	var f := FileAccess.open(caminho, FileAccess.READ)
	if f == null:
		return ""
	var linha := f.get_line()
	f.close()
	if not linha.begins_with("[gd_resource"):
		return ""
	var i := linha.find("type=\"")
	if i < 0:
		return ""
	var t := linha.substr(i + 6, linha.find("\"", i + 6) - i - 6)
	if t == "ShaderMaterial":
		return "shader"
	if t in ["StandardMaterial3D", "ORMMaterial3D"]:
		return "material"
	return ""


## Materiais do projeto (res://), com nome e tipo, para o seletor: [{spec, nome, tipo, pasta}].
## Pula pastas ocultas e limita a busca para não travar num projeto grande.
static func listar_recursos(forcar: bool = false) -> Array:
	if not forcar and not _lista_recursos.is_empty():
		return _lista_recursos
	_lista_recursos = []
	var visitados := [0]
	_varrer("res://", _lista_recursos, visitados, 0)
	if CMPastas.app:
		_varrer(CMPastas.materiais(), _lista_recursos, visitados, 0)   # texturas importadas pelo usuário
	_lista_recursos.sort_custom(func(a, b): return str(a["nome"]).naturalnocasecmp_to(str(b["nome"])) < 0)
	return _lista_recursos


static func _varrer(pasta: String, saida: Array, visitados: Array, fundo: int) -> void:
	if fundo > 12 or visitados[0] > 4000:
		return
	for e in CMPastas.listar(pasta):
		var nome: String = e["nome"]
		var cam := pasta.path_join(nome)
		if e["pasta"]:
			_varrer(cam, saida, visitados, fundo + 1)
		else:
			visitados[0] += 1
			var t := tipo_de_recurso(cam)
			if t != "":
				saida.append({"spec": cam, "nome": nome.get_basename(), "tipo": t, "pasta": pasta.trim_prefix("res://").trim_suffix("/")})


## Esfera de amostra de uma cor (a mesma do painel: sombra embaixo, brilho em cima), em cache.
static func amostra_cor(cor: Color, tam: int = 64) -> ImageTexture:
	var chave := "%s|%d" % [cor.to_html(false), tam]
	if _amostras_cor.has(chave):
		return _amostras_cor[chave]
	var img := Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	var c := Vector2(tam, tam) * 0.5
	var r := tam * 0.5 - 2.0
	var luz := Vector3(-0.45, -0.55, 0.7).normalized()
	for y in tam:
		for x in tam:
			var p := (Vector2(x + 0.5, y + 0.5) - c) / r
			var d2 := p.length_squared()
			if d2 > 1.0:
				img.set_pixel(x, y, Color(cor.r, cor.g, cor.b, 0.0))
				continue
			var n := Vector3(p.x, p.y, sqrt(1.0 - d2))
			var difuso := clampf(n.dot(luz) * 0.5 + 0.5, 0.0, 1.0)
			var brilho := pow(clampf(n.dot(luz), 0.0, 1.0), 24.0) * 0.45
			var col := cor.darkened(0.38).lerp(cor.lightened(0.12), difuso) + Color(brilho, brilho, brilho, 0.0)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf((1.0 - sqrt(d2)) * r + 0.5, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_amostras_cor[chave] = tex
	return tex


static func terreno() -> ShaderMaterial:
	if _terreno == null:
		var sh := Shader.new()
		sh.code = SHADER_TERRENO
		_terreno = ShaderMaterial.new()
		_terreno.shader = sh
	return _terreno


static func vao() -> ShaderMaterial:
	if _vao == null:
		var s := Shader.new()
		s.code = SHADER_GRAYBOX.replace("shader_type spatial;", "shader_type spatial;\nrender_mode blend_mix, depth_draw_never, cull_disabled;").replace("//ALPHA", "ALPHA = alfa;")
		_vao = ShaderMaterial.new()
		_vao.shader = s
		_vao.set_shader_parameter("cor", Color("d9774b"))
		_vao.set_shader_parameter("alfa", 0.28)
	return _vao


static func realce() -> ShaderMaterial:
	if _realce == null:
		var s := Shader.new()
		s.code = SHADER_REALCE
		_realce = ShaderMaterial.new()
		_realce.shader = s
	return _realce


static func fantasma(valido: bool = true) -> StandardMaterial3D:
	if valido and _fantasma:
		return _fantasma
	if not valido and _fantasma_ruim:
		return _fantasma_ruim
	var m := StandardMaterial3D.new()
	var c := COR_DESTAQUE if valido else Color("d9774b")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c, 0.32)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	if valido:
		_fantasma = m
	else:
		_fantasma_ruim = m
	return m


static func area() -> StandardMaterial3D:
	if _area == null:
		_area = StandardMaterial3D.new()
		_area.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_area.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_area.albedo_color = Color(0.55, 0.85, 0.55, 0.18)
		_area.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _area


static func plano(cor: Color, emissao: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = 0.7
	if emissao > 0.0:
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = emissao
	return m


## Aplica o material de realce em todas as malhas de um nó (para modelos).
static func aplicar_realce(no: Node) -> void:
	for gi in _geometrias(no):
		if gi.material_overlay == null:
			gi.material_overlay = realce()


static func definir_realce(no: Node, realce_v: float, selecao_v: float) -> void:
	for gi in _geometrias(no):
		gi.set_instance_shader_parameter("realce", realce_v)
		gi.set_instance_shader_parameter("selecao", selecao_v)


static func _geometrias(no: Node) -> Array:
	var r: Array = []
	if no is GeometryInstance3D:
		r.append(no)
	for c in no.get_children():
		r.append_array(_geometrias(c))
	return r
