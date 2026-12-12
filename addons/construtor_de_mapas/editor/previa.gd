@tool
class_name CMPrevia
extends RefCounted
## Arte das prévias (desenhar bloco, esticar, Vão, área, colocar objeto) no estilo do overlay: plano,
## pastel e fino. Preenchimento bem leve (14%) que não esconde a malha de trás, arestas finas em espaço
## de tela (CMOverlay), "L" nos cantos e, no Vão, uma hachura diagonal sutil. A parte que fica atrás de
## outros objetos aparece como silhueta (preenchimento fraco e aresta translúcida), para ver o que se
## arrasta por trás das paredes.
##
## Ações: "construir" (cor de seleção), "vao" (rosa, hachurado), "espaco" (só espaçamento/área, verde
## água), "mover" (o que se arrasta) e "invalido" (onde não dá).

const CORES := {
	"construir": Color("ffbf73"),
	"vao": Color("f49ac2"),
	"espaco": Color("8fd9c4"),
	"mover": Color("ffbf73"),
	"invalido": Color("ef8a7a"),
}
const ALFA := 0.14            # preenchimento
const ALFA_SILHUETA := 0.07   # o mesmo preenchimento atrás de tudo
const LARGURA := 1.25         # arestas (px a 100%)
const LARGURA_L := 2.5        # os "L" dos cantos
const FANTASMA_ARESTA := 0.4  # aresta escondida atrás de outro objeto

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix%s;
uniform vec4 cor : source_color = vec4(1.0);
uniform float alfa = 0.14;
uniform float hachura = 0.0;
uniform float escala = 1.0;
uniform float borda = 0.0;   // silhueta: reforça o contorno (fresnel) para ler a forma atrás das paredes
void fragment() {
	float a = alfa;
	if (hachura > 0.5) {
		// Listras diagonais em espaço de tela (mesma espessura de perto e de longe).
		float t = fract((FRAGCOORD.x + FRAGCOORD.y) / (9.0 * escala));
		a += 0.16 * (1.0 - smoothstep(0.28, 0.36, t)) * smoothstep(0.0, 0.08, t);
	}
	if (borda > 0.0) {
		float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		a += borda * pow(f, 3.0);
	}
	ALBEDO = cor.rgb;
	ALPHA = a;
}
"""

static var _mats := {}
static var _shaders := {}


static func cor(acao: String) -> Color:
	return CORES.get(acao, CORES["construir"])


static func _shader(atras: bool) -> Shader:
	if not _shaders.has(atras):
		var s := Shader.new()
		s.code = SHADER % [", depth_test_disabled" if atras else ""]
		_shaders[atras] = s
	return _shaders[atras]


## Preenchimento da prévia: a passada normal (com profundidade) e, no next_pass, a silhueta sem
## profundidade (a parte escondida aparece fraca). Um material por ação, guardado.
static func material(acao: String) -> ShaderMaterial:
	var chave := "%s|%s" % [acao, CMTema.escala]
	if _mats.has(chave):
		return _mats[chave]
	var c := cor(acao)
	var m := ShaderMaterial.new()
	m.shader = _shader(false)
	m.render_priority = 2
	m.set_shader_parameter("cor", c)
	m.set_shader_parameter("alfa", ALFA)
	m.set_shader_parameter("hachura", 1.0 if acao == "vao" else 0.0)
	m.set_shader_parameter("escala", CMTema.escala)
	var s := ShaderMaterial.new()
	s.shader = _shader(true)
	s.render_priority = 1
	s.set_shader_parameter("cor", c)
	s.set_shader_parameter("alfa", ALFA_SILHUETA)
	s.set_shader_parameter("escala", CMTema.escala)
	s.set_shader_parameter("borda", 0.25)
	m.next_pass = s
	_mats[chave] = m
	return m


## Silhueta do que se arrasta (material_overlay sem profundidade): uma tinta leve na cor da seleção e
## o contorno reforçado; a parte atrás das paredes aparece só assim.
static func material_silhueta() -> ShaderMaterial:
	var chave := "silhueta|%s" % CMTema.escala
	if not _mats.has(chave):
		var s := ShaderMaterial.new()
		s.shader = _shader(true)
		s.render_priority = 1
		s.set_shader_parameter("cor", cor("mover"))
		s.set_shader_parameter("alfa", 0.08)
		s.set_shader_parameter("escala", CMTema.escala)
		s.set_shader_parameter("borda", 0.45)
		_mats[chave] = s
	return _mats[chave]


## Liga ou desliga a silhueta nos objetos (as geometrias de cada nó). Guarda e devolve o overlay que
## cada geometria já tinha.
static func silhueta(nos: Array, ligar: bool) -> void:
	for n in nos:
		if not (n is Node) or not is_instance_valid(n):
			continue
		for gi in CMMateriais._geometrias(n):
			if ligar:
				if not gi.has_meta("cm_overlay_antes"):
					gi.set_meta("cm_overlay_antes", gi.material_overlay)
				gi.material_overlay = material_silhueta()
			elif gi.has_meta("cm_overlay_antes"):
				gi.material_overlay = gi.get_meta("cm_overlay_antes")
				gi.remove_meta("cm_overlay_antes")


## Desenha a prévia em `pai`: a malha (local) em `xf` com o preenchimento da ação, as arestas vivas
## dela em 2D e os "L" nos cantos da caixa `caixa_local` (no espaço da malha). Devolve o nó raiz.
static func criar(pai: Node, mesh: Mesh, xf: Transform3D, acao: String, caixa_local: AABB) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Previa"
	raiz.set_meta("cm_previa", acao)
	raiz.transform = xf
	pai.add_child(raiz)
	var corpo := MeshInstance3D.new()
	corpo.mesh = mesh
	corpo.material_override = material(acao)
	corpo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raiz.add_child(corpo)
	var c := cor(acao)
	var pares := arestas_vivas(mesh)
	if pares.size() >= 2:
		var n := pares.size() / 2
		var cores := PackedColorArray()
		cores.resize(n)
		cores.fill(Color(c.lightened(0.15), 0.95))
		var larg := PackedFloat32Array()
		larg.resize(n)
		larg.fill(LARGURA)
		CMOverlay.adicionar(raiz, CMOverlay.malha_linhas(pares, cores, larg), "linha", false, FANTASMA_ARESTA, 6)
	var cantos := cantos_l(caixa_local)
	var nl := cantos.size() / 2
	var cl := PackedColorArray()
	cl.resize(nl)
	cl.fill(c.lightened(0.3))
	var ll := PackedFloat32Array()
	ll.resize(nl)
	ll.fill(LARGURA_L)
	CMOverlay.adicionar(raiz, CMOverlay.malha_linhas(cantos, cl, ll), "linha", false, FANTASMA_ARESTA, 7)
	return raiz


## Os "L" dos 8 cantos: em cada canto, três traços curtos ao longo das arestas que saem dele.
static func cantos_l(a: AABB) -> PackedVector3Array:
	var r := PackedVector3Array()
	var t := Vector3(minf(a.size.x * 0.22, 0.35), minf(a.size.y * 0.22, 0.35), minf(a.size.z * 0.22, 0.35))
	for i in 8:
		var p := Vector3(a.end.x if i & 1 else a.position.x, a.end.y if i & 2 else a.position.y, a.end.z if i & 4 else a.position.z)
		var s := Vector3(-1.0 if i & 1 else 1.0, -1.0 if i & 2 else 1.0, -1.0 if i & 4 else 1.0)
		for e in [Vector3(t.x * s.x, 0, 0), Vector3(0, t.y * s.y, 0), Vector3(0, 0, t.z * s.z)]:
			if e.length() > 0.0001:
				r.append(p)
				r.append(p + e)
	return r


## Arestas "vivas" de uma malha (pares a0, b0, a1, b1…): as de borda e as entre faces com mais de 30°
## de diferença, como o contorno do Blender; as diagonais das faces planas ficam de fora.
static func arestas_vivas(mesh: Mesh, angulo: float = 30.0) -> PackedVector3Array:
	var r := PackedVector3Array()
	if mesh == null:
		return r
	var lim := cos(deg_to_rad(angulo))
	var normais := {}   # aresta (chave dos dois pontos ordenados) -> [a, b, normais...]
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var tris := PackedInt32Array()
		if idx is PackedInt32Array and idx.size() > 0:
			tris = idx
		else:
			tris.resize(v.size())
			for i in v.size():
				tris[i] = i
		for t in range(0, tris.size() - 2, 3):
			var p := [v[tris[t]], v[tris[t + 1]], v[tris[t + 2]]]
			var nf: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
			if nf.length_squared() < 1e-12:
				continue
			nf = nf.normalized()
			for k in 3:
				var a: Vector3 = p[k]
				var b: Vector3 = p[(k + 1) % 3]
				var ka := a.snappedf(0.0005)
				var kb := b.snappedf(0.0005)
				var chave := [ka, kb] if str(ka) < str(kb) else [kb, ka]
				var ch := str(chave)
				if not normais.has(ch):
					normais[ch] = [a, b]
				normais[ch].append(nf)
	for ch in normais:
		var e: Array = normais[ch]
		var viva := e.size() == 3   # só uma face: borda
		for i in range(2, e.size()):
			for j in range(i + 1, e.size()):
				if (e[i] as Vector3).dot(e[j]) < lim:
					viva = true
		if viva:
			r.append(e[0])
			r.append(e[1])
	return r
