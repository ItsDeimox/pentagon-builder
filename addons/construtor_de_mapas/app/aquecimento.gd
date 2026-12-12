class_name CMAquecimento
extends RefCounted
## Aquecimento por trás da abertura: num mapa temporário, ensaia as primeiras interações (colocar a sala,
## selecionar, arrastar, G, cada material dos presets, janela com recorte, espelho, edição de malha, roda do
## Shift+A, clima) para o Godot compilar shaders e pipelines e carregar texturas antes de o usuário mexer.
## Sem isso, cada coisa nova travava 100 a 300 ms na primeira vez. A abertura cobre a tela inteira, então
## nada disto aparece. No fim tudo volta: o mapa, o desfazer, a seleção, a câmera, os sons e o "sujo".

const MATERIAIS := "res://addons/construtor_de_mapas/materiais/"
const SALA := "res://addons/construtor_de_mapas/presets/sala_8x8.preset.json"


## `completo`: também a grade com todos os materiais dos presets (carrega as texturas e compila os pipelines
## deles; ~1,7 s). O app só pede na primeira abertura de cada versão, quando ainda não há cache de shaders.
static func aquecer(tela: CMTela, completo := true) -> void:
	var arvore := tela.get_tree()
	var cmd := tela.cmd
	var cam := tela.vista.camera
	var guardado := {
		"mapa": cmd.mapa, "desfazer": cmd._desfazer.duplicate(), "refazer": cmd._refazer.duplicate(),
		"sujo": tela.sujo, "sons": tela.sons.ligado, "selecao": tela.vista.selecao.duplicate(),
		"pivo": cam.pivo, "distancia": cam.distancia, "guinada": cam.guinada, "arfagem": cam.arfagem,
	}
	var quadros := func(n: int) -> void:
		for k in n:
			await arvore.process_frame
	# A config fica como estava (algum atalho do ensaio pode gravá-la com o mapa temporário).
	var config := FileAccess.get_file_as_string(CMTela.CONFIG) if FileAccess.file_exists(CMTela.CONFIG) else ""
	tela.sons.ligado = false
	cmd.mapa = CMMapa.novo(str(guardado["mapa"].dados.get("kit", "res://kits/generico/kit.json")))
	tela.vista.reconstruir()
	cam.pivo = Vector3(0, 1, 0)
	cam.distancia = 14.0
	cam.guinada = deg_to_rad(25.0)
	cam.arfagem = deg_to_rad(-35.0)
	cam.aplicar()

	# A sala e uma fileira de caixas, uma por material dos presets (todos aparecem no mesmo quadro).
	tela.executar("fragmento_inserir", {"fragmento": SALA, "pos": [0, 0, 0]})
	var mats: Array = CMMateriais.listar_recursos().filter(func(m): return str(m["spec"]).begins_with(MATERIAIS)) if completo else []
	var ids: Array = []
	for i in mats.size():
		var x := -3.5 + (i % 8) * 1.0
		var z := -2.5 + (i / 8) * 1.0
		var r := tela.executar("bloco_criar", {"forma": "caixa", "min": [x, 0, z], "max": [x + 0.8, 0.8, z + 0.8]})
		if r.get("ok", false):
			ids.append(r["id"])
			tela._aplicar_material([r["id"]], str(mats[i]["spec"]))
	await quadros.call(3)
	var parede := ""
	for b in cmd.mapa.lista("blocos"):
		if str(b.get("material", "")) == "parede":
			parede = b["id"]
			break
	if parede != "":
		var bl := cmd.mapa.achar(parede)
		var centro: Vector3 = (CMMapa.v3(bl["min"]) + CMMapa.v3(bl["max"])) * 0.5
		var p := cam.unproject_position(centro + Vector3(0, 0.4, 0))
		# Selecionar (contorno, alças, painel), arrastar (prévia e medidas) e G cancelado.
		_mouse(tela, p, false, true)
		_mouse(tela, p, true, false)
		_mouse(tela, p, false, false)
		await quadros.call(2)
		_mouse(tela, p, false, true)
		_mouse(tela, p, true, false)
		for k in range(1, 7):
			_mover(tela, p + Vector2(k * 12, k * 3), true)
			await arvore.process_frame
		_mouse(tela, p + Vector2(72, 18), false, false)
		tela.executar("desfazer", {})
		await quadros.call(2)
		_tecla(tela, KEY_G)
		for k in 4:
			_mover(tela, p + Vector2(k * 8, 0), false)
			await arvore.process_frame
		_tecla(tela, KEY_ESCAPE)
		# Janela procedural: o recorte ao vivo na parede.
		tela.executar("modelo_colocar", {"cena": CMProcedural.PREFIXO + "janela", "pos": [centro.x, 1.0, centro.z]})
		await quadros.call(2)
		# Espelho e edição de malha (vértices, arestas, faces), e de volta.
		tela._selecionar([parede], false)
		await arvore.process_frame
		_tecla(tela, KEY_M, true)
		await quadros.call(2)
		_tecla(tela, KEY_TAB)
		await quadros.call(3)
		_tecla(tela, KEY_TAB)
		await quadros.call(2)
	# A roda do Shift+A (ícones e prévias das peças) e o seletor de clima.
	tela._abrir_roda("construir", tela.size * 0.5)
	await quadros.call(3)
	if tela._roda.visible:
		tela._roda.fechar(true)
	var clima_antes: String = tela.clima.preset
	var clima_ligado: bool = tela.clima.ligado
	for preset in ["entardecer", "noite"]:
		tela._definir_clima(true, preset, false)
		await quadros.call(2)
	tela._definir_clima(clima_ligado, clima_antes, false)

	# Tudo de volta como estava.
	tela._selecionar([], false)
	cmd.mapa = guardado["mapa"]
	cmd._desfazer = guardado["desfazer"]
	cmd._refazer = guardado["refazer"]
	tela.vista.reconstruir()
	tela._atualizar_explorador(true)
	tela._selecionar(guardado["selecao"], false)
	tela.sujo = guardado["sujo"]
	tela._atualizar_tudo()
	cam.pivo = guardado["pivo"]
	cam.distancia = guardado["distancia"]
	cam.guinada = guardado["guinada"]
	cam.arfagem = guardado["arfagem"]
	cam.aplicar()
	await quadros.call(2)
	tela.sons.ligado = guardado["sons"]
	if config != "" and FileAccess.get_file_as_string(CMTela.CONFIG) != config:
		var f := FileAccess.open(CMTela.CONFIG, FileAccess.WRITE)
		f.store_string(config)
		f.close()


static func _mover(tela: CMTela, p: Vector2, apertado: bool) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.relative = p - tela._mouse
	if apertado:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	tela._entrada_vista(e)


static func _mouse(tela: CMTela, p: Vector2, apertado: bool, so_mover: bool) -> void:
	if so_mover:
		_mover(tela, p, false)
		return
	var e := InputEventMouseButton.new()
	e.position = p
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = apertado
	if apertado:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	tela._entrada_vista(e)


static func _tecla(tela: CMTela, k: int, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	e.ctrl_pressed = ctrl
	tela._tecla(e)
