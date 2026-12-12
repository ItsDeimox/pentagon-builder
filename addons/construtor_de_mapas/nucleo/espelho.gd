@tool
class_name CMEspelho
extends RefCounted
## Espelho como modificador (o Mirror do Blender). O bloco guarda em `espelho.base` a malha que se edita e, em
## `malha`, sempre o resultado inteiro: jogo, colisão, recorte e export leem a peça já espelhada sem saber do
## modificador. `base` e `antes` usam as mesmas coordenadas normalizadas de `malha` (a caixa do resultado), então
## mover, girar e redimensionar o bloco levam tudo junto.
##
## espelho = {eixos: ["x"...], ref: "pivo"|"mundo", base: {v, f}, lado: {x: 1|-1}, mat: {face_base: material},
## suave: {face_base: true}, antes: a malha de antes do espelho, editado: bool, caixa: assinatura (ref mundo)}
##
## O plano passa pelo pivô do bloco (o centro, com os eixos do bloco) ou pela origem do mundo (eixos do mundo).

const EIXOS := ["x", "y", "z"]
const REFS := ["pivo", "mundo"]
const INDICE := {"x": 0, "y": 1, "z": 2}


static func tem(b: Dictionary) -> bool:
	return typeof(b.get("espelho")) == TYPE_DICTIONARY


static func eixos(b: Dictionary) -> Array:
	return b["espelho"]["eixos"] if tem(b) else []


static func referencia(b: Dictionary) -> String:
	return str(b["espelho"].get("ref", "pivo")) if tem(b) else "pivo"


## A malha que se edita: a base do espelho, ou a própria malha do bloco.
static func malha_editavel(b: Dictionary) -> Dictionary:
	if tem(b):
		return b["espelho"]["base"]
	return b.get("malha", {})


## O referencial do plano no mundo: {o: ponto por onde passam os planos, b: os eixos}.
static func quadro(b: Dictionary, ref: String = "") -> Dictionary:
	if (ref if ref != "" else referencia(b)) == "mundo":
		return {"o": Vector3.ZERO, "b": Basis.IDENTITY}
	return {"o": CMMapa.aabb_bloco(b).get_center(), "b": Basis(Vector3.UP, CMFormas.giro_no(b))}


# --- ligar, mudar, tirar -------------------------------------------------------

## Liga, muda ou tira o espelho de `b`. Sem eixos, tira. Devolve "" ou o motivo de não dar.
static func definir(b: Dictionary, lista: Array, ref: String) -> String:
	var novos: Array = EIXOS.filter(func(e): return lista.has(e))
	if novos.is_empty():
		remover(b)
		return ""
	if not b.has("malha"):
		b["malha"] = CMMalha.de_forma(str(b.get("forma", "caixa")), int(b.get("degraus", 0)), CMFormas.dims_locais(b))
		b.erase("modelo")
	var q := quadro(b, ref)
	var esp: Dictionary = b["espelho"] if tem(b) else {}
	# Enquanto a base não foi editada, mudar eixos ou referência parte de novo da peça original: ligar e desligar um
	# eixo não vai comendo a peça.
	var do_zero := esp.is_empty() or not bool(esp.get("editado", false))
	var origem: Dictionary = b["malha"]
	var mats: Dictionary = _dicio(b.get("mat_faces"))
	var suaves: Dictionary = _dicio(_dicio(b.get("suave")).get("faces"))
	if not esp.is_empty():
		if do_zero:
			origem = esp["antes"]["malha"]
			mats = esp["antes"].get("mat", {})
			suaves = esp["antes"].get("suave", {})
		else:
			origem = esp["base"]
			mats = esp.get("mat", {})
			suaves = esp.get("suave", {})
	var antes: Dictionary = esp.get("antes", {"malha": origem, "mat": mats, "suave": suaves}).duplicate(true)

	var pts := _para_quadro(b, origem["v"], q)
	var faces: Array = origem["f"].duplicate(true)
	var base := {"v": _listas(pts), "f": faces}
	var lado := {}
	for e in novos:
		var k: int = INDICE[e]
		var tol := _tol(b)
		var mais: bool = base["v"].any(func(v): return v[k] > tol)
		var menos: bool = base["v"].any(func(v): return v[k] < -tol)
		if not mais and not menos:
			return "A peça está inteira no plano do espelho %s" % e.to_upper()
		lado[e] = -1 if menos and not mais else 1
		if mais and menos:
			# Atravessa o plano: corta e fica com o lado positivo (a outra metade passa a ser o reflexo dele).
			var normal := Vector3.ZERO
			normal[k] = 1.0
			var r := CMMalha.cortar_plano(base, Vector3.ZERO, normal, Vector3.ONE, "positivo")
			if r.has("erro"):
				return str(r["erro"])
			base = {"v": r["v"], "f": r["f"]}
	var novo := {"eixos": novos, "ref": ref if REFS.has(ref) else "pivo", "lado": lado, "editado": not do_zero, "antes": antes}
	var pontos_base: Array = base["v"].map(func(v): return Vector3(v[0], v[1], v[2]))
	novo["mat"] = _herdar(origem, pts, base, pontos_base, mats)
	novo["suave"] = _herdar(origem, pts, base, pontos_base, suaves)
	novo["base"] = {"v": base["v"], "f": base["f"]}
	b["espelho"] = novo
	# A base e o `antes` passam a ser normalizados pela caixa do resultado.
	_escrever(b, pontos_base, _para_quadro(b, antes["malha"]["v"], q), q)
	return ""


## "Aplicar": o resultado vira a malha de verdade do bloco e o modificador sai.
static func aplicar(b: Dictionary) -> void:
	b.erase("espelho")


## Desligar: fica a base (como no Blender). Se ninguém editou a base, a peça volta a ser a de antes do espelho.
static func remover(b: Dictionary) -> void:
	if not tem(b):
		return
	var esp: Dictionary = b["espelho"]
	var q := quadro(b)
	var voltar := not bool(esp.get("editado", false))
	var fonte: Dictionary = esp["antes"]["malha"] if voltar else esp["base"]
	var mats: Dictionary = esp["antes"].get("mat", {}) if voltar else esp.get("mat", {})
	var suaves: Dictionary = esp["antes"].get("suave", {}) if voltar else esp.get("suave", {})
	var pts := _para_quadro(b, fonte["v"], q)
	b.erase("espelho")
	b["malha"] = {"v": fonte["v"], "f": fonte["f"].duplicate(true)}
	_por_caixa(b, b["malha"], _do_quadro(pts, q))
	_por_materiais(b, mats, suaves)


# --- o resultado ---------------------------------------------------------------

## Espelha pontos (no referencial do plano, em metros) e faces pelos `lista` eixos: {v, f, origem}. Os vértices no
## plano são os mesmos dos dois lados (soldados) e as faces inteiras nele (ficariam dentro da peça) saem.
static func avaliar(pts: Array, faces: Array, lista: Array, tol: float) -> Dictionary:
	var v: Array = pts.duplicate()
	var f: Array = []
	var origem: Array = []
	for i in faces.size():
		f.append(faces[i].duplicate())
		origem.append(i)
	for e in lista:
		var k: int = INDICE[e]
		var par := {}
		for i in v.size():
			if absf(v[i][k]) <= tol:
				v[i][k] = 0.0
		var total := f.size()
		var ficam: Array = []
		var ficam_origem: Array = []
		var reflexos: Array = []
		var reflexos_origem: Array = []
		for fi in total:
			var face: Array = f[fi]
			if face.all(func(i): return v[i][k] == 0.0):
				continue
			ficam.append(face)
			ficam_origem.append(origem[fi])
			var outra: Array = []
			for i in face:
				if v[i][k] == 0.0:
					outra.append(i)
					continue
				if not par.has(i):
					var p: Vector3 = v[i]
					p[k] = -p[k]
					par[i] = v.size()
					v.append(p)
				outra.append(par[i])
			outra.reverse()
			reflexos.append(outra)
			reflexos_origem.append(origem[fi])
		f = ficam + reflexos
		origem = ficam_origem + reflexos_origem
	# Só os vértices usados.
	var novo := {}
	var usados: Array = []
	for face in f:
		for j in face.size():
			var i: int = face[j]
			if not novo.has(i):
				novo[i] = usados.size()
				usados.append(v[i])
			face[j] = novo[i]
	return {"v": usados, "f": f, "origem": origem}


## A malha inteira (normalizada na caixa atual de `b`) para uma base em prévia: o que os gestos do modo edição
## mostram enquanto ainda não gravaram.
static func previa(b: Dictionary, base: Dictionary) -> Dictionary:
	if not tem(b):
		return base
	var q := quadro(b)
	var pts := _para_quadro(b, base["v"], q)
	var esp: Dictionary = b["espelho"]
	_prender(b, pts, base["f"], _para_quadro(b, esp["base"]["v"], q), esp["base"]["f"])
	var r := avaliar(pts, base["f"], eixos(b), _tol(b))
	if r["f"].is_empty():
		return base
	return {"v": _normalizar(b, _do_quadro(r["v"], q)), "f": r["f"]}


## Os planos do espelho no espaço da malha do bloco já em metros (origem no centro da caixa, eixos do bloco).
static func planos_locais(b: Dictionary) -> Array:
	if not tem(b):
		return []
	var q := quadro(b)
	var inv := Basis(Vector3.UP, CMFormas.giro_no(b)).inverse()
	var o: Vector3 = inv * (q["o"] - CMMapa.aabb_bloco(b).get_center())
	return eixos(b).map(func(e): return {"o": o, "n": (inv * (q["b"] as Basis)[INDICE[e]]).normalized()})


## A prévia de um gesto de objeto com o plano na origem do mundo: o bloco como ficaria se a metade recebesse `xf`
## (no mundo) e o reflexo fosse refeito. Devolve uma cópia de `b` com a malha (no referencial `no`, o do desenho
## antes do gesto, levado por `xf`; em unidades de `dims_locais`) e os materiais dela; vazio se não sobra peça.
static func previa_mundo(b: Dictionary, xf: Transform3D, no: Transform3D) -> Dictionary:
	var esp: Dictionary = b["espelho"]
	var pts: Array = mundo_de(b, esp["base"]["v"]).map(func(p): return xf * p)
	var r := avaliar(pts, esp["base"]["f"], eixos(b), _tol(b))
	if r["f"].is_empty():
		return {}
	var inv := (xf * no).affine_inverse()
	var tam := CMFormas.dims_locais(b).max(Vector3.ONE * 0.01)
	var copia := b.duplicate()
	if typeof(b.get("suave")) == TYPE_DICTIONARY:
		copia["suave"] = b["suave"].duplicate(true)
	copia["malha"] = {"v": _listas(r["v"].map(func(p): return (inv * p) / tam)), "f": r["f"]}
	_por_origem(copia, r["origem"], esp)
	return copia


## Antes de um comando de malha: põe a base no lugar da malha (na mesma caixa) e devolve o que `fechar` precisa.
static func abrir(b: Dictionary) -> Dictionary:
	var esp: Dictionary = b["espelho"]
	var q := quadro(b)
	var guardado := {"malha": b.get("malha"), "mat": _dicio(b.get("mat_faces")), "suave": _dicio(_dicio(b.get("suave")).get("faces"))}
	var a := {"q": q, "guardado": guardado, "min": b["min"], "max": b["max"],
			"base": mundo_de(b, esp["base"]["v"]), "faces": esp["base"]["f"].duplicate(true),
			"antes": mundo_de(b, esp["antes"]["malha"]["v"])}
	# Materiais por face do resultado → da base (a face original manda; a refletida vale se a original não tem).
	var r := avaliar(_para_quadro(b, esp["base"]["v"], q), esp["base"]["f"], esp["eixos"], _tol(b))
	var mats := {}
	var suaves := {}
	for i in range(r["origem"].size() - 1, -1, -1):
		var o := str(r["origem"][i])
		if guardado["mat"].has(str(i)):
			mats[o] = guardado["mat"][str(i)]
		if guardado["suave"].has(str(i)):
			suaves[o] = true
	b["malha"] = esp["base"].duplicate(true)
	_por_materiais(b, mats, suaves)
	a["base_mat"] = mats
	a["base_suave"] = suaves
	return a


## Desfaz o `abrir` (o comando falhou, ou o histórico vai guardar o mapa como ele estava).
static func repor(b: Dictionary, a: Dictionary) -> void:
	var g: Dictionary = a["guardado"]
	b["malha"] = g["malha"]
	b["min"] = a["min"]
	b["max"] = a["max"]
	_por_materiais(b, g["mat"], g["suave"])


## Depois do comando (a base nova está em `b.malha`): prende o que passou do plano e refaz base e resultado.
## Falso (e nada muda) se não sobraria peça: tudo foi parar no plano, ou a base ficou sem face.
static func fechar(b: Dictionary, a: Dictionary) -> bool:
	var esp: Dictionary = b["espelho"]
	var q: Dictionary = a["q"]
	var nova: Dictionary = b["malha"]
	var antiga := _ao_quadro(a["base"], q)
	var antiga_faces: Array = a["faces"]
	var mats: Dictionary = _dicio(b.get("mat_faces"))
	var suaves: Dictionary = _dicio(_dicio(b.get("suave")).get("faces"))
	# O comando pode não ter tocado na malha (só leu): devolve tudo como estava.
	if str(nova) == str(esp["base"]) and str(mats) == str(a["base_mat"]) and str(suaves) == str(a["base_suave"]):
		repor(b, a)
		return true
	var tol := _tol(b)
	var pts := _para_quadro(b, nova["v"], q)
	var mesma := pts.size() == antiga.size() and str(nova["f"]) == str(antiga_faces)
	_prender(b, pts, nova["f"], antiga, antiga_faces)
	var mudou := not mesma or range(pts.size()).any(func(i): return pts[i].distance_to(antiga[i]) > tol)
	if avaliar(pts, nova["f"], esp["eixos"], tol)["f"].is_empty():
		repor(b, a)
		return false
	var antes_pts := _ao_quadro(a["antes"], q)
	esp["editado"] = bool(esp.get("editado", false)) or mudou
	esp["base"] = {"v": _listas(pts), "f": nova["f"].duplicate(true)}
	esp["mat"] = mats
	esp["suave"] = suaves
	_escrever(b, pts, antes_pts, q)
	return true


## O recorte do espelho (o "Clipping" do Blender): ninguém atravessa o plano e, quando só se moveu (mesmas
## faces), quem estava na emenda continua nela, a menos que a peça inteira tenha saído do lugar.
static func _prender(b: Dictionary, pts: Array, faces: Array, antiga: Array, antiga_faces: Array) -> void:
	var esp: Dictionary = b["espelho"]
	var tol := _tol(b)
	var mesma := pts.size() == antiga.size() and str(faces) == str(antiga_faces)
	var todos := mesma and range(pts.size()).all(func(i): return pts[i].distance_to(antiga[i]) > tol)
	var lado: Dictionary = esp.get("lado", {})
	for e in esp["eixos"]:
		var k: int = INDICE[e]
		var s := float(lado.get(e, 1))
		for i in pts.size():
			if mesma and not todos and absf(antiga[i][k]) <= tol:
				pts[i][k] = 0.0
			elif not todos and pts[i][k] * s < 0.0:
				pts[i][k] = 0.0


## Recoloca a base no lugar da malha (depois de o histórico copiar o mapa como estava).
static func reabrir(b: Dictionary, a: Dictionary) -> void:
	b["malha"] = b["espelho"]["base"].duplicate(true)
	_por_materiais(b, a["base_mat"], a["base_suave"])


## Recalcula o resultado a partir da base (o espelho na origem do mundo depois de o bloco andar; materiais).
static func recalcular(b: Dictionary) -> void:
	if not tem(b):
		return
	var q := quadro(b)
	var esp: Dictionary = b["espelho"]
	_escrever(b, _para_quadro(b, esp["base"]["v"], q), _para_quadro(b, esp["antes"]["malha"]["v"], q), q)


## Assinatura da caixa: com o plano na origem do mundo, mudou a caixa = recalcular.
static func assinatura(b: Dictionary) -> String:
	return "%s|%s|%s" % [b.get("min"), b.get("max"), b.get("giro", 0)]


# --- contas --------------------------------------------------------------------

## Escreve o resultado, a base e o `antes` (pontos no referencial `q`) normalizados pela caixa do resultado.
static func _escrever(b: Dictionary, base: Array, antes: Array, q: Dictionary) -> void:
	var esp: Dictionary = b["espelho"]
	var r := avaliar(base, esp["base"]["f"], esp["eixos"], _tol(b))
	# A base com os vértices da emenda exatamente no plano.
	var pts: Array = base.duplicate()
	for e in esp["eixos"]:
		var k: int = INDICE[e]
		for i in pts.size():
			if absf(pts[i][k]) <= _tol(b):
				pts[i][k] = 0.0
	var mundo := _do_quadro(r["v"], q)
	var cheia := {"v": [], "f": r["f"]}
	b["malha"] = cheia
	_por_caixa(b, cheia, mundo)
	esp["base"] = {"v": _normalizar(b, _do_quadro(pts, q)), "f": esp["base"]["f"]}
	esp["antes"]["malha"] = {"v": _normalizar(b, _do_quadro(antes, q)), "f": esp["antes"]["malha"]["f"]}
	_por_origem(b, r["origem"], esp)
	if esp["ref"] == "mundo":
		esp["caixa"] = assinatura(b)
	else:
		esp.erase("caixa")


## Põe a caixa do bloco em volta dos pontos do mundo e grava `m.v` normalizado nela.
static func _por_caixa(b: Dictionary, m: Dictionary, mundo: Array) -> void:
	var inv := Basis(Vector3.UP, CMFormas.giro_no(b)).inverse()
	var mn := Vector3.INF
	var mx := -Vector3.INF
	for p in mundo:
		var l: Vector3 = inv * p
		mn = mn.min(l)
		mx = mx.max(l)
	var tam := (mx - mn).max(Vector3.ONE * 0.01)
	var centro := inv.inverse() * ((mn + mx) * 0.5)
	var pegada := Vector3(tam.z, tam.y, tam.x) if CMFormas.quadrante_impar(b) else tam
	b["min"] = CMMapa.arr((centro - pegada * 0.5).snapped(Vector3.ONE * 0.0001))
	b["max"] = CMMapa.arr((centro + pegada * 0.5).snapped(Vector3.ONE * 0.0001))
	m["v"] = _normalizar(b, mundo)


## Materiais e sombreado de cada face do resultado, herdados da face da base de onde ela veio (`origem`).
static func _por_origem(b: Dictionary, origem: Array, esp: Dictionary) -> void:
	var mats := {}
	var suaves := {}
	for i in origem.size():
		var o := str(origem[i])
		if esp.get("mat", {}).has(o):
			mats[str(i)] = esp["mat"][o]
		if esp.get("suave", {}).has(o):
			suaves[str(i)] = true
	_por_materiais(b, mats, suaves)


static func _por_materiais(b: Dictionary, mats: Dictionary, suaves: Dictionary) -> void:
	if mats.is_empty():
		b.erase("mat_faces")
	else:
		b["mat_faces"] = mats.duplicate(true)
	if typeof(b.get("suave")) == TYPE_DICTIONARY and b["suave"].has("faces"):
		if suaves.is_empty():
			b.erase("suave")
		else:
			b["suave"]["faces"] = suaves.duplicate()


static func _normalizar(b: Dictionary, mundo: Array) -> Array:
	var centro := CMMapa.aabb_bloco(b).get_center()
	var inv := Basis(Vector3.UP, CMFormas.giro_no(b)).inverse()
	var tam := CMFormas.dims_locais(b).max(Vector3.ONE * 0.01)
	return mundo.map(func(p):
		var l: Vector3 = (inv * (p - centro)) / tam
		return [snappedf(l.x, 0.00001), snappedf(l.y, 0.00001), snappedf(l.z, 0.00001)])


static func mundo_de(b: Dictionary, v: Array) -> Array:
	var centro := CMMapa.aabb_bloco(b).get_center()
	var rot := Basis(Vector3.UP, CMFormas.giro_no(b))
	var tam := CMFormas.dims_locais(b)
	return v.map(func(p): return centro + rot * (Vector3(p[0], p[1], p[2]) * tam))


static func _ao_quadro(mundo: Array, q: Dictionary) -> Array:
	var inv: Basis = (q["b"] as Basis).inverse()
	return mundo.map(func(p): return inv * (p - q["o"]))


static func _para_quadro(b: Dictionary, v: Array, q: Dictionary) -> Array:
	return _ao_quadro(mundo_de(b, v), q)


static func _do_quadro(pts: Array, q: Dictionary) -> Array:
	return pts.map(func(p): return q["o"] + q["b"] * p)


static func _listas(pts: Array) -> Array:
	return pts.map(func(p): return [p.x, p.y, p.z])


static func _tol(b: Dictionary) -> float:
	var t := CMMapa.aabb_bloco(b).size
	return maxf(0.001, maxf(t.x, maxf(t.y, t.z)) * 0.0001)


static func _dicio(x) -> Dictionary:
	return x.duplicate(true) if typeof(x) == TYPE_DICTIONARY else {}


## Leva um dicionário por face (materiais, suave) da malha `origem` para a `base` recortada dela.
static func _herdar(origem: Dictionary, pts: Array, base: Dictionary, pontos_base: Array, por_face: Dictionary) -> Dictionary:
	if por_face.is_empty():
		return {}
	var a := {"v": _listas(pts), "f": origem["f"]}
	var n := {"v": _listas(pontos_base), "f": base["f"]}
	return CMMalha.remapear_materiais(a, n, por_face)
