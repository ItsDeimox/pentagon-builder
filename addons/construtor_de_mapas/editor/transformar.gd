@tool
class_name CMTransformar
extends RefCounted
## Mover, girar e escalar como no Blender: G, R e S sobre a seleção (uma ou várias peças).
## X/Y/Z trava o eixo (Shift+X trava o plano sem X), números digitados dão o valor exato,
## Enter ou clique confirma, Esc ou clique direito cancela, Ctrl inverte o snap.
## No modo edição, age sobre partes dos blocos (cantos), e pelo gizmo soltar o botão confirma.
## Espaço Global/Local (botão da barra; a tecla do eixo apertada de novo troca, como no Blender: R Z Z = eixo
## local) vale para mover, girar e escalar. R de novo no giro é o trackball (R R): o mouse gira o objeto em
## volta do centro, relativo à vista e à orientação que ele tem agora.

const NOMES := {"deslizar": "Deslizar", "mover": "Mover", "girar": "Girar", "escalar": "Escalar", "inset": "Inset", "chanfro": "Chanfro", "arco": "Arco", "ponte": "Ponte"}
## Operações de malha que o mouse dosa com um número só (a espessura, a largura…), sem eixo.
const OPERACOES := ["inset", "chanfro", "arco", "ponte", "deslizar"]

var tela   # CMTela
var ativo := false
var modo := ""
var ids: Array = []
var pivo := Vector3.ZERO
var caixa0 := AABB()
var mouse0 := Vector2.ZERO
var eixo := ""          # "", "x", "y", "z" ou "-x", "-y", "-z" (plano sem aquele eixo)
var digitado := ""
var tem_bloco := false
var delta := Vector3.ZERO
var graus := 0.0
var escala := Vector3.ONE
var _ang_ultimo := 0.0
var _ang_acum := 0.0
var _snap := {}
## Modo edição: {id: [cantos]} e as caixas dos blocos no começo.
var partes := {}
var caixas0 := {}
## Começou arrastando um gizmo: soltar o botão confirma.
var pelo_arrasto := false
## Edição de malha: {id do bloco: [vértices]}. Vazio fora dela. O eixo do giro é o do mundo escolhido
## (X/Y/Z) ou, sem eixo, o da vista, como no Blender.
var malha := {}
var giro_eixo := Vector3.UP
## Espaço dos eixos X/Y/Z: a orientação do bloco ativo (`base`) quando `eixo_local`. `_toques` conta quantas
## vezes a tecla do eixo foi apertada seguidas (1 = o espaço da preferência, 2 = o outro, 3 = sem eixo).
var base := Basis.IDENTITY
var eixo_local := false
var _toques := 0
## R R: giro livre pela vista. `rotacao` é a rotação do momento (eixo e ângulo ou trackball).
var trackball := false
var rotacao := Basis.IDENTITY
## Eixo "n": a direção `eixo_n` (a normal da extrusão). `eixo_base` é o eixo de partida, ao qual
## apertar X/Y/Z de novo volta ("n" no extrude, "" no resto).
var eixo_n := Vector3.UP
var eixo_base := ""
## Inset: espessura em metros; `individual` encolhe cada face sozinha.
var param := 0.0
var individual := false
## Chanfro: número de segmentos (a roda do mouse muda).
var segmentos := 1
## Ponte (B): a forma da curva (a roda com Ctrl troca). `param` é a curvatura (fator do perfil, -2 a 2) e `segmentos - 1` os cortes.
var forma_ponte := "liso"
## Chanfro: "Clamp Overlap" do Blender (C). Desligado a largura não tem teto; ligado ela para antes de a geometria se cruzar.
var limitar := false
## Inset com espelho (B): a borda nos planos do espelho fica colada neles. Vale até ser trocado, como no Blender.
var colar_espelho := false
## Edge/Vertex Slide (G G): E liga o even, F inverte os lados, Alt liga/desliga o clamp (padrão ligado).
var desl_even := false
var desl_flip := false
var desl_clamp := true


func _init(p_tela) -> void:
	tela = p_tela


func iniciar(p_modo: String, p_ids: Array, p_partes: Dictionary = {}) -> bool:
	var v = tela.vista
	partes = {}
	caixas0 = {}
	malha = {}
	giro_eixo = Vector3.UP
	pelo_arrasto = false
	_zerar_espaco()
	if not p_partes.is_empty():
		if p_modo == "girar":
			tela._aviso_curto("Partes não giram: o bloco é uma caixa alinhada. Gire o bloco inteiro no modo objeto (Tab).")
			return false
		for id in p_partes:
			if tela.cmd.mapa.tipo_de(id) == "blocos" and not p_partes[id].is_empty():
				partes[id] = p_partes[id].duplicate()
				caixas0[id] = CMMapa.aabb_bloco(tela.cmd.mapa.achar(id))
		if partes.is_empty():
			return false
		ids = partes.keys()
		caixa0 = CMEdicao.caixa_das_partes(caixas0, partes)
		pivo = CMEdicao.centro(caixas0, partes)
		tem_bloco = false
		modo = p_modo
	else:
		# Filhos (explorador) vão junto com o pai; grupos não têm nó, só os filhos.
		ids = tela.cmd.com_filhos(p_ids).filter(func(x): return tela.cmd.mapa.tipo_de(x) in ["blocos", "tracos", "ativadores", "ouvintes"])
		if ids.is_empty():
			return false
		caixa0 = v.caixa_selecao(ids)
		if caixa0.size == Vector3.ZERO and caixa0.position == Vector3.ZERO:
			caixa0 = tela.cmd.caixa_de(ids)
		modo = p_modo
		tem_bloco = ids.any(func(x): return tela.cmd.mapa.tipo_de(x) == "blocos")
		base = tela.base_local(ids)
		var c := caixa0.get_center()
		# Girar e escalar pela base: o que está no chão continua no chão.
		pivo = Vector3(c.x, caixa0.position.y, c.z)
	mouse0 = tela._mouse
	eixo = ""
	digitado = ""
	delta = Vector3.ZERO
	graus = 0.0
	escala = Vector3.ONE
	_ang_acum = 0.0
	_ang_ultimo = _angulo_tela(mouse0)
	ativo = true
	tela.sons.tocar("encaixar")
	atualizar()
	return true


## G, R e S sobre vértices de malha: `alvos` = {id do bloco: [vértices]}. Pivô = centro dos pontos.
func iniciar_malha(p_modo: String, alvos: Dictionary, p_normal: Vector3 = Vector3.ZERO) -> bool:
	var pts: Array = []
	for id in alvos:
		var todos: PackedVector3Array = tela.edicao_malha.pontos_mundo(id)
		for i in alvos[id]:
			pts.append(todos[int(i)])
	if pts.is_empty():
		return false
	partes = {}
	caixas0 = {}
	pelo_arrasto = false
	_zerar_espaco()
	malha = alvos.duplicate(true)
	ids = malha.keys()
	base = tela.base_local(ids)
	tem_bloco = false
	modo = p_modo
	var c := Vector3.ZERO
	var caixa := AABB(pts[0], Vector3.ZERO)
	for p: Vector3 in pts:
		c += p
		caixa = caixa.expand(p)
	pivo = c / pts.size()
	if tela.edicao_malha.pivo_custom != null and p_modo in ["girar", "escalar"]:
		pivo = tela.edicao_malha.pivo_custom
	caixa0 = caixa
	mouse0 = tela._mouse
	param = 0.0
	individual = false
	limitar = false
	desl_even = false
	desl_flip = false
	desl_clamp = true
	segmentos = 1
	eixo_base = "n" if p_normal.length() > 0.0001 else ""
	eixo_n = p_normal.normalized() if eixo_base == "n" else Vector3.UP
	eixo = eixo_base
	digitado = ""
	delta = Vector3.ZERO
	graus = 0.0
	escala = Vector3.ONE
	_ang_acum = 0.0
	giro_eixo = tela.vista.camera.global_basis.z
	_ang_ultimo = _angulo_tela(mouse0)
	ativo = true
	tela.sons.tocar("encaixar")
	atualizar()
	return true


func _zerar_espaco() -> void:
	base = Basis.IDENTITY
	eixo_local = false
	_toques = 0
	trackball = false
	rotacao = Basis.IDENTITY


## Põe o eixo `n` ("x", "y", "z", "-x"…, ou "t" = trackball) como se a tecla tivesse sido apertada; `local`
## escolhe o espaço (o gizmo manda o que está na barra).
func definir_eixo(n: String, local: bool) -> void:
	if n == "t":
		trackball = true
		eixo = ""
		eixo_local = false
	else:
		trackball = false
		eixo = n
		eixo_local = local
		_toques = 1
	_recomecar_angulo()
	atualizar()


## Aperta da tecla do eixo: o mesmo eixo três vezes anda por espaço da preferência, o outro espaço e sem eixo.
func _tecla_eixo(n: String) -> void:
	trackball = false
	var pref_local: bool = tela.espaco == "local"
	if eixo == n and eixo != "" and eixo != eixo_base:
		_toques += 1
		if _toques == 2:
			eixo_local = not pref_local
		else:
			eixo = eixo_base
			eixo_local = false
			_toques = 0
	else:
		eixo = n
		eixo_local = pref_local
		_toques = 1
	_recomecar_angulo()
	atualizar()


## T no meio do G/R/S: o espaço (Global/Local) acabou de trocar; o eixo escolhido passa a valer no novo espaço.
func espaco_mudou() -> void:
	if eixo != "" and eixo != eixo_base and not trackball:
		eixo_local = tela.espaco == "local"
		_recomecar_angulo()
	atualizar()


## O giro mede o ângulo do mouse em volta do pivô: ao trocar de eixo ou de pivô, recomeça de zero.
func _recomecar_angulo() -> void:
	_ang_acum = 0.0
	_ang_ultimo = _angulo_tela(tela._mouse)
	mouse0 = tela._mouse


# --- teclado ---------------------------------------------------------------------

func tecla(e: InputEventKey) -> bool:
	var k := e.keycode
	if e.ctrl_pressed:
		return false
	if modo == "deslizar" and k in [KEY_E, KEY_F, KEY_ALT]:
		if k == KEY_E:
			desl_even = not desl_even
		elif k == KEY_F:
			desl_flip = not desl_flip
		else:
			desl_clamp = not desl_clamp
		atualizar()
		return true
	if modo in OPERACOES and k in [KEY_X, KEY_Y, KEY_Z, KEY_G, KEY_R, KEY_S]:
		return true   # essas operações não têm eixo nem trocam de modo no meio
	if modo == "inset" and k == KEY_B:
		if _tem_espelho():
			colar_espelho = not colar_espelho
			atualizar()
		return true
	if modo == "inset" and k == KEY_I:
		individual = not individual
		atualizar()
		return true
	if modo == "chanfro" and k == KEY_C:
		limitar = not limitar
		atualizar()
		return true
	match k:
		KEY_ESCAPE:
			cancelar()
		KEY_T:
			tela._alternar_espaco()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			confirmar()
		KEY_X, KEY_Y, KEY_Z:
			var n: String = CMEixos.da_tecla(k)
			if e.shift_pressed:
				n = "-" + n
			_tecla_eixo(n)
		KEY_G, KEY_R, KEY_S:
			var m: String = {KEY_G: "mover", KEY_R: "girar", KEY_S: "escalar"}[k]
			if m == "girar" and modo == "girar":
				# R R: trackball, o giro livre pela vista (outra vez volta ao giro de um eixo).
				trackball = not trackball
				eixo = ""
				eixo_local = false
				_toques = 0
				_recomecar_angulo()
				atualizar()
			elif m == "mover" and modo == "mover" and not malha.is_empty() and not tela.edicao_malha.extrudando():
				# G G: Edge Slide / Vertex Slide (a seleção desliza pelas arestas vizinhas).
				var mm_g := malha.duplicate(true)
				var normal_g := eixo_n if eixo_base == "n" else Vector3.ZERO
				cancelar(true)
				if not tela.edicao_malha.deslizar():
					iniciar_malha("mover", mm_g, normal_g)
			elif m != modo:
				var lista := ids.duplicate()
				var pp := partes.duplicate(true)
				var mm := malha.duplicate(true)
				var modo_antes := modo
				var normal := eixo_n if eixo_base == "n" and m == "mover" else Vector3.ZERO
				var normal_antes := eixo_n if eixo_base == "n" and modo_antes == "mover" else Vector3.ZERO
				cancelar(true)
				if not mm.is_empty():
					if not iniciar_malha(m, mm, normal):
						iniciar_malha(modo_antes, mm, normal_antes)
				elif not iniciar(m, lista, pp):
					iniciar(modo if modo != m else "mover", lista, pp)
		KEY_BACKSPACE:
			if digitado != "":
				digitado = digitado.substr(0, digitado.length() - 1)
				atualizar()
		KEY_MINUS, KEY_KP_SUBTRACT:
			digitado = digitado.substr(1) if digitado.begins_with("-") else "-" + digitado
			atualizar()
		KEY_PERIOD, KEY_KP_PERIOD, KEY_COMMA:
			if not "." in digitado:
				digitado += "."
				atualizar()
		_:
			var num := -1
			if k >= KEY_0 and k <= KEY_9:
				num = k - KEY_0
			elif k >= KEY_KP_0 and k <= KEY_KP_9:
				num = k - KEY_KP_0
			if num >= 0 and not e.shift_pressed:
				digitado += str(num)
				atualizar()
			elif e.shift_pressed and k in [KEY_1, KEY_2, KEY_3, KEY_TAB]:
				return false   # modos de snap: a tela trata e chama atualizar()
	return true


# --- cálculo -------------------------------------------------------------------

## Roda do mouse no chanfro, no arco e na ponte: mais ou menos segmentos (cortes + 1 na ponte); na ponte, com Ctrl,
## troca a forma da curva.
func roda(dir: int, com_ctrl: bool = false) -> void:
	if not ativo:
		return
	if modo == "ponte" and com_ctrl:
		var formas: Array = CMMalha.PONTE_FORMAS
		var i: int = formas.find(forma_ponte)
		forma_ponte = formas[posmod(i + dir, formas.size())]
		atualizar()
	elif modo in ["chanfro", "arco", "ponte"]:
		segmentos = clampi(segmentos + dir, 1, 32 if modo != "arco" else 64)
		atualizar()


func _valor_digitado():
	if digitado in ["", "-", ".", "-."]:
		return null
	return float(digitado)


func _vetor_eixo() -> Vector3:
	var b := base if eixo_local else Basis.IDENTITY
	match eixo.trim_prefix("-"):
		"x": return b * Vector3.RIGHT
		"y": return b * Vector3.UP
		"z": return b * Vector3.BACK
		"n": return eixo_n
	return Vector3.ZERO


## O movimento `d` preso ao eixo (uma reta) ou ao plano (Shift+eixo), no espaço escolhido.
func _restringir(d: Vector3) -> Vector3:
	if eixo in ["", "n"]:
		return d
	var v := _vetor_eixo()
	return d - v * d.dot(v) if eixo.begins_with("-") else v * d.dot(v)


## Escala: quais componentes (no referencial do espaço escolhido) mudam.
func _mascara() -> Vector3:
	if eixo in ["", "n"]:
		return Vector3.ONE   # "n" é uma reta: quem calcula já anda só por ela
	var v := _vetor_eixo_nome()
	return Vector3.ONE - v if eixo.begins_with("-") else v


## O eixo sem o espaço: X, Y ou Z do referencial (as componentes da escala).
func _vetor_eixo_nome() -> Vector3:
	match eixo.trim_prefix("-"):
		"x": return Vector3.RIGHT
		"y": return Vector3.UP
		"z": return Vector3.BACK
	return Vector3.ZERO


func _ponto_mundo(tela_pos: Vector2):
	var v = tela.vista
	if not malha.is_empty():
		# Sem eixo: o plano da vista; Shift+X: o plano perpendicular a X.
		if eixo in ["x", "y", "z", "n"]:
			return v.na_reta(tela_pos, pivo, _vetor_eixo())
		var rm: Array = v.raio(tela_pos)
		var nm: Vector3 = v.camera.global_basis.z if eixo == "" else _vetor_eixo()
		return Plane(nm, pivo).intersects_ray(rm[0], rm[1])
	if eixo in ["x", "y", "z"]:
		return v.na_reta(tela_pos, pivo, _vetor_eixo())
	var normal := Vector3.UP if eixo == "" else _vetor_eixo()
	var chao := Vector3(pivo.x, caixa0.position.y, pivo.z)
	var r: Array = v.raio(tela_pos)
	return Plane(normal, chao).intersects_ray(r[0], r[1])


## Objetos giram pela base (o que está no chão continua no chão) em volta do Y; fora do Y (e no trackball)
## o pivô é o centro, como no Blender.
func _pivo_do_giro() -> void:
	if not malha.is_empty() or not partes.is_empty() or modo != "girar":
		return
	var c := caixa0.get_center()
	var vertical := not trackball and (eixo == "" or (eixo in ["x", "y", "z"] and absf(_vetor_eixo().dot(Vector3.UP)) > 0.9999))
	pivo = Vector3(c.x, caixa0.position.y, c.z) if vertical else c


func _angulo_tela(m: Vector2) -> float:
	var c: Vector2 = tela.vista.camera.unproject_position(pivo)
	return (m - c).angle()


func atualizar() -> void:
	if not ativo:
		return
	var v = tela.vista
	var cam: Camera3D = v.camera
	var passo: float = tela._passo()
	var usar_snap := passo > 0.0
	var modos: Dictionary = tela.snap_modos if usar_snap else {}
	var m: Vector2 = tela._mouse
	var num = _valor_digitado()
	_snap = {}
	delta = Vector3.ZERO
	graus = 0.0
	escala = Vector3.ONE
	rotacao = Basis.IDENTITY
	_pivo_do_giro()
	match modo:
		"inset":
			var c: Vector2 = cam.unproject_position(pivo)
			if num != null:
				param = maxf(float(num), 0.0)
			else:
				# Como no Blender: aproximar o mouse do centro das faces aumenta a espessura.
				param = maxf(mouse0.distance_to(c) - m.distance_to(c), 0.0) * v._mundo_por_px(pivo)
				if usar_snap and not Input.is_key_pressed(KEY_CTRL):
					param = snappedf(param, maxf(passo * 0.25, 0.01))
		"chanfro":
			var c: Vector2 = cam.unproject_position(pivo)
			if num != null:
				param = maxf(float(num), 0.0)
			else:
				# Como no Blender: afastar o mouse do meio das arestas aumenta a largura.
				param = maxf(m.distance_to(c) - mouse0.distance_to(c), 0.0) * v._mundo_por_px(pivo)
				if usar_snap and not Input.is_key_pressed(KEY_CTRL):
					param = snappedf(param, maxf(passo * 0.25, 0.01))
		"arco":
			var ca: Vector2 = cam.unproject_position(pivo)
			if num != null:
				param = float(num)
			else:
				# Afastar o mouse do meio do caminho estufa o arco para fora; aproximar entorta para dentro.
				param = (m.distance_to(ca) - mouse0.distance_to(ca)) * v._mundo_por_px(pivo)
				if usar_snap and not Input.is_key_pressed(KEY_CTRL):
					param = snappedf(param, maxf(passo * 0.25, 0.01))
		"ponte":
			if num != null:
				param = clampf(float(num), -2.0, 2.0)
			else:
				# Mouse para cima arqueia a ponte para fora (+), para baixo para dentro (-): 150 px = fator 1.
				param = clampf((mouse0.y - m.y) / 150.0, -2.0, 2.0)
				if not Input.is_key_pressed(KEY_CTRL):
					param = snappedf(param, 0.05)
		"deslizar":
			if num != null:
				param = clampf(float(num), -CMDeslizar.T_MAX, CMDeslizar.T_MAX)
			else:
				# O mouse segue a aresta lateral na tela: andar o comprimento dela (em pixels) vale t = 1.
				var a_d: Vector2 = cam.unproject_position(pivo)
				var b_d: Vector2 = cam.unproject_position(pivo + tela.edicao_malha.direcao_deslize(desl_flip))
				var dv := b_d - a_d
				var px := dv.length()
				if px < 1.0:
					dv = Vector2.RIGHT
					px = 1.0
				param = (m - mouse0).dot(dv / px) / clampf(px, 40.0, 4000.0)
				param = snappedf(param, 0.01)
		"mover":
			if num != null:
				var e := _vetor_eixo() if eixo in ["x", "y", "z", "n"] else Vector3.RIGHT
				delta = e * float(num)
			else:
				var p0 = _ponto_mundo(mouse0)
				var p1 = _ponto_mundo(m)
				if p0 is Vector3 and p1 is Vector3:
					delta = _restringir(p1 - p0)
				var achou := false
				if modos.values().has(true):
					var fontes: Array = []
					if not malha.is_empty():
						for id in malha:
							var todos: PackedVector3Array = tela.edicao_malha.pontos_mundo(id)
							for i in malha[id]:
								fontes.append(todos[int(i)] + delta)
					elif partes.is_empty():
						for c: Vector3 in CMSnap.cantos(caixa0):
							fontes.append(c + delta)
						fontes.append(caixa0.get_center() + delta)
					else:
						for id in partes:
							for i in partes[id]:
								fontes.append(CMComandos.canto(caixas0[id], int(i)) + delta)
					var s := CMSnap.casar(cam, fontes, v.alvos_snap(ids), modos, m)
					if not s.is_empty():
						delta += _restringir(s["pos"] - s["fonte"])
						_snap = s
						achou = true
				if not achou and usar_snap:
					if eixo == "n":
						delta = eixo_n * snappedf(delta.dot(eixo_n), passo)
					elif eixo_local and eixo != "" and not base.is_equal_approx(Basis.IDENTITY):
						# No Local a grade corre pelos eixos do bloco: o passo é medido ao longo deles.
						delta = base * _na_grade(base.inverse() * delta, passo)
					else:
						var ref := pivo if not malha.is_empty() else caixa0.position
						delta = _restringir(_na_grade(ref + delta, passo) - ref)
					_snap = {"tipo": "grade"}
				if eixo == "n":
					delta = eixo_n * delta.dot(eixo_n)
		"girar":
			if trackball:
				# Trackball: arrastar o mouse gira em volta do pivô pelos eixos da tela (a vista), em cima da
				# orientação de agora. 0,4° por pixel; o snap arredonda o ângulo.
				var d := m - mouse0
				var eixo_t := cam.global_basis.x * d.y + cam.global_basis.y * d.x
				var ang := d.length() * deg_to_rad(0.4)
				if usar_snap and not Input.is_key_pressed(KEY_CTRL):
					ang = deg_to_rad(snappedf(rad_to_deg(ang), 15.0))
				if eixo_t.length() > 0.0001 and ang > 0.0:
					rotacao = Basis(eixo_t.normalized(), ang)
					giro_eixo = eixo_t.normalized()
					graus = rad_to_deg(ang)
				else:
					rotacao = Basis.IDENTITY
			else:
				var alvo_m := m
				if num == null and modos.values().has(true):
					var s := CMSnap.procurar(cam, m, v.alvos_snap(ids), modos)
					if not s.is_empty():
						alvo_m = cam.unproject_position(s["pos"])
						_snap = s
				var a := _angulo_tela(alvo_m)
				_ang_acum += wrapf(a - _ang_ultimo, -PI, PI)
				_ang_ultimo = a
				# O eixo do giro: o escolhido (X/Y/Z, no espaço do botão) ou, sem eixo, a vertical do mundo para
				# objetos e o eixo da vista para vértices de malha (como no Blender).
				if eixo in ["x", "y", "z"]:
					giro_eixo = _vetor_eixo()
				else:
					giro_eixo = cam.global_basis.z if not malha.is_empty() else Vector3.UP
				var lado := 1.0 if cam.global_basis.z.dot(giro_eixo) > -0.0001 else -1.0
				graus = float(num) if num != null else rad_to_deg(-_ang_acum * lado)
				var so_y: bool = absf(giro_eixo.dot(Vector3.UP)) > 0.9999
				if tem_bloco and num == null and so_y:
					# Com snap: de 90 em 90. Segurando Ctrl: ângulo livre (de 1 em 1°).
					graus = snappedf(graus, 90.0) if usar_snap else snappedf(graus, 1.0)
				elif usar_snap and num == null and _snap.is_empty():
					graus = snappedf(graus, 15.0)
				rotacao = Basis(giro_eixo, deg_to_rad(graus))
				if tem_bloco and usar_snap and so_y and not is_zero_approx(graus):
					# Depois de girar, o canto da caixa volta para a grade.
					var nova := _caixa_transformada()
					delta = Vector3(_sn(nova.position.x, passo) - nova.position.x, 0, _sn(nova.position.z, passo) - nova.position.z)
		"escalar":
			var c: Vector2 = cam.unproject_position(pivo)
			var alvo_m := m
			if num == null and modos.values().has(true):
				var s := CMSnap.procurar(cam, m, v.alvos_snap(ids), modos)
				if not s.is_empty():
					alvo_m = cam.unproject_position(s["pos"])
					_snap = s
			var k := float(num) if num != null else alvo_m.distance_to(c) / maxf(mouse0.distance_to(c), 1.0)
			if num == null and _snap.is_empty() and usar_snap:
				# O tamanho resultante cai num múltiplo da grade.
				var tam0 := caixa0.size
				if eixo_local and eixo != "" and tem_bloco:
					for id in ids:
						if tela.cmd.mapa.tipo_de(id) == "blocos":
							tam0 = CMFormas.dims_locais(tela.cmd.mapa.achar(id))   # o bloco, nos eixos dele
							break
				var dims := tam0 * (_mascara() if eixo != "" else Vector3(1, 0, 1))
				var dim := maxf(dims.x, maxf(dims.y, dims.z))
				if dim > 0.001:
					k = maxf(passo, snappedf(dim * k, passo)) / dim
			if is_zero_approx(k):
				k = 0.001
			var msk := _mascara()
			escala = Vector3(k if msk.x > 0 else 1.0, k if msk.y > 0 else 1.0, k if msk.z > 0 else 1.0)
	if not malha.is_empty():
		if modo in OPERACOES:
			tela.edicao_malha.previa_operacao(param, individual, segmentos)
		else:
			# Snap suave também nos vértices: a prévia desliza até o valor já alinhado.
			v.suavizar_para("malha", xf(), func(x: Transform3D):
				if ativo and not malha.is_empty():
					tela.edicao_malha.previa_malha(x)
					tela._desenhar_edicao())
		tela._desenhar_edicao()
	elif partes.is_empty():
		v.previa_transformar(ids, xf(), xfs_escala())
	else:
		var novas := caixas_previa()
		for id in novas:
			var a: AABB = caixas0[id]
			var nova: AABB = novas[id]
			var esc := Vector3(nova.size.x / maxf(a.size.x, 0.001), nova.size.y / maxf(a.size.y, 0.001), nova.size.z / maxf(a.size.z, 0.001))
			v.previa_transformar([id], Transform3D(Basis.from_scale(esc), nova.position - esc * a.position))
		tela._desenhar_edicao(novas)
	if modo == "escalar" or modo in OPERACOES: tela.sons.elastico(param if modo in OPERACOES else caixa0.size.length() * absf(escala.x + escala.y + escala.z) / 3.0)
	v.marcar_snap(_snap)
	v.mostrar_rotulo(caixa0.get_center() + delta + Vector3(0, caixa0.size.y * 0.5 * escala.y + 0.4, 0), texto())
	tela._atualizar_rodape()


func _na_grade(p: Vector3, passo: float) -> Vector3:
	var pa: float = tela._passo_altura()
	return Vector3(_sn(p.x, passo), _sn(p.y, pa), _sn(p.z, passo))


static func _sn(v: float, p: float) -> float:
	return v if p <= 0.0 else snappedf(v, p)


## Modo edição: como ficam as caixas dos blocos com a transformação atual.
func caixas_previa() -> Dictionary:
	var r := {}
	for id in partes:
		r[id] = CMComandos.caixa_com_partes(caixas0[id], partes[id], xf())
	return r


func xf() -> Transform3D:
	# A escala corre pelos eixos do espaço escolhido: no Local, pelos do bloco.
	var bb := base if eixo_local and eixo != "" else Basis.IDENTITY
	var b := rotacao * (bb * Basis.from_scale(escala) * bb.inverse())
	return Transform3D(b, pivo + delta - b * pivo)


## O S em blocos grava as dimensões no referencial de cada bloco (objeto_transformar); a prévia de cada um faz
## igual, senão um bloco girado aparece cisalhado ou esticado no eixo errado e "pula" ao confirmar.
func xfs_escala() -> Dictionary:
	var r := {}
	if modo != "escalar" or escala.is_equal_approx(Vector3.ONE):
		return r
	var local := eixo_local and eixo != ""
	var t := xf()
	for id in ids:
		if tela.cmd.mapa.tipo_de(id) != "blocos":
			continue
		var o: Dictionary = tela.cmd.mapa.achar(id)
		var fr := Basis(Vector3.UP, CMFormas.giro_no(o))
		var e := escala
		if local:
			fr = Basis(Vector3.UP, deg_to_rad(CMFormas.giro_graus(o)))
		elif not CMFormas.giro_livre(o):
			continue   # alinhado com o mundo: a escala nos eixos do mundo já é o resultado
		elif CMFormas.quadrante_impar(o):
			e = Vector3(escala.z, escala.y, escala.x)
		var bs := fr * Basis.from_scale(e) * fr.inverse()
		var c := CMMapa.aabb_bloco(o).get_center()
		r[id] = Transform3D(bs, t * c - bs * c)
	return r


func _caixa_transformada() -> AABB:
	var t := xf()
	var r := AABB(t * caixa0.position, Vector3.ZERO)
	for c: Vector3 in CMSnap.cantos(caixa0):
		r = r.expand(t * c)
	return r


func texto() -> String:
	var s: String = NOMES.get(modo, "")
	match modo:
		"inset":
			s += "  %s m%s%s" % [CMVista._num(param), "  · individual" if individual else "", "  · colado no espelho" if colar_espelho and _tem_espelho() else ""]
		"chanfro":
			if tela.edicao_malha.tipo_extrusao() == "chanfro_v":
				s = "Chanfro de vértices"
			s += "  %s m  · %d segmento%s%s" % [CMVista._num(param), segmentos, "" if segmentos == 1 else "s", "  · clamp ligado" if limitar else ""]
		"arco":
			s += "  flecha %s m  · %s" % [CMVista._num(param), "segmentos do caminho" if segmentos <= 1 else "%d segmentos" % segmentos]
		"ponte":
			s = "Curvatura %s · %d corte%s · %s" % [CMVista._num(param), segmentos - 1, "" if segmentos == 2 else "s", {"liso": "suave", "esfera": "esfera", "raiz": "raiz", "quadrado": "quadrado inverso", "agudo": "afiado"}.get(forma_ponte, forma_ponte)]
			if tela.edicao_malha.erro_ponte != "":
				s += " · " + tela.edicao_malha.erro_ponte
		"deslizar":
			s += "  %s%s%s%s" % [CMVista._num(param), "  · even" if desl_even else "", "  · invertido" if desl_flip else "", "  · clamp" if desl_clamp else "  · sem clamp"]
		"mover":
			s += "  %s, %s, %s m" % [CMVista._num(delta.x), CMVista._num(delta.y), CMVista._num(delta.z)]
		"girar":
			s += "  %s°" % CMVista._num(graus)
		"escalar":
			s += "  ×%s" % (CMVista._num(escala.x) if escala.x == escala.y and escala.y == escala.z else "%s, %s, %s" % [CMVista._num(escala.x), CMVista._num(escala.y), CMVista._num(escala.z)])
	if trackball and modo == "girar":
		s += "  · trackball (R de novo volta ao eixo)"
	elif eixo != "":
		s += "  · normal" if eixo == "n" else "  · %s %s%s" % ["plano sem" if eixo.begins_with("-") else "eixo", CMEixos.rotulo(eixo), " (local)" if eixo_local else " (global)"]
	if digitado != "":
		s += "  · [%s]" % digitado
	if _snap.get("tipo", "") in ["vertice", "aresta", "face"]:
		s += "  · %s" % {"vertice": "vértice", "aresta": "aresta", "face": "face"}[_snap["tipo"]]
	return s


## Algum dos blocos da operação tem o modificador Espelho.
func _tem_espelho() -> bool:
	return malha.keys().any(func(id): return CMEspelho.tem(tela.cmd.mapa.achar(id)))


func dica() -> String:
	if modo == "ponte":
		return "%s · mouse para cima/baixo curva a ponte · roda muda os cortes · Ctrl+roda muda a forma da curva · digite a curvatura (-2 a 2) · Enter ou clique confirma · Esc cancela" % texto()
	if modo == "arco":
		return "%s · afastar o mouse estufa o arco (aproximar entorta para dentro) · roda muda os segmentos · digite a flecha em metros · Enter confirma · Esc cancela" % texto()
	if modo == "deslizar":
		return "%s · mover o mouse desliza pelas arestas vizinhas · E even (mesma distância) · F inverte o lado · Alt liga/desliga o clamp · digite t (-1 a 1) · Enter confirma · Esc cancela" % texto()
	if modo == "chanfro":
		return "%s · afastar o mouse aumenta (sem teto) · roda muda os segmentos · C liga/desliga o Clamp Overlap · digite a largura em metros · Enter confirma · Esc cancela" % texto()
	if modo == "inset":
		var b := ""
		if _tem_espelho():
			b = " · B %s" % ("solta do espelho" if colar_espelho else "cola no espelho")
		return "%s · mouse para o centro aumenta · I alterna individual%s · digite a espessura em metros · Enter confirma · Esc cancela" % [texto(), b]
	var extra := " · R de novo: trackball · Ctrl: giro livre" if modo == "girar" else ""
	return "%s · X/Y/Z trava o eixo, de novo troca Global/Local (Shift: plano) · digite um valor · Enter confirma · Esc cancela · Ctrl inverte o snap%s" % [texto(), extra]


# --- fim -------------------------------------------------------------------------

func confirmar() -> void:
	if not ativo:
		return
	ativo = false
	if not tela.edicao_malha.extrudando(): tela.sons.tocar("confirmar")
	var v = tela.vista
	v.suavizar_fim("malha")
	v.fim_previa_transformar()
	v.mostrar_rotulo(Vector3.ZERO, "")
	v._rotulo.visible = false
	var nada := delta.is_zero_approx() and is_zero_approx(graus) and escala.is_equal_approx(Vector3.ONE)
	if modo in OPERACOES:
		nada = (absf(param) < 0.0001) if modo == "deslizar" else (param < 0.0001 and modo != "ponte")
	if not malha.is_empty():
		var alvos := malha
		malha = {}
		tela.edicao_malha.fim_previa()
		if tela.edicao_malha.extrudando():
			if nada:
				tela.edicao_malha.descartar_extrusao()
			else:
				tela.edicao_malha.confirmar_extrusao({"pivo": CMMapa.arr(pivo), "delta": CMMapa.arr(delta), "graus": graus,
					"eixo": CMMapa.arr(giro_eixo), "escala": CMMapa.arr(escala), "param": param, "individual": individual, "segmentos": segmentos, "limitar": limitar, "forma": forma_ponte, "colar_espelho": colar_espelho,
					"even": desl_even, "flip": desl_flip, "clamp": desl_clamp})
		elif not nada:
			for id in alvos:
				tela.edicao_malha.materializar(id)   # todas as conversões antes: o movimento dos blocos vira um passo só no desfazer
			var chave_lote := "malha_%d" % Time.get_ticks_usec()
			for id in alvos:
				var pm := {"id": id, "vertices": alvos[id], "pivo": CMMapa.arr(pivo), "delta": CMMapa.arr(delta),
					"graus": graus, "eixo": CMMapa.arr(giro_eixo), "escala": CMMapa.arr(escala),
					"base_y": rad_to_deg(base.get_euler().y) if eixo_local and eixo != "" and modo == "escalar" else 0.0,
					"auto_juntar": bool(tela.edicao_malha.param.get("auto_juntar", false))}
				if alvos.size() > 1:
					pm["juntar"] = chave_lote
					pm["janela_ms"] = 60000
				var rt: Dictionary = tela.executar("malha_transformar", pm)
				if int(rt.get("juntados", 0)) > 0:
					tela.edicao_malha.limpar()   # os índices dos vértices mudaram
	elif not nada and not partes.is_empty():
		tela.executar("bloco_partes", {"partes": partes, "pivo": CMMapa.arr(pivo), "delta": CMMapa.arr(delta),
			"escala": CMMapa.arr(escala)})
	elif not nada:
		var po := {"ids": ids, "pivo": CMMapa.arr(pivo), "delta": CMMapa.arr(delta),
			"graus": graus, "eixo": CMMapa.arr(giro_eixo), "escala": CMMapa.arr(escala)}
		if eixo_local and eixo != "" and modo == "escalar":
			po["escala_local"] = true
			po["base_y"] = rad_to_deg(base.get_euler().y)
		var ro: Dictionary = tela.executar("objeto_transformar", po)
		var ign: Array = ro.get("ignorados", [])
		if not ign.is_empty():
			tela._aviso_curto("Só blocos giram fora do eixo Y: %d objeto%s ficou%s como estava%s" % [ign.size(), "" if ign.size() == 1 else "s", "" if ign.size() == 1 else "ram", "" if ign.size() == 1 else "m"])
	tela._atualizar_rodape()
	tela._desenhar_edicao()


## `manter_extrusao`: ao trocar de G para S etc. no meio de um extrude, o extrude continua.
## Como no Blender, Esc (ou o botão direito) no meio de um E cancela só o movimento: a geometria extrudada
## fica parada no lugar e um Ctrl+Z remove. `descartar_tudo` (troca de ferramenta, sair da edição) desfaz também o extrude.
func cancelar(manter_extrusao: bool = false, descartar_tudo: bool = false) -> void:
	if not ativo:
		return
	ativo = false
	if not manter_extrusao: tela.sons.tocar("cancelar")
	var v = tela.vista
	v.suavizar_fim("malha")
	v.fim_previa_transformar()
	v._rotulo.visible = false
	if not malha.is_empty():
		malha = {}
		tela.edicao_malha.fim_previa()
		if not manter_extrusao:
			if not descartar_tudo and tela.edicao_malha.tipo_extrusao() == "extrudar":
				tela.edicao_malha.confirmar_extrusao({"pivo": CMMapa.arr(pivo), "delta": CMMapa.arr(Vector3.ZERO), "graus": 0.0,
					"eixo": CMMapa.arr(giro_eixo), "escala": CMMapa.arr(Vector3.ONE), "param": 0.0, "individual": false, "segmentos": 1})
			else:
				tela.edicao_malha.descartar_extrusao()
	tela._atualizar_rodape()
	tela._desenhar_edicao()
