@tool
class_name CMEixos
extends RefCounted
## Camada de eixos ("Z para cima", estilo Blender). Só entrada e rótulos: os dados do mapa e da cena continuam
## com Y para cima e Z para a profundidade, como no Godot. Ligada, a tecla Z pede o eixo vertical (interno "y"), a
## tecla Y a profundidade (interno "z"), os rótulos trocam e a cor segue o rótulo (vertical azul, profundidade verde).
## Eixo "interno" é sempre "x", "y" ou "z" do Godot; o que o usuário vê e digita é o rótulo.

static var z_acima := false


static func definir(ligado: bool) -> void:
	z_acima = ligado


## O eixo interno que uma tecla (X, Y ou Z) pede: "x", "y" ou "z"; "" para outra tecla.
static func da_tecla(k: Key) -> String:
	match k:
		KEY_X:
			return "x"
		KEY_Y:
			return "z" if z_acima else "y"
		KEY_Z:
			return "y" if z_acima else "z"
	return ""


## O rótulo que o usuário vê para um eixo interno (aceita "-x" e a caixa que vier): "X", "Y" ou "Z".
static func rotulo(eixo: String) -> String:
	var e := eixo.trim_prefix("-").to_lower()
	match e:
		"y":
			return "Z" if z_acima else "Y"
		"z":
			return "Y" if z_acima else "Z"
	return e.to_upper()


## A cor do eixo interno: segue o rótulo (X vermelho, Y verde, Z azul), então com Z para cima o vertical é azul.
static func cor(eixo: String) -> Color:
	match rotulo(eixo):
		"X":
			return CMVista.COR_X
		"Y":
			return CMVista.COR_Y
	return CMVista.COR_Z


## Os nomes do eixo interno na ordem do usuário: com Z para cima, [x, z, y] (largura, profundidade, altura).
static func ordem() -> Array:
	return ["x", "z", "y"] if z_acima else ["x", "y", "z"]
