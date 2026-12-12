@tool
class_name CMCursorTransf
extends Control
## Indicador da transformação modal (G, R, S, extrude, inset, chanfro, arco): enquanto ela dura, o cursor
## do sistema some e no lugar dele aparece um desenho plano e fino, como no Blender:
##   mover / extrudar -> cruz de 4 setas;
##   girar            -> duas setas curvas voltando, com um tracejado do pivô até o indicador;
##   escalar e afins  -> setas diagonais para fora, com o mesmo tracejado.
## Com eixo travado o desenho ganha a cor do eixo. Só LÊ o estado de tela.transformar a cada quadro
## (nenhum gancho na ferramenta). O cursor volta ao confirmar, ao cancelar, ao sair da vista e
## sempre que a janela perde o foco: nunca fica preso escondido.

const COR := Color("eef2f7")
const COR_BORDA := Color(0.12, 0.13, 0.16, 0.55)
const COR_TRACO := Color(0.93, 0.95, 0.97, 0.7)
const LARGURA := 1.5
const BRACO := 13.0        # px do centro até a ponta de cada seta
const RAIO_GIRO := 12.0

var tela   # CMTela
var _escondido := false
var _modo_antes := Input.MOUSE_MODE_VISIBLE
var _visto := {}           # o que foi desenhado por último (o teste confere)
var exigir_foco := true    # o teste desliga: a janela dele pode não ter o foco do sistema


func _init(p_tela = null) -> void:
	tela = p_tela
	name = "CursorTransformar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 10


func _process(_d: float) -> void:
	var estado := _estado()
	_definir_escondido(not estado.is_empty())
	if estado != _visto:
		_visto = estado
		queue_redraw()


## {modo, cor, pos, pivo} enquanto o indicador vale; {} quando o cursor normal deve aparecer.
func _estado() -> Dictionary:
	if tela == null or not is_instance_valid(tela) or not is_visible_in_tree():
		return {}
	var t = tela.transformar
	if t == null or not t.ativo:
		return {}
	var w := get_window()
	if w == null or (exigir_foco and not w.has_focus()):
		return {}
	var pos: Vector2 = tela._mouse
	if not Rect2(Vector2.ZERO, size).has_point(pos):
		return {}
	var modo := str(t.modo)
	var forma := "mover"
	if modo == "girar":
		forma = "girar"
	elif modo == "escalar" or modo in t.OPERACOES:
		forma = "escalar"
	var pivo := Vector2.INF
	if forma != "mover" and tela.vista and tela.vista.camera and not tela.vista.camera.is_position_behind(t.pivo):
		pivo = tela.vista.camera.unproject_position(t.pivo)
	return {"forma": forma, "cor": _cor_eixo(str(t.eixo)), "pos": pos, "pivo": pivo}


func _cor_eixo(eixo: String) -> Color:
	match eixo.trim_prefix("-"):
		"x", "y", "z": return CMEixos.cor(eixo)
	# Sem eixo: branco no modo objeto, laranja pastel na edição de malha (segue o acento do tema).
	return COR.lerp(CMTema.LARANJA.lerp(Color.WHITE, 0.3), CMTema.fator_edicao)


func _definir_escondido(esc: bool) -> void:
	if esc == _escondido:
		return
	_escondido = esc
	if esc:
		_modo_antes = Input.mouse_mode
		if _modo_antes == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = _modo_antes if _modo_antes != Input.MOUSE_MODE_HIDDEN else Input.MOUSE_MODE_VISIBLE


func escondido() -> bool:
	return _escondido


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, \
		NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_EXIT_TREE, NOTIFICATION_PREDELETE:
			_definir_escondido(false)
			_visto = {}
			if what != NOTIFICATION_PREDELETE and is_inside_tree():
				queue_redraw()


func _draw() -> void:
	if _visto.is_empty():
		return
	var p: Vector2 = _visto["pos"]
	var cor: Color = _visto["cor"]
	var pv: Vector2 = _visto["pivo"]
	var tem_pivo: bool = pv != Vector2.INF and pv.distance_to(p) > CMTema.px(RAIO_GIRO + 8.0)
	var dir: Vector2 = (p - pv).normalized() if tem_pivo else Vector2.RIGHT
	if _visto["forma"] != "mover" and tem_pivo:
		_tracejado(pv, p - dir * CMTema.px(RAIO_GIRO + 5.0))
	match _visto["forma"]:
		"mover":
			for a in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
				_seta(p + a * CMTema.px(3.0), p + a * CMTema.px(BRACO), cor)
		"escalar":
			# Para fora: duas na linha do pivô (como no Blender) e duas na perpendicular.
			var d1 := dir.rotated(PI * 0.25) if not tem_pivo else dir
			for a in [d1, -d1, d1.orthogonal(), -d1.orthogonal()]:
				_seta(p + a * CMTema.px(3.0), p + a * CMTema.px(BRACO), cor)
		"girar":
			var r: float = CMTema.px(RAIO_GIRO)
			var base := dir.angle() + PI * 0.5
			for k in 2:
				var a0 := base + k * PI - 0.95
				var a1 := base + k * PI + 0.95
				_arco(p, r, a0, a1, cor)
				# Ponta no fim do arco, na tangente (as duas voltam no mesmo sentido de giro).
				var fim := p + Vector2.from_angle(a1) * r
				var tang := Vector2.from_angle(a1 + PI * 0.5)
				_ponta(fim, tang, cor)
	draw_circle(p, CMTema.px(1.5) + 1.0, COR_BORDA)
	draw_circle(p, CMTema.px(1.5), cor)


func _largura() -> float:
	return CMTema.px(LARGURA)


## Seta reta de `de` até `ate` com ponta aberta: contorno escuro fino por baixo para ler em fundo claro.
func _seta(de: Vector2, ate: Vector2, cor: Color) -> void:
	var d := (ate - de).normalized()
	draw_line(de, ate, COR_BORDA, _largura() + 2.0, true)
	draw_line(de, ate, cor, _largura(), true)
	_ponta(ate, d, cor)


func _ponta(em: Vector2, d: Vector2, cor: Color) -> void:
	var t: float = CMTema.px(4.0)
	var pts := PackedVector2Array([em - d * t + d.orthogonal() * t * 0.8, em, em - d * t - d.orthogonal() * t * 0.8])
	draw_polyline(pts, COR_BORDA, _largura() + 2.0, true)
	draw_polyline(pts, cor, _largura(), true)


func _arco(c: Vector2, r: float, a0: float, a1: float, cor: Color) -> void:
	draw_arc(c, r, a0, a1, 16, COR_BORDA, _largura() + 2.0, true)
	draw_arc(c, r, a0, a1, 16, cor, _largura(), true)


func _tracejado(de: Vector2, ate: Vector2) -> void:
	draw_dashed_line(de, ate, COR_BORDA, _largura() + 1.0, CMTema.px(5.0), true, true)
	draw_dashed_line(de, ate, COR_TRACO, _largura() * 0.75, CMTema.px(5.0), true, true)
