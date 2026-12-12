@tool
class_name CMMapa
extends RefCounted
## Dados de um mapa (.mapa.json). Guarda a intenção, não a malha gerada.

const FORMATO := "construtor-de-mapas"
const VERSAO := 1
## "grupos": pastas sem geometria do explorador ({id, etiqueta, pai?}). Blocos, traços e
## grupos podem ter "pai": mover, girar ou duplicar o pai leva os filhos junto.
## "pinceladas": props espalhados pelo pincel (ver CMPincel). "esculturas": terrenos e malhas
## esculpíveis (ver CMEscultura).
const LISTAS := ["blocos", "tracos", "ativadores", "ouvintes", "ligacoes", "grupos", "pinceladas", "esculturas"]

var dados: Dictionary = {}
var caminho: String = ""


static func novo(kit: String = "res://kits/generico/kit.json") -> CMMapa:
	var m := CMMapa.new()
	m.dados = {
		"formato": FORMATO,
		"versao": VERSAO,
		"kit": kit,
		"grade": {"passo": 1.0, "altura_nivel": 3.0},
		"semente": 1,
		"proximo_id": 1,
		"blocos": [],
		"tracos": [],
		"ativadores": [],
		"ouvintes": [],
		"ligacoes": [],
		"grupos": [],
		"pinceladas": [],
		"esculturas": [],
	}
	var k := CMKit.carregar(kit)
	if k:
		m.dados["grade"] = k.grade.duplicate(true)
	return m


static func carregar(p_caminho: String) -> CMMapa:
	var texto := FileAccess.get_file_as_string(p_caminho)
	if texto.is_empty():
		push_error("Mapa não encontrado ou vazio: %s" % p_caminho)
		return null
	var dados_lidos = JSON.parse_string(texto)
	if typeof(dados_lidos) != TYPE_DICTIONARY or dados_lidos.get("formato", "") != FORMATO:
		push_error("Arquivo não é um mapa do construtor: %s" % p_caminho)
		return null
	var m := CMMapa.new()
	m.dados = dados_lidos
	m.caminho = p_caminho
	for lista in LISTAS:
		if not m.dados.has(lista):
			m.dados[lista] = []
	if not m.dados.has("proximo_id"):
		m.dados["proximo_id"] = 1
	m._normalizar_ids()
	return m


func salvar(p_caminho: String = "") -> Error:
	if p_caminho != "":
		caminho = p_caminho
	if caminho == "":
		return ERR_FILE_BAD_PATH
	var dir := caminho.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(caminho, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(_limpo(dados), "  ", false) + "\n")
	return OK


## Números inteiros saem do JSON como float; devolve 3 em vez de 3.0 ao salvar.
func _limpo(v):
	match typeof(v):
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[k] = _limpo(v[k])
			return d
		TYPE_ARRAY:
			var a := []
			for x in v:
				a.append(_limpo(x))
			return a
		TYPE_FLOAT:
			var r := snappedf(v, 0.0001)
			if is_equal_approx(r, roundf(r)) and absf(r) < 1e9:
				return int(roundf(r))
			return r
	return v


func _normalizar_ids() -> void:
	var maior := 0
	for lista in LISTAS:
		for item in dados.get(lista, []):
			var id := str(item.get("id", ""))
			var n := id.substr(1).to_int() if id.length() > 1 else 0
			maior = maxi(maior, n)
	dados["proximo_id"] = maxi(int(dados["proximo_id"]), maior + 1)


func novo_id(prefixo: String) -> String:
	var n := int(dados["proximo_id"])
	dados["proximo_id"] = n + 1
	return "%s%d" % [prefixo, n]


func lista(nome: String) -> Array:
	if not dados.has(nome):
		dados[nome] = []
	return dados[nome]


func achar(id: String) -> Dictionary:
	for nome in LISTAS:
		for item in dados.get(nome, []):
			if item.get("id", "") == id:
				return item
	return {}


func tipo_de(id: String) -> String:
	for nome in LISTAS:
		for item in dados.get(nome, []):
			if item.get("id", "") == id:
				return nome
	return ""


func remover(id: String) -> bool:
	for nome in LISTAS:
		var l: Array = dados.get(nome, [])
		for i in l.size():
			if l[i].get("id", "") == id:
				l.remove_at(i)
				return true
	return false


func grade_passo() -> float:
	return float(dados.get("grade", {}).get("passo", 1.0))


func copia() -> Dictionary:
	return dados.duplicate(true)


# --- conversões -------------------------------------------------------------

static func v3(a) -> Vector3:
	if a is Vector3:
		return a
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


## AABB do bloco no mundo.
static func aabb_bloco(b: Dictionary) -> AABB:
	var mn := v3(b.get("min", [0, 0, 0]))
	var mx := v3(b.get("max", [1, 1, 1]))
	var a := AABB(mn, mx - mn).abs()
	return a
