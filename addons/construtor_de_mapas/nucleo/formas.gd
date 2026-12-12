@tool
class_name CMFormas
extends RefCounted
## Geometria das formas de gray box: malha e colisão, em espaço local (centro do bloco).

const FORMAS := ["caixa", "cunha", "escada", "cilindro", "esfera", "plano", "vao"]
const NOMES := {"caixa": "Caixa", "cunha": "Cunha", "escada": "Escada", "cilindro": "Cilindro", "esfera": "Esfera", "plano": "Plano", "vao": "Vão"}
const TAMANHO_PADRAO := {"caixa": [2, 2, 2], "cunha": [2, 1, 2], "escada": [2, 2, 3], "cilindro": [1, 3, 1], "esfera": [2, 2, 2], "plano": [2, 0.02, 2], "vao": [2, 2.5, 1]}
const ALTURA_DEGRAU := 0.25
const LADOS_CILINDRO := 20
## O plano é uma face só, no meio de uma caixa desta espessura (a colisão, e o que as alças e o clique pegam).
const ESPESSURA_PLANO := 0.02


## O eixo mais fino de `tam` (0 X, 1 Y, 2 Z; no empate fica o Y): o plano é perpendicular a ele, deitado (chão) quando
## é o Y e em pé (parede fina) quando é o X ou o Z.
static func eixo_fino(tam: Vector3) -> int:
	if tam.y <= tam.x and tam.y <= tam.z:
		return 1
	return 0 if tam.x <= tam.z else 2


## O bloco subtrai dos outros (como o Vão)? Qualquer forma pode: `"negativo": true`. A forma
## "vao" é uma caixa negativa de antes e continua valendo.
static func negativo(b: Dictionary) -> bool:
	return str(b.get("forma", "")) == "vao" or bool(b.get("negativo", false))


## Modo Subtrair: os blocos de `ids` (em `blocos`) que entram em outro bloco sólido (encostar não conta) e por isso
## viram recorte. Peças com modelo ficam de fora (porta e janela já furam pelo Encaixe automático).
static func que_entram(blocos: Array, ids: Array) -> Array:
	var r: Array = []
	for b in blocos:
		if not ids.has(str(b.get("id", ""))) or str(b.get("forma", "")) == "vao" or not (b.get("modelo", {}) as Dictionary).is_empty():
			continue
		var a := CMMapa.aabb_bloco(b).grow(-0.01)
		for o in blocos:
			if not ids.has(str(o.get("id", ""))) and not negativo(o) and a.intersects(CMMapa.aabb_bloco(o)):
				r.append(str(b["id"]))
				break
	return r


## O negativo está dentro de outro negativo (é filho dele no Explorador)? Aí ele não corta os positivos: ele
## tira do cortador do pai (CSG em subtração dentro de subtração: a matéria volta onde o filho está).
static func negativo_filho(dados: Dictionary, b: Dictionary) -> bool:
	if not negativo(b):
		return false
	var pai := str(b.get("pai", ""))
	if pai == "":
		return false
	for o in dados.get("blocos", []):
		if str(o.get("id", "")) == pai:
			return negativo(o)
	return false


## O cortador do negativo `b`: as caixas dele (`cheia`: só a caixa que o envolve) menos o cortador dos
## negativos filhos, que devolvem a matéria. Só os negativos filhos diretos entram (cada um já leva os dele).
static func cortador(dados: Dictionary, b: Dictionary, cheia: bool = false, vistos: Dictionary = {}) -> Array:
	var partes: Array = [CMMapa.aabb_bloco(b)] if cheia else caixas_negativas(b)
	var id := str(b.get("id", ""))
	if id == "" or vistos.has(id):
		return partes
	vistos[id] = true
	for c in dados.get("blocos", []):
		if str(c.get("pai", "")) == id and negativo(c):
			var sub := cortador(dados, c, cheia, vistos)
			var novas: Array = []
			for p in partes:
				if typeof(p) == TYPE_DICTIONARY:
					novas.append(p)   # pai girado: os filhos não devolvem a matéria dele (só os retos)
				else:
					novas.append_array(caixas_furadas(p, sub))
			partes = novas
	return partes


## O bloco `b` está dentro de `pai_id` (em qualquer nível da hierarquia)?
static func e_filho_de(dados: Dictionary, b: Dictionary, pai_id: String) -> bool:
	var vistos := {}
	var atual := str(b.get("pai", ""))
	while atual != "" and not vistos.has(atual):
		if atual == pai_id:
			return true
		vistos[atual] = true
		var o := {}
		for l in ["blocos", "grupos"]:
			for x in dados.get(l, []):
				if str(x.get("id", "")) == atual:
					o = x
		atual = str(o.get("pai", ""))
	return false


## Posição de cada objeto na lista do Explorador (de cima para baixo; o que está dentro de um grupo ou bloco
## vem na vez dele): id → índice. É a ordem da CSG: um negativo só corta o que vem antes dele.
static func ordem_arvore(dados: Dictionary) -> Dictionary:
	var listas := ["grupos", "blocos", "tracos", "pinceladas", "esculturas"]
	var existe := {}
	for l in listas:
		for o in dados.get(l, []):
			existe[str(o.get("id", ""))] = true
	var filhos := {}
	var raizes: Array = []
	for l in listas:
		for o in dados.get(l, []):
			var pai := str(o.get("pai", ""))
			if pai == "" or not existe.has(pai):
				raizes.append(str(o["id"]))
			else:
				if not filhos.has(pai):
					filhos[pai] = []
				filhos[pai].append(str(o["id"]))
	var ordem := {}
	var pilha: Array = raizes.duplicate()
	pilha.reverse()
	while not pilha.is_empty():
		var id: String = pilha.pop_back()
		if ordem.has(id):
			continue
		ordem[id] = ordem.size()
		var fs: Array = filhos.get(id, [])
		for i in range(fs.size() - 1, -1, -1):
			pilha.append(fs[i])
	return ordem


## Caixas (mundo) que o bloco negativo recorta: a escada recorta degrau a degrau;
## cunha e cilindro recortam a caixa que os envolve.
static func caixas_negativas(b: Dictionary) -> Array:
	var a := CMMapa.aabb_bloco(b)
	if str(b.get("forma", "")) != "escada":
		if giro_livre(b):
			return [caixa_orientada(b)]   # girado de verdade (30°…): o corte segue a caixa girada, não a AABB
		return [a]
	var xf := Transform3D(Basis(Vector3.UP, giro_no(b)), a.get_center())
	var r: Array = []
	for c: AABB in degraus(tamanho_local(b), int(b.get("degraus", 0))):
		r.append(xf * c)
	return r


## O negativo girado como caixa orientada: {"c": centro, "h": meia medida local, "g": giro (rad), "aabb": a AABB que a
## envolve já girada}. Entra nas listas de vãos no lugar da AABB (quem não sabe orientar usa `envoltorio`).
static func caixa_orientada(b: Dictionary) -> Dictionary:
	var c := CMMapa.aabb_bloco(b).get_center()
	var h := tamanho_local(b) * 0.5
	var g := giro_no(b)
	var rot := Basis(Vector3.UP, g)
	var env := AABB(c, Vector3.ZERO)
	for i in 8:
		env = env.expand(c + rot * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	return {"c": c, "h": h, "g": g, "aabb": env}


## Um vão da lista: AABB reta ou caixa orientada (Dictionary)? `envoltorio` é sempre a AABB do mundo.
static func envoltorio(v) -> AABB:
	return v["aabb"] if typeof(v) == TYPE_DICTIONARY else v


static func ha_orientado(vaos: Array) -> bool:
	for v in vaos:
		if typeof(v) == TYPE_DICTIONARY:
			return true
	return false


## O ponto do mundo está dentro do vão (com folga `f`)?
static func vao_contem(v, p: Vector3, f: float = 0.0) -> bool:
	if typeof(v) != TYPE_DICTIONARY:
		return (v as AABB).grow(f).has_point(p)
	var l: Vector3 = Basis(Vector3.UP, v["g"]).inverse() * (p - v["c"])
	var h: Vector3 = v["h"]
	return absf(l.x) <= h.x + f and absf(l.y) <= h.y + f and absf(l.z) <= h.z + f


## Caixa e vão são simétricos (sem malha editável): em múltiplos de 90° não precisam girar.
static func simetrica(b: Dictionary) -> bool:
	return str(b.get("forma", "caixa")) in ["caixa", "vao"] and not b.has("malha")


## Giro do bloco em graus, 0 a 360. Pode ser qualquer ângulo (Ctrl ao girar).
static func giro_graus(b: Dictionary) -> float:
	return fposmod(float(b.get("giro", 0)), 360.0)


## O giro está longe de um múltiplo de 90°? Aí a caixa fica girada de verdade, e o mapa guarda o
## retângulo de antes do giro. (Nos múltiplos de 90° o retângulo guardado já é o da planta.)
static func giro_livre(b: Dictionary) -> bool:
	return absf(wrapf(giro_graus(b), -45.0, 45.0)) > 0.01


static func quadrante_impar(b: Dictionary) -> bool:
	return int(round(giro_graus(b) / 90.0)) % 2 == 1


## Dimensões no referencial do próprio bloco (antes de girar), seja qual for a forma.
static func dims_locais(b: Dictionary) -> Vector3:
	var t := CMMapa.aabb_bloco(b).size
	return Vector3(t.z, t.y, t.x) if quadrante_impar(b) else t


## Tamanho no espaço local: com giro de 90° ou 270°, X e Z trocam. Caixa e vão em múltiplos de
## 90° não precisam: são simétricos e já guardam o retângulo da planta.
static func tamanho_local(b: Dictionary) -> Vector3:
	if simetrica(b) and not giro_livre(b):
		return CMMapa.aabb_bloco(b).size
	return dims_locais(b)


## Rotação aplicada ao nó do bloco (caixa e vão só giram quando o ângulo não é múltiplo de 90°).
static func giro_no(b: Dictionary) -> float:
	if simetrica(b) and not giro_livre(b):
		return 0.0
	return deg_to_rad(giro_graus(b))


## Ângulo guardado: inteiro quando é inteiro (mapas antigos e JSON ficam iguais), senão com 2 casas.
static func giro_guardar(graus: float) -> Variant:
	var g := snappedf(fposmod(graus, 360.0), 0.01)
	if g >= 360.0:
		g = 0.0
	return int(g) if is_equal_approx(g, roundf(g)) else g


## Recorta B de A. Devolve até 6 caixas que cobrem A menos B.
static func subtrair(a: AABB, b: AABB) -> Array:
	var i := a.intersection(b)
	if not i.has_volume():
		return [a]
	var r: Array = []
	var amn := a.position
	var amx := a.end
	var imn := i.position
	var imx := i.end
	_add(r, Vector3(amn.x, amn.y, amn.z), Vector3(imn.x, amx.y, amx.z))
	_add(r, Vector3(imx.x, amn.y, amn.z), Vector3(amx.x, amx.y, amx.z))
	_add(r, Vector3(imn.x, amn.y, amn.z), Vector3(imx.x, imn.y, amx.z))
	_add(r, Vector3(imn.x, imx.y, amn.z), Vector3(imx.x, amx.y, amx.z))
	_add(r, Vector3(imn.x, imn.y, amn.z), Vector3(imx.x, imx.y, imn.z))
	_add(r, Vector3(imn.x, imn.y, imx.z), Vector3(imx.x, imx.y, amx.z))
	return r


static func _add(r: Array, mn: Vector3, mx: Vector3) -> void:
	var s := mx - mn
	if s.x > 0.001 and s.y > 0.001 and s.z > 0.001:
		r.append(AABB(mn, s))


## Caixas (em coordenadas do mundo) de uma caixa depois de furada pelos vãos.
static func caixas_furadas(bloco: AABB, vaos: Array) -> Array:
	var partes: Array = [bloco]
	for v in vaos:
		if typeof(v) == TYPE_DICTIONARY:
			continue   # caixa orientada: só a CSG corta (o gerador cai nela quando há uma)
		var novas: Array = []
		for p in partes:
			novas.append_array(subtrair(p, v))
		partes = novas
	return partes


# --- malhas ------------------------------------------------------------------

## Malha local. Para "caixa", `caixas` traz as partes (locais) depois dos vãos.
static func malha(forma: String, tam: Vector3, caixas: Array = [], n_degraus: int = 0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := tam * 0.5
	match forma:
		"cunha":
			_cunha(st, h)
		"escada":
			for c in degraus(tam, n_degraus):
				_caixa(st, c)
		"cilindro":
			_cilindro(st, h)
		"esfera":
			return CMMalha.malha_3d(CMMalha.esfera(), tam, {"angulo": CMMalha.ANGULO_SUAVE_ESFERA})
		"plano":
			return CMMalha.malha_3d(CMMalha.dois_lados(CMMalha.plano(eixo_fino(tam))), tam)
		_:
			if caixas.is_empty():
				_caixa(st, AABB(-h, tam))
			else:
				for c in caixas:
					_caixa(st, c)
	st.index()
	return st.commit()


## `n_degraus` 0 = automático (um degrau a cada ALTURA_DEGRAU de altura).
static func degraus(tam: Vector3, n_degraus: int = 0) -> Array:
	var h := tam * 0.5
	var n := clampi(n_degraus, 1, 64) if n_degraus > 0 else maxi(1, int(round(tam.y / ALTURA_DEGRAU)))
	var sh := tam.y / n
	var sd := tam.z / n
	var r: Array = []
	for i in n:
		var mn := Vector3(-h.x, -h.y, -h.z + i * sd)
		var mx := Vector3(h.x, -h.y + (i + 1) * sh, h.z)
		r.append(AABB(mn, mx - mn))
	return r


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# Godot usa sentido horário para a face da frente.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.x + p.z, p.y))
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)


static func _caixa(st: SurfaceTool, c: AABB) -> void:
	var mn := c.position
	var mx := c.end
	var p := [
		Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mn.y, mx.z), Vector3(mn.x, mn.y, mx.z),
		Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z),
	]
	_quad(st, p[0], p[1], p[2], p[3], Vector3.DOWN)
	_quad(st, p[4], p[5], p[6], p[7], Vector3.UP)
	_quad(st, p[0], p[1], p[5], p[4], Vector3.FORWARD)
	_quad(st, p[3], p[2], p[6], p[7], Vector3.BACK)
	_quad(st, p[0], p[3], p[7], p[4], Vector3.LEFT)
	_quad(st, p[1], p[2], p[6], p[5], Vector3.RIGHT)


## Cunha: baixa em -Z, alta em +Z.
static func _cunha(st: SurfaceTool, h: Vector3) -> void:
	var a := Vector3(-h.x, -h.y, -h.z)
	var b := Vector3(h.x, -h.y, -h.z)
	var c := Vector3(h.x, -h.y, h.z)
	var d := Vector3(-h.x, -h.y, h.z)
	var e := Vector3(h.x, h.y, h.z)
	var f := Vector3(-h.x, h.y, h.z)
	_quad(st, a, b, c, d, Vector3.DOWN)
	_quad(st, d, c, e, f, Vector3.BACK)
	var n := (b - a).cross(f - a).normalized()
	if n.y < 0:
		n = -n
	_quad(st, a, b, e, f, n)
	_tri(st, a, d, f, Vector3.LEFT)
	_tri(st, b, c, e, Vector3.RIGHT)


static func pontos_cunha(h: Vector3) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	])


static func _cilindro(st: SurfaceTool, h: Vector3) -> void:
	var n := LADOS_CILINDRO
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * h.x, 0, sin(a0) * h.z)
		var p1 := Vector3(cos(a1) * h.x, 0, sin(a1) * h.z)
		var nm := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		_quad(st, p0 + Vector3(0, -h.y, 0), p1 + Vector3(0, -h.y, 0), p1 + Vector3(0, h.y, 0), p0 + Vector3(0, h.y, 0), nm)
		_tri(st, Vector3(0, h.y, 0), p0 + Vector3(0, h.y, 0), p1 + Vector3(0, h.y, 0), Vector3.UP)
		_tri(st, Vector3(0, -h.y, 0), p0 + Vector3(0, -h.y, 0), p1 + Vector3(0, -h.y, 0), Vector3.DOWN)


# --- colisão -----------------------------------------------------------------

## Lista de [Shape3D, Transform3D] no espaço local.
static func colisoes(forma: String, tam: Vector3, caixas: Array = [], n_degraus: int = 0) -> Array:
	var h := tam * 0.5
	var r: Array = []
	match forma:
		"vao":
			pass
		"cunha":
			var s := ConvexPolygonShape3D.new()
			s.points = pontos_cunha(h)
			r.append([s, Transform3D.IDENTITY])
		"escada":
			for c in degraus(tam, n_degraus):
				r.append(_caixa_shape(c))
		"esfera":
			var pe := PackedVector3Array()
			for v in CMMalha.esfera()["v"]:
				pe.append(Vector3(v[0], v[1], v[2]) * tam)
			var se := ConvexPolygonShape3D.new()
			se.points = pe
			r.append([se, Transform3D.IDENTITY])
		"cilindro":
			if absf(h.x - h.z) < 0.01:
				var s := CylinderShape3D.new()
				s.radius = h.x
				s.height = tam.y
				r.append([s, Transform3D.IDENTITY])
			else:
				var pts := PackedVector3Array()
				for i in LADOS_CILINDRO:
					var a := TAU * i / LADOS_CILINDRO
					pts.append(Vector3(cos(a) * h.x, -h.y, sin(a) * h.z))
					pts.append(Vector3(cos(a) * h.x, h.y, sin(a) * h.z))
				var s := ConvexPolygonShape3D.new()
				s.points = pts
				r.append([s, Transform3D.IDENTITY])
		_:
			if caixas.is_empty():
				r.append(_caixa_shape(AABB(-h, tam)))
			else:
				for c in caixas:
					r.append(_caixa_shape(c))
	return r


static func _caixa_shape(c: AABB) -> Array:
	var s := BoxShape3D.new()
	s.size = c.size
	return [s, Transform3D(Basis.IDENTITY, c.get_center())]
