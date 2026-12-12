@tool
class_name CMOverlay
extends RefCounted
## Desenho do overlay 3D (arestas, vértices, faces, alças e gizmo) num estilo só, como o do Blender:
## espessura e tamanho fixos em pixels, borda suavizada e profundidade de verdade (o que está atrás de
## um bloco some, ou fica só um fantasma fraco). Tudo vai em ArrayMesh + shader: nada de um nó por
## vértice e nada de POINT_SIZE (que o D3D12 e vários drivers ignoram, deixando os pontos sumidos).

# --- paleta: tons pastel (pouca saturação, um pouco mais claros) e pouco contraste, para o overlay
# encaixar na cena em vez de riscar por cima dela ---------------------------------------
const ARESTA := Color(0.17, 0.19, 0.25, 0.5)
const VERTICE := Color("566074")
const SEL := Color("ffbf73")
const ATIVO := Color("fff6e8")
const FACE_SEL := Color(1.0, 0.78, 0.5, 0.22)
const FACE := Color(1.0, 1.0, 1.0, 0.0)
## Largura das linhas e raio dos pontos, em pixels a 100%: finos e discretos, como no Blender.
const LARGURA := 1.0
const LARGURA_SEL := 1.5
const LARGURA_GIZMO := 2.0
const RAIO_VERTICE := 3.0
const RAIO_VERTICE_SEL := 3.25
const RAIO_FACE := 2.5
## Alça: núcleo chapado na cor do eixo (a das setas do gizmo) e anel claro.
const RAIO_ALCA := 10.5
## Formas dos pontos (UV2.y).
const DISCO := 0.0          # vértice: cor plana com aro fino um pouco mais escuro (vértices, pontos de face)
const ALCA := 1.0           # núcleo na cor plana e anel claro (alças, pontos de muro)
const LOSANGO := 2.0        # losango no mesmo estilo (ponto novo no meio do muro)
const ANEL := 3.0           # só o aro (centro do gizmo)
const HALO := 4.0           # vértice escolhido ou ativo: cor plana, sem o aro escuro
## Formas das marcas do gizmo (UV2.y): planas, voltadas para a tela, orientadas pelo eixo.
const SETA := 0.0
const QUADRADO := 1.0
## Quanto do que está escondido atrás da geometria ainda aparece.
const FANTASMA := 0.16

const _COMUM := """
uniform float escala = 1.0;
uniform float alfa = 1.0;
uniform float recuo = 0.003;
instance uniform vec4 tinta = vec4(1.0);
instance uniform float brilho = 0.0;   // realce (hover): só a cor plana um pouco mais clara
// Contorno escuro em volta (px): hoje ninguém liga (o pedido foi a forma só na cor plana); fica 0.
instance uniform float contorno = 0.0;
const vec3 COR_CONTORNO = vec3(0.07, 0.08, 0.11);
const float ALFA_CONTORNO = 0.85;
vec3 linear(vec3 c) {
	return mix(pow((c + 0.055) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}
vec4 vista(vec3 p, mat4 mv) {
	vec4 v = mv * vec4(p, 1.0);
	v.xyz *= 1.0 - recuo;   // um nada para a câmera: a linha não briga com a face onde está
	return v;
}
// Realce: a cor plana puxada um pouco para o branco (sem brilho borrado nem halo).
vec3 realcar(vec3 c, float k) {
	return mix(c, vec3(1.0), k * 0.45);
}
"""

const SHADER_LINHA := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix%s;
%s
varying float v_larg;
varying float v_meio;
void vertex() {
	vec4 va = vista(VERTEX, MODELVIEW_MATRIX);
	vec4 vb = vista(CUSTOM0.xyz, MODELVIEW_MATRIX);
	// Ponta atrás da câmera: puxa para o plano perto (senão a linha atravessa a tela).
	float perto = -0.06;
	if (va.z > perto && vb.z < perto) {
		va = mix(va, vb, (va.z - perto) / (va.z - vb.z));
	}
	vec4 ca = PROJECTION_MATRIX * va;
	vec4 cb = PROJECTION_MATRIX * vb;
	vec2 sa = ca.xy / ca.w * VIEWPORT_SIZE;
	vec2 sb = cb.xy / cb.w * VIEWPORT_SIZE;
	vec2 d = sb - sa;
	d = length(d) > 0.0001 ? normalize(d) : vec2(1.0, 0.0);
	vec2 n = vec2(-d.y, d.x);
	v_meio = UV2.x * escala * 0.5;
	v_larg = v_meio + 1.0 + contorno * escala;
	// UV2.y = 1: sem a pontinha além das pontas (polilinha longa: a sobra dobrava o alfa nas juntas).
	ca.xy += (n * UV.x * v_larg - d * (UV2.y > 0.5 ? 0.0 : v_meio + 1.0 + contorno * escala)) * 2.0 / VIEWPORT_SIZE * ca.w;
	POSITION = ca;
}
void fragment() {
	float dist = abs(UV.y) * v_larg;
	float k = contorno * escala;
	float miolo = clamp(v_meio + k + 1.0 - dist, 0.0, 1.0);
	float aro = k > 0.0 ? clamp(dist - v_meio - 0.5, 0.0, 1.0) : 0.0;
	ALBEDO = linear(mix(realcar(COLOR.rgb * tinta.rgb, brilho), COR_CONTORNO, aro));
	ALPHA = COLOR.a * tinta.a * miolo * alfa * mix(1.0, ALFA_CONTORNO, aro);
}
"""

const SHADER_PONTO := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix%s;
%s
instance uniform float escala_do_no = 1.0;
varying float v_r;
varying float v_m;
varying float v_brilho;
void vertex() {
	vec4 v = vista(VERTEX, MODELVIEW_MATRIX);
	vec4 c = PROJECTION_MATRIX * v;
	float s = mix(1.0, length(MODEL_MATRIX[0].xyz), escala_do_no);   // o tween de realce mexe na escala do nó
	v_r = UV2.x * escala * min(s, 1.1);
	v_brilho = max(brilho, clamp((s - 1.0) / 0.15, 0.0, 1.0));   // hover das alças: o tween mexe na escala
	v_m = (1.5 + contorno) * escala;
	c.xy += UV * (v_r + v_m) * 2.0 / VIEWPORT_SIZE * c.w;
	POSITION = c;
}
void fragment() {
	int forma = int(UV2.y + 0.5);
	vec2 p = UV * (v_r + v_m);
	float d = forma == 2 ? (abs(p.x) + abs(p.y)) * 0.7071 : length(p);
	float r = forma == 2 ? v_r * 0.92 : v_r;
	float k = contorno * escala;
	float fora = d - r - k;
	vec3 cor = COLOR.rgb * tinta.rgb;
	float a = clamp(0.5 - fora, 0.0, 1.0);
	float aro = k > 0.0 ? clamp(d - r + 0.5, 0.0, 1.0) : 0.0;
	vec3 c = realcar(cor, v_brilho);
	float borda = clamp(d - (r - 1.0 * escala) + 0.5, 0.0, 1.0);   // o anel de 1 px junto da borda
	if (forma == 3) {
		a -= clamp(0.5 - (d - (r - 1.5 * escala)), 0.0, 1.0);   // só o aro
	} else if (forma == 0) {
		c = mix(c, c * 0.55, borda * 0.8);   // vértice: aro fino um pouco mais escuro
	} else if (forma == 1) {
		// Alça: núcleo chapado na cor do eixo (a mesma das setas do gizmo) e um anel claro de 2 px.
		float anel = clamp(d - (r - 2.0 * escala) + 0.5, 0.0, 1.0);
		c = mix(c, vec3(0.97, 0.98, 1.0), anel);
	}   // losango: só a cor plana, sem aro
	c = mix(c, COR_CONTORNO, aro);
	float af = a * mix(1.0, ALFA_CONTORNO, aro);
	ALBEDO = linear(c);
	ALPHA = af * COLOR.a * tinta.a * alfa;
}
"""

## Marcas planas do gizmo (setas e quadradinhos): voltadas para a tela, com tamanho fixo em pixels e
## giradas para o eixo (CUSTOM0 = um ponto mais à frente no eixo). Nada de cone ou cubo com volume.
const SHADER_MARCA := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix%s;
%s
varying vec2 v_p;
varying float v_r;
varying float v_vis;
float lado(vec2 p, vec2 a, vec2 b) {
	vec2 e = normalize(b - a);
	return dot(p - a, vec2(e.y, -e.x));
}
void vertex() {
	vec4 va = vista(VERTEX, MODELVIEW_MATRIX);
	vec4 vb = vista(CUSTOM0.xyz, MODELVIEW_MATRIX);
	vec4 ca = PROJECTION_MATRIX * va;
	vec4 cb = PROJECTION_MATRIX * vb;
	vec2 dd = (cb.xy / cb.w - ca.xy / ca.w) * VIEWPORT_SIZE * 0.5;
	vec2 d = length(dd) > 0.0001 ? normalize(dd) : vec2(1.0, 0.0);
	vec2 n = vec2(-d.y, d.x);
	v_r = UV2.x * escala;
	// Eixo apontando para a câmera: a seta some aos poucos (o quadradinho fica).
	v_vis = UV2.y < 0.5 ? smoothstep(3.0, 10.0, length(dd)) : 1.0;
	v_p = UV * (v_r + (1.5 + contorno) * escala);
	ca.xy += (d * v_p.x + n * v_p.y) * 2.0 / VIEWPORT_SIZE * ca.w;
	POSITION = ca;
}
void fragment() {
	vec2 p = v_p;
	float r = v_r;
	float d;
	if (UV2.y < 0.5) {
		vec2 A = vec2(r, 0.0);
		vec2 B = vec2(-0.75 * r, 0.62 * r);
		vec2 C = vec2(-0.75 * r, -0.62 * r);
		d = max(max(lado(p, A, B), lado(p, B, C)), lado(p, C, A));
	} else {
		d = max(abs(p.x), abs(p.y)) - r * 0.72;
	}
	float k = contorno * escala;
	float a = clamp(0.5 - (d - k), 0.0, 1.0);
	float aro = k > 0.0 ? clamp(d + 0.5, 0.0, 1.0) : 0.0;
	ALBEDO = linear(mix(realcar(COLOR.rgb * tinta.rgb, brilho), COR_CONTORNO, aro));
	ALPHA = a * v_vis * COLOR.a * tinta.a * alfa * mix(1.0, ALFA_CONTORNO, aro);
}
"""

const SHADER_FACE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix%s;
%s
void vertex() {
	POSITION = PROJECTION_MATRIX * vista(VERTEX, MODELVIEW_MATRIX);
}
void fragment() {
	ALBEDO = linear(realcar(COLOR.rgb * tinta.rgb, brilho));
	ALPHA = COLOR.a * tinta.a * alfa;
}
"""

static var _mats := {}
static var _shaders := {}


## Um Shader por tipo e passe, dividido por todos os materiais (alfa e prioridade são do material):
## antes cada material compilava o seu, e entrar no modo edição pela primeira vez travava ~35 ms.
static func shader(tipo: String, atras: bool = false) -> Shader:
	var chave := "%s|%s" % [tipo, atras]
	if not _shaders.has(chave):
		var base: String = {"linha": SHADER_LINHA, "ponto": SHADER_PONTO, "face": SHADER_FACE, "marca": SHADER_MARCA}[tipo]
		var sh := Shader.new()
		sh.code = base % [", depth_test_disabled" if atras else "", _COMUM]
		_shaders[chave] = sh
	return _shaders[chave]


## Material de um tipo ("linha", "ponto", "face", "marca"); `atras` = passe sem profundidade (o fantasma ou,
## com alfa 1, o desenho por cima de tudo das alças e do gizmo).
static func material(tipo: String, atras: bool = false, alfa: float = 1.0, prioridade: int = 5) -> ShaderMaterial:
	var chave := "%s|%s|%s|%d|%s" % [tipo, atras, alfa, prioridade, CMTema.escala]
	if _mats.has(chave):
		return _mats[chave]
	var m := ShaderMaterial.new()
	m.shader = shader(tipo, atras)
	m.render_priority = prioridade
	m.set_shader_parameter("escala", CMTema.escala)
	m.set_shader_parameter("alfa", alfa)
	_mats[chave] = m
	return m


## Malha de linhas grossas: `pares` = pontas de cada segmento (a0, b0, a1, b1, …), uma cor e uma largura
## (px) por segmento.
static func malha_linhas(pares: PackedVector3Array, cores: PackedColorArray, larguras: PackedFloat32Array, pontas: bool = true) -> ArrayMesh:
	var n := pares.size() / 2
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	a.resize(n)
	b.resize(n)
	for i in n:
		a[i] = pares[i * 2]
		b[i] = pares[i * 2 + 1]
	return malha_faixas(a, b, cores, larguras, pontas)


## O mesmo com as pontas já separadas (`a[i]`–`b[i]`): o caminho rápido do modo edição. Os quatro cantos
## de cada faixa vão em quatro blocos seguidos (canto k do segmento i = vértice k*n + i), então tudo se
## monta com `append_array` e `fill`, sem laço por vértice em GDScript.
static func malha_faixas(a: PackedVector3Array, b: PackedVector3Array, cores: PackedColorArray, larguras: PackedFloat32Array, pontas: bool = true) -> ArrayMesh:
	var n := a.size()
	var m := ArrayMesh.new()
	if n == 0:
		return m
	# Pontas: dois cantos em a e dois em b; cada canto sabe da outra ponta (CUSTOM0) e, em UV.x, de
	# que lado da faixa fica (o sinal vira na ponta b, onde a direção da faixa se inverte). UV.y é o
	# lado para a borda suave.
	var vs := a + a + b + b
	var outra := b + b + a + a
	var w := PackedVector2Array()
	w.resize(n)
	for i in n:
		w[i] = Vector2(larguras[i], 0.0 if pontas else 1.0)
	var uv := _bloco2(Vector2(-1, -1), n) + _bloco2(Vector2(1, 1), n) + _bloco2(Vector2(1, -1), n) + _bloco2(Vector2(-1, 1), n)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_CUSTOM0] = outra.to_byte_array().to_float32_array()
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = w + w + w + w
	arr[Mesh.ARRAY_COLOR] = cores + cores + cores + cores
	arr[Mesh.ARRAY_INDEX] = _indices_quads(n)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.custom_aabb = m.get_aabb().grow(0.5)
	return m


## Malha de pontos (um quadradinho por ponto, a forma sai no shader): raio em px e forma por ponto.
static func malha_pontos(pos: PackedVector3Array, cores: PackedColorArray, raios: PackedFloat32Array, forma: float = DISCO) -> ArrayMesh:
	var uv2 := PackedVector2Array()
	uv2.resize(pos.size())
	for i in pos.size():
		uv2[i] = Vector2(raios[i], forma)
	return malha_pontos_uv2(pos, cores, uv2)


## O mesmo com UV2 já montado (raio em px, forma) por ponto; cantos em quatro blocos, como em
## `malha_faixas`.
static func malha_pontos_uv2(pos: PackedVector3Array, cores: PackedColorArray, uv2: PackedVector2Array) -> ArrayMesh:
	var n := pos.size()
	var m := ArrayMesh.new()
	if n == 0:
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos + pos + pos + pos
	arr[Mesh.ARRAY_TEX_UV] = _bloco2(Vector2(-1, -1), n) + _bloco2(Vector2(1, -1), n) + _bloco2(Vector2(-1, 1), n) + _bloco2(Vector2(1, 1), n)
	arr[Mesh.ARRAY_TEX_UV2] = uv2 + uv2 + uv2 + uv2
	arr[Mesh.ARRAY_COLOR] = cores + cores + cores + cores
	arr[Mesh.ARRAY_INDEX] = _indices_quads(n)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = m.get_aabb().grow(0.5)
	return m


## Marcas do gizmo: `pos` = centro, `para` = um ponto adiante no eixo (dá a direção na tela), raio em
## px e forma (SETA ou QUADRADO) por marca.
static func malha_marcas(pos: PackedVector3Array, para: PackedVector3Array, cores: PackedColorArray, uv2: PackedVector2Array) -> ArrayMesh:
	var n := pos.size()
	var m := ArrayMesh.new()
	if n == 0:
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos + pos + pos + pos
	arr[Mesh.ARRAY_CUSTOM0] = (para + para + para + para).to_byte_array().to_float32_array()
	arr[Mesh.ARRAY_TEX_UV] = _bloco2(Vector2(-1, -1), n) + _bloco2(Vector2(1, -1), n) + _bloco2(Vector2(-1, 1), n) + _bloco2(Vector2(1, 1), n)
	arr[Mesh.ARRAY_TEX_UV2] = uv2 + uv2 + uv2 + uv2
	arr[Mesh.ARRAY_COLOR] = cores + cores + cores + cores
	arr[Mesh.ARRAY_INDEX] = _indices_quads(n)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.custom_aabb = m.get_aabb().grow(0.5)
	return m


static func _bloco2(v: Vector2, n: int) -> PackedVector2Array:
	var r := PackedVector2Array()
	r.resize(n)
	r.fill(v)
	return r


## Índices de n quadradinhos com os cantos em blocos (0: i, 1: n+i, 2: 2n+i, 3: 3n+i). Guardados por n:
## enquanto se arrasta, o número de arestas e pontos não muda.
static var _quads := {}
static func _indices_quads(n: int) -> PackedInt32Array:
	if _quads.has(n):
		return _quads[n]
	var idx := PackedInt32Array()
	idx.resize(n * 6)
	for i in n:
		var j := i * 6
		idx[j] = i
		idx[j + 1] = n + i
		idx[j + 2] = 3 * n + i
		idx[j + 3] = i
		idx[j + 4] = 3 * n + i
		idx[j + 5] = 2 * n + i
	if _quads.size() > 16:
		_quads.clear()
	_quads[n] = idx
	return idx


## Triângulos chapados (faces escolhidas): `tri` de 3 em 3, uma cor por vértice.
static func malha_faces(tri: PackedVector3Array, cores: PackedColorArray) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = tri
	arr[Mesh.ARRAY_COLOR] = cores
	var m := ArrayMesh.new()
	if tri.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Põe a malha em `pai` com dois passes: a frente (com profundidade) e o fantasma do que está atrás.
## `por_cima` = sem profundidade e inteiro (alças e gizmo: sempre pegáveis).
static func adicionar(pai: Node, mesh: ArrayMesh, tipo: String, por_cima: bool = false, fantasma: float = FANTASMA, prioridade: int = 5) -> MeshInstance3D:
	if mesh.get_surface_count() == 0:
		return null
	var frente := MeshInstance3D.new()
	frente.mesh = mesh
	frente.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frente.material_override = material(tipo, por_cima, 1.0, prioridade + 1)
	if not por_cima and fantasma > 0.0:
		var atras := MeshInstance3D.new()
		atras.mesh = mesh
		atras.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		atras.material_override = material(tipo, true, fantasma, prioridade)
		pai.add_child(atras)
	pai.add_child(frente)
	return frente


## Desenha cada tipo de overlay (com e sem o passe por cima) uma vez, invisível e por 2 quadros, para
## o Godot compilar os pipelines na abertura e não no primeiro modo edição (travava ~100 ms o quadro).
static func aquecer(pai: Node) -> void:
	var p := PackedVector3Array([Vector3.ZERO, Vector3(0.01, 0, 0), Vector3(0, 0, 0.01)])
	var c := PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
	var malhas := {
		"linha": malha_linhas(PackedVector3Array([p[0], p[1]]), PackedColorArray([c[0]]), PackedFloat32Array([1.0])),
		"ponto": malha_pontos(PackedVector3Array([p[0]]), PackedColorArray([c[0]]), PackedFloat32Array([1.0])),
		"face": malha_faces(p, c),
		"marca": malha_marcas(PackedVector3Array([p[0]]), PackedVector3Array([p[1]]), PackedColorArray([c[0]]), PackedVector2Array([Vector2.ZERO])),
	}
	var no := Node3D.new()
	no.name = "AquecerOverlay"
	pai.add_child(no)
	for tipo in malhas:
		for por_cima in [false, true]:
			var mi := adicionar(no, malhas[tipo], tipo, por_cima)
			if mi:
				# Nunca cortado pelo frustum: o pipeline só compila se a malha for desenhada.
				for f in no.get_children():
					(f as GeometryInstance3D).extra_cull_margin = 16384.0
	await pai.get_tree().process_frame
	await pai.get_tree().process_frame
	no.queue_free()


## Um só ponto (alça) num nó próprio, na origem do nó: mexer na posição e na escala do nó vale.
static func alca(cor: Color, raio_px: float = RAIO_ALCA, forma: float = ALCA) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	# A cor vai na `tinta` (como nas peças do gizmo), não na cor do vértice: o mesmo caminho dá o mesmo tom.
	mi.mesh = malha_pontos(PackedVector3Array([Vector3.ZERO]), PackedColorArray([Color.WHITE]), PackedFloat32Array([raio_px]), forma)
	mi.set_instance_shader_parameter("tinta", cor)
	mi.custom_aabb = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	mi.material_override = material("ponto", true, 1.0, 8)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
