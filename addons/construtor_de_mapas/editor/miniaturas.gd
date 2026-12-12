@tool
class_name CMMiniaturas
extends Node
## Renderiza miniaturas dos modelos num SubViewport próprio, com cache em disco.

const TAMANHO := 112
const PASTA_CACHE := "user://cm_miniaturas/"

var _vp: SubViewport
var _cam: Camera3D
var _palco: Node3D
var _fila: Array = []
var _ocupado := false
var _cache := {}
var _esperando := {}


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(TAMANHO, TAMANHO)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("b8c0cc")
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vp.add_child(env)
	var luz := DirectionalLight3D.new()
	luz.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-40), 0)
	luz.light_energy = 1.2
	_vp.add_child(luz)
	_cam = Camera3D.new()
	_cam.fov = 35
	_vp.add_child(_cam)
	_palco = Node3D.new()
	_vp.add_child(_palco)
	DirAccess.make_dir_recursive_absolute(PASTA_CACHE)


## Chama `pronto(textura)` quando a miniatura existir.
func pedir(caminho: String, pronto: Callable) -> void:
	if _cache.has(caminho):
		pronto.call(_cache[caminho])
		return
	var arq := _arquivo_cache(caminho)
	if FileAccess.file_exists(arq):
		var img := Image.load_from_file(ProjectSettings.globalize_path(arq))
		if img:
			var tex := ImageTexture.create_from_image(img)
			_cache[caminho] = tex
			pronto.call(tex)
			return
	if not _esperando.has(caminho):
		_esperando[caminho] = []
		_fila.append(caminho)
	_esperando[caminho].append(pronto)
	if not _ocupado:
		_proxima()


func _arquivo_cache(caminho: String) -> String:
	var mod := FileAccess.get_modified_time(caminho.trim_prefix("preset:"))
	return PASTA_CACHE + ("%s_%d" % [caminho, mod]).md5_text() + ".png"


func _proxima() -> void:
	if _fila.is_empty():
		_ocupado = false
		return
	_ocupado = true
	var caminho: String = _fila.pop_front()
	for c in _palco.get_children():
		c.queue_free()
	var inst := CMGerador.instanciar_modelo(caminho)
	var tex: Texture2D = null
	if inst:
		_palco.add_child(inst)
		var a := CMGerador.aabb_de(inst, inst.transform)
		var raio := maxf(a.size.length() * 0.5, 0.1)
		var dir := Vector3(0.75, 0.55, 1.0).normalized()
		var dist := raio / sin(deg_to_rad(_cam.fov) * 0.5) * 1.05
		_cam.look_at_from_position(a.get_center() + dir * dist, a.get_center())
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := _vp.get_texture().get_image()
		if img:
			tex = ImageTexture.create_from_image(img)
			img.save_png(ProjectSettings.globalize_path(_arquivo_cache(caminho)))
	_cache[caminho] = tex
	for cb in _esperando.get(caminho, []):
		if cb.is_valid():
			cb.call(tex)
	_esperando.erase(caminho)
	_proxima()
