@tool
class_name CMPincel
extends RefCounted
## Pincel de props: espalha instâncias (capim, pedras, flores…) sobre a superfície dos blocos.
## Uma "pincelada" é um objeto do mapa (lista "pinceladas"):
##   {id, etiqueta, semente, paleta: [{cena, peso, colisao}], instancias: [[x,y,z, giro, escala, nx,ny,nz, item], …]}
## O sorteio é determinístico (mesma semente, mesmo lugar, mesmo resultado) e as instâncias são
## guardadas por inteiro, então o mapa abre igual em qualquer máquina.

const MAX_POR_TOQUE := 1500
const MAX_POR_PINCELADA := 20000

static var _cache_chave := ""
static var _cache_blocos: Array = []


# --- superfície -------------------------------------------------------------------

## Blocos sólidos do mapa com os triângulos no mundo. Guardado enquanto os blocos não mudam.
static func superficie(mapa: CMMapa) -> Array:
	var chave := str(mapa.lista("blocos").hash()) + str(mapa.lista("esculturas").hash())
	if chave == _cache_chave:
		return _cache_blocos
	var r: Array = []
	for b in mapa.lista("blocos"):
		if CMFormas.negativo(b) or b.get("escondido", false):
			continue
		var a := CMMapa.aabb_bloco(b)
		var tam := CMFormas.tamanho_local(b)
		var forma := str(b.get("forma", "caixa"))
		var malha: Mesh
		if b.has("malha") and CMMalha.valida(b["malha"]):
			malha = CMMalha.malha_3d(b["malha"], tam)
		else:
			malha = CMFormas.malha(forma if forma != "vao" else "caixa", tam, [], int(b.get("degraus", 0)))
		var xf := Transform3D(Basis(Vector3.UP, CMFormas.giro_no(b)), a.get_center())
		var tris := PackedVector3Array()
		for v in malha.get_faces():
			tris.append(xf * v)
		r.append({"id": b["id"], "aabb": a.grow(0.01), "tris": tris})
	# Esculturas (terreno): o BVH da própria Godot responde ao raio.
	for e in mapa.lista("esculturas"):
		var m := CMEscultura.de_dados(e)
		if not CMEscultura.valida(m):
			continue
		var pos := CMMapa.v3(e.get("pos", [0, 0, 0]))
		var lim := CMEscultura.limites(m)
		r.append({"id": e["id"], "aabb": AABB(lim.position + pos, lim.size).grow(0.01), "tm": CMEscultura.triangulos(m), "pos": pos})
	_cache_chave = chave
	_cache_blocos = r
	return r


## Primeiro ponto em que o raio (origem, dir normalizada) toca um bloco, até `max_dist`.
## Devolve {pos, normal, dist, id} ou {}.
static func raio(sup: Array, origem: Vector3, dir: Vector3, max_dist: float = 1000.0) -> Dictionary:
	var melhor := {}
	var d_melhor := max_dist
	for blo in sup:
		var a: AABB = blo["aabb"]
		if not a.intersects_segment(origem, origem + dir * max_dist):
			continue
		if blo.has("tm"):
			var h = (blo["tm"] as TriangleMesh).intersect_ray(origem - blo["pos"], dir)
			if not h.is_empty():
				var d := origem.distance_to(h["position"] + blo["pos"])
				if d < d_melhor:
					d_melhor = d
					var n: Vector3 = h["normal"]
					if n.dot(dir) > 0.0:
						n = -n
					melhor = {"pos": h["position"] + blo["pos"], "normal": n, "dist": d, "id": blo["id"]}
			continue
		var tris: PackedVector3Array = blo["tris"]
		for i in range(0, tris.size(), 3):
			var h = Geometry3D.ray_intersects_triangle(origem, dir, tris[i], tris[i + 1], tris[i + 2])
			if h == null:
				continue
			var d := origem.distance_to(h)
			if d < d_melhor:
				d_melhor = d
				var n := (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i]).normalized()
				if n.dot(dir) > 0.0:
					n = -n
				melhor = {"pos": h, "normal": n, "dist": d, "id": blo["id"]}
	return melhor


# --- paleta -----------------------------------------------------------------------

static func normalizar_paleta(paleta: Array) -> Array:
	var r: Array = []
	for it in paleta:
		if typeof(it) == TYPE_DICTIONARY:
			r.append({"cena": str(it.get("cena", "")), "peso": maxf(float(it.get("peso", 1.0)), 0.0), "colisao": bool(it.get("colisao", false))})
		else:
			r.append({"cena": str(it), "peso": 1.0, "colisao": false})
	return r


static func _sortear_item(rng: RandomNumberGenerator, paleta: Array) -> int:
	var total := 0.0
	for it in paleta:
		total += float(it["peso"])
	if total <= 0.0:
		return rng.randi() % paleta.size()
	var x := rng.randf() * total
	for i in paleta.size():
		x -= float(paleta[i]["peso"])
		if x <= 0.0:
			return i
	return paleta.size() - 1


# --- pintar -----------------------------------------------------------------------

## Instâncias novas de um toque do pincel. `p`: centro, normal, raio, densidade (por m²),
## espacamento (m), giro_aleatorio, alinhar_normal (0 a 1), escala_min, escala_max, modo
## ("uniforme" ou "ruido"), ruido_escala (m), semente. `existentes` são as instâncias que já
## estão perto (de qualquer pincelada), para respeitar o espaçamento. Devolve {"novas": […]} ou {"erro"}.
static func toque(sup: Array, p: Dictionary, paleta: Array, existentes: Array, semente: int) -> Dictionary:
	if paleta.is_empty():
		return {"erro": "A paleta está vazia: escolha ao menos um modelo"}
	var centro := CMMapa.v3(p.get("centro", [0, 0, 0]))
	var normal := CMMapa.v3(p.get("normal", [0, 1, 0])).normalized()
	if normal.length() < 0.5:
		normal = Vector3.UP
	var raio_p := clampf(float(p.get("raio", 2.0)), 0.1, 50.0)
	var densidade := clampf(float(p.get("densidade", 1.0)), 0.01, 50.0)
	var espaco := clampf(float(p.get("espacamento", 0.3)), 0.0, 20.0)
	var giro_aleatorio := bool(p.get("giro_aleatorio", true))
	var alinhar := clampf(float(p.get("alinhar_normal", 0.0)), 0.0, 1.0)
	var esc_min := clampf(float(p.get("escala_min", 0.8)), 0.05, 20.0)
	var esc_max := maxf(clampf(float(p.get("escala_max", 1.2)), 0.05, 20.0), esc_min)
	var modo := str(p.get("modo", "uniforme"))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([semente, int(round(centro.x * 10.0)), int(round(centro.y * 10.0)), int(round(centro.z * 10.0)), existentes.size()])
	var ruido: FastNoiseLite
	if modo == "ruido":
		ruido = FastNoiseLite.new()
		ruido.seed = semente
		ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX
		ruido.frequency = 1.0 / maxf(float(p.get("ruido_escala", 4.0)), 0.2)
	# Base do plano do pincel.
	var t1 := normal.cross(Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT).normalized()
	var t2 := normal.cross(t1).normalized()
	var candidatos := mini(int(round(PI * raio_p * raio_p * densidade)), MAX_POR_TOQUE)
	# Grade de espaçamento: células do tamanho do espaçamento, com as instâncias de perto.
	var celula := maxf(espaco, 0.05)
	var grade := {}
	var guardar := func(q: Vector3) -> void:
		var k := Vector3i(floori(q.x / celula), floori(q.y / celula), floori(q.z / celula))
		if not grade.has(k):
			grade[k] = []
		grade[k].append(q)
	for e in existentes:
		guardar.call(Vector3(e[0], e[1], e[2]))
	var perto := func(q: Vector3) -> bool:
		if espaco <= 0.0:
			return false
		var c := Vector3i(floori(q.x / celula), floori(q.y / celula), floori(q.z / celula))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					var k := Vector3i(c.x + dx, c.y + dy, c.z + dz)
					if grade.has(k):
						for o in grade[k]:
							if o.distance_to(q) < espaco:
								return true
		return false
	var novas: Array = []
	var sobe := raio_p * 0.75 + 0.25
	for i in candidatos:
		var r := raio_p * sqrt(rng.randf())
		var ang := rng.randf() * TAU
		var no_plano := centro + t1 * (cos(ang) * r) + t2 * (sin(ang) * r)
		var h := raio(sup, no_plano + normal * sobe, -normal, sobe + raio_p * 0.75 + 0.25)
		if h.is_empty():
			continue
		if ruido != null:
			var v := ruido.get_noise_2d(h["pos"].x, h["pos"].z) * 0.5 + 0.5
			if rng.randf() > smoothstep(0.3, 0.7, v):
				continue
		if perto.call(h["pos"]):
			continue
		guardar.call(h["pos"])
		var giro := rng.randf() * 360.0 if giro_aleatorio else 0.0
		var esc := rng.randf_range(esc_min, esc_max)
		var n: Vector3 = Vector3.UP.lerp(h["normal"], alinhar).normalized()
		var item := _sortear_item(rng, paleta)
		novas.append([snappedf(h["pos"].x, 0.001), snappedf(h["pos"].y, 0.001), snappedf(h["pos"].z, 0.001),
			snappedf(giro, 0.1), snappedf(esc, 0.001), snappedf(n.x, 0.001), snappedf(n.y, 0.001), snappedf(n.z, 0.001), item])
	return {"novas": novas}


## Transform3D de uma instância (a escala vai junto na base).
static func transformacao(inst: Array) -> Transform3D:
	var n := Vector3(inst[5], inst[6], inst[7]).normalized()
	var base := Basis()
	if n.distance_to(Vector3.UP) > 0.0001:
		var eixo := Vector3.UP.cross(n).normalized()
		if eixo.length() > 0.001:
			base = Basis(eixo, Vector3.UP.angle_to(n))
	base = base * Basis(Vector3.UP, deg_to_rad(float(inst[3])))
	base = base.scaled(Vector3.ONE * float(inst[4]))
	return Transform3D(base, Vector3(inst[0], inst[1], inst[2]))


static func caixa(pincelada: Dictionary) -> AABB:
	var lista: Array = pincelada.get("instancias", [])
	if lista.is_empty():
		return AABB()
	var a := AABB(Vector3(lista[0][0], lista[0][1], lista[0][2]), Vector3.ZERO)
	for i in lista:
		a = a.expand(Vector3(i[0], i[1], i[2]))
		a = a.expand(Vector3(i[0], i[1] + float(i[4]), i[2]))
	return a
