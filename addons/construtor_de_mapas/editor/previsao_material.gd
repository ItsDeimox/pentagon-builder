@tool
class_name CMPrevisaoMaterial
extends Control
## Visualizador de material igual ao do inspetor da Godot (MaterialEditor): o material numa esfera ou
## num cubo, duas luzes que se ligam e desligam, fundo xadrez para ver transparência e céu procedural
## como ambiente (o que dá o reflexo dos metais). Arrastar com o botão esquerdo gira a forma.

signal mudou_forma(forma: String)

const FORMAS := ["esfera", "cubo"]

var _vp: SubViewport
var _cam: Camera3D
var _luz1: DirectionalLight3D
var _luz2: DirectionalLight3D
var _esfera: MeshInstance3D
var _cubo: MeshInstance3D
var _pivo: Node3D
var _tex: TextureRect
var forma := "esfera"
var xadrez := true
var luz1_ligada := true
var luz2_ligada := true
var _arrastando := false


func _init() -> void:
	custom_minimum_size = CMTema.px(Vector2(132, 132))
	# Cantos redondos de verdade: o próprio controle desenha só a máscara arredondada (clip_children) e
	# os filhos (fundo xadrez, a imagem 3D e o anel da borda) ficam recortados por ela, com borda suave.
	clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	_vp = SubViewport.new()
	_vp.size = Vector2i(256, 256)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	montar_cena(_vp)
	_cam = _vp.get_node("Camera") as Camera3D
	_luz1 = _vp.get_node("Luz1") as DirectionalLight3D
	_luz2 = _vp.get_node("Luz2") as DirectionalLight3D
	_pivo = _vp.get_node("Pivo") as Node3D
	_esfera = _pivo.get_node("Esfera") as MeshInstance3D
	_cubo = _pivo.get_node("Cubo") as MeshInstance3D
	_cubo.visible = false
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fundo = Control.new()
	_fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fundo.draw.connect(_desenhar_fundo)
	add_child(_fundo)
	add_child(_tex)
	var anel := Panel.new()
	anel.set_anchors_preset(Control.PRESET_FULL_RECT)
	anel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anel.add_theme_stylebox_override("panel", CMTema.caixa(Color(0, 0, 0, 0), CMTema.BORDA_FORTE, RAIO, Vector4.ZERO))
	add_child(anel)


## A cena de prévia da Godot (EditorMaterialPreviewPlugin): câmera a 3 m com 20° de campo, uma luz forte de
## cima e da frente, uma luz de enchimento mais fraca de baixo e o céu procedural como ambiente.
## `raiz` recebe Camera, Luz1, Luz2, WorldEnvironment e o Pivo (com a Esfera e o Cubo dentro).
static func montar_cena(raiz: Node) -> void:
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 20.0
	cam.near = 0.1
	cam.far = 10.0
	cam.position = Vector3(0, 0, 3)
	raiz.add_child(cam)
	var l1 := DirectionalLight3D.new()
	l1.name = "Luz1"
	l1.rotation = Basis.looking_at(Vector3(-1, -1, -2), Vector3.UP).get_euler()
	raiz.add_child(l1)
	var l2 := DirectionalLight3D.new()
	l2.name = "Luz2"
	l2.light_color = Color(0.7, 0.7, 0.7)
	l2.rotation = Basis.looking_at(Vector3(0, 1, 0), Vector3(0, 0, 1)).get_euler()
	raiz.add_child(l2)
	var ceu := Sky.new()
	var mat_ceu := ProceduralSkyMaterial.new()
	mat_ceu.sky_top_color = Color(0.38, 0.45, 0.55)
	mat_ceu.sky_horizon_color = Color(0.62, 0.66, 0.71)
	mat_ceu.ground_horizon_color = Color(0.62, 0.66, 0.71)
	mat_ceu.ground_bottom_color = Color(0.25, 0.27, 0.3)
	ceu.sky_material = mat_ceu
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.name = "Ambiente"
	we.environment = env
	raiz.add_child(we)
	var pivo := Node3D.new()
	pivo.name = "Pivo"
	pivo.rotation = Vector3(-0.1 * PI, -0.1 * PI, 0.0)
	raiz.add_child(pivo)
	var esfera := MeshInstance3D.new()
	esfera.name = "Esfera"
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 64
	sm.rings = 32
	esfera.mesh = sm
	pivo.add_child(esfera)
	var cubo := MeshInstance3D.new()
	cubo.name = "Cubo"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.8, 0.8, 0.8)
	cubo.mesh = bm
	pivo.add_child(cubo)


func mostrar(spec: String, kit: CMKit) -> void:
	var m := CMMateriais.resolver(spec, kit)
	_esfera.material_override = m
	_cubo.material_override = m


func definir_forma(f: String) -> void:
	forma = f if f in FORMAS else "esfera"
	_esfera.visible = forma == "esfera"
	_cubo.visible = forma == "cubo"
	mudou_forma.emit(forma)


func definir_luz(n: int, ligada: bool) -> void:
	if n == 1:
		luz1_ligada = ligada
		_luz1.visible = ligada
	else:
		luz2_ligada = ligada
		_luz2.visible = ligada


func definir_xadrez(v: bool) -> void:
	xadrez = v
	_fundo.queue_redraw()


## Rotação atual da forma (graus), para o teste e para quem quiser guardar o ângulo.
func rotacao() -> Vector3:
	return _pivo.rotation_degrees


func girar(delta: Vector2) -> void:
	_pivo.rotate_y(delta.x * 0.012)
	_pivo.rotate_x(delta.y * 0.012)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_arrastando = e.pressed
		accept_event()
	elif e is InputEventMouseMotion and _arrastando:
		girar(e.relative)
		accept_event()


const RAIO := 10
var _fundo: Control


## A máscara dos cantos redondos (não aparece: só recorta os filhos).
func _draw() -> void:
	draw_style_box(CMTema.caixa(Color.WHITE, Color(0, 0, 0, 0), RAIO, Vector4.ZERO), Rect2(Vector2.ZERO, size))


func _desenhar_fundo() -> void:
	if xadrez:
		var casa: float = CMTema.px(8.0)
		var claro := Color(0.34, 0.35, 0.38)
		var escuro := Color(0.24, 0.25, 0.28)
		var y := 0
		while y * casa < size.y:
			var x := 0
			while x * casa < size.x:
				_fundo.draw_rect(Rect2(Vector2(x, y) * casa, Vector2(casa, casa)), claro if (x + y) % 2 == 0 else escuro)
				x += 1
			y += 1
	else:
		_fundo.draw_rect(Rect2(Vector2.ZERO, size), Color(0.19, 0.2, 0.23))
