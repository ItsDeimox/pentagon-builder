#!/usr/bin/env python3
"""Servidor MCP (stdio) do Construtor de Mapas.

Com o editor da Godot aberto na aba "Mapa", os comandos vão ao vivo pela porta TCP
127.0.0.1:47820 (o mapa aparece mudando na tela). Com o editor fechado, cada comando
roda a Godot em modo headless sobre o arquivo .mapa.json atual.

Variáveis de ambiente (opcionais):
  CM_PROJETO  pasta do projeto Godot (padrão: a pasta acima de mcp/)
  CM_GODOT    executável da Godot
  CM_PORTA    porta da ponte do editor (padrão 47820)
  CM_MAPA     mapa usado quando o editor está fechado
"""
import json
import os
import socket
import subprocess
import sys
import tempfile
import time

AQUI = os.path.dirname(os.path.abspath(__file__))
PROJETO = os.environ.get("CM_PROJETO", os.path.dirname(AQUI))
GODOT = os.environ.get(
    "CM_GODOT",
    "godot",
)
PORTA = int(os.environ.get("CM_PORTA", "47820"))
VERSAO = "0.1.0"
estado = {"mapa": os.environ.get("CM_MAPA", ""), "id": 0}

# --- ferramentas ---------------------------------------------------------------

V3 = {"type": "array", "items": {"type": "number"}, "minItems": 3, "maxItems": 3}
IDS = {"type": "array", "items": {"type": "string"}}


def obj(props, obrig=()):
    return {"type": "object", "properties": props, "required": list(obrig), "additionalProperties": True}


FERRAMENTAS = [
    ("mapa_novo", "Cria um mapa vazio. Com o editor fechado, 'caminho' (res://…/nome.mapa.json) é obrigatório.",
     obj({"caminho": {"type": "string"}, "kit": {"type": "string", "description": "res://…/kit.json"}})),
    ("mapa_abrir", "Abre um .mapa.json.", obj({"caminho": {"type": "string"}}, ["caminho"])),
    ("mapa_salvar", "Salva o mapa e gera a cena .tscn ao lado.", obj({"caminho": {"type": "string"}})),
    ("mapa_resumo", "Texto com tudo que há no mapa: blocos, ativadores, ouvintes, ligações e limites.", obj({})),
    ("kit_listar", "Lista materiais, formas, presets de ativador/ouvinte e modelos disponíveis.", obj({})),
    ("bloco_criar", "Cria um bloco gray box. Use min/max (cantos, metros) ou pos (centro da base) + tamanho. "
     "Formas: caixa, cunha, escada, cilindro, esfera, vao (vão fura paredes e qualquer bloco que cruza). Esfera: segmentos (12), aneis (8), meia (domo); nasce malha editável e suave. suave (true ou {angulo}) cria já com sombreado suave. giro: 0/90/180/270.",
     obj({"forma": {"type": "string"}, "min": V3, "max": V3, "pos": V3, "tamanho": V3,
          "giro": {"type": "integer"}, "material": {"type": "string"}, "etiqueta": {"type": "string"}})),
    ("bloco_editar", "Muda forma, min/max, material, giro ou etiqueta de um bloco. Encaixe automático: recortes escolhe à mão "
     "quem fura esta peça ([{id, modo: silhueta|caixa}], [] volta ao automático); recorta=false tira o furo de um modelo "
     "(porta, janela) sem tirar o modelo. desgaste: true|false (tons gastos nas pedras em volta do furo). alvenaria: contorno | parede | \"\" (pedras em relevo em volta dos furos ou na face inteira, só caixa sem malha).",
     obj({"id": {"type": "string"}, "forma": {"type": "string"}, "min": V3, "max": V3,
          "material": {"type": "string"}, "giro": {"type": "integer"}, "recortes": {"type": "array"}, "recorta": {"type": "boolean"}, "alvenaria": {"type": "string"}, "desgaste": {"type": "boolean"}}, ["id"])),
    ("encaixe_automatico", "Liga/desliga o Encaixe automático do mapa: modelos de porta e janela furam a parede onde estão, pela "
     "silhueta deles (CSG), com moldura; mover o modelo leva o furo. Sem ligado, alterna. Entra no Testar e no Exportar já cortado. Um Ctrl+Z.",
     obj({"ligado": {"type": "boolean"}}, [])),
    ("encaixe_recalcular", "Refaz os furos do Encaixe automático das peças ids (ou de todas), lendo os modelos do disco de novo.",
     obj({"ids": {"type": "array"}, "id": {"type": "string"}}, [])),
    ("substituir_por_modelo", "Troca blocos por um modelo (cena .tscn/.glb). O modelo herda posição, giro e tamanho. "
     "encaixe: esticar | caber | original.",
     obj({"ids": IDS, "id": {"type": "string"}, "cena": {"type": "string"}, "encaixe": {"type": "string"},
          "giro": {"type": "integer"}}, ["cena"])),
    ("substituir_todos_iguais", "Troca o bloco e todos os blocos de mesma forma e tamanho por um modelo.",
     obj({"id": {"type": "string"}, "cena": {"type": "string"}}, ["id", "cena"])),
    ("voltar_para_graybox", "Remove o modelo dos blocos, voltando ao gray box.", obj({"ids": IDS}, ["ids"])),
    ("modelo_colocar", "Coloca um modelo solto no chão (pos = centro da base).",
     obj({"cena": {"type": "string"}, "pos": V3, "giro": {"type": "integer"}}, ["cena", "pos"])),
    ("componente_adicionar", "Põe um componente num objeto. tipo=ativador: gatilhos com interagir (E ou clique no próprio objeto), "
     "encostar e/ou area (perto); o ativador acompanha o objeto. tipo=ouvinte: preset porta_deslizante, mostrar_esconder, "
     "animacao… Ligue com ligar (de pode ser o próprio objeto).",
     obj({"id": {"type": "string"}, "tipo": {"type": "string"}, "gatilhos": {"type": "array", "items": {"type": "string"}},
          "preset": {"type": "string"}, "modo": {"description": "instantaneo | atraso | repeticao | continuo, ou dicionário"}},
         ["id"])),
    ("componentes_de", "Lista os componentes (ativadores e ouvintes) de um objeto.", obj({"id": {"type": "string"}}, ["id"])),
    ("biblioteca_listar", "Tudo que dá para pôr no mapa, por categoria: Primitivos (primitivo:forma), Presets (preset:caminho), "
     "Modelos do kit e Bibliotecas (itens de MeshLibrary, caminho lib.tres::id). Use o caminho em modelo_colocar, "
     "substituir_por_modelo, primitivo_colocar ou fragmento_inserir.", obj({})),
    ("primitivo_colocar", "Coloca uma forma primitiva (caixa, cunha, escada, cilindro, esfera, plano, vao) com tamanho padrão; pos = centro da base.",
     obj({"forma": {"type": "string"}, "pos": V3, "tamanho": V3, "material": {"type": "string"}}, ["forma", "pos"])),
    ("fragmento_inserir", "Põe um preset (pedaço de mapa com blocos, ativadores, ouvintes e ligações) em pos = centro da base. "
     "fragmento = caminho de um .preset.json ou o próprio dicionário.",
     obj({"fragmento": {"description": "caminho ou dicionário"}, "pos": V3}, ["fragmento", "pos"])),
    ("fragmento_de", "Copia objetos como preset (dicionário), com origem no centro da base; não muda o mapa.",
     obj({"ids": IDS, "nome": {"type": "string"}}, ["ids"])),
    ("objeto_transformar", "Move, gira e escala vários objetos juntos em torno de um pivô: "
     "p' = pivo + giro(escala * (p - pivo)) + delta. Sem pivo, usa o centro do grupo. O giro é em Y (padrão) ou em torno de eixo [x,y,z] "
     "no mundo (espaco global) ou nos eixos do primeiro bloco (espaco local), como R X, R Y, R Z no editor. Fora do eixo Y só os blocos giram "
     "(viram malha editável, um passo só no desfazer); traços, pinceladas e esculturas voltam em ignorados. escala_local = true escala "
     "pelos eixos do próprio bloco (S no espaço Local). Trackball: um eixo qualquer e graus.",
     obj({"ids": {"type": "array", "items": {"type": "string"}}, "pivo": {"type": "array", "items": {"type": "number"}},
          "delta": {"type": "array", "items": {"type": "number"}}, "graus": {"type": "number"},
          "eixo": {"type": "array", "items": {"type": "number"}}, "espaco": {"type": "string", "enum": ["global", "local"]},
          "escala_local": {"type": "boolean"},
          "escala": {"description": "número ou [x, y, z]"}}, ["ids"])),
    ("bloco_partes", "Modo edição: move ou escala vértices, arestas ou faces de blocos. partes: {id: [cantos 0..7]} "
     "(bit 0 = x máx, bit 1 = y máx, bit 2 = z máx). p' = pivo + escala * (p - pivo) + delta. "
     "O bloco continua caixa alinhada: cada lado vira a média dos cantos escolhidos daquele lado. Partes não giram.",
     obj({"partes": {"type": "object"}, "pivo": {"type": "array", "items": {"type": "number"}},
          "delta": {"type": "array", "items": {"type": "number"}}, "escala": {"description": "número ou [x, y, z]"}}, ["partes"])),
    ("traco_estilos", "Estilos de traço do kit (muro, cerca, parede…) com as aberturas de cada um.", obj({})),
    ("traco_criar", "Desenha um muro, cerca ou parede que se adapta sozinho: pontos [[x, z], ...] no chão (y = altura da base). "
     "Pilares/postes nos cantos, junções T e X onde encosta em outro traço, módulos esticados até 15%. "
     "fechado: liga o último ponto ao primeiro.",
     obj({"estilo": {"type": "string"}, "pontos": {"type": "array", "items": {"type": "array", "items": {"type": "number"}}},
          "y": {"type": "number"}, "fechado": {"type": "boolean"}, "semente": {"type": "integer"}}, ["pontos"])),
    ("traco_editar", "Muda estilo, pontos, y, fechado ou semente (variação) de um traço.",
     obj({"id": {"type": "string"}, "estilo": {"type": "string"}, "pontos": {"type": "array"}, "y": {"type": "number"},
          "fechado": {"type": "boolean"}, "semente": {"type": "integer"}}, ["id"])),
    ("traco_ponto_mover", "Move um ponto do traço (traços ligados naquele ponto acompanham).",
     obj({"id": {"type": "string"}, "indice": {"type": "integer"}, "pos": {"type": "array"}}, ["id", "indice", "pos"])),
    ("traco_ponto_inserir", "Põe um ponto novo no segmento (padrão: no meio).",
     obj({"id": {"type": "string"}, "segmento": {"type": "integer"}, "pos": {"type": "array"}}, ["id", "segmento"])),
    ("traco_ponto_apagar", "Tira um ponto do traço.", obj({"id": {"type": "string"}, "indice": {"type": "integer"}}, ["id", "indice"])),
    ("abertura_criar", "Abre um portão, passagem, porta ou janela no traço: em 'pos' [x, z] (acha o trecho mais perto) "
     "ou em segmento + t (0..1). Vãos do gray box que cruzam o traço já abrem sozinhos.",
     obj({"traco": {"type": "string"}, "tipo": {"type": "string"}, "pos": {"type": "array"}, "segmento": {"type": "integer"},
          "t": {"type": "number"}, "largura": {"type": "number"}}, ["traco", "tipo"])),
    ("abertura_apagar", "Tira a abertura de índice dado.", obj({"traco": {"type": "string"}, "indice": {"type": "integer"}}, ["traco", "indice"])),
    ("abertura_editar", "Muda uma abertura do traço: move ao longo dele (pos [x, z] ou segmento + t), abre/fecha o portão "
     "(aberto true/false), troca tipo, largura ou altura (m). Recusa se cair em cima de outra abertura.",
     obj({"traco": {"type": "string"}, "indice": {"type": "integer"}, "pos": {"type": "array"}, "segmento": {"type": "integer"},
          "t": {"type": "number"}, "aberto": {"type": "boolean"}, "tipo": {"type": "string"}, "largura": {"type": "number"},
          "altura": {"type": "number"}}, ["traco", "indice"])),
    ("malha_converter", "Vira blocos em malha editável (vértices, arestas, faces) com a forma que já têm. Depois use malha_info, malha_mover, malha_cortar, malha_inset e malha_chanfro.",
     obj({"ids": {"type": "array"}}, ["ids"])),
    ("malha_descartar", "Volta os blocos para a forma de antes (a malha editada se perde).", obj({"ids": {"type": "array"}}, ["ids"])),
    ("malha_info", "Vértices (pontos normalizados -0,5..0,5), faces (com normais) e arestas da malha de um bloco.",
     obj({"id": {"type": "string"}}, ["id"])),
    ("malha_mover", "Move vértices da malha por delta [x,y,z] em metros no mundo. A caixa do bloco acompanha a malha.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "delta": {"type": "array"}}, ["id", "vertices", "delta"])),
    ("malha_transformar", "Gira, escala e move vértices da malha (G, R, S). pivo [x,y,z], delta [x,y,z] em metros no mundo, graus em torno de eixo [x,y,z] (padrão Y), escala [x,y,z].",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "pivo": {"type": "array"}, "delta": {"type": "array"}, "graus": {"type": "number"},
          "eixo": {"type": "array"}, "escala": {"type": "array"}}, ["id", "vertices"])),
    ("malha_extrudar", "Extrude (E): faces [i,...] (região: a borda ganha laterais) ou arestas [[a,b],...]. O que nasce anda por distancia (metros, pela normal média das faces) ou pela transformação de malha_transformar. Devolve novos, faces e arestas.",
     obj({"id": {"type": "string"}, "faces": {"type": "array"}, "arestas": {"type": "array"}, "distancia": {"type": "number"}, "pivo": {"type": "array"},
          "delta": {"type": "array"}, "graus": {"type": "number"}, "eixo": {"type": "array"}, "escala": {"type": "array"}}, ["id"])),
    ("malha_cortar", "Corte em anel (Ctrl+R) a partir da aresta [a, b]: acompanha as faces quadradas e divide em cortes+1 faixas. deslize -1..1 empurra os cortes para um lado (edge slide, 0 = centro). Devolve os vértices novos.",
     obj({"id": {"type": "string"}, "a": {"type": "integer"}, "b": {"type": "integer"}, "cortes": {"type": "integer"}, "deslize": {"type": "number"}}, ["id", "a", "b"])),
    ("malha_juntar_objetos", "Ctrl+J no modo objeto: junta os blocos de ids numa malha só (a do primeiro, que mantém id e grupo), solda os vértices colados (limite em metros, 1 cm por padrão, 0 não solda) e mantém o material de cada face. Negativos ficam de fora.",
     obj({"ids": {"type": "array"}, "limite": {"type": "number"}}, ["ids"])),
    ("malha_conectar_caminho", "J (Connect Vertex Path do Blender): liga os vértices [i, j, k, ...] na ordem dada e corta as faces que cada par seguido divide (os dois têm de estar na mesma face). Pares que já são uma aresta ficam como estão. Devolve as arestas novas.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}}, ["id", "vertices"])),
    ("malha_quad_slice", "Quad Slice (Shift+Q): divide cada face quadrada de faces [i,...] numa grade de colunas x linhas células (2 x 2 por padrão); a direção de eixo menor (X, depois Y, depois Z) leva as colunas. Vértices das bordas são compartilhados e vizinhas não escolhidas ganham os pontos na aresta. Devolve as faces novas e os vértices novos.",
     obj({"id": {"type": "string"}, "faces": {"type": "array"}, "colunas": {"type": "integer"}, "linhas": {"type": "integer"}}, ["id", "faces"])),
    ("malha_inset", "Inset de faces. Com espessura (metros, como no Blender): a região encolhe para dentro; individual=true encolhe cada face sozinha; profundidade empurra pela normal. "
     "Sem espessura: fator 0-1 encolhe cada face para o centro e altura em metros extruda.",
     obj({"id": {"type": "string"}, "faces": {"type": "array"}, "espessura": {"type": "number"}, "individual": {"type": "boolean"}, "profundidade": {"type": "number"},
          "fator": {"type": "number"}, "altura": {"type": "number"}}, ["id", "faces"])),
    ("malha_chanfro", "Chanfro (Ctrl+B) de arestas [[a,b],...] com largura em metros e segmentos (arco). Várias arestas, inclusive no mesmo canto; a malha precisa ser fechada.",
     obj({"id": {"type": "string"}, "arestas": {"type": "array"}, "largura": {"type": "number"}, "segmentos": {"type": "integer"}, "limitar": {"type": "boolean"}}, ["id", "arestas"])),
    ("malha_deslizar", "Edge Slide / Vertex Slide (G G no modo edição): desliza arestas [[a,b],...] (ou faces, pela borda, ou vertices) pelas arestas vizinhas, sem sair da superfície e sem mudar a topologia. t de -1 a 1 (positivo para um lado, negativo para o outro); flip troca os lados; even anda a mesma distância em todos os vértices (t vezes a menor aresta lateral); clamp (padrão true) segura em |t| <= 1, falso passa do vizinho. Sem arestas nem faces, cada vértice anda pela aresta do vizinho escolhido. Um Ctrl+Z.",
     obj({"id": {"type": "string"}, "arestas": {"type": "array"}, "faces": {"type": "array"}, "vertices": {"type": "array"}, "t": {"type": "number"},
          "flip": {"type": "boolean"}, "even": {"type": "boolean"}, "clamp": {"type": "boolean"}}, ["id"])),
    ("malha_chanfro_vertices", "Bevel de vértices (Ctrl+Shift+B): cada vértice de vertices [i,...] vira uma face pequena com os cantos nas arestas que chegam nele, a largura metros do vértice; segmentos > 1 arredonda o contorno. limitar=true liga o Clamp Overlap (largura travada em 45% da menor aresta); desligado a largura não tem teto. A malha precisa ser fechada.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "largura": {"type": "number"}, "segmentos": {"type": "integer"}, "limitar": {"type": "boolean"}}, ["id", "vertices"])),
    ("malha_cortar_plano", "Faca / clipping (K, Shift+X): corta a malha por um plano que passa por ponto [x,y,z] do mundo com normal [x,y,z]. modo: dividir (só corta), positivo ou negativo (joga fora o lado de trás/da frente e tampa o corte).",
     obj({"id": {"type": "string"}, "ponto": {"type": "array"}, "normal": {"type": "array"}, "modo": {"type": "string"}}, ["id", "ponto", "normal"])),
    ("malha_faca", "Faca (K) como a do Blender: segmentos [{a:[x,y,z], b:[x,y,z], camera:[x,y,z]}, ...] em coordenadas do mundo (dois pontos sobre a malha e a posição da câmera); cada segmento corta as faces que cruza na tela, só as viradas para a câmera (atraves=true: todas). O corte vai até a borda da face. Devolve os vértices novos.",
     obj({"id": {"type": "string"}, "segmentos": {"type": "array"}, "atraves": {"type": "boolean"}}, ["id", "segmentos"])),
    ("malha_arco", "Arco de arestas (Edge Arc, Shift+O): entorta um caminho aberto de arestas (arestas, ou caminho = vértices em ordem) num arco de flecha sagita (metros, positiva = para fora das faces) e segmentos (mais que as arestas cria vértices).",
     obj({"id": {"type": "string"}, "arestas": {"type": "array"}, "caminho": {"type": "array"}, "sagita": {"type": "number"}, "segmentos": {"type": "integer"}}, ["id"])),
    ("malha_espelhar", "Espelha (Ctrl+M) vértices pelo plano do eixo x|y|z do mundo, passando por pivo (padrão: centro dos vértices). Faces inteiras entre eles trocam o sentido.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "eixo": {"type": "string"}, "pivo": {"type": "array"}}, ["id", "vertices"])),
    ("material_aplicar", "Aplica material em blocos (ids): material = nome de um material do kit (cor gray box) ou material_res = recurso do projeto (res://….tres/.material com StandardMaterial3D ou ShaderMaterial, ou res://….gdshader). Com faces (um bloco só) só essas faces mudam e o bloco vira malha editável; faces = \"limpar\" tira os materiais por face.",
     obj({"ids": {"type": "array"}, "id": {"type": "string"}, "material": {"type": "string"}, "material_res": {"type": "string"}, "faces": {}})),
    ("bloco_espelho", "Espelho como modificador ao vivo (Mirror do Blender): o bloco guarda a metade editável e a malha é sempre a peça inteira. eixos = \"x\", \"xz\" ou lista (vazia tira); alternar = um eixo para ligar/desligar; ref = pivo (centro do bloco, anda junto) ou mundo (origem); aplicar = o reflexo vira geometria de verdade; remover = tira. Os comandos malha_* num bloco espelhado editam a metade (índices da base).",
     obj({"id": {"type": "string"}, "ids": {"type": "array"}, "eixos": {}, "alternar": {"type": "string"}, "ref": {"type": "string"}, "aplicar": {"type": "boolean"}, "remover": {"type": "boolean"}}, [])),
    ("malha_inverter", "Inverte a normal (sentido) das faces dadas (Shift+N); sem faces, de todas.",
     obj({"id": {"type": "string"}, "faces": {"type": "array"}}, ["id"])),
    ("malha_recalcular_normais", "Recalcula as normais para fora (Ctrl+Shift+N): acerta o sentido de cada pedaço ligado e vira se o volume for negativo.",
     obj({"id": {"type": "string"}}, ["id"])),
    ("malha_apagar", "Apaga (X/Delete) vértices, arestas e/ou faces da malha; vértices e arestas levam as faces que os usam. Deixa buraco (malha aberta).",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "arestas": {"type": "array"}, "faces": {"type": "array"}}, ["id"])),
    ("malha_dissolver", "Dissolve (Ctrl+Delete, X → Dissolver) vértices, arestas e/ou faces sem abrir buraco: as faces em volta viram uma só. Faces: cada grupo de faces vizinhas vira uma; arestas: as duas faces da aresta viram uma (aresta de borda é ignorada); vértices: as faces em volta do vértice viram uma, e um vértice no meio de uma linha só sai do contorno. Devolve faces (as novas), dissolvidos e ignorados.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "arestas": {"type": "array"}, "faces": {"type": "array"}}, ["id"])),
    ("bloco_sombra", "Sombreado suave (Shade Smooth/Flat com Auto Smooth) de um ou mais blocos: modo suave|plano, angulo em graus (30: só suaviza entre faces que formam até esse ângulo, o resto fica duro). Com faces (índices da malha, um bloco só) vale só nelas. Guardado no mapa, exportado e visto no editor; o Cel shading fica liso nas curvas.",
     obj({"ids": {"type": "array"}, "id": {"type": "string"}, "modo": {"type": "string"}, "angulo": {"type": "number"}, "faces": {"type": "array"}}, [])),
    ("malha_preencher", "Preenche (F): cria face com os vértices dados (ou com as pontas das arestas). O contorno de um buraco vira uma face virada para fora; vértices soltos viram um polígono.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "arestas": {"type": "array"}}, ["id"])),
    ("malha_ponte", "Bridge Edge Loops: liga dois laços de borda (tamanhos iguais ou diferentes: onde um lado tem mais vértices viram triângulos). Com faces, apaga essas faces (duas, ou dois grupos) e liga os buracos; com arestas, liga dois laços de borda. torcao gira a ligação. modo: reto (padrão), suave (curva que sai na direção das faces vizinhas; suavidade 0 a 2) ou escada (degraus sem torção do laço de baixo para o de cima: todo piso horizontal e todo espelho vertical; cortes = número de degraus, altura = altura do degrau em metros, 0 = divide por igual; invertido troca o começo). cortes = anéis intermediários; perfil = curvatura (-2 a 2: arqueia o meio para fora (+) ou para dentro (-)) com a forma liso|esfera|raiz|quadrado|agudo; dir = radial (para fora do laço, como o Blender) ou cima (arco de ponte). Faces ou arestas de blocos DIFERENTES: use malha_juntar_objetos antes (a tecla B no editor já junta e faz a ponte num Ctrl+Z só).",
     obj({"id": {"type": "string"}, "faces": {"type": "array"}, "arestas": {"type": "array"}, "torcao": {"type": "integer"}, "modo": {"type": "string"}, "cortes": {"type": "integer"}, "suavidade": {"type": "number"}, "perfil": {"type": "number"}, "dir": {"type": "string"}, "forma": {"type": "string"}, "altura": {"type": "number"}, "invertido": {"type": "boolean"}}, ["id"])),
    ("malha_fundir", "Funde vértices (M): modo centro | primeiro | ultimo | colapsar | distancia (com limite em metros; sem vértices vale para a malha toda). Faces que degeneram somem.",
     obj({"id": {"type": "string"}, "vertices": {"type": "array"}, "modo": {"type": "string"}, "limite": {"type": "number"}}, ["id"])),
    ("malha_combinar", "Combina faces vizinhas numa só (dissolve): informe faces ou arestas (cada aresta junta as duas faces dela). A região não pode ter buraco.",
     obj({"id": {"type": "string"}, "faces": {"type": "array"}, "arestas": {"type": "array"}}, ["id"])),
    ("pincel_pintar", "Pincel de props: espalha instâncias da paleta (lista de {cena, peso, colisao} ou de caminhos) em volta de centro [x,y,z] sobre a superfície dos blocos. raio (m), densidade (por m²), espacamento (m), giro_aleatorio, alinhar_normal (0-1), escala_min, escala_max, modo (uniforme|ruido), ruido_escala, semente. Com pincelada o toque entra numa já existente.",
     obj({"centro": {"type": "array"}, "raio": {"type": "number"}, "densidade": {"type": "number"}, "espacamento": {"type": "number"}, "paleta": {"type": "array"},
          "pincelada": {"type": "string"}, "normal": {"type": "array"}, "giro_aleatorio": {"type": "boolean"}, "alinhar_normal": {"type": "number"},
          "escala_min": {"type": "number"}, "escala_max": {"type": "number"}, "modo": {"type": "string"}, "ruido_escala": {"type": "number"},
          "semente": {"type": "integer"}, "etiqueta": {"type": "string"}}, ["centro"])),
    ("pincel_apagar", "Borracha do pincel: tira as instâncias a até raio de centro. pincelada limita a uma; cena limita a um modelo da paleta.",
     obj({"centro": {"type": "array"}, "raio": {"type": "number"}, "pincelada": {"type": "string"}, "cena": {"type": "string"}}, ["centro"])),
    ("pincelada_listar", "Lista as pinceladas (id, etiqueta, instâncias, paleta, caixa).", obj({}, [])),
    ("pincelada_editar", "Etiqueta de uma pincelada e colisão por item da paleta ({\"0\": true}).",
     obj({"id": {"type": "string"}, "etiqueta": {"type": "string"}, "colisao": {"type": "object"}}, ["id"])),
    ("escultura_criar", "Cria uma malha esculpível: forma (plano, esfera, caixa, disco), pos, tamanho, resolucao (divisões por lado; na esfera, subdivisões 0-5), invertida (face de dentro, para a caverna), camada (id do kit).",
     obj({"forma": {"type": "string"}, "pos": {"type": "array"}, "tamanho": {"type": "array"}, "resolucao": {"type": "integer"}, "invertida": {"type": "boolean"},
          "camada": {"type": "string"}, "etiqueta": {"type": "string"}}, [])),
    ("escultura_converter", "Vira blocos em esculturas (divididos até detalhe metros), ou com cena e pos um modelo solto.",
     obj({"ids": {"type": "array"}, "cena": {"type": "string"}, "pos": {"type": "array"}, "escala": {"type": "number"}, "detalhe": {"type": "number"}}, [])),
    ("escultura_pincel", "Um toque do pincel de escultura. ferramenta: subir, baixar, suavizar, aplainar, ruido, pintar. centro e normal no mundo, raio, forca 0-1, perfil (suave, linear, agudo, solido), direcao (media, vertice, face), invertir, plano {ponto, normal}, ruido_escala, semente, camada (id), detalhe (0 desliga a subdivisão). juntar agrupa os toques num passo só do desfazer.",
     obj({"id": {"type": "string"}, "ferramenta": {"type": "string"}, "centro": {"type": "array"}, "normal": {"type": "array"}, "raio": {"type": "number"},
          "forca": {"type": "number"}, "perfil": {"type": "string"}, "direcao": {"type": "string"}, "invertir": {"type": "boolean"}, "plano": {"type": "object"},
          "ruido_escala": {"type": "number"}, "semente": {"type": "integer"}, "camada": {"type": "string"}, "detalhe": {"type": "number"}, "juntar": {"type": "string"}},
         ["id", "ferramenta", "centro"])),
    ("escultura_simplificar", "Junta arestas curtas onde a superfície é plana. comprimento (m), centro e raio (mundo; sem eles, tudo), planicidade (cosseno).",
     obj({"id": {"type": "string"}, "comprimento": {"type": "number"}, "centro": {"type": "array"}, "raio": {"type": "number"}, "planicidade": {"type": "number"}}, ["id"])),
    ("escultura_virar", "Troca o lado de fora da escultura (a face de dentro de uma esfera vira a caverna).", obj({"ids": {"type": "array"}}, ["ids"])),
    ("escultura_info", "Vértices, triângulos, camadas e caixa de uma escultura.", obj({"id": {"type": "string"}}, ["id"])),
    ("aninhar", "Põe blocos, traços ou grupos dentro de outro (pai = id; '' tira de dentro). Mover, girar ou duplicar o pai leva os filhos.",
     obj({"ids": {"type": "array"}, "pai": {"type": "string"}}, ["ids", "pai"])),
    ("agrupar", "Cria um grupo (pasta do explorador) com os ids dentro. Devolve o id do grupo.",
     obj({"ids": {"type": "array"}, "nome": {"type": "string"}}, ["ids"])),
    ("desagrupar", "Desfaz grupos: os filhos sobem um nível.", obj({"ids": {"type": "array"}}, ["ids"])),
    ("traco_parte_editar", "Muda uma parte do traço: 'p<i>' é o ponto i (pilar, torre), 's<i>' o trecho i (muro entre os pontos i e i+1). "
     "preset (dos presets do estilo; '' volta ao do estilo), altura/largura/espessura como multiplicadores do tamanho do estilo, "
     "sortear true (outra variação), limpar true (volta ao estilo).",
     obj({"traco": {"type": "string"}, "parte": {"type": "string"}, "preset": {"type": "string"}, "altura": {"type": "number"},
          "largura": {"type": "number"}, "espessura": {"type": "number"}, "sortear": {"type": "boolean"}, "limpar": {"type": "boolean"}},
         ["traco", "parte"])),
    ("ativador_criar", "Cria um ativador: botao, alavanca, area, placa (de pressão, no chão), temporizador ou logica (E/OU). "
     "modo: instantaneo | atraso | repeticao | continuo, ou objeto {tipo, atraso, intervalo, vezes}. "
     "normal: direção da parede onde fica (botão e alavanca). temporizador: modo.intervalo e modo.vezes (0 = sem fim), "
     "inicia_ligado. logica: operacao 'e' ou 'ou'; as entradas são ligações de outros ativadores para ela.",
     obj({"preset": {"type": "string"}, "pos": V3, "normal": V3, "tamanho": V3, "modo": {},
          "uma_vez": {"type": "boolean"}, "operacao": {"type": "string"}, "inicia_ligado": {"type": "boolean"}}, ["preset", "pos"])),
    ("ouvinte_criar", "Cria um ouvinte: porta_deslizante, mostrar_esconder, animacao (em um bloco 'alvo'), luz ou flag (em 'pos'; "
     "params.flag é o nome da flag do jogo).",
     obj({"preset": {"type": "string"}, "alvo": {"type": "string"}, "pos": V3, "params": {"type": "object"}}, ["preset"])),
    ("ligar", "Liga um ativador a um ouvinte, a um bloco (cria o ouvinte sozinho) ou a um temporizador/lógica. "
     "evento: ao_ativar | ao_desativar. acao depende do destino (abrir, fechar, alternar, ligar, mostrar, definir…; "
     "na lógica o padrão é 'entrada', que segue o estado de quem liga). Para um portão: para = id do traço e abertura = índice.",
     obj({"de": {"type": "string"}, "para": {"type": "string"}, "abertura": {"type": "integer"}, "evento": {"type": "string"},
          "acao": {"type": "string"}, "atraso": {"type": "number"}, "preset_ouvinte": {"type": "string"}}, ["de", "para"])),
    ("desligar", "Remove uma ligação.", obj({"id": {"type": "string"}}, ["id"])),
    ("objeto_editar", "Muda campos de qualquer objeto (ativador, ouvinte, bloco).",
     obj({"id": {"type": "string"}, "campos": {"type": "object"}}, ["id", "campos"])),
    ("objeto_mover", "Move objetos por um delta ou para uma pos.", obj({"ids": IDS, "delta": V3, "pos": V3}, ["ids"])),
    ("objeto_girar", "Gira objetos em múltiplos de 90 graus.", obj({"ids": IDS, "graus": {"type": "integer"}}, ["ids"])),
    ("objeto_duplicar", "Duplica objetos (e as ligações entre eles).", obj({"ids": IDS, "delta": V3}, ["ids"])),
    ("objeto_apagar", "Apaga objetos (ouvintes e ligações penduradas vão junto).", obj({"ids": IDS}, ["ids"])),
    ("simular", "Simula um ativador e devolve a linha do tempo do que acontece (sem rodar o jogo).",
     obj({"ativador": {"type": "string"}, "evento": {"type": "string"}}, ["ativador"])),
    ("verificar", "Procura problemas: ligações quebradas, ouvintes sem alvo, blocos sobrepostos.", obj({})),
    ("exportar", "Exporta: formato tscn | glb | gltf.", obj({"formato": {"type": "string"}, "caminho": {"type": "string"}})),
    ("desfazer", "Desfaz o último passo (só com o editor aberto).", obj({})),
    ("refazer", "Refaz (só com o editor aberto).", obj({})),
    ("captura", "Salva uma imagem PNG da vista do editor e devolve o caminho (só com o editor aberto).",
     obj({"caminho": {"type": "string"}})),
    ("camera", "Move a câmera do editor: vista (perspectiva|topo|frente|lado), enquadrar, pivo, distancia, guinada, arfagem.",
     obj({"vista": {"type": "string"}, "enquadrar": {"type": "boolean"}, "pivo": V3,
          "distancia": {"type": "number"}, "guinada": {"type": "number"}, "arfagem": {"type": "number"}})),
    ("selecionar", "Seleciona objetos no editor.", obj({"ids": IDS}, ["ids"])),
    ("estado_editor", "Mapa aberto, seleção, câmera e o espaço dos eixos (global|local) do editor.", obj({})),
    ("espaco_transformar", "Lê ou troca o espaço dos eixos de mover, girar e escalar no editor (o botão Global/Local da barra; fica salvo na config). "
     "espaco = global (eixos do mundo) ou local (os do bloco). Sem espaco só devolve o atual.",
     obj({"espaco": {"type": "string", "enum": ["global", "local"]}})),
]
SO_EDITOR = {"desfazer", "refazer", "captura", "camera", "selecionar", "estado_editor", "espaco_transformar"}


# --- ponte com o editor -----------------------------------------------------------

def editor(metodo, params):
    """Manda ao editor aberto. Devolve None se não houver editor."""
    try:
        s = socket.create_connection(("127.0.0.1", PORTA), timeout=1.0)
    except OSError:
        return None
    estado["id"] += 1
    with s:
        s.settimeout(60)
        s.sendall((json.dumps({"id": estado["id"], "metodo": metodo, "params": params}) + "\n").encode("utf-8"))
        buf = b""
        while b"\n" not in buf:
            parte = s.recv(65536)
            if not parte:
                break
            buf += parte
    linha = buf.split(b"\n", 1)[0].decode("utf-8")
    return json.loads(linha).get("resultado") if linha else {"ok": False, "erro": "Editor não respondeu"}


def godots_abertos():
    try:
        saida = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True, timeout=10).stdout
    except Exception:
        return 0
    n = 0
    for linha in saida.splitlines():
        cols = [c.strip('"') for c in linha.split('","')]
        if len(cols) >= 5 and cols[0].lower().startswith("godot"):
            kb = int("".join(ch for ch in cols[4] if ch.isdigit()) or 0)
            if kb > 150_000:
                n += 1
    return n


def cli(metodo, params):
    """Roda o comando na Godot headless sobre o mapa atual."""
    mapa = estado["mapa"]
    if metodo in ("mapa_novo", "mapa_abrir"):
        mapa = params.get("caminho", "")
        if not mapa:
            return {"ok": False, "erro": "Informe 'caminho' (res://…/nome.mapa.json): o editor está fechado."}
        if metodo == "mapa_abrir":
            metodo, params = "mapa_resumo", {}
    if not mapa:
        return {"ok": False, "erro": "Nenhum mapa aberto. Use mapa_novo ou mapa_abrir com 'caminho'."}
    # Nunca mais de 2 Godot pesadas ao mesmo tempo (o PC desliga).
    espera = time.time()
    while godots_abertos() >= 2 and time.time() - espera < 300:
        time.sleep(3)
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as f:
        json.dump(params, f, ensure_ascii=False)
        arq = f.name
    try:
        p = subprocess.run(
            [GODOT, "--headless", "--path", PROJETO, "--script", "res://addons/construtor_de_mapas/nucleo/cli.gd",
             "--", mapa, metodo, "@" + arq],
            capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180)
    finally:
        os.unlink(arq)
    for linha in p.stdout.splitlines():
        if linha.startswith("CMRESULT "):
            r = json.loads(linha[9:])
            if r.get("ok") and metodo in ("mapa_novo", "mapa_resumo"):
                estado["mapa"] = mapa
            return r
    return {"ok": False, "erro": "Godot não respondeu", "saida": (p.stdout + p.stderr)[-2000:]}


def chamar(nome, params):
    r = editor(nome, params)
    if r is not None:
        return r, "editor"
    if nome in SO_EDITOR:
        return {"ok": False, "erro": "'%s' precisa do editor da Godot aberto na aba Mapa." % nome}, "cli"
    return cli(nome, params), "cli"


# --- JSON-RPC -------------------------------------------------------------------

def responder(id_, resultado=None, erro=None):
    msg = {"jsonrpc": "2.0", "id": id_}
    if erro:
        msg["error"] = erro
    else:
        msg["result"] = resultado
    sys.stdout.write(json.dumps(msg, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def tratar(msg):
    metodo = msg.get("method")
    id_ = msg.get("id")
    if metodo == "initialize":
        versao = msg.get("params", {}).get("protocolVersion", "2025-06-18")
        responder(id_, {
            "protocolVersion": versao,
            "capabilities": {"tools": {}},
            "serverInfo": {"name": "construtor-de-mapas", "version": VERSAO},
            "instructions": "Monta mapas gray box na Godot. Unidades em metros, Y para cima. "
                            "Comece com mapa_resumo e kit_listar. Ids: bN blocos, aN ativadores, oN ouvintes, lN ligações.",
        })
    elif metodo == "tools/list":
        responder(id_, {"tools": [{"name": n, "description": d, "inputSchema": s} for n, d, s in FERRAMENTAS]})
    elif metodo == "tools/call":
        p = msg.get("params", {})
        nome = p.get("name", "")
        if nome not in {n for n, _, _ in FERRAMENTAS}:
            responder(id_, erro={"code": -32602, "message": "Ferramenta desconhecida: " + nome})
            return
        try:
            r, via = chamar(nome, p.get("arguments") or {})
        except Exception as e:  # noqa: BLE001
            r, via = {"ok": False, "erro": str(e)}, "?"
        texto = r.get("texto") if isinstance(r, dict) and isinstance(r.get("texto"), str) else None
        conteudo = [{"type": "text", "text": json.dumps(r, ensure_ascii=False, indent=1)}]
        if texto:
            conteudo.insert(0, {"type": "text", "text": texto})
        responder(id_, {"content": conteudo, "isError": not (isinstance(r, dict) and r.get("ok", False)),
                        "_meta": {"via": via}})
    elif metodo == "ping":
        responder(id_, {})
    elif id_ is not None:
        responder(id_, erro={"code": -32601, "message": "Método desconhecido: %s" % metodo})


def main():
    for linha in sys.stdin:
        linha = linha.strip()
        if not linha:
            continue
        try:
            msg = json.loads(linha)
        except json.JSONDecodeError:
            responder(None, erro={"code": -32700, "message": "JSON inválido"})
            continue
        tratar(msg)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stdin.reconfigure(encoding="utf-8")
    main()
