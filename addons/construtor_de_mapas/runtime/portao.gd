@tool
class_name CMPortao
extends Node3D
## Portão (ou porta) de um traço: gira as folhas na dobradiça para abrir e fechar.
## O jogador abre com E (área na camada de interação); ligações chegam pelo ouvinte "portao".
## Gerado pelo CMGerador para cada abertura do traço que tem peças com "folha" no kit.

signal mudou(aberto: bool)

## Nós das folhas (os suportes das peças, girados no próprio eixo Y, que é a dobradiça).
@export var folhas: Array[NodePath] = []
## Ângulo de abertura de cada folha, em graus (o sinal diz para que lado ela abre).
@export var angulos: Array[float] = []
@export var aberto: bool = false
@export var duracao: float = 0.6
## Tamanho da área de interação (a abertura toda).
@export var tamanho: Vector3 = Vector3(3, 2.5, 0.6)
@export_flags_3d_physics var camada_interacao: int = 1
var modo_editor: bool = false

var _fechadas: Array = []   # rotação Y de cada folha fechada
var _tween: Tween


func _ready() -> void:
	_fechadas.clear()
	for p in folhas:
		var f := get_node_or_null(p) as Node3D
		_fechadas.append(f.rotation.y if f else 0.0)
	_aplicar(false)
	var area := Area3D.new()
	area.name = "Interacao"
	area.collision_layer = camada_interacao
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tamanho
	cs.shape = bs
	cs.position = Vector3(0, tamanho.y * 0.5, 0)
	area.add_child(cs)
	add_child(area)


## Chamado pelo jogador (E) ou pela simulação do editor.
func interagir(_quem: Node = null) -> void:
	alternar()


## Ações das ligações: abrir, fechar, alternar.
func executar(acao: String) -> void:
	match acao:
		"abrir": abrir()
		"fechar": fechar()
		_: alternar()


func abrir() -> void:
	definir(true)


func fechar() -> void:
	definir(false)


func alternar() -> void:
	definir(not aberto)


func definir(v: bool, animar: bool = true) -> void:
	if v == aberto and _fechadas.size() == folhas.size():
		return
	aberto = v
	_aplicar(animar)
	mudou.emit(aberto)


func _aplicar(animar: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	if animar and is_inside_tree():
		_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for i in folhas.size():
		var f := get_node_or_null(folhas[i]) as Node3D
		if f == null or i >= _fechadas.size():
			continue
		var alvo: float = _fechadas[i] + (deg_to_rad(angulos[i] if i < angulos.size() else 90.0) if aberto else 0.0)
		if _tween and _tween.is_valid():
			_tween.tween_property(f, "rotation:y", alvo, duracao)
		else:
			f.rotation.y = alvo
