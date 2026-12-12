@tool
class_name CMAtivador
extends Node3D
## Ativador (botão, alavanca, área, placa de pressão, temporizador, lógica E/OU ou "no objeto").
## Dispara as ligações para os ouvintes. Temporizador e lógica também recebem ligações
## de outros ativadores (executar e entrada).
##
## "objeto" é um componente de um bloco: o nó fica no centro da base do bloco e `tamanho`
## é o tamanho dele. Gatilhos: interagir (E ou clique no próprio objeto), encostar
## (o jogador encosta no objeto) e área (o jogador chega perto). Pode ter vários.
##
## Modos:
## - instantaneo: dispara na hora;
## - atraso: dispara depois de `atraso` segundos;
## - repeticao: dispara `vezes` vezes a cada `intervalo` (0 = enquanto estiver ativo);
## - continuo: a ação vale enquanto a condição durar e é desfeita quando ela acaba.

signal disparou(evento: String)
signal ligacao_disparada(indice: int)
signal estado_mudou(ativo: bool)

@export_enum("botao", "alavanca", "area", "objeto", "placa", "temporizador", "logica") var preset: String = "botao":
	set(v):
		preset = v
		if is_inside_tree():
			_montar_visual()
@export_enum("instantaneo", "atraso", "repeticao", "continuo") var modo: String = "instantaneo"
@export var atraso: float = 1.0
@export var intervalo: float = 1.0
@export var vezes: int = 3
@export var uma_vez: bool = false
@export var recarga: float = 0.3
@export var tamanho: Vector3 = Vector3(2, 2, 2)
## Só no preset "objeto": "interagir", "encostar", "area".
@export var gatilhos: Array = ["interagir"]
## Só no preset "objeto": onde fica a marca (bolinha) no editor, em relação ao nó.
@export var marca: Vector3 = Vector3(0, 1, 0)
## Quanto a área em volta passa do objeto, de cada lado.
@export var folga_area: float = 1.5
@export_enum("jogador", "qualquer") var filtro: String = "jogador"
@export_flags_3d_physics var camada_interacao: int = 1
## Temporizador: começa sozinho quando o mapa inicia.
@export var inicia_ligado: bool = true
## Lógica: "e" (todas as entradas ligadas) ou "ou" (qualquer uma).
@export_enum("e", "ou") var operacao: String = "e"
## Lógica: quantas entradas diferentes ligam nela (o gerador conta).
@export var n_entradas: int = 0
## Cada item: {"alvo": NodePath do ouvinte, "evento": String, "acao": String, "atraso": float}
@export var ligacoes: Array = []
@export var cm_id: String = ""
## No editor do construtor, o ativador só reage quando a simulação está ligada.
var simulando: bool = false
var modo_editor: bool = false

var ativo: bool = false
var _usado: bool = false
var _pronto_em: float = 0.0
var _geracao: int = 0
var _ocupantes: int = 0
var _visual: Node3D
var _peca_movel: Node3D
var _area: Area3D
var _extras: Array = []
## Lógica: estado de cada entrada (por quem ligou).
var _entradas: Dictionary = {}
var simulando_ligado := false


func _ready() -> void:
	_montar_visual()
	if preset == "temporizador" and inicia_ligado and not Engine.is_editor_hint() and not modo_editor:
		_ligar_temporizador.call_deferred()


## Na simulação do editor o temporizador que começa ligado dispara ao ligar a simulação.
func definir_simulando(v: bool) -> void:
	simulando = v
	if v and preset == "temporizador" and inicia_ligado and not ativo:
		_ligar_temporizador()


func _ligar_temporizador() -> void:
	if not ativo:
		_inicio()


## Ação recebida de outro ativador (temporizador e lógica).
func executar(acao: String, quem: Node = null) -> void:
	if not _pode_reagir():
		return
	if preset == "logica":
		var k := quem.get_instance_id() if quem else 0
		match acao:
			"ligar", "entrada": _entradas[k] = true
			"desligar": _entradas[k] = false
			"alternar": _entradas[k] = not _entradas.get(k, false)
		_avaliar_logica()
		return
	match acao:
		"ligar":
			if not ativo:
				_inicio()
		"desligar":
			_fim()
		"alternar":
			if ativo:
				_fim()
			else:
				_inicio()


## Lógica: quem liga com "entrada" avisa aqui ao ativar e ao desativar.
func entrada(quem: Node, ligada: bool) -> void:
	if not _pode_reagir():
		return
	_entradas[quem.get_instance_id() if quem else 0] = ligada
	_avaliar_logica()


func _avaliar_logica() -> void:
	var ligadas := 0
	for k in _entradas:
		if _entradas[k]:
			ligadas += 1
	var total := maxi(n_entradas, _entradas.size())
	var fecha := (ligadas >= total and total > 0) if operacao == "e" else (ligadas > 0)
	if fecha and not ativo:
		_inicio()
	elif not fecha and ativo:
		_fim()


func _pode_reagir() -> bool:
	return not Engine.is_editor_hint() or simulando


## Chamado pelo jogador (ou pela simulação) ao interagir.
func interagir(_quem: Node = null) -> void:
	if not _pode_reagir():
		return
	var como := preset
	if preset == "objeto":
		como = "botao" if gatilhos.has("interagir") else "area"
	elif preset in ["placa", "temporizador", "logica"]:
		como = "alavanca"   # clicar na simulação liga e desliga
	match como:
		"alavanca":
			if ativo:
				_fim()
			else:
				_inicio()
		"area":
			# Na simulação, clicar na área alterna "alguém dentro".
			if ativo:
				_fim()
			else:
				_inicio()
		_:
			if modo == "continuo" and ativo:
				_fim()
			else:
				_inicio()
				if modo != "continuo" and modo != "repeticao":
					ativo = false


func _inicio() -> void:
	var agora := Time.get_ticks_msec() / 1000.0
	if uma_vez and _usado:
		return
	if agora < _pronto_em:
		return
	_pronto_em = agora + recarga
	_usado = true
	ativo = true
	_geracao += 1
	var g := _geracao
	estado_mudou.emit(true)
	_animar(true)
	match modo:
		"atraso":
			await _esperar(atraso)
			if g == _geracao or preset == "botao":
				_emitir("ao_ativar")
		"repeticao":
			var n := 0
			if preset == "temporizador":
				# O temporizador espera um ciclo antes do primeiro disparo.
				await _esperar(intervalo)
				if g != _geracao or not ativo:
					return
			while true:
				_emitir("ao_ativar")
				n += 1
				if vezes > 0 and n >= vezes:
					break
				await _esperar(intervalo)
				if vezes == 0 and not ativo:
					break
				if g != _geracao and preset != "botao":
					break
			if preset == "botao":
				ativo = false
		_:
			_emitir("ao_ativar")


func _fim() -> void:
	if not ativo:
		return
	ativo = false
	_geracao += 1
	estado_mudou.emit(false)
	_animar(false)
	_emitir("ao_desativar")
	if modo == "continuo":
		for i in ligacoes.size():
			var l: Dictionary = ligacoes[i]
			if l.get("evento", "ao_ativar") == "ao_ativar":
				var inv: String = CMPresets.INVERSA.get(str(l.get("acao", "")), "")
				if inv != "":
					_executar_ligacao(i, inv)


func _emitir(evento: String) -> void:
	disparou.emit(evento)
	for i in ligacoes.size():
		var l: Dictionary = ligacoes[i]
		if str(l.get("acao", "")) == "entrada":
			# Entrada de uma lógica: segue o estado (vale para os dois eventos).
			ligacao_disparada.emit(i)
			var alvo := get_node_or_null(l.get("alvo", NodePath()))
			if alvo and alvo.has_method("entrada"):
				alvo.entrada(self, evento == "ao_ativar")
			continue
		if str(l.get("evento", "ao_ativar")) == evento:
			_executar_ligacao(i, str(l.get("acao", "alternar")))


func _executar_ligacao(i: int, acao: String) -> void:
	var l: Dictionary = ligacoes[i]
	var espera := float(l.get("atraso", 0.0))
	ligacao_disparada.emit(i)
	if espera > 0.0:
		await _esperar(espera)
	var alvo := get_node_or_null(l.get("alvo", NodePath()))
	if alvo is CMAtivador:
		alvo.executar(acao, self)
	elif alvo and alvo.has_method("executar"):
		alvo.executar(acao)


func _esperar(t: float) -> void:
	if t <= 0.0 or not is_inside_tree():
		return
	await get_tree().create_timer(t, true, false, true).timeout


# --- área ------------------------------------------------------------------

func _corpo_entrou(corpo: Node) -> void:
	if not _aceita(corpo):
		return
	_ocupantes += 1
	if _ocupantes == 1 and _pode_reagir():
		_inicio()


func _corpo_saiu(corpo: Node) -> void:
	if not _aceita(corpo):
		return
	_ocupantes = maxi(0, _ocupantes - 1)
	if _ocupantes == 0 and _pode_reagir():
		_fim()


func _aceita(corpo: Node) -> bool:
	if filtro == "qualquer":
		# Só o que se mexe: o chão, as paredes e o corpo da própria placa não contam.
		return corpo is RigidBody3D or corpo is CharacterBody3D
	return corpo.is_in_group("jogador") or corpo.is_in_group("player")


# --- visual ------------------------------------------------------------------

func _montar_visual() -> void:
	if _visual:
		_visual.queue_free()
	if _area:
		_area.queue_free()
	for x in _extras:
		if is_instance_valid(x):
			x.queue_free()
	_extras.clear()
	_peca_movel = null
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_area = Area3D.new()
	_area.name = "Interacao"
	add_child(_area)
	var forma := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	forma.shape = caixa
	_area.add_child(forma)
	var cor_base := Color("3b4048")
	var cor_ativa := Color("5aa9e6")
	match preset:
		"objeto":
			_montar_objeto(_area, caixa, forma, cor_base, cor_ativa)
		"placa":
			# Sensor um pouco mais alto que a placa: pega quem pisa.
			caixa.size = Vector3(tamanho.x * 0.9, 0.5, tamanho.z * 0.9)
			forma.position = Vector3(0, tamanho.y + 0.2, 0)
			_area.collision_layer = 0
			_area.collision_mask = 0xFFFFFFFF
			_area.monitoring = true
			_area.body_entered.connect(_corpo_entrou)
			_area.body_exited.connect(_corpo_saiu)
			_peca(_visual, BoxMesh, Vector3(tamanho.x, 0.04, tamanho.z), Vector3(0, 0.02, 0), cor_base)
			_peca_movel = _peca(_visual, BoxMesh, Vector3(tamanho.x * 0.86, tamanho.y, tamanho.z * 0.86), Vector3(0, tamanho.y * 0.5 + 0.02, 0), Color("8a929c"))
			# Colisão própria para dar para pisar.
			var corpo := StaticBody3D.new()
			corpo.name = "Corpo"
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(tamanho.x * 0.86, tamanho.y, tamanho.z * 0.86)
			cs.shape = bx
			cs.position = Vector3(0, tamanho.y * 0.5 + 0.02, 0)
			corpo.add_child(cs)
			add_child(corpo)
			_extras.append(corpo)
		"temporizador", "logica":
			# Só existem no editor (no jogo são lógica pura, sem nada visível).
			caixa.size = Vector3(0.5, 0.5, 0.5)
			forma.position = Vector3(0, 0.25, 0)
			_area.collision_layer = 0
			_area.collision_mask = 0
			_area.monitoring = false
			if Engine.is_editor_hint() or modo_editor:
				var cor := Color("e0b85a") if preset == "temporizador" else Color("b38ae6")
				_peca(_visual, CylinderMesh if preset == "temporizador" else BoxMesh, Vector3(0.44, 0.1, 0.44), Vector3(0, 0.05, 0), cor_base)
				_peca_movel = _peca(_visual, SphereMesh if preset == "temporizador" else BoxMesh, Vector3(0.26, 0.26, 0.26), Vector3(0, 0.26, 0), cor, 0.5)
				if preset == "logica":
					_peca_movel.rotation = Vector3(0, PI / 4, PI / 4)
		"area":
			caixa.size = tamanho
			forma.position = Vector3(0, tamanho.y * 0.5, 0)
			_area.collision_layer = 0
			_area.collision_mask = 0xFFFFFFFF
			_area.monitoring = true
			_area.body_entered.connect(_corpo_entrou)
			_area.body_exited.connect(_corpo_saiu)
			if Engine.is_editor_hint() or modo_editor:
				var m := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = tamanho
				m.mesh = bm
				m.position = Vector3(0, tamanho.y * 0.5, 0)
				m.material_override = CMMateriais.area()
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_visual.add_child(m)
		"alavanca":
			caixa.size = Vector3(0.5, 0.7, 0.4)
			forma.position = Vector3(0, 0, 0.15)
			_area.collision_layer = camada_interacao
			_area.collision_mask = 0
			_area.monitoring = false
			_peca(_visual, BoxMesh, Vector3(0.36, 0.5, 0.08), Vector3(0, 0, 0.04), cor_base)
			_peca_movel = Node3D.new()
			_peca_movel.position = Vector3(0, 0, 0.08)
			_peca_movel.rotation.x = deg_to_rad(-35)
			_visual.add_child(_peca_movel)
			_peca(_peca_movel, BoxMesh, Vector3(0.05, 0.32, 0.05), Vector3(0, 0.16, 0), Color("9aa1ab"))
			_peca(_peca_movel, SphereMesh, Vector3(0.09, 0.09, 0.09), Vector3(0, 0.33, 0), cor_ativa, 0.6)
		_:
			caixa.size = Vector3(0.45, 0.45, 0.4)
			forma.position = Vector3(0, 0, 0.15)
			_area.collision_layer = camada_interacao
			_area.collision_mask = 0
			_area.monitoring = false
			_peca(_visual, BoxMesh, Vector3(0.34, 0.34, 0.06), Vector3(0, 0, 0.03), cor_base)
			_peca_movel = _peca(_visual, CylinderMesh, Vector3(0.18, 0.08, 0.18), Vector3(0, 0, 0.09), cor_ativa, 0.8)
			_peca_movel.rotation.x = deg_to_rad(90)


func _montar_objeto(area_interagir: Area3D, caixa: BoxShape3D, forma: CollisionShape3D, cor_base: Color, cor_ativa: Color) -> void:
	# Interagir: uma casca um pouco maior que o objeto, na camada de interação (o raio do jogador acerta).
	caixa.size = tamanho + Vector3.ONE * 0.1
	forma.position = Vector3(0, tamanho.y * 0.5, 0)
	area_interagir.collision_layer = camada_interacao if gatilhos.has("interagir") else 0
	area_interagir.collision_mask = 0
	area_interagir.monitoring = false
	for g in gatilhos:
		if g == "interagir":
			continue
		var folga := Vector3(0.3, 0.15, 0.3) if g == "encostar" else Vector3(folga_area * 2, 1.0, folga_area * 2)
		var ar := Area3D.new()
		ar.name = "Encostar" if g == "encostar" else "Perto"
		ar.collision_layer = 0
		ar.collision_mask = 0xFFFFFFFF
		ar.monitoring = true
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = tamanho + folga
		cs.shape = bx
		cs.position = Vector3(0, (tamanho.y + folga.y) * 0.5 - (0.075 if g == "encostar" else 0.0), 0)
		ar.add_child(cs)
		ar.body_entered.connect(_corpo_entrou)
		ar.body_exited.connect(_corpo_saiu)
		add_child(ar)
		_extras.append(ar)
		if (Engine.is_editor_hint() or modo_editor) and g == "area":
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = bx.size
			m.mesh = bm
			m.position = cs.position
			m.material_override = CMMateriais.area()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_visual.add_child(m)
	# A marca só aparece no editor: é por ela que se seleciona e liga o componente.
	if Engine.is_editor_hint() or modo_editor:
		var base := _peca(_visual, CylinderMesh, Vector3(0.3, 0.06, 0.3), marca, cor_base)
		base.name = "Marca"
		_peca_movel = _peca(_visual, SphereMesh, Vector3(0.2, 0.2, 0.2), marca + Vector3(0, 0.1, 0), cor_ativa, 0.8)
		var haste := _peca(_visual, CylinderMesh, Vector3(0.03, marca.y - tamanho.y, 0.03), Vector3(marca.x, (marca.y + tamanho.y) * 0.5, marca.z), cor_base)
		haste.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_peca_movel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _peca(pai: Node3D, tipo, tam: Vector3, pos: Vector3, cor: Color, emissao: float = 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh = tipo.new()
	if mesh is BoxMesh:
		mesh.size = tam
	elif mesh is CylinderMesh:
		mesh.top_radius = tam.x * 0.5
		mesh.bottom_radius = tam.x * 0.5
		mesh.height = tam.y
	elif mesh is SphereMesh:
		mesh.radius = tam.x * 0.5
		mesh.height = tam.x
	m.mesh = mesh
	m.position = pos
	m.material_override = CMMateriais.plano(cor, emissao)
	pai.add_child(m)
	return m


func _animar(ligado: bool) -> void:
	if _peca_movel == null or not is_inside_tree():
		return
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	match preset:
		"alavanca":
			tw.tween_property(_peca_movel, "rotation:x", deg_to_rad(35 if ligado else -35), 0.18)
		"objeto":
			tw.tween_property(_peca_movel, "scale", Vector3.ONE * 1.6, 0.08)
			tw.tween_property(_peca_movel, "scale", Vector3.ONE * (1.25 if ligado and not gatilhos.has("interagir") else 1.0), 0.18)
		"botao":
			tw.tween_property(_peca_movel, "position:z", 0.05, 0.06)
			tw.tween_property(_peca_movel, "position:z", 0.09, 0.14)
		"placa":
			var y := tamanho.y * 0.5 + 0.02
			tw.tween_property(_peca_movel, "position:y", y - tamanho.y * 0.6 if ligado else y, 0.12)
		"temporizador", "logica":
			tw.tween_property(_peca_movel, "scale", Vector3.ONE * (1.4 if ligado else 1.0), 0.15)
