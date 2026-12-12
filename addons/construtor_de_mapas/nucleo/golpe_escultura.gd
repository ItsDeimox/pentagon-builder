@tool
class_name CMGolpeEscultura
extends RefCounted
## Um arrasto de escultura. A malha de trabalho fica aqui, fora do mapa: os toques entram numa fila e uma
## tarefa em segundo plano aplica o pincel, refaz o desenho e a malha de raio. A thread principal só
## troca a malha pronta (menos de 1 ms), então o quadro não trava mesmo com dezenas de milhares de
## vértices. O mapa só é tocado ao soltar (comando `escultura_definir`: um passo no Ctrl+Z).

var id := ""
var pos := Vector3.ZERO
var m: Dictionary = {}
var camadas: Array = []
var chapado := false
var _cor_da: Callable   # id da camada → Color
var _fila: Array = []
var _tarefa := -1
var _saida := {}
var _regiao := AABB()
var _regiao_ok := false
var mudou := false
var fechado := false          # o fechamento em segundo plano terminou: `dados_finais` está pronto
var dados_finais := {}
var pronta := {}
var _fechar_pedido := false
var _comp := 0.0
var _planicidade := 0.97
var vertices := 0
var triangulos := 0


func _init(e: Dictionary, cor_da_camada: Callable, cores_chapadas: bool) -> void:
	id = str(e["id"])
	pos = CMMapa.v3(e.get("pos", [0, 0, 0]))
	m = CMEscultura.de_dados(e)
	camadas = (e.get("camadas", []) as Array).duplicate()
	_cor_da = cor_da_camada
	chapado = cores_chapadas
	vertices = m["v"].size()
	triangulos = m["t"].size() / 3


func _cores() -> Array:
	var r: Array = []
	for c in camadas:
		r.append(_cor_da.call(str(c)))
	return r


## Um toque do pincel (em coordenadas do mundo, como o comando `escultura_pincel`).
func enfileirar(p: Dictionary) -> void:
	var q := p.duplicate()
	q["centro"] = CMMapa.v3(p.get("centro", [0, 0, 0])) - pos
	if p.has("normal"):
		q["normal"] = CMMapa.v3(p["normal"])
	if p.has("plano"):
		q["plano"] = {"ponto": CMMapa.v3(p["plano"].get("ponto", p["centro"])) - pos, "normal": CMMapa.v3(p["plano"].get("normal", [0, 1, 0]))}
	if str(p.get("ferramenta", "")) == "pintar":
		var cid := str(p.get("camada", camadas[0] if not camadas.is_empty() else "grama"))
		var i := camadas.find(cid)
		if i < 0:
			camadas.append(cid)
			i = camadas.size() - 1
		q["camada"] = i
	var r: float = float(q.get("raio", 1.0))
	var caixa := AABB(q["centro"] - Vector3.ONE * r, Vector3.ONE * r * 2.0)
	_regiao = caixa if not _regiao_ok else _regiao.merge(caixa)
	_regiao_ok = true
	_fila.append(q)


func ocupado() -> bool:
	return _tarefa >= 0


## Chamar uma vez por quadro: devolve {mesh, tm} quando há um desenho novo pronto (senão {}) e,
## se sobrou fila e a tarefa terminou, já lança a próxima.
func bombear() -> Dictionary:
	var pronto := {}
	if _tarefa >= 0 and WorkerThreadPool.is_task_completed(_tarefa):
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1
		pronto = _saida
		_saida = {}
		if int(pronto.get("mudou", 0)) > 0:
			mudou = true
		vertices = int(pronto.get("vertices", vertices))
		triangulos = int(pronto.get("triangulos", triangulos))
		if pronto.has("dados"):
			dados_finais = pronto["dados"]
			pronta = pronto["pronta"]
			fechado = true
	if _tarefa < 0 and not fechado and (not _fila.is_empty() or _fechar_pedido):
		_lancar()
	return pronto


func _lancar() -> void:
	var toques := _fila
	_fila = []
	_saida = {}
	var cores := _cores()
	var fechar := _fechar_pedido
	_fechar_pedido = false
	_tarefa = WorkerThreadPool.add_task(_trabalho.bind(toques, cores, _saida, fechar))


## Soltou o mouse: o resto da fila, a simplificação e os dados finais saem em segundo plano
## (quem chama continua chamando `bombear` até `fechado`).
func fechar(simplificar_comprimento: float = 0.0, planicidade: float = 0.97) -> void:
	_comp = simplificar_comprimento
	_planicidade = planicidade
	_fechar_pedido = true


func _trabalho(toques: Array, cores: Array, saida: Dictionary, fechar_no_fim: bool = false) -> void:
	var n := 0
	for q in toques:
		var r := CMEscultura.pincel(m, q)
		n += int(r["mudou"]) + int(r["partiu"])
	if fechar_no_fim:
		if _comp > 0.0 and _regiao_ok:
			n += CMEscultura.simplificar(m, _comp, _regiao.get_center(), _regiao.size.length() * 0.5, _planicidade)
		saida["mudou"] = n
		var d := dados()
		saida["dados"] = d
		saida["pronta"] = {"v": d["v"], "cores": str(cores), "chapado": chapado, "mesh": CMEscultura.mesh(m, cores, chapado),
			"tm": CMEscultura.triangulos_rapido(m), "forma": CMEscultura.colisao(m)}
		return
	saida["mudou"] = n
	saida["vertices"] = m["v"].size()
	saida["triangulos"] = m["t"].size() / 3
	saida["mesh"] = CMEscultura.mesh(m, cores, chapado)
	saida["tm"] = CMEscultura.triangulos_rapido(m)


## Espera o fim do que está rodando e passa o que sobrou na fila (ao soltar o mouse).
func terminar(simplificar_comprimento: float = 0.0, planicidade: float = 0.97) -> void:
	if _tarefa >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1
		if int(_saida.get("mudou", 0)) > 0:
			mudou = true
		if _saida.has("dados"):   # era o fechamento: já está tudo pronto
			dados_finais = _saida["dados"]
			pronta = _saida["pronta"]
			fechado = true
			_saida = {}
			return
		_saida = {}
	for q in _fila:
		var r := CMEscultura.pincel(m, q)
		if int(r["mudou"]) + int(r["partiu"]) > 0:
			mudou = true
	_fila = []
	if simplificar_comprimento > 0.0 and _regiao_ok:
		var n := CMEscultura.simplificar(m, simplificar_comprimento, _regiao.get_center(), _regiao.size.length() * 0.5, planicidade)
		if n > 0:
			mudou = true
	vertices = m["v"].size()
	triangulos = m["t"].size() / 3


## Dados prontos para `escultura_definir` (mesmo formato do mapa).
func dados() -> Dictionary:
	var d := {"id": id, "camadas": camadas}
	CMEscultura.para_dados(m, d)
	return d
