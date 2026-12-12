@tool
class_name CMPresets
extends RefCounted
## Presets de ativadores e ouvintes: eventos, ações e valores padrão.

const ATIVADORES := {
	"botao": {
		"nome": "Botão",
		"eventos": ["ao_ativar"],
		"padrao": {"modo": {"tipo": "instantaneo", "atraso": 1.0, "intervalo": 1.0, "vezes": 3}, "uma_vez": false, "recarga": 0.3},
	},
	"alavanca": {
		"nome": "Alavanca",
		"eventos": ["ao_ativar", "ao_desativar"],
		"padrao": {"modo": {"tipo": "instantaneo", "atraso": 1.0, "intervalo": 1.0, "vezes": 3}, "uma_vez": false, "recarga": 0.3},
	},
	"objeto": {
		"nome": "No objeto",
		"eventos": ["ao_ativar", "ao_desativar"],
		"padrao": {"modo": {"tipo": "instantaneo", "atraso": 1.0, "intervalo": 1.0, "vezes": 3}, "uma_vez": false, "recarga": 0.3,
			"gatilhos": ["interagir"], "filtro": "jogador"},
	},
	"area": {
		"nome": "Área",
		"eventos": ["ao_ativar", "ao_desativar"],
		"padrao": {"modo": {"tipo": "instantaneo", "atraso": 1.0, "intervalo": 1.0, "vezes": 3}, "uma_vez": false, "recarga": 0.0,
			"tamanho": [2, 2, 2], "filtro": "jogador"},
	},
	"placa": {
		"nome": "Placa de pressão",
		"eventos": ["ao_ativar", "ao_desativar"],
		"padrao": {"modo": {"tipo": "continuo", "atraso": 1.0, "intervalo": 1.0, "vezes": 3}, "uma_vez": false, "recarga": 0.0,
			"tamanho": [1.5, 0.12, 1.5], "filtro": "qualquer"},
	},
	"temporizador": {
		"nome": "Temporizador",
		"eventos": ["ao_ativar"],
		"padrao": {"modo": {"tipo": "repeticao", "atraso": 0.0, "intervalo": 2.0, "vezes": 0}, "uma_vez": false, "recarga": 0.0,
			"inicia_ligado": true},
	},
	"logica": {
		"nome": "Lógica E/OU",
		"eventos": ["ao_ativar", "ao_desativar"],
		"padrao": {"modo": {"tipo": "instantaneo", "atraso": 1.0, "intervalo": 1.0, "vezes": 3}, "uma_vez": false, "recarga": 0.0,
			"operacao": "e"},
	},
}

## Ativadores que também recebem ligações (de outros ativadores).
## Lógica: "entrada" segue o estado de quem liga (liga ao ativar, desliga ao desativar).
const RECEPTORES := {
	"temporizador": {"acoes": ["ligar", "desligar", "alternar"], "acao_padrao": "ligar"},
	"logica": {"acoes": ["entrada", "ligar", "desligar", "alternar"], "acao_padrao": "entrada"},
}

const OPERACOES := {"e": "E (todas as entradas)", "ou": "OU (qualquer entrada)"}

## Gatilhos de um ativador que é componente de um objeto (preset "objeto", com "dono").
const GATILHOS := {
	"interagir": "Interagir",
	"encostar": "Encostar",
	"area": "Área em volta",
}

## Combinações oferecidas nos menus "Adicionar ativador".
const COMPONENTES_ATIVADOR := [
	["interagir"], ["encostar"], ["area"], ["interagir", "encostar"],
]


static func nome_gatilhos(g: Array) -> String:
	var nomes: Array = g.map(func(x): return str(GATILHOS.get(x, x)))
	for i in range(1, nomes.size()):
		nomes[i] = nomes[i].to_lower()
	return " ou ".join(nomes)


const MODOS := {
	"instantaneo": "Instantâneo",
	"atraso": "Com atraso",
	"repeticao": "Repetição",
	"continuo": "Contínuo",
}

const EVENTOS := {
	"ao_ativar": "Ao ativar",
	"ao_desativar": "Ao desativar",
}

const OUVINTES := {
	"porta_deslizante": {
		"nome": "Porta deslizante",
		"acoes": ["abrir", "fechar", "alternar"],
		"acao_padrao": "alternar",
		"precisa_alvo": true,
		"padrao": {"deslocamento": [0, 2.5, 0], "duracao": 0.8},
	},
	"mostrar_esconder": {
		"nome": "Mostrar / esconder",
		"acoes": ["mostrar", "esconder", "alternar"],
		"acao_padrao": "alternar",
		"precisa_alvo": true,
		"padrao": {"visivel_inicio": true},
	},
	"animacao": {
		"nome": "Animação",
		"acoes": ["tocar", "parar"],
		"acao_padrao": "tocar",
		"precisa_alvo": true,
		"padrao": {"animacao": ""},
	},
	"luz": {
		"nome": "Luz",
		"acoes": ["ligar", "desligar", "alternar", "piscar"],
		"acao_padrao": "alternar",
		"precisa_alvo": false,
		"padrao": {"cor": "ffd9a0", "energia": 2.0, "raio": 6.0, "ligada_inicio": false},
	},
	# Portão de um traço: o alvo é o traço e params.abertura o índice da abertura.
	# Criado ao ligar algo a um portão; não aparece nos menus de ouvinte.
	"portao": {
		"nome": "Portão",
		"acoes": ["abrir", "fechar", "alternar"],
		"acao_padrao": "alternar",
		"precisa_alvo": true,
		"so_portao": true,
		"padrao": {"abertura": 0},
	},
	"flag": {
		"nome": "Flag do jogo",
		"acoes": ["definir", "limpar", "alternar"],
		"acao_padrao": "definir",
		"precisa_alvo": false,
		"padrao": {"flag": "porta_aberta"},
	},
}

const ACOES := {
	"abrir": "Abrir", "fechar": "Fechar", "alternar": "Alternar",
	"mostrar": "Mostrar", "esconder": "Esconder",
	"tocar": "Tocar", "parar": "Parar",
	"ligar": "Ligar", "desligar": "Desligar", "piscar": "Piscar",
	"definir": "Definir", "limpar": "Limpar", "entrada": "Entrada",
}

## Ação que desfaz outra (usada no modo contínuo quando a condição acaba).
const INVERSA := {
	"abrir": "fechar", "fechar": "abrir",
	"mostrar": "esconder", "esconder": "mostrar",
	"ligar": "desligar", "desligar": "ligar",
	"tocar": "parar", "parar": "tocar",
	"definir": "limpar", "limpar": "definir",
	"entrada": "",
	"alternar": "alternar",
	"piscar": "",
}


static func ativador_padrao(preset: String) -> Dictionary:
	return ATIVADORES.get(preset, ATIVADORES["botao"])["padrao"].duplicate(true)


static func ouvinte_padrao(preset: String) -> Dictionary:
	return OUVINTES.get(preset, OUVINTES["porta_deslizante"])["padrao"].duplicate(true)


static func acoes_de(preset: String) -> Array:
	if RECEPTORES.has(preset):
		return RECEPTORES[preset]["acoes"]
	return OUVINTES.get(preset, {}).get("acoes", [])


static func acao_padrao(preset: String) -> String:
	if RECEPTORES.has(preset):
		return RECEPTORES[preset]["acao_padrao"]
	return str(OUVINTES.get(preset, {}).get("acao_padrao", "alternar"))


static func eventos_de(preset: String) -> Array:
	return ATIVADORES.get(preset, {}).get("eventos", ["ao_ativar"])
