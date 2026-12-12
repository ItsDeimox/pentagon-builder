@tool
class_name CMPastas
extends RefCounted
## Onde o construtor lê e grava quando roda como programa (standalone), fora do editor: uma pasta do usuário em
## Documentos, com mapas, modelos (.glb), texturas e músicas. Dentro do editor nada disto é usado.
## Aqui também ficam as duas contas de caminho que valem nos dois modos: se um `spec` é um arquivo (res://,
## user:// ou caminho do disco) e a listagem de uma pasta que funciona no projeto exportado.

const NOME := "Pentagon Builder"
const EXT_MODELO := ["glb", "gltf"]

## Ligado pela cena do programa (app/app.gd) antes de criar a tela.
static var app := false


static func base() -> String:
	if OS.has_environment("CM_PASTA"):
		return OS.get_environment("CM_PASTA").replace("\\", "/")
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).replace("\\", "/").path_join(NOME)


static func mapas() -> String:
	return base().path_join("mapas")


static func modelos() -> String:
	return base().path_join("modelos")


static func materiais() -> String:
	return base().path_join("materiais")


static func musicas() -> String:
	return base().path_join("Minhas músicas")


static func preparar() -> void:
	for p in [mapas(), modelos(), materiais(), musicas()]:
		DirAccess.make_dir_recursive_absolute(p)


## O texto é um arquivo (e não o nome de uma cor do kit)?
static func eh_arquivo(spec: String) -> bool:
	return spec.begins_with("res://") or spec.begins_with("user://") or spec.is_absolute_path()


## Arquivos e subpastas de `pasta` como [{nome, pasta?}]. No programa exportado o res:// lista "x.tscn.remap" e
## "x.glb.import" no lugar dos originais: os sufixos saem e nada se repete.
static func listar(pasta: String) -> Array:
	var d := DirAccess.open(pasta)
	if d == null:
		return []
	var r: Array = []
	var vistos := {}
	d.list_dir_begin()
	var nome := d.get_next()
	while nome != "":
		if not nome.begins_with("."):
			var e_pasta := d.current_is_dir()
			var n := nome if e_pasta else nome.trim_suffix(".remap").trim_suffix(".import")
			if not vistos.has(n):
				vistos[n] = true
				r.append({"nome": n, "pasta": e_pasta})
		nome = d.get_next()
	d.list_dir_end()
	return r


## Um .glb/.gltf solto no disco (não importado pelo editor) como cena. null se não der para ler.
static func ler_modelo(caminho: String) -> PackedScene:
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	if doc.append_from_file(caminho, estado) != OK:
		return null
	var raiz := doc.generate_scene(estado)
	if not (raiz is Node3D):
		if raiz:
			raiz.free()
		return null
	for n in raiz.find_children("*", "", true, false):
		n.owner = raiz
	var cena := PackedScene.new()
	var e := cena.pack(raiz)
	raiz.free()
	return cena if e == OK else null


## Copia um arquivo para a pasta `destino` sem sobrescrever outro. Devolve o caminho da cópia ("" se falhou).
static func copiar_para(origem: String, destino: String) -> String:
	DirAccess.make_dir_recursive_absolute(destino)
	var nome := origem.get_file()
	var alvo := destino.path_join(nome)
	var n := 2
	while FileAccess.file_exists(alvo) and FileAccess.get_md5(alvo) != FileAccess.get_md5(origem):
		alvo = destino.path_join("%s_%d.%s" % [nome.get_basename(), n, nome.get_extension()])
		n += 1
	if FileAccess.file_exists(alvo):
		return alvo
	return alvo if DirAccess.copy_absolute(origem, alvo) == OK else ""


## Uma imagem do disco (png, jpg, webp) como material salvo na pasta de materiais: textura em três planos, para
## assentar em qualquer peça sem UV. Devolve o caminho do .tres ("" se falhou).
static func material_de_imagem(origem: String) -> String:
	var img := Image.load_from_file(origem)
	if img == null or img.is_empty():
		return ""
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.5
	m.roughness = 0.92
	m.resource_name = origem.get_file().get_basename().capitalize()
	DirAccess.make_dir_recursive_absolute(materiais())
	var base_nome := origem.get_file().get_basename().to_snake_case()
	var destino := materiais().path_join(base_nome + ".tres")
	var n := 2
	while FileAccess.file_exists(destino):
		destino = materiais().path_join("%s_%d.tres" % [base_nome, n])
		n += 1
	return destino if ResourceSaver.save(m, destino) == OK else ""
