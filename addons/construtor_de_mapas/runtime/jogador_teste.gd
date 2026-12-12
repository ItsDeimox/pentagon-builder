class_name CMJogadorTeste
extends CharacterBody3D
## Jogador simples em primeira pessoa para testar mapas: WASD, mouse, espaço, E para interagir.

@export var velocidade: float = 5.0
@export var pulo: float = 4.5
@export var sensibilidade: float = 0.003
@export var alcance: float = 2.5

var _camera: Camera3D
var _raio: RayCast3D
var _gravidade: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func _ready() -> void:
	add_to_group("jogador")
	var forma := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.35
	capsula.height = 1.75
	forma.shape = capsula
	forma.position.y = 0.875
	add_child(forma)
	_camera = Camera3D.new()
	_camera.position.y = 1.6
	_camera.fov = 75
	add_child(_camera)
	_raio = RayCast3D.new()
	_raio.target_position = Vector3(0, 0, -alcance)
	_raio.collide_with_areas = true
	_raio.collision_mask = 0xFFFFFFFF
	_raio.add_exception(self)
	_camera.add_child(_raio)
	_camera.make_current()
	if not DisplayServer.get_name() == "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * sensibilidade)
		_camera.rotate_x(-e.relative.y * sensibilidade)
		_camera.rotation.x = clampf(_camera.rotation.x, -1.5, 1.5)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_E:
			interagir()
		elif e.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func interagir() -> bool:
	_raio.force_raycast_update()
	var n = _raio.get_collider()
	while n != null:
		if n.has_method("interagir"):
			n.interagir(self)
			return true
		n = n.get_parent()
	return false


func _physics_process(dt: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravidade * dt
	elif Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = pulo
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir.z -= 1
	if Input.is_physical_key_pressed(KEY_S): dir.z += 1
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1
	dir = (transform.basis * dir).normalized()
	velocity.x = dir.x * velocidade
	velocity.z = dir.z * velocidade
	move_and_slide()
