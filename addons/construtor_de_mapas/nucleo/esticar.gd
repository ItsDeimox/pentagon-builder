@tool
class_name CMEsticar
extends RefCounted
## Esticar um modelo (cena) como no Tiny Glade: a peça é REFEITA na medida nova em vez de escalada. Vale para o
## encaixe "esticar". Regras, por eixo, para cada malha do modelo:
## - peça que vai de ponta a ponta (folha, tampo, faixa, corpo): cresce, com as mesmas margens;
## - enfeite grande (almofada): cresce com as mesmas margens e, passando de 1,75 × o tamanho, vira várias iguais;
## - peça pequena (maçaneta, perna, base, capitel): não muda de tamanho, só anda presa à ponta mais perto (na altura,
##   ao chão ou ao alto);
## - fileira de peças iguais (almofadas, barras de grade, faixas): repete mais ou menos vezes, com o mesmo passo;
## - modelo de uma malha só (importado): as bordas mantêm a espessura e só o miolo estica (9 fatias).
## Os pivôs (dobradiça de porta) andam junto, então a animação continua abrindo na borda certa.

const INTEIRA := 0.95    # fração do modelo a partir da qual a peça é estrutural
const GRANDE := 0.55     # ... e a partir da qual é um enfeite grande
const REPETE := 1.75     # enfeite que passaria disto vezes o tamanho vira vários
const BORDA := 0.3       # 9 fatias: borda que não estica, em fração do menor lado de frente
const MAX_COPIAS := 48


## Refaz `inst` para caber em `tam` (nos eixos do bloco, depois de `rot`). Falso se não deu (aí vale a escala simples:
## modelo com esqueleto ou girado fora de 90°).
static func refazer(inst: Node3D, tam: Vector3, rot: Basis = Basis.IDENTITY) -> bool:
	var m := rot * inst.transform.basis
	for k in 3:
		var col: Vector3 = m[k].abs()
		if col[col.max_axis_index()] < col.length() * 0.999:
			return false
	if not inst.find_children("*", "Skeleton3D", true, false).is_empty():
		return false
	var caixa := CMGerador.aabb_de(inst)
	var alvo: Vector3 = (m.inverse() * tam).abs()
	var antes := caixa.size
	for k in 3:
		if antes[k] < 0.001:
			alvo[k] = antes[k]
	if (alvo - antes).abs().length() < 0.002:
		return true
	# A caixa nova: o mesmo centro em X e Z, o mesmo chão.
	var nova := AABB(Vector3(caixa.get_center().x - alvo.x * 0.5, caixa.position.y, caixa.get_center().z - alvo.z * 0.5), alvo)

	var nos: Array = []   # {"no", "xf" (no espaço do modelo), "pai", "malha": bool, "aabb"}
	_juntar(inst, Transform3D.IDENTITY, -1, nos, true)
	var fileiras := _fileiras(nos, caixa)
	for d in nos:
		if d["malha"]:
			d["destinos"] = _destinos(d, caixa, nova)
	for f in fileiras:
		_repetir(f, nos, caixa, nova)
	_aplicar(nos, caixa, nova)
	# Refeito, deixa de ser "a cena tal qual": sem isto o mapa salvo em .tscn guardaria só a referência ao arquivo
	# e a peça voltaria ao tamanho original.
	for d in nos:
		(d["no"] as Node).scene_file_path = ""
	return true


static func _juntar(no: Node, xf: Transform3D, pai: int, r: Array, raiz: bool) -> void:
	var eu := pai
	if no is Node3D:
		var malha: bool = no is MeshInstance3D and (no as MeshInstance3D).mesh != null
		var d := {"no": no, "xf": xf, "pai": pai, "malha": malha, "raiz": raiz, "fora": false}
		if malha:
			d["aabb"] = xf * (no as MeshInstance3D).mesh.get_aabb()
		eu = r.size()
		r.append(d)
	for c in no.get_children():
		_juntar(c, xf * (c as Node3D).transform if c is Node3D else xf, eu, r, false)


## Fileiras de peças iguais, em passo regular num eixo: [{"eixo", "itens": [índices em ordem]}].
static func _fileiras(nos: Array, caixa: AABB) -> Array:
	var r: Array = []
	var usados := {}
	for k in [1, 0, 2]:
		var grupos := {}
		for i in nos.size():
			var d: Dictionary = nos[i]
			if not d["malha"] or d["raiz"] or usados.has(i):
				continue
			var a: AABB = d["aabb"]
			if a.size[k] >= caixa.size[k] * GRANDE:
				continue
			var mi: MeshInstance3D = d["no"]
			var c := a.get_center()
			c[k] = 0.0
			var mat := mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null
			var chave := str([a.size.snapped(Vector3.ONE * 0.001), c.snapped(Vector3.ONE * 0.001), mi.mesh.get_class(), mat.get_instance_id() if mat else 0, d["pai"]])
			if not grupos.has(chave):
				grupos[chave] = []
			grupos[chave].append(i)
		for chave in grupos:
			var itens: Array = grupos[chave]
			if itens.size() < 2:
				continue
			itens.sort_custom(func(x, y): return (nos[x]["aabb"] as AABB).get_center()[k] < (nos[y]["aabb"] as AABB).get_center()[k])
			var passo: float = (nos[itens[1]]["aabb"] as AABB).get_center()[k] - (nos[itens[0]]["aabb"] as AABB).get_center()[k]
			var regular := passo > 0.001
			for n in range(2, itens.size()):
				var p: float = (nos[itens[n]]["aabb"] as AABB).get_center()[k] - (nos[itens[n - 1]]["aabb"] as AABB).get_center()[k]
				regular = regular and absf(p - passo) < passo * 0.05
			# Só um par não é fileira se estiver nas pontas (base e capitel, pés da mesa): aí cada um fica no seu canto.
			if itens.size() == 2 and passo > (nos[itens[0]]["aabb"] as AABB).size[k] * 2.0:
				regular = false
			if not regular:
				continue
			for i in itens:
				usados[i] = true
			r.append({"eixo": k, "itens": itens, "passo": passo})
	return r


## Para onde a peça vai: uma ou mais caixas no espaço do modelo (mais de uma quando um enfeite se repete).
static func _destinos(d: Dictionary, caixa: AABB, nova: AABB) -> Array:
	var a: AABB = d["aabb"]
	var mi: MeshInstance3D = d["no"]
	var de: Vector3 = a.position
	var ate: Vector3 = a.end
	var vezes := [1, 1, 1]
	var vao := [0.0, 0.0, 0.0]
	for k in 3:
		var L: float = caixa.size[k]
		var L2: float = nova.size[k]
		if L < 0.001:
			continue
		var m0: float = a.position[k] - caixa.position[k]
		var m1: float = caixa.end[k] - a.end[k]
		var fracao: float = a.size[k] / L
		var redondo := mi.mesh is SphereMesh
		if fracao >= INTEIRA or (fracao >= GRANDE and not redondo):
			var novo: float = L2 - m0 - m1
			if novo < a.size[k] * 0.25:   # encolheu além das margens: tudo na proporção
				de[k] = nova.position[k] + m0 / L * L2
				ate[k] = nova.end[k] - m1 / L * L2
				continue
			de[k] = nova.position[k] + m0
			ate[k] = nova.end[k] - m1
			if fracao < INTEIRA and mi.mesh is BoxMesh and novo > a.size[k] * REPETE:
				vezes[k] = mini(int(floor(novo / a.size[k] + 0.25)), MAX_COPIAS)
				vao[k] = maxf(minf(m0, m1), 0.0)
		else:
			var lado := minf(a.size[k], L2)
			var centro := _ponto(a.get_center()[k], k, caixa, nova)
			de[k] = clampf(centro - lado * 0.5, nova.position[k], nova.end[k] - lado)
			ate[k] = de[k] + lado
	var r: Array = []
	for i in vezes[0]:
		for j in vezes[1]:
			for n in vezes[2]:
				var mn := Vector3.ZERO
				var mx := Vector3.ZERO
				var idx := [i, j, n]
				for k in 3:
					var larg: float = (ate[k] - de[k] - (vezes[k] - 1) * vao[k]) / vezes[k]
					mn[k] = de[k] + idx[k] * (larg + vao[k])
					mx[k] = mn[k] + larg
				r.append(AABB(mn, mx - mn))
	return r


## Um ponto preso ao que está mais perto: a ponta (X e Z) ou o chão e o alto (Y); no meio, na proporção.
static func _ponto(v: float, k: int, caixa: AABB, nova: AABB) -> float:
	var L: float = caixa.size[k]
	if L < 0.001:
		return v
	var d0: float = v - caixa.position[k]
	var d1: float = caixa.end[k] - v
	if k == 1:
		return nova.position[k] + d0 if d0 <= L * 0.6 else nova.end[k] - d1
	if d0 < L * 0.3:
		return nova.position[k] + d0
	if d1 < L * 0.3:
		return nova.end[k] - d1
	return nova.position[k] + d0 / L * nova.size[k]


## A fileira ganha ou perde peças para manter o passo na medida nova.
static func _repetir(f: Dictionary, nos: Array, caixa: AABB, nova: AABB) -> void:
	var k: int = f["eixo"]
	var itens: Array = f["itens"]
	var passo: float = f["passo"]
	var primeira: AABB = nos[itens[0]]["aabb"]
	var ultima: AABB = nos[itens[-1]]["aabb"]
	var m0: float = primeira.get_center()[k] - caixa.position[k]
	var m1: float = caixa.end[k] - ultima.get_center()[k]
	var util: float = nova.size[k] - m0 - m1
	var n := clampi(int(floor(util / passo + 0.25)) + 1, 1, MAX_COPIAS)
	var centros: Array = []
	if n == 1 or util <= 0.0:
		n = 1
		centros = [nova.position[k] + nova.size[k] * clampf(m0 / maxf(m0 + m1, 0.001), 0.3, 0.7)]
	else:
		for i in n:
			centros.append(nova.position[k] + m0 + util * i / (n - 1))
	var lado: float = minf(primeira.size[k], nova.size[k])
	if n > 1:
		lado = minf(lado, util / (n - 1))
	var molde: Array = nos[itens[0]]["destinos"]
	for i in maxi(n, itens.size()):
		if i >= n:
			nos[itens[i]]["fora"] = true
			continue
		# Cada peça pode já ter virado várias no outro eixo (almofada larga): todas vão para a altura nova.
		var postas: Array = (nos[itens[i]]["destinos"] if i < itens.size() else molde).map(func(c: AABB) -> AABB:
			var q := c
			q.position[k] = centros[i] - lado * 0.5
			q.size[k] = lado
			return q)
		if i < itens.size():
			nos[itens[i]]["destinos"] = postas
			nos[itens[i]]["fora"] = false
		else:
			if not nos[itens[0]].has("mais"):
				nos[itens[0]]["mais"] = []
			nos[itens[0]]["mais"].append_array(postas)


static func _aplicar(nos: Array, caixa: AABB, nova: AABB) -> void:
	var novo_xf: Array = []
	novo_xf.resize(nos.size())
	for i in nos.size():
		var d: Dictionary = nos[i]
		var xf: Transform3D = d["xf"]
		var o := xf.origin
		for k in 3:
			o[k] = _ponto(o[k], k, caixa, nova)
		novo_xf[i] = Transform3D(xf.basis, xf.origin if d["raiz"] else o)
	var sobras: Array = []
	for i in nos.size():
		var d: Dictionary = nos[i]
		var no: Node3D = d["no"]
		var pai_xf: Transform3D = novo_xf[d["pai"]] if d["pai"] >= 0 else Transform3D.IDENTITY
		if not d["raiz"]:
			no.transform = pai_xf.affine_inverse() * novo_xf[i]
		if not d["malha"]:
			continue
		if d["fora"]:
			sobras.append(no)
			continue
		var mi: MeshInstance3D = no
		var original := mi.mesh
		var caixas: Array = d["destinos"] + d.get("mais", [])
		mi.mesh = _malha(original, d["xf"], novo_xf[i], d["aabb"], caixas[0], caixa)
		for c in range(1, caixas.size()):
			var copia := MeshInstance3D.new()
			copia.name = "%s_%d" % [mi.name, c + 1]
			copia.transform = mi.transform
			copia.material_override = mi.material_override
			copia.cast_shadow = mi.cast_shadow
			copia.mesh = _malha(original, d["xf"], novo_xf[i], d["aabb"], caixas[c], caixa)
			for s in mi.get_surface_override_material_count():
				copia.set_surface_override_material(s, mi.get_surface_override_material(s))
			(mi if d["raiz"] else mi.get_parent()).add_child(copia)
			if d["raiz"]:
				copia.transform = Transform3D.IDENTITY
	for no: Node3D in sobras:
		no.get_parent().remove_child(no)
		no.free()


## A malha com os vértices levados da caixa `de` para a caixa `para` (espaço do modelo).
static func _malha(mesh: Mesh, xf: Transform3D, xf2: Transform3D, de: AABB, para: AABB, caixa: AABB) -> ArrayMesh:
	# Malha importada (uma peça só, cheia de detalhe): as bordas não esticam. Primitivas: na proporção.
	var borda := Vector3.ZERO
	if not mesh is PrimitiveMesh:
		var b := BORDA * minf(maxf(caixa.size.x, caixa.size.z), caixa.size.y)
		borda = Vector3(b, b, b)
		borda[0 if caixa.size.x <= caixa.size.z else 2] = 0.0   # na espessura, na proporção
	var esc := Vector3(para.size.x / maxf(de.size.x, 0.0001), para.size.y / maxf(de.size.y, 0.0001), para.size.z / maxf(de.size.z, 0.0001))
	var inv := xf2.affine_inverse()
	var r := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns = arr[Mesh.ARRAY_NORMAL]
		for i in vs.size():
			var p := xf * vs[i]
			for k in 3:
				p[k] = _fatia(p[k], de.position[k], de.end[k], para.position[k], para.end[k], borda[k])
			vs[i] = inv * p
		arr[Mesh.ARRAY_VERTEX] = vs
		if ns != null and borda == Vector3.ZERO:
			var nn: PackedVector3Array = ns
			for i in nn.size():
				var n := xf.basis * nn[i]
				nn[i] = (inv.basis * Vector3(n.x / maxf(esc.x, 0.0001), n.y / maxf(esc.y, 0.0001), n.z / maxf(esc.z, 0.0001))).normalized()
			arr[Mesh.ARRAY_NORMAL] = nn
		var prim := Mesh.PRIMITIVE_TRIANGLES if mesh is PrimitiveMesh else (mesh as ArrayMesh).surface_get_primitive_type(s)
		r.add_surface_from_arrays(prim, arr)
		r.surface_set_material(r.get_surface_count() - 1, mesh.surface_get_material(s))
	return r


## Um eixo das 9 fatias: os primeiros e os últimos `borda` metros andam inteiros, o miolo estica. Encolhendo, tudo na
## proporção (bordas inteiras numa peça menor que o arquivo deformavam o desenho).
static func _fatia(v: float, a0: float, a1: float, b0: float, b1: float, borda: float) -> float:
	var la := a1 - a0
	var lb := b1 - b0
	if la < 0.0001:
		return b0 + (v - a0)
	var e := minf(borda, la * 0.45) if lb > la else 0.0
	if e <= 0.0:
		return b0 + (v - a0) / la * lb
	if v - a0 <= e:
		return b0 + (v - a0)
	if a1 - v <= e:
		return b1 - (a1 - v)
	return b0 + e + (v - a0 - e) / (la - 2.0 * e) * (lb - 2.0 * e)
