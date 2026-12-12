@tool
class_name CMPreviaCortes
extends RefCounted
## Prévia dos recortes (Vão, negativos e Encaixe automático) durante o gesto de mover, girar, esticar, copiar ou
## posicionar: monta um mapa "de mentira" com o estado do gesto e refaz SÓ as peças cujo corte muda, escondendo o nó
## de verdade enquanto isso. O mapa não é tocado; ao soltar, o comando grava e a vista é refeita como sempre.

## Gerar leva mais que isto (ms): a prévia passa a seguir o alvo (um corte por casa) e não o caminho suavizado.
const PESADO_MS := 12.0
## Parado este tempo no meio do gesto, o rascunho (parede sem alvenaria) é completado.
const PARADO_MS := 150

var vista
var nos := {}            # id -> {"no": Node3D, "chave": String}
var ultimo_ms := 0.0     # custo do último passo
var _t_passo := 0        # quando foi o último passo que refez malha
var _rascunhos := {}     # id -> Callable que refaz a peça completa
var _real := {}          # contexto de cortes do mapa de verdade (calculado uma vez por gesto)
var _raiz: Node3D


func _init(p_vista) -> void:
	vista = p_vista


func pesado() -> bool:
	return ultimo_ms > PESADO_MS


## Há alguma prévia de corte na tela?
func ativa() -> bool:
	return not nos.is_empty()


## O bloco `b` depois da transformação de mundo `xf` (mover, girar em Y, escalar nos eixos dele). {} quando o
## resultado não é uma caixa em pé (giro fora do Y), que a prévia não refaz.
static func transformado(b: Dictionary, xf: Transform3D) -> Dictionary:
	if xf.is_equal_approx(Transform3D.IDENTITY):
		return b
	var eixos := xf.basis * Basis(Vector3.UP, deg_to_rad(CMFormas.giro_graus(b)))
	if eixos.y.length() < 0.0001 or absf(eixos.y.normalized().y) < 0.999 or eixos.x.length() < 0.0001:
		return {}
	var tam := CMFormas.dims_locais(b) * Vector3(eixos.x.length(), eixos.y.length(), eixos.z.length())
	var r := b.duplicate()
	r["giro"] = CMFormas.giro_guardar(rad_to_deg(atan2(-eixos.x.z, eixos.x.x)))
	var t := Vector3(tam.z, tam.y, tam.x) if CMFormas.quadrante_impar(r) else tam
	var c: Vector3 = xf * CMMapa.aabb_bloco(b).get_center()
	r["min"] = CMMapa.arr((c - t * 0.5).snapped(Vector3.ONE * 0.001))
	r["max"] = CMMapa.arr((c + t * 0.5).snapped(Vector3.ONE * 0.001))
	return r


## O corte só existe com algum negativo ou algum recortador do Encaixe automático.
static func _corta(blocos: Array, encaixe: bool) -> bool:
	for b in blocos:
		if CMFormas.negativo(b) or (encaixe and CMRecorte.recorta(b)):
			return true
	return false


## `mudados`: {id: bloco como ficaria}; `novos`: blocos que o gesto vai criar (cópias, peça sendo posicionada);
## `fora`: ids que o gesto já desenha por conta própria (o bloco sendo esticado vira fantasma).
func atualizar(mudados: Dictionary, novos: Array, fora: Array = []) -> void:
	var mapa: CMMapa = vista.cmd.mapa
	var lista: Array = mapa.lista("blocos").map(func(b): return mudados.get(str(b["id"]), b))
	lista.append_array(novos)
	var encaixe := bool(mapa.dados.get("encaixe", true))
	if vista.cmd.subtrair:   # modo Subtrair: o que o gesto está criando ou movendo já aparece recortando
		var gesto: Array = mudados.keys()
		gesto.append_array(novos.map(func(b): return str(b.get("id", ""))))
		for id in CMFormas.que_entram(lista, gesto):
			for i in lista.size():
				if str(lista[i].get("id", "")) == id:
					var cortando: Dictionary = lista[i].duplicate()
					cortando["negativo"] = true
					cortando["corta_tudo"] = true
					lista[i] = cortando
					if mudados.has(id):
						mudados[id] = cortando
	# Modelo mudando de tamanho: a prévia é a peça refeita na medida nova, como vai ficar.
	var refeitos := {}
	for id in mudados:
		var m: Dictionary = mapa.achar(id)
		var novo: Dictionary = mudados[id]
		if m.has("modelo") and not CMMapa.aabb_bloco(novo).size.is_equal_approx(CMMapa.aabb_bloco(m).size):
			novo = novo.duplicate()
			CMComandos._modelo_estica(novo)
			mudados[id] = novo
			refeitos[id] = true
			lista = lista.map(func(b): return novo if str(b["id"]) == id else b)
	if refeitos.is_empty() and not _corta(lista, encaixe) and not _corta(mapa.lista("blocos"), encaixe):
		fim()
		return
	var antes := Time.get_ticks_usec()
	var virtual := CMMapa.new()
	virtual.dados = mapa.dados.duplicate()
	virtual.dados["blocos"] = lista
	if _real.is_empty():
		_real = CMGerador.contexto_cortes(mapa)
	var ctx := CMGerador.contexto_cortes(virtual)
	var kit := CMKit.carregar(str(mapa.dados.get("kit", "")))
	var moveis := {}
	for o in mapa.lista("ouvintes"):
		if o.get("preset", "") == "porta_deslizante" and o.get("alvo", "") != "":
			moveis[o["alvo"]] = true
	var vivos := {}
	var gerou := false
	for b in mapa.lista("blocos"):
		var id := str(b["id"])
		if fora.has(id) or CMFormas.negativo(b) or not vista.nos.has(id):
			continue
		var bv: Dictionary = mudados.get(id, b)
		var cv: Dictionary = ctx.get(id, {"vaos": [], "enc": {}})
		var cr: Dictionary = _real.get(id, {"vaos": [], "enc": {}})
		var furos_v := CMGerador.furos_no_alcance(bv, cv["vaos"])
		var furos_r := CMGerador.furos_no_alcance(b, cr["vaos"])
		var precisa: bool
		if refeitos.has(id) or CMFormas.negativo(bv) != CMFormas.negativo(b):
			precisa = true
		elif mudados.has(id):
			# O próprio objeto em movimento: só refaz se é cortado (ou era).
			precisa = not (furos_v.is_empty() and furos_r.is_empty() and cv["enc"].is_empty() and cr["enc"].is_empty())
		else:
			precisa = str(furos_v) != str(furos_r) or JSON.stringify(cv["enc"]) != JSON.stringify(cr["enc"])
		if not precisa:
			continue
		vivos[id] = true
		var chave := JSON.stringify(bv) + str(furos_v) + JSON.stringify(cv["enc"])
		if not nos.has(id) or nos[id]["chave"] != chave:
			_tirar(id)
			gerou = true
			var passo := mapa.grade_passo()
			var movel: bool = moveis.has(id)
			var rascunho: bool = CMAlvenaria.modo(bv) != "" and bv.get("modelo", {}).is_empty()
			_por(id, CMGerador.no_bloco(bv, kit, passo, cv["vaos"], movel, true, cv["enc"], true, rascunho), chave)
			if rascunho:
				_rascunhos[id] = func(): _por(id, CMGerador.no_bloco(bv, kit, passo, cv["vaos"], movel, true, cv["enc"], true), chave)
		(vista.nos[id] as Node3D).visible = false
	for id in nos.keys():
		if not vivos.has(id):
			_tirar(id)
			_mostrar(id)
	if gerou:   # só o passo que refez malha mede o custo (senão o limite ficaria indo e voltando)
		ultimo_ms = (Time.get_ticks_usec() - antes) / 1000.0
		_t_passo = Time.get_ticks_msec()
	vista.atualizar_furos(virtual)


func _por(id: String, n: Node3D, chave: String) -> void:
	if _raiz == null or not is_instance_valid(_raiz):
		_raiz = Node3D.new()
		_raiz.name = "PreviaCortes"
		vista.add_child(_raiz)
	n.name = "Corte_" + id
	_raiz.add_child(n)
	nos[id] = {"no": n, "chave": chave}


## Recorte caro (malha editada, escada…) não é refeito em todo quadro: no máximo metade do tempo vai nele.
func pode_agora() -> bool:
	return ultimo_ms <= 2.0 * PESADO_MS or Time.get_ticks_msec() - _t_passo >= int(ultimo_ms)


## O gesto parou um instante: completa o que ficou em rascunho.
func acabar() -> void:
	if _rascunhos.is_empty() or Time.get_ticks_msec() - _t_passo < PARADO_MS:
		return
	for id in _rascunhos.keys():
		var feito: Callable = _rascunhos[id]
		_tirar(id)
		feito.call()


## Peça da Biblioteca sendo arrastada até a vista: os blocos que o comando de colocar criaria, rodando-o numa
## cópia do mapa (o de verdade não muda).
func atualizar_colocacao(caminho: String, base: Vector3) -> void:
	var ensaio := CMComandos.new()
	var d: Dictionary = vista.cmd.mapa.dados.duplicate()
	for k in d:
		if typeof(d[k]) in [TYPE_ARRAY, TYPE_DICTIONARY]:
			d[k] = d[k].duplicate()
	ensaio.mapa = CMMapa.new()
	ensaio.mapa.dados = d
	var antes := {}
	for b in vista.cmd.mapa.lista("blocos"):
		antes[str(b["id"])] = true
	if caminho.begins_with("primitivo:"):
		ensaio.primitivo_colocar({"forma": caminho.trim_prefix("primitivo:"), "pos": CMMapa.arr(base)})
	elif caminho.begins_with("preset:"):
		ensaio.fragmento_inserir({"fragmento": caminho.trim_prefix("preset:"), "pos": CMMapa.arr(base)})
	else:
		ensaio.modelo_colocar({"cena": caminho, "pos": CMMapa.arr(base)})
	var novos: Array = ensaio.mapa.lista("blocos").filter(func(b): return not antes.has(str(b["id"])))
	atualizar({}, novos)


func _tirar(id: String) -> void:
	_rascunhos.erase(id)
	if not nos.has(id):
		return
	var n: Node3D = nos[id]["no"]
	if is_instance_valid(n):
		n.get_parent().remove_child(n)
		n.queue_free()
	nos.erase(id)


func _mostrar(id: String) -> void:
	if vista.nos.has(id) and is_instance_valid(vista.nos[id]):
		(vista.nos[id] as Node3D).visible = not vista.escondidos.has(id)


## Fim do gesto: tira as prévias e mostra os nós de verdade.
func fim() -> void:
	_real = {}
	ultimo_ms = 0.0
	if nos.is_empty():
		return
	for id in nos.keys():
		_tirar(id)
		_mostrar(id)
	vista.atualizar_furos()
