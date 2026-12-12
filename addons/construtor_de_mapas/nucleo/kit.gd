@tool
class_name CMKit
extends RefCounted
## Kit de um jogo: grade, materiais de gray box, pastas de modelos e presets.

var caminho: String = ""
var id: String = ""
var nome: String = ""
var grade: Dictionary = {"passo": 1.0, "altura_nivel": 3.0}
var materiais: Dictionary = {}
var pastas_modelos: Array = []
var dados: Dictionary = {}

const MATERIAIS_PADRAO := {
	"cinza": "8a8f98",
	"claro": "c9cdd3",
	"escuro": "4a4f57",
	"piso": "7f8a7a",
	"parede": "9a8f86",
	"destaque": "5aa9e6",
	"perigo": "d9774b",
}

static var _cache := {}


static func carregar(p_caminho: String) -> CMKit:
	if _cache.has(p_caminho):
		return _cache[p_caminho]
	var k := CMKit.new()
	k.caminho = p_caminho
	k.materiais = MATERIAIS_PADRAO.duplicate()
	var texto := FileAccess.get_file_as_string(p_caminho)
	if not texto.is_empty():
		var d = JSON.parse_string(texto)
		if typeof(d) == TYPE_DICTIONARY:
			k.dados = d
			k.id = str(d.get("id", ""))
			k.nome = str(d.get("nome", k.id))
			if d.has("grade"):
				k.grade = d["grade"]
			if d.has("materiais"):
				for m in d["materiais"]:
					k.materiais[m] = d["materiais"][m]
			for p in d.get("pastas_modelos", []):
				k.pastas_modelos.append(_resolver(p_caminho, str(p)))
	if k.pastas_modelos.is_empty():
		k.pastas_modelos.append(p_caminho.get_base_dir().path_join("modelos"))
	_cache[p_caminho] = k
	return k


static func limpar_cache() -> void:
	_cache.clear()


static func _resolver(base: String, p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://") or p.is_absolute_path():
		return p
	return base.get_base_dir().path_join(p).simplify_path()


## Camadas de terreno do kit: [{id, nome, cor}]. O kit do jogo define a lista e as cores (no TDL, só
## as cores chapadas da paleta); quem não define usa estas. O mapa guarda só o id e o índice.
const CAMADAS_PADRAO := [
	{"id": "grama", "nome": "Grama", "cor": "7f9a6a"},
	{"id": "terra", "nome": "Terra", "cor": "8a6f55"},
	{"id": "pedra", "nome": "Pedra", "cor": "8a8f98"},
	{"id": "areia", "nome": "Areia", "cor": "c9b88a"},
	{"id": "neve", "nome": "Neve", "cor": "e8eef2"},
]


func camadas() -> Array:
	var lista = dados.get("camadas", [])
	return lista if typeof(lista) == TYPE_ARRAY and not (lista as Array).is_empty() else CAMADAS_PADRAO


func cor_da_camada(id: String) -> Color:
	for c in camadas():
		if c["id"] == id:
			return Color(str(c["cor"]))
	return Color(0.55, 0.57, 0.6)


func cor(material: String) -> Color:
	return Color(str(materiais.get(material, materiais.get("cinza", "8a8f98"))))


## Modelo, item de MeshLibrary ("lib.tres::id") ou primitivo ("primitivo:caixa") existe?
static func existe(cena: String) -> bool:
	if cena.begins_with("preset:"):
		return FileAccess.file_exists(cena.trim_prefix("preset:"))
	if cena.begins_with("primitivo:"):
		return cena.trim_prefix("primitivo:") in CMFormas.FORMAS
	if cena.begins_with(CMProcedural.PREFIXO):
		return CMProcedural.eh(cena)
	if "::" in cena:
		var partes := cena.split("::")
		if not ResourceLoader.exists(partes[0]):
			return false
		var lib = load(partes[0])
		return lib is MeshLibrary and lib.get_item_list().has(int(partes[1]))
	if cena.get_extension().to_lower() in CMPastas.EXT_MODELO and FileAccess.file_exists(cena):
		return true   # .glb solto no disco, lido na hora
	return cena != "" and ResourceLoader.exists(cena)


const PRESETS_DA_FERRAMENTA := "res://addons/construtor_de_mapas/presets"


## Pasta dos presets do usuário (ao lado do kit.json).
func pasta_presets() -> String:
	return caminho.get_base_dir().path_join("presets")


## Tudo que dá para pôr no mapa, por categoria: [{caminho, nome, categoria}].
## Primitivos ("primitivo:forma"), Presets ("preset:arquivo"), Modelos e Bibliotecas ("lib::id").
func biblioteca() -> Array:
	var r: Array = []
	for f in CMFormas.FORMAS:
		r.append({"caminho": "primitivo:" + f, "nome": CMFormas.NOMES[f], "categoria": "Primitivos"})
	for pasta in [PRESETS_DA_FERRAMENTA, pasta_presets()]:
		var arqs: Array = []
		_varrer(pasta, arqs, ["json"])
		arqs.sort()
		for a in arqs:
			if not a.ends_with(".preset.json"):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(a))
			var nome: String = d.get("nome", a.get_file()) if typeof(d) == TYPE_DICTIONARY else a.get_file()
			r.append({"caminho": "preset:" + a, "nome": nome, "categoria": "Presets", "seu": pasta != PRESETS_DA_FERRAMENTA})
	for tp in CMProcedural.TIPOS:
		r.append({"caminho": CMProcedural.PREFIXO + tp, "nome": CMProcedural.NOMES[tp], "categoria": "Presets"})
	for m in modelos():
		r.append({"caminho": m, "nome": m.get_file().get_basename().replace("_", " ").capitalize(), "categoria": "Modelos"})
	for lib_caminho in bibliotecas():
		var lib = load(lib_caminho)
		for item in lib.get_item_list():
			var nome: String = lib.get_item_name(item)
			r.append({"caminho": "%s::%d" % [lib_caminho, item], "nome": nome if nome != "" else "Item %d" % item,
				"categoria": "Bibliotecas", "grupo": lib_caminho.get_file().get_basename()})
	return r


## MeshLibrary listadas no kit ("bibliotecas") e as achadas nas pastas de modelos.
func bibliotecas() -> Array:
	var r: Array = []
	for b in dados.get("bibliotecas", []):
		var c := _resolver(caminho, str(b))
		if ResourceLoader.exists(c):
			r.append(c)
	var arqs: Array = []
	for pasta in pastas_modelos:
		_varrer(pasta, arqs, ["tres", "res"])
	for a in arqs:
		if r.has(a):
			continue
		if load(a) is MeshLibrary:
			r.append(a)
	return r


## Lista os modelos (.tscn, .scn, .glb, .gltf) das pastas do kit.
func modelos() -> Array:
	var r: Array = []
	for pasta in pastas_modelos:
		_varrer(pasta, r)
	if CMPastas.app:
		_varrer(CMPastas.modelos(), r, CMPastas.EXT_MODELO)   # os modelos que o usuário importou
	r.sort()
	return r


func _varrer(pasta: String, saida: Array, extensoes: Array = ["tscn", "scn", "glb", "gltf"]) -> void:
	for e in CMPastas.listar(pasta):
		var c := pasta.path_join(e["nome"])
		if e["pasta"]:
			_varrer(c, saida, extensoes)
		elif str(e["nome"]).get_extension().to_lower() in extensoes:
			saida.append(c)
