@tool
class_name CMVista
extends Node3D
## O mundo 3D do construtor: mapa gerado, grade, seleção, alças, ligações, fantasmas e feedback.

const SHADER_GRADE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float passo = 1.0;
uniform float modulo = 0.0;
uniform float alcance = 60.0;
uniform vec3 cursor = vec3(0.0);
uniform float cursor_ativo = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float linha(vec2 p, float s) {
	vec2 q = p / s;
	vec2 g = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-4));
	return 1.0 - min(min(g.x, g.y), 1.0);
}
void fragment() {
	vec2 p = wpos.xz;
	float l1 = linha(p, passo);
	float l4 = linha(p, modulo > 0.0 ? modulo : passo * 4.0);
	float d = length(wpos - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(alcance * 0.35, alcance, d);
	float c = distance(p, cursor.xz);
	float brilho = cursor_ativo * (1.0 - smoothstep(0.0, 3.5 * passo, c));
	float a = max(l1 * 0.06, l4 * 0.13) * fade + max(l1, l4) * brilho * 0.55;
	vec3 rgb = mix(vec3(1.0), vec3(0.35, 0.66, 0.9), clamp(brilho * 1.5, 0.0, 1.0));
	float ex = 1.0 - min(abs(wpos.z) / max(fwidth(wpos.z) * 1.2, 1e-4), 1.0);
	float ez = 1.0 - min(abs(wpos.x) / max(fwidth(wpos.x) * 1.2, 1e-4), 1.0);
	rgb = mix(rgb, vec3(0.85, 0.4, 0.38), ex * 0.8);
	rgb = mix(rgb, vec3(0.38, 0.55, 0.9), ez * 0.8);
	a = max(a, max(ex, ez) * 0.35 * fade);
	ALBEDO = rgb;
	ALPHA = a;
}
"""

const SHADER_LINHA := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform vec3 cor : source_color = vec3(0.35, 0.66, 0.9);
uniform float pulso = 0.0;
uniform float realce = 0.0;
void fragment() {
	float d = fract(UV.x * 1.6 - TIME * 1.4);
	float traco = smoothstep(0.55, 0.7, d) * (1.0 - smoothstep(0.85, 1.0, d));
	ALBEDO = cor * (0.55 + 0.7 * traco + realce * 0.4) + vec3(pulso);
}
"""

signal ativador_disparou(id: String)
## Uma peça de traço acabou de surgir (para o som da cascata). n = posição na fila.
signal peca_surgiu(n: int)

var cmd: CMComandos
var camera: CMCamera
var raiz_mapa: Node3D
var overlay: Node3D
var nos: Dictionary = {}
var escondidos: Dictionary = {}
## Abertura (portão) selecionada dentro do traço selecionado: {traco, indice} ou {}.
var parte_sel: Dictionary = {}
var selecao: Array = []
var hover_id: String = ""
var mostrar_todas_ligacoes: bool = false
var simulando: bool = false

var _grade: MeshInstance3D
var _mat_grade: ShaderMaterial
var _shader_linha: Shader
var _pegaveis: Array = []   # [{id, tipo, aabb}]
var _linhas: Node3D
var _marcadores: Node3D
var _alcas: Node3D
var _fantasma: Node3D
var _rotulo: Label3D
var rotulo_3d := false
var _mira: MeshInstance3D
var _pincel_no: MeshInstance3D
var _alca_hover: int = -1
var _ultima_camera := Transform3D()
var _ponto_hover := {}
var _previa_chave := ""


func _ready() -> void:
	_montar_ambiente()
	raiz_mapa = Node3D.new()
	raiz_mapa.name = "Mapa"
	add_child(raiz_mapa)
	overlay = Node3D.new()
	overlay.name = "Overlay"
	add_child(overlay)
	CMOverlay.aquecer(overlay)
	_linhas = Node3D.new()
	overlay.add_child(_linhas)
	_marcadores = Node3D.new()
	overlay.add_child(_marcadores)
	_alcas = Node3D.new()
	overlay.add_child(_alcas)
	_fantasma = Node3D.new()
	overlay.add_child(_fantasma)
	_rotulo = Label3D.new()
	_rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rotulo.no_depth_test = true
	_rotulo.fixed_size = true
	_rotulo.pixel_size = 0.0011
	_rotulo.font_size = 15
	_rotulo.outline_size = 6
	_rotulo.outline_modulate = Color(0, 0, 0, 0.7)
	_rotulo.modulate = Color.WHITE
	_rotulo.visible = false
	_rotulo.render_priority = 10
	# Quem desenha é a etiqueta 2D da tela (CMEtiquetaMedida, com fundo): o Label3D só guarda o texto,
	# a posição e a cor. Sem a tela (testes da vista sozinha) ele volta a aparecer com rotulo_3d.
	_rotulo.transparency = 0.0 if rotulo_3d else 1.0
	overlay.add_child(_rotulo)
	_mira = MeshInstance3D.new()
	var anel := TorusMesh.new()
	anel.inner_radius = 0.09
	anel.outer_radius = 0.13
	anel.rings = 24
	anel.ring_segments = 6
	_mira.mesh = anel
	_mira.material_override = _mat_unshaded(CMTema.DESTAQUE, 0.9)
	_mira.visible = false
	overlay.add_child(_mira)
	_shader_linha = Shader.new()
	_shader_linha.code = SHADER_LINHA
	camera = CMCamera.new()
	add_child(camera)
	camera.current = true


func _montar_ambiente() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var ceu := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("2a2c31")
	mat.sky_horizon_color = Color("3b3e45")
	mat.ground_horizon_color = Color("34363c")
	mat.ground_bottom_color = Color("1e1f22")
	mat.sun_angle_max = 0.0
	ceu.sky_material = mat
	e.background_mode = Environment.BG_SKY
	e.sky = ceu
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("aab4c4")
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	e.ssao_radius = 1.2
	e.ssao_intensity = 1.6
	e.glow_enabled = true
	e.glow_intensity = 0.4
	e.glow_bloom = 0.05
	env.environment = e
	add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-35), 0)
	sol.light_energy = 1.15
	sol.light_color = Color("fff4e6")
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 150.0
	add_child(sol)
	var contra := DirectionalLight3D.new()
	contra.rotation = Vector3(deg_to_rad(-25), deg_to_rad(145), 0)
	contra.light_energy = 0.25
	contra.light_color = Color("bcd2ff")
	add_child(contra)
	_grade = MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(1, 1)
	_grade.mesh = plano
	_mat_grade = ShaderMaterial.new()
	var s := Shader.new()
	s.code = SHADER_GRADE
	_mat_grade.shader = s
	_grade.material_override = _mat_grade
	_grade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grade)


## Snap suave: o que se vê (nós em G/R/S e arrasto, fantasma de bloco, alças de esticar) desliza
## até a casa da grade em ~70 ms em vez de pular. Só visual: mapa, Ctrl+Z, painel e export usam o
## valor alinhado na hora, e soltar assenta na hora. Mouse rápido encurta a suavização.
var suavizar := true
const SUAVE_TAU := 0.022   # s: ~95% do caminho em 3 tau (66 ms)
var _sv_xf := {}       # id -> {alvo: Transform3D, visto: Transform3D}
var _sv_bloco := {}    # {forma, giro, acao, alvo: AABB, visto: AABB}
var _sv_alcas := {}    # {alvo: AABB, visto: AABB, ativa}
var _sv_copia := {}    # id -> {alvo: Transform3D, visto: Transform3D, nos: [[nó, transform original]]}
var _sv_livre := {}    # chave -> {alvo: Transform3D, visto: Transform3D, aplicar: Callable}

## Prévia dos cortes durante o gesto. `gesto_base` é o bloco que o fantasma representa (esticar ou copiar com a
## alça, peça da Biblioteca); `gesto_substitui` diz se ele é o próprio bloco (esticar) ou um novo.
var cortes := CMPreviaCortes.new(self)
var gesto_base := {}
var gesto_substitui := false
var _cortes_sujo := false


## Quanto andar neste quadro rumo ao alvo: exponencial com tau, mais curto quanto mais longe.
func _sv_fator(dt: float, distancia: float) -> float:
	var tau := SUAVE_TAU / (1.0 + distancia / maxf(passo() * 3.0, 0.001))
	return 1.0 - exp(-dt / tau)


func _sv_aabb(visto: AABB, alvo: AABB, dt: float) -> AABB:
	var d := visto.position.distance_to(alvo.position) + visto.end.distance_to(alvo.end)
	if d < 0.0005:
		return alvo
	var k := _sv_fator(dt, d)
	if d * (1.0 - k) < 0.002:
		return alvo   # o resto é menor que um pixel: assenta exato
	var p0 := visto.position.lerp(alvo.position, k)
	return AABB(p0, visto.end.lerp(alvo.end, k) - p0)


## Entre duas transformações: com cisalhamento no destino (esticar um bloco girado em eixos que não são os dele), as
## colunas da base vão em linha reta, porque interpolate_with decompõe em giro e escala e nunca chega lá.
static func _interpolar_xf(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
	var bs := b.basis
	if absf(bs.x.normalized().dot(bs.y.normalized())) + absf(bs.x.normalized().dot(bs.z.normalized())) + absf(bs.y.normalized().dot(bs.z.normalized())) > 0.001:
		return Transform3D(Basis(a.basis.x.lerp(bs.x, k), a.basis.y.lerp(bs.y, k), a.basis.z.lerp(bs.z, k)), a.origin.lerp(b.origin, k))
	return a.interpolate_with(b, k)


func _suavizar(dt: float) -> void:
	if not _sv_xf.is_empty():
		var mexeu := false
		for id in _sv_xf:
			var sv: Dictionary = _sv_xf[id]
			var alvo: Transform3D = sv["alvo"]
			var visto: Transform3D = sv["visto"]
			if visto == alvo or not nos.has(id) or not is_instance_valid(nos[id]) or not _xf_originais.has(id):
				continue
			var d := visto.origin.distance_to(alvo.origin) + (visto.basis.x - alvo.basis.x).length() \
				+ (visto.basis.y - alvo.basis.y).length() + (visto.basis.z - alvo.basis.z).length()
			var k := _sv_fator(dt, d)
			visto = alvo if d * (1.0 - k) < 0.002 else _interpolar_xf(visto, alvo, k)
			sv["visto"] = visto
			nos[id].global_transform = visto * _xf_originais[id]
			mexeu = true
		if mexeu:
			desenhar_pontilhado(_sv_xf.keys())
			_cortes_sujo = true
	if not _sv_bloco.is_empty() and _sv_bloco["visto"] != _sv_bloco["alvo"]:
		_cortes_sujo = true
		_sv_bloco["visto"] = _sv_aabb(_sv_bloco["visto"], _sv_bloco["alvo"], dt)
		_desenhar_fantasma_bloco()
	for id in _sv_copia:
		if _sv_deslizar(_sv_copia[id], dt):
			_por_copia(_sv_copia[id])
			_cortes_sujo = true
	for chave in _sv_livre.keys():
		var livre: Dictionary = _sv_livre.get(chave, {})
		if not livre.is_empty() and _sv_deslizar(livre, dt):
			(livre["aplicar"] as Callable).call(livre["visto"])
	if not _sv_alcas.is_empty() and _sv_alcas["visto"] != _sv_alcas["alvo"]:
		_sv_alcas["visto"] = _sv_aabb(_sv_alcas["visto"], _sv_alcas["alvo"], dt)
		_por_alcas(_sv_alcas["visto"], _sv_alcas["ativa"])


## Um passo do visto rumo ao alvo (transformações); falso se já está lá.
func _sv_deslizar(sv: Dictionary, dt: float) -> bool:
	var alvo: Transform3D = sv["alvo"]
	var visto: Transform3D = sv["visto"]
	if visto == alvo:
		return false
	var d := visto.origin.distance_to(alvo.origin) + (visto.basis.x - alvo.basis.x).length() \
		+ (visto.basis.y - alvo.basis.y).length() + (visto.basis.z - alvo.basis.z).length()
	var k := _sv_fator(dt, d)
	sv["visto"] = alvo if d * (1.0 - k) < 0.002 else visto.interpolate_with(alvo, k)
	return true


func _por_copia(sv: Dictionary) -> void:
	for par in sv["nos"]:
		if is_instance_valid(par[0]):
			(par[0] as Node3D).global_transform = (sv["visto"] as Transform3D) * (par[1] as Transform3D)


## Snap suave para o que não é nó pronto (vértices em edição, pontos de traço, portões): `aplicar` recebe a
## transformação suavizada a cada quadro até chegar em `alvo`. A 1ª chamada de cada `chave` vai direto.
func suavizar_para(chave: String, alvo: Transform3D, aplicar: Callable) -> void:
	var visto: Transform3D = _sv_livre[chave]["visto"] if suavizar and _sv_livre.has(chave) else alvo
	_sv_livre[chave] = {"alvo": alvo, "visto": visto, "aplicar": aplicar}
	aplicar.call(visto)


## Fim do arraste: assenta na hora (quem chamou grava o valor exato). Sem `chave`, todas.
func suavizar_fim(chave: String = "") -> void:
	if chave == "":
		_sv_livre.clear()
	else:
		_sv_livre.erase(chave)


## Junta o estado do gesto (o que está na tela, já suavizado; o alvo, se gerar estiver pesado) e refaz os cortes.
func atualizar_cortes() -> void:
	_cortes_sujo = false
	if _sv_xf.is_empty() and _sv_copia.is_empty() and _sv_bloco.is_empty():
		cortes.fim()
		return
	var qual := "alvo" if cortes.pesado() else "visto"
	var mudados := {}
	var novos: Array = []
	var fora: Array = []
	for id in _sv_xf:
		if cmd.mapa.tipo_de(id) == "blocos":
			var bt := CMPreviaCortes.transformado(cmd.mapa.achar(id), _sv_xf[id][qual])
			if not bt.is_empty():
				mudados[id] = bt
	for id in _sv_copia:
		if cmd.mapa.tipo_de(id) != "blocos":
			continue
		var bc := CMPreviaCortes.transformado(cmd.mapa.achar(id), _sv_copia[id][qual])
		if bc.is_empty():
			continue
		if gesto_substitui and str(gesto_base.get("id", "")) == id:
			mudados[id] = bc
			fora.append(id)
		else:
			bc = bc.duplicate()
			bc["id"] = "previa_" + id
			novos.append(bc)
	if not _sv_bloco.is_empty() and _sv_bloco["acao"] != "espaco":
		var caixa: AABB = _sv_bloco["alvo" if cortes.pesado() else "visto"]
		var bf: Dictionary = gesto_base.duplicate() if not gesto_base.is_empty() else {"forma": _sv_bloco["forma"], "giro": _sv_bloco["giro"]}
		bf["min"] = CMMapa.arr(caixa.position)
		bf["max"] = CMMapa.arr(caixa.end)
		if gesto_substitui:
			mudados[str(bf["id"])] = bf
			if not bf.has("modelo"):   # o modelo se refaz ao vivo (CMPreviaCortes), sem caixa fantasma no lugar
				fora.append(str(bf["id"]))
		else:
			bf["id"] = "previa_novo"
			novos.append(bf)
	cortes.atualizar(mudados, novos, fora)


func fim_cortes() -> void:
	gesto_base = {}
	gesto_substitui = false
	_cortes_sujo = false
	cortes.fim()


func _process(dt: float) -> void:
	_suavizar(dt)
	if _cortes_sujo and cortes.pode_agora():
		atualizar_cortes()
	elif not _cortes_sujo:
		cortes.acabar()
	if camera == null:
		return
	var alcance := clampf(camera.distancia * 4.0, 30.0, 1500.0)
	_grade.scale = Vector3(alcance * 2.0, 1, alcance * 2.0)
	var p := passo()
	_grade.position = Vector3(snappedf(camera.pivo.x, p * 4.0), 0.0, snappedf(camera.pivo.z, p * 4.0))
	_mat_grade.set_shader_parameter("alcance", alcance)
	_mat_grade.set_shader_parameter("passo", p)
	_mat_grade.set_shader_parameter("modulo", modulo())
	var xf := camera.global_transform
	if xf != _ultima_camera:
		_ultima_camera = xf
		_reposicionar_alcas()
		_escalar_pontos_edicao()
	_ajustar_gizmo()


func _ajustar_gizmo() -> void:
	if _gizmo and _gizmo.visible:
		_gizmo.transform = Transform3D(gizmo_base * Basis.from_scale(Vector3.ONE * gizmo_tamanho()), gizmo_pos)
		if is_instance_valid(_anel_tela):
			_anel_tela.basis = gizmo_base.inverse() * camera.global_basis   # o anel de fora fica de frente para a tela


## Reaplica posição e tamanho fixo na tela de alças, pontos de edição e gizmo sem esperar a câmera
## mexer (chamado a cada mudança de seleção, modo ou dados).
func atualizar_visual() -> void:
	if camera == null:
		return
	_ultima_camera = camera.global_transform
	_reposicionar_alcas()
	_escalar_pontos_edicao()
	_ajustar_gizmo()


## Caixa das alças: o bloco sozinho ou a caixa de várias peças selecionadas (null se não tem alças).
func caixa_alcas():
	if simulando or selecao.is_empty() or not _xf_originais.is_empty() or modo_edicao or not mostrar_alcas:
		return null
	if selecao.size() == 1:
		if cmd.mapa.tipo_de(selecao[0]) != "blocos":
			return null
		return CMMapa.aabb_bloco(cmd.mapa.achar(selecao[0]))
	var a := caixa_selecao()
	return a if a.size.length() > 0.01 else null


func _reposicionar_alcas() -> void:
	if _alcas.get_child_count() != EIXOS.size():
		return
	var ca = caixa_alcas()
	if ca == null:
		return
	var a: AABB = ca
	for i in EIXOS.size():
		_aplicar_alca(_alcas.get_child(i), a, i)


func passo() -> float:
	return cmd.mapa.grade_passo() if cmd else 1.0


## Módulo do kit (linhas fortes da grade). 0 = 4 passos.
func modulo() -> float:
	return float(cmd.mapa.dados.get("grade", {}).get("modulo", 0.0)) if cmd else 0.0


## Círculo do pincel de props: segue a superfície dos blocos em volta de `pos`.
## `no_malha`: em vez dos blocos do mapa, o círculo segue a malha desse nó (o terreno, mesmo durante o arrasto).
func mostrar_pincel(pos: Vector3, normal: Vector3, raio: float, cor: Color, no_malha: Node3D = null) -> void:
	if _pincel_no == null:
		_pincel_no = MeshInstance3D.new()
		_pincel_no.name = "PincelProps"
		_pincel_no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := _mat_unshaded(Color.WHITE, 0.95, true)
		mat.vertex_color_use_as_albedo = true
		_pincel_no.material_override = mat
		_pincel_no.mesh = ImmediateMesh.new()
		overlay.add_child(_pincel_no)
	_pincel_no.visible = true
	var sup := CMPincel.superficie(cmd.mapa) if no_malha == null else {}
	var t1 := normal.cross(Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT).normalized()
	var t2 := normal.cross(t1).normalized()
	var im: ImmediateMesh = _pincel_no.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var n := 64
	for i in n + 1:
		var a := TAU * float(i) / n
		var p := pos + t1 * (cos(a) * raio) + t2 * (sin(a) * raio)
		var ro := p + normal * (raio * 0.75 + 0.25)
		var h := {}
		if no_malha == null:
			h = CMPincel.raio(sup, ro, -normal, raio * 1.5 + 0.5)
		elif is_instance_valid(no_malha):
			var fm := _raio_malha(no_malha, ro, -normal)
			if not fm.is_empty() and fm["t"] < raio * 1.5 + 0.5:
				h = {"pos": ro - normal * float(fm["t"]), "normal": fm["n"]}
		var q: Vector3 = (h["pos"] + h["normal"] * 0.03) if not h.is_empty() else (p + normal * 0.03)
		im.surface_set_color(Color(cor, 0.95 if not h.is_empty() else 0.3))
		im.surface_add_vertex(q)
	im.surface_end()
	# Cruz no centro e a direção da normal.
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var c := Color(cor, 0.9)
	for d in [t1, t2]:
		im.surface_set_color(c)
		im.surface_add_vertex(pos + normal * 0.03 - d * 0.12)
		im.surface_set_color(c)
		im.surface_add_vertex(pos + normal * 0.03 + d * 0.12)
	im.surface_set_color(c)
	im.surface_add_vertex(pos + normal * 0.03)
	im.surface_set_color(c)
	im.surface_add_vertex(pos + normal * (0.03 + minf(raio * 0.4, 1.0)))
	im.surface_end()


func limpar_pincel() -> void:
	if _pincel_no != null:
		_pincel_no.visible = false


func definir_cursor(pos, ativo: bool, normal := Vector3.UP) -> void:
	_mat_grade.set_shader_parameter("cursor_ativo", 1.0 if ativo else 0.0)
	if pos is Vector3:
		_mat_grade.set_shader_parameter("cursor", pos)
	_mira.visible = ativo and pos is Vector3
	if pos is Vector3:
		# O anel (um toro deitado, eixo Y) vira para a normal da face sob o cursor.
		var n := normal.normalized() if normal.length() > 0.001 else Vector3.UP
		_mira.position = pos + n * 0.01
		_mira.basis = Basis(Quaternion(Vector3.UP, n)) if n.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)


# --- reconstrução ------------------------------------------------------------

## Regera o mapa. `evento` (de CMComandos.mudou) diz o que animar.
func reconstruir(evento: Dictionary = {}) -> void:
	cortes.fim()
	var tipo := str(evento.get("tipo", "recarregado"))
	var ids: Array = evento.get("ids", [])
	# Guarda os nós que vão sumir para animar a saída.
	if tipo == "removido":
		for id in ids:
			if nos.has(id) and is_instance_valid(nos[id]):
				var velho: Node3D = nos[id]
				var xf := velho.global_transform
				velho.get_parent().remove_child(velho)
				overlay.add_child(velho)
				velho.global_transform = xf
				_sumir(velho)
				nos.erase(id)
	var chaves_antes := {}
	for id in nos:
		if is_instance_valid(nos[id]) and cmd.mapa.tipo_de(id) == "tracos":
			var k := {}
			for pc in nos[id].get_children():
				if pc.has_meta("cm_chave"):
					k[str(pc.get_meta("cm_chave")) + str(pc.transform.origin.snapped(Vector3.ONE * 0.01))] = true
			chaves_antes[id] = k
	# Blocos e traços que não mudaram são aproveitados (refazer tudo travava a cada ação).
	var reuso := {}
	for id in ({} if evento.get("sem_reuso", false) else nos):
		var no = nos[id]
		if is_instance_valid(no) and no.has_meta("cm_sig") and not (tipo == "trocado" and ids.has(id)):
			reuso[id] = no
	var novo := CMGerador.gerar(cmd.mapa, true, reuso)
	var gerado: Node3D = raiz_mapa.get_child(0) if raiz_mapa.get_child_count() == 1 else null
	if gerado == null or gerado.get_child_count() != novo.get_child_count():
		for c in raiz_mapa.get_children():
			raiz_mapa.remove_child(c)
			c.queue_free()
		gerado = novo
		raiz_mapa.add_child(gerado)
	else:
		_mesclar(gerado, novo)
	nos.clear()
	for grupo in ["Blocos", "Tracos", "Ativadores", "Ouvintes", "Pinceladas", "Esculturas"]:
		for n in gerado.get_node(grupo).get_children():
			nos[str(n.name)] = n
			if grupo == "Tracos":
				CMMateriais.aplicar_realce(n)
			elif grupo == "Ativadores":
				CMMateriais.aplicar_realce(n)
				n.disparou.connect(func(_e): ativador_disparou.emit(str(n.name)))
				n.ligacao_disparada.connect(_ligacao_disparada.bind(n))
				n.simulando = simulando
			elif grupo == "Ouvintes":
				n.executou.connect(func(_a): _pulso_ouvinte(n))
	escondidos = {}
	for id in cmd.mapa.dados.get("escondidos", []):
		escondidos[str(id)] = true
	for id in nos:
		var n: Node3D = nos[id]
		if not escondidos.has(id):
			n.visible = true
		elif tipo == "escondido" and ids.has(id):
			n.visible = true
			var tw := n.create_tween()
			tw.tween_property(n, "scale", Vector3(0.01, 0.01, 0.01), 0.12)
			tw.tween_callback(func(): n.visible = false; n.scale = Vector3.ONE)
		else:
			n.visible = false
	_atualizar_pegaveis()
	_atualizar_marcadores()
	atualizar_linhas()
	selecao = selecao.filter(func(x): return cmd.mapa.tipo_de(x) != "")
	_aplicar_realces()
	atualizar_alcas()
	atualizar_furos()
	CMModosVista.reaplicar(self)   # raio-X: as instâncias novas também ficam translúcidas
	match tipo:
		"criado":
			var i := 0
			for id in ids:
				if nos.has(id):
					aparecer(nos[id], i * 0.03)
					i += 1
		"alterado":
			for id in ids:
				if nos.has(id) and cmd.mapa.tipo_de(id) != "tracos":
					quicar(nos[id])
		"trocado":
			for id in ids:
				trocar(id)
		"mostrado":
			for id in ids:
				if nos.has(id):
					aparecer(nos[id])
	# Traços: as peças novas surgem em cascata, na ordem do desenho.
	if tipo in ["criado", "alterado"]:
		var fila: Array = []
		for id in ids:
			if not nos.has(id) or cmd.mapa.tipo_de(id) != "tracos":
				continue
			var velhas: Dictionary = chaves_antes.get(id, {})
			for pc in nos[id].get_children():
				if pc.has_meta("cm_chave") and not velhas.has(str(pc.get_meta("cm_chave")) + str(pc.transform.origin.snapped(Vector3.ONE * 0.01))):
					fila.append(pc)
		fila.sort_custom(func(a, b): return float(a.get_meta("cm_ordem")) < float(b.get_meta("cm_ordem")))
		var passo_t := clampf(1.4 / maxf(fila.size(), 1), 0.012, 0.045)
		for i in fila.size():
			surgir(fila[i], i * passo_t, i)


## Atualiza a árvore `gerado` (já na cena) com `novo`, sem tirar da cena o que não mudou:
## sair e voltar à árvore custa caro (corpos de física, instâncias visuais).
func _mesclar(gerado: Node3D, novo: Node3D) -> void:
	for gi in novo.get_child_count():
		var grupo_novo := novo.get_child(gi)
		var grupo: Node = gerado.get_node_or_null(NodePath(grupo_novo.name))
		if grupo == null:
			continue
		var ficam := {}
		var ordem: Array = []
		for n in grupo_novo.get_children():
			ordem.append(str(n.name))
			if n.has_meta("cm_manter"):
				ficam[str(n.name)] = true
		for c in grupo.get_children():
			if not ficam.has(str(c.name)):
				grupo.remove_child(c)
				c.queue_free()
		for n in grupo_novo.get_children():
			if n.has_meta("cm_manter"):
				continue
			grupo_novo.remove_child(n)
			grupo.add_child(n)
		for i in ordem.size():
			var c := grupo.get_node_or_null(NodePath(ordem[i]))
			if c and c.get_index() != i:
				grupo.move_child(c, i)
	novo.free()


func _atualizar_pegaveis() -> void:
	_pegaveis.clear()
	for b in cmd.mapa.lista("blocos"):
		if escondidos.has(b["id"]):
			continue
		_pegaveis.append({"id": b["id"], "tipo": "blocos", "aabb": CMMapa.aabb_bloco(b), "vao": CMFormas.negativo(b), "no": nos.get(b["id"])})
	for t in cmd.mapa.lista("tracos"):
		if escondidos.has(t["id"]) or not nos.has(t["id"]):
			continue
		for pc in nos[t["id"]].get_children():
			if pc.has_meta("cm_chave"):
				_pegaveis.append({"id": t["id"], "tipo": "tracos", "aabb": CMGerador.aabb_de(pc, pc.transform), "no": pc,
					"abertura": int(pc.get_meta("cm_abertura", -1)), "parte": str(pc.get_meta("cm_parte", ""))})
	for e in cmd.mapa.lista("esculturas"):
		if escondidos.has(e["id"]) or not nos.has(e["id"]) or not is_instance_valid(nos[e["id"]]):
			continue
		_pegaveis.append({"id": e["id"], "tipo": "esculturas", "aabb": CMGerador.aabb_de(nos[e["id"]], nos[e["id"]].transform), "no": nos[e["id"]]})
	for pin in cmd.mapa.lista("pinceladas"):
		if escondidos.has(pin["id"]) or not nos.has(pin["id"]) or not is_instance_valid(nos[pin["id"]]):
			continue
		var npin: Node3D = nos[pin["id"]]
		if npin.get_child_count() == 0:
			continue
		_pegaveis.append({"id": pin["id"], "tipo": "pinceladas", "aabb": CMGerador.aabb_de(npin, Transform3D.IDENTITY), "pin": npin})
	for a in cmd.mapa.lista("ativadores"):
		if escondidos.has(a["id"]):
			continue
		var p := CMMapa.v3(a["pos"])
		var aabb: AABB
		if a.get("dono", "") != "":
			aabb = AABB(posicao_ativador(a) - Vector3(0.22, 0.2, 0.22), Vector3(0.44, 0.45, 0.44))
		elif a.get("preset") in ["area", "placa"]:
			var t := CMMapa.v3(a.get("tamanho", [2, 2, 2]))
			aabb = AABB(p - Vector3(t.x * 0.5, 0, t.z * 0.5), t + Vector3(0, 0.1, 0))
		elif a.get("preset") in ["temporizador", "logica"]:
			aabb = AABB(p - Vector3(0.25, 0, 0.25), Vector3(0.5, 0.45, 0.5))
		else:
			aabb = AABB(p - Vector3(0.25, 0.25, 0.25), Vector3(0.5, 0.5, 0.5))
		_pegaveis.append({"id": a["id"], "tipo": "ativadores", "aabb": aabb})
	for o in cmd.mapa.lista("ouvintes"):
		var p := posicao_ouvinte(o)
		_pegaveis.append({"id": o["id"], "tipo": "ouvintes", "aabb": AABB(p - Vector3(0.2, 0.2, 0.2), Vector3(0.4, 0.4, 0.4))})


func posicao_ouvinte(o: Dictionary) -> Vector3:
	if o.has("pos"):
		return CMMapa.v3(o["pos"]) + (Vector3(0, 0.35, 0) if o.get("alvo", "") != "" else Vector3.ZERO)
	var b := cmd.mapa.achar(str(o.get("alvo", "")))
	if o.get("preset", "") == "portao" and not b.is_empty():
		var no = nos.get(str(b["id"]))
		var por: Node3D = no.get_node_or_null("Portao%d" % int(o.get("params", {}).get("abertura", 0))) if no else null
		if por:
			return por.global_position + Vector3(0, por.tamanho.y + 0.35, 0)
		return Vector3.ZERO
	if not b.is_empty() and cmd.mapa.tipo_de(str(b["id"])) == "blocos":
		var a := CMMapa.aabb_bloco(b)
		return Vector3(a.get_center().x, a.end.y + 0.35, a.get_center().z)
	return Vector3.ZERO


func posicao_ativador(a: Dictionary) -> Vector3:
	var p := CMMapa.v3(a["pos"])
	if a.get("dono", "") != "":
		return p + CMMapa.v3(a.get("marca", [0, 1, 0])) + Vector3(0, 0.1, 0)
	if a.get("preset") == "area":
		return p + Vector3(0, CMMapa.v3(a.get("tamanho", [2, 2, 2])).y * 0.5, 0)
	if a.get("preset") == "placa":
		return p + Vector3(0, CMMapa.v3(a.get("tamanho", [1.5, 0.12, 1.5])).y + 0.05, 0)
	if a.get("preset") in ["temporizador", "logica"]:
		return p + Vector3(0, 0.26, 0)
	return p + CMMapa.v3(a.get("normal", [0, 0, 1])).normalized() * 0.12


func tomada_ativador(a: Dictionary) -> Vector3:
	var p := posicao_ativador(a)
	if a.get("dono", "") != "":
		return p + Vector3(0, 0.38, 0)
	if a.get("preset") == "area":
		return p + Vector3(0, CMMapa.v3(a.get("tamanho", [2, 2, 2])).y * 0.5 + 0.3, 0)
	if a.get("preset") in ["placa", "temporizador", "logica"]:
		return p + Vector3(0, 0.4, 0)
	return p + CMMapa.v3(a.get("normal", [0, 0, 1])).normalized() * 0.3 + Vector3(0, 0.3, 0)


# --- marcadores e ligações ------------------------------------------------------

const CORES_OUVINTE := {
	"porta_deslizante": Color("5aa9e6"),
	"mostrar_esconder": Color("b48ce0"),
	"animacao": Color("e0b45a"),
	"luz": Color("ffd9a0"),
}


func _atualizar_marcadores() -> void:
	for c in _marcadores.get_children():
		c.queue_free()
	for o in cmd.mapa.lista("ouvintes"):
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.13
		s.height = 0.26
		s.radial_segments = 4
		s.rings = 2
		m.mesh = s
		m.material_override = _mat_unshaded(CORES_OUVINTE.get(o.get("preset", ""), CMTema.DESTAQUE), 1.0)
		m.position = posicao_ouvinte(o)
		m.set_meta("cm_id", o["id"])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_marcadores.add_child(m)
		var tw := m.create_tween().set_loops()
		tw.tween_property(m, "rotation:y", TAU, 6.0).from(0.0)
	# Props selecionados: a caixa que envolve a pincelada (os MultiMesh não têm o realce dos blocos).
	for id in selecao:
		if cmd.mapa.tipo_de(id) != "pinceladas" or not nos.has(id) or not is_instance_valid(nos[id]):
			continue
		var cx := CMGerador.aabb_de(nos[id]).grow(0.05)
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in 8:
			for k in 3:
				var j := i ^ (1 << k)
				if j > i:
					im.surface_add_vertex(CMComandos.canto(cx, i))
					im.surface_add_vertex(CMComandos.canto(cx, j))
		im.surface_end()
		var caixa_fio := MeshInstance3D.new()
		caixa_fio.mesh = im
		caixa_fio.material_override = _mat_unshaded(CMTema.DESTAQUE, 0.9)
		caixa_fio.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		caixa_fio.name = "CaixaPincelada_" + id
		_marcadores.add_child(caixa_fio)
	# Tomada do ativador selecionado (de onde se arrasta a ligação).
	for id in selecao:
		var a := cmd.mapa.achar(id)
		if a.is_empty() or cmd.mapa.tipo_de(id) != "ativadores":
			continue
		var t := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		t.mesh = sm
		t.material_override = _mat_unshaded(CMTema.DESTAQUE, 1.0)
		t.position = tomada_ativador(a)
		t.name = "Tomada_" + id
		_marcadores.add_child(t)
		var tw := t.create_tween().set_loops()
		tw.tween_property(t, "scale", Vector3.ONE * 1.35, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(t, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_SINE)


func atualizar_linhas() -> void:
	for c in _linhas.get_children():
		c.queue_free()
	if cmd == null:
		return
	var foco := {}
	for id in selecao:
		foco[id] = true
	if hover_id != "":
		foco[hover_id] = true
	for l in cmd.mapa.lista("ligacoes"):
		var a := cmd.mapa.achar(str(l.get("de", "")))
		var o := cmd.mapa.achar(str(l.get("para", "")))
		if a.is_empty() or o.is_empty():
			continue
		var visivel := mostrar_todas_ligacoes or simulando or foco.has(a["id"]) or foco.has(o["id"]) or foco.has(l["id"]) or foco.has(str(o.get("alvo", "")))
		if not visivel:
			continue
		var cor := CMTema.DESTAQUE if l.get("evento", "ao_ativar") == "ao_ativar" else Color("e0975a")
		var destino := posicao_ativador(o) if cmd.mapa.tipo_de(o["id"]) == "ativadores" else posicao_ouvinte(o)
		var m := linha(posicao_ativador(a), destino, cor)
		m.name = str(l["id"])
		m.set_meta("cm_id", l["id"])
		if foco.has(l["id"]):
			m.material_override.set_shader_parameter("realce", 1.0)
		_linhas.add_child(m)


## Tubo curvo de A até B.
func linha(a: Vector3, b: Vector3, cor: Color, raio: float = 0.034, curva: float = 1.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := a.distance_to(b)
	var alto := Vector3(0, clampf(dist * 0.35, 0.3, 4.0) * curva, 0)
	var c1 := a + alto
	var c2 := b + alto
	var n := 28
	var lados := 6
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / n
		pts.append(a.bezier_interpolate(c1, c2, b, t))
	var comprimento := 0.0
	var acum: Array = [0.0]
	for i in range(1, pts.size()):
		comprimento += pts[i].distance_to(pts[i - 1])
		acum.append(comprimento)
	for i in n:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var dir := (p1 - p0).normalized()
		if dir.length() < 0.5:
			continue
		var lado := dir.cross(Vector3.UP).normalized()
		if lado.length() < 0.5:
			lado = Vector3.RIGHT
		var cima := lado.cross(dir).normalized()
		for k in lados:
			var a0 := TAU * k / lados
			var a1 := TAU * (k + 1) / lados
			var o0 := (lado * cos(a0) + cima * sin(a0)) * raio
			var o1 := (lado * cos(a1) + cima * sin(a1)) * raio
			var u0: float = acum[i]
			var u1: float = acum[i + 1]
			var q := [[p0 + o0, u0], [p1 + o0, u1], [p1 + o1, u1], [p0 + o1, u0]]
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_uv(Vector2(q[idx][1], 0))
				st.add_vertex(q[idx][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = _shader_linha
	mat.set_shader_parameter("cor", cor)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _ligacao_disparada(indice: int, at: Node) -> void:
	if indice >= at.ligacoes.size():
		return
	var id := str(at.ligacoes[indice].get("id", ""))
	var m := _linhas.get_node_or_null(id)
	if m is MeshInstance3D:
		var mat: ShaderMaterial = m.material_override
		var tw := m.create_tween()
		tw.tween_method(func(v): mat.set_shader_parameter("pulso", v), 0.9, 0.0, 0.45)


func _pulso_ouvinte(n: Node3D) -> void:
	var o := cmd.mapa.achar(str(n.name))
	if not o.is_empty():
		pulso(posicao_ouvinte(o), CORES_OUVINTE.get(o.get("preset", ""), CMTema.DESTAQUE), 0.6)


# --- seleção, realce e alças -------------------------------------------------------

## A caixa de clique de uma escultura acompanha a malha nova (enquanto o arrasto ainda não foi para o mapa).
func atualizar_caixa_pegavel(id: String) -> void:
	var n: Node3D = nos.get(id)
	if n == null or not is_instance_valid(n) or not n.has_node("Malha"):
		return
	var mi: MeshInstance3D = n.get_node("Malha")
	for p in _pegaveis:
		if p["id"] == id:
			p["aabb"] = AABB(mi.mesh.get_aabb().position + n.position, mi.mesh.get_aabb().size)


func definir_selecao(ids: Array) -> void:
	selecao = ids.duplicate()
	_aplicar_realces()
	_atualizar_marcadores()
	atualizar_linhas()
	atualizar_alcas()
	atualizar_furos()


## Contorno tracejado do furo do Encaixe automático: do recortador escolhido, na parede que ele fura, ou de todos os
## furos da parede escolhida (a janela pode esconder o contorno). Por cima de tudo, como o pontilhado do mover.
var _furos: MeshInstance3D


## `virtual`: o mapa como o gesto em andamento vai deixar (CMPreviaCortes); sem ele, o de verdade.
func atualizar_furos(virtual: CMMapa = null) -> void:
	var m: CMMapa = virtual if virtual != null else cmd.mapa
	if _furos == null:
		_furos = MeshInstance3D.new()
		_furos.name = "Furos"
		_furos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_furos.material_override = CMOverlay.material("linha", true, 1.0, 7)
		overlay.add_child(_furos)
	var pares := PackedVector3Array()
	var cores := PackedColorArray()
	if not selecao.is_empty() and bool(m.dados.get("encaixe", true)):
		var enc := CMGerador._encaixes(m)
		var feitos := {}
		var dist := camera.global_position.distance_to(caixa_selecao(selecao).get_center())
		var traco := clampf(dist * 0.012, 0.06, 0.5)
		for id in selecao:
			var e: Dictionary = enc.get(str(id), {})
			var duplas: Array = []   # [recortador (efetivo), parede]
			if e.has("parede"):
				duplas.append([e.get("efetivo", m.achar(str(id))), e["parede"]])
			for r in e.get("recortes", []):
				if str(r.get("modo", "silhueta")) == "silhueta":
					duplas.append([r["b"], m.achar(str(id))])
			for dupla in duplas:
				var chave := "%s|%s" % [dupla[0]["id"], dupla[1]["id"]]
				if feitos.has(chave):
					continue
				feitos[chave] = true
				for laco in CMRecorte.contornos(dupla[0], dupla[1]):
					_tracejar_laco(pares, cores, laco, Color(CMTema.DESTAQUE.lightened(0.35), 0.95), traco)
	var larg := PackedFloat32Array()
	larg.resize(pares.size() / 2)
	larg.fill(1.25)
	_furos.mesh = CMOverlay.malha_linhas(pares, cores, larg) if pares.size() >= 2 else null
	_furos.visible = pares.size() >= 2


func _tracejar_laco(pares: PackedVector3Array, cores: PackedColorArray, laco: PackedVector3Array, cor: Color, traco: float) -> void:
	for i in laco.size():
		var p0 := laco[i]
		var p1 := laco[(i + 1) % laco.size()]
		var l := p0.distance_to(p1)
		var d := (p1 - p0) / maxf(l, 0.0001)
		var t := 0.0
		while t < l:
			pares.append(p0 + d * t)
			pares.append(p0 + d * minf(t + traco, l))
			cores.append(cor)
			t += traco * 2.0


func definir_hover(id: String) -> void:
	if id == hover_id:
		return
	hover_id = id
	_aplicar_realces()
	atualizar_linhas()


func _aplicar_realces() -> void:
	# Grupo ou pai selecionado: os filhos acendem junto (eles vão junto ao mover).
	var sel_ex: Array = cmd.com_filhos(selecao) if cmd else selecao
	for id in nos:
		var alvo_r := 0.0
		var alvo_s := 0.0
		if sel_ex.has(id):
			alvo_s = 1.0
		if id == hover_id:
			alvo_r = 1.0
		if parte_sel.get("traco", "") == id and alvo_s > 0.0:
			# Só a parte selecionada (portão, pilar ou trecho) fica marcada; o resto do muro, não.
			nos[id].set_meta("cm_realce", Vector2(-1, -1))   # desconhecido: a próxima troca reaplica
			var k := int(parte_sel.get("indice", -2))
			var pt := str(parte_sel.get("parte", "-"))
			for pc in nos[id].get_children():
				var sel: bool = int(pc.get_meta("cm_abertura", -3)) == k or str(pc.get_meta("cm_parte", "")) == pt
				CMMateriais.definir_realce(pc, alvo_r, 1.0 if sel else 0.0)
			continue
		var n: Node3D = nos[id]
		# O estado aceso fica no próprio nó: um nó novo começa apagado, e quem estava aceso apaga ao desmarcar.
		var atual: Vector2 = n.get_meta("cm_realce", Vector2.ZERO)
		var novo := Vector2(alvo_r, alvo_s)
		if atual == novo:
			continue
		n.set_meta("cm_realce", novo)
		if atual.x < 0.0:
			atual = Vector2.ZERO
		var tw := n.create_tween()
		tw.tween_method(func(t):
			var v := atual.lerp(novo, t)
			CMMateriais.definir_realce(n, v.x, v.y), 0.0, 1.0, 0.1)


const EIXOS := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]


func atualizar_alcas() -> void:
	_sv_alcas = {}
	for c in _alcas.get_children():
		c.queue_free()
	if selecao.size() == 1 and cmd.mapa.tipo_de(selecao[0]) == "tracos" and not simulando:
		if parte_sel.get("traco", "") == selecao[0]:
			_alcas_parte()
		else:
			_alcas_traco(cmd.mapa.achar(selecao[0]))
		return
	var ca = caixa_alcas()
	if ca == null:
		return
	var a: AABB = ca
	for i in EIXOS.size():
		var e: Vector3 = EIXOS[i]
		# Disco de tamanho fixo na tela, na cor do eixo, com aro branco e sombra (CMOverlay).
		var cor := CMEixos.cor("x" if e.x != 0 else ("y" if e.y != 0 else "z"))   # a cor das setas do gizmo; segue o rótulo (Z para cima)
		var m := CMOverlay.alca(cor)
		m.set_meta("cm_cor", cor)
		_aplicar_alca(m, a, i)
		m.scale = Vector3.ONE * (1.35 if i == _alca_hover else 1.0)
		_alcas.add_child(m)


# --- traços: pontos, prévia e cascata ----------------------------------------------

func _alcas_traco(t: Dictionary) -> void:
	var y := float(t.get("y", 0.0)) + 0.06
	var pts := CMTracos.pontos(t)
	for i in pts.size():
		var m := CMOverlay.alca(CMTema.DESTAQUE)
		m.position = Vector3(pts[i].x, y, pts[i].y)
		m.set_meta("cm_ponto", i)
		_alcas.add_child(m)
	var total := pts.size() if t.get("fechado", false) and pts.size() >= 3 else pts.size() - 1
	for i in total:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var m := CMOverlay.alca(Color("8d96a3"), 5.0, CMOverlay.LOSANGO)
		m.position = Vector3((a.x + b.x) * 0.5, y, (a.y + b.y) * 0.5)
		m.set_meta("cm_meio", i)
		_alcas.add_child(m)


## Caixa da parte selecionada (portão, pilar ou trecho) no referencial da própria peça:
## {xf: Transform3D (origem no centro da base, eixos x = ao longo do muro, y = cima, z = espessura), tam: Vector3} ou {}.
func caixa_parte() -> Dictionary:
	var id := str(parte_sel.get("traco", ""))
	if not nos.has(id):
		return {}
	var no: Node3D = nos[id]
	var pecas: Array = []
	for pc in no.get_children():
		if not (pc is Node3D) or pc.name == "Corpo" or pc is CMPortao:
			continue
		if (parte_sel.has("indice") and int(pc.get_meta("cm_abertura", -1)) == int(parte_sel["indice"]) and not pc.has_meta("cm_folha")) \
				or (parte_sel.has("parte") and str(pc.get_meta("cm_parte", "")) == str(parte_sel["parte"])):
			pecas.append(pc)
	var por: Node3D = no.get_node_or_null("Portao%d" % int(parte_sel["indice"])) if parte_sel.has("indice") else null
	if por:
		# Portão: a caixa é a da abertura (largura e altura de verdade), não a dos pilares.
		return {"xf": Transform3D(por.global_basis.orthonormalized(), por.global_position), "tam": Vector3(por.tamanho.x, por.tamanho.y, por.tamanho.z)}
	if pecas.is_empty():
		return {}
	var base := Transform3D(pecas[0].global_basis.orthonormalized(), pecas[0].global_position)
	var inv := base.affine_inverse()
	var a := AABB()
	var tem := false
	for pc: Node3D in pecas:
		var b := CMGerador.aabb_de(pc, inv * pc.global_transform)
		a = b if not tem else a.merge(b)
		tem = true
	var c := a.get_center()
	return {"xf": Transform3D(base.basis, base * Vector3(c.x, a.position.y, c.z)), "tam": a.size}


func _alcas_parte() -> void:
	var cp := caixa_parte()
	if cp.is_empty():
		return
	var xf: Transform3D = cp["xf"]
	var tam: Vector3 = cp["tam"]
	var lista: Array = []   # [campo, ponto local, eixo local, lado]
	lista.append(["altura", Vector3(0, tam.y, 0), Vector3.UP, 1])
	if parte_sel.has("indice"):
		# Alça de mover: um disco no chão, no meio e logo abaixo do portão (arrastar anda ao longo do muro).
		var disco := MeshInstance3D.new()
		var cil := CylinderMesh.new()
		cil.top_radius = 0.26
		cil.bottom_radius = 0.26
		cil.height = 0.05
		disco.mesh = cil
		disco.material_override = _mat_unshaded(Color.WHITE, 1.0, true)
		disco.global_transform = Transform3D(xf.basis, xf * Vector3(0, 0.06, 0))
		disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disco.set_meta("cm_mover_ab", xf * Vector3(0, 0.06, 0))
		_alcas.add_child(disco)
		var seta := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.38, 0.06, 0.07)
		seta.mesh = sm
		seta.material_override = _mat_unshaded(CMEixos.cor("x"), 1.0, true)
		seta.material_override.render_priority = 6
		seta.global_transform = Transform3D(xf.basis, xf * Vector3(0, 0.09, 0))
		seta.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_alcas.add_child(seta)
		lista.append(["largura", Vector3(tam.x * 0.5, tam.y * 0.5, 0), Vector3.RIGHT, 1])
		lista.append(["largura", Vector3(-tam.x * 0.5, tam.y * 0.5, 0), Vector3.LEFT, -1])
	elif str(parte_sel["parte"]).begins_with("p"):
		lista.append(["largura", Vector3(tam.x * 0.5, tam.y * 0.5, 0), Vector3.RIGHT, 1])
	else:
		lista.append(["espessura", Vector3(0, tam.y * 0.5, tam.z * 0.5), Vector3.BACK, 1])
	for i in lista.size():
		var it: Array = lista[i]
		var cor := CMEixos.cor("y" if it[0] == "altura" else ("x" if it[0] == "largura" else "z"))
		var m := CMOverlay.alca(cor)
		m.global_transform = Transform3D(xf.basis.orthonormalized(), xf * it[1])
		m.set_meta("cm_dim", {"campo": it[0], "eixo": xf.basis * it[2], "lado": it[3], "tam": tam, "pos": xf * it[1]})
		_alcas.add_child(m)


## Ponto ou meio de segmento do traço selecionado sob o mouse: {indice} | {meio} | {}.
func ponto_em(tela: Vector2) -> Dictionary:
	var melhor := {}
	var md := 14.0
	for m in _alcas.get_children():
		if not (m.has_meta("cm_ponto") or m.has_meta("cm_meio") or m.has_meta("cm_dim") or m.has_meta("cm_mover_ab")):
			continue
		if camera.is_position_behind(m.global_position):
			continue
		var d := camera.unproject_position(m.global_position).distance_to(tela)
		if d < md:
			md = d
			if m.has_meta("cm_dim"):
				melhor = {"dim": m.get_meta("cm_dim")}
			elif m.has_meta("cm_mover_ab"):
				melhor = {"mover_abertura": m.get_meta("cm_mover_ab")}
			else:
				melhor = {"indice": m.get_meta("cm_ponto")} if m.has_meta("cm_ponto") else {"meio": m.get_meta("cm_meio")}
	return melhor


func realcar_ponto(info: Dictionary) -> void:
	if info == _ponto_hover:
		return
	_ponto_hover = info
	for m in _alcas.get_children():
		var alvo: bool = (m.has_meta("cm_ponto") and info.get("indice", -1) == m.get_meta("cm_ponto")) or (m.has_meta("cm_meio") and info.get("meio", -1) == m.get_meta("cm_meio")) \
			or (m.has_meta("cm_dim") and info.get("dim", {}) == m.get_meta("cm_dim")) \
			or (m.has_meta("cm_mover_ab") and info.has("mover_abertura"))
		m.create_tween().tween_property(m, "scale", Vector3.ONE * (1.35 if alvo else 1.0), 0.08)


## Prévia de um traço sendo desenhado ou editado: peças de verdade, já adaptadas aos vizinhos.
## `esconder`: id do traço original (fica invisível durante a edição).
func previa_traco(t: Dictionary, esconder: String = "", cursor = null) -> void:
	var chave := JSON.stringify([t, cursor])
	if chave == _previa_chave:
		return
	_previa_chave = chave
	for c in _fantasma.get_children():
		c.queue_free()
	if esconder != "" and nos.has(esconder):
		nos[esconder].visible = false
	var dados := cmd.mapa.dados.duplicate()
	var lista: Array = cmd.mapa.lista("tracos").filter(func(x): return x["id"] != t["id"])
	lista.append(t)
	dados["tracos"] = lista
	var kit := CMKit.carregar(str(cmd.mapa.dados.get("kit", "")))
	var pecas: Array = []
	if t.get("pontos", []).size() >= 2:
		pecas = CMTracos.pecas(dados, kit).get(t["id"], [])
	var no := CMGerador.no_traco(t, pecas, kit, cmd.mapa.grade_passo())
	no.get_node("Corpo").free()   # prévia não colide
	_fantasma.add_child(no)
	# Linha do contorno e os pontos.
	var pts := CMTracos.pontos(t)
	var y := float(t.get("y", 0.0)) + 0.05
	for i in pts.size():
		# Ponto do traço: alça 2D (tamanho fixo na tela, contorno escuro), o primeiro no destaque.
		var bola := CMOverlay.alca(CMTema.DESTAQUE if i == 0 else Color("eef2f7"), 5.0)
		bola.position = Vector3(pts[i].x, y, pts[i].y)
		_fantasma.add_child(bola)
		if i > 0:
			_fantasma.add_child(linha(Vector3(pts[i - 1].x, y, pts[i - 1].y), Vector3(pts[i].x, y, pts[i].y), Color(CMTema.DESTAQUE, 0.8), 0.025, 0.0))
	if t.get("fechado", false) and pts.size() >= 3:
		_fantasma.add_child(linha(Vector3(pts[-1].x, y, pts[-1].y), Vector3(pts[0].x, y, pts[0].y), Color(CMTema.DESTAQUE, 0.8), 0.025, 0.0))
	if pts.size() >= 2:
		var l := 0.0
		for i in pts.size() - 1:
			l += pts[i].distance_to(pts[i + 1])
		mostrar_rotulo(Vector3(pts[-1].x, y + float(CMTracos.estilo_de(kit, str(t.get("estilo", ""))).get("altura", 2.0)) + 0.5, pts[-1].y), "%s m" % _num(snappedf(l, 0.1)))


func limpar_previa(mostrar: String = "") -> void:
	_previa_chave = ""
	limpar_fantasma()
	if mostrar != "" and nos.has(mostrar):
		nos[mostrar].visible = true


## Uma peça surgindo: cai do alto e assenta, com um pulso no chão.
func surgir(pc: Node3D, espera: float, n: int) -> void:
	var xf := pc.transform
	pc.scale = Vector3(0.001, 0.001, 0.001)
	var tw := pc.create_tween()
	if espera > 0.0:
		tw.tween_interval(espera)
	tw.tween_callback(func():
		pc.transform = Transform3D(xf.basis.scaled(Vector3(0.7, 0.4, 0.7)), xf.origin + Vector3(0, 0.6, 0))
		peca_surgiu.emit(n))
	tw.tween_method(func(t: float):
		var e := 1.0 + 2.2 * pow(t - 1.0, 3) + 1.2 * pow(t - 1.0, 2)   # back-out
		pc.transform = Transform3D(xf.basis.scaled(Vector3(0.7, 0.4, 0.7).lerp(Vector3.ONE, e)), xf.origin + Vector3(0, 0.6 * (1.0 - minf(t * 1.6, 1.0)), 0)), 0.0, 1.0, 0.22)
	tw.tween_callback(func():
		pc.transform = xf
		if n % 3 == 0:
			pulso(pc.global_position + Vector3(0, 0.03, 0), CMTema.DESTAQUE, 0.9))


## Os eixos das alças: num bloco sozinho com giro livre, os do bloco (a caixa `a` é o retângulo antes do
## giro, e esticar nos eixos do mundo entortaria a caixa); nos outros casos, os do mundo.
func base_alcas() -> Basis:
	if cmd == null or selecao.size() != 1 or cmd.mapa.tipo_de(selecao[0]) != "blocos":
		return Basis.IDENTITY
	var o := cmd.mapa.achar(selecao[0])
	return Basis(Vector3.UP, CMFormas.giro_no(o)) if CMFormas.giro_livre(o) else Basis.IDENTITY


func _face_alca(a: AABB, i: int) -> Vector3:
	var local: Vector3 = EIXOS[i]
	return a.get_center() + (base_alcas() * local) * absf((a.size * 0.5).dot(local))


func posicao_alca(a: AABB, i: int) -> Vector3:
	var e: Vector3 = base_alcas() * EIXOS[i]
	var face := _face_alca(a, i)
	# Afastamento proporcional à distância da câmera: a alça nunca cobre a face.
	var d := camera.global_position.distance_to(face) if camera else 10.0
	return face + e * clampf(d * 0.045, 0.3, 3.0)


## Triângulos da geometria do mapa, o que vai para o jogo (painel de estatísticas): não entram grade, céu, gizmo,
## prévias, contornos, marcadores nem os Vãos.
func triangulos_do_mapa() -> int:
	var total := 0
	for id in nos:
		var n = nos[id]
		if not is_instance_valid(n) or not n.visible:
			continue
		if cmd.mapa.tipo_de(id) == "blocos" and CMFormas.negativo(cmd.mapa.achar(id)):
			continue
		for gi in CMMateriais._geometrias(n):
			if not gi.is_visible_in_tree():
				continue
			if gi is MeshInstance3D and gi.mesh != null:
				total += _n_triangulos(gi.mesh)
			elif gi is MultiMeshInstance3D and gi.multimesh != null and gi.multimesh.mesh != null:
				var qt: int = gi.multimesh.visible_instance_count
				total += _n_triangulos(gi.multimesh.mesh) * (gi.multimesh.instance_count if qt < 0 else qt)
	return total


static func _n_triangulos(m: Mesh) -> int:
	if m is ArrayMesh:
		var t := 0
		for s in m.get_surface_count():
			var idx: int = m.surface_get_array_index_len(s)
			t += (idx if idx > 0 else m.surface_get_array_len(s)) / 3
		return t
	if not m.has_meta("cm_ntri"):
		m.set_meta("cm_ntri", m.get_faces().size() / 3)
	return m.get_meta("cm_ntri")


## A alça existe? Sempre, em qualquer ângulo (pedido do usuário: "não deveria sumir em nenhuma
## hipótese"); só não há alça na espessura de um Plano, onde não há o que esticar.
func alca_util(a: AABB, i: int) -> bool:
	if a.size[(EIXOS[i] as Vector3).abs().max_axis_index()] <= CMFormas.ESPESSURA_PLANO + 0.001 and cmd != null \
			and selecao.size() == 1 and str(cmd.mapa.achar(selecao[0]).get("forma", "")) == "plano":
		return false
	return true


## A face da alça está de costas para a câmera (no clique, a de frente ganha quando as duas se sobrepõem).
func alca_de_costas(a: AABB, i: int) -> bool:
	if camera == null:
		return false
	var e: Vector3 = base_alcas() * EIXOS[i]
	return (_face_alca(a, i) - camera.global_position).dot(e) > 0.0


## Quanto a alça de face de costas escurece: a mesma cor das setas do gizmo, só um pouco mais escura e
## ainda opaca (translúcida ela clareava e parecia de outra cor).
const ESCURECER_ALCA_COSTAS := 0.16


## Posição, visibilidade e tom (de frente ou de costas) de uma alça de esticar.
func _aplicar_alca(m: Node3D, a: AABB, i: int) -> void:
	m.position = posicao_alca(a, i)
	m.visible = alca_util(a, i)
	if m is GeometryInstance3D and m.has_meta("cm_cor"):
		var cor: Color = m.get_meta("cm_cor")
		(m as GeometryInstance3D).set_instance_shader_parameter("tinta", cor.darkened(ESCURECER_ALCA_COSTAS) if alca_de_costas(a, i) else cor)


## Índice da alça sob o mouse (distância na tela), ou -1.
func alca_em(tela: Vector2) -> int:
	var ca = caixa_alcas()
	if ca == null or _alcas.get_child_count() != EIXOS.size():
		return -1
	var a: AABB = ca
	var melhor := -1
	var md := 14.0
	for i in EIXOS.size():
		if not alca_util(a, i):
			continue
		var p := posicao_alca(a, i)
		if camera.is_position_behind(p):
			continue
		# De frente ganha da de costas quando as duas caem no mesmo lugar da tela (olhando pelo eixo).
		var d := camera.unproject_position(p).distance_to(tela) + (6.0 if alca_de_costas(a, i) else 0.0)
		if d < md:
			md = d
			melhor = i
	return melhor


func realcar_alca(i: int) -> void:
	if i == _alca_hover:
		return
	_alca_hover = i
	for k in _alcas.get_child_count():
		var m: Node3D = _alcas.get_child(k)
		var tw := m.create_tween()
		tw.tween_property(m, "scale", Vector3.ONE * (1.35 if k == i else 1.0), 0.08)


## A tomada de ligação sob o mouse: id do ativador ou "".
func tomada_em(tela: Vector2) -> String:
	for id in selecao:
		var a := cmd.mapa.achar(id)
		if a.is_empty() or cmd.mapa.tipo_de(id) != "ativadores":
			continue
		var p := tomada_ativador(a)
		if not camera.is_position_behind(p) and camera.unproject_position(p).distance_to(tela) < 14.0:
			return id
	return ""


# --- raio e escolha -------------------------------------------------------------

func raio(tela: Vector2) -> Array:
	return [camera.project_ray_origin(tela), camera.project_ray_normal(tela)]


## O que está sob o mouse: {id, tipo, pos, normal, dist} ou {}.
func escolher(tela: Vector2, tipos: Array = []) -> Dictionary:
	var todos := escolher_todos(tela, tipos)
	return todos[0] if not todos.is_empty() else {}


## Tudo o que está sob o mouse, do mais perto ao mais longe, um por id.
## Blocos e peças de traço são testados pela malha visível, não pela caixa: uma lanterna
## na frente da parede ganha mesmo que a caixa da parede a envolva.
func escolher_todos(tela: Vector2, tipos: Array = []) -> Array:
	var r := raio(tela)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	var por_id := {}
	for p in _pegaveis:
		if not tipos.is_empty() and not tipos.has(p["tipo"]):
			continue
		var hit := _raio_aabb(o, d, p["aabb"])
		if hit.is_empty():
			continue
		var no = p.get("no")
		if p.has("pin"):
			var fp := _raio_instancias(str(p["id"]), p["pin"], o, d)
			if fp.is_empty():
				continue
			hit = fp
		elif no != null and is_instance_valid(no) and not p.get("vao", false):
			var fino := _raio_malha(no, o, d)
			if fino.get("sem_malha", false):
				pass
			elif fino.is_empty():
				continue
			else:
				hit = fino
		# Ativadores e marcadores pequenos ganham prioridade quando estão na frente.
		var dist: float = hit["t"] - (0.3 if p["tipo"] in ["ativadores", "ouvintes"] else 0.0)
		if p.get("vao", false):
			dist += 0.6
		var atual = por_id.get(p["id"])
		if atual == null or dist < atual["_ord"]:
			por_id[p["id"]] = {"id": p["id"], "tipo": p["tipo"], "pos": o + d * hit["t"], "normal": hit["n"], "dist": hit["t"], "_ord": dist,
				"abertura": int(p.get("abertura", -1)), "parte": str(p.get("parte", ""))}
	var lista := por_id.values()
	lista.sort_custom(func(a, b): return a["_ord"] < b["_ord"])
	return lista


## Raio contra os props de uma pincelada: cada instância vale a caixa do modelo dela. As células de 16 m
## (com a caixa de cada uma) ficam guardadas no nó, e só as que o raio atravessa são conferidas.
func _raio_instancias(id: String, no: Node3D, o: Vector3, d: Vector3) -> Dictionary:
	if not no.has_meta("cm_cel"):
		no.set_meta("cm_cel", _celulas_pincelada(cmd.mapa.achar(id)))
	var melhor := {}
	for c in (no.get_meta("cm_cel") as Dictionary).values():
		if _raio_aabb(o, d, c["aabb"]).is_empty():
			continue
		for a in c["itens"]:
			var h := _raio_aabb(o, d, a)
			if not h.is_empty() and (melhor.is_empty() or h["t"] < melhor["t"]):
				melhor = h
	return melhor


static func _celulas_pincelada(pin: Dictionary) -> Dictionary:
	var paleta: Array = pin.get("paleta", [])
	var caixas: Array = []
	for item in paleta:
		caixas.append(CMGerador.caixa_modelo(str(item.get("cena", ""))))
	var celulas := {}
	for inst in pin.get("instancias", []):
		var item := int(inst[8])
		if item < 0 or item >= caixas.size():
			continue
		var a: AABB = CMPincel.transformacao(inst) * (caixas[item] as AABB)
		var chave := Vector2i(floori(inst[0] / CMGerador.CELULA_PINCEL), floori(inst[2] / CMGerador.CELULA_PINCEL))
		if not celulas.has(chave):
			celulas[chave] = {"aabb": a, "itens": []}
		else:
			celulas[chave]["aabb"] = (celulas[chave]["aabb"] as AABB).merge(a)
		celulas[chave]["itens"].append(a)
	return celulas


## Raio contra as malhas visíveis de `no`: {t, n}, {} se não acerta, ou {sem_malha: true}.
static func _raio_malha(no: Node, o: Vector3, d: Vector3) -> Dictionary:
	var melhor := {}
	var achou_malha := false
	for gi in CMMateriais._geometrias(no):
		if not gi is MeshInstance3D or gi.mesh == null or not gi.is_visible_in_tree():
			continue
		achou_malha = true
		var tm := _triangulos(gi.mesh)
		if tm == null:
			continue
		var xf: Transform3D = gi.global_transform
		var inv := xf.affine_inverse()
		var h := tm.intersect_ray(inv * o, (inv.basis * d).normalized())
		if h.is_empty():
			continue
		var pw: Vector3 = xf * Vector3(h["position"])
		var t := (pw - o).dot(d)
		if t > 0.0 and (melhor.is_empty() or t < melhor["t"]):
			var n: Vector3 = (xf.basis.inverse().transposed() * Vector3(h["normal"])).normalized()
			melhor = {"t": t, "n": n}
	if not achou_malha:
		return {"sem_malha": true}
	return melhor


static func _triangulos(m: Mesh) -> TriangleMesh:
	if m.has_meta("cm_tri"):
		return m.get_meta("cm_tri")
	var tm := m.generate_triangle_mesh()
	m.set_meta("cm_tri", tm)
	return tm


static func _raio_aabb(o: Vector3, d: Vector3, a: AABB) -> Dictionary:
	var tmin := -INF
	var tmax := INF
	var n := Vector3.ZERO
	for i in 3:
		if absf(d[i]) < 1e-8:
			if o[i] < a.position[i] or o[i] > a.end[i]:
				return {}
			continue
		var t1 := (a.position[i] - o[i]) / d[i]
		var t2 := (a.end[i] - o[i]) / d[i]
		var n1 := Vector3.ZERO
		n1[i] = -1.0
		if t1 > t2:
			var tt := t1
			t1 = t2
			t2 = tt
			n1[i] = 1.0
		if t1 > tmin:
			tmin = t1
			n = n1
		tmax = minf(tmax, t2)
		if tmin > tmax:
			return {}
	if tmax < 0.0:
		return {}
	if tmin < 0.0:
		return {"t": tmax, "n": -n}
	return {"t": tmin, "n": n}


## Ponto no plano horizontal y = altura.
func no_plano(tela: Vector2, altura: float = 0.0):
	var r := raio(tela)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	if absf(d.y) < 1e-6:
		return null
	var t := (altura - o.y) / d.y
	if t < 0.0:
		return null
	return o + d * t


## Ponto mais próximo, sobre uma reta (origem, direção), do raio do mouse.
func na_reta(tela: Vector2, origem: Vector3, dir: Vector3) -> Vector3:
	var r := raio(tela)
	var p1: Vector3 = r[0]
	var d1: Vector3 = r[1]
	var w := origem - p1
	var a := dir.dot(dir)
	var b := dir.dot(d1)
	var c := d1.dot(d1)
	var dd := dir.dot(w)
	var e := d1.dot(w)
	var den := a * c - b * b
	if absf(den) < 1e-6:
		return origem
	var s := (b * e - c * dd) / den
	return origem + dir * s


# --- fantasmas ------------------------------------------------------------------

func limpar_fantasma() -> void:
	_sv_bloco = {}
	_sv_copia.clear()
	_limpar_nos_fantasma()
	fim_cortes()


func _limpar_nos_fantasma() -> void:
	for c in _fantasma.get_children():
		c.queue_free()
	_rotulo.visible = false


## Prévia de bloco (desenhar, esticar, Vão, área) com a arte do CMPrevia; `acao` "" decide pela forma
## ("vao") e pela validade, ou vem de fora ("espaco" para a área de base).
## A caixa desliza até `aabb` (snap suave); a medida mostra sempre o valor exato do alvo.
func fantasma_bloco(forma: String, aabb: AABB, giro: float, valido: bool = true, acao: String = "") -> void:
	if acao == "":
		acao = "invalido" if not valido else ("vao" if forma == "vao" else "construir")
	var continua: bool = suavizar and not _sv_bloco.is_empty() and _sv_bloco["forma"] == forma and _sv_bloco["giro"] == giro
	var visto: AABB = _sv_bloco["visto"] if continua else aabb
	_sv_bloco = {"forma": forma, "giro": giro, "acao": acao, "alvo": aabb, "visto": visto}
	_cortes_sujo = true
	_desenhar_fantasma_bloco()


func _desenhar_fantasma_bloco() -> void:
	_limpar_nos_fantasma()
	var aabb: AABB = _sv_bloco["visto"]
	var forma: String = _sv_bloco["forma"]
	var b := {"forma": forma, "min": CMMapa.arr(aabb.position), "max": CMMapa.arr(aabb.end), "giro": _sv_bloco["giro"]}
	var tam := CMFormas.tamanho_local(b)
	var xf := Transform3D(Basis(Vector3.UP, CMFormas.giro_no(b)), aabb.get_center())
	if not (gesto_substitui and gesto_base.has("modelo")):
		CMPrevia.criar(_fantasma, CMFormas.malha(forma if forma != "vao" else "caixa", tam), xf, _sv_bloco["acao"], AABB(-tam * 0.5, tam))
	var alvo: AABB = _sv_bloco["alvo"]
	mostrar_rotulo(aabb.get_center() + Vector3(0, aabb.size.y * 0.5 + 0.3, 0),
		"%s × %s × %s" % [_num(alvo.size.x), _num(alvo.size.y), _num(alvo.size.z)])


## Fantasma azul translúcido da MALHA de verdade do bloco `id` (o que o usuário editou) como ficaria com `xf` (no mundo):
## o esticar e a cópia com Shift mostram o modelo e não uma caixa.
func fantasma_copia(id: String, xf: Transform3D, valido: bool = true, limpar: bool = true) -> bool:
	if not nos.has(id) or not is_instance_valid(nos[id]):
		return false
	var meshes: Array = nos[id].find_children("*", "MeshInstance3D", true, false)
	meshes = meshes.filter(func(m): return m.mesh != null and m.visible and not str(m.name).begins_with("Fantasma"))
	if meshes.is_empty():
		return false
	if limpar:
		_sv_bloco = {}
		_limpar_nos_fantasma()
	# Snap suave: a cópia desliza até `xf`; quem chama a cada passo recria os nós e o "visto" continua de onde estava.
	var sv := {"alvo": xf, "visto": _sv_copia[id]["visto"] if suavizar and _sv_copia.has(id) else xf, "nos": []}
	for m in meshes:
		var desenho: Mesh = m.mesh
		if m.name == &"Malha":
			var refeita := malha_espelhada(id, xf, m.global_transform)
			if refeita != null:
				desenho = refeita
		var no := CMPrevia.criar(_fantasma, desenho, (sv["visto"] as Transform3D) * m.global_transform, "construir" if valido else "invalido", desenho.get_aabb())
		sv["nos"].append([no, m.global_transform])
	_sv_copia[id] = sv
	_cortes_sujo = true
	return true


## As alças acompanham a caixa `a` (a prévia do esticar), em vez de ficar onde o bloco estava.
func alcas_na_caixa(a: AABB, ativa: int = -1) -> void:
	if _alcas.get_child_count() != EIXOS.size():
		return
	_sv_alcas = {"alvo": a, "visto": _sv_alcas.get("visto", a) if suavizar else a, "ativa": ativa}
	_por_alcas(_sv_alcas["visto"], ativa)


func _por_alcas(a: AABB, ativa: int) -> void:
	for i in EIXOS.size():
		var c: Node3D = _alcas.get_child(i)
		_aplicar_alca(c, a, i)
		c.scale = Vector3.ONE * (1.35 if i == ativa else 1.0)


## Fantasma de um modelo encaixado num bloco (ou solto, se `aabb` for vazia).
func fantasma_modelo(cena: String, aabb: AABB, giro_bloco: float, encaixe: String = "esticar") -> void:
	_sv_bloco = {}   # os cortes continuam: quem chama os atualiza (ou encerra) em seguida
	_sv_copia.clear()
	_limpar_nos_fantasma()
	var inst := CMGerador.instanciar_modelo(cena)
	if inst == null:
		return
	var pivo := Node3D.new()
	pivo.position = aabb.get_center()
	pivo.rotation.y = giro_bloco
	var ajuste := Node3D.new()
	var tam := aabb.size
	if is_equal_approx(fmod(absf(rad_to_deg(giro_bloco)), 180.0), 90.0):
		tam = Vector3(tam.z, tam.y, tam.x)
	ajuste.transform = CMGerador.ajuste_modelo(inst, tam, encaixe, 0.0)
	ajuste.add_child(inst)
	pivo.add_child(ajuste)
	_fantasma.add_child(pivo)
	for gi in CMMateriais._geometrias(inst):
		gi.material_override = CMPrevia.material("construir")
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if aabb.size != Vector3.ZERO:
		var cl := CMPrevia.cantos_l(aabb)
		var n := cl.size() / 2
		var cores := PackedColorArray()
		cores.resize(n)
		cores.fill(CMPrevia.cor("construir").lightened(0.3))
		var larg := PackedFloat32Array()
		larg.resize(n)
		larg.fill(CMPrevia.LARGURA_L)
		CMOverlay.adicionar(_fantasma, CMOverlay.malha_linhas(cl, cores, larg), "linha", false, CMPrevia.FANTASMA_ARESTA, 7)


func fantasma_ativador(preset: String, pos: Vector3, normal: Vector3) -> void:
	limpar_fantasma()
	var n: Node3D = CMGerador.no_ativador({"id": "fantasma", "preset": preset, "pos": CMMapa.arr(pos), "normal": CMMapa.arr(normal)}, true)
	_fantasma.add_child(n)
	for gi in CMMateriais._geometrias(n):
		gi.material_override = CMPrevia.material("construir")


## Linha sendo arrastada (ligação em criação).
func fantasma_linha(a: Vector3, b: Vector3, valido: bool) -> void:
	limpar_fantasma()
	var m := linha(a, b, CMTema.DESTAQUE if valido else CMTema.TEXTO_2, 0.032)
	_fantasma.add_child(m)


## `cor`: a do eixo que está sendo mexido (esticar pela alça), igual à alça e ao gizmo.
func mostrar_rotulo(pos: Vector3, texto: String, cor: Color = Color.WHITE) -> void:
	_rotulo.position = pos
	_rotulo.text = texto
	_rotulo.modulate = cor
	_rotulo.visible = true


static func _num(v: float) -> String:
	var r := snappedf(v, 0.01)
	if is_equal_approx(r, roundf(r)):
		return str(int(roundf(r)))
	return str(r)


# --- feedback -------------------------------------------------------------------

## Entrada: cai um pouco e assenta com um quique curto.
func aparecer(n: Node3D, espera: float = 0.0) -> void:
	var pos := n.position
	n.scale = Vector3(0.92, 0.6, 0.92)
	n.position = pos + Vector3(0, 0.35, 0)
	var tw := n.create_tween().set_parallel()
	if espera > 0.0:
		tw.tween_interval(espera)
		tw.chain()
	tw.tween_property(n, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "position", pos, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var a := _aabb_global(n)
	tw.chain().tween_callback(func():
		pulso(Vector3(a.get_center().x, a.position.y + 0.02, a.get_center().z), CMTema.DESTAQUE, maxf(a.size.x, a.size.z) * 0.6 + 0.4)
		poeira(Vector3(a.get_center().x, a.position.y + 0.05, a.get_center().z), a.size))


func quicar(n: Node3D) -> void:
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3(1.03, 0.97, 1.03), 0.06)
	tw.tween_property(n, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _sumir(n: Node3D) -> void:
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3(0.01, 0.01, 0.01), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)


## Anel que se expande no chão.
func pulso(pos: Vector3, cor: Color, raio_final: float = 1.0) -> void:
	var m := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.92
	t.outer_radius = 1.0
	t.rings = 40
	t.ring_segments = 4
	m.mesh = t
	var mat := _mat_unshaded(cor, 0.8)
	m.material_override = mat
	m.position = pos
	m.scale = Vector3(0.3, 0.3, 0.3) * raio_final
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overlay.add_child(m)
	var tw := m.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "scale", Vector3(1.2, 1.2, 1.2) * raio_final, 0.38)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.38)
	tw.chain().tween_callback(m.queue_free)


## Punhado de cubinhos que saltam do chão.
func poeira(pos: Vector3, tam: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.45
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(maxf(tam.x * 0.5, 0.2), 0.02, maxf(tam.z * 0.5, 0.2))
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var curva := Curve.new()
	curva.add_point(Vector2(0, 1))
	curva.add_point(Vector2(1, 0))
	p.scale_amount_curve = curva
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.06, 0.06)
	p.mesh = bm
	p.material_override = _mat_unshaded(Color("c9cdd3"), 0.85)
	p.position = pos
	overlay.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## Troca de modelo: o bloco antigo encolhe enquanto o novo cresce.
func trocar(id: String) -> void:
	if not nos.has(id):
		return
	var n: Node3D = nos[id]
	n.scale = Vector3(0.05, 0.05, 0.05)
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var a := _aabb_global(n)
	pulso(Vector3(a.get_center().x, a.position.y + 0.02, a.get_center().z), CMTema.DESTAQUE, maxf(a.size.x, a.size.z) * 0.7 + 0.5)
	poeira(Vector3(a.get_center().x, a.position.y + 0.05, a.get_center().z), a.size)


func _aabb_global(n: Node3D) -> AABB:
	var id := str(n.name)
	var o := cmd.mapa.achar(id)
	if cmd.mapa.tipo_de(id) == "blocos":
		return CMMapa.aabb_bloco(o)
	if cmd.mapa.tipo_de(id) == "tracos":
		return CMTracos.aabb(o, 2.0)
	var p := n.global_position
	return AABB(p - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 0.6, 0.6))


func _mat_unshaded(cor: Color, alfa: float = 1.0, sem_profundidade: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(cor, alfa)
	if alfa < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = sem_profundidade
	if sem_profundidade:
		m.render_priority = 5
	return m


# --- simulação ------------------------------------------------------------------

func definir_simulacao(ligada: bool) -> void:
	simulando = ligada
	if not ligada:
		# A simulação mexeu nos nós (portas abertas, objetos escondidos): refaz tudo do zero.
		reconstruir({"tipo": "recarregado", "sem_reuso": true})
		return
	for id in nos:
		var n = nos[id]
		if n is CMAtivador:
			n.definir_simulando(true)
	atualizar_alcas()
	atualizar_linhas()


func simular_clique(id: String) -> void:
	var n = nos.get(id)
	if n is CMAtivador:
		n.interagir(null)


# --- esconder -------------------------------------------------------------------

func esconder(ids: Array) -> void:
	for id in ids:
		escondidos[id] = true
		if nos.has(id):
			var n: Node3D = nos[id]
			var tw := n.create_tween()
			tw.tween_property(n, "scale", Vector3(0.01, 0.01, 0.01), 0.12)
			tw.tween_callback(func(): n.visible = false; n.scale = Vector3.ONE)
	_atualizar_pegaveis()


func mostrar(ids: Array) -> void:
	for id in ids:
		escondidos.erase(id)
		if nos.has(id):
			nos[id].visible = true
			aparecer(nos[id])
	_atualizar_pegaveis()


func mostrar_tudo() -> void:
	var ids := escondidos.keys()
	escondidos.clear()
	for id in ids:
		if nos.has(id):
			nos[id].visible = true
			aparecer(nos[id])
	_atualizar_pegaveis()


# --- transformar (G/R/S) e snap ---------------------------------------------------

var _xf_originais: Dictionary = {}
var _snap_marca: Node3D


## Caixa que envolve a seleção, pelas peças visíveis (blocos, peças de traço, ativadores).
func caixa_selecao(ids: Array = []) -> AABB:
	if ids.is_empty():
		ids = selecao
	ids = cmd.com_filhos(ids)
	var r := AABB()
	var primeiro := true
	for p in _pegaveis:
		if ids.has(p["id"]):
			r = p["aabb"] if primeiro else r.merge(p["aabb"])
			primeiro = false
	return r


## Caixas de tudo que pode servir de alvo de snap (menos os ids dados e o que está escondido).
func alvos_snap(excluir: Array) -> Array:
	var r: Array = []
	for p in _pegaveis:
		if not excluir.has(p["id"]) and p["tipo"] != "ouvintes":
			r.append(p["aabb"])
	return r


## Mostra os ids como se tivessem a transformação `xf` (em coordenadas do mundo), sem mexer nos dados.
func previa_transformar(ids: Array, xf: Transform3D, xfs: Dictionary = {}) -> void:
	for id in ids:
		if not nos.has(id) or not is_instance_valid(nos[id]):
			continue
		var n: Node3D = nos[id]
		var xf_id: Transform3D = xfs.get(id, xf)   # xfs: uma transformação por objeto (esticar vários)
		if not _xf_originais.has(id):
			_xf_originais[id] = n.global_transform
			CMPrevia.silhueta([n], true)   # a parte atrás de outros objetos aparece como silhueta
		# Snap suave: o nó desliza até `xf` (o alvo já alinhado); o 1º quadro vai direto.
		var sv: Dictionary = _sv_xf.get(id, {})
		_sv_xf[id] = {"alvo": xf_id, "visto": sv.get("visto", xf_id) if suavizar else xf_id}
		n.global_transform = _sv_xf[id]["visto"] * _xf_originais[id]
		var mi := n.get_node_or_null("Malha") as MeshInstance3D
		if mi != null:
			var refeita := malha_espelhada(id, xf_id, _xf_originais[id] * mi.transform)
			if refeita != null:
				if not _espelho_originais.has(id):
					_espelho_originais[id] = [mi, mi.mesh]
				mi.mesh = refeita
	for c in _alcas.get_children():
		c.visible = false
	_marcadores.visible = false
	_linhas.visible = false
	desenhar_pontilhado(ids)
	_cortes_sujo = true


var _espelho_originais := {}   # id -> [MeshInstance3D, a malha de antes da prévia]


## Espelho com o plano na origem do mundo: mexer no objeto muda o desenho, não só o lugar (o reflexo vai para o
## outro lado). Devolve a malha refeita para o bloco levado por `xf`, com o desenho antes em `no`; null se o bloco
## não é desses (aí mover o nó basta).
func malha_espelhada(id: String, xf: Transform3D, no: Transform3D) -> ArrayMesh:
	if cmd.mapa.tipo_de(id) != "blocos":
		return null
	var b := cmd.mapa.achar(id)
	if not CMEspelho.tem(b) or CMEspelho.referencia(b) != "mundo":
		return null
	var copia := CMEspelho.previa_mundo(b, xf, no)
	if copia.is_empty():
		return null
	return CMGerador.malha_do_bloco(copia, cmd._kit(), cmd.mapa.grade_passo(), CMFormas.dims_locais(b), copia["malha"])


## Contorno pontilhado do que está sendo movido: a caixa de cada objeto no destino (forte) e onde
## estava (fraca), desenhado por cima de tudo para se ver através dos outros blocos.
var _pontilhado: MeshInstance3D
var _pontilhado_origem := {}   # id -> AABB de quando começou


func desenhar_pontilhado(ids: Array) -> void:
	if _pontilhado == null:
		_pontilhado = MeshInstance3D.new()
		_pontilhado.name = "Pontilhado"
		_pontilhado.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Tracejado em espaço de tela (CMOverlay): 1,25 px de qualquer distância, suavizado, por cima.
		_pontilhado.material_override = CMOverlay.material("linha", true, 1.0, 7)
		overlay.add_child(_pontilhado)
	var im := {"pares": PackedVector3Array(), "cores": PackedColorArray()}
	var dist := camera.global_position.distance_to(caixa_selecao(ids).get_center()) if not ids.is_empty() else 10.0
	var traco := clampf(dist * 0.012, 0.06, 0.5)   # comprimento do pedaço; o vazio tem o mesmo tamanho
	for id in cmd.com_filhos(ids):
		if not nos.has(id) or not is_instance_valid(nos[id]) or cmd.mapa.tipo_de(id) in ["grupos", "ligacoes"]:
			continue
		var n: Node3D = nos[id]
		var agora := CMGerador.aabb_de(n, n.global_transform)
		if not _pontilhado_origem.has(id):
			var o: Transform3D = _xf_originais.get(id, n.global_transform)
			_pontilhado_origem[id] = CMGerador.aabb_de(n, o)
		_caixa_pontilhada(im, agora, Color(CMTema.DESTAQUE.lightened(0.35), 0.95), traco)
		_caixa_pontilhada(im, _pontilhado_origem[id], Color(1, 1, 1, 0.3), traco)
	var pares: PackedVector3Array = im["pares"]
	var larg := PackedFloat32Array()
	larg.resize(pares.size() / 2)
	larg.fill(1.25)
	_pontilhado.mesh = CMOverlay.malha_linhas(pares, im["cores"], larg) if pares.size() >= 2 else null
	_pontilhado.visible = true


## Pedaços do tracejado de uma caixa (`im` = {pares, cores} para o CMOverlay.malha_linhas).
func _caixa_pontilhada(im: Dictionary, a: AABB, cor: Color, traco: float) -> void:
	for ar in CMEdicao.ARESTAS:
		var p0 := _canto_aabb(a, ar[0])
		var p1 := _canto_aabb(a, ar[1])
		var l := p0.distance_to(p1)
		var d := (p1 - p0) / maxf(l, 0.0001)
		var t := 0.0
		while t < l:
			im["pares"].append(p0 + d * t)
			im["pares"].append(p0 + d * minf(t + traco, l))
			im["cores"].append(cor)
			t += traco * 2.0


static func _canto_aabb(a: AABB, i: int) -> Vector3:
	return Vector3(a.end.x if i & 1 else a.position.x, a.end.y if i & 2 else a.position.y, a.end.z if i & 4 else a.position.z)


## Guarda onde os objetos estão agora, para o contorno fraco da origem (chamar antes de mover os nós).
func marcar_origem_pontilhado(ids: Array) -> void:
	_pontilhado_origem.clear()
	for id in cmd.com_filhos(ids):
		if nos.has(id) and is_instance_valid(nos[id]):
			_pontilhado_origem[id] = CMGerador.aabb_de(nos[id], nos[id].global_transform)


func limpar_pontilhado() -> void:
	_pontilhado_origem.clear()
	if _pontilhado:
		_pontilhado.visible = false
		_pontilhado.mesh = null


func fim_previa_transformar() -> void:
	_sv_xf.clear()   # soltar assenta na hora
	for id in _espelho_originais:
		if is_instance_valid(_espelho_originais[id][0]):
			_espelho_originais[id][0].mesh = _espelho_originais[id][1]
	_espelho_originais.clear()
	fim_cortes()
	limpar_pontilhado()
	for id in _xf_originais:
		if nos.has(id) and is_instance_valid(nos[id]):
			nos[id].global_transform = _xf_originais[id]
			CMPrevia.silhueta([nos[id]], false)
	_xf_originais.clear()
	_marcadores.visible = true
	_linhas.visible = true
	marcar_snap({})
	atualizar_alcas()


## Destaca o alvo do snap: {pos, tipo: "vertice"|"aresta"|"face"|"grade", a?, b?, face?: [4 pontos]}.
func marcar_snap(info: Dictionary) -> void:
	if _snap_marca == null:
		_snap_marca = Node3D.new()
		overlay.add_child(_snap_marca)
	for c in _snap_marca.get_children():
		c.queue_free()
	if info.is_empty() or info.get("tipo", "") == "grade":
		return
	var cor := Color("ffd166")
	var m := MeshInstance3D.new()
	var tam := clampf(camera.global_position.distance_to(info["pos"]) * 0.012, 0.04, 0.4)
	if info["tipo"] == "vertice":
		var s := SphereMesh.new()
		s.radius = tam
		s.height = tam * 2
		m.mesh = s
	else:
		var b := BoxMesh.new()
		b.size = Vector3.ONE * tam * 1.3
		m.mesh = b
		m.rotation = Vector3(0, PI * 0.25, PI * 0.25)
	m.material_override = _mat_unshaded(cor, 1.0, true)
	m.position = info["pos"]
	_snap_marca.add_child(m)
	var esp := tam * 0.25
	if info["tipo"] == "aresta":
		_snap_marca.add_child(_reta(info["a"], info["b"], cor, esp))
	elif info["tipo"] == "face":
		var f: Array = info["face"]
		for i in 4:
			_snap_marca.add_child(_reta(f[i], f[(i + 1) % 4], Color(cor, 0.8), esp))


func _reta(a: Vector3, b: Vector3, cor: Color, raio_r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = raio_r
	c.bottom_radius = raio_r
	c.height = a.distance_to(b)
	c.radial_segments = 6
	c.rings = 1
	m.mesh = c
	m.material_override = _mat_unshaded(cor, 1.0, true)
	var meio := (a + b) * 0.5
	var dir := (b - a).normalized()
	var base := Basis()
	if dir.length() > 0.5:
		var lado := dir.cross(Vector3.FORWARD if absf(dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		base = Basis(lado, dir, lado.cross(dir)).orthonormalized()
	m.transform = Transform3D(base, meio)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Muitas retas grossas num nó só: faixas de largura fixa na tela (CMOverlay), com profundidade e o
## fantasma fraco do que está atrás. Uma `_reta` por aresta (cilindro + material) custava dezenas de ms
## quando eram centenas de arestas.
func _retas_lote(pai: Node3D, a: PackedVector3Array, b: PackedVector3Array, cor: Color, largura: float = CMOverlay.LARGURA_SEL) -> void:
	if a.is_empty():
		return
	var cores := PackedColorArray()
	cores.resize(a.size())
	cores.fill(cor)
	var larg := PackedFloat32Array()
	larg.resize(a.size())
	larg.fill(largura)
	CMOverlay.adicionar(pai, CMOverlay.malha_faixas(a, b, cores, larg), "linha", false, CMOverlay.FANTASMA, 6)


# --- modo edição (vértice, aresta, face) ------------------------------------------

const COR_EDICAO := CMOverlay.SEL      # selecionado, como o laranja do Blender
var modo_edicao := false
## As alças só aparecem na ferramenta Selecionar (nas outras, o gizmo).
var mostrar_alcas := true
var _edicao: Node3D


## Desenha as caixas em edição: arestas, vértices (modo vértice) ou pontos das faces (modo face),
## com as partes escolhidas em laranja.
func desenhar_edicao(caixas: Dictionary, partes: Dictionary, modo: String) -> void:
	if _edicao == null:
		_edicao = Node3D.new()
		_edicao.name = "Edicao"
		overlay.add_child(_edicao)
	for c in _edicao.get_children():
		c.queue_free()
	_lote_pos = PackedVector3Array()
	_lote_cor = PackedColorArray()
	_lote_uv = PackedVector2Array()
	if caixas.is_empty():
		return
	# Como o modo edição do Blender: arestas finas e escuras (laranja e mais grossas quando escolhidas),
	# vértices só no modo vértice, pontos de face só no modo face; tudo com profundidade (CMOverlay).
	var pares := PackedVector3Array()
	var cores := PackedColorArray()
	var larg := PackedFloat32Array()
	var tri := PackedVector3Array()
	for id in caixas:
		var a: AABB = caixas[id]
		var sel: Array = partes.get(id, [])
		for e in CMEdicao.ARESTAS:
			var marcada: bool = sel.has(e[0]) and sel.has(e[1])
			pares.append(CMComandos.canto(a, e[0]))
			pares.append(CMComandos.canto(a, e[1]))
			cores.append(CMOverlay.SEL if marcada else CMOverlay.ARESTA)
			larg.append(CMOverlay.LARGURA_SEL if marcada else CMOverlay.LARGURA)
		match modo:
			"vertice":
				for i in 8:
					_ponto_edicao(CMComandos.canto(a, i), CMOverlay.SEL if sel.has(i) else CMOverlay.VERTICE, CMOverlay.RAIO_VERTICE_SEL if sel.has(i) else CMOverlay.RAIO_VERTICE, CMOverlay.HALO if sel.has(i) else CMOverlay.DISCO)
			"face":
				for f in CMEdicao.FACES.size():
					var cs: Array = CMEdicao.FACES[f]
					var marcada: bool = cs.all(func(i): return sel.has(i))
					var centro := Vector3.ZERO
					for i in cs:
						centro += CMComandos.canto(a, i) * 0.25
					_ponto_edicao(centro, CMOverlay.SEL if marcada else CMOverlay.VERTICE, CMOverlay.RAIO_FACE, CMOverlay.HALO if marcada else CMOverlay.DISCO)
					if marcada:
						for i in [0, 1, 2, 0, 2, 3]:
							tri.append(CMComandos.canto(a, cs[i]))
	if not tri.is_empty():
		var tc := PackedColorArray()
		tc.resize(tri.size())
		tc.fill(CMOverlay.FACE_SEL)
		CMOverlay.adicionar(_edicao, CMOverlay.malha_faces(tri, tc), "face", false, 0.35, 4)
	CMOverlay.adicionar(_edicao, CMOverlay.malha_linhas(pares, cores, larg), "linha", false, CMOverlay.FANTASMA, 5)
	_escalar_pontos_edicao()


## Pontos redondos de tamanho fixo na tela (vértices e centros de face da edição): vão todos numa malha
## só (CMOverlay: um quadradinho por ponto, o círculo sai no shader, sem POINT_SIZE), com profundidade e
## o fantasma fraco do que está atrás. Um nó por ponto não aguenta a edição de uma malha com milhares de
## vértices, que redesenha a cada movimento do mouse.
var _lote_pos := PackedVector3Array()
var _lote_cor := PackedColorArray()
var _lote_uv := PackedVector2Array()


func _ponto_edicao(p: Vector3, cor: Color, raio_px: float, forma: float = CMOverlay.DISCO) -> void:
	_lote_pos.append(p)
	_lote_cor.append(cor)
	_lote_uv.append(Vector2(raio_px, forma))


## Acrescenta ao lote vários pontos de uma vez (posições, cores e raios em pixels já montados).
func _pontos_edicao_lote(pos: PackedVector3Array, cor: PackedColorArray, raio: PackedVector2Array) -> void:
	_lote_pos.append_array(pos)
	_lote_cor.append_array(cor)
	_lote_uv.append_array(raio)


## Desenha os pontos acumulados por `_ponto_edicao` (de uma vez) e esvazia o lote.
func _escalar_pontos_edicao() -> void:
	if _lote_pos.is_empty() or _edicao == null:
		return
	# _lote_uv já é (raio em px, forma), o UV2 do shader de pontos.
	CMOverlay.adicionar(_edicao, CMOverlay.malha_pontos_uv2(_lote_pos, _lote_cor, _lote_uv), "ponto", false, CMOverlay.FANTASMA, 7)
	_lote_pos = PackedVector3Array()
	_lote_cor = PackedColorArray()
	_lote_uv = PackedVector2Array()


func _mundo_por_px(p: Vector3) -> float:
	var alt := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return camera.size / alt
	var d := camera.global_position.distance_to(p)
	return d * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) / alt


# --- gizmos (ferramentas Mover, Girar, Escalar e Transformar) ----------------------

const COR_X := Color("ff95a0")   # eixos em pastel, claros e nítidos (com o contorno escuro do CMOverlay)
const COR_Y := Color("b8e88a")
const COR_Z := Color("8cc2ff")
const GIZMO_PX := 135.0   # comprimento das setas na tela (1,5× o antigo: o usuário achou pequeno)
var gizmo_tipo := ""
var gizmo_pos := Vector3.ZERO
var gizmo_sem_giro := false
## Orientação do gizmo: a do mundo (Global) ou a do bloco (Local).
var gizmo_base := Basis.IDENTITY
var _anel_tela: Node3D
var _gizmo: Node3D
## Os três anéis de giro: cada eixo e os dois vetores que desenham o círculo perpendicular a ele.
const ANEIS := {"x": [Vector3.UP, Vector3.BACK], "y": [Vector3.BACK, Vector3.RIGHT], "z": [Vector3.RIGHT, Vector3.UP]}
const COR_TRACKBALL := Color("c9bff0")   # lilás claro: o anel de fora e o centro do giro livre
const RAIO_TRACKBALL := 1.3
var _gizmo_feito := ""
## Peças do gizmo: cada uma tem uma camada na frente (inteira) e uma por trás (translúcida, para o que
## está escondido pela geometria). {raiz, eixo, modo, cor, vis, oc}
var _pecas_gizmo: Array = []
var _gizmo_hover := {}
## A parte escondida pela geometria com a mesma opacidade: o gizmo inteiro chapado, numa cor só por eixo
## (com 0,75 o cabo ficava mais escuro onde entrava no bloco).
const GIZMO_ALFA_OCULTO := 1.0


func gizmo_tamanho() -> float:
	return _mundo_por_px(gizmo_pos) * GIZMO_PX * CMTema.escala


## tipo: "", "mover", "girar", "escalar" ou "transformar".
func definir_gizmo(tipo: String, pos: Vector3, sem_giro: bool = false, base: Basis = Basis.IDENTITY) -> void:
	gizmo_tipo = tipo
	gizmo_pos = pos
	gizmo_sem_giro = sem_giro
	gizmo_base = base
	if _gizmo == null:
		_gizmo = Node3D.new()
		_gizmo.name = "Gizmo"
		overlay.add_child(_gizmo)
	var chave := "%s:%s:%s" % [tipo, sem_giro, CMEixos.z_acima]   # Z para cima troca as cores: refaz
	if chave != _gizmo_feito:
		_gizmo_feito = chave
		for c in _gizmo.get_children():
			c.queue_free()
		_pecas_gizmo.clear()
		_gizmo_hover = {}
		_anel_tela = null
		_montar_gizmo(tipo, sem_giro)
	_gizmo.visible = tipo != ""
	_ajustar_gizmo()


func _montar_gizmo(tipo: String, sem_giro: bool) -> void:
	if tipo == "":
		return
	var eixos := [[Vector3.RIGHT, CMEixos.cor("x")], [Vector3.UP, CMEixos.cor("y")], [Vector3.BACK, CMEixos.cor("z")]]
	for par in eixos:
		var d: Vector3 = par[0]
		var cor: Color = par[1]
		var nome_eixo: String = {Vector3.RIGHT: "x", Vector3.UP: "y", Vector3.BACK: "z"}[d]
		if tipo in ["mover", "transformar"]:
			# Haste fina suavizada e a ponta numa seta plana voltada para a tela (aparência de UI 2D
			# por cima da vista, sem cone com volume nem luz).
			_gizmo.add_child(_peca_linhas([d * 0.18, d * 0.84], cor, nome_eixo, "mover"))
			_gizmo.add_child(_peca_marca(d * 0.9, d * 1.2, cor, nome_eixo, "mover", 11.0, CMOverlay.SETA))
		if tipo in ["escalar", "transformar"]:
			var ate := 0.62 if tipo == "transformar" else 0.84
			if tipo == "escalar":
				_gizmo.add_child(_peca_linhas([d * 0.18, d * ate], cor, nome_eixo, "escalar"))
			_gizmo.add_child(_peca_marca(d * (ate + 0.05), d * (ate + 0.3), cor, nome_eixo, "escalar", 9.0, CMOverlay.QUADRADO))
	if tipo in ["mover", "transformar"]:
		# Quadradinhos de plano: arrastar anda nos dois eixos de uma vez (Shift+X, Shift+Y, Shift+Z).
		# Planos e chapados: um preenchimento leve e o contorno de 1 px na cor do eixo.
		for plano in [["y", Vector3.RIGHT, Vector3.BACK, CMEixos.cor("y")], ["x", Vector3.UP, Vector3.BACK, CMEixos.cor("x")], ["z", Vector3.RIGHT, Vector3.UP, CMEixos.cor("z")]]:
			var a1: Vector3 = plano[1]
			var a2: Vector3 = plano[2]
			var cs: Array = []
			for c in [Vector2(0.25, 0.25), Vector2(0.43, 0.25), Vector2(0.43, 0.43), Vector2(0.25, 0.43)]:
				cs.append(a1 * c.x + a2 * c.y)
			var tri := PackedVector3Array([cs[0], cs[1], cs[2], cs[0], cs[2], cs[3]])
			var tc := PackedColorArray()
			tc.resize(6)
			tc.fill(Color.WHITE)
			var eixo_p := "-" + str(plano[0])
			_gizmo.add_child(_peca_ov(CMOverlay.malha_faces(tri, tc), "face", Color(plano[3], 0.32), eixo_p, "mover"))
			_gizmo.add_child(_peca_linhas([cs[0], cs[1], cs[2], cs[3], cs[0]], Color(plano[3], 0.9), eixo_p, "mover", 1.0))
	if tipo in ["girar", "transformar"] and not sem_giro:
		# Um anel por eixo (X, Y e Z) e um de fora, de frente para a tela, que gira livre (trackball).
		for n in ANEIS:
			var uv: Array = ANEIS[n]
			var anel: Array = []
			for i in 97:
				var ang := TAU * i / 96.0
				anel.append((uv[0] * cos(ang) + uv[1] * sin(ang)) * 1.1)
			_gizmo.add_child(_peca_linhas(anel, CMEixos.cor(n), n, "girar"))
		var fora: Array = []
		for i in 97:
			var ang := TAU * i / 96.0
			fora.append(Vector3(cos(ang), sin(ang), 0.0) * RAIO_TRACKBALL)
		_anel_tela = _peca_linhas(fora, COR_TRACKBALL, "t", "girar", 1.0)
		_gizmo.add_child(_anel_tela)
	# Centro: um aro branco de tamanho fixo na tela.
	var raiz := Node3D.new()
	var centro := CMOverlay.alca(Color.WHITE, 8.0, CMOverlay.ANEL)
	centro.set_instance_shader_parameter("escala_do_no", 0.0)
	raiz.add_child(centro)
	_pecas_gizmo.append({"raiz": raiz, "eixo": "t" if tipo == "girar" else "", "modo": "escalar" if tipo == "escalar" else ("girar" if tipo == "girar" else "mover"), "cor": Color.WHITE, "ov": [centro]})
	_gizmo.add_child(raiz)


## Peça do gizmo feita de linhas de largura fixa na tela (hastes e anel), uma polilinha por `pts`. Como
## as outras peças, tem a camada da frente (com profundidade) e a de trás (translúcida, por cima de tudo);
## a cor vai no parâmetro de instância `tinta`, que o realce troca sem refazer a malha.
func _peca_linhas(pts: Array, cor: Color, eixo: String, modo: String, largura: float = CMOverlay.LARGURA_GIZMO) -> Node3D:
	var pares := PackedVector3Array()
	for i in pts.size() - 1:
		pares.append(pts[i])
		pares.append(pts[i + 1])
	var n := pares.size() / 2
	var cores := PackedColorArray()
	cores.resize(n)
	cores.fill(Color.WHITE)
	var larg := PackedFloat32Array()
	larg.resize(n)
	larg.fill(largura)
	return _peca_ov(CMOverlay.malha_linhas(pares, cores, larg, pts.size() <= 2), "linha", cor, eixo, modo)


## Marca plana do gizmo (seta ou quadradinho) em `em`, apontando para `para` na tela; raio em px.
func _peca_marca(em: Vector3, para: Vector3, cor: Color, eixo: String, modo: String, raio_px: float, forma: float) -> Node3D:
	var mesh := CMOverlay.malha_marcas(PackedVector3Array([em]), PackedVector3Array([para]), PackedColorArray([Color.WHITE]), PackedVector2Array([Vector2(raio_px, forma)]))
	return _peca_ov(mesh, "marca", cor, eixo, modo)


## Peça do gizmo com uma malha do CMOverlay: a camada da frente e a de trás, cor na `tinta`.
func _peca_ov(mesh: ArrayMesh, tipo: String, cor: Color, eixo: String, modo: String) -> Node3D:
	var raiz := Node3D.new()
	var oc := MeshInstance3D.new()
	oc.mesh = mesh
	oc.material_override = CMOverlay.material(tipo, true, GIZMO_ALFA_OCULTO, 9)
	oc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	oc.set_instance_shader_parameter("tinta", cor)
	raiz.add_child(oc)
	var vis := MeshInstance3D.new()
	vis.mesh = mesh
	vis.material_override = CMOverlay.material(tipo, false, 1.0, 10)
	vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vis.set_instance_shader_parameter("tinta", cor)
	raiz.add_child(vis)
	_pecas_gizmo.append({"raiz": raiz, "eixo": eixo, "modo": modo, "cor": cor, "vis": vis, "oc": oc, "ov": [oc, vis]})
	return raiz


## Destaca a peça do gizmo sob o mouse (a que `gizmo_em` devolveu): mais clara e mais cheia.
func gizmo_realcar(h: Dictionary) -> void:
	if h == _gizmo_hover:
		return
	_gizmo_hover = h
	for p in _pecas_gizmo:
		var alvo: bool = not h.is_empty() and p["eixo"] == str(h.get("eixo", "")) and p["modo"] == str(h.get("modo", ""))
		var cor: Color = p["cor"]
		var cv: Color = cor.lerp(Color.WHITE, 0.3) if alvo else cor   # realce: a cor plana um pouco mais clara
		cv.a = minf(cor.a + (0.3 if alvo else 0.0), 1.0)
		if p.has("ov"):
			for mi: MeshInstance3D in p["ov"]:
				mi.set_instance_shader_parameter("tinta", cv)
			continue
		p["vis"].material_override.albedo_color = cv
		p["oc"].material_override.albedo_color = Color(cv, cv.a * (GIZMO_ALFA_OCULTO + (0.3 if alvo else 0.0)))


## Que parte do gizmo está sob o mouse: {} ou {"modo": mover|girar|escalar, "eixo": ""|x|y|z}.
func gizmo_em(mouse: Vector2) -> Dictionary:
	if _gizmo == null or not _gizmo.visible or gizmo_tipo == "":
		return {}
	var s := gizmo_tamanho()
	var o := gizmo_pos
	var raio_px := 12.0 * CMTema.escala
	var nomes := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}
	var melhor := {}
	var md := raio_px
	for n in nomes:
		var d: Vector3 = gizmo_base * nomes[n]
		if gizmo_tipo in ["escalar", "transformar"]:
			var ponta := o + d * s * ((0.66 if gizmo_tipo == "transformar" else 0.88))
			var dist := camera.unproject_position(ponta).distance_to(mouse)
			if dist < md + 2.0:
				md = dist
				melhor = {"modo": "escalar", "eixo": n}
		if gizmo_tipo in ["mover", "transformar"] or gizmo_tipo == "escalar":
			var a := camera.unproject_position(o + d * s * 0.16)
			var b := camera.unproject_position(o + d * s * 1.0)
			var dist := Geometry2D.get_closest_point_to_segment(mouse, a, b).distance_to(mouse)
			if dist < md:
				md = dist
				melhor = {"modo": "escalar" if gizmo_tipo == "escalar" else "mover", "eixo": n}
	if gizmo_tipo in ["mover", "transformar"] and melhor.is_empty():
		for plano in [["y", Vector3.RIGHT, Vector3.BACK], ["x", Vector3.UP, Vector3.BACK], ["z", Vector3.RIGHT, Vector3.UP]]:
			var a1: Vector3 = gizmo_base * plano[1]
			var a2: Vector3 = gizmo_base * plano[2]
			var poli := PackedVector2Array()
			for c in [Vector2(0.24, 0.24), Vector2(0.44, 0.24), Vector2(0.44, 0.44), Vector2(0.24, 0.44)]:
				poli.append(camera.unproject_position(o + (a1 * c.x + a2 * c.y) * s))
			if Geometry2D.is_point_in_polygon(mouse, poli):
				melhor = {"modo": "mover", "eixo": "-" + str(plano[0])}
				break
	if gizmo_tipo in ["girar", "transformar"] and not gizmo_sem_giro and melhor.is_empty():
		for n in ANEIS:
			var uv: Array = ANEIS[n]
			var anterior := Vector2.ZERO
			for i in 65:
				var ang := TAU * i / 64.0
				var p := camera.unproject_position(o + gizmo_base * (uv[0] * cos(ang) + uv[1] * sin(ang)) * s * 1.1)
				if i > 0:
					var dist := Geometry2D.get_closest_point_to_segment(mouse, anterior, p).distance_to(mouse)
					if dist < md:
						md = dist
						melhor = {"modo": "girar", "eixo": n}
				anterior = p
		if melhor.is_empty():
			# O anel de fora (de frente para a tela) é o trackball.
			var centro_px := camera.unproject_position(o)
			if absf(mouse.distance_to(centro_px) - RAIO_TRACKBALL * GIZMO_PX * CMTema.escala) < raio_px:
				melhor = {"modo": "girar", "eixo": "t"}
	if melhor.is_empty() and camera.unproject_position(o).distance_to(mouse) < 14.0 * CMTema.escala:
		melhor = {"modo": "escalar" if gizmo_tipo == "escalar" else ("girar" if gizmo_tipo == "girar" else "mover"), "eixo": "t" if gizmo_tipo == "girar" else ""}
	return melhor
