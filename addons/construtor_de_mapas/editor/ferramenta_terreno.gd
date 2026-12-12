@tool
class_name CMFerramentaTerreno
extends RefCounted
## Ferramenta de terreno e escultura: o círculo na superfície, o arrasto que esculpe (um passo no
## Ctrl+Z por arrasto) e a simplificação ao soltar. Os pincéis são os do CMEscultura.

signal mudou

const FERRAMENTAS := [
	{"id": "subir", "nome": "Subir"}, {"id": "baixar", "nome": "Baixar"}, {"id": "suavizar", "nome": "Suavizar"},
	{"id": "aplainar", "nome": "Aplainar"}, {"id": "ruido", "nome": "Ruído"}, {"id": "pintar", "nome": "Pintar"},
]
const PERFIS := {"suave": "Suave", "linear": "Linear", "agudo": "Agudo", "solido": "Sólido"}
const DIRECOES := {"media": "Média", "vertice": "Por vértice", "face": "Pela face"}
## Os toques de um arrasto são muitos e se somam: a força do painel (0 a 100%) vale por arrasto, não por toque.
const FATOR_FORCA := {"subir": 0.3, "baixar": 0.3, "ruido": 0.3, "suavizar": 0.5, "aplainar": 0.6}
const VALORES_PADRAO := {
	"raio": 3.0, "forca": 0.5, "detalhe": 0.2, "ruido_escala": 3.0, "perfil": "suave", "direcao": "media", "simplificar": true,
}

var tela: Control
var param: Dictionary = VALORES_PADRAO.duplicate()
var ferr := "subir"
var camada := ""
var pintando := false
var invertendo := false
var _id := ""
var golpe: CMGolpeEscultura
var _golpe := 0
var _ultimo := Vector3.INF
var _t_ultimo := 0
var _caixa := AABB()
var _plano := {}


func definir_ferramenta(id: String) -> void:
	ferr = id
	mudou.emit()


func definir_camada(id: String) -> void:
	camada = id
	mudou.emit()


func camada_ativa() -> String:
	if camada != "":
		return camada
	return str(tela._kit().camadas()[0]["id"])


func ajustar_raio(dir: float) -> void:
	param["raio"] = snappedf(clampf(float(param["raio"]) * (1.12 if dir > 0 else 1.0 / 1.12), 0.25, 40.0), 0.05)
	mudou.emit()
	tela._aviso_curto("Tamanho %s m" % str(param["raio"]).replace(".", ","))


func ajustar_forca(dir: float) -> void:
	param["forca"] = snappedf(clampf(float(param["forca"]) + 0.1 * dir, 0.05, 1.0), 0.05)
	mudou.emit()
	tela._aviso_curto("Força %d %%" % int(round(float(param["forca"]) * 100.0)))


func _sob(pos: Vector2) -> Dictionary:
	return tela.vista.escolher(pos, ["esculturas"])


func _cor(ctrl: bool) -> Color:
	return CMTema.PERIGO if (ctrl and ferr in ["subir", "baixar"]) else CMTema.DESTAQUE


func hover() -> void:
	if pintando:
		return
	var h := _sob(tela._mouse)
	if h.is_empty():
		tela.vista.limpar_pincel()
		return
	tela.vista.mostrar_pincel(h["pos"], h["normal"], float(param["raio"]), _cor(Input.is_key_pressed(KEY_CTRL)), tela.vista.nos.get(h["id"]))


func iniciar(pos: Vector2, ctrl: bool) -> void:
	var h := _sob(pos)
	if h.is_empty():
		tela._aviso_curto("Clique sobre um terreno (crie um no painel) ou use Esculpir num bloco", true)
		return
	if golpe != null:   # ainda fechando o arrasto anterior: termina na hora
		fechar_agora()
	pintando = true
	invertendo = ctrl
	_golpe += 1
	_id = h["id"]
	_caixa = AABB(h["pos"], Vector3.ZERO)
	# Aplainar trava o plano no primeiro toque: horizontal no chão e em encostas suaves, pela face em paredes.
	var n: Vector3 = Vector3.UP if h["normal"].y > 0.7 else h["normal"]
	_plano = {"ponto": CMMapa.arr(h["pos"]), "normal": CMMapa.arr(n)}
	tela._arrasto = {"tipo": "terreno"}
	var kit: CMKit = tela._kit()
	golpe = CMGolpeEscultura.new(tela.cmd.mapa.achar(_id), func(c): return kit.cor_da_camada(c), bool(kit.dados.get("camadas_chapadas", false)))
	_ultimo = Vector3.INF
	_toque(h)


func mover(pos: Vector2) -> void:
	var h := _sob(pos)
	if h.is_empty() or h["id"] != _id:
		tela.vista.limpar_pincel()
		return
	tela.vista.mostrar_pincel(h["pos"], h["normal"], float(param["raio"]), _cor(invertendo), tela.vista.nos.get(_id))
	if h["pos"].distance_to(_ultimo) >= maxf(float(param["raio"]) * 0.25, 0.05) and Time.get_ticks_msec() - _t_ultimo >= 30:
		_toque(h)


## Uma vez por quadro (a tela chama enquanto há golpe): troca a malha pelo desenho que a tarefa em segundo
## plano terminou e, depois de soltar, grava o resultado no mapa quando o fechamento acaba.
func bombear() -> void:
	if golpe == null:
		return
	var r := golpe.bombear()
	if not r.is_empty() and r.has("mesh"):
		var no: Node3D = tela.vista.nos.get(golpe.id)
		if no != null and is_instance_valid(no) and no.has_node("Malha"):
			var am: ArrayMesh = r["mesh"]
			am.set_meta("cm_tri", r["tm"])
			(no.get_node("Malha") as MeshInstance3D).mesh = am
			tela.vista.atualizar_caixa_pegavel(golpe.id)
	if golpe.fechado:
		_gravar()


func _comprimento() -> float:
	if bool(param["simplificar"]) and ferr != "pintar" and float(param["detalhe"]) > 0.0:
		return maxf(float(param["raio"]) * float(param["detalhe"]), 0.03) * 0.7
	return 0.0


func _gravar() -> void:
	var g := golpe
	golpe = null
	if g.mudou:
		var d: Dictionary = g.dados_finais if g.fechado else g.dados()
		if not g.pronta.is_empty():
			CMGerador.registrar_escultura_pronta(g.id, g.pronta)
		tela.executar("escultura_definir", d)


## Soltou: o fechamento (resto da fila, simplificar, dados finais) roda em segundo plano e o quadro não
## trava; o mapa recebe o resultado quando a tarefa acaba (em `bombear`).
func terminar() -> void:
	if golpe != null and pintando:
		golpe.fechar(_comprimento())
	pintando = false
	_id = ""
	if tela._arrasto.get("tipo", "") == "terreno":
		tela._arrasto = {}
	hover()


## Fecha agora, esperando a tarefa (um novo arrasto começou antes do fim, ou um teste).
func fechar_agora() -> void:
	if golpe == null:
		return
	golpe.terminar(_comprimento())
	_gravar()


func _toque(h: Dictionary) -> void:
	tela.sons.tocar("esculpir", (0.8 if invertendo else 1.0) * {"baixar": 0.8, "suavizar": 1.15, "aplainar": 0.9, "ruido": 1.3}.get(ferr, 1.0))
	_ultimo = h["pos"]
	_t_ultimo = Time.get_ticks_msec()
	_caixa = _caixa.expand(h["pos"])
	var p := {"id": _id, "ferramenta": ferr, "centro": CMMapa.arr(h["pos"]), "normal": CMMapa.arr(h["normal"]), "raio": param["raio"],
		"forca": float(param["forca"]) * FATOR_FORCA.get(ferr, 1.0), "perfil": param["perfil"], "direcao": param["direcao"], "invertir": invertendo,
		"ruido_escala": param["ruido_escala"], "semente": _golpe, "camada": camada_ativa(), "detalhe": param["detalhe"],
		"plano": _plano}
	golpe.enfileirar(p)
