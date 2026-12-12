@tool
class_name CMPonteMCP
extends Node
## Servidor TCP local (127.0.0.1) que recebe comandos do servidor MCP.
## Uma mensagem JSON por linha: {"id": 1, "metodo": "bloco_criar", "params": {...}}
## Resposta: {"id": 1, "resultado": {...}}

const PORTA_PADRAO := 47820

## Executa um pedido e devolve o resultado (pode ser corrotina).
var tratar: Callable
var porta: int = PORTA_PADRAO
var _servidor := TCPServer.new()
var _clientes: Array = []   # [{peer, buffer}]


func _ready() -> void:
	porta = int(ProjectSettings.get_setting("construtor_de_mapas/porta_mcp", PORTA_PADRAO))
	if OS.has_environment("CM_PORTA"):   # mesma variável do servidor.py
		porta = int(OS.get_environment("CM_PORTA"))
	elif CMPastas.app:
		return   # no programa a ponte só abre se pedirem a porta (CM_PORTA)
	var e := _servidor.listen(porta, "127.0.0.1")
	if e != OK:
		push_warning("Pentagon Builder: porta %d ocupada; MCP ao vivo desligado." % porta)


func ativo() -> bool:
	return _servidor.is_listening()


func _exit_tree() -> void:
	for c in _clientes:
		c["peer"].disconnect_from_host()
	_clientes.clear()
	_servidor.stop()


func _process(_dt: float) -> void:
	if not _servidor.is_listening():
		return
	while _servidor.is_connection_available():
		var p := _servidor.take_connection()
		p.set_no_delay(true)
		_clientes.append({"peer": p, "buffer": PackedByteArray()})
	for c in _clientes.duplicate():
		var p: StreamPeerTCP = c["peer"]
		p.poll()
		if p.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_clientes.erase(c)
			continue
		var n := p.get_available_bytes()
		if n > 0:
			var r := p.get_data(n)
			if r[0] == OK:
				c["buffer"].append_array(r[1])
		while true:
			var buf: PackedByteArray = c["buffer"]
			var i := buf.find(10)
			if i < 0:
				break
			var linha := buf.slice(0, i).get_string_from_utf8()
			c["buffer"] = buf.slice(i + 1)
			if linha.strip_edges() != "":
				_responder(p, linha)


func _responder(p: StreamPeerTCP, linha: String) -> void:
	var pedido = JSON.parse_string(linha)
	var resposta := {}
	if typeof(pedido) != TYPE_DICTIONARY:
		resposta = {"id": null, "resultado": {"ok": false, "erro": "JSON inválido"}}
	else:
		var r = await tratar.call(str(pedido.get("metodo", "")), pedido.get("params", {}))
		resposta = {"id": pedido.get("id"), "resultado": r}
	if p.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		p.put_data((JSON.stringify(resposta) + "\n").to_utf8_buffer())
