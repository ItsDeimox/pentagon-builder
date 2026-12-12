@tool
class_name CMClima
extends Node
## "Clima de jogo": deixa a vista com cara de jogo aconchegante de construir (céu em gradiente,
## neblina leve de distância, luz quente, cor um pouco mais viva, vinheta suave e poeira no ar).
## Só a vista do editor muda: materiais e mapa gerado ficam iguais. Desligado, a vista volta
## exatamente ao ambiente técnico de antes (os valores originais são guardados na primeira vez).
## Combina com os modos de vista (CMModosVista): em Chapado e Raio-X a neblina, a vinheta e a poeira
## somem, porque atrapalham ler a forma. Barato: nenhum custo por bloco; a cada quadro só compara a
## distância da câmera e o modo de vista.

const PRESETS := {
	"dia": {
		"nome": "Dia",
		"ceu_topo": Color("7f9fd6"), "ceu_horizonte": Color("f2d6c4"),
		"chao_horizonte": Color("d9c3bd"), "chao_fundo": Color("5d5a73"),
		"neblina": Color("e8d3cc"), "ambiente": Color("c9c3e0"), "ambiente_forca": 0.55,
		"sol": Color("fff0d9"), "sol_forca": 1.25, "contra": Color("b9b4ff"), "contra_forca": 0.3,
		"vinheta": Color("2a2140"), "poeira": Color(1.0, 0.96, 0.85, 0.55),
	},
	"entardecer": {
		"nome": "Entardecer",
		"ceu_topo": Color("6a6fb8"), "ceu_horizonte": Color("ffb98a"),
		"chao_horizonte": Color("e0a58f"), "chao_fundo": Color("4a3f5e"),
		"neblina": Color("f0b79b"), "ambiente": Color("d6b5c8"), "ambiente_forca": 0.5,
		"sol": Color("ffd2a1"), "sol_forca": 1.2, "contra": Color("a48cff"), "contra_forca": 0.35,
		"vinheta": Color("3a1f3a"), "poeira": Color(1.0, 0.85, 0.65, 0.6),
	},
	"noite": {
		"nome": "Noite assombrada",
		"ceu_topo": Color("1d1633"), "ceu_horizonte": Color("5b3f86"),
		"chao_horizonte": Color("4a3670"), "chao_fundo": Color("150f24"),
		"neblina": Color("4f3a78"), "ambiente": Color("8f7ccc"), "ambiente_forca": 0.6,
		"sol": Color("c9b8ff"), "sol_forca": 0.85, "contra": Color("7fe0d0"), "contra_forca": 0.35,
		"vinheta": Color("0c0818"), "poeira": Color(0.7, 1.0, 0.92, 0.7),
	},
}
const PRESET_PADRAO := "dia"

## Vinheta: escurece só as bordas, na cor do preset (nunca preto puro).
const SHADER_VINHETA := """
shader_type canvas_item;
uniform vec4 cor : source_color = vec4(0.16, 0.13, 0.25, 1.0);
uniform float forca = 0.32;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, 0.8);
	float d = length(p) * 1.45;
	COLOR = vec4(cor.rgb, forca * smoothstep(0.55, 1.05, d));
}
"""

var vista: CMVista
var ligado := true
var preset := PRESET_PADRAO
var _env: Environment
var _sol: DirectionalLight3D
var _contra: DirectionalLight3D
var _base := {}
var _vinheta: ColorRect
var _camada: CanvasLayer
var _poeira: GPUParticles3D
var _modo := ""
var _dist := -1.0
## Fades: cores de -> para em FADE segundos (_t de 0 a 1) e o "extra" (neblina, vinheta e poeira)
## subindo ou descendo até _extra_alvo. Nada liga nem some num corte seco.
const FADE := 0.9
var _de := {}
var _para := {}
var _t := 1.0
var _extra := 0.0
var _extra_alvo := 0.0
var _vinheta_forca := 0.32
var _poeira_cor := Color(1, 1, 1, 0.5)


## Põe o clima na vista (cria o nó se ainda não existe) e devolve o nó.
static func em(v: CMVista) -> CMClima:
	var c := v.get_node_or_null("CMClima") as CMClima
	if c == null:
		c = CMClima.new()
		c.name = "CMClima"
		c.vista = v
		v.add_child(c)
	return c


func _ready() -> void:
	if vista == null:
		vista = get_parent() as CMVista
	for c in vista.get_children():
		if c is WorldEnvironment and _env == null:
			_env = (c as WorldEnvironment).environment
		elif c is DirectionalLight3D:
			if _sol == null:
				_sol = c
			elif _contra == null:
				_contra = c
	_guardar_base()
	aplicar(true)


func definir(liga: bool, p: String = "", instantaneo: bool = false) -> void:
	ligado = liga
	if p != "" and PRESETS.has(p):
		preset = p
	if is_inside_tree():
		aplicar(instantaneo)


## Partes que ficam ligadas (o destino: durante um fade elas ainda estão chegando lá).
func estado() -> Dictionary:
	return {
		"ligado": ligado, "preset": preset, "modo": _modo,
		"neblina": _extra_alvo > 0.0, "vinheta": _extra_alvo > 0.0, "poeira": _extra_alvo > 0.0,
		"extra": _extra, "transicao": _t < 1.0 or _extra != _extra_alvo,
	}


func _guardar_base() -> void:
	if _env == null or not _base.is_empty():
		return
	_base = {
		"tone": _env.tonemap_mode, "adj": _env.adjustment_enabled,
		"cores": _cores_atuais(),
	}


## Tudo que o clima mistura, no estado em que está agora.
func _cores_atuais() -> Dictionary:
	var mat := _env.sky.sky_material as ProceduralSkyMaterial if _env.sky else null
	var d := {
		"amb": _env.ambient_light_color, "amb_f": _env.ambient_light_energy,
		"sat": _env.adjustment_saturation, "con": _env.adjustment_contrast,
		"neblina": _env.fog_light_color,
	}
	if mat:
		d["ceu0"] = mat.sky_top_color
		d["ceu1"] = mat.sky_horizon_color
		d["ceu2"] = mat.ground_horizon_color
		d["ceu3"] = mat.ground_bottom_color
	if _sol:
		d["sol"] = _sol.light_color
		d["sol_f"] = _sol.light_energy
	if _contra:
		d["contra"] = _contra.light_color
		d["contra_f"] = _contra.light_energy
	return d


func _por_cores(d: Dictionary) -> void:
	var mat := _env.sky.sky_material as ProceduralSkyMaterial if _env.sky else null
	_env.ambient_light_color = d["amb"]
	_env.ambient_light_energy = d["amb_f"]
	_env.adjustment_saturation = d["sat"]
	_env.adjustment_contrast = d["con"]
	_env.fog_light_color = d["neblina"]
	if mat and d.has("ceu0"):
		mat.sky_top_color = d["ceu0"]
		mat.sky_horizon_color = d["ceu1"]
		mat.ground_horizon_color = d["ceu2"]
		mat.ground_bottom_color = d["ceu3"]
	if _sol and d.has("sol"):
		_sol.light_color = d["sol"]
		_sol.light_energy = d["sol_f"]
	if _contra and d.has("contra"):
		_contra.light_color = d["contra"]
		_contra.light_energy = d["contra_f"]


## `instantaneo`: sem fade (abrir o editor já no clima salvo).
func aplicar(instantaneo: bool = false) -> void:
	if _env == null:
		return
	_modo = CMModosVista.modo(vista)
	var alvo: Dictionary = _base["cores"].duplicate()
	var p: Dictionary = PRESETS.get(preset, PRESETS[PRESET_PADRAO])
	if ligado:
		alvo = {
			"ceu0": p["ceu_topo"], "ceu1": p["ceu_horizonte"], "ceu2": p["chao_horizonte"], "ceu3": p["chao_fundo"],
			"amb": p["ambiente"], "amb_f": p["ambiente_forca"], "sat": 1.08, "con": 1.03, "neblina": p["neblina"],
			"sol": p["sol"], "sol_f": p["sol_forca"], "contra": p["contra"], "contra_f": p["contra_forca"],
		}
		_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		_env.adjustment_enabled = true
		var mat := _env.sky.sky_material as ProceduralSkyMaterial if _env.sky else null
		if mat:
			mat.sky_curve = 0.12
			mat.ground_curve = 0.06
		_env.fog_mode = Environment.FOG_MODE_DEPTH
		_env.fog_light_energy = 1.0
		_env.fog_sky_affect = 0.0
		_env.fog_depth_curve = 1.6
		_garantir_vinheta()
		(_vinheta.material as ShaderMaterial).set_shader_parameter("cor", p["vinheta"])
		_vinheta_forca = 0.45 if preset == "noite" else 0.32
		_garantir_poeira()
		_poeira_cor = p["poeira"]
	# O que atrapalha ler a forma some no Chapado e no Raio-X.
	_extra_alvo = 1.0 if ligado and not _modo in ["chapado", "raio_x"] else 0.0
	if _poeira and _extra_alvo > 0.0:
		_poeira.visible = true
		_poeira.emitting = true
	_de = _cores_atuais()
	_para = alvo
	_t = 0.0
	if instantaneo:
		_t = 1.0
		_extra = _extra_alvo
		_por_cores(_para)
		if not ligado:
			_env.tonemap_mode = _base["tone"]
			_env.adjustment_enabled = _base["adj"]
	set_process(true)
	_dist = -1.0
	_passo_fade(0.0)


## A neblina acompanha o zoom: começa bem depois do que se está olhando e fecha no horizonte, então
## perto nada fica lavado e longe o mapa se funde no céu. No fade ela vem de muito longe.
func _ajustar_neblina() -> void:
	var cam := vista.camera
	if cam == null or _env == null:
		return
	var d := cam.distancia
	var longe := 1.0 + (1.0 - _extra) * 12.0
	var chave := d * longe
	if absf(chave - _dist) < 0.01:
		return
	_dist = chave
	_env.fog_depth_begin = (d * 1.6 + 10.0) * longe
	_env.fog_depth_end = (d * 7.0 + 60.0) * longe
	if _poeira:
		var r := clampf(d * 0.9, 6.0, 60.0)
		(_poeira.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(r, r * 0.35, r)
		_poeira.visibility_aabb = AABB(Vector3(-r, -r, -r) * 1.5, Vector3(r, r, r) * 3.0)
		var tam := clampf(d * 0.004, 0.03, 0.25)
		(_poeira.draw_pass_1 as QuadMesh).size = Vector2(tam, tam)


func _passo_fade(dt: float) -> void:
	if _t < 1.0:
		_t = minf(1.0, _t + dt / FADE)
		var k := smoothstep(0.0, 1.0, _t)
		var d := {}
		for chave in _para:
			if _de.has(chave):
				d[chave] = _para[chave] if _t >= 1.0 else lerp(_de[chave], _para[chave], k)
		_por_cores(d)
		if _t >= 1.0 and not ligado:
			_env.tonemap_mode = _base["tone"]
			_env.adjustment_enabled = _base["adj"]
	_extra = move_toward(_extra, _extra_alvo, dt / FADE)
	var e := smoothstep(0.0, 1.0, _extra)
	_env.fog_enabled = _extra > 0.0
	if _vinheta:
		_vinheta.visible = _extra > 0.0
		(_vinheta.material as ShaderMaterial).set_shader_parameter("forca", _vinheta_forca * e)
	if _poeira:
		var c := _poeira_cor
		c.a *= e
		(_poeira.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = c
		if _extra_alvo == 0.0:
			_poeira.emitting = false
		if _extra == 0.0:
			_poeira.visible = false
	_dist = -1.0
	_ajustar_neblina()


func _process(dt: float) -> void:
	if vista == null or _env == null:
		return
	var m := CMModosVista.modo(vista)
	if m != _modo:
		aplicar()
	if _t < 1.0 or _extra != _extra_alvo:
		_passo_fade(dt)
	if _extra > 0.0:
		_ajustar_neblina()
		if _poeira and vista.camera:
			_poeira.global_position = vista.camera.pivo + Vector3(0, 1.5, 0)


func _garantir_vinheta() -> void:
	if _vinheta:
		return
	_camada = CanvasLayer.new()
	_camada.name = "CMVinheta"
	_camada.layer = -1
	add_child(_camada)
	_vinheta = ColorRect.new()
	_vinheta.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vinheta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	var s := Shader.new()
	s.code = SHADER_VINHETA
	m.shader = s
	_vinheta.material = m
	_camada.add_child(_vinheta)


## Poeira/pólen: poucas partículas pequenas, lentas e sem sombra perto do pivô da câmera.
func _garantir_poeira() -> void:
	if _poeira:
		return
	_poeira = GPUParticles3D.new()
	_poeira.name = "CMPoeira"
	_poeira.amount = 70
	_poeira.lifetime = 9.0
	_poeira.preprocess = 9.0
	_poeira.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_poeira.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12, 4, 12)
	pm.direction = Vector3(0.3, 1, 0.1)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3(0.04, 0.02, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_speed_random = 0.3
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0))
	curva.add_point(Vector2(0.2, 1))
	curva.add_point(Vector2(0.8, 1))
	curva.add_point(Vector2(1, 0))
	var ct := CurveTexture.new()
	ct.curve = curva
	pm.scale_curve = ct
	# Cada grão nasce e some devagar (alfa na vida da partícula), sem piscar.
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_poeira.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _textura_ponto()
	mat.disable_fog = false
	mat.vertex_color_use_as_albedo = true
	q.material = mat
	_poeira.draw_pass_1 = q
	add_child(_poeira)


static func _textura_ponto() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t
