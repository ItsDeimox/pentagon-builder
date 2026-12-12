@tool
class_name CMAmostrasMaterial
extends Node
## Esferas de amostra dos materiais do projeto: cada material é desenhado numa esfera iluminada num
## SubViewport próprio, uma por quadro, e a imagem fica em cache (chave: caminho + data do arquivo).

## O dobro do tamanho em que aparece (68 px no seletor), com mipmaps: reduzida, a borda da esfera fica lisa.
const TAM := 136

static var _cache := {}   # chave → ImageTexture

var _vp: SubViewport
var _esfera: MeshInstance3D
var _fila: Array = []     # [{spec, kit, ao_pronto}]
var _ocupado := false


func _init() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(TAM, TAM)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	# A mesma cena de prévia da Godot (câmera de 20° a 3 m, duas luzes, céu procedural), para a amostra ser igual à do inspetor.
	CMPrevisaoMaterial.montar_cena(_vp)
	_esfera = _vp.get_node("Pivo/Esfera") as MeshInstance3D
	(_vp.get_node("Pivo/Cubo") as MeshInstance3D).visible = false


## Versão por spec, além da data do arquivo: editar um .tres várias vezes no mesmo segundo (a cor da
## cópia do mapa) muda a versão e a amostra é refeita.
static var _versao := {}


static func chave(spec: String) -> String:
	return "v3|%s|%d|%d" % [spec, FileAccess.get_modified_time(spec), int(_versao.get(spec, 0))]


## O material `spec` mudou: a próxima amostra é refeita.
static func esquecer(spec: String) -> void:
	_versao[spec] = int(_versao.get(spec, 0)) + 1


## A amostra já pronta (ou null).
static func pronta(spec: String) -> Texture2D:
	return _cache.get(chave(spec))


## Pede a amostra de `spec`; `ao_pronto(textura)` é chamado quando ficar pronta (na hora, se já estiver).
func pedir(spec: String, kit: CMKit, ao_pronto: Callable) -> void:
	var t := pronta(spec)
	if t != null:
		ao_pronto.call(t)
		return
	_fila.append({"spec": spec, "kit": kit, "ao_pronto": ao_pronto})
	if not _ocupado:
		_processar()


func _processar() -> void:
	_ocupado = true
	while not _fila.is_empty():
		var it: Dictionary = _fila.pop_front()
		var spec: String = it["spec"]
		var ao_pronto: Callable = it["ao_pronto"]
		var t := pronta(spec)
		if t == null:
			if not is_inside_tree():
				break
			_esfera.material_override = CMMateriais.resolver(spec, it["kit"])
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			if not is_instance_valid(_vp):
				return
			var img := _vp.get_texture().get_image()
			if img == null or img.is_empty():
				continue
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
			_cache[chave(spec)] = t
		if ao_pronto.is_valid():
			ao_pronto.call(t)
	_ocupado = false
