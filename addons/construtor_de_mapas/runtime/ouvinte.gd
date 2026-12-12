@tool
class_name CMOuvinte
extends Node3D
## Ouvinte: reage às ligações de um ativador (porta, mostrar/esconder, animação, luz, flag).

signal executou(acao: String)
## Flags do jogo definidas pelo ouvinte "flag" (o jogo lê com CMOuvinte.flags.has("nome")).
static var flags: Dictionary = {}

@export_enum("porta_deslizante", "mostrar_esconder", "animacao", "luz", "flag", "portao") var preset: String = "porta_deslizante"
@export var alvo: NodePath
@export var params: Dictionary = {}
@export var cm_id: String = ""
var modo_editor: bool = false

var _estado: bool = false
var _origem: Vector3
var _alvo_no: Node3D
var _luz: OmniLight3D
var _tween: Tween


func _ready() -> void:
	_resolver_alvo()
	match preset:
		"luz":
			_luz = OmniLight3D.new()
			_luz.name = "Luz"
			_luz.light_color = Color(str(params.get("cor", "ffd9a0")))
			_luz.omni_range = float(params.get("raio", 6.0))
			_luz.shadow_enabled = true
			_estado = bool(params.get("ligada_inicio", false))
			_luz.light_energy = _energia() if _estado else 0.0
			add_child(_luz)
		"mostrar_esconder":
			_estado = bool(params.get("visivel_inicio", true))
			if not modo_editor:
				_visivel(_estado)


## Acha o alvo (também depois do _ready, caso a cena ainda estivesse entrando na árvore).
func _resolver_alvo() -> Node3D:
	if _alvo_no == null and is_inside_tree() and not alvo.is_empty():
		_alvo_no = get_node_or_null(alvo) as Node3D
		if _alvo_no:
			_origem = _alvo_no.position
	return _alvo_no


func _energia() -> float:
	return float(params.get("energia", 2.0))


func executar(acao: String) -> void:
	_resolver_alvo()
	executou.emit(acao)
	match preset:
		"portao":
			# O alvo é o nó CMPortao da abertura (abre girando as folhas).
			if _alvo_no and _alvo_no.has_method("executar"):
				_alvo_no.executar(acao)
		"porta_deslizante":
			match acao:
				"abrir": _porta(true)
				"fechar": _porta(false)
				_: _porta(not _estado)
		"mostrar_esconder":
			match acao:
				"mostrar": _estado = true
				"esconder": _estado = false
				_: _estado = not _estado
			_visivel(_estado)
		"animacao":
			var ap := _player()
			if ap == null:
				return
			if acao == "parar":
				ap.stop()
			else:
				var nome := str(params.get("animacao", ""))
				if nome == "" or not ap.has_animation(nome):
					for a in ap.get_animation_list():
						if a != "RESET":
							nome = a
							break
				if nome != "":
					ap.play(nome)
		"flag":
			var nome := str(params.get("flag", ""))
			if nome == "":
				return
			var v: bool = acao == "definir" or (acao == "alternar" and not flags.get(nome, false))
			if v:
				flags[nome] = true
			else:
				flags.erase(nome)
			_estado = v
		"luz":
			match acao:
				"ligar": _luz_para(true)
				"desligar": _luz_para(false)
				"piscar": _piscar()
				_: _luz_para(not _estado)


func _porta(aberta: bool) -> void:
	if _alvo_no == null:
		return
	_estado = aberta
	var d := CMMapa.v3(params.get("deslocamento", [0, 2.5, 0]))
	var destino := _origem + (d if aberta else Vector3.ZERO)
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_alvo_no, "position", destino, float(params.get("duracao", 0.8)))


func _visivel(v: bool) -> void:
	if _alvo_no == null:
		return
	_alvo_no.visible = v
	for c in _colisoes(_alvo_no):
		c.set_deferred("disabled", not v)


func _colisoes(n: Node) -> Array:
	var r: Array = []
	if n is CollisionShape3D:
		r.append(n)
	for c in n.get_children():
		r.append_array(_colisoes(c))
	return r


func _player() -> AnimationPlayer:
	if _alvo_no == null:
		return null
	var l := _alvo_no.find_children("*", "AnimationPlayer", true, false)
	return l[0] if l.size() > 0 else null


func _luz_para(ligada: bool) -> void:
	if _luz == null:
		return
	_estado = ligada
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_luz, "light_energy", _energia() if ligada else 0.0, 0.15)


func _piscar() -> void:
	if _luz == null:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	var final := _energia() if _estado else 0.0
	for i in 3:
		_tween.tween_property(_luz, "light_energy", _energia() * 1.5, 0.06)
		_tween.tween_property(_luz, "light_energy", 0.0, 0.1)
	_tween.tween_property(_luz, "light_energy", final, 0.1)


## Volta ao estado inicial (usado ao sair da simulação no editor).
func reiniciar() -> void:
	if _tween:
		_tween.kill()
	if _alvo_no:
		_alvo_no.position = _origem
	match preset:
		"porta_deslizante":
			_estado = false
		"mostrar_esconder":
			_estado = bool(params.get("visivel_inicio", true))
			if _alvo_no:
				_alvo_no.visible = true
		"luz":
			_estado = bool(params.get("ligada_inicio", false))
			if _luz:
				_luz.light_energy = _energia() if _estado else 0.0
		"animacao":
			var ap := _player()
			if ap:
				ap.stop()
