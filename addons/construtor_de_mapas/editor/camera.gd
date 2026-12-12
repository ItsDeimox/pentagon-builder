@tool
class_name CMCamera
extends Camera3D
## Câmera do construtor: orbitar em volta de um pivô, pan, zoom para o cursor, voo, vistas com transição.

var pivo: Vector3 = Vector3.ZERO
var distancia: float = 18.0
var guinada: float = deg_to_rad(-35.0)   # em volta de Y
var arfagem: float = deg_to_rad(-40.0)   # para cima/baixo
var voando: bool = false
var vista: String = "perspectiva"
var _tw: Tween


func _ready() -> void:
	fov = 55.0
	near = 0.05
	far = 2000.0
	aplicar()


func aplicar() -> void:
	arfagem = clampf(arfagem, deg_to_rad(-89.9), deg_to_rad(89.9))
	distancia = clampf(distancia, 0.5, 600.0)
	var b := Basis.from_euler(Vector3(arfagem, guinada, 0))
	transform = Transform3D(b, pivo + b.z * distancia)
	if projection == PROJECTION_ORTHOGONAL:
		size = distancia


func orbitar(delta: Vector2) -> void:
	_parar_tween()
	guinada -= delta.x * 0.006
	arfagem -= delta.y * 0.006
	if vista != "perspectiva":
		_voltar_perspectiva()
	aplicar()


func pan(delta: Vector2, altura_tela: float) -> void:
	_parar_tween()
	var escala := distancia * 2.0 * tan(deg_to_rad(fov) * 0.5) / maxf(altura_tela, 1.0)
	if projection == PROJECTION_ORTHOGONAL:
		escala = size / maxf(altura_tela, 1.0)
	pivo += (-basis.x * delta.x + basis.y * delta.y) * escala
	aplicar()


## Zoom em direção ao ponto sob o cursor (se houver).
func zoom(fator: float, alvo = null) -> void:
	_parar_tween()
	var nova := clampf(distancia * fator, 0.5, 600.0)
	if alvo is Vector3 and projection == PROJECTION_PERSPECTIVE:
		var k := 1.0 - nova / distancia
		pivo = pivo.lerp(alvo, k)
	distancia = nova
	aplicar()


## Voo: olhar com o mouse mantendo a posição da câmera.
func olhar(delta: Vector2) -> void:
	_parar_tween()
	var pos := global_position
	guinada -= delta.x * 0.004
	arfagem -= delta.y * 0.004
	arfagem = clampf(arfagem, deg_to_rad(-89.9), deg_to_rad(89.9))
	var b := Basis.from_euler(Vector3(arfagem, guinada, 0))
	pivo = pos - b.z * distancia
	aplicar()


## Velocidade do voo (botão direito + WASD/QE), em múltiplos da padrão; a roda do mouse multiplica por FATOR_VOO.
const VELOCIDADE_MIN := 0.05
const VELOCIDADE_MAX := 40.0
const FATOR_VOO := 1.25
var velocidade_voo := 1.0


## Um passo da roda no voo: `dir` > 0 acelera, < 0 desacelera (multiplicativo). Devolve a velocidade nova.
func ajustar_velocidade(dir: float) -> float:
	velocidade_voo = clampf(velocidade_voo * (FATOR_VOO if dir > 0.0 else 1.0 / FATOR_VOO), VELOCIDADE_MIN, VELOCIDADE_MAX)
	return velocidade_voo


func mover_voo(dir_local: Vector3, dt: float, rapido: bool) -> void:
	var v := (8.0 if not rapido else 24.0) * maxf(1.0, distancia / 20.0) * velocidade_voo
	var d := basis * dir_local
	pivo += d * v * dt
	aplicar()


## Enquadra uma AABB com transição.
func enquadrar(a: AABB) -> void:
	var raio := maxf(a.size.length() * 0.5, 1.0)
	var dist := raio / sin(deg_to_rad(fov) * 0.5) * 1.1
	_animar(a.get_center(), dist, guinada, arfagem)


func definir_vista(nome: String) -> void:
	match nome:
		"topo":
			_animar(pivo, distancia, 0.0, deg_to_rad(-89.9), true)
		"frente":
			_animar(pivo, distancia, 0.0, 0.0, true)
		"lado":
			_animar(pivo, distancia, deg_to_rad(90.0), 0.0, true)
		_:
			_voltar_perspectiva()
			_animar(pivo, distancia, deg_to_rad(-35.0), deg_to_rad(-40.0))
			nome = "perspectiva"
	vista = nome


func _voltar_perspectiva() -> void:
	vista = "perspectiva"
	projection = PROJECTION_PERSPECTIVE


func _animar(p: Vector3, d: float, g: float, a: float, ortogonal: bool = false) -> void:
	_parar_tween()
	# Menor caminho na guinada.
	while g - guinada > PI:
		g -= TAU
	while guinada - g > PI:
		g += TAU
	_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "pivo", p, 0.28)
	_tw.tween_property(self, "distancia", d, 0.28)
	_tw.tween_property(self, "guinada", g, 0.28)
	_tw.tween_property(self, "arfagem", a, 0.28)
	_tw.tween_method(func(_x): aplicar(), 0.0, 1.0, 0.28)
	if ortogonal:
		_tw.chain().tween_callback(func():
			projection = PROJECTION_ORTHOGONAL
			aplicar())


func _parar_tween() -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
