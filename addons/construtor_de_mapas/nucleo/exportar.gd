@tool
class_name CMExportar
extends RefCounted
## Exporta o mapa: .tscn do Godot (principal) e glTF/GLB (para outros motores).

const RAIZ := preload("../runtime/mapa_cena.gd")


static func caminho_cena(caminho_mapa: String) -> String:
	if caminho_mapa.ends_with(".mapa.json"):
		return caminho_mapa.trim_suffix(".mapa.json") + ".tscn"
	return caminho_mapa.get_basename() + ".tscn"


## Gera a .tscn. O nó "Manual" de uma cena já existente é preservado.
static func tscn(mapa: CMMapa, caminho: String) -> Dictionary:
	if caminho == "" or caminho == ".tscn":
		return {"ok": false, "erro": "Sem caminho para a cena"}
	var raiz: Node3D = RAIZ.new()
	raiz.name = caminho.get_file().get_basename().to_pascal_case()
	raiz.fonte = mapa.caminho
	var gerado := CMGerador.gerar(mapa, false)
	raiz.add_child(gerado)
	# Kit com adaptador: usa os componentes que o jogo já tem.
	var adaptado := CMAdaptador.aplicar(mapa, gerado, CMKit.carregar(str(mapa.dados.get("kit", ""))))
	var manual: Node = null
	if ResourceLoader.exists(caminho):
		var antiga = ResourceLoader.load(caminho, "", ResourceLoader.CACHE_MODE_IGNORE)
		if antiga is PackedScene:
			var inst: Node = antiga.instantiate()
			var m: Node = inst.get_node_or_null("Manual")
			if m:
				inst.remove_child(m)
				_reowner(m, inst)
				manual = m
			inst.free()
	if manual == null:
		manual = Node3D.new()
		manual.name = "Manual"
	raiz.add_child(manual)
	_dono(gerado, raiz)
	manual.owner = raiz
	_dono_manual(manual, raiz)
	var pacote := PackedScene.new()
	var e := pacote.pack(raiz)
	raiz.free()
	if e != OK:
		return {"ok": false, "erro": "Falha ao empacotar a cena (%d)" % e}
	var dir := caminho.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	e = ResourceSaver.save(pacote, caminho)
	if e != OK:
		return {"ok": false, "erro": "Falha ao salvar %s (%d)" % [caminho, e]}
	var r := {"ok": true, "caminho": caminho}
	if not adaptado.is_empty():
		var pp := CMAdaptador.pos_processar(caminho, adaptado)
		r["adaptador"] = adaptado["nome"]
		r["componentes_do_jogo"] = adaptado["componentes"]
		if not pp.get("ok", false):
			r["aviso"] = "Scripts do jogo que o kit não diz onde estão: %s" % ", ".join(pp.get("faltando", []))
	return r


static func _dono(no: Node, dono: Node) -> void:
	no.owner = dono
	if no.scene_file_path != "" and no != dono:
		return
	for c in no.get_children():
		_dono(c, dono)


## Guarda quem pertencia à cena antiga para restaurar o dono depois.
static func _reowner(no: Node, antigo: Node) -> void:
	for c in no.get_children():
		if c.owner == antigo:
			c.set_meta("_cm_manual", true)
		_reowner(c, antigo)


static func _dono_manual(no: Node, dono: Node) -> void:
	for c in no.get_children():
		if c.has_meta("_cm_manual"):
			c.remove_meta("_cm_manual")
			c.owner = dono
		_dono_manual(c, dono)


static func gltf(mapa: CMMapa, caminho: String) -> Dictionary:
	var raiz := Node3D.new()
	raiz.name = "Mapa"
	var gerado := CMGerador.gerar(mapa, false)
	raiz.add_child(gerado)
	# Ativadores e ouvintes viram nós vazios com o id e o tipo no nome.
	for grupo in ["Ativadores", "Ouvintes"]:
		var g := gerado.get_node(grupo)
		for c in g.get_children():
			var marcador := Node3D.new()
			marcador.name = "%s_%s" % [c.name, c.get("preset")]
			marcador.transform = c.transform
			g.add_child(marcador)
			g.remove_child(c)
			c.free()
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	var e := doc.append_from_scene(raiz, estado)
	if e != OK:
		raiz.free()
		return {"ok": false, "erro": "Falha ao converter para glTF (%d)" % e}
	var dir := caminho.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	e = doc.write_to_filesystem(estado, caminho)
	raiz.free()
	if e != OK:
		return {"ok": false, "erro": "Falha ao gravar %s (%d)" % [caminho, e]}
	return {"ok": true, "caminho": caminho}
