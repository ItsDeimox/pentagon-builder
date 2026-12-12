@tool
class_name CMComandos
extends RefCounted
## Todas as operações sobre um mapa, com desfazer. A interface, o MCP e a linha de comando usam esta API.
## Cada operação devolve um Dictionary com "ok": true/false e, se falhar, "erro".

## {tipo: "criado" | "removido" | "alterado" | "recarregado", ids: Array}
signal mudou(evento: Dictionary)

const LIMITE_HISTORICO := 200

var mapa: CMMapa
var _desfazer: Array = []
var _refazer: Array = []
var _ultimo_comando: Dictionary = {}
var _ultima_juncao: String = ""
var _ultima_juncao_t: int = 0


func _init(p_mapa: CMMapa = null) -> void:
	mapa = p_mapa if p_mapa else CMMapa.novo()


## Despacha pelo nome (usado pelo MCP e pela linha de comando).
## Modo Subtrair (do editor, não vai para o arquivo): o bloco criado, colocado ou movido que entrar em outro vira
## recorte dele, venha antes ou depois na lista.
var subtrair := false
const CRIAM := ["bloco_criar", "primitivo_colocar", "fragmento_inserir", "objeto_duplicar", "repetir"]
const MOVEM := ["objeto_mover", "objeto_transformar", "objeto_girar"]


func modo_subtrair(p: Dictionary = {}) -> Dictionary:
	subtrair = bool(p["ligado"]) if p.has("ligado") else not subtrair
	return {"ok": true, "ligado": subtrair}


## Marca como recorte os blocos que o comando criou ou moveu e que entraram em outro (no mesmo passo de desfazer).
func _subtrair_depois(metodo: String, p: Dictionary, r: Dictionary) -> void:
	var ids: Array = r.get("ids", [r.get("id", "")]) if metodo in CRIAM else []
	if metodo in MOVEM:
		ids = p.get("ids", [p.get("id", "")])
	if ids.is_empty():
		return
	var marcados := CMFormas.que_entram(mapa.lista("blocos"), com_filhos(ids))
	for id in marcados:
		var b := mapa.achar(id)
		b["negativo"] = true
		b["corta_tudo"] = true
	if not marcados.is_empty():
		_avisar("alterado", marcados)
		r["subtraindo"] = marcados


func executar(metodo: String, p: Dictionary = {}) -> Dictionary:
	if not has_method(metodo) or metodo.begins_with("_") or metodo in ["executar", "pode_desfazer", "pode_refazer", "caixa_de", "sincronizar_componentes", "caixa_com_partes", "canto", "abertura_sobrepoe", "_partes_remapear", "filhos_de", "com_filhos"]:
		return _erro("Comando desconhecido: %s" % metodo)
	_espelho_abrir(metodo, p)
	var passos := _desfazer.size()
	var r = call(metodo, p)
	if not _espelho_fechar(typeof(r) == TYPE_DICTIONARY and bool(r.get("ok", false))):
		if _desfazer.size() > passos:
			_desfazer.pop_back()   # nada mudou: o passo não fica no histórico
		return _erro("O espelho não deixa a peça sumir no plano")
	if typeof(r) != TYPE_DICTIONARY:
		return {"ok": true}
	if r.get("ok", false) and metodo not in ["desfazer", "refazer"]:
		_espelhos_no_mundo()
	if subtrair and r.get("ok", false) and (metodo in CRIAM or metodo in MOVEM):
		_subtrair_depois(metodo, p, r)
	if r.get("ok", false) and metodo not in ["mapa_resumo", "kit_listar", "traco_estilos", "fragmento_de", "biblioteca_listar", "componentes_de", "verificar", "simular", "exportar", "mapa_salvar"]:
		var mudados := sincronizar_componentes()
		if not mudados.is_empty():
			_avisar("alterado", mudados)
	if r.get("ok", false) and metodo not in ["modo_subtrair", "desfazer", "refazer", "repetir", "mapa_resumo", "kit_listar", "traco_estilos", "fragmento_de", "biblioteca_listar", "componentes_de", "verificar", "simular", "exportar", "mapa_salvar"]:
		_ultimo_comando = {"metodo": metodo, "p": p.duplicate(true)}
	return r


## Ativadores que são componentes de um objeto ("dono") acompanham a caixa dele:
## o nó fica no centro da base e `tamanho` é o tamanho do dono. Sem dono, somem.
## Devolve os ids que mudaram. Chamado depois de todo comando que muda o mapa.
func sincronizar_componentes() -> Array:
	var mudados: Array = []
	var contagem := {}
	for o in mapa.lista("ouvintes"):
		if o.get("alvo", "") != "":
			contagem[o["alvo"]] = contagem.get(o["alvo"], 0) + 1
	for a in mapa.lista("ativadores").duplicate():
		var dono := str(a.get("dono", ""))
		if dono == "":
			continue
		var d := mapa.achar(dono)
		if d.is_empty():
			mapa.remover(a["id"])
			for l in mapa.lista("ligacoes").duplicate():
				if l.get("de", "") == a["id"]:
					mapa.remover(l["id"])
			mudados.append(a["id"])
			continue
		var c := caixa_de([dono])
		var pos := CMMapa.arr(Vector3(c.get_center().x, c.position.y, c.get_center().z))
		# A marca (bolinha) fica em cima do objeto, à esquerda dos ouvintes; uma por componente.
		var i: int = contagem.get(dono, 0)
		contagem[dono] = i + 1
		var marca := CMMapa.arr(Vector3(-0.45 * i, c.size.y + 0.35, 0) if i > 0 else Vector3(0, c.size.y + 0.35, 0))
		if i == 0 and _tem_ouvinte(dono):
			marca = CMMapa.arr(Vector3(-0.45, c.size.y + 0.35, 0))
		var tam := CMMapa.arr(c.size)
		if a.get("pos") != pos or a.get("tamanho") != tam or a.get("marca") != marca:
			a["pos"] = pos
			a["tamanho"] = tam
			a["marca"] = marca
			mudados.append(a["id"])
	return mudados


func _tem_ouvinte(id: String) -> bool:
	for o in mapa.lista("ouvintes"):
		if o.get("alvo", "") == id:
			return true
	return false


## Componentes (ativadores com dono e ouvintes com alvo) de um objeto; aceita {"id": ...} pelo MCP.
func componentes_de(id) -> Variant:
	if typeof(id) == TYPE_DICTIONARY:
		return {"ok": true, "ids": componentes_de(str(id.get("id", "")))}
	return _componentes_de(str(id))


func _componentes_de(id: String) -> Array:
	var r: Array = []
	for a in mapa.lista("ativadores"):
		if a.get("dono", "") == id:
			r.append(a["id"])
	for o in mapa.lista("ouvintes"):
		if o.get("alvo", "") == id:
			r.append(o["id"])
	return r


## Põe um componente num objeto: tipo "ativador" (gatilhos: interagir, encostar, area, ou vários)
## ou "ouvinte" (preset: porta_deslizante, mostrar_esconder, animacao…).
func componente_adicionar(p: Dictionary) -> Dictionary:
	var dono := str(p.get("id", ""))
	if mapa.tipo_de(dono) not in ["blocos", "tracos"]:
		return _erro("Objeto não encontrado: %s" % dono)
	if str(p.get("tipo", "ativador")) == "ouvinte":
		if mapa.tipo_de(dono) != "blocos":
			return _erro("Ouvintes vão em blocos")
		return ouvinte_criar({"preset": str(p.get("preset", "porta_deslizante")), "alvo": dono, "params": p.get("params", {})})
	var g: Array = Array(p.get("gatilhos", ["interagir"])).map(func(x): return str(x))
	for x in g:
		if not CMPresets.GATILHOS.has(x):
			return _erro("Gatilho desconhecido: %s (use %s)" % [x, ", ".join(CMPresets.GATILHOS.keys())])
	if g.is_empty():
		return _erro("Informe ao menos um gatilho")
	var q := {"preset": "objeto", "dono": dono, "gatilhos": g}
	for k in ["modo", "uma_vez", "recarga", "filtro"]:
		if p.has(k):
			q[k] = p[k]
	return ativador_criar(q)


static func _erro(msg: String) -> Dictionary:
	return {"ok": false, "erro": msg}


## Enquanto o grupo está ligado, vários comandos seguidos viram UM passo no Ctrl+Z (vale o primeiro `_antes`).
var _grupo_ativo := false
var _grupo_feito := false


func grupo_desfazer(ligado: bool) -> void:
	_grupo_ativo = ligado
	_grupo_feito = false


func _antes(nome: String) -> void:
	if _grupo_ativo:
		if _grupo_feito:
			_refazer.clear()
			return
		_grupo_feito = true
	# Com a base de um espelho no lugar da malha, o histórico guarda o mapa como ele estava.
	for id in _espelhados:
		CMEspelho.repor(mapa.achar(id), _espelhados[id])
	_desfazer.append({"nome": nome, "dados": mapa.copia()})
	for id in _espelhados:
		CMEspelho.reabrir(mapa.achar(id), _espelhados[id])
	if _desfazer.size() > LIMITE_HISTORICO:
		_desfazer.pop_front()
	_refazer.clear()


## Como _antes, mas edições seguidas com a mesma chave (arrastar um número) viram um passo só.
func _antes_juntando(nome: String, p: Dictionary) -> void:
	var chave := str(p.get("juntar", ""))
	var agora := Time.get_ticks_msec()
	if chave != "" and chave == _ultima_juncao and agora - _ultima_juncao_t < int(p.get("janela_ms", 1500)) and not _desfazer.is_empty():
		_ultima_juncao_t = agora
		_refazer.clear()
		return
	_ultima_juncao = chave
	_ultima_juncao_t = agora
	_antes(nome)


func _avisar(tipo: String, ids: Array) -> void:
	if not _espelhados.is_empty():
		_avisos.append([tipo, ids])   # só depois de o espelho refazer o resultado
		return
	mudou.emit({"tipo": tipo, "ids": ids})


# --- espelho (modificador) -------------------------------------------------------

var _espelhados := {}   # id → o que `CMEspelho.abrir` guardou, enquanto um comando edita a base
var _avisos: Array = []


## Os comandos de malha editam a base do espelho: aqui ela entra no lugar da malha e sai depois.
func _espelho_abrir(metodo: String, p: Dictionary) -> void:
	var de_malha := metodo.begins_with("malha_") and metodo not in ["malha_converter", "malha_descartar", "malha_juntar_objetos"]
	if not de_malha and not (metodo in ["material_aplicar", "bloco_sombra"] and p.has("faces") and str(p.get("faces")) != "limpar"):
		return
	for id in _ids(p):
		var b := mapa.achar(str(id))
		if not b.is_empty() and CMEspelho.tem(b) and b.has("malha"):
			_espelhados[str(id)] = CMEspelho.abrir(b)


func _espelho_fechar(deu: bool) -> bool:
	var certo := true
	if _espelhados.is_empty():
		return certo
	var abertos := _espelhados
	_espelhados = {}
	for id in abertos:
		var b := mapa.achar(id)
		if b.is_empty():
			continue
		if deu:
			certo = CMEspelho.fechar(b, abertos[id]) and certo
		else:
			CMEspelho.repor(b, abertos[id])
	var avisos := _avisos
	_avisos = []
	for a in avisos:
		_avisar(a[0], a[1])
	return certo


## Espelho na origem do mundo: o bloco andou, o reflexo é recalculado.
func _espelhos_no_mundo() -> void:
	var mudados: Array = []
	for b in mapa.dados.get("blocos", []):
		if CMEspelho.tem(b) and CMEspelho.referencia(b) == "mundo" and str(b["espelho"].get("caixa", "")) != CMEspelho.assinatura(b):
			CMEspelho.recalcular(b)
			mudados.append(str(b["id"]))
	if not mudados.is_empty():
		_avisar("alterado", mudados)


## Liga, muda, aplica ou tira o espelho (modificador Mirror) de blocos. `eixos`: "x", "xz" ou lista (vazia tira);
## `alternar`: um eixo que liga se desligado e vice-versa; `ref`: "pivo" (padrão) ou "mundo"; `aplicar`: o
## resultado vira a malha de verdade; `remover`: tira o modificador (fica a base).
func bloco_espelho(p: Dictionary) -> Dictionary:
	var ids: Array = _ids(p).filter(func(id): return mapa.tipo_de(id) == "blocos")
	if ids.is_empty():
		return _erro("Escolha um bloco para espelhar")
	var aplicar := bool(p.get("aplicar", false))
	if aplicar or bool(p.get("remover", false)):
		var com: Array = ids.filter(func(id): return CMEspelho.tem(mapa.achar(id)))
		if com.is_empty():
			return _erro("Esse bloco não tem espelho")
		_antes("Aplicar espelho" if aplicar else "Tirar espelho")
		for id in com:
			if aplicar:
				CMEspelho.aplicar(mapa.achar(id))
			else:
				CMEspelho.remover(mapa.achar(id))
		_avisar("alterado", com)
		return {"ok": true, "ids": com, "eixos": []}
	var novos := {}
	var eixos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.has("modelo"):
			return _erro("Modelos prontos não têm malha para espelhar")
		if not b.has("malha") and str(b.get("forma", "caixa")) not in ["caixa", "cunha", "escada", "cilindro", "esfera", "plano"]:
			return _erro("Essa forma não tem malha para espelhar")
		eixos = CMEspelho.eixos(b).duplicate()
		if p.has("alternar"):
			var e := str(p["alternar"]).to_lower()
			if e not in CMEspelho.EIXOS:
				return _erro("Eixo do espelho: x, y ou z")
			if eixos.has(e):
				eixos.erase(e)
			else:
				eixos.append(e)
		elif p.has("eixos"):
			var pedido = p["eixos"]
			var lista: Array = Array(pedido) if typeof(pedido) == TYPE_ARRAY else Array(str(pedido).to_lower().split(""))
			eixos = CMEspelho.EIXOS.filter(func(e): return lista.has(e))
		elif eixos.is_empty():
			eixos = ["x"]
		var ref := str(p.get("ref", CMEspelho.referencia(b)))
		if ref not in CMEspelho.REFS:
			return _erro("Referência do espelho: pivo ou mundo")
		var copia: Dictionary = b.duplicate(true)
		var erro := CMEspelho.definir(copia, eixos, ref)
		if erro != "":
			return _erro(erro)
		novos[id] = copia
		eixos = CMEspelho.eixos(copia).duplicate()
	_antes("Espelho")
	for id in novos:
		var b := mapa.achar(id)
		b.clear()
		b.merge(novos[id])
	_avisar("alterado", ids)
	return {"ok": true, "ids": ids, "eixos": eixos}


## Quantos passos há no histórico do Ctrl+Z (o painel "Ajustar última operação" confere que nada mais foi feito).
func tamanho_historico() -> int:
	return _desfazer.size()


func pode_desfazer() -> bool:
	return not _desfazer.is_empty()


func pode_refazer() -> bool:
	return not _refazer.is_empty()


func desfazer(_p: Dictionary = {}) -> Dictionary:
	if _desfazer.is_empty():
		return _erro("Nada para desfazer")
	var e: Dictionary = _desfazer.pop_back()
	_refazer.append({"nome": e["nome"], "dados": mapa.copia()})
	mapa.dados = e["dados"]
	_avisar("recarregado", [])
	return {"ok": true, "desfeito": e["nome"]}


func refazer(_p: Dictionary = {}) -> Dictionary:
	if _refazer.is_empty():
		return _erro("Nada para refazer")
	var e: Dictionary = _refazer.pop_back()
	_desfazer.append({"nome": e["nome"], "dados": mapa.copia()})
	mapa.dados = e["dados"]
	_avisar("recarregado", [])
	return {"ok": true, "refeito": e["nome"]}


## Repete o último comando que alterou o mapa (Shift+G).
func repetir(_p: Dictionary = {}) -> Dictionary:
	if _ultimo_comando.is_empty():
		return _erro("Nenhum comando para repetir")
	return executar(_ultimo_comando["metodo"], _ultimo_comando["p"])


# --- arquivo ---------------------------------------------------------------------

func mapa_novo(p: Dictionary = {}) -> Dictionary:
	var kit := str(p.get("kit", "res://kits/generico/kit.json"))
	mapa = CMMapa.novo(kit)
	if p.has("caminho"):
		mapa.caminho = str(p["caminho"])
	_desfazer.clear()
	_refazer.clear()
	CMGerador.limpar_cache_cenas()
	_avisar("recarregado", [])
	return {"ok": true, "caminho": mapa.caminho}


func mapa_abrir(p: Dictionary) -> Dictionary:
	var m := CMMapa.carregar(str(p.get("caminho", "")))
	if m == null:
		return _erro("Não foi possível abrir %s" % p.get("caminho", ""))
	mapa = m
	_desfazer.clear()
	_refazer.clear()
	CMGerador.limpar_cache_cenas()
	_avisar("recarregado", [])
	return {"ok": true, "caminho": mapa.caminho, "resumo": mapa_resumo()["texto"]}


func mapa_salvar(p: Dictionary = {}) -> Dictionary:
	var c := str(p.get("caminho", mapa.caminho))
	if c == "":
		return _erro("Sem caminho para salvar")
	var e := mapa.salvar(c)
	if e != OK:
		return _erro("Erro %d ao salvar %s" % [e, c])
	var r := {"ok": true, "caminho": mapa.caminho}
	if p.get("gerar_cena", true):
		var ex := CMExportar.tscn(mapa, CMExportar.caminho_cena(mapa.caminho))
		r["cena"] = ex.get("caminho", "")
		if not ex.get("ok", false):
			r["aviso"] = ex.get("erro", "")
	return r


func mapa_resumo(_p: Dictionary = {}) -> Dictionary:
	var linhas: Array = []
	var total := AABB()
	var primeiro := true
	for b in mapa.lista("blocos"):
		var a := CMMapa.aabb_bloco(b)
		total = a if primeiro else total.merge(a)
		primeiro = false
		var m := ""
		if typeof(b.get("modelo")) == TYPE_DICTIONARY and not b["modelo"].is_empty():
			m = " modelo=%s" % str(b["modelo"].get("cena", "")).get_file()
		linhas.append("%s %s min=%s max=%s giro=%s%s" % [b["id"], b.get("forma", "caixa"), b.get("min"), b.get("max"), b.get("giro", 0), m])
	for t in mapa.lista("tracos"):
		var ab: Array = t.get("aberturas", []).map(func(x): return "%s@%s:%s" % [x.get("tipo"), x.get("segmento"), x.get("t")])
		linhas.append("%s traço:%s pontos=%s%s y=%s aberturas=%s" % [t["id"], t.get("estilo"), t.get("pontos"), " fechado" if t.get("fechado", false) else "", t.get("y", 0), ab])
		for q in t["pontos"]:
			var v := Vector3(float(q[0]), float(t.get("y", 0.0)), float(q[1]))
			total = AABB(v, Vector3.ZERO) if primeiro else total.expand(v)
			primeiro = false
	for a in mapa.lista("ativadores"):
		linhas.append("%s ativador:%s pos=%s modo=%s" % [a["id"], a.get("preset"), a.get("pos"), a.get("modo", {}).get("tipo", "instantaneo")])
	for o in mapa.lista("ouvintes"):
		linhas.append("%s ouvinte:%s alvo=%s" % [o["id"], o.get("preset"), o.get("alvo", "-")])
	for l in mapa.lista("ligacoes"):
		linhas.append("%s ligação %s -%s-> %s.%s atraso=%s" % [l["id"], l.get("de"), l.get("evento"), l.get("para"), l.get("acao"), l.get("atraso", 0)])
	return {
		"ok": true,
		"caminho": mapa.caminho,
		"kit": mapa.dados.get("kit", ""),
		"grade": mapa.dados.get("grade", {}),
		"contagem": {"blocos": mapa.lista("blocos").size(), "tracos": mapa.lista("tracos").size(), "ativadores": mapa.lista("ativadores").size(),
			"ouvintes": mapa.lista("ouvintes").size(), "ligacoes": mapa.lista("ligacoes").size()},
		"limites": {"min": CMMapa.arr(total.position), "max": CMMapa.arr(total.end)} if not primeiro else {},
		"texto": "\n".join(linhas),
	}


func biblioteca_listar(_p: Dictionary = {}) -> Dictionary:
	return {"ok": true, "itens": _kit().biblioteca()}


func kit_listar(_p: Dictionary = {}) -> Dictionary:
	var kit := CMKit.carregar(str(mapa.dados.get("kit", "")))
	var ativ := {}
	for k in CMPresets.ATIVADORES:
		ativ[k] = {"nome": CMPresets.ATIVADORES[k]["nome"], "eventos": CMPresets.ATIVADORES[k]["eventos"]}
	var ouv := {}
	for k in CMPresets.OUVINTES:
		ouv[k] = {"nome": CMPresets.OUVINTES[k]["nome"], "acoes": CMPresets.OUVINTES[k]["acoes"],
			"precisa_alvo": CMPresets.OUVINTES[k]["precisa_alvo"], "params": CMPresets.OUVINTES[k]["padrao"]}
	return {
		"ok": true,
		"kit": kit.id if kit else "",
		"grade": kit.grade if kit else {},
		"formas": CMFormas.FORMAS,
		"materiais": kit.materiais.keys() if kit else [],
		"modelos": kit.modelos() if kit else [],
		"tracos": traco_estilos()["estilos"],
		"ativadores": ativ,
		"modos": CMPresets.MODOS.keys(),
		"eventos": CMPresets.EVENTOS.keys(),
		"ouvintes": ouv,
	}


# --- blocos ---------------------------------------------------------------------

func bloco_criar(p: Dictionary) -> Dictionary:
	var forma := str(p.get("forma", "caixa"))
	if forma not in CMFormas.FORMAS:
		return _erro("Forma desconhecida: %s (use %s)" % [forma, ", ".join(CMFormas.FORMAS)])
	var mn: Vector3
	var mx: Vector3
	if p.has("min") and p.has("max"):
		mn = CMMapa.v3(p["min"])
		mx = CMMapa.v3(p["max"])
	elif p.has("pos") and p.has("tamanho"):
		var base := CMMapa.v3(p["pos"])
		var t := CMMapa.v3(p["tamanho"])
		mn = base - Vector3(t.x * 0.5, 0, t.z * 0.5)
		mx = mn + t
	else:
		return _erro("Informe min e max, ou pos (centro da base) e tamanho")
	var a := AABB(mn, mx - mn).abs()
	if a.size.x < 0.01 or a.size.y < 0.01 or a.size.z < 0.01:
		return _erro("Bloco sem volume")
	_antes("Criar bloco")
	var b := {
		"id": mapa.novo_id("b"),
		"forma": forma,
		"min": CMMapa.arr(a.position),
		"max": CMMapa.arr(a.end),
		"giro": CMFormas.giro_guardar(float(p.get("giro", 0))),
		"material": str(p.get("material", "cinza")),
	}
	if p.has("etiqueta"):
		b["etiqueta"] = str(p["etiqueta"])
	if bool(p.get("negativo", false)):
		b["negativo"] = true
	if int(p.get("degraus", 0)) > 0:
		b["degraus"] = clampi(int(p["degraus"]), 1, 64)
	if forma == "esfera":
		_esfera_dar_malha(b, p)
	if p.has("suave"):
		var su = p["suave"]
		if typeof(su) == TYPE_DICTIONARY:
			b["suave"] = su.duplicate(true)
		elif bool(su):
			b["suave"] = {"angulo": float(p.get("angulo", CMMalha.ANGULO_SUAVE))}
	mapa.lista("blocos").append(b)
	_avisar("criado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## A esfera é um bloco de malha desde o começo (editável, com Vão, ponte…): `segmentos` (12), `aneis` (8) e `meia`
## (domo). Nasce com sombreado suave.
func _esfera_dar_malha(b: Dictionary, p: Dictionary) -> void:
	b["malha"] = CMMalha.esfera(int(p.get("segmentos", 12)), int(p.get("aneis", 8)), bool(p.get("meia", false)))
	if not b.has("suave"):
		b["suave"] = {"angulo": CMMalha.ANGULO_SUAVE_ESFERA}


## Modelo que ganha outra medida passa a se refazer nela (o "original" mantém o tamanho do arquivo, e as alças
## pareciam não esticar nada).
static func _modelo_estica(b: Dictionary) -> void:
	var m = b.get("modelo")
	if typeof(m) == TYPE_DICTIONARY and str(m.get("encaixe", "")) == "original":
		m = (m as Dictionary).duplicate()
		m["encaixe"] = "esticar"
		b["modelo"] = m


## Sombreado suave (Shade Smooth / Shade Flat / Auto Smooth) dos blocos: `modo` "suave" ou "plano"; `angulo` em graus
## (30); `faces` (índices) limita a parte das faces da malha de UM bloco (o resto segue como estava); sem `faces`
## vale para o bloco inteiro. Guardado no mapa, exportado e visto no editor. Um passo só no desfazer.
func bloco_sombra(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	var modo := str(p.get("modo", "suave"))
	if modo not in ["suave", "plano"]:
		return _erro("modo: suave ou plano")
	var faces: Array = Array(p.get("faces", []))
	if not faces.is_empty() and ids.size() != 1:
		return _erro("faces vale para um bloco só")
	_antes("Sombreado")
	var feitos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.is_empty() or mapa.tipo_de(id) != "blocos":
			continue
		var su: Dictionary = b["suave"] if typeof(b.get("suave")) == TYPE_DICTIONARY else {}
		if p.has("angulo"):
			su["angulo"] = clampf(float(p["angulo"]), 0.0, 180.0)
		if faces.is_empty():
			if modo == "plano":
				b.erase("suave")
				feitos.append(id)
				continue
			su.erase("faces")
		else:
			if not b.has("malha"):
				b["malha"] = CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), CMFormas.dims_locais(b))
				b.erase("modelo")
			var total: int = b["malha"]["f"].size()
			var atuais = su.get("faces")
			if modo == "suave":
				if su.is_empty():
					su = {"angulo": CMMalha.ANGULO_SUAVE}
				if typeof(atuais) == TYPE_DICTIONARY:
					for fi in faces:
						atuais[str(int(fi))] = true
					if atuais.size() >= total:
						su.erase("faces")
				elif su.has("faces") == false and b.has("suave"):
					pass   # já era tudo suave
				else:
					var novo := {}
					for fi in faces:
						novo[str(int(fi))] = true
					su["faces"] = novo
			else:
				if su.is_empty():
					feitos.append(id)
					continue
				var resto := {}
				if typeof(atuais) == TYPE_DICTIONARY:
					resto = atuais
				else:
					for fi in total:
						resto[str(fi)] = true
				for fi in faces:
					resto.erase(str(int(fi)))
				if resto.is_empty():
					b.erase("suave")
					feitos.append(id)
					continue
				su["faces"] = resto
		if not su.has("angulo"):
			su["angulo"] = CMMalha.ANGULO_SUAVE
		b["suave"] = su
		feitos.append(id)
	_avisar("alterado", feitos)
	return {"ok": true, "ids": feitos}


func bloco_editar(p: Dictionary) -> Dictionary:
	var b := mapa.achar(str(p.get("id", "")))
	if b.is_empty() or mapa.tipo_de(b["id"]) != "blocos":
		return _erro("Bloco não encontrado: %s" % p.get("id", ""))
	_antes_juntando("Editar bloco", p)
	for k in ["forma", "giro", "material", "etiqueta", "fundir"]:
		if p.has(k):
			b[k] = p[k]
	if str(b.get("forma", "")) == "esfera" and p.has("forma") and not b.has("malha"):
		_esfera_dar_malha(b, p)
	if str(b.get("forma", "")) == "plano" and p.has("forma") and not (p.has("min") or p.has("max")):
		# Virar Plano achata: fica a base do bloco, sem a malha de antes.
		for k in ["malha", "mat_faces", "suave", "degraus", "espelho"]:
			b.erase(k)
		b["max"] = [b["max"][0], float(b["min"][1]) + CMFormas.ESPESSURA_PLANO, b["max"][2]]
	if p.has("negativo"):
		if bool(p["negativo"]):
			b["negativo"] = true
		else:
			b.erase("negativo")
			b.erase("corta_tudo")
	if p.has("corta_tudo"):
		if bool(p["corta_tudo"]):
			b["corta_tudo"] = true
		else:
			b.erase("corta_tudo")
	if p.has("degraus"):
		if int(p["degraus"]) > 0:
			b["degraus"] = clampi(int(p["degraus"]), 1, 64)
		else:
			b.erase("degraus")
	if p.has("min") or p.has("max"):
		var mn := CMMapa.v3(p.get("min", b["min"]))
		var mx := CMMapa.v3(p.get("max", b["max"]))
		var a := AABB(mn, mx - mn).abs()
		if not a.size.is_equal_approx(CMMapa.aabb_bloco(b).size):
			_modelo_estica(b)
		b["min"] = CMMapa.arr(a.position)
		b["max"] = CMMapa.arr(a.end)
	# Encaixe automático: `recortes` escolhe à mão quem fura esta peça ([] volta ao automático); `recorta` liga e desliga
	# o furo de um modelo (porta, janela) sem tirar o modelo.
	if p.has("recortes"):
		if typeof(p["recortes"]) == TYPE_ARRAY and not (p["recortes"] as Array).is_empty():
			b["recortes"] = (p["recortes"] as Array).duplicate(true)
		else:
			b.erase("recortes")
	if p.has("desgaste"):
		if bool(p["desgaste"]):
			b["desgaste"] = true
		else:
			b.erase("desgaste")
	if p.has("alvenaria"):
		if str(p["alvenaria"]) in CMAlvenaria.MODOS:
			b["alvenaria"] = str(p["alvenaria"])
		else:
			b.erase("alvenaria")
	# Profundidade do furo do modelo: "peca" (padrão), "atravessar" ou metros.
	if p.has("furo") and typeof(b.get("modelo")) == TYPE_DICTIONARY:
		var fu = p["furo"]
		if typeof(fu) in [TYPE_INT, TYPE_FLOAT]:
			b["modelo"]["furo"] = maxf(float(fu), CMRecorte.RECUO_MINIMO)
		elif str(fu) == "atravessar":
			b["modelo"]["furo"] = "atravessar"
		else:
			(b["modelo"] as Dictionary).erase("furo")
	if p.has("recorta") and typeof(b.get("modelo")) == TYPE_DICTIONARY:
		if bool(p["recorta"]):
			(b["modelo"] as Dictionary).erase("recorta")
		else:
			b["modelo"]["recorta"] = false
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## Liga ou desliga o Encaixe automático do mapa (os modelos de porta e janela furam as paredes onde estão).
## Sem `ligado`, alterna. Um passo de desfazer.
func encaixe_automatico(p: Dictionary = {}) -> Dictionary:
	var agora := bool(mapa.dados.get("encaixe", true))
	var novo := bool(p["ligado"]) if p.has("ligado") else not agora
	if novo == agora:
		return {"ok": true, "ligado": agora}
	_antes("Encaixe automático")
	if novo:
		mapa.dados.erase("encaixe")
	else:
		mapa.dados["encaixe"] = false
	_avisar("recarregado", [])
	return {"ok": true, "ligado": novo}


## Refaz o furo das peças `ids` (ou de todas): esquece o cache de silhuetas, que lê o modelo do disco de novo, e remonta.
func encaixe_recalcular(p: Dictionary = {}) -> Dictionary:
	CMRecorte.limpar_cache()
	CMGerador.limpar_cache_cenas()
	var ids := _ids(p)
	if ids.is_empty():
		for b in mapa.lista("blocos"):
			ids.append(str(b["id"]))
	_avisar("trocado", ids)   # "trocado" não reaproveita o nó antigo
	return {"ok": true, "ids": ids}


func _ids(p: Dictionary) -> Array:
	if p.has("ids"):
		return Array(p["ids"]).map(func(x): return str(x))
	if p.has("id"):
		return [str(p["id"])]
	return []


# --- escultura de malha (terreno) ------------------------------------------------------

func _camada_indice(e: Dictionary, id: String) -> int:
	var lista: Array = e["camadas"]
	var i := lista.find(id)
	if i < 0:
		lista.append(id)
		i = lista.size() - 1
	return i


func _escultura_nova(m: Dictionary, pos: Vector3, p: Dictionary) -> Dictionary:
	var camada := str(p.get("camada", _kit().camadas()[0]["id"]))
	var e := {"id": mapa.novo_id("e"), "etiqueta": str(p.get("etiqueta", "Terreno")), "pos": CMMapa.arr(pos), "camadas": [camada]}
	CMEscultura.para_dados(m, e)
	return e


## Cria uma escultura: forma (plano, esfera, caixa, disco), pos, tamanho, resolucao (divisões por lado;
## na esfera, subdivisões de 0 a 5), invertida (face de dentro, para a caverna), camada (id do kit).
func escultura_criar(p: Dictionary) -> Dictionary:
	var forma := str(p.get("forma", "plano"))
	if forma not in CMEscultura.FORMAS:
		return _erro("Forma desconhecida: %s (use %s)" % [forma, ", ".join(CMEscultura.FORMAS)])
	var padrao: Array = {"plano": [10, 0, 10], "disco": [10, 0, 10], "esfera": [6, 6, 6], "caixa": [4, 4, 4]}[forma]
	var tam := CMMapa.v3(p.get("tamanho", padrao))
	var res := int(p.get("resolucao", 3 if forma == "esfera" else 16))
	var m := CMEscultura.criar(forma, tam, res, bool(p.get("invertida", false)))
	_antes("Criar escultura")
	var e := _escultura_nova(m, CMMapa.v3(p.get("pos", [0, 0, 0])), p)
	mapa.lista("esculturas").append(e)
	_avisar("criado", [e["id"]])
	return {"ok": true, "id": e["id"], "vertices": m["v"].size(), "triangulos": m["t"].size() / 3}


## Vira blocos (qualquer forma, ou malha editável) em esculturas; ou, com `cena` e `pos`, um modelo solto.
## `detalhe`: aresta máxima em metros (o bloco é dividido até lá; padrão 0,5).
func escultura_converter(p: Dictionary) -> Dictionary:
	var detalhe := maxf(float(p.get("detalhe", 0.5)), 0.05)
	var novas: Array = []
	var apagar: Array = []
	if p.has("cena"):
		var meshes := CMGerador.meshes_do_modelo(str(p["cena"]))
		if meshes.is_empty():
			return _erro("Modelo sem malha: %s" % p["cena"])
		var juntos := {"v": PackedVector3Array(), "t": PackedInt32Array(), "c": PackedInt32Array()}
		for mm in meshes:
			var parte := CMEscultura.de_mesh(mm["mesh"], mm["xf"])
			var base: int = juntos["v"].size()
			juntos["v"].append_array(parte["v"])
			juntos["c"].append_array(parte["c"])
			for i in parte["t"]:
				juntos["t"].append(i + base)
		var esc := float(p.get("escala", 1.0))
		CMEscultura.transformar(juntos, Transform3D(Basis.from_scale(Vector3.ONE * esc), Vector3.ZERO))
		var a := CMEscultura.limites(juntos)
		CMEscultura.transformar(juntos, Transform3D(Basis(), -Vector3(a.get_center().x, a.position.y, a.get_center().z)))
		CMEscultura.subdividir_tudo(juntos, detalhe)
		if not CMEscultura.valida(juntos):
			return _erro("O modelo ficou grande demais para esculpir (limite de %d vértices)" % CMEscultura.MAX_VERTICES)
		novas.append([juntos, CMMapa.v3(p.get("pos", [0, 0, 0])), str(p["cena"]).get_file().get_basename().capitalize()])
	else:
		for id in _ids(p):
			if mapa.tipo_de(id) != "blocos":
				continue
			var b := mapa.achar(id)
			var tam := CMFormas.tamanho_local(b)
			var m: Dictionary
			if b.has("malha") and CMMalha.valida(b["malha"]):
				m = CMEscultura.de_malha_poligonal(b["malha"], tam)
			else:
				var forma := str(b.get("forma", "caixa"))
				m = CMEscultura.de_malha_poligonal(CMMalha.de_forma(forma if forma != "vao" else "caixa", int(b.get("degraus", 0)), tam), tam)
			CMEscultura.transformar(m, Transform3D(Basis(Vector3.UP, CMFormas.giro_no(b)), Vector3.ZERO))
			CMEscultura.subdividir_tudo(m, detalhe)
			if not CMEscultura.valida(m):
				return _erro("O bloco %s ficou grande demais para esculpir (limite de %d vértices); aumente o detalhe" % [id, CMEscultura.MAX_VERTICES])
			novas.append([m, CMMapa.aabb_bloco(b).get_center(), str(b.get("etiqueta", "")) if b.get("etiqueta", "") != "" else "Escultura"])
			apagar.append(id)
	if novas.is_empty():
		return _erro("Informe ids de blocos ou uma cena")
	_antes("Esculpir")
	var ids: Array = []
	for n in novas:
		var e := _escultura_nova(n[0], n[1], {"etiqueta": n[2]})
		mapa.lista("esculturas").append(e)
		ids.append(e["id"])
	if not apagar.is_empty():
		for id in apagar:
			mapa.remover(id)
		_avisar("removido", apagar)
	_avisar("criado", ids)
	return {"ok": true, "ids": ids}


## Um toque do pincel de escultura. ferramenta (subir, baixar, suavizar, aplainar, ruido, pintar), centro
## e normal no mundo, raio, forca 0-1, perfil (suave, linear, agudo, solido), direcao (media, vertice, face),
## invertir, plano {ponto, normal} (aplainar), ruido_escala, semente, camada (id), detalhe (0 liga/desliga a
## subdivisão). Com `juntar` os toques de um arrasto viram um passo só no desfazer.
func escultura_pincel(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var e := mapa.achar(id)
	if e.is_empty() or mapa.tipo_de(id) != "esculturas":
		return _erro("Escultura não encontrada: %s" % id)
	var ferr := str(p.get("ferramenta", "subir"))
	if ferr not in CMEscultura.FERRAMENTAS:
		return _erro("Ferramenta desconhecida: %s (use %s)" % [ferr, ", ".join(CMEscultura.FERRAMENTAS)])
	var m := CMEscultura.de_dados(e)
	if not CMEscultura.valida(m):
		return _erro("Escultura inválida: %s" % id)
	var pos := CMMapa.v3(e.get("pos", [0, 0, 0]))
	var q := p.duplicate()
	q["centro"] = CMMapa.v3(p.get("centro", [0, 0, 0])) - pos
	if p.has("normal"):
		q["normal"] = CMMapa.v3(p["normal"])
	if p.has("plano"):
		q["plano"] = {"ponto": CMMapa.v3(p["plano"].get("ponto", p["centro"])) - pos, "normal": CMMapa.v3(p["plano"].get("normal", [0, 1, 0]))}
	var camadas: Array = (e["camadas"] as Array).duplicate()
	if ferr == "pintar":
		var cid := str(p.get("camada", camadas[0] if not camadas.is_empty() else "grama"))
		var i := camadas.find(cid)
		if i < 0:
			camadas.append(cid)
			i = camadas.size() - 1
		q["camada"] = i
	var r := CMEscultura.pincel(m, q)
	if r["mudou"] == 0 and r["partiu"] == 0:
		return {"ok": true, "mudou": 0}
	_antes_juntando("Escultura", p)
	e["camadas"] = camadas
	CMEscultura.para_dados(m, e)
	_avisar("alterado", [id])
	return {"ok": true, "mudou": r["mudou"], "partiu": r["partiu"], "vertices": m["v"].size(), "triangulos": m["t"].size() / 3,
		"no_limite": m["v"].size() >= CMEscultura.MAX_VERTICES}


## Troca a malha de uma escultura inteira (v, t, c em arrays planos, como no arquivo do mapa). É o que a
## ferramenta do editor chama ao soltar o mouse: o arrasto roda fora do mapa e vira um passo só no Ctrl+Z.
func escultura_definir(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var e := mapa.achar(id)
	if e.is_empty() or mapa.tipo_de(id) != "esculturas":
		return _erro("Escultura não encontrada: %s" % id)
	var v: Array = p.get("v", [])
	var t: Array = p.get("t", [])
	var c: Array = p.get("c", [])
	var n := v.size() / 3
	if n == 0 or v.size() % 3 != 0 or t.size() % 3 != 0 or c.size() != n or n > CMEscultura.MAX_VERTICES * 2 or (not t.is_empty() and (int(t.min()) < 0 or int(t.max()) >= n)):
		return _erro("Malha inválida (v, t e c)")
	_antes("Esculpir")
	if p.has("camadas"):
		e["camadas"] = (p["camadas"] as Array).duplicate()
	e["v"] = v
	e["t"] = t
	e["c"] = c
	_avisar("alterado", [id])
	return {"ok": true, "vertices": n, "triangulos": t.size() / 3}


## Junta arestas curtas onde a superfície é plana (a malha volta a ficar simples onde o pincel desfez).
## comprimento (m), centro e raio (mundo; sem eles, a escultura toda), planicidade (cosseno, 0,97).
func escultura_simplificar(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var e := mapa.achar(id)
	if e.is_empty() or mapa.tipo_de(id) != "esculturas":
		return _erro("Escultura não encontrada: %s" % id)
	var m := CMEscultura.de_dados(e)
	var pos := CMMapa.v3(e.get("pos", [0, 0, 0]))
	var antes: int = m["v"].size()
	var n := CMEscultura.simplificar(m, float(p.get("comprimento", 0.3)), CMMapa.v3(p.get("centro", [0, 0, 0])) - pos, float(p.get("raio", 0.0)), float(p.get("planicidade", 0.97)))
	if n == 0:
		return {"ok": true, "juntou": 0}
	_antes_juntando("Escultura", p)
	CMEscultura.para_dados(m, e)
	_avisar("alterado", [id])
	return {"ok": true, "juntou": n, "vertices": m["v"].size(), "antes": antes}


## Troca o lado de fora da escultura (a face de dentro de uma esfera vira a caverna).
func escultura_virar(p: Dictionary) -> Dictionary:
	var ids := _ids(p).filter(func(x): return mapa.tipo_de(x) == "esculturas")
	if ids.is_empty():
		return _erro("Informe id de uma escultura")
	_antes("Virar escultura")
	for id in ids:
		var e := mapa.achar(id)
		var m := CMEscultura.de_dados(e)
		CMEscultura.virar(m)
		CMEscultura.para_dados(m, e)
	_avisar("alterado", ids)
	return {"ok": true}


func escultura_info(p: Dictionary) -> Dictionary:
	var e := mapa.achar(str(p.get("id", "")))
	if e.is_empty() or mapa.tipo_de(e["id"]) != "esculturas":
		return _erro("Escultura não encontrada")
	var m := CMEscultura.de_dados(e)
	var a := CMEscultura.limites(m)
	var pos := CMMapa.v3(e.get("pos", [0, 0, 0]))
	return {"ok": true, "id": e["id"], "etiqueta": e.get("etiqueta", ""), "vertices": m["v"].size(), "triangulos": m["t"].size() / 3,
		"camadas": e["camadas"], "min": CMMapa.arr(a.position + pos), "max": CMMapa.arr(a.end + pos)}


# --- pincel de props ----------------------------------------------------------------

## Um toque do pincel: espalha instâncias da paleta em volta de `centro` (raio, densidade,
## espaçamento…; ver CMPincel.toque). Com `pincelada` o toque entra numa pincelada que já existe
## (um arrasto = uma pincelada, um passo no desfazer); sem ela, cria uma nova.
func pincel_pintar(p: Dictionary) -> Dictionary:
	var pid := str(p.get("pincelada", ""))
	var pin: Dictionary = mapa.achar(pid) if pid != "" else {}
	if pid != "" and (pin.is_empty() or mapa.tipo_de(pid) != "pinceladas"):
		return _erro("Pincelada não encontrada: %s" % pid)
	var paleta: Array = pin["paleta"] if not pin.is_empty() else CMPincel.normalizar_paleta(Array(p.get("paleta", [])))
	var semente := int(pin.get("semente", p.get("semente", mapa.dados.get("semente", 1))))
	var centro := CMMapa.v3(p.get("centro", [0, 0, 0]))
	var raio_p := float(p.get("raio", 2.0))
	var existentes: Array = []
	for outra in mapa.lista("pinceladas"):
		for i in outra["instancias"]:
			if absf(i[0] - centro.x) < raio_p + 3.0 and absf(i[2] - centro.z) < raio_p + 3.0 and absf(i[1] - centro.y) < raio_p + 3.0:
				existentes.append(i)
	var r := CMPincel.toque(CMPincel.superficie(mapa), p, paleta, existentes, semente)
	if r.has("erro"):
		return _erro(r["erro"])
	var novas: Array = r["novas"]
	var total := 0
	for outra in mapa.lista("pinceladas"):
		total += outra["instancias"].size()
	if novas.is_empty():
		return {"ok": true, "pincelada": pid, "novas": 0}
	if not pin.is_empty() and pin["instancias"].size() + novas.size() > CMPincel.MAX_POR_PINCELADA:
		return _erro("Essa pincelada já tem %d instâncias (o máximo)" % CMPincel.MAX_POR_PINCELADA)
	_antes_juntando("Pincel de props", p)
	if pin.is_empty():
		pin = {"id": mapa.novo_id("p"), "etiqueta": str(p.get("etiqueta", "Props")), "semente": semente, "paleta": paleta, "instancias": []}
		mapa.lista("pinceladas").append(pin)
		pid = pin["id"]
	pin["instancias"].append_array(novas)
	_avisar("alterado" if not novas.is_empty() else "criado", [pid])
	return {"ok": true, "pincelada": pid, "novas": novas.size(), "total": pin["instancias"].size()}


## Borracha: tira as instâncias a até `raio` de `centro` (em qualquer pincelada, ou só em
## `pincelada`; `cena` limita a um modelo da paleta). Pinceladas que ficam vazias saem.
func pincel_apagar(p: Dictionary) -> Dictionary:
	var centro := CMMapa.v3(p.get("centro", [0, 0, 0]))
	var raio_p := float(p.get("raio", 2.0))
	var so := str(p.get("pincelada", ""))
	var cena := str(p.get("cena", ""))
	var plano: Array = []   # [pincelada, índices a tirar]
	var n := 0
	for pin in mapa.lista("pinceladas"):
		if so != "" and pin["id"] != so:
			continue
		var fora: Array = []
		for i in pin["instancias"]:
			var perto := Vector3(i[0], i[1], i[2]).distance_to(centro) <= raio_p
			var do_modelo: bool = cena == "" or str(pin["paleta"][int(i[8])]["cena"]) == cena
			if perto and do_modelo:
				n += 1
			else:
				fora.append(i)
		plano.append([pin, fora])
	if n == 0:
		return {"ok": true, "apagadas": 0}
	_antes_juntando("Borracha de props", p)
	var mudou: Array = []
	for par in plano:
		if par[1].size() != par[0]["instancias"].size():
			par[0]["instancias"] = par[1]
			mudou.append(par[0]["id"])
	var vazios: Array = []
	for pin in mapa.lista("pinceladas").duplicate():
		if pin["instancias"].is_empty():
			mapa.remover(pin["id"])
			vazios.append(pin["id"])
	_avisar("removido", vazios)
	_avisar("alterado", mudou.filter(func(x): return not vazios.has(x)))
	return {"ok": true, "apagadas": n}


func pincelada_listar(_p: Dictionary = {}) -> Dictionary:
	var r: Array = []
	for pin in mapa.lista("pinceladas"):
		var a := CMPincel.caixa(pin)
		r.append({"id": pin["id"], "etiqueta": pin.get("etiqueta", ""), "instancias": pin["instancias"].size(),
			"paleta": pin["paleta"], "min": CMMapa.arr(a.position), "max": CMMapa.arr(a.end)})
	return {"ok": true, "pinceladas": r}


## Etiqueta e colisão por item da paleta ({"colisao": {"0": true}}).
func pincelada_editar(p: Dictionary) -> Dictionary:
	var pin := mapa.achar(str(p.get("id", "")))
	if pin.is_empty() or mapa.tipo_de(pin["id"]) != "pinceladas":
		return _erro("Pincelada não encontrada")
	_antes_juntando("Editar pincelada", p)
	if p.has("etiqueta"):
		pin["etiqueta"] = str(p["etiqueta"])
	var col: Dictionary = p.get("colisao", {})
	for k in col:
		var i := int(k)
		if i >= 0 and i < pin["paleta"].size():
			pin["paleta"][i]["colisao"] = bool(col[k])
	_avisar("alterado", [pin["id"]])
	return {"ok": true}


# --- malha editável -------------------------------------------------------------

## Vira o bloco numa malha editável (vértices, arestas e faces), com a forma que ele já tem.
func malha_converter(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	_antes("Malha editável")
	var feitos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.is_empty() or mapa.tipo_de(id) != "blocos":
			continue
		if b.has("malha"):
			continue
		b.erase("modelo")
		b["malha"] = CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), CMFormas.dims_locais(b))
		feitos.append(id)
	_avisar("trocado", feitos)
	return {"ok": true, "ids": feitos}


## A malha que sai de juntar os blocos `ids` (o primeiro dá o referencial), SEM mexer no mapa: {"v", "f", "mat_faces",
## "desloc_v", "desloc_f"} (onde começam os vértices e as faces de cada bloco, na ordem de `ids`). Serve de prévia
## da ponte entre objetos e de base do `malha_juntar_objetos`.
func _malha_juntada(ids: Array) -> Dictionary:
	var alvo := mapa.achar(ids[0])
	var tam_a := CMFormas.dims_locais(alvo)
	var rot_a := Basis(Vector3.UP, CMFormas.giro_no(alvo))
	var centro_a := CMMapa.aabb_bloco(alvo).get_center()
	var spec_a := CMMateriais.spec_do_bloco(alvo)
	var vs: Array = []
	var fs: Array = []
	var mat_faces := {}
	var desloc_v: Array = []
	var desloc_f: Array = []
	for id in ids:
		var b := mapa.achar(id)
		var m: Dictionary = b["malha"] if b.has("malha") else CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), CMFormas.dims_locais(b))
		var tam := CMFormas.dims_locais(b)
		var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
		var centro := CMMapa.aabb_bloco(b).get_center()
		var base := vs.size()
		desloc_v.append(base)
		desloc_f.append(fs.size())
		for v in m["v"]:
			# Do espaço do bloco para o mundo e dele para o do primeiro bloco (onde a malha final fica).
			var w := centro + rot * (Vector3(v[0], v[1], v[2]) * tam)
			var l := (rot_a.inverse() * (w - centro_a)) / tam_a
			vs.append([l.x, l.y, l.z])
		var spec_b := CMMateriais.spec_do_bloco(b)
		var mf_b: Dictionary = b["mat_faces"] if typeof(b.get("mat_faces")) == TYPE_DICTIONARY else {}
		for fi in m["f"].size():
			var f: Array = m["f"][fi]
			fs.append(f.map(func(q): return int(q) + base))
			var spec := str(mf_b.get(str(fi), spec_b))
			if spec != spec_a:
				mat_faces[str(fs.size() - 1)] = spec
	return {"v": vs, "f": fs, "mat_faces": mat_faces, "desloc_v": desloc_v, "desloc_f": desloc_f}


## Ctrl+J no modo objeto: junta os blocos `ids` numa malha só (a do primeiro, que mantém id, nome e grupo) e
## solda os vértices que ficaram colados (`limite` metros, 1 cm por padrão; 0 não solda). Cada face leva o
## material do bloco de onde veio. Negativos ficam de fora (cortam, não somam). Um passo de desfazer.
func malha_juntar_objetos(p: Dictionary) -> Dictionary:
	var ids: Array = _ids(p).filter(func(x): return mapa.tipo_de(x) == "blocos" and not CMFormas.negativo(mapa.achar(x)))
	if ids.size() < 2:
		return _erro("Juntar: escolha 2 ou mais blocos (negativos não entram)")
	var jt := _malha_juntada(ids)
	var alvo := mapa.achar(ids[0])
	var tam_a := CMFormas.dims_locais(alvo)
	var vs: Array = jt["v"]
	var fs: Array = jt["f"]
	var mat_faces: Dictionary = jt["mat_faces"]
	var junta := {"v": vs, "f": fs}
	var juntados := 0
	var limite := float(p.get("limite", 0.01))
	if limite > 0.0:
		var todos: Array = range(vs.size())
		var f := CMMalha.fundir(junta, todos, "distancia", tam_a, limite)
		if not f.has("erro"):
			junta = {"v": f["v"], "f": f["f"]}
			juntados = int(f.get("juntados", 0))
	# Quem sai: um passo de desfazer guarda tudo (o `_antes` dele vale para a junção inteira).
	var outros: Array = ids.slice(1)
	objeto_apagar({"ids": outros})
	alvo = mapa.achar(ids[0])
	alvo.erase("modelo")
	alvo.erase("espelho")   # a junção já traz a peça inteira, espelhada
	alvo["malha"] = {"v": vs, "f": fs}   # a de antes da solda: `_malha_aplicar` leva os materiais para a nova
	if mat_faces.is_empty():
		alvo.erase("mat_faces")
	else:
		alvo["mat_faces"] = mat_faces
	_malha_aplicar(ids[0], junta)
	_avisar("trocado", [ids[0]])
	return {"ok": true, "id": ids[0], "juntados": juntados, "removidos": outros, "faces": junta["f"].size()}


## Volta para a forma de antes (a malha editada se perde).
func malha_descartar(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	_antes("Descartar malha")
	var feitos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.has("malha"):
			b.erase("malha")
			b.erase("mat_faces")
			b.erase("espelho")
			feitos.append(id)
	_avisar("trocado", feitos)
	return {"ok": true, "ids": feitos}


## Informações da malha de um bloco: contagens, arestas e faces (com normais, para a IA).
func malha_info(p: Dictionary) -> Dictionary:
	var b := mapa.achar(str(p.get("id", "")))
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var m: Dictionary = b["malha"]
	var faces: Array = []
	for i in m["f"].size():
		var n := CMMalha.normal_da_face(m, i)
		faces.append({"i": i, "vertices": m["f"][i], "normal": [snappedf(n.x, 0.01), snappedf(n.y, 0.01), snappedf(n.z, 0.01)]})
	return {"ok": true, "vertices": m["v"].size(), "faces": faces, "arestas": CMMalha.arestas(m), "pontos": m["v"]}


## Troca a malha de um bloco por uma nova, ajustando a caixa do bloco aos limites dela.
func _malha_aplicar(id: String, nova: Dictionary) -> void:
	var b := mapa.achar(id)
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var m := {"v": nova["v"], "f": nova["f"]}
	if typeof(b.get("mat_faces")) == TYPE_DICTIONARY and b.has("malha"):
		var mf := CMMalha.remapear_materiais(b["malha"], m, b["mat_faces"])
		if mf.is_empty():
			b.erase("mat_faces")
		else:
			b["mat_faces"] = mf
	if typeof(b.get("suave")) == TYPE_DICTIONARY and typeof(b["suave"].get("faces")) == TYPE_DICTIONARY and b.has("malha"):
		var ms := {}
		for k in b["suave"]["faces"]:
			ms[k] = "1"
		var rm := CMMalha.remapear_materiais(b["malha"], m, ms)
		if rm.is_empty():
			b.erase("suave")
		else:
			var nf := {}
			for k in rm:
				nf[k] = true
			b["suave"]["faces"] = nf
	var lim := CMMalha.limites(m)
	var centro_antigo := CMMapa.aabb_bloco(b).get_center()
	var novo_tam := (lim.size * tam).max(Vector3.ONE * 0.01)
	var desloc := lim.get_center() * tam
	if desloc.length() > 0.0001 or not novo_tam.is_equal_approx(tam):
		for i in m["v"].size():
			var v: Array = m["v"][i]
			var q := ((Vector3(v[0], v[1], v[2]) * tam) - desloc) / novo_tam
			m["v"][i] = [snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001)]
		var centro := centro_antigo + rot * desloc
		var pegada := Vector3(novo_tam.z, novo_tam.y, novo_tam.x) if CMFormas.quadrante_impar(b) else novo_tam
		b["min"] = CMMapa.arr((centro - pegada * 0.5).snapped(Vector3.ONE * 0.0001))
		b["max"] = CMMapa.arr((centro + pegada * 0.5).snapped(Vector3.ONE * 0.0001))
	else:
		for i in m["v"].size():
			var v: Array = m["v"][i]
			m["v"][i] = [snappedf(v[0], 0.0001), snappedf(v[1], 0.0001), snappedf(v[2], 0.0001)]
	b["malha"] = m


func _malha_de(p: Dictionary) -> Dictionary:
	var b := mapa.achar(str(p.get("id", "")))
	if b.is_empty() or mapa.tipo_de(b["id"]) != "blocos":
		return {}
	return b


## Move vértices. `delta` em metros no mundo.
func malha_mover(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var delta := CMMapa.v3(p.get("delta", [0, 0, 0]))
	var tam := CMFormas.dims_locais(b)
	var local := Basis(Vector3.UP, CMFormas.giro_no(b)).inverse() * delta
	var nova := CMMalha.mover(b["malha"], Array(p.get("vertices", [])), local / tam)
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes_juntando("Mover vértices", p)
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## Move, gira e escala vértices (G, R e S da edição de malha). No mundo: gira por `graus` em torno do
## eixo `eixo` ([x,y,z], padrão Y) e do ponto `pivo`, escala por `escala` ([x,y,z]) e soma `delta`.
func malha_transformar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var m: Dictionary = b["malha"]
	var vs: Array = Array(p.get("vertices", []))
	for i in vs:
		if int(i) < 0 or int(i) >= m["v"].size():
			return _erro("Vértice inexistente: %s" % i)
	var nova := _malha_transformada(b, m, vs, p)
	var juntados := 0
	if bool(p.get("auto_juntar", false)) and not vs.is_empty():
		# Auto-juntar: o vértice que parou em cima de outro (a 5 mm ou menos) vira um só.
		var tam_aj := CMFormas.dims_locais(b)
		var f := CMMalha.fundir(nova, vs, "distancia", tam_aj, 0.005)
		if not f.has("erro"):
			nova = f
			juntados = int(f.get("juntados", 0))
	_antes_juntando("Transformar vértices", p)
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "juntados": juntados}


## Funde vértices (M): modo "centro", "primeiro", "ultimo", "colapsar" ou "distancia" (com `limite` em
## metros; sem vértices escolhidos vale para a malha toda). Devolve os vértices que sobraram.
func malha_fundir(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.fundir(b["malha"], Array(p.get("vertices", [])), str(p.get("modo", "centro")), CMFormas.dims_locais(b), float(p.get("limite", 0.001)))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Fundir vértices")
	var restantes: Array = nova["vertices"]
	var juntados: int = nova["juntados"]
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "vertices": restantes, "juntados": juntados}


## Combina faces vizinhas (ou as duas faces de cada aresta dada) numa só.
func malha_combinar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.combinar(b["malha"], Array(p.get("faces", [])), Array(p.get("arestas", [])))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Combinar faces")
	var novas: Array = nova["faces"]
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": novas}


## Dissolve vértices, arestas ou faces da malha sem abrir buraco: as faces em volta viram uma só (ver CMMalha.dissolver).
## `vertices`, `arestas` ([[a, b]…]) e `faces`; um passo só no desfazer. Devolve "faces" (as que nasceram) e "ignorados".
func malha_dissolver(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.dissolver(b["malha"], Array(p.get("vertices", [])), Array(p.get("arestas", [])), Array(p.get("faces", [])))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Dissolver na malha")
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": nova["faces"], "dissolvidos": nova["dissolvidos"], "juntadas": int(nova.get("juntadas", 0)), "ignorados": nova["ignorados"]}


## A malha `m` do bloco com os vértices `vs` levados pela transformação do mundo descrita em `p`
## (pivo, delta, graus em torno de eixo, escala).
func _malha_transformada(b: Dictionary, m: Dictionary, vs: Array, p: Dictionary) -> Dictionary:
	var eixo := CMMapa.v3(p.get("eixo", [0, 1, 0]))
	if eixo.length() < 0.0001:
		eixo = Vector3.UP
	# `base_y`: escala nos eixos do bloco (espaço Local): a escala corre por X/Y/Z girados desse ângulo em Y.
	var bs := Basis(Vector3.UP, deg_to_rad(float(p.get("base_y", 0.0))))
	var base := Basis(eixo.normalized(), deg_to_rad(float(p.get("graus", 0.0)))) * (bs * Basis.from_scale(CMMapa.v3(p.get("escala", [1, 1, 1]))) * bs.inverse())
	var pivo := CMMapa.v3(p.get("pivo", [0, 0, 0]))
	var xf := Transform3D(base, pivo + CMMapa.v3(p.get("delta", [0, 0, 0])) - base * pivo)
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var centro := CMMapa.aabb_bloco(b).get_center()
	var nova := {"v": m["v"].duplicate(true), "f": m["f"].duplicate(true)}
	for i in vs:
		var v: Array = m["v"][int(i)]
		var mundo := centro + rot * (Vector3(v[0], v[1], v[2]) * tam)
		var l := rot.inverse() * (xf * mundo - centro) / tam
		nova["v"][int(i)] = [l.x, l.y, l.z]
	return nova


## Extrude (E): `faces` (região) ou `arestas` ([[a, b], …]); o que nasce anda pela transformação do
## mundo de `malha_transformar` (pivo, delta, graus, eixo, escala) ou, com `distancia` em metros,
## pela normal média das faces. Um passo só no desfazer. Devolve os índices novos.
func malha_extrudar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var m: Dictionary = b["malha"]
	var r := CMMalha.extrudar(m, Array(p.get("faces", [])), Array(p.get("arestas", [])))
	if r.has("erro"):
		return _erro(r["erro"])
	var q := p.duplicate()
	if p.has("distancia"):
		var tam := CMFormas.dims_locais(b)
		var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
		var centro := CMMapa.aabb_bloco(b).get_center()
		var pts := PackedVector3Array()
		for pt in CMMalha.pontos(m):
			pts.append(centro + rot * (pt * tam))
		var n := CMMalha.normal_media(pts, m, r["faces"]) if not r["faces"].is_empty() else Vector3.UP
		q["delta"] = CMMapa.arr(n * float(p["distancia"]))
		q["pivo"] = [0, 0, 0]
	var nova := _malha_transformada(b, {"v": r["v"], "f": r["f"]}, r["novos"], q)
	_antes("Extrudir")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "novos": r["novos"], "faces": r["faces"], "arestas": r["arestas"]}


## Corte em anel a partir da aresta [a, b], com `cortes` divisões (padrão 1: ao meio).
func malha_cortar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.corte_em_anel(b["malha"], int(p.get("a", 0)), int(p.get("b", 0)), int(p.get("cortes", 1)), float(p.get("deslize", 0.0)))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Corte em anel")
	var novos: Array = nova.get("novos", [])
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "novos": novos}


## Quad Slice (Shift+Q): divide as faces quadradas escolhidas numa grade de colunas × linhas.
func malha_quad_slice(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.quad_slice(b["malha"], Array(p.get("faces", [])), int(p.get("colunas", 2)), int(p.get("linhas", 2)))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Quad Slice")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": nova["faces"], "novos": nova["novos"]}


## Apaga vértices, arestas e/ou faces (e as faces que dependem deles). Um passo de desfazer.
func malha_apagar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.apagar(b["malha"], Array(p.get("vertices", [])), Array(p.get("arestas", [])), Array(p.get("faces", [])))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Apagar da malha")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": nova["f"].size(), "apagadas": nova["apagadas"]}


## Preenche (F): faz uma face com os vértices (contorno de buraco ou polígono solto).
func malha_preencher(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var vs: Array = Array(p.get("vertices", []))
	for e in Array(p.get("arestas", [])):
		for v in e:
			if not vs.has(int(v)):
				vs.append(int(v))
	var nova := CMMalha.preencher(b["malha"], vs)
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Preencher")
	var novas: Array = nova["novas"]
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": novas}


## Corte por plano (faca K / clipping): o plano passa por `ponto` [x,y,z] do mundo com `normal`.
## `modo`: dividir (só corta), positivo ou negativo (joga fora o lado e tampa).
func malha_cortar_plano(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var centro := CMMapa.aabb_bloco(b).get_center()
	var ponto_l := rot.inverse() * (CMMapa.v3(p.get("ponto", [0, 0, 0])) - centro)
	var normal_l := rot.inverse() * CMMapa.v3(p.get("normal", [0, 1, 0]))
	var nova := CMMalha.cortar_plano(b["malha"], ponto_l, normal_l, tam, str(p.get("modo", "dividir")))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Cortar por plano")
	var novos: Array = nova["novos"]
	var faces: Array = nova["faces"]
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "novos": novos, "faces": faces}


## Faca (K) como a do Blender: `segmentos` = [{"a": [x,y,z], "b": [x,y,z], "camera": [x,y,z]}, …] em coordenadas do mundo
## (dois pontos sobre a malha e a câmera de quando foram marcados). Cada segmento corta as faces que ele cruza na
## tela (só as viradas para a câmera, ou todas com `atraves`). Devolve os vértices novos (`novos`).
func malha_faca(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var centro := CMMapa.aabb_bloco(b).get_center()
	var segs: Array = []
	for s in p.get("segmentos", []):
		segs.append({
			"a": rot.inverse() * (CMMapa.v3(s["a"]) - centro),
			"b": rot.inverse() * (CMMapa.v3(s["b"]) - centro),
			"cam": rot.inverse() * (CMMapa.v3(s["camera"]) - centro),
		})
	if segs.is_empty():
		return _erro("Marque pelo menos dois pontos")
	var nova := CMMalha.faca_caminho(b["malha"], tam, segs, bool(p.get("atraves", false)))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Faca")
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "novos": nova["novos"], "cortadas": nova["cortadas"]}


## Espelha (Ctrl+M) os `vertices` pelo plano de normal `eixo` ("x", "y", "z" do mundo) que passa por `pivo`
## [x,y,z] (sem pivo: o centro dos vértices). Faces inteiras entre eles trocam o sentido.
func malha_espelhar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var vs: Array = Array(p.get("vertices", []))
	var tam := CMFormas.dims_locais(b)
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var centro := CMMapa.aabb_bloco(b).get_center()
	var normal_mundo: Vector3 = {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}.get(str(p.get("eixo", "x")).to_lower(), Vector3.RIGHT)
	var pivo_l: Vector3
	if p.has("pivo"):
		pivo_l = rot.inverse() * (CMMapa.v3(p["pivo"]) - centro)
	else:
		var soma := Vector3.ZERO
		for v in vs:
			if int(v) >= 0 and int(v) < b["malha"]["v"].size():
				var q: Array = b["malha"]["v"][int(v)]
				soma += Vector3(q[0], q[1], q[2]) * tam
		pivo_l = soma / maxf(vs.size(), 1)
	var nova := CMMalha.espelhar(b["malha"], vs, pivo_l, rot.inverse() * normal_mundo, tam)
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Espelhar")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## Inverte a normal (sentido) das `faces`; sem faces, de todas.
func malha_inverter(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var faces: Array = Array(p.get("faces", []))
	if faces.is_empty():
		faces = range(b["malha"]["f"].size())
	var nova := CMMalha.inverter_faces(b["malha"], faces)
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Inverter normais")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": faces.size()}


## Recalcula as normais para fora (faces concordando entre si e volume positivo).
func malha_recalcular_normais(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.recalcular_normais(b["malha"], CMFormas.dims_locais(b))
	_antes("Recalcular normais")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## Arco de arestas (Edge Arc): entorta o caminho `caminho` [vértices em ordem] (ou as `arestas` que
## formam um caminho) num arco de flecha `sagita` metros, com `segmentos` (mais que as arestas = cria vértices).
func malha_arco(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var caminho: Array = Array(p.get("caminho", []))
	if caminho.is_empty():
		var c := CMMalha.ciclos(Array(p.get("arestas", [])))
		if c["caminhos"].size() != 1 or not c["fechados"].is_empty():
			return _erro("As arestas precisam formar um caminho aberto só")
		caminho = c["caminhos"][0]
	var nova := CMMalha.arco(b["malha"], caminho, float(p.get("sagita", 0.0)), int(p.get("segmentos", 0)), CMFormas.dims_locais(b))
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Arco de arestas")
	var cam: Array = nova["caminho"]
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "caminho": cam}


## Ponte (Bridge): liga dois buracos/laços da malha com uma faixa de faces. Com `faces`, apaga essas
## faces e liga os dois buracos; com `arestas`, liga dois laços de borda (de tamanhos iguais ou diferentes).
## `torcao` gira a ligação. Opções do Bridge Edge Loops: `modo` reto | suave | escada, `cortes` (em escada: o
## número de degraus), `suavidade`, `perfil` + `forma` (liso, esfera, raiz, quadrado, agudo), `altura` do degrau
## em metros (0 = automática), `invertido` (o degrau começa pelo tread).
func malha_ponte(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var opc := {"tam": CMFormas.dims_locais(b)}
	for k in ["torcao", "modo", "cortes", "suavidade", "perfil", "forma", "altura", "invertido", "dir"]:
		if p.has(k):
			opc[k] = p[k]
	var nova := CMMalha.ponte_loops(b["malha"], Array(p.get("faces", [])), Array(p.get("arestas", [])), opc)
	if nova.has("erro"):
		return _erro(nova["erro"])
	_antes("Ponte")
	var novas: Array = nova["novas"]
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": novas}


## J (Connect Vertex Path): liga os `vertices`, na ordem dada, cortando as faces que eles dividem.
func malha_conectar_caminho(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var nova := CMMalha.conectar_caminho(b["malha"], Array(p.get("vertices", [])))
	if nova.has("erro"):
		return _erro(nova["erro"])
	if int(nova["cortes"]) == 0:
		return _erro("Esses vértices já estão ligados por arestas")
	_antes("Conectar caminho de vértices")
	_malha_aplicar(b["id"], {"v": nova["v"], "f": nova["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "arestas": nova["arestas"], "cortes": nova["cortes"]}


## Inset de faces: `fator` 0–1 (quanto encolhe) e `altura` em metros (extrusão pela normal).
func malha_inset(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var tam := CMFormas.dims_locais(b)
	if p.has("espessura"):
		# Como no Blender: região (ou cada face, com individual) encolhe `espessura` metros.
		# "colar_espelho": a borda que está no plano do espelho do bloco fica lá, sem moldura (o B do inset).
		var planos := CMEspelho.planos_locais(b) if bool(p.get("colar_espelho", false)) else []
		var ri := CMMalha.inset_regiao(b["malha"], Array(p.get("faces", [])), float(p["espessura"]), float(p.get("profundidade", 0.0)), bool(p.get("individual", false)), tam, planos)
		if ri.has("erro"):
			return _erro(ri["erro"])
		_antes("Inset")
		_malha_aplicar(b["id"], {"v": ri["v"], "f": ri["f"]})
		_avisar("alterado", [b["id"]])
		return {"ok": true, "id": b["id"], "faces": ri["faces"], "novos": ri["novos"]}
	var altura := float(p.get("altura", 0.0))
	var nova := CMMalha.inset(b["malha"], Array(p.get("faces", [])), float(p.get("fator", 0.25)), 0.0)
	if nova.has("erro"):
		return _erro(nova["erro"])
	if absf(altura) > 0.0001:
		# A extrusão é feita em metros: converte para o espaço normalizado de cada face.
		nova = CMMalha.inset(b["malha"], Array(p.get("faces", [])), float(p.get("fator", 0.25)), altura / maxf(tam.length() / sqrt(3.0), 0.01))
	_antes("Inset")
	_malha_aplicar(b["id"], nova)
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## Chanfro das arestas [[a, b], …] com `largura` em metros (as pontas precisam de 3 faces).
func malha_chanfro(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var tam := CMFormas.dims_locais(b)
	if p.get("arestas", []).is_empty():
		return _erro("Escolha ao menos uma aresta")
	var m := CMMalha.chanfro_geral(b["malha"], Array(p.get("arestas", [])), float(p.get("largura", 0.1)), int(p.get("segmentos", 1)), tam, bool(p.get("limitar", false)))
	if m.has("erro"):
		return _erro(m["erro"])
	_antes("Chanfro")
	_malha_aplicar(b["id"], {"v": m["v"], "f": m["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": m["faces"]}


## G G no modo edição: Edge Slide / Vertex Slide. Escolha arestas (ou faces, pela borda, ou vértices) e `t` de -1 a 1
## (`flip` troca os lados, `even` anda a mesma distância em todos, `clamp` segura em |t| <= 1). Um passo no desfazer.
func malha_deslizar(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var tam := CMFormas.dims_locais(b)
	var opc := {"t": float(p.get("t", 0.0)), "flip": bool(p.get("flip", false)), "even": bool(p.get("even", false)), "clamp": bool(p.get("clamp", true))}
	var m := CMDeslizar.calcular(b["malha"], tam, Array(p.get("vertices", [])), Array(p.get("arestas", [])), Array(p.get("faces", [])), opc)
	if m.has("erro"):
		return _erro(m["erro"])
	_antes("Deslizar")
	_malha_aplicar(b["id"], {"v": m["v"], "f": m["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "vertices": m["vertices"], "modo": m["modo"]}


## Ctrl+Shift+B: bevel de vértices (cada vértice vira uma face pequena). `limitar` = Clamp Overlap.
func malha_chanfro_vertices(p: Dictionary) -> Dictionary:
	var b := _malha_de(p)
	if b.is_empty() or not b.has("malha"):
		return _erro("Esse bloco não tem malha editável (use malha_converter)")
	var m := CMMalha.chanfro_vertices(b["malha"], Array(p.get("vertices", [])), float(p.get("largura", 0.1)), int(p.get("segmentos", 1)), CMFormas.dims_locais(b), bool(p.get("limitar", false)))
	if m.has("erro"):
		return _erro(m["erro"])
	_antes("Chanfro de vértices")
	_malha_aplicar(b["id"], {"v": m["v"], "f": m["f"]})
	_avisar("alterado", [b["id"]])
	return {"ok": true, "id": b["id"], "faces": m["faces"]}


func substituir_por_modelo(p: Dictionary) -> Dictionary:
	var cena := str(p.get("cena", ""))
	if cena.begins_with("primitivo:"):
		# Trocar por uma forma primitiva: tira o modelo e muda a forma do bloco.
		var forma := cena.trim_prefix("primitivo:")
		if not forma in CMFormas.FORMAS:
			return _erro("Forma desconhecida: %s" % forma)
		var ids_p := _ids(p)
		if ids_p.is_empty():
			return _erro("Informe id ou ids")
		_antes("Trocar forma")
		var feitos_p: Array = []
		for id in ids_p:
			var b := mapa.achar(id)
			if b.is_empty() or mapa.tipo_de(id) != "blocos":
				continue
			b.erase("modelo")
			b["forma"] = forma
			feitos_p.append(id)
		_avisar("trocado", feitos_p)
		return {"ok": true, "ids": feitos_p}
	if not CMKit.existe(cena):
		return _erro("Modelo não encontrado: %s" % cena)
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	_antes("Substituir por modelo")
	var feitos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.is_empty() or mapa.tipo_de(id) != "blocos":
			continue
		b["modelo"] = {"cena": cena, "encaixe": str(p.get("encaixe", "esticar")), "giro": int(p.get("giro", 0))}
		feitos.append(id)
	_avisar("trocado", feitos)
	return {"ok": true, "ids": feitos}


func voltar_para_graybox(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	_antes("Voltar para gray box")
	var feitos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.has("modelo"):
			b.erase("modelo")
			feitos.append(id)
	_avisar("trocado", feitos)
	return {"ok": true, "ids": feitos}


## Coloca um modelo solto: cria um bloco do tamanho do modelo, já trocado por ele.
## `pos` é o centro da base. Um passo só no desfazer.
func modelo_colocar(p: Dictionary) -> Dictionary:
	var cena := str(p.get("cena", ""))
	if CMProcedural.eh(cena):
		# Janela, porta ou arco procedural: o bloco nasce no tamanho padrão do tipo, com o topo de sempre.
		var tp := cena.trim_prefix(CMProcedural.PREFIXO)
		var tam_p := CMMapa.v3(CMProcedural.TAMANHO_PADRAO[tp])
		var base_p := CMMapa.v3(p.get("pos", [0, 0, 0]))
		var mn_p := base_p - Vector3(tam_p.x * 0.5, 0, tam_p.z * 0.5)
		_antes("Colocar " + str(CMProcedural.NOMES[tp]).to_lower())
		var bp := {
			"id": mapa.novo_id("b"), "forma": "caixa",
			"min": CMMapa.arr(mn_p), "max": CMMapa.arr(mn_p + tam_p), "giro": int(p.get("giro", 0)), "material": "cinza",
			"modelo": {"cena": cena, "topo": str(p.get("topo", "ogiva" if tp == "janela" else "arco"))},
		}
		mapa.lista("blocos").append(bp)
		_avisar("criado", [bp["id"]])
		return {"ok": true, "id": bp["id"]}
	var inst := CMGerador.instanciar_modelo(cena)
	if inst == null:
		return _erro("Modelo não encontrado: %s" % cena)
	var giro := int(p.get("giro", 0))
	var a := CMGerador.aabb_de(inst, Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), Vector3.ZERO) * inst.transform)
	inst.free()
	var t := a.size
	t.x = maxf(t.x, 0.05)
	t.y = maxf(t.y, 0.05)
	t.z = maxf(t.z, 0.05)
	var base := CMMapa.v3(p.get("pos", [0, 0, 0]))
	var mn := base - Vector3(t.x * 0.5, 0, t.z * 0.5)
	_antes("Colocar modelo")
	var b := {
		"id": mapa.novo_id("b"), "forma": "caixa",
		"min": CMMapa.arr(mn), "max": CMMapa.arr(mn + t), "giro": 0, "material": "cinza",
		"modelo": {"cena": cena, "encaixe": "original", "giro": giro},
	}
	mapa.lista("blocos").append(b)
	_avisar("criado", [b["id"]])
	return {"ok": true, "id": b["id"]}


## Ids dos blocos com a mesma forma e o mesmo tamanho (ou a mesma etiqueta) de `id`.
func blocos_iguais(id: String) -> Array:
	var ref := mapa.achar(id)
	if ref.is_empty():
		return []
	var tam := CMMapa.aabb_bloco(ref).size
	var etiqueta := str(ref.get("etiqueta", ""))
	var r: Array = []
	for b in mapa.lista("blocos"):
		if etiqueta != "" and str(b.get("etiqueta", "")) == etiqueta:
			r.append(b["id"])
			continue
		if b.get("forma") != ref.get("forma"):
			continue
		var t := CMMapa.aabb_bloco(b).size
		var t2 := Vector3(t.z, t.y, t.x)
		if t.is_equal_approx(tam) or t2.is_equal_approx(tam):
			r.append(b["id"])
	return r


func substituir_todos_iguais(p: Dictionary) -> Dictionary:
	var ids := blocos_iguais(str(p.get("id", "")))
	if ids.is_empty():
		return _erro("Bloco não encontrado: %s" % p.get("id", ""))
	var q := p.duplicate()
	q.erase("id")
	q["ids"] = ids
	return substituir_por_modelo(q)


# --- ativadores, ouvintes e ligações --------------------------------------------

func ativador_criar(p: Dictionary) -> Dictionary:
	var preset := str(p.get("preset", "botao"))
	if not CMPresets.ATIVADORES.has(preset):
		return _erro("Ativador desconhecido: %s" % preset)
	_antes("Criar ativador")
	var a := {"id": mapa.novo_id("a"), "preset": preset, "pos": CMMapa.arr(CMMapa.v3(p.get("pos", [0, 0, 0])))}
	var padrao := CMPresets.ativador_padrao(preset)
	for k in padrao:
		a[k] = padrao[k]
	if p.has("modo"):
		var m: Dictionary = a["modo"]
		var pm = p["modo"]
		if typeof(pm) == TYPE_STRING:
			m["tipo"] = pm
		else:
			for k in pm:
				m[k] = pm[k]
	for k in ["uma_vez", "recarga", "tamanho", "filtro", "giro", "normal", "gatilhos", "operacao", "inicia_ligado"]:
		if p.has(k):
			a[k] = p[k]
	if preset == "objeto":
		var dono := str(p.get("dono", ""))
		if mapa.tipo_de(dono) not in ["blocos", "tracos"]:
			_desfazer.pop_back()
			return _erro("O ativador \"No objeto\" precisa de um dono (bloco)")
		a["dono"] = dono
		a.erase("normal")
	elif not a.has("normal") and preset not in ["area", "placa", "temporizador", "logica"]:
		a["normal"] = [0, 0, 1]
	mapa.lista("ativadores").append(a)
	_avisar("criado", [a["id"]])
	return {"ok": true, "id": a["id"]}


func ouvinte_criar(p: Dictionary) -> Dictionary:
	var preset := str(p.get("preset", "porta_deslizante"))
	if not CMPresets.OUVINTES.has(preset):
		return _erro("Ouvinte desconhecido: %s" % preset)
	var alvo := str(p.get("alvo", ""))
	if preset == "portao":
		var tr := mapa.achar(alvo)
		var k := int(p.get("params", {}).get("abertura", -1))
		if mapa.tipo_de(alvo) != "tracos" or k < 0 or k >= tr.get("aberturas", []).size():
			return _erro("O ouvinte portao precisa de um traço e de params.abertura")
	elif CMPresets.OUVINTES[preset]["precisa_alvo"]:
		if alvo == "" or mapa.tipo_de(alvo) != "blocos":
			return _erro("O ouvinte %s precisa de um bloco como alvo" % preset)
	_antes("Criar ouvinte")
	var o := {"id": mapa.novo_id("o"), "preset": preset, "params": CMPresets.ouvinte_padrao(preset)}
	if alvo != "":
		o["alvo"] = alvo
	if p.has("params"):
		for k in p["params"]:
			o["params"][k] = p["params"][k]
	if p.has("pos"):
		o["pos"] = CMMapa.arr(CMMapa.v3(p["pos"]))
	elif alvo != "" and preset != "portao":
		var a := CMMapa.aabb_bloco(mapa.achar(alvo))
		o["pos"] = CMMapa.arr(Vector3(a.get_center().x, a.end.y, a.get_center().z))
	mapa.lista("ouvintes").append(o)
	_avisar("criado", [o["id"]])
	return {"ok": true, "id": o["id"]}


## Liga um ativador a um ouvinte. Se `para` for um bloco sem ouvinte, cria uma porta deslizante nele.
func ligar(p: Dictionary) -> Dictionary:
	var de := str(p.get("de", ""))
	var para := str(p.get("para", ""))
	var n0 := _desfazer.size()
	# De um objeto: usa o ativador dele (ou cria um "interagir").
	if mapa.tipo_de(de) in ["blocos", "tracos"]:
		var achado := ""
		for a in mapa.lista("ativadores"):
			if a.get("dono", "") == de:
				achado = a["id"]
				break
		if achado == "":
			var r := componente_adicionar({"id": de, "gatilhos": ["interagir"]})
			if not r.get("ok", false):
				return r
			achado = r["id"]
		de = achado
	if mapa.tipo_de(de) != "ativadores":
		return _erro("Ativador não encontrado: %s" % de)
	var criado_ouvinte := ""
	# Até um portão: `para` é o traço e `abertura` o índice (usa ou cria o ouvinte "portao").
	if mapa.tipo_de(para) == "tracos" and p.has("abertura"):
		var k := int(p["abertura"])
		var achado := ""
		for o in mapa.lista("ouvintes"):
			if o.get("preset", "") == "portao" and o.get("alvo", "") == para and int(o.get("params", {}).get("abertura", -1)) == k:
				achado = o["id"]
				break
		if achado == "":
			var r := ouvinte_criar({"preset": "portao", "alvo": para, "params": {"abertura": k}})
			if not r["ok"]:
				return r
			achado = r["id"]
			criado_ouvinte = achado
		para = achado
	elif mapa.tipo_de(para) == "blocos":
		var achado := ""
		for o in mapa.lista("ouvintes"):
			if o.get("alvo", "") == para:
				achado = o["id"]
				break
		if achado == "":
			var r := ouvinte_criar({"preset": str(p.get("preset_ouvinte", "porta_deslizante")), "alvo": para})
			if not r["ok"]:
				return r
			achado = r["id"]
			criado_ouvinte = achado
		para = achado
	var ouv := mapa.achar(para)
	if mapa.tipo_de(para) == "ativadores":
		if not CMPresets.RECEPTORES.has(str(ouv.get("preset", ""))) or para == de:
			return _erro("Só temporizador e lógica recebem ligações de outro ativador")
	elif mapa.tipo_de(para) != "ouvintes":
		return _erro("Ouvinte não encontrado: %s" % para)
	var acoes := CMPresets.acoes_de(str(ouv.get("preset", "")))
	var acao := str(p.get("acao", CMPresets.acao_padrao(str(ouv["preset"]))))
	if acao not in acoes:
		return _erro("Ação %s não existe em %s (use %s)" % [acao, ouv["preset"], ", ".join(acoes)])
	var evento := str(p.get("evento", "ao_ativar"))
	if criado_ouvinte == "":
		_antes("Ligar")
	else:
		_desfazer.back()["nome"] = "Ligar"  # ouvinte e ligação viram um passo só
	var l := {"id": mapa.novo_id("l"), "de": de, "evento": evento, "para": para, "acao": acao, "atraso": float(p.get("atraso", 0.0))}
	mapa.lista("ligacoes").append(l)
	# Componente, ouvinte e ligação criados aqui viram um passo só no desfazer.
	while _desfazer.size() > n0 + 1:
		_desfazer.pop_back()
	_desfazer.back()["nome"] = "Ligar"
	_avisar("criado", [l["id"]] + ([criado_ouvinte] if criado_ouvinte != "" else []))
	var r := {"ok": true, "id": l["id"], "ouvinte": para, "ativador": de}
	if criado_ouvinte != "":
		r["ouvinte_criado"] = criado_ouvinte
	return r


func desligar(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	if mapa.tipo_de(id) != "ligacoes":
		return _erro("Ligação não encontrada: %s" % id)
	_antes("Desligar")
	mapa.remover(id)
	_avisar("removido", [id])
	return {"ok": true}


# --- edição genérica ------------------------------------------------------------

func objeto_editar(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var o := mapa.achar(id)
	if o.is_empty():
		return _erro("Objeto não encontrado: %s" % id)
	var campos: Dictionary = p.get("campos", {})
	_antes_juntando("Editar", p)
	for k in campos:
		if k == "id":
			continue
		if typeof(campos[k]) == TYPE_DICTIONARY and typeof(o.get(k)) == TYPE_DICTIONARY:
			for k2 in campos[k]:
				o[k][k2] = campos[k][k2]
		else:
			o[k] = campos[k]
	_avisar("alterado", [id])
	return {"ok": true, "id": id}


func material_em_lote(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	_antes("Material")
	for id in ids:
		var b := mapa.achar(id)
		if mapa.tipo_de(id) == "blocos":
			b["material"] = str(p.get("material", "cinza"))
	_avisar("alterado", ids)
	return {"ok": true, "ids": ids}


## Material de blocos, ou só de algumas faces. `material` é o nome de um material do kit e
## `material_res` um recurso do projeto (.tres/.material/.gdshader). Com `faces` (um só bloco) só elas
## mudam e o bloco vira malha editável se ainda não era; sem, o bloco inteiro muda e os materiais
## por face somem. `faces: "limpar"` tira os materiais por face.
func material_aplicar(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	var spec := str(p.get("material_res", ""))
	if spec == "":
		spec = str(p.get("material", ""))
	var limpar: bool = typeof(p.get("faces")) == TYPE_STRING and str(p["faces"]) == "limpar"
	if spec == "" and not limpar:
		return _erro("Informe material ou material_res")
	if CMPastas.eh_arquivo(spec) and not ResourceLoader.exists(spec):
		return _erro("Não achei o recurso " + spec)
	var faces: Array = Array(p["faces"]) if typeof(p.get("faces")) == TYPE_ARRAY else []
	if not faces.is_empty() and ids.size() != 1:
		return _erro("Material por face vale para um bloco só")
	_antes("Material")
	var feitos: Array = []
	for id in ids:
		var b := mapa.achar(id)
		if b.is_empty() or mapa.tipo_de(id) != "blocos":
			continue
		if limpar:
			b.erase("mat_faces")
		elif not faces.is_empty():
			if not b.has("malha"):
				b.erase("modelo")
				b["malha"] = CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), CMFormas.dims_locais(b))
			var nf: int = b["malha"]["f"].size()
			var mf: Dictionary = b["mat_faces"] if typeof(b.get("mat_faces")) == TYPE_DICTIONARY else {}
			for f in faces:
				if int(f) < 0 or int(f) >= nf:
					return _erro("Face inexistente: %s" % f)
				mf[str(int(f))] = spec
			b["mat_faces"] = mf
		else:
			b.erase("mat_faces")
			if CMPastas.eh_arquivo(spec):
				b["material_res"] = spec
			else:
				b["material"] = spec
				b.erase("material_res")
		feitos.append(id)
	_avisar("trocado" if not faces.is_empty() else "alterado", feitos)
	return {"ok": true, "ids": feitos, "material": spec}


func objeto_mover(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	var delta := CMMapa.v3(p.get("delta", [0, 0, 0]))
	if p.has("pos") and ids.size() == 1:
		var o := mapa.achar(ids[0])
		if mapa.tipo_de(ids[0]) == "blocos":
			var a := CMMapa.aabb_bloco(o)
			delta = CMMapa.v3(p["pos"]) - Vector3(a.get_center().x, a.position.y, a.get_center().z)
		elif mapa.tipo_de(ids[0]) == "tracos":
			delta = CMMapa.v3(p["pos"]) - Vector3(float(o["pontos"][0][0]), float(o.get("y", 0.0)), float(o["pontos"][0][1]))
		else:
			delta = CMMapa.v3(p["pos"]) - CMMapa.v3(o.get("pos", [0, 0, 0]))
	_antes("Mover")
	ids = com_filhos(ids)
	_mover_sem_historico(ids, delta)
	_avisar("alterado", ids)
	return {"ok": true, "ids": ids}


## Os tipos que entram num grupo e vão junto com ele (mover, girar, escalar, duplicar, apagar).
const ANINHAVEIS := ["blocos", "tracos", "grupos", "pinceladas", "esculturas"]


## A pincelada vai junto: cada instância muda de lugar (f), gira `rot` em torno de Y e escala por `esc`.
func _pincelada_transformar(o: Dictionary, f: Callable, graus: float, esc: float) -> void:
	var rot := deg_to_rad(graus)
	for inst in o.get("instancias", []):
		var n: Vector3 = f.call(Vector3(inst[0], inst[1], inst[2]))
		inst[0] = n.x
		inst[1] = n.y
		inst[2] = n.z
		if graus != 0.0:
			inst[3] = snappedf(fposmod(float(inst[3]) + graus, 360.0), 0.01)
			var nv := Vector3(inst[5], inst[6], inst[7]).rotated(Vector3.UP, rot).snapped(Vector3.ONE * 0.0001)
			inst[5] = nv.x
			inst[6] = nv.y
			inst[7] = nv.z
		if esc != 1.0:
			inst[4] = snappedf(float(inst[4]) * esc, 0.0001)


## A escultura não tem giro nem escala próprios: o giro e a escala de um grupo vão para os vértices.
func _escultura_transformar(o: Dictionary, graus: float, escala: Vector3) -> void:
	var m := CMEscultura.de_dados(o)
	CMEscultura.transformar(m, Transform3D(Basis(Vector3.UP, deg_to_rad(graus)) * Basis.from_scale(escala), Vector3.ZERO))
	CMEscultura.para_dados(m, o)


func _mover_sem_historico(ids: Array, delta: Vector3) -> void:
	for id in ids:
		var o := mapa.achar(id)
		if o.is_empty():
			continue
		if mapa.tipo_de(id) == "pinceladas":
			_pincelada_transformar(o, func(v: Vector3): return (v + delta).snapped(Vector3.ONE * 0.001), 0.0, 1.0)
		elif mapa.tipo_de(id) == "blocos":
			o["min"] = CMMapa.arr(CMMapa.v3(o["min"]) + delta)
			o["max"] = CMMapa.arr(CMMapa.v3(o["max"]) + delta)
			# Ouvintes presos ao bloco acompanham.
			for ou in mapa.lista("ouvintes"):
				if ou.get("alvo", "") == id and ou.has("pos") and not ids.has(ou["id"]):
					ou["pos"] = CMMapa.arr(CMMapa.v3(ou["pos"]) + delta)
		elif mapa.tipo_de(id) == "tracos":
			for q in o["pontos"]:
				q[0] = float(q[0]) + delta.x
				q[1] = float(q[1]) + delta.z
			o["y"] = float(o.get("y", 0.0)) + delta.y
		elif o.has("pos"):
			o["pos"] = CMMapa.arr(CMMapa.v3(o["pos"]) + delta)


## Caixa que envolve os objetos (pelos dados, sem precisar da vista).
func caixa_de(ids: Array) -> AABB:
	var caixa := AABB()
	var primeiro := true
	ids = com_filhos(ids).filter(func(x): return mapa.tipo_de(x) != "grupos")
	for id in ids:
		var o := mapa.achar(id)
		if o.is_empty():
			continue
		var a: AABB
		match mapa.tipo_de(id):
			"blocos":
				a = CMMapa.aabb_bloco(o)
			"tracos":
				var y := float(o.get("y", 0.0))
				var est := CMTracos.estilo_de(_kit(), str(o.get("estilo", "")))
				a = AABB(Vector3(float(o["pontos"][0][0]), y, float(o["pontos"][0][1])), Vector3.ZERO)
				for q in o["pontos"]:
					a = a.expand(Vector3(float(q[0]), y + float(est.get("altura", 2.0)), float(q[1])))
			"pinceladas":
				a = CMPincel.caixa(o)
			"esculturas":
				var me := CMEscultura.de_dados(o)
				a = CMEscultura.limites(me)
				a.position += CMMapa.v3(o.get("pos", [0, 0, 0]))
			"ativadores":
				var pa := CMMapa.v3(o["pos"])
				if o.get("preset") == "area":
					var t := CMMapa.v3(o.get("tamanho", [2, 2, 2]))
					a = AABB(pa - Vector3(t.x * 0.5, 0, t.z * 0.5), t)
				else:
					a = AABB(pa, Vector3.ZERO)
			_:
				if not o.has("pos"):
					continue
				a = AABB(CMMapa.v3(o["pos"]), Vector3.ZERO)
		caixa = a if primeiro else caixa.merge(a)
		primeiro = false
	return caixa


# --- partes do bloco (modo edição: vértice, aresta, face) ---------------------------

## Canto `i` da caixa: bit 0 = x (0 mín, 1 máx), bit 1 = y, bit 2 = z.
static func canto(a: AABB, i: int) -> Vector3:
	return Vector3(a.end.x if i & 1 else a.position.x, a.end.y if i & 2 else a.position.y, a.end.z if i & 4 else a.position.z)


## A caixa depois de aplicar `t` aos cantos `indices`. O bloco continua uma caixa alinhada:
## cada lado (mín ou máx de cada eixo) vai para a média dos cantos escolhidos que estão nele;
## os lados sem canto escolhido ficam onde estão. Mover um vértice move os 3 lados que se
## encontram nele; uma aresta, 2; uma face, 1.
static func caixa_com_partes(a: AABB, indices: Array, t: Transform3D) -> AABB:
	var mn := a.position
	var mx := a.end
	var tudo := indices.size() >= 8
	for k in 3:
		var tem := [false, false]
		for lado in 2:
			var soma := 0.0
			var n := 0
			for i in indices:
				if ((int(i) >> k) & 1) == lado:
					soma += (t * canto(a, int(i)))[k]
					n += 1
			if n > 0:
				tem[lado] = true
				if lado == 0:
					mn[k] = soma / n
				else:
					mx[k] = soma / n
		# Parte com os dois lados deste eixo (aresta ao longo dele, face de lado): mover nesse
		# eixo levaria a caixa toda junto. Só a escala vale; a translação fica de fora.
		# (Com tudo escolhido, mover a caixa inteira é o que se quer.)
		if tem[0] and tem[1] and not tudo:
			var desvio := ((mn[k] + mx[k]) - (a.position[k] + a.end[k])) * 0.5
			mn[k] -= desvio
			mx[k] -= desvio
	var r := AABB(mn, mx - mn).abs()
	for k in 3:
		if r.size[k] < 0.01:
			r.size[k] = 0.01
	return r


## Move ou escala partes de blocos: partes = {id: [cantos]}, com pivo, delta e escala
## (número ou [x, y, z]), como em objeto_transformar. Um passo só no desfazer.
func bloco_partes(p: Dictionary) -> Dictionary:
	var partes: Dictionary = p.get("partes", {})
	if partes.is_empty():
		return _erro("Informe partes: {id: [cantos 0..7]}")
	var e = p.get("escala", 1.0)
	var esc := Vector3.ONE * float(e) if typeof(e) in [TYPE_INT, TYPE_FLOAT] else CMMapa.v3(e)
	var delta := CMMapa.v3(p.get("delta", [0, 0, 0]))
	var pivo := CMMapa.v3(p.get("pivo", [0, 0, 0]))
	var b := Basis.from_scale(esc)
	var t := Transform3D(b, pivo + delta - b * pivo)
	_antes("Editar partes")
	var feitos: Array = []
	for id in partes:
		var bl := mapa.achar(str(id))
		if bl.is_empty() or mapa.tipo_de(str(id)) != "blocos":
			continue
		var a := CMMapa.aabb_bloco(bl)
		var nova := caixa_com_partes(a, Array(partes[id]), t)
		bl["min"] = CMMapa.arr(nova.position)
		bl["max"] = CMMapa.arr(nova.end)
		for o in mapa.lista("ouvintes"):
			if o.get("alvo", "") == str(id) and o.has("pos"):
				o["pos"] = CMMapa.arr(Vector3(nova.get_center().x, nova.end.y, nova.get_center().z))
		feitos.append(str(id))
	if feitos.is_empty():
		_desfazer.pop_back()
		return _erro("Nenhum bloco nas partes")
	_avisar("alterado", feitos)
	return {"ok": true, "ids": feitos}


## Move, gira (em Y) e escala vários objetos juntos em torno de um pivô:
## p' = pivô + giro(escala · (p − pivô)) + delta. Blocos giram em qualquer ângulo (a caixa guarda o
## retângulo de antes do giro; ver CMFormas.giro_livre).
func objeto_transformar(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	var delta := CMMapa.v3(p.get("delta", [0, 0, 0]))
	var graus := float(p.get("graus", 0.0))
	var e = p.get("escala", [1, 1, 1])
	var escala := Vector3.ONE * float(e) if typeof(e) in [TYPE_INT, TYPE_FLOAT] else CMMapa.v3(e)
	ids = com_filhos(ids)
	var pivo := CMMapa.v3(p["pivo"]) if p.has("pivo") else caixa_de(ids).get_center()
	var tem_bloco := ids.any(func(x): return mapa.tipo_de(x) == "blocos")
	if escala.x == 0 or escala.y == 0 or escala.z == 0:
		return _erro("Escala não pode ser zero")
	# Eixo do giro: o Y do mundo (padrão) ou qualquer outro, no mundo ou no referencial do primeiro bloco
	# (`espaco` "local"). Fora do Y só os blocos giram (viram malha editável e os vértices rodam); traços,
	# pinceladas e esculturas ficam como estão e voltam em `ignorados`.
	var eixo_v := CMMapa.v3(p["eixo"]).normalized() if p.has("eixo") and CMMapa.v3(p["eixo"]).length() > 0.0001 else Vector3.UP
	if str(p.get("espaco", "global")) == "local":
		for x in ids:
			if mapa.tipo_de(x) == "blocos":
				eixo_v = (Basis(Vector3.UP, deg_to_rad(CMFormas.giro_graus(mapa.achar(x)))) * eixo_v).normalized()
				break
	var giro3d := graus != 0.0 and absf(eixo_v.dot(Vector3.UP)) < 0.9999
	if not giro3d and eixo_v.y < 0.0:
		graus = -graus   # o eixo -Y é o Y girando ao contrário
	var rot := deg_to_rad(graus)
	var base3 := Basis(eixo_v, rot)
	# Escala nos eixos do bloco (`escala_local` + `base_y`): as posições também se afastam do pivô por eles.
	var fr := Basis(Vector3.UP, deg_to_rad(float(p.get("base_y", 0.0)))) if bool(p.get("escala_local", false)) else Basis.IDENTITY
	var escalar := func(v: Vector3) -> Vector3:
		return fr * ((fr.inverse() * v) * escala)
	var f := func(v: Vector3) -> Vector3:
		if not fr.is_equal_approx(Basis.IDENTITY) and not giro3d:
			return (pivo + (escalar.call(v - pivo) as Vector3).rotated(Vector3.UP, rot) + delta).snapped(Vector3.ONE * 0.001)
		if giro3d:
			return (pivo + base3 * ((v - pivo) * escala) + delta).snapped(Vector3.ONE * 0.001)
		return (pivo + ((v - pivo) * escala).rotated(Vector3.UP, rot) + delta).snapped(Vector3.ONE * 0.001)
	_antes("Transformar")
	var mudou: Array = ids.duplicate()
	var convertidos: Array = []
	var ignorados: Array = []
	for id in ids:
		var o := mapa.achar(id)
		if o.is_empty():
			continue
		if giro3d and mapa.tipo_de(id) in ["tracos", "pinceladas", "esculturas"]:
			ignorados.append(id)
			continue
		match mapa.tipo_de(id):
			"blocos":
				if giro3d:
					# O plano do espelho acompanha o bloco só no giro em pé: tombar a peça aplica o espelho antes.
					CMEspelho.aplicar(o)
					if not o.has("malha"):
						o.erase("modelo")
						o["malha"] = CMMalha.de_forma(str(o.get("forma", "caixa")), int(o.get("degraus", 0)), CMFormas.dims_locais(o))
						convertidos.append(id)
					var todos: Array = range(o["malha"]["v"].size())
					var nova := _malha_transformada(o, o["malha"], todos, {"eixo": CMMapa.arr(eixo_v), "graus": graus,
						"pivo": CMMapa.arr(pivo), "delta": CMMapa.arr(delta), "escala": CMMapa.arr(escala)})
					_malha_aplicar(id, nova)
					for ou in mapa.lista("ouvintes"):
						if ou.get("alvo", "") == id and ou.has("pos") and not ids.has(ou["id"]):
							ou["pos"] = CMMapa.arr(f.call(CMMapa.v3(ou["pos"])))
							mudou.append(ou["id"])
					continue
				var a := CMMapa.aabb_bloco(o)
				# Escala nos eixos do mundo e giro de qualquer ângulo: guarda as dimensões do bloco
				# conforme o novo quadrante (ver CMFormas.dims_locais).
				var local := CMFormas.dims_locais(o)
				var esc_local := Vector3(escala.z, escala.y, escala.x) if CMFormas.quadrante_impar(o) and not bool(p.get("escala_local", false)) else escala
				local = (local * esc_local).abs()
				if graus != 0:
					o["giro"] = CMFormas.giro_guardar(CMFormas.giro_graus(o) + graus)
				if not escala.is_equal_approx(Vector3.ONE):
					_modelo_estica(o)
				var t := Vector3(local.z, local.y, local.x) if CMFormas.quadrante_impar(o) else local
				var c: Vector3 = f.call(a.get_center())
				o["min"] = CMMapa.arr((c - t * 0.5).snapped(Vector3.ONE * 0.001))
				o["max"] = CMMapa.arr((c + t * 0.5).snapped(Vector3.ONE * 0.001))
				for ou in mapa.lista("ouvintes"):
					if ou.get("alvo", "") == id and ou.has("pos") and not ids.has(ou["id"]):
						ou["pos"] = CMMapa.arr(f.call(CMMapa.v3(ou["pos"])))
						mudou.append(ou["id"])
			"tracos":
				var y := float(o.get("y", 0.0))
				for q in o["pontos"]:
					var n: Vector3 = f.call(Vector3(float(q[0]), y, float(q[1])))
					q[0] = n.x
					q[1] = n.z
				o["y"] = snappedf(pivo.y + (y - pivo.y) * escala.y + delta.y, 0.001)
			"pinceladas":
				_pincelada_transformar(o, f, graus, (escala.x + escala.z) * 0.5)
			"esculturas":
				if graus != 0.0 or escala != Vector3.ONE:
					_escultura_transformar(o, graus, escala)
				o["pos"] = CMMapa.arr(f.call(CMMapa.v3(o.get("pos", [0, 0, 0]))))
			"ativadores":
				o["pos"] = CMMapa.arr(f.call(CMMapa.v3(o["pos"])))
				if o.get("preset") == "area":
					var t := CMMapa.v3(o.get("tamanho", [2, 2, 2])) * escala.abs()
					if graus != 0 and absi(int(round(graus / 90.0))) % 2 == 1 and is_zero_approx(fmod(graus, 90.0)):
						t = Vector3(t.z, t.y, t.x)
					o["tamanho"] = CMMapa.arr(t)
				elif graus != 0:
					o["normal"] = CMMapa.arr(CMMapa.v3(o.get("normal", [0, 0, 1])).rotated(Vector3.UP, rot).snapped(Vector3.ONE * 0.001))
			_:
				if o.has("pos"):
					o["pos"] = CMMapa.arr(f.call(CMMapa.v3(o["pos"])))
	if not convertidos.is_empty():
		_avisar("trocado", convertidos)
	_avisar("alterado", mudou)
	return {"ok": true, "ids": ids, "convertidos": convertidos, "ignorados": ignorados}


func objeto_girar(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	var graus := int(p.get("graus", 90))
	if graus % 90 != 0:
		return _erro("Use múltiplos de 90 graus")
	_antes("Girar")
	for id in ids:
		var o := mapa.achar(id)
		match mapa.tipo_de(id):
			"blocos":
				o["giro"] = CMFormas.giro_guardar(CMFormas.giro_graus(o) + graus)
				if abs(graus) % 180 == 90:
					var a := CMMapa.aabb_bloco(o)
					var c := a.get_center()
					var t := Vector3(a.size.z, a.size.y, a.size.x)
					o["min"] = CMMapa.arr(Vector3(c.x - t.x * 0.5, a.position.y, c.z - t.z * 0.5))
					o["max"] = CMMapa.arr(Vector3(c.x + t.x * 0.5, a.end.y, c.z + t.z * 0.5))
				if typeof(o.get("modelo")) == TYPE_DICTIONARY:
					pass
			"tracos":
				var c := Vector2.ZERO
				for q in o["pontos"]:
					c += Vector2(float(q[0]), float(q[1]))
				c /= o["pontos"].size()
				c = c.snapped(Vector2.ONE * mapa.grade_passo() * 0.5)
				for q in o["pontos"]:
					var v := (Vector2(float(q[0]), float(q[1])) - c).rotated(-deg_to_rad(graus))
					q[0] = snappedf(c.x + v.x, 0.001)
					q[1] = snappedf(c.y + v.y, 0.001)
			"pinceladas":
				var c0 := CMPincel.caixa(o).get_center()
				_pincelada_transformar(o, func(v: Vector3): return (c0 + (v - c0).rotated(Vector3.UP, deg_to_rad(graus))).snapped(Vector3.ONE * 0.001), float(graus), 1.0)
			"esculturas":
				_escultura_transformar(o, float(graus), Vector3.ONE)
			"ativadores":
				if o.get("preset") == "area":
					o["giro"] = (int(o.get("giro", 0)) + graus) % 360
				else:
					var n := CMMapa.v3(o.get("normal", [0, 0, 1])).rotated(Vector3.UP, deg_to_rad(graus))
					o["normal"] = CMMapa.arr(n)
	_avisar("alterado", ids)
	return {"ok": true, "ids": ids}


## Esconde (ou mostra, com esconder=false) objetos no editor. Fica no mapa (`escondidos`),
## entra no desfazer e não muda o jogo: a cena exportada mostra tudo.
## Sem ids e com esconder=false, mostra tudo.
func esconder(p: Dictionary) -> Dictionary:
	var esc := bool(p.get("esconder", true))
	var atual: Array = Array(mapa.dados.get("escondidos", [])).duplicate()
	var ids: Array = com_filhos(Array(p.get("ids", [])).map(func(x): return str(x)))
	if ids.is_empty() and not esc:
		ids = atual.duplicate()
	var mudou_ids: Array = []
	for id in ids:
		id = str(id)
		if mapa.tipo_de(id) == "":
			continue
		if esc and not atual.has(id):
			mudou_ids.append(id)
		elif not esc and atual.has(id):
			mudou_ids.append(id)
	if mudou_ids.is_empty():
		return {"ok": true, "ids": []}
	_antes("Esconder" if esc else "Mostrar")
	for id in mudou_ids:
		if esc:
			atual.append(id)
		else:
			atual.erase(id)
	if atual.is_empty():
		mapa.dados.erase("escondidos")
	else:
		mapa.dados["escondidos"] = atual
	_avisar("escondido" if esc else "mostrado", mudou_ids)
	return {"ok": true, "ids": mudou_ids}


func objeto_apagar(p: Dictionary) -> Dictionary:
	var ids := _ids(p)
	if ids.is_empty():
		return _erro("Informe id ou ids")
	_antes("Apagar")
	var removidos: Array = []
	var mudou_pai: Array = []
	for id in ids:
		var avo := str(mapa.achar(id).get("pai", ""))
		if mapa.remover(id):
			removidos.append(id)
			# Filhos de quem saiu sobem um nível (vão para o pai dele).
			for f in filhos_de(id):
				if ids.has(f):
					continue
				var o := mapa.achar(f)
				if avo == "" or ids.has(avo):
					o.erase("pai")
				else:
					o["pai"] = avo
				mudou_pai.append(f)
	# Limpa o que ficou pendurado.
	var mudou_algo := true
	while mudou_algo:
		mudou_algo = false
		for o in mapa.lista("ouvintes").duplicate():
			if o.get("alvo", "") != "" and mapa.tipo_de(o["alvo"]) == "":
				mapa.remover(o["id"])
				removidos.append(o["id"])
				mudou_algo = true
		for a in mapa.lista("ativadores").duplicate():
			if a.get("dono", "") != "" and mapa.tipo_de(a["dono"]) == "":
				mapa.remover(a["id"])
				removidos.append(a["id"])
				mudou_algo = true
		for l in mapa.lista("ligacoes").duplicate():
			if mapa.tipo_de(l.get("de", "")) == "" or mapa.tipo_de(l.get("para", "")) == "":
				mapa.remover(l["id"])
				removidos.append(l["id"])
				mudou_algo = true
	_avisar("removido", removidos)
	if not mudou_pai.is_empty():
		_avisar("alterado", mudou_pai)
	return {"ok": true, "removidos": removidos}


func objeto_duplicar(p: Dictionary) -> Dictionary:
	var ids := com_filhos(_ids(p))
	for id in ids.duplicate():
		for c in _componentes_de(id):
			if not ids.has(c):
				ids.append(c)
	var delta := CMMapa.v3(p.get("delta", [mapa.grade_passo(), 0, 0]))
	_antes("Duplicar")
	var novos: Array = []
	var mapa_ids := {}
	for id in ids:
		var tipo := mapa.tipo_de(id)
		if tipo == "" or tipo == "ligacoes":
			continue
		var o: Dictionary = mapa.achar(id).duplicate(true)
		o["id"] = mapa.novo_id(tipo.substr(0, 1))
		mapa_ids[id] = o["id"]
		mapa.lista(tipo).append(o)
		novos.append(o["id"])
	for id in novos:
		var o := mapa.achar(id)
		if o.has("alvo") and mapa_ids.has(o["alvo"]):
			o["alvo"] = mapa_ids[o["alvo"]]
		if o.has("dono") and mapa_ids.has(o["dono"]):
			o["dono"] = mapa_ids[o["dono"]]
		if o.has("pai") and mapa_ids.has(o["pai"]):
			o["pai"] = mapa_ids[o["pai"]]
	# Ligações entre objetos duplicados também são copiadas.
	for l in mapa.lista("ligacoes").duplicate():
		if mapa_ids.has(l["de"]) and mapa_ids.has(l["para"]):
			var nl: Dictionary = l.duplicate(true)
			nl["id"] = mapa.novo_id("l")
			nl["de"] = mapa_ids[l["de"]]
			nl["para"] = mapa_ids[l["para"]]
			mapa.lista("ligacoes").append(nl)
			novos.append(nl["id"])
	_mover_sem_historico(novos, delta)
	_avisar("criado", novos)
	return {"ok": true, "ids": novos}


# --- hierarquia (explorador) ---------------------------------------------------------

## Filhos diretos de `id` (blocos, traços e grupos com "pai" = id).
func filhos_de(id: String) -> Array:
	var r: Array = []
	for lista in ["grupos", "blocos", "tracos", "pinceladas", "esculturas"]:
		for o in mapa.lista(lista):
			if str(o.get("pai", "")) == id:
				r.append(o["id"])
	return r


## Os ids e todos os descendentes deles, sem repetir, na ordem.
func com_filhos(ids: Array) -> Array:
	var r: Array = []
	var fila: Array = ids.duplicate()
	while not fila.is_empty():
		var id := str(fila.pop_front())
		if r.has(id):
			continue
		r.append(id)
		fila.append_array(filhos_de(id))
	return r


## Põe os ids dentro de `pai` (bloco, traço ou grupo); pai "" tira de dentro.
## Recusa pôr algo dentro de si mesmo ou de um descendente.
func aninhar(p: Dictionary) -> Dictionary:
	var ids := _ids(p).filter(func(x): return mapa.tipo_de(x) in ANINHAVEIS)
	var pai := str(p.get("pai", ""))
	if ids.is_empty():
		return _erro("Informe ids de blocos, traços, grupos, props ou terrenos")
	if pai != "":
		if not (mapa.tipo_de(pai) in ["blocos", "tracos", "grupos"]):   # só estes têm filhos nos pais
			return _erro("Pai não encontrado: %s" % pai)
		for id in ids:
			if com_filhos([id]).has(pai):
				return _erro("Não dá para pôr %s dentro de si mesmo" % id)
	var mudar := ids.filter(func(x): return str(mapa.achar(x).get("pai", "")) != pai)
	if mudar.is_empty():
		return {"ok": true, "ids": []}
	_antes("Aninhar" if pai != "" else "Tirar do grupo")
	for id in mudar:
		if pai == "":
			mapa.achar(id).erase("pai")
		else:
			mapa.achar(id)["pai"] = pai
	_avisar("alterado", mudar)
	return {"ok": true, "ids": mudar}


## Cria um grupo com os ids dentro (no lugar onde o primeiro estava). Um passo só no desfazer.
func agrupar(p: Dictionary) -> Dictionary:
	var ids := _ids(p).filter(func(x): return mapa.tipo_de(x) in ANINHAVEIS)
	if ids.is_empty():
		return _erro("Escolha blocos, traços, grupos, props ou terrenos para agrupar")
	_antes("Agrupar")
	var g := {"id": mapa.novo_id("g"), "etiqueta": str(p.get("nome", "Grupo"))}
	var pai0 := str(mapa.achar(ids[0]).get("pai", ""))
	if pai0 != "" and not ids.has(pai0):
		g["pai"] = pai0
	mapa.lista("grupos").append(g)
	for id in ids:
		# Quem já está dentro de outro escolhido continua onde está.
		if ids.has(str(mapa.achar(id).get("pai", ""))):
			continue
		mapa.achar(id)["pai"] = g["id"]
	_avisar("criado", [g["id"]])
	_avisar("alterado", ids)
	return {"ok": true, "id": g["id"]}


## Desfaz grupos: os filhos sobem para o pai do grupo e o grupo some.
func desagrupar(p: Dictionary) -> Dictionary:
	var ids := _ids(p).filter(func(x): return mapa.tipo_de(x) == "grupos")
	if ids.is_empty():
		return _erro("Escolha um grupo")
	_antes("Desagrupar")
	var soltos: Array = []
	for g in ids:
		var avo := str(mapa.achar(g).get("pai", ""))
		for f in filhos_de(g):
			if avo == "":
				mapa.achar(f).erase("pai")
			else:
				mapa.achar(f)["pai"] = avo
			soltos.append(f)
		mapa.remover(g)
	_avisar("removido", ids)
	_avisar("alterado", soltos)
	return {"ok": true, "ids": soltos}


# --- presets (pedaços de mapa reaproveitáveis) ---------------------------------------

## Copia os objetos (com os ouvintes presos a eles e as ligações entre eles) como um preset,
## com a origem no centro da base do grupo. Não muda o mapa.
func fragmento_de(p: Dictionary) -> Dictionary:
	# Grupo leva tudo o que tem dentro (blocos, malhas, traços, props, terrenos e subgrupos).
	var ids := com_filhos(_ids(p))
	for id in ids.duplicate():
		for comp in _componentes_de(id):
			if not ids.has(comp):
				ids.append(comp)
	var c := caixa_de(ids)
	var origem := Vector3(c.get_center().x, c.position.y, c.get_center().z).snapped(Vector3.ONE * mapa.grade_passo())
	var copia := CMComandos.new(CMMapa.novo())
	copia.mapa.dados["kit"] = mapa.dados.get("kit", "")
	for id in ids:
		var tipo := mapa.tipo_de(id)
		if tipo in ["", "ligacoes"]:
			continue
		var o: Dictionary = mapa.achar(id).duplicate(true)
		if o.has("pai") and not ids.has(str(o["pai"])):
			o.erase("pai")   # o pai ficou de fora do preset
		copia.mapa.lista(tipo).append(o)
	for l in mapa.lista("ligacoes"):
		if ids.has(l["de"]) and ids.has(l["para"]):
			copia.mapa.lista("ligacoes").append(l.duplicate(true))
	var todos: Array = []
	for lista in ORDEM_FRAGMENTO:
		for o in copia.mapa.lista(lista):
			todos.append(o["id"])
	copia._mover_sem_historico(todos, -origem)
	var f := {"nome": str(p.get("nome", "Preset")), "kit": str(mapa.dados.get("kit", ""))}
	for lista in CMMapa.LISTAS:
		if not copia.mapa.lista(lista).is_empty():
			f[lista] = copia.mapa.lista(lista)
	return {"ok": true, "fragmento": f}


const ORDEM_FRAGMENTO := ["grupos", "blocos", "tracos", "pinceladas", "esculturas", "ativadores", "ouvintes"]


## Põe um preset no mapa em `pos` (centro da base), com ids novos. Um passo só no desfazer.
## Devolve `ids` (tudo o que entrou) e `raizes` (o que não está dentro de outro item do preset).
## `fragmento` é o dicionário ou o caminho de um .preset.json.
func fragmento_inserir(p: Dictionary) -> Dictionary:
	var f = p.get("fragmento", {})
	if typeof(f) == TYPE_STRING:
		var texto := FileAccess.get_file_as_string(f)
		f = JSON.parse_string(texto) if texto != "" else null
	if typeof(f) != TYPE_DICTIONARY:
		return _erro("Preset inválido: %s" % p.get("fragmento", ""))
	var pos := CMMapa.v3(p.get("pos", [0, 0, 0]))
	_antes("Inserir %s" % f.get("nome", "preset"))
	var novos: Array = []
	var trocar := {}
	for lista in ORDEM_FRAGMENTO:
		for o in f.get(lista, []):
			var n: Dictionary = o.duplicate(true)
			n["id"] = mapa.novo_id(lista.substr(0, 1))
			trocar[str(o["id"])] = n["id"]
			mapa.lista(lista).append(n)
			novos.append(n["id"])
	for id in novos:
		var o := mapa.achar(id)
		if o.has("alvo") and trocar.has(str(o["alvo"])):
			o["alvo"] = trocar[str(o["alvo"])]
		if o.has("dono") and trocar.has(str(o["dono"])):
			o["dono"] = trocar[str(o["dono"])]
		if o.has("pai"):
			if trocar.has(str(o["pai"])):
				o["pai"] = trocar[str(o["pai"])]
			else:
				o.erase("pai")
	var raizes: Array = novos.filter(func(x): return not mapa.achar(x).has("pai"))
	_mover_sem_historico(novos.duplicate(), pos)
	for l in f.get("ligacoes", []):
		if trocar.has(str(l["de"])) and trocar.has(str(l["para"])):
			var nl: Dictionary = l.duplicate(true)
			nl["id"] = mapa.novo_id("l")
			nl["de"] = trocar[str(l["de"])]
			nl["para"] = trocar[str(l["para"])]
			mapa.lista("ligacoes").append(nl)
			novos.append(nl["id"])
	_avisar("criado", novos)
	return {"ok": true, "ids": novos, "raizes": raizes}


## Bloco de uma forma primitiva com tamanho padrão, com a base centrada em `pos`.
func primitivo_colocar(p: Dictionary) -> Dictionary:
	var forma := str(p.get("forma", "caixa"))
	if not forma in CMFormas.FORMAS:
		return _erro("Forma desconhecida: %s" % forma)
	var t := CMMapa.v3(p.get("tamanho", CMFormas.TAMANHO_PADRAO.get(forma, [2, 2, 2])))
	var base := CMMapa.v3(p.get("pos", [0, 0, 0]))
	var mn := base - Vector3(t.x * 0.5, 0, t.z * 0.5)
	return bloco_criar({"forma": forma, "min": CMMapa.arr(mn), "max": CMMapa.arr(mn + t), "material": p.get("material", "cinza")})


# --- traços (muros, cercas e paredes que se adaptam) -------------------------------

func _kit() -> CMKit:
	return CMKit.carregar(str(mapa.dados.get("kit", "")))


static func _pontos_xz(lista) -> Array:
	var r: Array = []
	for q in lista:
		if q.size() >= 3:
			r.append([float(q[0]), float(q[2])])
		else:
			r.append([float(q[0]), float(q[1])])
	return r


## pontos: [[x, z], ...] (ou [x, y, z]). estilo: um dos estilos do kit. fechado: liga o último ao primeiro.
func traco_criar(p: Dictionary) -> Dictionary:
	var pts := _pontos_xz(p.get("pontos", []))
	if pts.size() < 2:
		return _erro("Um traço precisa de pelo menos 2 pontos")
	var estilos := CMTracos.estilos(_kit())
	var estilo := str(p.get("estilo", estilos.keys()[0]))
	if not estilos.has(estilo):
		return _erro("Estilo desconhecido: %s (use %s)" % [estilo, ", ".join(estilos.keys())])
	_antes("Criar traço")
	var t := {"id": mapa.novo_id("t"), "estilo": estilo, "pontos": pts, "y": float(p.get("y", 0.0)),
		"fechado": bool(p.get("fechado", false)), "semente": int(p.get("semente", 0)), "aberturas": []}
	for ab in p.get("aberturas", []):
		t["aberturas"].append(ab)
	mapa.lista("tracos").append(t)
	_avisar("criado", [t["id"]])
	return {"ok": true, "id": t["id"], "pecas": CMTracos.pecas(mapa.dados, _kit()).get(t["id"], []).size()}


func traco_editar(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var t := mapa.achar(id)
	if t.is_empty() or mapa.tipo_de(id) != "tracos":
		return _erro("Traço não encontrado: %s" % id)
	if p.has("estilo") and not CMTracos.estilos(_kit()).has(str(p["estilo"])):
		return _erro("Estilo desconhecido: %s" % p["estilo"])
	_antes_juntando("Editar traço", p)
	for k in ["estilo", "y", "fechado", "semente"]:
		if p.has(k):
			t[k] = p[k]
	if p.has("pontos"):
		t["pontos"] = _pontos_xz(p["pontos"])
	if p.has("aberturas"):
		t["aberturas"] = p["aberturas"]
	_avisar("alterado", [id])
	return {"ok": true, "id": id}


## Move um ponto (indice) para pos [x, z]; outros traços com ponto no mesmo lugar acompanham se `junto`.
func traco_ponto_mover(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var t := mapa.achar(id)
	var i := int(p.get("indice", -1))
	if t.is_empty() or i < 0 or i >= t["pontos"].size():
		return _erro("Ponto não encontrado")
	var novo: Array = _pontos_xz([p.get("pos", [0, 0])])[0]
	_antes_juntando("Mover ponto", p)
	var velho := Vector2(float(t["pontos"][i][0]), float(t["pontos"][i][1]))
	t["pontos"][i] = novo
	var ids := [id]
	if p.get("junto", true):
		for o in mapa.lista("tracos"):
			if o["id"] == id:
				continue
			for k in o["pontos"].size():
				if Vector2(float(o["pontos"][k][0]), float(o["pontos"][k][1])).distance_to(velho) < CMTracos.TOLERANCIA:
					o["pontos"][k] = novo.duplicate()
					ids.append(o["id"])
	_avisar("alterado", ids)
	return {"ok": true, "ids": ids}


## Põe um ponto novo no meio do segmento (pos opcional; padrão: o meio).
func traco_ponto_inserir(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var t := mapa.achar(id)
	var seg := int(p.get("segmento", -1))
	var pts: Array = t.get("pontos", [])
	if t.is_empty() or seg < 0 or seg >= pts.size():
		return _erro("Segmento não encontrado")
	var a: Array = pts[seg]
	var b: Array = pts[(seg + 1) % pts.size()]
	var pos: Array = _pontos_xz([p["pos"]])[0] if p.has("pos") else [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5]
	_antes("Inserir ponto")
	pts.insert(seg + 1, pos)
	# Onde o trecho partiu (0..1): aberturas dele ficam na metade em que estavam, no mesmo lugar.
	var va := Vector2(a[0], a[1])
	var vb := Vector2(b[0], b[1])
	var u := clampf(Geometry2D.get_closest_point_to_segment(Vector2(pos[0], pos[1]), va, vb).distance_to(va) / maxf(va.distance_to(vb), 0.0001), 0.0001, 0.9999)
	# Aberturas dos segmentos seguintes andam um índice.
	for ab in t.get("aberturas", []):
		var s := int(ab.get("segmento", 0))
		if s > seg:
			ab["segmento"] = s + 1
		elif s == seg:
			var tt := float(ab.get("t", 0.5))
			if tt < u:
				ab["t"] = snappedf(tt / u, 0.0001)
			else:
				ab["segmento"] = s + 1
				ab["t"] = snappedf((tt - u) / (1.0 - u), 0.0001)
	# Partes: pontos depois do novo andam um; o trecho partido vale para as duas metades.
	_partes_remapear(t, func(i): return i + 1 if i > seg else i, func(s): return [s + 1] if s > seg else ([s, s + 1] if s == seg else [s]))
	_avisar("alterado", [id])
	return {"ok": true, "indice": seg + 1}


## Renomeia as chaves de `partes` quando os pontos mudam. f_ponto(i) -> novo índice ou -1;
## f_trecho(s) -> lista de novos índices (vazia apaga).
func _partes_remapear(t: Dictionary, f_ponto: Callable, f_trecho: Callable) -> void:
	if not t.has("partes"):
		return
	var novo := {}
	for k in t["partes"]:
		var n := int(str(k).substr(1))
		if str(k).begins_with("p"):
			var j: int = f_ponto.call(n)
			if j >= 0:
				novo["p%d" % j] = t["partes"][k]
		else:
			for j in f_trecho.call(n):
				novo["s%d" % j] = t["partes"][k].duplicate()
	if novo.is_empty():
		t.erase("partes")
	else:
		t["partes"] = novo


func traco_ponto_apagar(p: Dictionary) -> Dictionary:
	var id := str(p.get("id", ""))
	var t := mapa.achar(id)
	var i := int(p.get("indice", -1))
	if t.is_empty() or i < 0 or i >= t["pontos"].size():
		return _erro("Ponto não encontrado")
	if t["pontos"].size() <= 2:
		return objeto_apagar({"ids": [id]})
	_antes("Apagar ponto")
	t["pontos"].remove_at(i)
	var abs_novas: Array = []
	var indices := {}   # índice antigo da abertura -> novo
	var lista_ab: Array = t.get("aberturas", [])
	for k in lista_ab.size():
		var ab: Dictionary = lista_ab[k]
		var s := int(ab.get("segmento", 0))
		if s == i or s == i - 1:
			continue
		if s > i:
			ab["segmento"] = s - 1
		indices[k] = abs_novas.size()
		abs_novas.append(ab)
	t["aberturas"] = abs_novas
	# Ouvintes de portões: os das aberturas que sumiram saem junto; os outros seguem o novo índice.
	var removidos: Array = []
	for o in mapa.lista("ouvintes").duplicate():
		if o.get("preset", "") == "portao" and o.get("alvo", "") == id:
			var k := int(o.get("params", {}).get("abertura", -1))
			if indices.has(k):
				o["params"]["abertura"] = indices[k]
			else:
				removidos.append(o["id"])
				mapa.remover(o["id"])
				for l in mapa.lista("ligacoes").duplicate():
					if l.get("para", "") == o["id"]:
						mapa.remover(l["id"])
	if not removidos.is_empty():
		_avisar("removido", removidos)
	_partes_remapear(t, func(j): return -1 if j == i else (j - 1 if j > i else j), func(s): return [] if s == i or s == i - 1 else ([s - 1] if s > i else [s]))
	if t["pontos"].size() < 3:
		t["fechado"] = false
	_avisar("alterado", [id])
	return {"ok": true}


## Abertura num traço: segmento + t (0..1 ao longo dele), ou pos [x, z] (acha o ponto mais perto).
func abertura_criar(p: Dictionary) -> Dictionary:
	var id := str(p.get("traco", p.get("id", "")))
	var t := mapa.achar(id)
	if t.is_empty() or mapa.tipo_de(id) != "tracos":
		return _erro("Traço não encontrado: %s" % id)
	var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
	var tipo := str(p.get("tipo", ""))
	var tipos: Dictionary = est.get("aberturas", {})
	if not tipos.has(tipo):
		return _erro("Abertura desconhecida para %s: %s (use %s)" % [t.get("estilo"), tipo, ", ".join(tipos.keys())])
	var seg := int(p.get("segmento", -1))
	var tt := float(p.get("t", 0.5))
	if p.has("pos"):
		var q: Array = _pontos_xz([p["pos"]])[0]
		var perto := CMTracos.mais_perto(t, Vector2(q[0], q[1]))
		seg = perto["segmento"]
		tt = perto["t"]
	if seg < 0 or seg >= t["pontos"].size():
		return _erro("Informe segmento e t, ou pos")
	_antes("Abertura")
	var ab := {"segmento": seg, "t": snappedf(clampf(tt, 0.0, 1.0), 0.001), "tipo": tipo}
	if p.has("largura"):
		ab["largura"] = float(p["largura"])
	t["aberturas"].append(ab)
	_avisar("alterado", [id])
	return {"ok": true, "id": id, "indice": t["aberturas"].size() - 1}


func abertura_apagar(p: Dictionary) -> Dictionary:
	var id := str(p.get("traco", p.get("id", "")))
	var t := mapa.achar(id)
	var i := int(p.get("indice", -1))
	if t.is_empty() or i < 0 or i >= t.get("aberturas", []).size():
		return _erro("Abertura não encontrada")
	_antes("Apagar abertura")
	t["aberturas"].remove_at(i)
	# O ouvinte do portão apagado some com as ligações; os das aberturas seguintes descem um índice.
	var removidos: Array = []
	for o in mapa.lista("ouvintes").duplicate():
		if o.get("preset", "") != "portao" or o.get("alvo", "") != id:
			continue
		var k := int(o.get("params", {}).get("abertura", -1))
		if k == i:
			removidos.append(o["id"])
			mapa.remover(o["id"])
			for l in mapa.lista("ligacoes").duplicate():
				if l.get("para", "") == o["id"]:
					mapa.remover(l["id"])
		elif k > i:
			o["params"]["abertura"] = k - 1
	if not removidos.is_empty():
		_avisar("removido", removidos)
	_avisar("alterado", [id])
	return {"ok": true}


## Sobrescreve uma parte do traço: "p<i>" (o ponto i: pilar, torre) ou "s<i>" (o trecho i).
## preset (dos presets do estilo; "" volta ao do estilo), altura/largura/espessura
## (multiplicadores do tamanho do estilo), sortear (outra variação), limpar (tira tudo).
func traco_parte_editar(p: Dictionary) -> Dictionary:
	var id := str(p.get("traco", p.get("id", "")))
	var t := mapa.achar(id)
	if mapa.tipo_de(id) != "tracos":
		return _erro("Traço não encontrado: %s" % id)
	var chave := str(p.get("parte", ""))
	var n := int(chave.substr(1)) if chave.length() > 1 and chave.substr(1).is_valid_int() else -1
	var pts := CMTracos.pontos(t)
	var max_s := pts.size() if t.get("fechado", false) else pts.size() - 1
	if not (chave.begins_with("p") and n >= 0 and n < pts.size()) and not (chave.begins_with("s") and n >= 0 and n < max_s):
		return _erro("Parte inválida: %s (use p<ponto> ou s<trecho>)" % chave)
	var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
	var partes: Dictionary = t.get("partes", {}).duplicate(true)
	var o: Dictionary = {} if p.get("limpar", false) else partes.get(chave, {}).duplicate()
	if p.has("preset"):
		var pr := str(p["preset"])
		if pr != "" and not CMTracos.presets_parte(est, "no" if chave.begins_with("p") else "trecho").has(pr):
			return _erro("Preset desconhecido: %s" % pr)
		if pr == "":
			o.erase("preset")
		else:
			o["preset"] = pr
	for k in ["altura", "largura", "espessura"]:
		if p.has(k):
			o[k] = snappedf(clampf(float(p[k]), 0.05, 20.0), 0.001)
			if is_equal_approx(o[k], 1.0):
				o.erase(k)
	if p.get("sortear", false):
		o["sorteio"] = int(o.get("sorteio", 0)) + 1 + (int(Time.get_ticks_usec()) % 97 if p.get("aleatorio", false) else 0)
	if o.is_empty():
		partes.erase(chave)
	else:
		partes[chave] = o
	if partes == t.get("partes", {}):
		return {"ok": true}
	_antes_juntando("Parte do traço", p)
	if partes.is_empty():
		t.erase("partes")
	else:
		t["partes"] = partes
	_avisar("alterado", [id])
	return {"ok": true}


## Muda uma abertura: posição ao longo do traço (segmento + t, ou pos [x, z]), aberta ou
## fechada, tipo ou largura. Não deixa uma abertura passar por cima de outra no mesmo trecho.
func abertura_editar(p: Dictionary) -> Dictionary:
	var id := str(p.get("traco", p.get("id", "")))
	var t := mapa.achar(id)
	var i := int(p.get("indice", -1))
	if t.is_empty() or i < 0 or i >= t.get("aberturas", []).size():
		return _erro("Abertura não encontrada")
	var ab: Dictionary = t["aberturas"][i].duplicate()
	var est := CMTracos.estilo_de(_kit(), str(t.get("estilo", "")))
	if p.has("pos"):
		var q: Array = _pontos_xz([p["pos"]])[0]
		var perto := CMTracos.mais_perto(t, Vector2(q[0], q[1]))
		ab["segmento"] = int(perto["segmento"])
		ab["t"] = snappedf(clampf(float(perto["t"]), 0.0, 1.0), 0.001)
	if p.has("segmento"):
		ab["segmento"] = int(p["segmento"])
	if p.has("t"):
		ab["t"] = snappedf(clampf(float(p["t"]), 0.0, 1.0), 0.001)
	if p.has("aberto"):
		ab["aberto"] = bool(p["aberto"])
	if p.has("tipo"):
		if not est.get("aberturas", {}).has(str(p["tipo"])):
			return _erro("Abertura desconhecida: %s" % p["tipo"])
		ab["tipo"] = str(p["tipo"])
	if p.has("largura"):
		ab["largura"] = snappedf(maxf(0.3, float(p["largura"])), 0.01)
	if p.has("altura"):
		ab["altura"] = snappedf(maxf(0.3, float(p["altura"])), 0.01)
	if abertura_sobrepoe(t, ab, i, est):
		return _erro("Ali já tem outra abertura")
	if ab == t["aberturas"][i]:
		return {"ok": true}
	_antes_juntando("Abertura", p)
	t["aberturas"][i] = ab
	_avisar("alterado", [id])
	return {"ok": true}


## A abertura `ab` (índice `i`, ignorado na comparação) cobre outra do mesmo trecho?
func abertura_sobrepoe(t: Dictionary, ab: Dictionary, i: int, est: Dictionary) -> bool:
	var pts := CMTracos.pontos(t)
	var seg := int(ab.get("segmento", 0))
	if seg < 0 or seg >= pts.size():
		return true
	var l: float = pts[seg].distance_to(pts[(seg + 1) % pts.size()])
	var larg := func(x: Dictionary) -> float:
		return float(x.get("largura", est.get("aberturas", {}).get(str(x.get("tipo", "")), {}).get("largura", 1.5)))
	var c := float(ab.get("t", 0.5)) * l
	var w: float = larg.call(ab)
	for j in t.get("aberturas", []).size():
		if j == i:
			continue
		var o: Dictionary = t["aberturas"][j]
		if int(o.get("segmento", -1)) != seg:
			continue
		var co := float(o.get("t", 0.5)) * l
		if absf(co - c) < (w + float(larg.call(o))) * 0.5 - 0.01:
			return true
	return false


func traco_estilos(_p: Dictionary = {}) -> Dictionary:
	var r := {}
	var e := CMTracos.estilos(_kit())
	for k in e:
		r[k] = {"nome": e[k].get("nome", k), "aberturas": e[k].get("aberturas", {}).keys(),
			"modulo": e[k].get("modulo", {}).get("comprimento", 2.0), "altura": e[k].get("altura", 3.0)}
	return {"ok": true, "estilos": r}


# --- simulação e verificação ----------------------------------------------------

## Linha do tempo do que um ativador faz, sem rodar o jogo.
## `evento`: "ao_ativar" (padrão) simula o início; "ao_desativar" simula o fim da condição.
func simular(p: Dictionary) -> Dictionary:
	var id := str(p.get("ativador", p.get("id", "")))
	var a := mapa.achar(id)
	if a.is_empty() or mapa.tipo_de(id) != "ativadores":
		return _erro("Ativador não encontrado: %s" % id)
	var modo: Dictionary = a.get("modo", {})
	var tipo := str(modo.get("tipo", "instantaneo"))
	var evento := str(p.get("evento", "ao_ativar"))
	var disparos: Array = []
	if evento == "ao_ativar":
		match tipo:
			"atraso":
				disparos = [float(modo.get("atraso", 1.0))]
			"repeticao":
				var n := int(modo.get("vezes", 3))
				if n <= 0:
					n = 5
				for i in n:
					disparos.append(i * float(modo.get("intervalo", 1.0)))
			_:
				disparos = [0.0]
	else:
		disparos = [0.0]
	var linha: Array = []
	for t in disparos:
		for l in mapa.lista("ligacoes"):
			if l.get("de") != id:
				continue
			if l.get("evento", "ao_ativar") == evento:
				linha.append({"t": snappedf(t + float(l.get("atraso", 0)), 0.001), "ouvinte": l["para"], "acao": l["acao"], "ligacao": l["id"]})
			elif evento == "ao_desativar" and tipo == "continuo" and l.get("evento", "ao_ativar") == "ao_ativar":
				var inv: String = CMPresets.INVERSA.get(str(l["acao"]), "")
				if inv != "":
					linha.append({"t": snappedf(t + float(l.get("atraso", 0)), 0.001), "ouvinte": l["para"], "acao": inv, "ligacao": l["id"]})
	linha.sort_custom(func(x, y): return x["t"] < y["t"])
	return {"ok": true, "ativador": id, "modo": tipo, "evento": evento, "linha_do_tempo": linha}


func verificar(_p: Dictionary = {}) -> Dictionary:
	var problemas: Array = []
	var blocos := mapa.lista("blocos")
	for i in blocos.size():
		var bi: Dictionary = blocos[i]
		if CMFormas.negativo(bi):
			continue
		var ai := CMMapa.aabb_bloco(bi)
		for j in range(i + 1, blocos.size()):
			var bj: Dictionary = blocos[j]
			if CMFormas.negativo(bj):
				continue
			var inter := ai.intersection(CMMapa.aabb_bloco(bj))
			if inter.has_volume() and inter.get_volume() > 0.01:
				problemas.append({"nivel": "aviso", "ids": [bi["id"], bj["id"]], "msg": "%s e %s se sobrepõem" % [bi["id"], bj["id"]]})
		if typeof(bi.get("modelo")) == TYPE_DICTIONARY and not CMKit.existe(str(bi["modelo"].get("cena", ""))):
			problemas.append({"nivel": "erro", "ids": [bi["id"]], "msg": "%s: modelo não encontrado (%s)" % [bi["id"], bi["modelo"].get("cena", "")]})
	for o in mapa.lista("ouvintes"):
		var tem := false
		for l in mapa.lista("ligacoes"):
			if l.get("para") == o["id"]:
				tem = true
		if not tem:
			problemas.append({"nivel": "aviso", "ids": [o["id"]], "msg": "%s não tem nenhuma ligação" % o["id"]})
	for a in mapa.lista("ativadores"):
		var tem := false
		for l in mapa.lista("ligacoes"):
			if l.get("de") == a["id"]:
				tem = true
		if a.get("preset") == "logica":
			var entradas := mapa.lista("ligacoes").filter(func(l): return l.get("para") == a["id"])
			if entradas.is_empty():
				problemas.append({"nivel": "aviso", "ids": [a["id"]], "msg": "%s (lógica) não tem entradas" % a["id"]})
		if not tem:
			problemas.append({"nivel": "aviso", "ids": [a["id"]], "msg": "%s não liga a nada" % a["id"]})
	for l in mapa.lista("ligacoes"):
		if mapa.tipo_de(l.get("de", "")) != "ativadores" or mapa.tipo_de(l.get("para", "")) not in ["ouvintes", "ativadores"]:
			problemas.append({"nivel": "erro", "ids": [l["id"]], "msg": "%s aponta para objeto inexistente" % l["id"]})
	var kit := _kit()
	var pecas := CMTracos.pecas(mapa.dados, kit)
	for t in mapa.lista("tracos"):
		if t.get("pontos", []).size() < 2:
			problemas.append({"nivel": "erro", "ids": [t["id"]], "msg": "%s tem menos de 2 pontos" % t["id"]})
		for pc in pecas.get(t["id"], []):
			if pc["cena"] != "" and not CMKit.existe(pc["cena"]):
				problemas.append({"nivel": "erro", "ids": [t["id"]], "msg": "%s: peça não encontrada (%s)" % [t["id"], pc["cena"]]})
				break
		var est := CMTracos.estilo_de(kit, str(t.get("estilo", "")))
		for ab in t.get("aberturas", []):
			if not est.get("aberturas", {}).has(str(ab.get("tipo", ""))):
				problemas.append({"nivel": "aviso", "ids": [t["id"]], "msg": "%s: abertura %s não existe no estilo" % [t["id"], ab.get("tipo")]})
	var erros := problemas.filter(func(x): return x["nivel"] == "erro").size()
	return {"ok": true, "erros": erros, "avisos": problemas.size() - erros, "problemas": problemas}


func exportar(p: Dictionary = {}) -> Dictionary:
	var formato := str(p.get("formato", "tscn"))
	match formato:
		"tscn":
			return CMExportar.tscn(mapa, str(p.get("caminho", CMExportar.caminho_cena(mapa.caminho))))
		"glb", "gltf":
			var c := str(p.get("caminho", mapa.caminho.get_basename().get_basename() + "." + formato))
			return CMExportar.gltf(mapa, c)
	return _erro("Formato desconhecido: %s (use tscn, glb ou gltf)" % formato)
