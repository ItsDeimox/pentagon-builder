extends SceneTree
## Linha de comando do construtor (usada pelo MCP quando o editor está fechado).
##
## godot --headless --path <projeto> --script res://addons/construtor_de_mapas/nucleo/cli.gd -- <mapa.json> <metodo> [params-json]
##
## Imprime uma linha "CMRESULT {json}". Comandos que alteram o mapa salvam o .mapa.json e regeram a .tscn.

const SO_LEITURA := ["mapa_resumo", "kit_listar", "traco_estilos", "verificar", "simular", "exportar", "mapa_abrir"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		_fim({"ok": false, "erro": "uso: -- <mapa.json> <metodo> [params-json]"})
		return
	var caminho := _res(args[0])
	var metodo := args[1]
	var p := {}
	if args.size() >= 3 and args[2] != "":
		var texto := args[2]
		if texto.begins_with("@"):
			texto = FileAccess.get_file_as_string(texto.substr(1))
		var lido = JSON.parse_string(texto)
		if typeof(lido) != TYPE_DICTIONARY:
			_fim({"ok": false, "erro": "params não é um objeto JSON"})
			return
		p = lido
	var cmd: CMComandos
	if metodo == "mapa_novo":
		cmd = CMComandos.new()
		p["caminho"] = caminho
		var r := cmd.executar("mapa_novo", p)
		r.merge(cmd.mapa_salvar({}), true)
		_fim(r)
		return
	var m := CMMapa.carregar(caminho)
	if m == null:
		_fim({"ok": false, "erro": "Mapa não encontrado: %s" % caminho})
		return
	cmd = CMComandos.new(m)
	var r := cmd.executar(metodo, p)
	if r.get("ok", false) and metodo not in SO_LEITURA and metodo != "mapa_salvar":
		var s := cmd.mapa_salvar({})
		if not s.get("ok", false):
			r["aviso"] = s.get("erro", "")
	_fim(r)


func _res(c: String) -> String:
	if c.begins_with("res://") or c.begins_with("user://"):
		return c
	var proj := ProjectSettings.globalize_path("res://").replace("\\", "/")
	var abs_c := c.replace("\\", "/")
	if abs_c.to_lower().begins_with(proj.to_lower()):
		return "res://" + abs_c.substr(proj.length())
	return abs_c


func _fim(r: Dictionary) -> void:
	print("CMRESULT " + JSON.stringify(r))
	quit(0 if r.get("ok", false) else 1)
