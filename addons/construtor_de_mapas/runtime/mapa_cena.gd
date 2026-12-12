@tool
class_name CMMapaCena
extends Node3D
## Raiz de uma cena gerada pelo Construtor de Mapas.
## "Gerado" é refeito a cada salvamento; "Manual" é seu e nunca é apagado.

## O .mapa.json de onde esta cena saiu.
@export_file("*.json") var fonte: String = ""
