@tool
class_name CMGerador
extends RefCounted
## Monta a árvore de nós de um mapa. A mesma geração serve ao editor e à .tscn do jogo.

const ATIVADOR := preload("../runtime/ativador.gd")
const OUVINTE := preload("../runtime/ouvinte.gd")
const PORTAO := preload("../runtime/portao.gd")


## Gera o nó "Gerado" com Blocos, Ativadores e Ouvintes.
## `reuso` (só no editor): {id: nó} de uma geração anterior. Blocos e traços cuja assinatura
## (dados + o que influencia a malha) não mudou viram só um marcador vazio com meta
## "cm_manter": quem chamou mantém o nó antigo no lugar (ver CMVista.reconstruir).
static func gerar(mapa: CMMapa, modo_editor: bool = false, reuso: Dictionary = {}) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Gerado"
	var blocos := Node3D.new()
	blocos.name = "Blocos"
	raiz.add_child(blocos)
	var tracos := Node3D.new()
	tracos.name = "Tracos"
	raiz.add_child(tracos)
	var ativadores := Node3D.new()
	ativadores.name = "Ativadores"
	raiz.add_child(ativadores)
	var ouvintes := Node3D.new()
	ouvintes.name = "Ouvintes"
	raiz.add_child(ouvintes)
	var pinceladas := Node3D.new()
	pinceladas.name = "Pinceladas"
	raiz.add_child(pinceladas)
	var esculturas := Node3D.new()
	esculturas.name = "Esculturas"
	raiz.add_child(esculturas)

	var kit := CMKit.carregar(str(mapa.dados.get("kit", "")))
	var moveis := {}
	for o in mapa.lista("ouvintes"):
		if o.get("preset", "") == "porta_deslizante" and o.get("alvo", "") != "":
			moveis[o["alvo"]] = true
	var contexto := contexto_cortes(mapa)
	var base_sig := "%s|%s|" % [str(mapa.dados.get("kit", "")), mapa.grade_passo()]
	for b in mapa.lista("blocos"):
		if CMFormas.negativo(b) and not modo_editor:
			continue
		var cortes: Dictionary = contexto.get(str(b["id"]), {"vaos": [], "enc": {}})
		var enc: Dictionary = cortes["enc"]
		var vaos: Array = cortes["vaos"]
		var sig := ""
		if modo_editor:
			sig = base_sig + JSON.stringify(b) + str(moveis.has(b["id"])) + str(furos_no_alcance(b, vaos)) + JSON.stringify(enc)
		var n: Node3D = _reusar(reuso, str(b["id"]), sig)
		if n == null:
			n = no_bloco(b, kit, mapa.grade_passo(), vaos, moveis.has(b["id"]), modo_editor, enc)
			n.set_meta("cm_sig", sig)
		blocos.add_child(n)

	var pecas := CMTracos.pecas(mapa.dados, kit)
	for t in mapa.lista("tracos"):
		var lista_p: Array = pecas.get(t["id"], [])
		var sig := base_sig + JSON.stringify(t) + str(lista_p) if modo_editor else ""
		var n: Node3D = _reusar(reuso, str(t["id"]), sig)
		if n == null:
			n = no_traco(t, lista_p, kit, mapa.grade_passo())
			n.set_meta("cm_sig", sig)
		tracos.add_child(n)

	for esc in mapa.lista("esculturas"):
		var sig := "%s|%s|%s" % [str(esc["id"]), str(esc.hash()), str(mapa.dados.get("kit", ""))] if modo_editor else ""
		var n: Node3D = _reusar(reuso, str(esc["id"]), sig)
		if n == null:
			n = no_escultura(esc, kit, modo_editor)
			n.set_meta("cm_sig", sig)
		esculturas.add_child(n)

	for pin in mapa.lista("pinceladas"):
		var sig := "%s|%s" % [str(pin["id"]), str(pin.hash())] if modo_editor else ""
		var n: Node3D = _reusar(reuso, str(pin["id"]), sig)
		if n == null:
			n = no_pincelada(pin)
			n.set_meta("cm_sig", sig)
		pinceladas.add_child(n)

	for a in mapa.lista("ativadores"):
		ativadores.add_child(no_ativador(a, modo_editor))

	for o in mapa.lista("ouvintes"):
		ouvintes.add_child(no_ouvinte(o, modo_editor))

	# Ligações: guardadas no ativador, com caminho relativo até o ouvinte
	# (ou até outro ativador: temporizador e lógica recebem ligações).
	var entradas := {}
	for l in mapa.lista("ligacoes"):
		var at := ativadores.get_node_or_null(str(l.get("de", "")))
		var ou := ouvintes.get_node_or_null(str(l.get("para", "")))
		var caminho := NodePath("../../Ouvintes/%s" % (ou.name if ou else ""))
		if ou == null:
			ou = ativadores.get_node_or_null(str(l.get("para", "")))
			caminho = NodePath("../%s" % (ou.name if ou else ""))
			if ou:
				if not entradas.has(ou.name):
					entradas[ou.name] = {}
				entradas[ou.name][str(l.get("de", ""))] = true
		if at == null or ou == null:
			continue
		var lista_l: Array = at.ligacoes.duplicate()
		lista_l.append({
			"alvo": caminho,
			"evento": str(l.get("evento", "ao_ativar")),
			"acao": str(l.get("acao", "alternar")),
			"atraso": float(l.get("atraso", 0.0)),
			"id": str(l.get("id", "")),
		})
		at.ligacoes = lista_l
	for nome in entradas:
		ativadores.get_node(NodePath(nome)).n_entradas = entradas[nome].size()
	# O dono só importa para salvar a cena; no editor os nós mudam de pai (CMVista._mesclar).
	if not modo_editor:
		_definir_dono(raiz, raiz)
	return raiz


## O que corta cada bloco: {id: {"vaos": caixas, "enc": Encaixe automático}}. Usado por `gerar` e pela prévia
## dos cortes durante o gesto (CMPreviaCortes), para as duas nunca divergirem.
##
## Negativos: cada um corta só o que vem ANTES dele na lista do Explorador (como a árvore de CSG da Godot),
## e um positivo que vem depois recoloca a matéria. Negativo dentro de negativo tira do cortador do pai.
## O Vão (forma "vao") fura qualquer bloco que cruza, venha antes ou depois na lista; só os blocos que são filhos
## dele (dentro do vão) seguem a ordem e recolocam a matéria.
static func contexto_cortes(mapa: CMMapa) -> Dictionary:
	var ordem := CMFormas.ordem_arvore(mapa.dados)
	var cortadores: Array = []   # [índice na lista, caixas, id, é um Vão]
	for b in mapa.lista("blocos"):
		if CMFormas.negativo(b) and not CMFormas.negativo_filho(mapa.dados, b):
			cortadores.append([int(ordem.get(str(b["id"]), 0)), CMFormas.cortador(mapa.dados, b), str(b["id"]), str(b.get("forma", "")) == "vao" or bool(b.get("corta_tudo", false))])
	var encaixes := _encaixes(mapa)   # {id do bloco: {"recortes": [...]} ou {"parede": {...}}}
	var r := {}
	for b in mapa.lista("blocos"):
		var id := str(b["id"])
		var vaos: Array = []
		var o_b := int(ordem.get(id, 0))
		for c in cortadores:
			if c[0] > o_b or (c[3] and not CMFormas.e_filho_de(mapa.dados, b, c[2])):
				vaos.append_array(c[1])
		r[id] = {"vaos": vaos, "enc": encaixes.get(id, {})}
	return r


## Só as caixas de `vaos` que chegam no bloco `b`.
static func furos_no_alcance(b: Dictionary, vaos: Array) -> Array:
	var furos: Array = []
	var ab := _alcance_bloco(b)
	for v in vaos:
		if CMFormas.envoltorio(v).intersects(ab):
			furos.append(v)
	return furos


static func _reusar(reuso: Dictionary, id: String, sig: String) -> Node3D:
	if sig == "" or not reuso.has(id):
		return null
	var velho = reuso[id]
	if not is_instance_valid(velho) or str(velho.get_meta("cm_sig", "")) != sig:
		return null
	reuso.erase(id)
	var marca := Node3D.new()
	marca.name = id
	marca.set_meta("cm_manter", true)
	marca.set_meta("cm_sig", sig)
	return marca


static func _definir_dono(no: Node, dono: Node) -> void:
	for c in no.get_children():
		c.owner = dono
		# Não entra no conteúdo de cenas instanciadas (modelos).
		if c.scene_file_path == "":
			_definir_dono(c, dono)


## `previa`: é a prévia ao vivo de um gesto (recorte pelo atalho de CMCsg.caixa_menos). `rascunho`: além disso,
## a parede sai sem a alvenaria em relevo (cara demais por quadro; volta quando o gesto para).
static func no_bloco(b: Dictionary, kit: CMKit, passo: float, vaos: Array, movel: bool, modo_editor: bool, encaixe: Dictionary = {}, previa: bool = false, rascunho: bool = false) -> Node3D:
	if typeof(encaixe.get("efetivo")) == TYPE_DICTIONARY:
		b = encaixe["efetivo"]   # recortador procedural na parede: porta ou janela fundida (só para gerar)
	var forma := str(b.get("forma", "caixa"))
	var aabb := CMMapa.aabb_bloco(b)
	var tam := CMFormas.tamanho_local(b)
	var centro := aabb.get_center()
	var giro := CMFormas.giro_no(b)

	var n := Node3D.new()
	n.name = str(b["id"])
	n.position = centro
	n.set_meta("cm_id", str(b["id"]))

	var modelo: Dictionary = b.get("modelo", {}) if typeof(b.get("modelo")) == TYPE_DICTIONARY else {}
	var tem_colisao_propria := false
	var caixas_locais: Array = []
	var neg := CMFormas.negativo(b)
	var malha = b.get("malha")
	var tem_malha: bool = typeof(malha) == TYPE_DICTIONARY and CMMalha.valida(malha)
	if forma == "caixa" and not neg and not vaos.is_empty() and modelo.is_empty() and not CMFormas.giro_livre(b) and not tem_malha:
		for c in CMFormas.caixas_furadas(aabb, vaos):
			caixas_locais.append(AABB(c.position - centro, c.size))

	if not modelo.is_empty():
		var cena_m := str(modelo.get("cena", ""))
		var proc := CMProcedural.eh(cena_m)   # janela/porta/arco procedurais: já saem no tamanho do bloco, nunca esticam
		var inst := CMProcedural.no(modelo, tam) if proc else instanciar_modelo(cena_m)
		if inst:
			var ajuste := Node3D.new()
			ajuste.name = "Modelo"
			if proc:
				ajuste.transform = Transform3D(Basis.IDENTITY, Vector3(0, -tam.y * 0.5, 0))
			else:
				ajuste.transform = ajuste_modelo(inst, tam, str(modelo.get("encaixe", "esticar")), float(modelo.get("giro", 0)))
			var pivo := Node3D.new()
			pivo.name = "Giro"
			pivo.rotation.y = giro
			n.add_child(pivo)
			pivo.add_child(ajuste)
			ajuste.add_child(inst)
			tem_colisao_propria = not inst.find_children("*", "CollisionObject3D", true, false).is_empty()
			var parede_m = encaixe.get("parede")
			if typeof(parede_m) == TYPE_DICTIONARY and not (parede_m as Dictionary).is_empty():
				var mol := MeshInstance3D.new()
				mol.name = "Moldura"
				mol.mesh = CMRecorte.moldura(b, parede_m)
				n.add_child(mol)
			if modo_editor:
				CMMateriais.aplicar_realce(inst)
		else:
			modelo = {}

	# Um negativo que envolve o bloco inteiro não deixa nada: sem malha e sem colisão (não cai no
	# desenho da caixa inteira, que é o que a lista vazia de partes significava).
	# Vão em bloco que não é caixa reta (cunha, escada, cilindro, malha editada, bloco girado): subtração de verdade
	# (CSG), a malha vira a que sobra do corte; o resto do desenho e da colisão segue a malha nova.
	var recortes: Array = encaixe.get("recortes", [])
	var caixa_pura := not tem_malha   # a alvenaria só vale em caixa sem malha editada (o CSG abaixo pode dar malha)
	if not neg and modelo.is_empty() and ((not vaos.is_empty() and (tem_malha or forma != "caixa" or CMFormas.giro_livre(b) or CMFormas.ha_orientado(vaos))) or not recortes.is_empty()):
		var cortada := _subtrair_vaos(b, centro, giro, tam, vaos, tem_malha, recortes, previa)
		if not cortada.is_empty():
			b = b.duplicate()
			b["malha"] = cortada["malha"]
			if cortada["mat_faces"].is_empty():
				b.erase("mat_faces")
			else:
				b["mat_faces"] = cortada["mat_faces"]
			if cortada["suave"].is_empty():
				b.erase("suave")
			else:
				b["suave"] = cortada["suave"]
			malha = b["malha"]
			tem_malha = true
	var coberto := not neg and modelo.is_empty() and _coberto_por_vao(centro, giro, tam, vaos)
	if modelo.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Malha"
		if coberto:
			mi.mesh = ArrayMesh.new()
		else:
			mi.mesh = malha_do_bloco(b, kit, passo, tam) if tem_malha else CMFormas.malha(forma if forma != "vao" else "caixa", tam, caixas_locais, int(b.get("degraus", 0)))
		mi.rotation.y = giro
		if neg:
			mi.material_override = CMMateriais.vao()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			if not (tem_malha and tem_mat_faces(b)):
				mi.material_override = CMMateriais.resolver(CMMateriais.spec_do_bloco(b), kit, passo)
		n.add_child(mi)
		if not neg and not rascunho and caixa_pura and forma == "caixa" and CMAlvenaria.modo(b) != "":
			# Alvenaria geométrica em relevo (CMAlvenaria), em volta dos furos e das quinas; sem colisão.
			var recs: Array = []
			for e in recortes:
				if str(e.get("modo", "silhueta")) == "silhueta":
					recs.append(e["b"])
			var al := MeshInstance3D.new()
			al.name = "Alvenaria"
			al.rotation.y = giro
			al.mesh = CMAlvenaria.malha(b, recs, vaos)
			al.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(al)

	if not neg and not tem_colisao_propria:
		var corpo: PhysicsBody3D = AnimatableBody3D.new() if movel else StaticBody3D.new()
		if corpo is AnimatableBody3D:
			corpo.sync_to_physics = false
		corpo.name = "Corpo"
		corpo.rotation.y = giro
		var i := 0
		var pares: Array = []
		if coberto:
			pass
		elif tem_malha:
			pares = [[CMMalha.colisao(malha, tam), Transform3D.IDENTITY]]
		else:
			pares = CMFormas.colisoes(forma, tam, caixas_locais, int(b.get("degraus", 0)))
		for par in pares:
			var cs := CollisionShape3D.new()
			cs.name = "Forma%d" % i
			cs.shape = par[0]
			cs.transform = par[1]
			corpo.add_child(cs)
			i += 1
		n.add_child(corpo)
	return n


static func tem_mat_faces(b: Dictionary) -> bool:
	return typeof(b.get("mat_faces")) == TYPE_DICTIONARY and not b["mat_faces"].is_empty()


## Malha do bloco. Com materiais por face, uma superfície por material (e sem material_override);
## sem, a malha de sempre. `malha` pode ser uma malha diferente da do bloco (a prévia da edição).
static func malha_do_bloco(b: Dictionary, kit: CMKit, passo: float, tam: Vector3, malha: Dictionary = {}) -> ArrayMesh:
	var m: Dictionary = malha if not malha.is_empty() else b["malha"]
	var suave: Dictionary = b["suave"] if typeof(b.get("suave")) == TYPE_DICTIONARY else {}
	var mat_faces: Dictionary = b["mat_faces"] if tem_mat_faces(b) else {}
	if str(b.get("forma", "")) == "plano":
		# Uma face só, vista dos dois lados: a de trás repete o material e o sombreado da da frente.
		var n: int = m["f"].size()
		m = CMMalha.dois_lados(m)
		if m["f"].size() > n:
			mat_faces = mat_faces.duplicate()
			for k in mat_faces.keys():
				mat_faces[str(int(k) + n)] = mat_faces[k]
			if typeof(suave.get("faces")) == TYPE_DICTIONARY:
				suave = suave.duplicate(true)
				for k in (suave["faces"] as Dictionary).keys():
					suave["faces"][str(int(k) + n)] = suave["faces"][k]
	if mat_faces.is_empty():
		return CMMalha.malha_3d(m, tam, suave)
	var r := CMMalha.malha_3d_por_face(m, tam, mat_faces, suave)
	var mesh: ArrayMesh = r["mesh"]
	for i in r["specs"].size():
		var spec: String = r["specs"][i]
		mesh.surface_set_material(i, CMMateriais.resolver(spec if spec != "" else CMMateriais.spec_do_bloco(b), kit, passo))
	return mesh


## A caixa que alcança o bloco com o giro (o `min`/`max` crescido pelo raio horizontal), para saber que vãos o tocam.
static func _alcance_bloco(b: Dictionary) -> AABB:
	var ab := CMMapa.aabb_bloco(b)
	if not CMFormas.giro_livre(b):
		return ab
	var r := Vector2(ab.size.x, ab.size.z).length() * 0.5
	var c := ab.get_center()
	return AABB(Vector3(c.x - r, ab.position.y, c.z - r), Vector3(r * 2.0, ab.size.y, r * 2.0))


## O bloco `b` menos os vãos `vaos` (AABB do mundo) por CSG: {"malha": malha nova, "mat_faces": materiais por face
## remapeados} ou {} se nenhum vão toca, a malha não é um sólido fechado ou não sobrou nada (aí vale o desenho de antes).
static func _subtrair_vaos(b: Dictionary, centro: Vector3, giro: float, tam: Vector3, vaos: Array, tem_malha: bool, recortes: Array = [], previa: bool = false) -> Dictionary:
	var alcance := _alcance_bloco(b)
	var rot := Basis(Vector3.UP, giro)
	var inv := rot.inverse()
	var cortes: Array = []
	for v in vaos:
		if not CMFormas.envoltorio(v).intersects(alcance):
			continue
		if typeof(v) == TYPE_DICTIONARY:   # vão girado: a caixa orientada, não a AABB dela
			cortes.append({"centro": inv * ((v["c"] as Vector3) - centro), "base": inv * Basis(Vector3.UP, v["g"]), "meio": v["h"]})
			continue
		cortes.append({"centro": inv * (v.get_center() - centro), "base": inv, "meio": v.size * 0.5})
	# Encaixe automático: o furo na forma do modelo (ou, no modo "caixa", na caixa dele) que está dentro da peça.
	var local := AABB(-tam * 0.5 - Vector3.ONE * 0.01, tam + Vector3.ONE * 0.02)
	for r: Dictionary in recortes:
		var rb: Dictionary = r["b"]
		if str(r.get("modo", "silhueta")) == "caixa":
			var ab := CMMapa.aabb_bloco(rb)
			if ab.intersects(alcance):
				cortes.append({"centro": inv * (ab.get_center() - centro), "base": inv, "meio": ab.size * 0.5})
			continue
		var cl := CMRecorte.cortador_local(rb, b)
		if cl.is_empty():
			continue
		var cab := AABB(CMMapa.v3(cl["v"][0]), Vector3.ZERO)
		for q in cl["v"]:
			cab = cab.expand(CMMapa.v3(q))
		if cab.intersects(local):
			cortes.append(cl)
	if cortes.is_empty():
		return {}
	if previa and not tem_malha and str(b.get("forma", "caixa")) == "caixa" and not tem_mat_faces(b) and not b.has("suave"):
		var rapida := CMCsg.caixa_menos(tam, cortes)
		if not rapida.is_empty():
			return {"malha": {"v": rapida["v"], "f": rapida["f"]}, "mat_faces": {}, "suave": {}}
	var m: Dictionary = b["malha"] if tem_malha else CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), tam)
	# Uma folha (o Plano) não é sólido: corta como laje e fica só a face de cima.
	var chato := CMMalha.eixo_chato(m) if CMMalha.aberta(m) else -1
	var altura := float(m["v"][0][chato]) if chato >= 0 else 0.0
	var r := CMCsg.subtrair_caixas(CMMalha.laje(m, chato) if chato >= 0 else m, tam, cortes)
	if not r.is_empty() and chato >= 0:
		r = CMMalha.folha(r, chato, altura, r["origem"])
	if r.is_empty() or (r["f"] as Array).is_empty():
		return {}
	var mf: Dictionary = b["mat_faces"] if typeof(b.get("mat_faces")) == TYPE_DICTIONARY else {}
	var novo_mf := {}
	var origem: Array = r["origem"]
	var su: Dictionary = b["suave"] if typeof(b.get("suave")) == TYPE_DICTIONARY else {}
	var sf = su.get("faces")
	var novo_su := su.duplicate(true)
	var novas_faces := {}
	for j in origem.size():
		var o := int(origem[j])
		if o >= 0 and mf.has(str(o)):
			novo_mf[str(j)] = mf[str(o)]
		if typeof(sf) == TYPE_DICTIONARY and o >= 0 and (sf as Dictionary).has(str(o)):
			novas_faces[str(j)] = true
	if typeof(sf) == TYPE_DICTIONARY:
		novo_su["faces"] = novas_faces
	return {"malha": {"v": r["v"], "f": r["f"]}, "mat_faces": novo_mf, "suave": novo_su}


## O Encaixe automático do mapa: {id: {"recortes": [{"b": recortador, "modo"}]}} para cada peça que algum modelo recorta
## (porta, janela: o furo na forma do modelo) e {id: {"parede": peça}} para cada modelo que recorta uma peça (ganha a moldura).
## Desligado em `mapa.dados["encaixe"] = false`; o modelo escapa com `modelo.recorta = false`; a peça pode listar os
## recortadores em `recortes` ([id | {"id", "modo": "silhueta"|"caixa"}]) para escolher a mão.
static func _encaixes(mapa: CMMapa) -> Dictionary:
	var r := {}
	if not bool(mapa.dados.get("encaixe", true)):
		return r
	var recs: Array = []
	for b in mapa.lista("blocos"):
		if not CMFormas.negativo(b) and CMRecorte.recorta(b):
			recs.append(b)
	if recs.is_empty():
		return r
	for w in mapa.lista("blocos"):
		if CMFormas.negativo(w) or (typeof(w.get("modelo")) == TYPE_DICTIONARY and not (w["modelo"] as Dictionary).is_empty()):
			continue
		var manual = w.get("recortes")
		var alc := _alcance_bloco(w)
		var lista: Array = []
		if typeof(manual) == TYPE_ARRAY and not (manual as Array).is_empty():
			for e in manual:
				var id := str(e["id"]) if typeof(e) == TYPE_DICTIONARY else str(e)
				var modo := str(e.get("modo", "silhueta")) if typeof(e) == TYPE_DICTIONARY else "silhueta"
				var rb := mapa.achar(id)
				if not rb.is_empty() and rb["id"] != w["id"] and (modo == "caixa" or CMRecorte.recorta(rb)):
					lista.append({"b": rb, "modo": modo})
		else:
			for rb in recs:
				if rb["id"] == w["id"] or not CMMapa.aabb_bloco(rb).grow(0.3).intersects(alc.grow(0.3)):
					continue
				var c := CMRecorte.cortador(rb, w)
				if c.is_empty():
					continue
				var cab := AABB(CMMapa.v3(c["v"][0]), Vector3.ZERO)
				for q in c["v"]:
					cab = cab.expand(CMMapa.v3(q))
				if cab.intersects(alc):
					lista.append({"b": rb, "modo": "silhueta"})
		if lista.is_empty():
			continue
		# Blocos efetivos (CMProcedural.efetivar): janela perto do chão vira porta, janelas vizinhas se fundem. O mapa
		# não muda; o efetivo serve ao furo, à moldura, à alvenaria e ao nó do recortador, e entra na assinatura.
		var ef := CMProcedural.efetivar(w, lista.map(func(e): return e["b"]))
		for e in lista:
			e["b"] = ef.get(str(e["b"]["id"]), e["b"])
		r[str(w["id"])] = {"recortes": lista}
		for e in lista:
			var rid := str(e["b"]["id"])
			if e["modo"] == "silhueta" and not r.has(rid):
				r[rid] = {"parede": w, "efetivo": e["b"]}
	return r


## Algum vão contém o bloco inteiro (os oito cantos, já com o giro)?
static func _coberto_por_vao(centro: Vector3, giro: float, tam: Vector3, vaos: Array) -> bool:
	if vaos.is_empty():
		return false
	var rot := Basis(Vector3.UP, giro)
	var h := tam * 0.5
	for v in vaos:
		var todos := true
		for i in 8:
			var c := Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
			if not CMFormas.vao_contem(v, centro + rot * c, 0.001):
				todos = false
				break
		if todos:
			return true
	return false


static var _aabb_cache := {}
## Cenas já carregadas. Sem guardar a referência, a Godot solta o PackedScene logo depois de
## instanciar e relê o .tscn na próxima peça: um muro de 36 módulos levava ~300 ms para montar.
static var _cenas := {}


## Esquece as cenas guardadas (para o mapa ver um modelo que mudou no disco).
static func limpar_cache_cenas() -> void:
	_cenas.clear()
	_aabb_cache.clear()
	_meshes_modelo.clear()
	_caixas_modelo.clear()


## Um traço (muro, cerca, parede): cada peça num suporte "P<n>" (meta cm_ordem e cm_chave),
## e um corpo estático com uma caixa por peça.
static func no_traco(t: Dictionary, pecas: Array, kit: CMKit, passo: float) -> Node3D:
	var n := Node3D.new()
	n.name = str(t["id"])
	n.set_meta("cm_id", str(t["id"]))
	var corpo := StaticBody3D.new()
	corpo.name = "Corpo"
	var i := 0
	var folhas := {}   # abertura -> [[nome do suporte, ângulo]]
	for pc in pecas:
		if pc["tipo"] == "portao":
			# Controle do portão: as folhas desta abertura já foram postas antes dele.
			var por: CMPortao = PORTAO.new()
			por.name = "Portao%d" % int(pc.get("abertura", 0))
			por.transform = pc["xf"]
			por.tamanho = pc.get("tamanho", Vector3(3, 2.5, 0.6))
			por.aberto = bool(pc.get("aberto", false))
			var fl: Array[NodePath] = []
			var an: Array[float] = []
			for f in folhas.get(int(pc.get("abertura", 0)), []):
				fl.append(NodePath("../" + str(f[0])))
				an.append(float(f[1]))
			por.folhas = fl
			por.angulos = an
			por.set_meta("cm_abertura", int(pc.get("abertura", 0)))
			n.add_child(por)
			continue
		var suporte := Node3D.new()
		suporte.name = "P%d" % i
		suporte.transform = pc["xf"]
		suporte.set_meta("cm_ordem", pc["ordem"])
		suporte.set_meta("cm_chave", pc["chave"])
		if pc.has("abertura"):
			suporte.set_meta("cm_abertura", int(pc["abertura"]))
		if pc.has("parte"):
			suporte.set_meta("cm_parte", str(pc["parte"]))
		if pc.has("folha"):
			suporte.set_meta("cm_folha", true)
			var k := int(pc.get("abertura", 0))
			if not folhas.has(k):
				folhas[k] = []
			folhas[k].append([suporte.name, float(pc["folha"])])
		var caixa_local: AABB
		var tem := false
		if str(pc["cena"]) != "":
			var inst := instanciar_modelo(pc["cena"])
			if inst:
				inst.scale = pc["escala"]
				suporte.add_child(inst)
				if not _aabb_cache.has(pc["cena"]):
					_aabb_cache[pc["cena"]] = aabb_de(inst, Transform3D())
				var a: AABB = _aabb_cache[pc["cena"]]
				caixa_local = AABB(a.position * pc["escala"], a.size * pc["escala"])
				tem = true
		if not tem and pc["caixa"] is Vector3:
			var tam: Vector3 = pc["caixa"]
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = tam
			mi.mesh = bm
			mi.position = Vector3(0, tam.y * 0.5, 0)
			mi.material_override = CMMateriais.graybox(kit.cor(str(pc["material"])) if kit else Color("9a8f86"), passo)
			suporte.add_child(mi)
			caixa_local = AABB(Vector3(-tam.x * 0.5, 0, -tam.z * 0.5), tam)
			tem = true
		n.add_child(suporte)
		if tem and pc["colisao"] and caixa_local.size.length() > 0.01:
			var cs := CollisionShape3D.new()
			cs.name = "Forma%d" % i
			var bs := BoxShape3D.new()
			bs.size = caixa_local.size
			cs.shape = bs
			cs.transform = Transform3D(pc["xf"].basis, pc["xf"] * caixa_local.get_center())
			corpo.add_child(cs)
		i += 1
	n.add_child(corpo)
	return n




## Uma escultura (terreno): malha com a cor da camada em cada vértice e colisão exata.
## O kit decide as cores (camadas) e se são chapadas (`camadas_chapadas`).
## `adiar_colisao`: no editor a colisão exata é montada em segundo plano e entra segundos depois, para soltar
## o mouse depois de esculpir não travar o quadro.
static func no_escultura(e: Dictionary, kit: CMKit, adiar_colisao: bool = false) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = str(e["id"])
	raiz.position = CMMapa.v3(e.get("pos", [0, 0, 0]))
	var cores: Array = []
	for id in e.get("camadas", []):
		cores.append(kit.cor_da_camada(str(id)) if kit else Color(0.55, 0.57, 0.6))
	var chapado: bool = kit != null and bool(kit.dados.get("camadas_chapadas", false))
	var pronta = _prontas.get(str(e["id"]))
	_prontas.erase(str(e["id"]))
	var usar_pronta: bool = pronta != null and is_same(pronta["v"], e.get("v")) and pronta["cores"] == str(cores) and pronta["chapado"] == chapado
	var m := {} if usar_pronta else CMEscultura.de_dados(e)
	if not usar_pronta and not CMEscultura.valida(m):
		return raiz
	var mi := MeshInstance3D.new()
	mi.name = "Malha"
	if usar_pronta:
		mi.mesh = pronta["mesh"]
		mi.mesh.set_meta("cm_tri", pronta["tm"])
	else:
		mi.mesh = CMEscultura.mesh(m, cores, chapado)
	mi.material_override = CMMateriais.terreno()
	raiz.add_child(mi)
	var corpo := StaticBody3D.new()
	corpo.name = "Corpo"
	var cs := CollisionShape3D.new()
	cs.name = "Forma"
	if usar_pronta:
		cs.shape = pronta["forma"]
	elif adiar_colisao:
		# Colisão exata e BVH de raio (para o clique e o círculo do pincel) saem em segundo plano.
		var ref := weakref(cs)
		var malha: Mesh = mi.mesh
		WorkerThreadPool.add_task(func():
			var forma := CMEscultura.colisao(m)
			var tm := CMEscultura.triangulos_rapido(m)
			_aplicar_forma.bind(ref, forma, malha, tm).call_deferred())
	else:
		cs.shape = CMEscultura.colisao(m)
	corpo.add_child(cs)
	raiz.add_child(corpo)
	return raiz


## Desenho, BVH e colisão já montados em segundo plano ao soltar o pincel: o `no_escultura` seguinte usa
## (só se os dados forem os mesmos e as cores também).
static var _prontas := {}


static func registrar_escultura_pronta(id: String, pronta: Dictionary) -> void:
	_prontas[id] = pronta


static func _aplicar_forma(ref: WeakRef, forma: Shape3D, malha: Mesh, tm: TriangleMesh) -> void:
	var cs = ref.get_ref()
	if cs != null:
		(cs as CollisionShape3D).shape = forma
	if not malha.has_meta("cm_tri"):
		malha.set_meta("cm_tri", tm)


## Tamanho da célula do pincel: cada modelo vira um MultiMesh por célula, para o culling do Godot
## esconder o que está longe.
const CELULA_PINCEL := 16.0
static var _meshes_modelo := {}   # cena → [{mesh, xf, material}]


## Os meshes de um modelo (para o MultiMesh), no espaço do próprio modelo. Guardado em cache.
static func meshes_do_modelo(cena: String) -> Array:
	if _meshes_modelo.has(cena):
		return _meshes_modelo[cena]
	var r: Array = []
	var inst := instanciar_modelo(cena)
	if inst != null:
		_coletar_meshes(inst, Transform3D.IDENTITY, r)
		inst.free()
	_meshes_modelo[cena] = r
	return r


static func _coletar_meshes(no: Node, xf: Transform3D, r: Array) -> void:
	if no is MeshInstance3D and no.mesh != null and no.visible:
		var mesh: Mesh = no.mesh
		var mat: Material = no.material_override
		if mat == null and mesh.get_surface_count() > 0:
			var tem_sobrescrita := false
			for s in mesh.get_surface_count():
				if no.get_surface_override_material(s) != null:
					tem_sobrescrita = true
			if tem_sobrescrita:
				mesh = mesh.duplicate()
				for s in mesh.get_surface_count():
					if no.get_surface_override_material(s) != null:
						mesh.surface_set_material(s, no.get_surface_override_material(s))
		r.append({"mesh": mesh, "xf": xf, "material": mat})
	for c in no.get_children():
		if c is Node3D:
			_coletar_meshes(c, xf * c.transform, r)


## Uma pincelada: um Node3D com um MultiMeshInstance3D por modelo, por mesh e por célula de 16 m.
## Itens da paleta com colisão viram instâncias da própria cena (com o corpo que ela tiver).
static func no_pincelada(pin: Dictionary) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = str(pin["id"])
	var paleta: Array = pin.get("paleta", [])
	var grupos := {}   # "item|cx|cz" → [instâncias]
	for inst in pin.get("instancias", []):
		var item := int(inst[8])
		if item < 0 or item >= paleta.size():
			continue
		var chave := "%d|%d|%d" % [item, floori(inst[0] / CELULA_PINCEL), floori(inst[2] / CELULA_PINCEL)]
		if not grupos.has(chave):
			grupos[chave] = []
		grupos[chave].append(inst)
	var k := 0
	for chave in grupos:
		var lista: Array = grupos[chave]
		var item := int(str(chave).split("|")[0])
		var cena := str(paleta[item]["cena"])
		if bool(paleta[item].get("colisao", false)):
			for inst in lista:
				var no := instanciar_modelo(cena)
				if no == null:
					continue
				no.transform = CMPincel.transformacao(inst)
				raiz.add_child(no)
			continue
		var meshes := meshes_do_modelo(cena)
		if meshes.is_empty():
			continue
		var j := 0
		for m in meshes:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m["mesh"]
			mm.instance_count = lista.size()
			for i in lista.size():
				mm.set_instance_transform(i, CMPincel.transformacao(lista[i]) * (m["xf"] as Transform3D))
			var mi := MultiMeshInstance3D.new()
			mi.name = "Pr%d_%d" % [k, j]
			mi.multimesh = mm
			if m["material"] != null:
				mi.material_override = m["material"]
			raiz.add_child(mi)
			j += 1
		k += 1
	return raiz


static var _caixas_modelo := {}


## Caixa (no espaço do próprio modelo) que envolve os meshes dele; serve para clicar nos props.
static func caixa_modelo(cena: String) -> AABB:
	if _caixas_modelo.has(cena):
		return _caixas_modelo[cena]
	var caixa := AABB()
	var primeiro := true
	for m in meshes_do_modelo(cena):
		var a: AABB = (m["xf"] as Transform3D) * (m["mesh"] as Mesh).get_aabb()
		caixa = a if primeiro else caixa.merge(a)
		primeiro = false
	if primeiro:
		caixa = AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 1, 1))
	_caixas_modelo[cena] = caixa
	return caixa


static func instanciar_modelo(cena: String) -> Node3D:
	# Preset procedural ("procedural:janela"): no tamanho padrão, para miniatura e prévia.
	if CMProcedural.eh(cena):
		return CMProcedural.no({"cena": cena}, CMMapa.v3(CMProcedural.TAMANHO_PADRAO[cena.trim_prefix(CMProcedural.PREFIXO)]))
	# Forma primitiva do gray box ("primitivo:cunha").
	if cena.begins_with("primitivo:"):
		var forma := cena.trim_prefix("primitivo:")
		var t := CMMapa.v3(CMFormas.TAMANHO_PADRAO.get(forma, [2, 2, 2]))
		var mi := MeshInstance3D.new()
		mi.mesh = CMFormas.malha(forma, t)
		mi.position.y = t.y * 0.5
		mi.material_override = CMMateriais.vao() if forma == "vao" else CMMateriais.graybox(Color("9aa0a8"))
		return mi
	# Preset: um pedaço de mapa ("preset:res://.../porta.preset.json"), montado como mapa.
	if cena.begins_with("preset:"):
		var d = JSON.parse_string(FileAccess.get_file_as_string(cena.trim_prefix("preset:")))
		if typeof(d) != TYPE_DICTIONARY:
			return null
		var m := CMMapa.novo(str(d.get("kit", "")) if str(d.get("kit", "")) != "" else "res://kits/generico/kit.json")
		for lista in CMMapa.LISTAS:
			if d.has(lista):
				m.dados[lista] = d[lista].duplicate(true)
		return gerar(m, true)
	# Item de MeshLibrary ("res://pecas.tres::3").
	if "::" in cena:
		var partes := cena.split("::")
		if not ResourceLoader.exists(partes[0]):
			return null
		var lib = load(partes[0])
		var item := int(partes[1])
		if not lib is MeshLibrary or lib.get_item_mesh(item) == null:
			return null
		var raiz := Node3D.new()
		raiz.name = lib.get_item_name(item).validate_node_name() if lib.get_item_name(item) != "" else "Item"
		var m := MeshInstance3D.new()
		m.mesh = lib.get_item_mesh(item)
		m.transform = lib.get_item_mesh_transform(item)
		raiz.add_child(m)
		return raiz
	var solto := cena.get_extension().to_lower() in CMPastas.EXT_MODELO and not ResourceLoader.exists(cena) and FileAccess.file_exists(cena)
	if cena == "" or (not solto and not ResourceLoader.exists(cena)):
		return null
	var res = _cenas.get(cena)
	if res == null:
		res = CMPastas.ler_modelo(cena) if solto else load(cena)
		if res != null:
			_cenas[cena] = res
	if res is PackedScene:
		var inst = res.instantiate()
		if inst is Node3D:
			return inst
		if inst:
			inst.free()
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res
		return mi
	return null


## AABB de um nó e de seus filhos, no espaço do próprio nó (sem precisar estar na árvore).
static func aabb_de(no: Node, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var r: Array = _aabb_rec(no, xf)
	return r[1] if r[0] else AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)


static func _aabb_rec(no: Node, xf: Transform3D) -> Array:
	var tem := false
	var r := AABB()
	if no is VisualInstance3D and not (no is Light3D) and not (no is Camera3D):
		r = xf * no.get_aabb()
		tem = true
	for c in no.get_children():
		if c is Node3D:
			var s: Array = _aabb_rec(c, xf * c.transform)
			if s[0]:
				r = s[1] if not tem else r.merge(s[1])
				tem = true
	return [tem, r]


## Transform que encaixa o modelo no bloco (tamanho local `tam`, centrado na origem).
static func ajuste_modelo(inst: Node3D, tam: Vector3, encaixe: String, giro_graus: float) -> Transform3D:
	var rot := Basis(Vector3.UP, deg_to_rad(giro_graus))
	if encaixe == "esticar":
		CMEsticar.refazer(inst, tam, rot)   # refeito na medida (Tiny Glade); a escala abaixo só acerta a sobra
	var a := aabb_de(inst, Transform3D(rot, Vector3.ZERO) * inst.transform)
	var s := a.size
	if s.x < 0.001: s.x = 1.0
	if s.y < 0.001: s.y = 1.0
	if s.z < 0.001: s.z = 1.0
	var esc := Vector3.ONE
	match encaixe:
		"esticar":
			esc = tam / s
		"caber":
			var k := minf(tam.x / s.x, minf(tam.y / s.y, tam.z / s.z))
			esc = Vector3(k, k, k)
	var base_modelo := Vector3(a.get_center().x, a.position.y, a.get_center().z) * esc
	var base_bloco := Vector3(0, -tam.y * 0.5, 0)
	var b := Basis.from_scale(esc) * rot
	return Transform3D(b, base_bloco - base_modelo)


static func base_de_normal(n: Vector3) -> Basis:
	n = n.normalized()
	if n.length() < 0.5:
		n = Vector3.UP
	var cima := Vector3.UP if absf(n.y) < 0.95 else Vector3.BACK
	var x := cima.cross(n).normalized()
	var y := n.cross(x).normalized()
	return Basis(x, y, n)


static func no_ativador(a: Dictionary, modo_editor: bool) -> Node3D:
	var n: Node3D = ATIVADOR.new()
	n.name = str(a["id"])
	n.cm_id = str(a["id"])
	n.set_meta("cm_id", str(a["id"]))
	n.modo_editor = modo_editor
	var preset := str(a.get("preset", "botao"))
	n.preset = preset
	var modo: Dictionary = a.get("modo", {})
	n.modo = str(modo.get("tipo", "instantaneo"))
	n.atraso = float(modo.get("atraso", 1.0))
	n.intervalo = float(modo.get("intervalo", 1.0))
	n.vezes = int(modo.get("vezes", 3))
	n.uma_vez = bool(a.get("uma_vez", false))
	n.recarga = float(a.get("recarga", 0.3))
	n.filtro = str(a.get("filtro", "jogador"))
	n.tamanho = CMMapa.v3(a.get("tamanho", CMPresets.ativador_padrao(preset).get("tamanho", [2, 2, 2])))
	n.operacao = str(a.get("operacao", "e"))
	n.inicia_ligado = bool(a.get("inicia_ligado", true))
	n.position = CMMapa.v3(a.get("pos", [0, 0, 0]))
	if preset == "objeto":
		n.gatilhos = Array(a.get("gatilhos", ["interagir"]))
		n.marca = CMMapa.v3(a.get("marca", [0, n.tamanho.y + 0.35, 0]))
	elif preset in ["area", "placa", "temporizador", "logica"]:
		n.rotation.y = deg_to_rad(float(a.get("giro", 0)))
	else:
		n.basis = base_de_normal(CMMapa.v3(a.get("normal", [0, 0, 1])))
	return n


static func no_ouvinte(o: Dictionary, modo_editor: bool) -> Node3D:
	var n: Node3D = OUVINTE.new()
	n.name = str(o["id"])
	n.cm_id = str(o["id"])
	n.set_meta("cm_id", str(o["id"]))
	n.modo_editor = modo_editor
	n.preset = str(o.get("preset", "porta_deslizante"))
	var p: Dictionary = CMPresets.ouvinte_padrao(n.preset)
	for k in o.get("params", {}):
		p[k] = o["params"][k]
	n.params = p
	if n.preset == "portao":
		n.alvo = NodePath("../../Tracos/%s/Portao%d" % [o.get("alvo", ""), int(p.get("abertura", 0))])
	elif str(o.get("alvo", "")) != "":
		n.alvo = NodePath("../../Blocos/%s" % o["alvo"])
	n.position = CMMapa.v3(o.get("pos", [0, 0, 0]))
	return n
