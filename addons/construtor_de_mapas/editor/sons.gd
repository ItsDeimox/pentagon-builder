@tool
class_name CMSons
extends Node
## Feedback sonoro do editor: sons curtos e suaves (arquivos .ogg em res://addons/construtor_de_mapas/sons/,
## gerados por scripts/gerar_sons.py). Volume próprio e interruptor (`ligado`, gravado na preferência
## "geral/sons" pela tela). Os hooks nas ferramentas são de uma linha:
##   sons.tocar("colocar")            toque curto (um AudioStreamPlayer por som, com polifonia)
##   sons.tocar("pincel", 1.1)        o segundo argumento é o pitch
##   sons.elastico(tamanho_em_m)      chamado a cada movimento de um arrasto que estica/encolhe:
##                                    o loop de elástico sobe e desce de tom com o tamanho e só soa enquanto
##                                    o mouse se move: parado, desce a rampa (80 ms) e pausa no ponto do loop;
##                                    mexendo de novo, retoma dali. O fim do arrasto vem de `ainda_ativo`
##                                    (a tela põe): rampa, para e solta um "boing".

const PASTA := "res://addons/construtor_de_mapas/sons/"
## Todos os eventos com som. A chave é o nome passado a tocar(); o valor, o arquivo (sem .ogg) e o ganho em dB (os arquivos já saem igualados por RMS; ajuste fino aqui).
const EVENTOS := {
	"colocar": ["colocar", 0.0], "apagar": ["apagar", 0.0], "selecionar": ["selecionar", 0.0],
	"desselecionar": ["desselecionar", 0.0], "encaixar": ["encaixar", 0.0], "passo": ["passo", 0.0], "trocar": ["trocar", 0.0],
	"ligar": ["ligar", 0.0], "disparo": ["disparo", 0.0], "erro": ["erro", 0.0], "pegar": ["pegar", 0.0],
	"soltar": ["soltar", 0.0], "elastico_solta": ["elastico_solta", 0.0], "confirmar": ["confirmar", 0.0],
	"cancelar": ["cancelar", 0.0], "desfazer": ["desfazer", 0.0], "refazer": ["refazer", 0.0],
	"extrudar": ["extrudar", 0.0], "inset": ["inset", 0.0], "chanfro": ["chanfro", 0.0], "cortar": ["cortar", 0.0],
	"menu_abrir": ["menu_abrir", 0.0], "menu_fechar": ["menu_fechar", 0.0], "pincel": ["pincel", 0.0],
	"pincel_apagar": ["pincel_apagar", 0.0], "esculpir": ["esculpir", 0.0], "ferramenta": ["ferramenta", 0.0],
	"girar": ["girar", 0.0], "agrupar": ["agrupar", 0.0],
	"espelhar": ["espelhar", 0.0], "fundir": ["fundir", 0.0], "ponte": ["ponte", 0.0], "material": ["material", 0.0],
	"busca": ["busca", 0.0],
	"roda_abrir": ["roda_abrir", 0.0], "roda_fatia": ["roda_fatia", 0.0],
	"roda_confirmar": ["roda_confirmar", 0.0], "roda_fechar": ["roda_fechar", 0.0],
}
## Intervalo mínimo (ms) entre dois toques do mesmo evento: pincel e escultura disparam dezenas por segundo.
const INTERVALO_MS := {"pincel": 110, "pincel_apagar": 110, "esculpir": 150, "encaixar": 40, "passo": 60, "girar": 60, "roda_fatia": 40}
const INTERVALO_PADRAO_MS := 30
const ELASTICO_PITCH_MIN := 0.84
const ELASTICO_PITCH_MAX := 1.85
const ELASTICO_PARADO := 0.1     # segundos sem chamadas (mouse parado) até o loop descer a rampa e pausar
const ELASTICO_PARADO_SNAP := 0.35 # com snap: segundos sem trocar de casa até pausar
const ELASTICO_FADE := 0.08      # duração da rampa de volume (sobe e desce), em segundos
const ELASTICO_FIM_OCIOSO := 3.0 # sem `ainda_ativo`: segundos parado até dar o arrasto por terminado
const ELASTICO_CARENCIA := 0.25  # segundos desde o início antes de consultar `ainda_ativo`

var ligado: bool = true
## Volume geral, linear (0 a 1). O ganho de cada som é somado em dB por cima.
var volume: float = 0.6
## Nos testes (sem som real) o loop não toca de fato; a chamada continua registrada.
var simulado: bool = false
## Registro das chamadas aceitas (ligado): [{nome, tom}] — usado pelos testes.
var registro: Array = []
var gravar_registro: bool = false
## Multiplica os intervalos mínimos (os testes põem 0 para chamar o mesmo evento em sequência).
var escala_intervalo: float = 1.0
var _ultimo_toque := {}

var _players := {}
var _fluxos := {}
var _elastico: AudioStreamPlayer
var _el_ativo := false
var _el_pausado := false
var _el_terminando := false
var _el_ganho := 0.0   # rampa 0..1 do volume do loop
## Posto pela tela: devolve true enquanto o arrasto/transformação que estica continua (mouse segurado, G/S/R ativo).
var ainda_ativo: Callable = Callable()
## Posto pela tela: passo da grade em metros (0 sem snap). Com snap o elástico só se move quando o valor alinhado muda.
var passo_grade: Callable = Callable()
var _el_passo := 0.0
var _el_valor := 0.0
var _el_pitch := 1.0
var _el_vol := 0.0   # 0..1, sobe com a velocidade da mudança
var _el_ultimo_msec := 0
var _el_inicio_msec := 0


func _ready() -> void:
	simulado = DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy"
	set_process(false)


## Toca o evento `nome` com pitch `tom`. Sem efeito se desligado ou se o nome não existe.
func tocar(nome: String, tom: float = 1.0) -> void:
	if not ligado:
		return
	# Enquanto estica, o elástico é o som principal: a bolinha de cada passo vira um clique curto, agudo e baixo.
	if nome == "encaixar" and _esticando():
		nome = "passo"
		tom = 1.0
	if not EVENTOS.has(nome):
		push_warning("CMSons: evento sem som: " + nome)
		return
	var agora := Time.get_ticks_msec()
	if agora - int(_ultimo_toque.get(nome, -100000)) < int(INTERVALO_MS.get(nome, INTERVALO_PADRAO_MS) * escala_intervalo):
		return
	_ultimo_toque[nome] = agora
	if gravar_registro:
		registro.append({"nome": nome, "tom": tom})
	if simulado:
		return
	var p := _player(nome)
	if p == null:
		return
	p.volume_db = linear_to_db(maxf(volume, 0.0001)) + float(EVENTOS[nome][1])
	p.pitch_scale = clampf(tom * randf_range(0.97, 1.03), 0.25, 4.0)
	p.play()


## Hook do arrasto que estica/encolhe: `tamanho` em metros (ou qualquer medida que cresce). Chamado a cada movimento do mouse.
## O loop do elástico só soa enquanto o mouse se move: ao parar, o volume cai em ~80 ms (rampa, sem degrau) e o loop PAUSA na
## posição em que estava; ao mexer de novo, sobe a rampa e retoma dali. O fim do arrasto (soltar, confirmar, cancelar) é
## detectado por `ainda_ativo` (Callable sem argumentos, posto pela tela): então o loop desce a rampa, para e solta o "boing".
## Sem `ainda_ativo`, o fim vem depois de ELASTICO_FIM_OCIOSO segundos parado.
func elastico(tamanho: float) -> void:
	if not ligado:
		return
	# Com snap, o que move o som é a troca de casa da grade (o valor alinhado), não o mouse cru: só conta quando o valor
	# alinhado muda; entre uma casa e outra o loop pausa (com a rampa) e o tom só anda por casas.
	var passo := 0.0
	if passo_grade.is_valid():
		passo = float(passo_grade.call())
	if passo > 0.0:
		tamanho = snappedf(tamanho, passo)
	var agora := Time.get_ticks_msec()
	if _el_ativo and not _el_terminando and passo > 0.0 and is_equal_approx(tamanho, _el_valor):
		_el_passo = passo
		return
	_el_passo = passo
	var dt := maxf(float(agora - _el_ultimo_msec) / 1000.0, 0.001)
	var vel := absf(tamanho - _el_valor) / dt
	if _el_terminando:
		_finalizar_elastico()   # um arrasto novo começou antes da rampa do anterior acabar
	if not _el_ativo:
		_el_ativo = true
		_el_pausado = false
		_el_ganho = 0.0
		_el_inicio_msec = agora
		_el_vol = 0.0
		_el_valor = tamanho
		_el_pitch = _pitch_de(tamanho)
		vel = 0.0
		if gravar_registro:
			registro.append({"nome": "elastico", "tom": _el_pitch})
		_garantir_elastico()
		if _elastico and not simulado:
			_elastico.volume_db = -80.0
			_elastico.stream_paused = false
			_elastico.play()
		set_process(true)
	elif _el_pausado:
		_el_pausado = false   # retoma de onde parou (o fluxo estava em pausa, não parado)
		if _elastico and not simulado:
			_elastico.stream_paused = false
	# Quanto mais rápido muda, mais alto soa (1 m/s já é cheio); mudança lenta deixa só um murmúrio.
	_el_vol = maxf(_el_vol, clampf(vel / 3.0, 0.0, 1.0))
	_el_valor = tamanho
	_el_ultimo_msec = agora


func _esticando() -> bool:
	if not _el_ativo or _el_terminando:
		return false
	return not ainda_ativo.is_valid() or Time.get_ticks_msec() - _el_inicio_msec <= int(ELASTICO_CARENCIA * 1000.0) or bool(ainda_ativo.call())


func elastico_ativo() -> bool:
	return _el_ativo


## Verdadeiro com o loop em pausa (mouse parado durante o arrasto).
func elastico_pausado() -> bool:
	return _el_pausado


## Tom do som de colocar: INVERSO do tamanho (maior dimensão em m, curva logarítmica). Peça pequena = aguda, grande = grave:
## 0,5 m = 1,5x; 1 m = 1,28x; 2 m = 1,06x; 4 m = 0,84x; 8 m ou mais = 0,7x.
static func tom_colocar(tamanho: float) -> float:
	return clampf(1.5 - 0.22 * log(maxf(tamanho, 0.25) / 0.5) / log(2.0), 0.7, 1.5)


func _pitch_de(tamanho: float) -> float:
	return clampf(0.62 + sqrt(maxf(tamanho, 0.0)) * 0.35, ELASTICO_PITCH_MIN, ELASTICO_PITCH_MAX)


func _process(dt: float) -> void:
	_atualizar_elastico(dt, Time.get_ticks_msec())


## Um passo da máquina do elástico (separado de _process para os testes simularem tempo): rampa de volume, pausa,
## retomada e fim. `agora` em ms.
func _atualizar_elastico(dt: float, agora: int) -> void:
	if not _el_ativo:
		set_process(false)
		return
	var ocioso := float(agora - _el_ultimo_msec) / 1000.0
	var movendo := ocioso < (ELASTICO_PARADO_SNAP if _el_passo > 0.0 else ELASTICO_PARADO) and ligado and not _el_terminando
	if movendo:
		_el_pitch = lerpf(_el_pitch, _pitch_de(_el_valor), clampf(dt * 6.0, 0.0, 1.0))
	_el_vol = move_toward(_el_vol, 0.0, dt * 1.2)
	_el_ganho = move_toward(_el_ganho, 1.0 if movendo else 0.0, dt / ELASTICO_FADE)
	if not _el_terminando:
		var acabou := not ligado or ocioso > ELASTICO_FIM_OCIOSO
		if not acabou and ainda_ativo.is_valid() and agora - _el_inicio_msec > int(ELASTICO_CARENCIA * 1000.0):
			acabou = not bool(ainda_ativo.call())
		if acabou:
			_el_terminando = true
			if agora - _el_inicio_msec > 220:
				tocar("elastico_solta", clampf(_el_pitch, 0.8, 1.8))
	if _elastico and not simulado:
		# Amplitude ao quadrado da rampa: o último passo antes de zero é inaudível (sem clique).
		var amp := volume * (0.35 + 0.65 * _el_vol) * _el_ganho * _el_ganho
		_elastico.volume_db = linear_to_db(maxf(amp, 0.00001)) - 12.0
		_elastico.pitch_scale = _el_pitch
	if _el_ganho <= 0.0:
		if _el_terminando:
			_finalizar_elastico()
		elif not movendo and not _el_pausado:
			_el_pausado = true
			if _elastico and not simulado:
				_elastico.stream_paused = true


func _finalizar_elastico() -> void:
	_el_ativo = false
	_el_terminando = false
	_el_pausado = false
	_el_ganho = 0.0
	set_process(false)
	if _elastico and _elastico.playing:
		_elastico.stop()
	if _elastico:
		_elastico.stream_paused = false


func _garantir_elastico() -> void:
	if _elastico != null or simulado:
		return
	var s := _carregar("elastico")
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s.loop = true
	_elastico = AudioStreamPlayer.new()
	_elastico.stream = s
	add_child(_elastico)


func _player(nome: String) -> AudioStreamPlayer:
	if _players.has(nome):
		return _players[nome]
	var s := _carregar(EVENTOS[nome][0])
	if s == null:
		_players[nome] = null
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.max_polyphony = 4
	add_child(p)
	_players[nome] = p
	return p


func _carregar(arquivo: String) -> AudioStream:
	if _fluxos.has(arquivo):
		return _fluxos[arquivo]
	var caminho := PASTA + arquivo + ".ogg"
	var s: AudioStream = null
	if ResourceLoader.exists(caminho):
		s = load(caminho)
	elif FileAccess.file_exists(caminho):
		# Ainda não importado pelo editor: lê o .ogg cru.
		s = AudioStreamOggVorbis.load_from_file(caminho)
	_fluxos[arquivo] = s
	return s
