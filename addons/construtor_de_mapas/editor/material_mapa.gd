@tool
class_name CMMaterialMapa
extends RefCounted
## Materiais próprios do mapa: cópias editáveis (cor, rugosidade, emissão) salvas como .tres numa pasta
## "materiais" ao lado do .mapa.json (ou em res://materiais_mapa/ sem mapa salvo). O bloco aponta para
## a cópia pelo `material_res` de sempre: o original (cor do kit ou .tres do projeto) nunca muda.
## As cópias guardam a cor chapada (sem textura de cor, a regra de arte do jogo) e o relevo do original
## (normal e rugosidade de ruído dos presets). Os líquidos (ShaderMaterial do liquido.gdshader) também copiam.

const PASTA_SEM_MAPA := "res://materiais_mapa/"
const RUGOSIDADE := 0.92


## Pasta das cópias do mapa em `caminho_mapa` (com a barra no fim).
static func pasta(caminho_mapa: String) -> String:
	if CMPastas.app:   # no programa, ao lado do mapa salvo; sem mapa, na pasta do usuário
		return (CMPastas.materiais() if caminho_mapa == "" else caminho_mapa.get_base_dir().path_join("materiais")) + "/"
	if caminho_mapa == "" or not caminho_mapa.begins_with("res://"):
		return PASTA_SEM_MAPA
	return caminho_mapa.get_base_dir().path_join("materiais") + "/"


## O material é uma cópia própria do mapa (pode editar sem mexer em nada de fora)?
static func eh_do_mapa(spec: String, caminho_mapa: String) -> bool:
	return spec.begins_with(pasta(caminho_mapa)) and spec.get_extension() == "tres"


## A cópia é editável aqui (cor, rugosidade, emissão)? StandardMaterial3D/ORMMaterial3D e os líquidos
## dos presets (shader com `cor`); outro shader é no inspetor.
static func editavel(spec: String, kit: CMKit) -> bool:
	if not CMPastas.eh_arquivo(spec):
		return true   # cor do kit: vira uma cópia chapada
	var m := CMMateriais.resolver(spec, kit)
	return m is BaseMaterial3D or _liquido(m)


static func _liquido(m) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).get_shader_parameter("cor") != null


## Nome de exibição de um spec (cor do kit ou recurso): o `resource_name` do material, se tiver (os
## presets têm o nome com acento), senão o nome do arquivo.
static func nome(spec: String) -> String:
	if CMPastas.eh_arquivo(spec):
		if spec.get_extension() in ["tres", "res", "material"] and ResourceLoader.exists(spec):
			var r := load(spec)
			if r != null and r.resource_name != "":
				return r.resource_name
		return spec.get_file().get_basename().capitalize().replace("_", " ")
	return spec.capitalize()


## Os valores atuais (cor, rugosidade, emissão e força da emissão) de um spec.
static func valores(spec: String, kit: CMKit) -> Dictionary:
	if not CMPastas.eh_arquivo(spec):
		return {"cor": kit.cor(spec) if kit else Color("8a8f98"), "rugosidade": RUGOSIDADE, "emissao": Color.BLACK, "forca": 0.0}
	var m := CMMateriais.resolver(spec, kit)
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return {"cor": b.albedo_color, "rugosidade": b.roughness,
			"emissao": b.emission if b.emission_enabled else Color.BLACK, "forca": b.emission_energy_multiplier if b.emission_enabled else 0.0}
	if _liquido(m):
		var sm := m as ShaderMaterial
		var f = sm.get_shader_parameter("emissivo")
		var r = sm.get_shader_parameter("rugosidade")
		return {"cor": sm.get_shader_parameter("cor"), "rugosidade": float(r) if r != null else 0.1,
			"emissao": sm.get_shader_parameter("cor") if f != null and float(f) > 0.0 else Color.BLACK, "forca": float(f) if f != null else 0.0}
	return {}


## Copia `spec` para a pasta do mapa e devolve o caminho da cópia ("" se não deu). Cor do kit vira um
## StandardMaterial3D chapado na mesma cor; um material editável é duplicado com o relevo (só a textura
## de cor sai).
static func duplicar(spec: String, kit: CMKit, caminho_mapa: String) -> String:
	var m: Material
	if CMPastas.eh_arquivo(spec):
		var orig := CMMateriais.resolver(spec, kit)
		if orig is BaseMaterial3D:
			m = (orig as BaseMaterial3D).duplicate(true)
			(m as BaseMaterial3D).albedo_texture = null
		elif _liquido(orig):
			m = (orig as ShaderMaterial).duplicate(true)
		else:
			return ""
	else:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = kit.cor(spec) if kit else Color("8a8f98")
		sm.roughness = RUGOSIDADE
		sm.metallic_specular = 0.3
		m = sm
	var dir := pasta(caminho_mapa)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var base := (spec.get_file().get_basename() if CMPastas.eh_arquivo(spec) else spec).to_snake_case()
	m.resource_name = nome(spec)
	if base == "":
		base = "material"
	var destino := dir + base + ".tres"
	var n := 2
	while FileAccess.file_exists(destino):
		destino = dir + "%s_%d.tres" % [base, n]
		n += 1
	m.resource_path = ""
	if ResourceSaver.save(m, destino) != OK:
		return ""
	m.take_over_path(destino)
	_avisar_editor()
	return destino


## Muda um campo ("cor", "rugosidade", "emissao", "forca") da cópia do mapa e salva o .tres. O recurso
## aberto é o mesmo que os blocos usam: a vista muda na hora.
static func editar(spec: String, kit: CMKit, campo: String, valor) -> bool:
	var m := CMMateriais.resolver(spec, kit)
	if _liquido(m):
		var sm := m as ShaderMaterial
		match campo:
			"cor":
				sm.set_shader_parameter("cor", valor)
			"rugosidade":
				sm.set_shader_parameter("rugosidade", clampf(float(valor), 0.0, 1.0))
			"forca":
				sm.set_shader_parameter("emissivo", maxf(float(valor), 0.0))
			_:
				return false
		CMAmostrasMaterial.esquecer(spec)
		return ResourceSaver.save(sm, spec) == OK
	if not (m is BaseMaterial3D):
		return false
	var b := m as BaseMaterial3D
	match campo:
		"cor":
			b.albedo_color = valor
		"rugosidade":
			b.roughness = clampf(float(valor), 0.0, 1.0)
		"emissao":
			b.emission = valor
			b.emission_enabled = b.emission_energy_multiplier > 0.0 and Color(valor).v > 0.0
		"forca":
			b.emission_energy_multiplier = maxf(float(valor), 0.0)
			b.emission_enabled = b.emission_energy_multiplier > 0.0 and b.emission.v > 0.0
		_:
			return false
	CMAmostrasMaterial.esquecer(spec)
	return ResourceSaver.save(b, spec) == OK


## Os materiais em uso no mapa (blocos e faces), sem repetir, na ordem em que aparecem.
static func em_uso(mapa: CMMapa) -> Array:
	var r: Array = []
	for b in mapa.lista("blocos"):
		var specs := [CMMateriais.spec_do_bloco(b)]
		if typeof(b.get("mat_faces")) == TYPE_DICTIONARY:
			specs.append_array(b["mat_faces"].values())
		for s in specs:
			if str(s) != "" and not r.has(str(s)):
				r.append(str(s))
	return r


## Quantos blocos usam `spec` (para avisar que editar a cópia muda todos eles).
static func usos(mapa: CMMapa, spec: String) -> int:
	var n := 0
	for b in mapa.lista("blocos"):
		if CMMateriais.spec_do_bloco(b) == spec or (typeof(b.get("mat_faces")) == TYPE_DICTIONARY and (b["mat_faces"] as Dictionary).values().has(spec)):
			n += 1
	return n


## No editor de verdade, o FileSystem da Godot passa a ver o .tres novo.
static func _avisar_editor() -> void:
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var ei = Engine.get_singleton("EditorInterface")
		if ei and ei.get_resource_filesystem():
			ei.get_resource_filesystem().scan()
