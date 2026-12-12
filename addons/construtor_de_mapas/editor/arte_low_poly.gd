@tool
class_name CMArteLowPoly
extends RefCounted
## Ilustrações em low poly (triângulos chapados, cores flat) desenhadas por código, sem textura: os cartões
## de clima e as capas de álbum da música. Tudo determinístico (o mesmo desenho a cada quadro) e barato: umas
## poucas centenas de triângulos por cartão, redesenhados só quando o cartão muda.


## Pseudoaleatório estável em [0, 1) para um ponto inteiro e uma semente.
static func _h(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 2147483) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n % 10007) / 10007.0


static func _tri(ci: CanvasItem, a: Vector2, b: Vector2, c: Vector2, cor: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([a, b, c]), cor)


static func _clarear(c: Color, f: float) -> Color:
	return c.lightened(f) if f >= 0.0 else c.darkened(-f)


## Grade de triângulos sobre `r` (vértices internos sacudidos), cada um na cor de `cor_em(uv)` com uma
## variação pequena de brilho: o fundo facetado das ilustrações.
static func grade(ci: CanvasItem, r: Rect2, nx: int, ny: int, cor_em: Callable, semente: int, variacao := 0.06) -> void:
	var p := []
	for j in ny + 1:
		var linha := []
		for i in nx + 1:
			var uv := Vector2(float(i) / nx, float(j) / ny)
			if i > 0 and i < nx and j > 0 and j < ny:
				uv += Vector2((_h(i, j, semente) - 0.5) * 0.7 / nx, (_h(i, j, semente + 1) - 0.5) * 0.7 / ny)
			linha.append(r.position + uv * r.size)
		p.append(linha)
	for j in ny:
		for i in nx:
			var a: Vector2 = p[j][i]
			var b: Vector2 = p[j][i + 1]
			var c: Vector2 = p[j + 1][i]
			var d: Vector2 = p[j + 1][i + 1]
			var t1 := [a, b, d] if (i + j) % 2 == 0 else [a, b, c]
			var t2 := [a, d, c] if (i + j) % 2 == 0 else [b, d, c]
			for k in 2:
				var t: Array = t1 if k == 0 else t2
				var centro: Vector2 = (t[0] + t[1] + t[2]) / 3.0
				var cor: Color = cor_em.call((centro - r.position) / r.size)
				_tri(ci, t[0], t[1], t[2], _clarear(cor, (_h(i * 2 + k, j, semente + 7) - 0.5) * 2.0 * variacao))


## Serra de montanhas facetada: picos em `alturas` (0 = base, 1 = topo de `r`); cada encosta em dois
## triângulos, o lado da luz mais claro.
static func serra(ci: CanvasItem, r: Rect2, alturas: Array, cor: Color, semente: int) -> void:
	var n := alturas.size()
	var base := r.end.y
	var pts := []
	for i in n:
		var x := r.position.x + r.size.x * float(i) / float(n - 1)
		pts.append(Vector2(x, base - r.size.y * float(alturas[i])))
	for i in n - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var meio := Vector2((a.x + b.x) * 0.5 + (_h(i, 3, semente) - 0.5) * r.size.x / n * 0.4, base)
		var luz := a.y > b.y   # sobe para a direita: a face da esquerda recebe a luz
		_tri(ci, a, b, meio, _clarear(cor, 0.12 if luz else -0.1))
		_tri(ci, Vector2(a.x, base), a, meio, _clarear(cor, 0.02))
		_tri(ci, meio, b, Vector2(b.x, base), _clarear(cor, -0.16))


## Disco facetado (sol, lua, planeta): `lados` triângulos do centro, alternando dois tons.
static func disco(ci: CanvasItem, c: Vector2, raio: float, cor: Color, lados := 8, giro := 0.0) -> void:
	for k in lados:
		var a0 := giro + TAU * k / lados
		var a1 := giro + TAU * (k + 1) / lados
		_tri(ci, c, c + Vector2(cos(a0), sin(a0)) * raio, c + Vector2(cos(a1), sin(a1)) * raio, _clarear(cor, 0.08 if k % 2 == 0 else -0.05))


static func estrela(ci: CanvasItem, c: Vector2, t: float, cor: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -t), c + Vector2(t * 0.35, 0), c + Vector2(0, t), c + Vector2(-t * 0.35, 0)]), cor)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-t, 0), c + Vector2(0, -t * 0.35), c + Vector2(t, 0), c + Vector2(0, t * 0.35)]), cor)


static func pinheiro(ci: CanvasItem, base: Vector2, alt: float, cor: Color) -> void:
	var l := alt * 0.32
	for k in 3:
		var y0 := base.y - alt * (0.15 + 0.28 * k)
		var y1 := y0 - alt * 0.45
		var w := l * (1.0 - 0.25 * k)
		_tri(ci, Vector2(base.x - w, y0), Vector2(base.x, y1), Vector2(base.x, y0), _clarear(cor, 0.06))
		_tri(ci, Vector2(base.x, y1), Vector2(base.x + w, y0), Vector2(base.x, y0), _clarear(cor, -0.08))


## Cartão de clima: céu do preset, astro (sol, sol baixo ou lua com estrelas), duas serras e pinheiros.
static func clima(ci: CanvasItem, r: Rect2, id: String, p: Dictionary) -> void:
	var topo: Color = p.get("ceu_topo", Color("7f9fd6"))
	var hor: Color = p.get("ceu_horizonte", Color("f2d6c4"))
	var chao_h: Color = p.get("chao_horizonte", Color("d9c3bd"))
	var chao_f: Color = p.get("chao_fundo", Color("5d5a73"))
	var sol: Color = p.get("sol", Color("fff0d9"))
	var ceu := Rect2(r.position, Vector2(r.size.x, r.size.y * 0.72))
	grade(ci, ceu, 7, 4, func(uv: Vector2) -> Color: return topo.lerp(hor, pow(uv.y, 1.3)), id.hash() & 0xffff, 0.05)
	match id:
		"noite":
			for k in 9:
				var e := r.position + Vector2(_h(k, 1, 5) * r.size.x, _h(k, 2, 5) * r.size.y * 0.45)
				estrela(ci, e, r.size.x * (0.012 + 0.012 * _h(k, 3, 5)), Color(1, 1, 1, 0.85))
			var lua := r.position + r.size * Vector2(0.72, 0.22)
			disco(ci, lua, r.size.x * 0.11, Color("e9e2ff"), 9)
			disco(ci, lua + Vector2(r.size.x * 0.05, -r.size.x * 0.025), r.size.x * 0.095, topo.lerp(hor, 0.2), 9)
		"entardecer":
			disco(ci, r.position + r.size * Vector2(0.5, 0.66), r.size.x * 0.2, Color("ffb070").lerp(sol, 0.3), 10)
		_:
			disco(ci, r.position + r.size * Vector2(0.74, 0.24), r.size.x * 0.1, sol.lerp(Color("ffe08a"), 0.5), 8, 0.2)
	serra(ci, Rect2(r.position + Vector2(0, r.size.y * 0.38), Vector2(r.size.x, r.size.y * 0.36)), [0.25, 0.7, 0.4, 0.95, 0.5, 0.75, 0.3], chao_h.lerp(topo, 0.25), 11)
	serra(ci, Rect2(r.position + Vector2(0, r.size.y * 0.55), Vector2(r.size.x, r.size.y * 0.3)), [0.5, 0.2, 0.8, 0.35, 0.65, 0.15], chao_h.lerp(chao_f, 0.45), 23)
	grade(ci, Rect2(r.position + Vector2(0, r.size.y * 0.84), Vector2(r.size.x, r.size.y * 0.16)), 6, 1, func(_uv: Vector2) -> Color: return chao_f, 31, 0.07)
	for k in 4:
		var x := r.position.x + r.size.x * (0.08 + 0.25 * k + 0.08 * _h(k, 9, 3))
		pinheiro(ci, Vector2(x, r.position.y + r.size.y * 0.92), r.size.y * (0.22 + 0.08 * _h(k, 8, 3)), chao_f.darkened(0.25))


## Capa de álbum de uma categoria de música. Outono: céu quente, sol grande, morros e folhas caindo.
## Nebulosa: espaço roxo e azul, planeta com anel e estrelas. Outra: paleta tirada do id.
static func capa(ci: CanvasItem, r: Rect2, id: String) -> void:
	match id:
		"outono":
			var a := Color("f4b26b")
			var b := Color("c2553a")
			var c := Color("5a2a3a")
			grade(ci, r, 6, 6, func(uv: Vector2) -> Color: return a.lerp(b, uv.y * 1.2) if uv.y < 0.6 else b.lerp(c, (uv.y - 0.6) * 2.5), 41, 0.06)
			disco(ci, r.position + r.size * Vector2(0.5, 0.48), r.size.x * 0.22, Color("ffd88a"), 10)
			serra(ci, Rect2(r.position + Vector2(0, r.size.y * 0.5), Vector2(r.size.x, r.size.y * 0.3)), [0.3, 0.75, 0.45, 0.9, 0.35], Color("8a3b35"), 43)
			serra(ci, Rect2(r.position + Vector2(0, r.size.y * 0.68), Vector2(r.size.x, r.size.y * 0.32)), [0.6, 0.3, 0.8, 0.4, 0.7, 0.5], Color("4a2233"), 47)
			for k in 5:   # folhas caindo: poucas e grandes o bastante para ler como folha, não como cisco
				var f := r.position + Vector2((0.1 + 0.8 * _h(k, 1, 9)) * r.size.x, (0.06 + 0.3 * _h(k, 2, 9)) * r.size.y)
				var t := r.size.x * 0.06
				var ang := _h(k, 3, 9) * TAU
				var cor := [Color("ffcf6b"), Color("e8743b"), Color("b8392f")][k % 3] as Color
				_tri(ci, f + Vector2(cos(ang), sin(ang)) * t, f + Vector2(cos(ang + 2.4), sin(ang + 2.4)) * t * 0.6, f + Vector2(cos(ang + 3.9), sin(ang + 3.9)) * t * 0.6, cor)
		"nebulosa":
			var a := Color("1b1640")
			var b := Color("5b3f86")
			var c := Color("2e6fa8")
			grade(ci, r, 6, 6, func(uv: Vector2) -> Color:
				var m := clampf(1.0 - absf(uv.x + uv.y - 1.0) * 1.6, 0.0, 1.0)
				return a.lerp(b, m).lerp(c, clampf(uv.x - uv.y, 0.0, 1.0) * 0.7), 53, 0.09)
			for k in 14:
				var e := r.position + Vector2(_h(k, 1, 13) * r.size.x, _h(k, 2, 13) * r.size.y)
				estrela(ci, e, r.size.x * (0.01 + 0.018 * _h(k, 3, 13)), Color(1, 1, 1, 0.5 + 0.5 * _h(k, 4, 13)))
			var pl := r.position + r.size * Vector2(0.56, 0.56)
			var rp := r.size.x * 0.2
			disco(ci, pl, rp, Color("b98cff"), 10, 0.3)
			var anel := PackedVector2Array()
			for k in 13:
				var ang := PI * k / 12.0
				anel.append(pl + Vector2(cos(ang) * rp * 1.7, sin(ang) * rp * 0.42))
			for k in range(12, -1, -1):
				var ang := PI * k / 12.0
				anel.append(pl + Vector2(cos(ang) * rp * 1.3, sin(ang) * rp * 0.28))
			ci.draw_colored_polygon(anel, Color("7fe0d0", 0.85))
		_:
			var s := id.hash()
			var a := Color.from_hsv(float(s % 360) / 360.0, 0.45, 0.85)
			var b := Color.from_hsv(float((s / 7) % 360) / 360.0, 0.55, 0.35)
			grade(ci, r, 6, 6, func(uv: Vector2) -> Color: return a.lerp(b, (uv.x + uv.y) * 0.5), s & 0xffff, 0.08)
			disco(ci, r.get_center(), r.size.x * 0.22, a.lightened(0.3), 6)
