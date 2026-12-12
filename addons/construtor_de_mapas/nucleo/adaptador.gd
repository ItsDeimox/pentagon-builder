@tool
class_name CMAdaptador
extends RefCounted
## Ponto de extensão: um kit pode trocar, na exportação da .tscn, ativadores e ouvintes genéricos por
## componentes do próprio jogo. Esta distribuição não traz nenhum adaptador.


static func aplicar(_mapa: CMMapa, _gerado: Node, _kit: CMKit) -> Dictionary:
	return {}


static func pos_processar(_caminho: String, _adaptado: Dictionary) -> Dictionary:
	return {"ok": true}
