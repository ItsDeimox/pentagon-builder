@tool
class_name CMTracos
extends RefCounted
## Peças que se adaptam: muros, cercas e paredes desenhados ponto a ponto.
##
## Sem WFC, com regras escritas à mão (como no Tiny Glade):
## 1. Todos os traços de um mesmo estilo viram um grafo; pontos que se tocam viram nós,
##    e um ponto encostado no meio de outro traço parte esse trecho (junção T).
## 2. Cada nó recebe a peça do seu tipo: ponta, reto, canto, t ou x.
## 3. Cada trecho, tirando as aberturas, é preenchido com módulos de tamanho fixo que
##    esticam até `esticar_max`; trechos curtos viram uma peça de ajuste.
## 4. Aberturas (portão, passagem, porta, janela) e vãos do gray box que cruzam o traço
##    cortam o trecho e põem as peças da abertura.
## A variação vem da semente e é estável: o mesmo mapa sai sempre igual.

const TOLERANCIA := 0.05
const RETO_COS := 0.985

## Estilo usado quando o kit não define nenhum: gray box puro.
const ESTILO_PADRAO := {
	"nome": "Parede gray box",
	"modulo": {"comprimento": 2.0},
	"altura": 3.0,
	"espessura": 0.25,
	"material": "parede",
	"nos": {"ponta": "", "reto": "", "canto": "", "t": "", "x": ""},
	"aberturas": {
		"passagem": {"nome": "Passagem", "largura": 1.5, "altura": 2.5},
		"janela": {"nome": "Janela", "largura": 1.2, "altura": 1.2, "peitoril": 1.0},
	},
	"abertura_vao": "passagem",
	"esticar_max": 0.15,
}


## Estilos de traço do kit (com o padrão quando não houver nenhum).
static func estilos(kit: CMKit) -> Dictionary:
	var d: Dictionary = kit.dados.get("tracos", {}) if kit else {}
	if d.is_empty():
		return {"parede": ESTILO_PADRAO}
	return d


static func estilo_de(kit: CMKit, nome: String) -> Dictionary:
	var e := estilos(kit)
	if e.has(nome):
		return e[nome]
	return e.values()[0]


static func cena_de(kit: CMKit, estilo: Dictionary, peca: String) -> String:
	if peca == "":
		return ""
	var p = estilo.get("pecas", {}).get(peca, {})
	var c := str(p.get("cena", "")) if typeof(p) == TYPE_DICTIONARY else str(p)
	if c == "" and peca.find("/") >= 0:
		c = peca
	return CMKit._resolver(kit.caminho, c) if c != "" else ""


## Presets de uma parte do traço: "no" (pilares, torres) ou "trecho" (o muro entre dois pontos).
## O kit pode definir `presets_no` e `presets_trecho`; sem isso, vêm das peças dos nós
## e de três trechos genéricos. Preset: {nome, peca?, escala?, altura?, vazio?}.
static func presets_parte(est: Dictionary, tipo: String) -> Dictionary:
	if tipo == "no":
		if est.has("presets_no"):
			return est["presets_no"]
		var d := {}
		for k in est.get("nos", {}):
			var pc := str(est["nos"][k])
			if pc != "" and not d.has(pc):
				d[pc] = {"nome": pc.capitalize(), "peca": pc}
		d["nenhum"] = {"nome": "Sem peça", "peca": ""}
		return d
	if est.has("presets_trecho"):
		return est["presets_trecho"]
	return {
		"cheio": {"nome": "Cheio"},
		"baixo": {"nome": "Baixo", "altura": 0.5},
		"vazio": {"nome": "Vazio", "vazio": true},
	}


## Sobrescritas de uma parte ("p<i>" ponto, "s<i>" trecho), com o preset já aplicado:
## {preset, def (o preset), altura, largura, espessura (multiplicadores), sorteio}.
static func parte(t: Dictionary, est: Dictionary, chave: String) -> Dictionary:
	var o: Dictionary = t.get("partes", {}).get(chave, {})
	var tipo := "no" if chave.begins_with("p") else "trecho"
	var pr := str(o.get("preset", ""))
	var def: Dictionary = presets_parte(est, tipo).get(pr, {}) if pr != "" else {}
	return {"preset": pr, "def": def,
		"altura": float(o.get("altura", 1.0)) * float(def.get("altura", 1.0)),
		"largura": float(o.get("largura", 1.0)),
		"espessura": float(o.get("espessura", 1.0)),
		"sorteio": int(o.get("sorteio", 0))}


# --- grafo ----------------------------------------------------------------------

## Monta o grafo de um estilo. Devolve {nos: [{pos, arestas: [i]}], arestas: [{a, b, traco, seg, t0, t1}]}.
static func grafo(tracos: Array) -> Dictionary:
	var nos: Array = []
	var segs: Array = []   # trechos originais: {traco, seg, a: Vector2, b: Vector2, y}
	for t in tracos:
		var pts := pontos(t)
		var n := pts.size()
		if n < 2:
			continue
		var total := n if bool(t.get("fechado", false)) and n >= 3 else n - 1
		for i in total:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % n]
			if a.distance_to(b) < TOLERANCIA:
				continue
			segs.append({"traco": t["id"], "seg": i, "a": a, "b": b, "y": float(t.get("y", 0.0))})
	# Pontos de corte de cada trecho: as pontas e qualquer ponta de outro trecho encostada nele.
	var arestas: Array = []
	for s in segs:
		var cortes := [0.0, 1.0]
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var l := a.distance_to(b)
		for o in segs:
			# Cruzamento no meio dos dois trechos também vira nó (junção X).
			var x = Geometry2D.segment_intersects_segment(a, b, o["a"], o["b"])
			if x is Vector2:
				var tx: float = a.distance_to(x) / l
				if tx > TOLERANCIA / l and tx < 1.0 - TOLERANCIA / l:
					cortes.append(tx)
			for p: Vector2 in [o["a"], o["b"]]:
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				if q.distance_to(p) < TOLERANCIA:
					var t := a.distance_to(q) / l
					if t > TOLERANCIA / l and t < 1.0 - TOLERANCIA / l:
						cortes.append(t)
		cortes.sort()
		for k in cortes.size() - 1:
			var t0: float = cortes[k]
			var t1: float = cortes[k + 1]
			if (t1 - t0) * l < TOLERANCIA:
				continue
			var ia := _no(nos, a.lerp(b, t0), s["y"])
			var ib := _no(nos, a.lerp(b, t1), s["y"])
			if ia == ib:
				continue
			arestas.append({"a": ia, "b": ib, "traco": s["traco"], "seg": s["seg"], "t0": t0, "t1": t1, "y": s["y"]})
			nos[ia]["arestas"].append(arestas.size() - 1)
			nos[ib]["arestas"].append(arestas.size() - 1)
	for i in nos.size():
		nos[i]["tipo"] = tipo_no(nos, arestas, i)
	return {"nos": nos, "arestas": arestas}


static func _no(nos: Array, p: Vector2, y: float) -> int:
	for i in nos.size():
		if nos[i]["pos"].distance_to(p) < TOLERANCIA:
			return i
	nos.append({"pos": p, "y": y, "arestas": []})
	return nos.size() - 1


## ponta (1 trecho), reto ou canto (2), t (3), x (4 ou mais).
static func tipo_no(nos: Array, arestas: Array, i: int) -> String:
	var lista: Array = nos[i]["arestas"]
	match lista.size():
		0:
			return "solto"
		1:
			return "ponta"
		2:
			var d0 := _saida(nos, arestas, i, lista[0])
			var d1 := _saida(nos, arestas, i, lista[1])
			return "reto" if d0.dot(d1) < -RETO_COS else "canto"
		3:
			return "t"
	return "x"


## Direção (unitária) com que a aresta sai do nó.
static func _saida(nos: Array, arestas: Array, i: int, ia: int) -> Vector2:
	var e: Dictionary = arestas[ia]
	var outro: int = e["b"] if e["a"] == i else e["a"]
	return (nos[outro]["pos"] - nos[i]["pos"]).normalized()


static func pontos(t: Dictionary) -> Array:
	var r: Array = []
	for p in t.get("pontos", []):
		r.append(Vector2(float(p[0]), float(p[1])))
	return r


# --- peças ----------------------------------------------------------------------

## Peças de todos os traços do mapa. Devolve {id_do_traco: [peça]}.
## Peça: {tipo, cena, caixa (Vector3, gray box), material, xf (Transform3D sem escala),
##        escala (Vector3), ordem (metros desde o começo, para a cascata), chave, colisao}.
static func pecas(mapa_dados: Dictionary, kit: CMKit) -> Dictionary:
	var por_estilo := {}
	var nomes := estilos(kit).keys()
	for t in mapa_dados.get("tracos", []):
		var e := str(t.get("estilo", ""))
		if not nomes.has(e):
			e = nomes[0]
		if not por_estilo.has(e):
			por_estilo[e] = []
		por_estilo[e].append(t)
	var vaos: Array = []
	var fusoes: Array = []
	for b in mapa_dados.get("blocos", []):
		if CMFormas.negativo(b):
			if not CMFormas.negativo_filho(mapa_dados, b):
				vaos.append_array(CMFormas.cortador(mapa_dados, b, true))   # negativos filhos devolvem a matéria
		elif funde(b):
			fusoes.append(CMMapa.aabb_bloco(b))
	var saida := {}
	for t in mapa_dados.get("tracos", []):
		saida[t["id"]] = []
	# Nós já ocupados por um estilo: junção de estilos diferentes fica com um pilar só
	# (o do estilo que veio primeiro no mapa).
	var ocupados: Array = []
	for e in por_estilo:
		_pecas_estilo(por_estilo[e], estilo_de(kit, e), kit, vaos, saida, fusoes, ocupados)
	return saida


## O bloco se funde com os muros que atravessa? Modelos sim (a não ser com "fundir": false);
## gray box só com "fundir": true. Vãos e áreas não.
static func funde(b: Dictionary) -> bool:
	if CMFormas.negativo(b):
		return false
	if b.has("fundir"):
		return bool(b["fundir"])
	return typeof(b.get("modelo")) == TYPE_DICTIONARY


static func _pecas_estilo(tracos: Array, est: Dictionary, kit: CMKit, vaos: Array, saida: Dictionary, fusoes: Array = [], ocupados: Array = []) -> void:
	var g := grafo(tracos)
	var nos: Array = g["nos"]
	var arestas: Array = g["arestas"]
	var por_id := {}
	for t in tracos:
		por_id[t["id"]] = t
	var altura := float(est.get("altura", 3.0))
	var mod: Dictionary = est.get("modulo", {})
	var comp := maxf(float(mod.get("comprimento", 2.0)), 0.1)
	var esticar := float(est.get("esticar_max", 0.15))
	# Distância acumulada de cada trecho original, para a ordem da cascata.
	var inicio_seg := {}
	for t in tracos:
		var pts := pontos(t)
		var soma := 0.0
		for i in pts.size():
			inicio_seg["%s:%d" % [t["id"], i]] = soma
			soma += pts[i].distance_to(pts[(i + 1) % pts.size()])
	var dono_no := {}
	for ia in arestas.size():
		var e: Dictionary = arestas[ia]
		var t: Dictionary = por_id[e["traco"]]
		var semente := int(t.get("semente", 0))
		var pa: Vector2 = nos[e["a"]]["pos"]
		var pb: Vector2 = nos[e["b"]]["pos"]
		var l := pa.distance_to(pb)
		var d := (pb - pa) / l
		var y := float(e["y"])
		var base := Basis(Vector3.UP, atan2(-d.y, d.x))
		var pts := pontos(t)
		var seg_l: float = pts[e["seg"]].distance_to(pts[(e["seg"] + 1) % pts.size()])
		var ordem0: float = inicio_seg.get("%s:%d" % [e["traco"], e["seg"]], 0.0) + float(e["t0"]) * seg_l
		var lista: Array = saida[e["traco"]]
		# Aberturas deste trecho: [inicio, fim, def, centro]
		var cortes: Array = []
		var ab_lista: Array = t.get("aberturas", [])
		for k in ab_lista.size():
			var ab: Dictionary = ab_lista[k]
			if int(ab.get("segmento", -1)) != int(e["seg"]):
				continue
			var tt := float(ab.get("t", 0.5))
			if tt < float(e["t0"]) - 0.0001 or tt > float(e["t1"]) + 0.0001:
				continue
			var def: Dictionary = est.get("aberturas", {}).get(str(ab.get("tipo", "")), {})
			if def.is_empty():
				continue
			if ab.has("altura"):
				# Altura própria: as peças da abertura esticam na vertical (fator sobre a do kit).
				def = def.duplicate()
				def["fator_altura"] = float(ab["altura"]) / maxf(float(def.get("altura", altura)), 0.01)
				def["altura"] = float(ab["altura"])
			if ab.has("largura"):
				def = def.duplicate()
				def["fator_largura"] = float(ab["largura"]) / maxf(float(def.get("largura", 1.5)), 0.01)
			var c := (tt - float(e["t0"])) * seg_l
			var w := float(ab.get("largura", def.get("largura", 1.5)))
			cortes.append({"i": c - w * 0.5, "f": c + w * 0.5, "def": def, "c": c, "chave": "ab%d" % k, "k": k, "aberto": bool(ab.get("aberto", false))})
		var vao_tipo := str(est.get("abertura_vao", ""))
		for v: AABB in vaos:
			if v.end.y <= y + 0.05 or v.position.y >= y + altura - 0.05:
				continue
			var r := _cortar_2d(pa, pb, Rect2(v.position.x, v.position.z, v.size.x, v.size.z))
			if r.is_empty():
				continue
			var def: Dictionary = est.get("aberturas", {}).get(vao_tipo, {}).duplicate()
			def["altura"] = v.end.y - y
			def["peitoril"] = maxf(0.0, v.position.y - y)
			cortes.append({"i": r[0] * l, "f": r[1] * l, "def": def, "c": (r[0] + r[1]) * 0.5 * l, "chave": "vao", "do_vao": true})
		# Fusão: um objeto que atravessa o muro (passa das duas faces) abre espaço nele.
		# Só corta; os pilares dos lados vêm de "fusao_lados" no estilo, se houver.
		var esp_m := float(est.get("espessura", 0.25))
		var nrm := Vector2(-d.y, d.x) * esp_m * 0.5
		for v: AABB in fusoes:
			if v.end.y <= y + 0.3 or v.position.y >= y + altura - 0.05:
				continue
			var rr := Rect2(v.position.x, v.position.z, v.size.x, v.size.z)
			var r1 := _cortar_2d(pa + nrm, pb + nrm, rr)
			var r2 := _cortar_2d(pa - nrm, pb - nrm, rr)
			if r1.is_empty() or r2.is_empty():
				continue
			var i0 := minf(r1[0], r2[0]) * l
			var i1 := maxf(r1[1], r2[1]) * l
			var dfu := {"altura": altura, "lados": str(est.get("fusao_lados", "")), "pecas": []}
			cortes.append({"i": i0, "f": i1, "def": dfu, "c": (i0 + i1) * 0.5, "chave": "fusao", "do_vao": true})
		cortes.sort_custom(func(x, z): return x["i"] < z["i"])
		# Trechos livres.
		var livres: Array = []
		var cursor := 0.0
		for c in cortes:
			var i0 := clampf(c["i"], 0.0, l)
			if i0 > cursor:
				livres.append([cursor, i0])
			cursor = maxf(cursor, clampf(c["f"], 0.0, l))
		if cursor < l:
			livres.append([cursor, l])
		var sp := parte(t, est, "s%d" % int(e["seg"]))
		var n_mod := lista.size()
		if not sp["def"].get("vazio", false):
			for fr in livres:
				_preencher(lista, est, kit, pa, d, y, base, fr[0], fr[1], comp, esticar, altura, semente + sp["sorteio"], ordem0, "%s:%d:%.2f" % [e["traco"], e["seg"], e["t0"]])
		for j in range(n_mod, lista.size()):
			_escalar(lista[j], Vector3(1.0, sp["altura"], sp["espessura"]) if lista[j]["tipo"] != "no" else Vector3(1.0, sp["altura"], 1.0))
			lista[j]["parte"] = "s%d" % int(e["seg"])
		for c in cortes:
			_abertura(lista, est, kit, pa, d, y, base, c, l, altura, ordem0, "%s:%d:%.2f:%s" % [e["traco"], e["seg"], e["t0"], c["chave"]])
		for no_i in [e["a"], e["b"]]:
			if not dono_no.has(no_i):
				dono_no[no_i] = [e["traco"], ordem0 + (0.0 if no_i == e["a"] else l), base, semente]
	# Peças dos nós.
	for i in nos.size():
		if not dono_no.has(i):
			continue
		var tipo: String = nos[i]["tipo"]
		var peca := str(est.get("nos", {}).get(tipo, ""))
		var info: Array = dono_no[i]
		var p: Vector2 = nos[i]["pos"]
		var y := float(nos[i]["y"])
		var xf := Transform3D(info[2], Vector3(p.x, y, p.y))
		var lista: Array = saida[info[0]]
		var chave := "no:%.2f:%.2f" % [p.x, p.y]
		var ja := false
		for q: Vector3 in ocupados:
			if Vector2(q.x, q.z).distance_to(p) < TOLERANCIA and absf(q.y - y) < 0.1:
				ja = true
		if ja:
			continue   # outro estilo já pôs o pilar deste nó
		ocupados.append(Vector3(p.x, y, p.y))
		# Parte do ponto: só nós que são pontos do traço dono (não junções no meio de um trecho).
		var t_dono: Dictionary = por_id[info[0]]
		var ip := -1
		var pts_dono := pontos(t_dono)
		for j in pts_dono.size():
			if pts_dono[j].distance_to(p) < TOLERANCIA:
				ip = j
				break
		var pp := parte(t_dono, est, "p%d" % ip) if ip >= 0 else parte({}, est, "")
		if pp["def"].has("peca"):
			peca = str(pp["def"]["peca"])
		var esc_no := Vector3(pp["largura"], pp["altura"], pp["largura"]) * CMMapa.v3(pp["def"].get("escala", [1, 1, 1]))
		var n_no := lista.size()
		if peca != "":
			lista.append(_peca("no", cena_de(kit, est, peca), est, xf, Vector3.ONE, info[1], chave, null))
		elif est.get("modulo", {}).get("cena", "") == "" and tipo in ["canto", "t", "x"]:
			# Gray box: um bloco no nó fecha a quina.
			var esp := float(est.get("espessura", 0.25))
			lista.append(_peca("no", "", est, xf, Vector3.ONE, info[1], chave, Vector3(esp, float(est.get("altura", 3.0)), esp)))
		for enf in est.get("enfeites_nos", []):
			if not (tipo in enf.get("em", ["ponta", "canto", "t", "x"])) or peca == "":
				continue
			if _sorte(int(info[3]) + int(pp["sorteio"]), chave + str(enf.get("peca", ""))) > float(enf.get("chance", 1.0)):
				continue
			var off := CMMapa.v3(enf.get("pos", [0, 0, 0]))
			lista.append(_peca("enfeite", cena_de(kit, est, str(enf.get("peca", ""))), est, Transform3D(xf.basis, xf.origin + xf.basis * (off * esc_no)), Vector3.ONE, info[1] + 0.2, chave + ":enf", null))
		for j in range(n_no, lista.size()):
			if lista[j]["tipo"] != "enfeite":
				_escalar(lista[j], esc_no)
			if ip >= 0:
				lista[j]["parte"] = "p%d" % ip


## Preenche [i0, i1] do trecho com módulos.
static func _preencher(lista: Array, est: Dictionary, kit: CMKit, pa: Vector2, d: Vector2, y: float, base: Basis, i0: float, i1: float, comp: float, esticar: float, altura: float, semente: int, ordem0: float, chave: String) -> void:
	var l := i1 - i0
	if l < 0.05:
		return
	var n := maxi(1, roundi(l / comp))
	var s := l / (n * comp)
	var tipo := "modulo"
	if s > 1.0 + esticar:
		n += 1
		s = l / (n * comp)
	if s < 1.0 - esticar:
		tipo = "ajuste"
	var mod: Dictionary = est.get("modulo", {})
	var variantes: Array = []
	if mod.has("cenas"):
		variantes = mod["cenas"]
	elif str(mod.get("cena", "")) != "":
		variantes = [mod["cena"]]
	var passo := l / n
	var entre := str(est.get("entre_modulos", ""))
	if entre != "":
		for k in range(1, n):
			var q := pa + d * (i0 + passo * k)
			lista.append(_peca("no", cena_de(kit, est, entre), est, Transform3D(base, Vector3(q.x, y, q.y)), Vector3.ONE, ordem0 + i0 + passo * k, "%s:e%d" % [chave, k], null))
	for k in n:
		var meio := i0 + passo * (k + 0.5)
		var p := pa + d * meio
		var xf := Transform3D(base, Vector3(p.x, y, p.y))
		var ck := "%s:m%d" % [chave, k]
		if variantes.is_empty():
			lista.append(_peca(tipo, "", est, xf, Vector3.ONE, ordem0 + meio, ck, Vector3(passo, altura, float(est.get("espessura", 0.25)))))
		else:
			var v: String = variantes[int(_sorte(semente, ck) * variantes.size()) % variantes.size()]
			lista.append(_peca(tipo, CMKit._resolver(kit.caminho, v), est, xf, Vector3(s, 1, 1), ordem0 + meio, ck, null))


## Peças de uma abertura: pilares nos lados, folhas e, no gray box, a verga e o peitoril.
static func _abertura(lista: Array, est: Dictionary, kit: CMKit, pa: Vector2, d: Vector2, y: float, base: Basis, c: Dictionary, l: float, altura: float, ordem0: float, chave: String) -> void:
	var def: Dictionary = c["def"]
	var centro: float = c["c"]
	var p := pa + d * centro
	var xf := Transform3D(base, Vector3(p.x, y, p.y))
	var largura: float = c["f"] - c["i"]
	var esp := float(est.get("espessura", 0.25))
	var sem_modelo := str(est.get("modulo", {}).get("cena", "")) == ""
	# Gray box: o que sobra acima (verga) e abaixo (peitoril) da abertura.
	if sem_modelo or def.get("verga", false):
		var alt := float(def.get("altura", altura))
		var peit := float(def.get("peitoril", 0.0))
		if alt < altura - 0.05:
			var h := altura - alt
			lista.append(_peca("verga", "", est, Transform3D(base, xf.origin + Vector3(0, alt, 0)), Vector3.ONE, ordem0 + centro, chave + ":verga", Vector3(largura, h, esp)))
		if peit > 0.05:
			lista.append(_peca("peitoril", "", est, xf, Vector3.ONE, ordem0 + centro, chave + ":peit", Vector3(largura, peit, esp)))
	var k := int(c.get("k", -1))   # índice da abertura no traço (-1: corte de um vão)
	var n0 := lista.size()
	var lado := str(def.get("lados", ""))
	if lado != "":
		for s in [-1.0, 1.0]:
			var q: Vector2 = pa + d * (centro + s * largura * 0.5)
			if q.distance_to(pa) < TOLERANCIA or q.distance_to(pa + d * l) < TOLERANCIA:
				continue   # já tem a peça do nó
			lista.append(_peca("no", cena_de(kit, est, lado), est, Transform3D(base, Vector3(q.x, y, q.y)), Vector3.ONE, ordem0 + centro + s * largura * 0.5, chave + ":lado%d" % int(s), null))
	var tem_folha := false
	var fl := float(def.get("fator_largura", 1.0))
	var fa := float(def.get("fator_altura", 1.0))
	for pc in def.get("pecas", []):
		var off := CMMapa.v3(pc.get("pos", [0, 0, 0])) * Vector3(fl, fa, 1.0)
		var giro_pc := float(pc.get("giro", 0.0))
		var b := base * Basis(Vector3.UP, deg_to_rad(giro_pc))
		var pa_pc := _peca("abertura", cena_de(kit, est, str(pc.get("peca", ""))), est, Transform3D(b, xf.origin + base * off), Vector3.ONE, ordem0 + centro + 0.1, chave + ":" + str(pc.get("peca", "")) + str(off), null)
		# Porta e portão são passáveis: as folhas não viram parede (abrir/fechar fica com os gatilhos).
		pa_pc["colisao"] = bool(pc.get("colisao", not def.get("passavel", false)))
		if pc.get("folha", false) or fa != 1.0:
			# Folhas acompanham a largura e a altura da abertura; enfeites só mudam de lugar.
			pa_pc["escala"] = Vector3(fl if pc.get("folha", false) else 1.0, fa if pc.get("folha", false) else 1.0, 1.0)
		if pc.get("folha", false) and k >= 0:
			# Folha: gira na dobradiça (a origem da peça). As duas folhas abrem para o mesmo
			# lado do muro: a girada 180° gira ao contrário.
			var ang := float(pc.get("abre", 95.0))
			pa_pc["folha"] = ang if cos(deg_to_rad(giro_pc)) > 0.0 else -ang
			pa_pc["colisao"] = false
			tem_folha = true
		lista.append(pa_pc)
	if tem_folha:
		# Controle do portão: sem malha, vira o nó CMPortao (área de interação na abertura).
		var ctl := _peca("portao", "", est, xf, Vector3.ONE, ordem0 + centro, chave + ":portao", null)
		ctl["colisao"] = false
		ctl["tamanho"] = Vector3(largura, float(def.get("altura", altura)), maxf(esp * 2.0, 0.6))
		ctl["aberto"] = bool(c.get("aberto", false))
		lista.append(ctl)
	if k >= 0:
		for j in range(n0, lista.size()):
			lista[j]["abertura"] = k


## Multiplica o tamanho de uma peça (modelo: escala; gray box: caixa, que cresce do chão).
static func _escalar(pc: Dictionary, m: Vector3) -> void:
	if m.is_equal_approx(Vector3.ONE):
		return
	if pc["caixa"] is Vector3:
		pc["caixa"] = pc["caixa"] * m
	else:
		pc["escala"] = pc["escala"] * m


static func _peca(tipo: String, cena: String, est: Dictionary, xf: Transform3D, escala: Vector3, ordem: float, chave: String, caixa) -> Dictionary:
	return {"tipo": tipo, "cena": cena, "caixa": caixa, "material": str(est.get("material", "parede")),
		"xf": xf, "escala": escala, "ordem": ordem, "chave": chave, "colisao": tipo != "enfeite"}


## Número estável em [0, 1) a partir da semente e de uma chave.
static func _sorte(semente: int, chave: String) -> float:
	return float(("%d|%s" % [semente, chave]).hash() & 0xFFFFFF) / float(0x1000000)


## Recorte do segmento a→b por um retângulo (XZ). Devolve [t0, t1] ou [].
static func _cortar_2d(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for k in 2:
		var mn := r.position[k]
		var mx := r.end[k]
		if absf(d[k]) < 0.000001:
			if a[k] < mn or a[k] > mx:
				return []
			continue
		var u0 := (mn - a[k]) / d[k]
		var u1 := (mx - a[k]) / d[k]
		if u0 > u1:
			var tmp := u0
			u0 = u1
			u1 = tmp
		t0 = maxf(t0, u0)
		t1 = minf(t1, u1)
		if t0 >= t1:
			return []
	return [t0, t1]


# --- consultas do editor -------------------------------------------------------------

## Ponto mais perto de um traço: {segmento, t, pos: Vector2, dist}.
static func mais_perto(t: Dictionary, p: Vector2) -> Dictionary:
	var pts := pontos(t)
	var n := pts.size()
	var melhor := {}
	var total := n if bool(t.get("fechado", false)) and n >= 3 else n - 1
	for i in total:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var dd := q.distance_to(p)
		if melhor.is_empty() or dd < melhor["dist"]:
			var l := a.distance_to(b)
			melhor = {"segmento": i, "t": a.distance_to(q) / l if l > 0 else 0.0, "pos": q, "dist": dd}
	return melhor


## Caixa (mundo) que envolve o traço, com a altura do estilo.
static func aabb(t: Dictionary, altura: float) -> AABB:
	var pts := pontos(t)
	if pts.is_empty():
		return AABB()
	var y := float(t.get("y", 0.0))
	var a := AABB(Vector3(pts[0].x, y, pts[0].y), Vector3.ZERO)
	for p: Vector2 in pts:
		a = a.expand(Vector3(p.x, y + altura, p.y))
	return a.grow(0.25)
