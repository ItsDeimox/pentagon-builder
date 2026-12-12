@tool
class_name CMFerramentaPincel
extends RefCounted
## Ferramenta do pincel de props: o círculo na superfície, o arrasto que pinta (uma pincelada por
## arrasto, um passo no Ctrl+Z), a borracha (Ctrl ou a chave "apagar") e a paleta.

signal mudou   # a paleta ou os valores mudaram (o painel se refaz)

const VALORES_PADRAO := {
	"raio": 2.0, "densidade": 1.5, "espacamento": 0.4, "escala_min": 0.8, "escala_max": 1.2,
	"alinhar_normal": 0.0, "giro_aleatorio": true, "modo": "uniforme", "ruido_escala": 4.0,
}

var tela: Control
var paleta: Array = []   # [{cena, peso, colisao}]
var param: Dictionary = VALORES_PADRAO.duplicate()
var apagar := false
var pintando := false
var apagando := false
var _pincelada := ""
var _ultimo := Vector3.ZERO
var _golpe := 0
var _juncao := ""
var _hit := {}


func ativa() -> bool:
	return tela.ferramenta == "pincel"


func definir(chave: String, valor) -> void:
	param[chave] = valor
	if chave == "escala_min" and float(param["escala_max"]) < float(valor):
		param["escala_max"] = valor
	if chave == "escala_max" and float(param["escala_min"]) > float(valor):
		param["escala_min"] = valor
	if chave in ["raio"]:
		_hit = {}
		hover()
	mudou.emit()


func definir_apagar(v: bool) -> void:
	apagar = v
	mudou.emit()


## Clique num modelo da biblioteca: entra na paleta; de novo, sai.
func alternar_modelo(cena: String) -> void:
	for i in paleta.size():
		if paleta[i]["cena"] == cena:
			paleta.remove_at(i)
			mudou.emit()
			return
	paleta.append({"cena": cena, "peso": 1.0, "colisao": false})
	mudou.emit()


func tirar_modelo(i: int) -> void:
	if i >= 0 and i < paleta.size():
		paleta.remove_at(i)
		mudou.emit()


func definir_item(i: int, chave: String, valor) -> void:
	if i >= 0 and i < paleta.size():
		paleta[i][chave] = valor
		mudou.emit()


## Roda com Shift: tamanho. [ e ]: densidade.
func ajustar_raio(dir: float) -> void:
	definir("raio", snappedf(clampf(float(param["raio"]) * (1.12 if dir > 0 else 1.0 / 1.12), 0.25, 30.0), 0.05))
	tela._aviso_curto("Tamanho %s m" % str(param["raio"]))


func ajustar_densidade(dir: float) -> void:
	definir("densidade", snappedf(clampf(float(param["densidade"]) * (1.15 if dir > 0 else 1.0 / 1.15), 0.05, 40.0), 0.05))
	tela._aviso_curto("Densidade %s por m²" % str(param["densidade"]))


# --- mouse ------------------------------------------------------------------------

func _sob(pos: Vector2) -> Dictionary:
	return tela.vista.escolher(pos, ["blocos"])


## Círculo na superfície sob o mouse (sem apertar nada).
func hover() -> void:
	if pintando:
		return
	var h := _sob(tela._mouse)
	if h.is_empty():
		_hit = {}
		tela.vista.limpar_pincel()
		return
	var cor := CMTema.PERIGO if (apagar or Input.is_key_pressed(KEY_CTRL)) else CMTema.DESTAQUE
	if h.get("pos", Vector3.ZERO) == _hit.get("pos", Vector3.INF) and not _hit.is_empty():
		return
	_hit = h
	tela.vista.mostrar_pincel(h["pos"], h["normal"], float(param["raio"]), cor)


func iniciar(pos: Vector2, ctrl: bool) -> void:
	var h := _sob(pos)
	if h.is_empty():
		return
	apagando = apagar or ctrl
	if not apagando and paleta.is_empty():
		tela._aviso_curto("Escolha ao menos um modelo na biblioteca (clique nele)", true)
		return
	pintando = true
	_golpe += 1
	_juncao = "pincel%d" % _golpe
	_pincelada = ""
	tela._arrasto = {"tipo": "pincel"}
	_ultimo = h["pos"]
	_toque(h)


func mover(pos: Vector2) -> void:
	var h := _sob(pos)
	if h.is_empty():
		tela.vista.limpar_pincel()
		return
	var cor := CMTema.PERIGO if apagando else CMTema.DESTAQUE
	tela.vista.mostrar_pincel(h["pos"], h["normal"], float(param["raio"]), cor)
	_hit = h
	if h["pos"].distance_to(_ultimo) >= maxf(float(param["raio"]) * 0.35, 0.1):
		_ultimo = h["pos"]
		_toque(h)


func terminar() -> void:
	pintando = false
	_pincelada = ""
	if tela._arrasto.get("tipo", "") == "pincel":
		tela._arrasto = {}
	_hit = {}
	hover()


func _toque(h: Dictionary) -> void:
	tela.sons.tocar("pincel_apagar" if apagando else "pincel", randf_range(0.9, 1.3))
	var p := {"centro": CMMapa.arr(h["pos"]), "raio": param["raio"], "juntar": _juncao, "janela_ms": 600000}
	if apagando:
		tela.executar("pincel_apagar", p)
		return
	p["normal"] = CMMapa.arr(h["normal"])
	for k in ["densidade", "espacamento", "escala_min", "escala_max", "alinhar_normal", "giro_aleatorio", "modo", "ruido_escala"]:
		p[k] = param[k]
	if _pincelada != "" and tela.cmd.mapa.tipo_de(_pincelada) != "pinceladas":
		_pincelada = ""
	if _pincelada != "":
		p["pincelada"] = _pincelada
	else:
		p["paleta"] = paleta.duplicate(true)
		p["etiqueta"] = "Props"
	var r: Dictionary = tela.executar("pincel_pintar", p)
	if r.get("ok", false) and str(r.get("pincelada", "")) != "":
		_pincelada = r["pincelada"]
