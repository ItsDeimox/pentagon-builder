extends SceneTree
## Gera os modelos simples do kit genérico (rodar uma vez, sem janela):
## godot --headless --path . --script res://kits/generico/gerar_modelos.gd

const PASTA := "res://kits/generico/modelos/"


func _initialize() -> void:
	_salvar("porta", _porta())
	_salvar("porta_animada", _porta_animada())
	_salvar("caixote", _caixote())
	_salvar("pilar", _pilar())
	_salvar("mesa", _mesa())
	_salvar("luminaria", _luminaria())
	_salvar("grade_metal", _grade())
	# Peças de traço (muro e cerca) ficam fora da biblioteca de modelos.
	DirAccess.make_dir_recursive_absolute("res://kits/generico/pecas")
	_salvar_em("res://kits/generico/pecas/", "muro", _muro())
	_salvar_em("res://kits/generico/pecas/", "muro_pilar", _muro_pilar())
	_salvar_em("res://kits/generico/pecas/", "cerca", _cerca())
	_salvar_em("res://kits/generico/pecas/", "cerca_poste", _cerca_poste())
	_salvar_em("res://kits/generico/pecas/", "cerca_portao", _cerca_portao())
	_salvar_em("res://kits/generico/pecas/", "muro_portao", _muro_portao())
	print("modelos gerados")
	quit()


func _muro() -> Node3D:
	# Módulo de 2 m ao longo de X, base no chão, centro na origem.
	var r := Node3D.new()
	var pedra := _mat("8f8a84")
	var topo := _mat("a7a29b")
	_caixa(r, "Corpo", Vector3(2.0, 1.3, 0.4), Vector3(0, 0.65, 0), pedra)
	_caixa(r, "Topo", Vector3(2.04, 0.12, 0.5), Vector3(0, 1.36, 0), topo)
	_caixa(r, "Rodape", Vector3(2.0, 0.16, 0.48), Vector3(0, 0.08, 0), topo)
	return r


func _muro_pilar() -> Node3D:
	var r := Node3D.new()
	var pedra := _mat("7f7a74")
	var topo := _mat("a7a29b")
	_caixa(r, "Corpo", Vector3(0.6, 1.6, 0.6), Vector3(0, 0.8, 0), pedra)
	_caixa(r, "Capitel", Vector3(0.72, 0.14, 0.72), Vector3(0, 1.67, 0), topo)
	_caixa(r, "Ponta", Vector3(0.36, 0.18, 0.36), Vector3(0, 1.83, 0), topo)
	return r


func _cerca() -> Node3D:
	var r := Node3D.new()
	var madeira := _mat("8a6a48")
	_caixa(r, "Trave1", Vector3(2.0, 0.09, 0.05), Vector3(0, 0.35, 0), madeira)
	_caixa(r, "Trave2", Vector3(2.0, 0.09, 0.05), Vector3(0, 0.8, 0), madeira)
	for k in 4:
		_caixa(r, "Ripa%d" % k, Vector3(0.12, 1.0, 0.04), Vector3(-0.75 + k * 0.5, 0.5, 0.045), madeira)
	return r


func _cerca_poste() -> Node3D:
	var r := Node3D.new()
	var madeira := _mat("6e5236")
	_caixa(r, "Poste", Vector3(0.14, 1.15, 0.14), Vector3(0, 0.575, 0), madeira)
	_caixa(r, "Ponta", Vector3(0.18, 0.06, 0.18), Vector3(0, 1.18, 0), madeira)
	return r


func _cerca_portao() -> Node3D:
	# Folha de 1,2 m com a dobradiça na origem, abrindo para +X.
	var r := Node3D.new()
	var madeira := _mat("9a7854")
	_caixa(r, "Trave1", Vector3(1.2, 0.1, 0.05), Vector3(0.6, 0.3, 0), madeira)
	_caixa(r, "Trave2", Vector3(1.2, 0.1, 0.05), Vector3(0.6, 0.9, 0), madeira)
	_caixa(r, "Diagonal", Vector3(1.3, 0.08, 0.04), Vector3(0.6, 0.6, 0.03), madeira).rotation.z = 0.46
	for k in 3:
		_caixa(r, "Ripa%d" % k, Vector3(0.1, 1.0, 0.04), Vector3(0.1 + k * 0.5, 0.55, -0.03), madeira)
	return r


func _muro_portao() -> Node3D:
	# Folha de ferro de 1 m com a dobradiça na origem, abrindo para +X.
	var r := Node3D.new()
	var ferro := _mat("3b3f45", 0.0, 0.6)
	_caixa(r, "Base", Vector3(1.0, 0.06, 0.05), Vector3(0.5, 0.2, 0), ferro)
	_caixa(r, "Topo", Vector3(1.0, 0.06, 0.05), Vector3(0.5, 1.5, 0), ferro)
	for k in 6:
		_cil(r, "Barra%d" % k, 0.025, 1.5, Vector3(0.08 + k * 0.17, 0.9, 0), ferro)
	return r


func _salvar_em(pasta: String, nome: String, r: Node3D) -> void:
	r.name = nome.to_pascal_case()
	for c in r.find_children("*", "", true, false):
		c.owner = r
	var cena := PackedScene.new()
	cena.pack(r)
	ResourceSaver.save(cena, pasta + nome + ".tscn")
	r.free()


func _mat(cor: String, emissao := 0.0, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(cor)
	m.roughness = 0.75
	m.metallic = metal
	if emissao > 0.0:
		m.emission_enabled = true
		m.emission = Color(cor)
		m.emission_energy_multiplier = emissao
	return m


func _caixa(pai: Node, nome: String, tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nome
	var b := BoxMesh.new()
	b.size = tam
	b.material = mat
	mi.mesh = b
	mi.position = pos
	pai.add_child(mi)
	return mi


func _cil(pai: Node, nome: String, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nome
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.material = mat
	mi.mesh = c
	mi.position = pos
	pai.add_child(mi)
	return mi


func _porta() -> Node3D:
	var r := Node3D.new()
	var madeira := _mat("6b4a32")
	var escura := _mat("4a3324")
	_caixa(r, "Folha", Vector3(1.0, 2.4, 0.12), Vector3(0, 1.2, 0), madeira)
	_caixa(r, "Almofada1", Vector3(0.7, 0.8, 0.14), Vector3(0, 1.75, 0), escura)
	_caixa(r, "Almofada2", Vector3(0.7, 0.8, 0.14), Vector3(0, 0.75, 0), escura)
	_cil(r, "Macaneta", 0.04, 0.2, Vector3(0.38, 1.1, 0), _mat("c8a24a", 0.0, 0.8)).rotation.x = PI / 2
	return r


func _porta_animada() -> Node3D:
	var r := Node3D.new()
	var dobradica := Node3D.new()
	dobradica.name = "Dobradica"
	dobradica.position = Vector3(-0.5, 0, 0)
	r.add_child(dobradica)
	var folha := _porta()
	folha.name = "Folha"
	folha.position = Vector3(0.5, 0, 0)
	dobradica.add_child(folha)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	r.add_child(ap)
	var lib := AnimationLibrary.new()
	var anim := Animation.new()
	anim.length = 0.7
	var t := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t, NodePath("Dobradica:rotation"))
	anim.track_insert_key(t, 0.0, Vector3.ZERO)
	anim.track_insert_key(t, 0.7, Vector3(0, deg_to_rad(-100), 0))
	anim.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
	lib.add_animation("abrir", anim)
	ap.add_animation_library("", lib)
	return r


func _caixote() -> Node3D:
	var r := Node3D.new()
	var madeira := _mat("9a7148")
	var faixa := _mat("6e4f31")
	_caixa(r, "Corpo", Vector3(1, 1, 1), Vector3(0, 0.5, 0), madeira)
	for y in [0.08, 0.92]:
		_caixa(r, "Faixa%s" % y, Vector3(1.02, 0.1, 1.02), Vector3(0, y, 0), faixa)
	return r


func _pilar() -> Node3D:
	var r := Node3D.new()
	var pedra := _mat("a39e94")
	_caixa(r, "Base", Vector3(0.8, 0.25, 0.8), Vector3(0, 0.125, 0), pedra)
	_cil(r, "Fuste", 0.28, 2.5, Vector3(0, 1.5, 0), pedra)
	_caixa(r, "Capitel", Vector3(0.8, 0.25, 0.8), Vector3(0, 2.875, 0), pedra)
	return r


func _mesa() -> Node3D:
	var r := Node3D.new()
	var madeira := _mat("7c5a3c")
	_caixa(r, "Tampo", Vector3(1.6, 0.08, 0.9), Vector3(0, 0.76, 0), madeira)
	for x in [-0.7, 0.7]:
		for z in [-0.35, 0.35]:
			_caixa(r, "Perna", Vector3(0.08, 0.72, 0.08), Vector3(x, 0.36, z), madeira)
	return r


func _luminaria() -> Node3D:
	var r := Node3D.new()
	_cil(r, "Haste", 0.04, 1.6, Vector3(0, 0.8, 0), _mat("33363b", 0.0, 0.6))
	_cil(r, "Base", 0.22, 0.06, Vector3(0, 0.03, 0), _mat("33363b", 0.0, 0.6))
	var globo := MeshInstance3D.new()
	globo.name = "Globo"
	var s := SphereMesh.new()
	s.radius = 0.18
	s.height = 0.36
	s.material = _mat("ffd9a0", 2.0)
	globo.mesh = s
	globo.position = Vector3(0, 1.7, 0)
	r.add_child(globo)
	return r


func _grade() -> Node3D:
	var r := Node3D.new()
	var metal := _mat("5d6168", 0.0, 0.7)
	_caixa(r, "Topo", Vector3(2, 0.08, 0.08), Vector3(0, 2.36, 0), metal)
	_caixa(r, "Fundo", Vector3(2, 0.08, 0.08), Vector3(0, 0.04, 0), metal)
	for i in 9:
		_caixa(r, "Barra%d" % i, Vector3(0.05, 2.4, 0.05), Vector3(-0.9 + i * 0.225, 1.2, 0), metal)
	return r


func _salvar(nome: String, raiz: Node3D) -> void:
	raiz.name = nome.to_pascal_case()
	_dono(raiz, raiz)
	var p := PackedScene.new()
	p.pack(raiz)
	DirAccess.make_dir_recursive_absolute(PASTA)
	var e := ResourceSaver.save(p, PASTA + nome + ".tscn")
	if e != OK:
		push_error("falha ao salvar %s: %d" % [nome, e])
	raiz.free()


func _dono(n: Node, dono: Node) -> void:
	for c in n.get_children():
		c.owner = dono
		_dono(c, dono)
