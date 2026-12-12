# Pentagon Builder: guia de uso

## Instalar num projeto

1. Copie `addons/construtor_de_mapas/` para o projeto (funciona em projetos C# também).
2. Copie um kit, por exemplo `kits/generico/`, ou crie o seu (veja "Kits").
3. Ative o plugin em Projeto > Configurações > Plugins.
4. Abra a aba **Mapa**, no topo do editor, ao lado de 2D, 3D e Script.

## Câmera

| Ação | Comando |
|---|---|
| Orbitar | botão do meio, ou Alt + esquerdo |
| Arrastar a vista | Shift + botão do meio |
| Zoom (na direção do mouse) | roda |
| Voar | segure o direito + WASD, Q/E desce/sobe, Shift corre; a **roda** (com o direito segurado) acelera ou desacelera o voo (multiplica por 1,25 a cada passo, de 0,05× a 40×; um aviso de 1 s mostra a velocidade e ela fica lembrada) |
| Enquadrar seleção (ou o mapa) | F, ou duplo clique |
| Perspectiva, topo, frente, lado | Num 5, Num 7, Num 1, Num 3 (ou F5 a F8) |
| Buscar um comando pelo nome | F1 ou F3 |
| Tela cheia (só no programa; fica lembrada) | F11 ou Alt+Enter, ou Visualização > Tela cheia |

## Barra do topo (como no Blender)

Fica no topo, à esquerda, ao lado do menu. Da esquerda para a direita:

| Parte | Tecla | Faz |
|---|---|---|
| Objeto / Edição | Tab | entra e sai do modo edição dos blocos selecionados |
| Vértice, Aresta, Face | 1, 2, 3 (no modo edição) | o que o clique escolhe no modo edição |
| Selecionar | W | clique seleciona pela malha visível (Shift soma, Ctrl alterna; clicar de novo no mesmo ponto passa ao objeto de trás); arrastar um objeto move (**Shift+arrastar** solta uma cópia no destino e o original fica); arrastar no vazio desenha a caixa de seleção; as bolinhas coloridas mudam o tamanho (Shift apertado antes de clicar extruda um bloco novo; Shift apertado no meio do arraste mexe os dois lados, simétrico; Alt redimensiona proporcional pelo centro). Só existe o modo *tweak*: apertar a tecla da ferramenta de novo não muda nada |
| Mover | Shift+Espaço, G | gizmo com setas: arraste uma seta para mover só naquele eixo, o centro para mover livre |
| Girar | Shift+Espaço, R | gizmo com um anel por eixo (X vermelho, Y verde, Z azul) e um anel lilás de fora, de frente para a tela: arraste um anel para girar naquele eixo; o anel de fora ou o centro giram livre (trackball, relativo à vista e à orientação de agora) |
| Global / Local | botão na barra (ao lado do ímã) | espaço dos eixos de mover, girar e escalar: os do mundo ou os do bloco; vale para o gizmo, as teclas e o arrasto direto (no Local a grade anda pelos eixos do bloco); o gizmo acompanha; as alças de um bloco girado em ângulo livre ficam sempre nos eixos dele; a escolha fica salva. Em G, R ou S, apertar X/Y/Z de novo troca (R Z Z = eixo Z local, de novo = sem eixo) |
| Escalar | Shift+Espaço, S | gizmo com cubos: arraste um cubo para escalar só naquele eixo, o centro para escalar tudo |
| Transformar | Shift+Espaço | setas, cubos e anel no mesmo gizmo |
| Ímã | Shift+Tab | liga e desliga o snap |
| ▾ ao lado do ímã | Ctrl+Shift+Tab | alvo do snap: grade, vértice, aresta, face |

**Botão direito = Esc.** Um clique (sem arrastar) faz um passo da mesma cascata do Esc: cancela o gesto em andamento (arraste, desenho, G/R/S, corte), sai do teste, limpa as partes escolhidas, sai do modo edição, limpa a seleção e volta à ferramenta Selecionar. Quando não sobra nada para o Esc fazer, o mesmo clique abre o **menu da vista** (no objeto apontado, se houver). **Shift + botão direito** abre o menu direto, mantendo a seleção (é assim que se chega a Agrupar, Salvar como preset e às operações de malha; o botão direito no explorador também abre). Arrastar com o botão direito continua olhando a câmera. Desenhando um traço (muro, cerca), o botão direito continua **terminando** o traço. No **corte em anel** (Ctrl+R), como no Blender, o botão direito **aplica** o corte no meio; quem cancela é o Esc.

G, R e S fazem a transformação na hora, em qualquer ferramenta (veja abaixo). As ferramentas da barra são o jeito pelo mouse: arrastar o gizmo e soltar confirma, clique direito cancela. Ao arrastar o gizmo, X/Y/Z, os números e o Ctrl também valem.

Seleção: A seleciona tudo, Alt+A limpa. Na caixa de seleção, Shift soma e Ctrl tira. A caixa começa ao arrastar de qualquer lugar, inclusive de cima de uma face, aresta ou vértice (o clique sem arrastar escolhe o elemento).

Na edição de malha, **sem Raio-X só se escolhe o que se vê**: clicar ou arrastar a caixa não pega vértices, arestas nem faces do outro lado do modelo (as faces da frente tapam). **Com o Raio-X** (Z → Raio-X) tudo vale, também o que está atrás: no clique vence a bolinha ou aresta mais perto do cursor, e a caixa pega todos os vértices dentro dela.

### Modo edição: vértice, aresta e face

Selecione um ou mais blocos e aperte Tab. As arestas dos blocos aparecem e o que estiver escolhido fica laranja.

- 1 vértice, 2 aresta, 3 face (ou os botões da barra). Ao trocar de modo, fica escolhido o que estava inteiro no modo novo.
- Clique escolhe; Shift soma ou tira; Ctrl tira. Arrastar no vazio desenha a caixa. A escolhe tudo, Alt+A limpa.
- Clicar e arrastar uma parte já escolhida move a parte (tweak).
- G move e S escala as partes, com X/Y/Z, Shift+X/Y/Z, números, Enter, Esc e snap, como em objetos. As ferramentas Mover, Escalar e Transformar mostram o gizmo no centro das partes.
- Cada G ou S é um passo só no desfazer.

**Limites, porque o bloco é uma caixa alinhada à grade (como no Hammer):**

- Uma caixa só tem 6 números: o mínimo e o máximo de cada eixo. Mexer numa parte muda esses lados, e a caixa continua caixa.
- **Face:** move só aquele lado. Mover a face de cima em Y muda a altura. Mover a face de cima em X arrasta o bloco inteiro naquele eixo, porque a face não pode sair do bloco.
- **Aresta:** move os 2 lados que a aresta toca.
- **Vértice:** move os 3 lados que o vértice toca.
- **Não dá para entortar:** inclinar uma face ou afinar um lado. Escalar uma face aumenta a caixa em vez de fazer uma pirâmide. Para rampas, use a Cunha ou a Escada.
- **Partes não giram:** R no modo edição avisa e não faz nada. Gire o bloco inteiro no modo objeto.
- Partes não se apagam: X e Del avisam. Apague o bloco no modo objeto.

## Ferramentas de construção (barra de baixo)

Apertar a tecla de novo troca a opção, por exemplo 1 → Caixa, Cunha, Escada, Cilindro ou Vão. **Q** abre a lista delas no cursor (como os favoritos rápidos do Blender). No modo edição, 1, 2 e 3 escolhem vértice, aresta e face: saia com Tab para construir.

| Tecla | Ferramenta | Como usar |
|---|---|---|
| 1 ou B | Bloco | arraste a base, solte, suba o mouse (ou use a roda) e clique; R gira |
| 2 | Muro, cerca, parede | clique ponto a ponto (veja "Muros que se adaptam") |
| 3 | Biblioteca | primitivos, presets, modelos do kit e bibliotecas (MeshLibrary); veja abaixo |
| 4 | Ativador | botão ou alavanca: clique na parede; área: arraste no chão |
| 5 | Ouvinte | clique num bloco para ele reagir; a luz vai no ponto clicado |
| 9 | Borracha | clique apaga |
| L | Lógica | mostra todas as ligações |
| P | Simular | clique nos ativadores para ver tudo funcionando sem dar play |

### Escultura de malha (terreno, caverna, malhas soltas)

Uma **escultura** é uma malha de triângulos que se deforma com pincéis (lista `esculturas`, id `e1`…). Serve para terreno, para a caverna dentro de uma esfera e para qualquer malha solta; o núcleo (`CMEscultura`) não sabe nada do jogo.

- **Criar** (`escultura_criar`): plano, esfera, caixa ou disco, com resolução; `invertida` põe a face de dentro para fora (a caverna: esfera invertida e pincel baixar na parede).
- **Malhas soltas** (`escultura_converter`): bloco (qualquer forma ou malha editável) ou modelo (`cena` + `pos`) vira escultura, dividido até `detalhe` metros.
- **Pincéis** (`escultura_pincel`): subir, baixar (ou Ctrl/invertir), suavizar, aplainar (plano travado no 1º toque), ruído (semente) e pintar camada. Perfil de queda suave, linear, agudo ou sólido; direção média (padrão), por vértice ou pela face. Com `juntar` os toques de um arrasto são um passo só no Ctrl+Z.
- **A malha se divide sozinha** onde o pincel puxa (arestas maiores que raio × detalhe, com orçamento por toque e limite de 60 mil vértices) e **se simplifica** onde volta a ficar plana (`escultura_simplificar`: junta arestas curtas de superfície plana, nunca a borda, nunca vira o triângulo).
- **Camadas com nome:** a escultura guarda só o índice por vértice e a lista de ids (`camadas`). O kit define as camadas e as cores (`"camadas"` no kit.json).
- A superfície entra no pincel de props: capim e pedras nascem sobre o relevo.
- **Desenho:** uma `MeshInstance3D` com a cor da camada em cada vértice e um corpo estático com colisão exata. O grupo `Esculturas` também sai no mapa gerado para o jogo. A escultura só é refeita quando ela muda, e o clique na vista acerta o relevo (não a caixa). Um toque numa malha de 14,6 mil vértices, com o desenho refeito, leva cerca de 150 ms.
- **Cor chapada:** com `"camadas_chapadas": true` no kit, cada triângulo leva a cor inteira da camada que domina nele, sem degradê entre as cores da paleta. Sem a chave, as cores se misturam nas bordas.
- **Ferramenta no editor (tecla 7):** painel à direita com `Novo` (Plano, Disco, Caixa, Esfera, Caverna: esfera por dentro) e `Esculpir o bloco selecionado` (selecione o bloco, aperte 7 e clique), os 6 pincéis, tamanho, força, detalhe da malha, perfil, direção, manchas do ruído e as camadas do kit (com Pintar). O círculo segue a superfície; arraste para esculpir, **Ctrl** inverte subir/baixar, **Shift+roda** muda o tamanho, `[` e `]` mudam a força. Um arrasto inteiro (inclusive a subdivisão e a simplificação ao soltar) é um único Ctrl+Z. A força do painel vale por arrasto, não por toque.
- **Sem travar:** o arrasto roda fora do mapa (`CMGolpeEscultura`). Os toques entram numa fila; uma tarefa em segundo plano aplica o pincel, refaz o desenho e o BVH de raio, e a thread principal só troca a malha pronta (cerca de 0,1 ms). Numa malha de 14,6 mil vértices o arrasto custa menos de 1 ms por quadro na thread principal (p95; pior quadro 12 ms, o primeiro uso do círculo). O mapa só é tocado ao soltar, com `escultura_definir` (um passo no Ctrl+Z). A colisão exata e o BVH de clique de uma escultura nova saem em segundo plano no editor; no jogo a colisão sai na hora. Soltar o mouse, que fecha a malha e regrava o mapa, leva cerca de 190 ms numa malha de 14,6 mil vértices.
- **Realce de seleção:** o terreno acende como os outros objetos (shader `CMMateriais.terreno()`, com a cor do vértice). Também corrigi o realce que ficava aceso depois de desmarcar: o estado aceso agora fica no próprio nó.
- **Soltar sem travar:** ao soltar, o resto da fila, a simplificação, os dados finais, o desenho, o BVH e a colisão saem em segundo plano; o mapa recebe o resultado uns quadros depois e reaproveita o desenho pronto (`CMGerador.registrar_escultura_pronta`). A chamada de soltar leva cerca de 1 ms e o pior quadro ao gravar caiu de ~190 ms para ~50 ms.
- Selecionar o terreno mostra o painel (nome, triângulos, camadas, Esculpir, Virar o lado de fora) e o explorador lista o terreno.

### Pincel de props (núcleo)

Espalha props (capim, pedras, flores) sobre a superfície dos blocos. Cada arrasto vira uma **pincelada**, um objeto do mapa (lista `pinceladas`, id `p1`…) com a paleta e as instâncias guardadas por inteiro: `[x, y, z, giro°, escala, nx, ny, nz, item da paleta]`. O mapa abre igual em qualquer máquina, sem depender do sorteio.

- `pincel_pintar`: centro, raio, densidade (por m²), espaçamento mínimo (vale também contra as pinceladas antigas), giro aleatório, alinhar à normal (0 a 1), faixa de escala, modo `uniforme` ou `ruido` (manchas), semente. Com `pincelada` o toque entra numa já existente.
- A paleta é uma lista de `{cena, peso, colisao}`; o peso decide a chance de cada modelo. Props de enfeite vêm **sem colisão**; `pincelada_editar` liga por item.
- **Na vista:** clicar num prop seleciona a pincelada inteira (o clique vale a caixa de cada instância, não a caixa de tudo, então o chão em volta continua clicável). Ela mostra uma caixa em volta e o painel (nome, modelos). Pinceladas e terrenos entram em grupos (arrastar no explorador ou Ctrl+G) e vão junto ao mover, girar, escalar e duplicar o grupo: as instâncias mudam de lugar, giram e escalam; no terreno o giro e a escala vão para os vértices.
- `pincel_apagar` (borracha): tira o que está no raio, de todas as pinceladas, de uma só ou de um modelo só. Pincelada que fica vazia sai do mapa.
- Sorteio determinístico (mesma semente e mesmo lugar, mesmas instâncias). Nasce só onde há bloco sólido; vãos e blocos escondidos não valem.
- Tudo é um passo no Ctrl+Z.
- **Desenho:** cada modelo da paleta vira um `MultiMeshInstance3D` por mesh do modelo e por célula de 16 m (o culling do Godot esconde as células longe). 7 mil instâncias custam menos de 100 chamadas de desenho a mais. Item **com colisão** vira instâncias da própria cena (com o corpo que ela tiver). O mesmo grupo `Pinceladas` sai no mapa gerado para o jogo. A pincelada só é refeita quando ela muda.
- A pincelada aparece no Explorador ("Props · N props") e dá para selecionar e apagar por lá.
- **Ferramenta (tecla 6, ícone de folha na barra de baixo):** abre a biblioteca e o painel do pincel. Clique num modelo da biblioteca para pôr na **paleta** (de novo tira); cada item tem peso (a chance de sair) e colisão. O painel tem tamanho, densidade, espaçamento, escala mínima e máxima, alinhar à face, giro aleatório, distribuição (uniforme ou ruído, com o tamanho das manchas) e borracha.
- **Pintar:** um círculo acompanha a superfície sob o mouse. Arraste para espalhar (uma pincelada por arrasto, um Ctrl+Z desfaz o arrasto todo). **Ctrl** apaga (ou ligue "Borracha"). **Shift+roda** muda o tamanho; **[** e **]** mudam a densidade (aqui eles não mudam a grade). Paleta vazia não pinta e avisa.

### Malha editável: vértices, corte em anel, inset e chanfro

Num bloco, o botão **Editar vértices…** (seção Malha do painel) transforma a forma dele numa malha: vértices, arestas e faces de verdade, em vez dos 8 cantos da caixa. Daí em diante o bloco entra em Tab com a malha à vista (arestas, uma cruz por vértice; vale ver através dele).

- **Escolher:** 1 vértice, 2 aresta, 3 face. Clique escolhe, Shift soma ou tira, arrastar no vazio escolhe em caixa, A escolhe tudo.
- **G** move o que está escolhido (X, Y ou Z trava o eixo; clique ou Enter confirma; Esc cancela; Ctrl sem snap). A caixa do bloco cresce e encolhe com a malha, então alças, giro, escala e colisão continuam valendo. A colisão é exata (a própria malha).
- **Ctrl+R, corte em anel:** aponte uma face (o anel segue a aresta dela mais perto do cursor, sem precisar encostar) ou escolha uma aresta antes. O corte acompanha as faces quadradas em volta e divide em "Cortes" + 1 faixas. Os vértices novos ficam escolhidos, prontos para G.
- **I, inset:** escolha faces (modo 3). Cada face encolhe "Inset" % para o centro, ligada à borda por faixas; "Extrusão" empurra a face de dentro pela normal (para fora, ou para dentro se negativa). Os vértices de dentro ficam escolhidos.
- **Ctrl+B, chanfro:** escolha arestas (modo 2). A largura é "Chanfro" em metros. As pontas da aresta precisam ter 3 faces (caixa, cunha, cilindro) e arestas escolhidas não podem dividir um canto.
- **Descartar malha** volta à forma de antes. Tudo isso é um passo no Ctrl+Z.
- Pelo MCP: `malha_converter`, `malha_info`, `malha_mover`, `malha_cortar`, `malha_inset`, `malha_chanfro` e `malha_descartar`.
- Os vértices são guardados normalizados (-0,5 a 0,5 no tamanho do bloco), por isso o mapa antigo, o redimensionar e o girar continuam funcionando. Por ora o gray box de malha não funde com muros nem é recortado por vãos.

### Escada, rampa, negativo e giro livre

- **De A para B:** com Cunha ou Escada, o arrasto da base decide para onde ela sobe: a rampa e a escada sobem de A (onde você clicou) para B (onde soltou), pelo eixo em que o arrasto foi maior. **R** ainda soma 90° por cima.
- **Degraus:** no painel da escada, "Degraus" escolhe a quantidade (1 a 64); 0 deixa um degrau a cada 25 cm de altura.
- **Contorno do furo (Encaixe automático):** ao escolher a janela (ou outro modelo que fura), o editor mostra o contorno tracejado dela nas duas faces da parede; ao escolher a parede, o de todos os furos. Some com o Encaixe automático desligado.
- **Deslizar (G G, Edge Slide / Vertex Slide):** no modo edição, com vértices, arestas ou faces escolhidos, o segundo G troca o mover pelo deslizar: a seleção anda pelas arestas vizinhas sem sair da superfície. O mouse dá o fator (-1 a 1), **E** liga o even (todos andam a mesma distância), **F** inverte o lado, **Alt** liga/desliga o clamp (padrão ligado; sem ele passa do vizinho), dá para digitar o valor, Enter confirma num Ctrl+Z só e o painel "Edge/Vertex Slide" refaz com outros valores. MCP: `malha_deslizar`.
- **Espelho (modificador, como o Mirror do Blender):** **Ctrl+M** e depois **X**, **Y** ou **Z** (ou os chips na faixa **Espelho**, no alto da vista e no painel da peça) liga o espelho do bloco naquele eixo. Ele fica ligado: você edita uma metade e a outra acompanha na hora; os vértices da emenda são soldados e não atravessam o plano. O plano passa pelo **Pivô** (o centro do objeto, e anda junto com ele) ou pela origem do **Mundo** (fica parado e o reflexo se afasta). **Aplicar** transforma o reflexo em geometria de verdade; **Remover** (ou desligar o último eixo) tira o espelho e deixa a metade editada, ou a peça de antes se nada foi editado. Fica salvo no mapa. O plano gira junto no giro em pé; tombar a peça (girar em X ou Z) aplica o espelho antes. **Ctrl+M, Shift+eixo** continua virando só o que está escolhido, uma vez. MCP: `bloco_espelho`.
- **Z para cima (estilo Blender):** no menu Exibir, "Z para cima" troca o que as teclas e os rótulos chamam de Y e Z: o vertical passa a ser Z (azul) e Y a profundidade (verde) em G/R/S, na trava de eixo do desenho de blocos, no Shift+eixo e no espelhar. Os dados do mapa não mudam. Fica salvo na config.
- **Orientação da construção (N, ou segure C):** C abre a roda própria (Chão, Normal da superfície, Grade; solte apontando a fatia) e N troca em ordem; o botão da barra e o menu Exibir também. O anel do cursor acompanha: deitado no Chão e na Grade, e de frente para a normal da face (parede ou face inclinada) em Normal. Com a ferramenta Bloco, N alterna **Chão** (como sempre), **Normal da superfície** (o plano de construção é a face apontada: desenhar sobre uma parede, mesmo girada, cria o bloco rente a ela, com o giro dela) e **Grade** (a altura vai para a grade global). Durante o desenho, **X / Y / Z** travam o movimento naquele eixo (de novo solta) e **Shift+X / Y / Z** ignoram só aquele eixo e movem nos outros. A escolha fica na config e no menu Exibir.
- **Esticar vários objetos:** a alça da caixa do grupo estica todos juntos e a prévia mostra exatamente o resultado (inclusive blocos girados). Com **Espaço** segurado, só o espaçamento entre eles muda, sem esticar nenhum. **Shift** antes de arrastar copia o grupo esticado na caixa nova. Cada gesto é um Ctrl+Z só.
- **Encaixe automático:** um modelo de porta ou janela fura a parede onde está, pela silhueta dele (a ponta da ogiva, não uma caixa), e ganha uma moldura nas duas faces. Mover o modelo leva o furo junto; apagar o modelo fecha o furo. O recorte (deste e do Vão) aparece **ao vivo** enquanto se move, gira, estica, copia, desenha ou arrasta a peça da Biblioteca; Esc devolve a parede. Liga e desliga em Menu da vista > Encaixe automático (um Ctrl+Z); `modelo.recorta: false` tira só o furo de um modelo. A peça cortada já sai furada no Testar e no Exportar. MCP: `encaixe_automatico`, `encaixe_recalcular`, `bloco_editar` com `recortes` e `recorta`.
- **Prévia ao mover:** durante o arrasto o recorte é refeito só em volta de cada vão (fica fluido também com Ctrl, no passo fino) e, na parede de alvenaria, as pedras voltam quando o gesto para um instante.
- **Profundidade do furo:** o furo da porta ou janela vai, por padrão, só até as costas da peça (num bloco grosso não vira túnel); parede de até 1 m continua vazada. No painel da peça (**Profundidade**) ou no menu dela (Shift + botão direito > **Profundidade do furo**): **Peça**, **Atravessar** ou um **valor** em metros. Peça empurrada para dentro da parede abre só a frente até ela. MCP: `bloco_editar` com `furo` (`"peca"`, `"atravessar"` ou metros).
- **Sombreado suave:** o painel do bloco tem **Sombreado** (Plano ou Suave) e o ângulo do Auto Smooth (30° por padrão: só suaviza entre faces que formam até esse ângulo, as quinas mais agudas ficam duras). Na edição de malha, o menu de clique direito tem **Sombreado suave** e **Sombreado plano**, que valem para as faces escolhidas (ou o bloco todo, sem faces escolhidas). Fica salvo no .mapa.json, vale no jogo e na exportação, e o Cel shading fica liso nas curvas. MCP: `bloco_sombra`.
- **Plano:** uma face só, deitada (chão) ou em pé (parede fina: fino em X ou Z, ou desenhado sobre uma parede), visível dos dois lados. Arraste e solte para criar (não tem passo de altura); estica pelas alças, recebe material e colisão, o Vão abre buraco nele e no Tab ele é uma malha de uma face (extrude, corta). MCP: `bloco_criar` com `forma: plano`.
- **Esfera:** a forma primitiva Esfera (12 segmentos × 8 anéis, poucos polígonos) nasce suave, como malha editável (dá para furar com Vão, fazer ponte, etc.). MCP: `bloco_criar` com `forma: esfera`, `segmentos`, `aneis` e `meia` (domo).
- **Modo Subtrair** (botão ao lado do ímã, ou no menu da vista; desligado por padrão): o bloco que você criar, colocar, duplicar, mover, girar ou esticar e que **entrar** em outro bloco vira um recorte dele, venha antes ou depois na lista (encostar não conta). Um Ctrl+Z desfaz o gesto e o recorte juntos. Num bloco só, o menu (Shift + botão direito) tem **Usar como subtração** / **Voltar a ser sólido**. MCP: `modo_subtrair`; `bloco_editar` com `negativo` e `corta_tudo`.
- **Negativo (recorta):** o interruptor "Negativo" em qualquer forma faz dela um vazio: não aparece no jogo, só recorta os blocos e muros que ela atravessa (a escada recorta degrau por degrau). **O Vão fura qualquer bloco que cruza**: cunha, escada, cilindro, malha editada e bloco girado ficam com a malha e a colisão do que sobra (subtração de verdade, `CMCsg`, com os materiais por face); o negativo comum só corta o que vem antes dele na lista do Explorador (um bloco depois dele recoloca a matéria), mas **o Vão (forma "vao") fura qualquer bloco que cruza, venha antes ou depois na lista**; só os blocos filhos do Vão (dentro dele) recolocam a matéria. É o que o Vão fazia, agora com cunha, escada e cilindro (o cilindro e a cunha recortam a caixa que os envolve). O Vão continua existindo.
- **Giro livre:** ao girar (R) com Ctrl apertado, o ângulo é livre, de 1 em 1°. Blocos girados em ângulos que não são múltiplos de 90° guardam o tamanho de antes do giro; um muro ou vão não recorta uma caixa girada assim.

## Explorador

O painel da esquerda lista os objetos do mapa (blocos, traços, ativadores soltos) e, recuados embaixo de cada um, os componentes dele (ativadores e ouvintes).

| Ação | Faz |
|---|---|
| Clique numa linha | seleciona (Ctrl ou Shift soma) |
| Duplo clique | renomeia (a etiqueta do objeto) |
| Olho | esconde ou mostra |
| Botão direito | o menu da vista, já com o que está escolhido |
| O, ou o botão ao lado do menu | abre e fecha o explorador |

A seleção anda nos dois sentidos: o que se seleciona na vista fica marcado na lista. O painel da direita edita o que estiver selecionado, seja objeto ou componente.

### Árvore, grupos e tamanho

- Grupos, blocos e traços podem ficar uns dentro dos outros. Mover, girar, duplicar ou esconder o pai leva os filhos.
- Arraste uma linha para cima de outra para pôr dentro; para o vazio da lista, para tirar.
- Ctrl+G agrupa a seleção num grupo novo; Ctrl+Alt+G desfaz o grupo. Também no Shift + clique direito ("Agrupar", "Desagrupar", "Tirar do grupo").
- Apagar um pai deixa os filhos soltos, no lugar dele.
- A seta de uma linha recolhe os filhos; a seta do título recolhe o painel todo.
- Arraste a borda direita para mudar a largura. Largura e recolhido ficam guardados em `user://construtor_de_mapas.cfg`.

## Biblioteca

A ferramenta 3 abre a biblioteca à esquerda, com busca e quatro categorias:

| Categoria | O que é | Ao arrastar |
|---|---|---|
| Primitivos | caixa, cunha, escada, cilindro e vão do gray box | cria o bloco no chão ou em cima de outro bloco, com tamanho padrão |
| Presets | pedaços de mapa prontos: porta com botão, plataforma com alavanca, armadilha, escada com patamar, sala 8×8 | põe tudo de uma vez, já com os ativadores, ouvintes e ligações; um Ctrl+Z tira o preset inteiro |
| Modelos | `.tscn`, `.glb` e `.gltf` das pastas do kit | em cima de um bloco, troca o bloco pelo modelo; no chão, coloca o modelo solto |
| Bibliotecas | itens de MeshLibrary (`.tres` ou `.res`) | como os modelos |

- **Seus presets:** selecione as peças, dê Shift + clique com o botão direito e use "Salvar como preset…". O arquivo vai para `presets/` ao lado do `kit.json` e aparece na categoria Presets.
- **MeshLibrary:** a biblioteca acha sozinha os `.tres` e `.res` de MeshLibrary dentro das pastas de modelos do kit. Para usar uma de outra pasta, liste o arquivo em `"bibliotecas"` no `kit.json`. O kit genérico traz `bibliotecas/pecas.tres` de exemplo.
- No mapa, o item de MeshLibrary é guardado como `caminho.tres::id`.

### Shift+A: adicionar no cursor

Como no Blender, **Shift+A** com o mouse sobre a vista abre o menu "Adicionar" ali mesmo. Ele tem os submenus Primitivo, Preset, Ativador e Modelo, mais atalhos para o traço e para a biblioteca. Escolher uma forma ou um ativador entra no modo de colocar dele, igual a escolher na barra de baixo, e você clica ou arrasta na vista. Preset e modelo entram no ponto para onde o mouse apontava.

## Mover, girar e escalar (como no Blender)

Com algo selecionado, uma peça ou várias, com o mouse sobre a vista:

| Tecla | Faz |
|---|---|
| G | mover |
| R | girar em volta de Y |
| S | escalar |
| X, Y, Z | trava no eixo (aperte de novo para soltar) |
| Shift+X, Shift+Y, Shift+Z | trava no plano sem aquele eixo |
| números, `-` e `.` | valor exato (metros, graus ou fator) |
| Enter ou clique | confirma |
| Esc ou clique direito | cancela |
| Ctrl segurado | inverte o snap |

- **Várias peças** se transformam juntas em torno do centro do grupo. Girar e escalar usam a base do grupo, para nada afundar no chão.
- Com várias peças, as **alças** aparecem na caixa do grupo e mudam o tamanho de tudo junto.
- Blocos são caixas alinhadas à grade, como no Hammer, e por isso giram de 90 em 90°.
- Traços, ativadores e ouvintes giram livre, com snap de 15°.
- Todo G, R ou S vira um passo só no desfazer.
- **Mudanças de atalho:** Q agora abre a lista das ferramentas de construção, e Selecionar foi para o W e para a barra do topo, como no Blender. Shift+1/2/3 deixaram de ligar o snap por vértice/aresta/face: o alvo do snap fica no ▾ ao lado do ímã (ou Ctrl+Shift+Tab), e 1/2/3 no modo edição escolhem vértice, aresta e face. Fora do modo edição, 1 a 5, 9 e B continuam sendo as ferramentas de construção.
- **Mudança da etapa 1:** R com algo selecionado agora abre o girar. Digitar 90 e Enter dá o antigo "girar 90°". Na ferramenta Bloco, R continua girando o bloco que vai ser criado.

### Snap

- **Ímã** (Shift+Tab ou o botão na barra do topo) liga e desliga o snap. Ao mover, o canto da seleção cai na grade. Ao escalar, o tamanho vira múltiplo da grade.
- **Alvo** (▾ ao lado do ímã, ou Ctrl+Shift+Tab no cursor): **vértice**, **aresta** e **face**, cada um liga e desliga sozinho, como o menu Snap To do Blender.
  - Valem ao mover, girar, escalar e arrastar alças, inclusive com várias peças.
  - O alvo aparece destacado em amarelo antes de soltar: bolinha no vértice, aresta contornada, face contornada.
  - Ao mover, o canto da seleção que pede o menor ajuste encosta no alvo.
  - Sem alvo por perto, vale a grade.
- O rodapé mostra o que está ligado, por exemplo "Snap grade + vértice".

Outros atalhos:

- Edição: Ctrl+Z desfaz, Ctrl+Y refaz, Ctrl+D duplica, X ou Del apaga, Shift+A adiciona, Shift+G repete o último comando.
- Mover: as setas movem pela grade, PageUp/PageDown movem na vertical.
- Grade: `[` e `]` mudam o tamanho; Ctrl segurado tira o snap; Shift+Tab (ou Shift+W) liga e desliga o snap.
- Seleção: A tudo, Alt+A nada, arrastar no vazio desenha a caixa.
- Ferramentas: Q construção no cursor, Shift+Espaço transformação no cursor, **T** troca os eixos entre Global e Local (vale no gizmo, no mover/girar/escalar e no meio de um G/R/S com eixo escolhido; o botão da barra acompanha), Alt+T mostra e esconde a barra do topo.
- Esconder: H esconde a seleção (mantém a seleção e entra no Ctrl+Z), Ctrl+H esconde o resto, U mostra tudo. O que está escondido fica salvo no mapa, mas a cena exportada mostra tudo.
- Painéis: O abre e fecha o explorador; 3 abre a biblioteca.
- Arquivo: Ctrl+S salva, Ctrl+Shift+S salva como.

Clique direito (sem nada escolhido) ou Shift + clique direito abre o menu do objeto. Num bloco, ele oferece:

- Substituir por modelo… (o seletor tem as mesmas categorias da biblioteca: Primitivos, Presets, Modelos e Bibliotecas)
- Voltar para gray box
- Substituir os N iguais…
- Adicionar ativador ▸ e Adicionar ouvinte ▸ (componentes do objeto)
- Duplicar, Girar, Salvar como preset…, Esconder, Enquadrar, Apagar

### Contorno pontilhado

Ao mover (arrastar, G ou o gizmo), uma caixa pontilhada clara mostra onde o objeto vai ficar e uma fraca mostra de onde ele saiu.
Ela aparece por cima de tudo, então dá para ver o destino mesmo atrás de uma parede ou de outro bloco.

## Muros que se adaptam

Tecla **2**, e de novo para trocar o estilo (os estilos vêm do kit).

- **Desenhar**: clique ponto a ponto. O muro aparece de verdade enquanto o mouse anda.
  - Clicar no primeiro ponto fecha o contorno.
  - Enter, clique direito ou duplo clique termina.
  - Backspace tira o último ponto; Esc cancela.
- **Ímã**: perto de um ponto de outro muro, gruda nele. Encostar no meio de um muro faz uma junção em T. Dois muros que se cruzam viram uma junção em X.
- **O que ele faz sozinho**:
  - Pilar ou poste nas pontas, cantos, Ts e Xs.
  - Módulos de tamanho fixo esticados até 15%. Se não fechar, entra uma peça de ajuste.
  - Enfeites (lanternas) com variação estável. O campo **Variação** do painel troca o sorteio.
- **Editar** (com o muro selecionado):
  - As bolinhas brancas são os pontos: arraste para mover. Muros ligados naquele ponto vão junto.
  - Os losangos azuis no meio dos trechos criam um ponto novo.
  - Duplo clique no muro selecionado cria um ponto ali mesmo (com snap ao longo do trecho) e já começa a arrastar. Shift + clique direito → "Inserir ponto aqui" faz o mesmo sem arrastar. Portões do trecho partido ficam no lugar.
  - Shift + clique direito oferece "Abrir aqui: Portão / Passagem / Porta / Janela", "Apagar este ponto" e "Fechar/Abrir o contorno".
- **Vão do gray box** (tecla 1, opção Vão) cruzando um muro abre a passagem sozinho, com pilares dos lados.
- **Junção.** Começar a desenhar na ponta solta de outro traço continua o estilo e a altura dele (encostar no meio de um trecho faz uma junção em T com o estilo escolhido).
  Num nó onde se encontram estilos diferentes fica um pilar só, o do estilo que veio primeiro.
- **Fusão.** Um modelo que atravessa o muro (passa das duas faces) abre espaço nele: o muro para e continua do outro lado.
  - Só encostar numa face não corta.
  - Gray box só funde com "Fundir com muros" ligado no painel; num modelo, desligar faz o muro passar inteiro.
  - No kit, `fusao_lados` põe uma peça (um pilar) nas bordas do corte.
- Portas e portões são passáveis: as folhas não colidem.
- **Portão como objeto.** Clique numa peça do portão: seleciona só ele (o painel mostra tipo, aberto e largura).
  - Arraste para mover ao longo do muro, com snap da grade. Não passa por cima de outra abertura.
  - Clique de novo no portão selecionado: abre e fecha (com Ctrl+Z).
  - X tira só o portão; o muro fecha no lugar.
  - Arraste a tomada de um botão ou alavanca até o portão para ligar (cria o ouvinte "portao").
  - Na simulação e no jogo, clicar ou apertar E no portão abre e fecha. As folhas giram na dobradiça.
  - Alças: as vermelhas dos lados mudam a largura (o outro lado fica parado), a verde de cima muda a altura.
- **Partes do muro.** Com o muro selecionado, clique de novo num pilar ou num trecho: seleciona só aquela parte.
  - Ponto (`p0`, `p1`…): pilar ou torre. Alça verde para a altura, vermelha para a largura.
  - Trecho (`s0`, `s1`…): o muro entre dois pontos. Alça verde para a altura, azul para a espessura.
  - Shift + clique direito: "Trocar preset" (pilar, sem peça; trecho cheio, baixo, vazio), "Sortear" e "Voltar ao estilo".
  - X volta a parte ao estilo. Tudo entra no Ctrl+Z.
  - Inserir ou apagar pontos leva as partes junto.
- Cada peça entra com uma animação em cascata e um som subindo de tom.

No kit, a seção `"tracos"` define cada estilo. Veja `kits/generico/kit.json`:

- `modulo` (cena e comprimento) ou nenhuma cena, para uma parede gray box.
- `nos`: peça por tipo de nó (ponta, reto, canto, t, x).
- `enfeites_nos`.
- `entre_modulos` (postes de cerca).
- `aberturas`: largura, altura, peitoril, `lados`, `pecas` com pos/giro, `passavel`.
  - Peça com `"folha": true` gira na própria origem (a dobradiça). `"abre"` dá o ângulo (padrão 95°).
  - Uma abertura com folhas vira um nó `CMPortao` no jogo (abrir, fechar, alternar, interagir).
- `presets_no` e `presets_trecho` (opcionais): presets das partes, `{nome, peca?, escala?, altura?, vazio?}`.
  Sem eles, os pontos usam as peças dos nós e os trechos usam cheio, baixo e vazio.
- `abertura_vao`.

## Gatilhos sem programar

1. Coloque um **ativador**: botão, alavanca, área, placa de pressão, temporizador ou lógica E/OU.
2. Selecione-o e arraste a **bolinha azul** até a porta (ou qualquer bloco). O bloco ganha um ouvinte sozinho. Se o modelo tiver AnimationPlayer, o ouvinte usa a animação.
3. No painel da direita escolha o **modo**:
   - **Instantâneo**: dispara na hora.
   - **Com atraso**: espera X segundos.
   - **Repetição**: dispara a cada X segundos, N vezes (0 = enquanto estiver ativo).
   - **Contínuo**: faz a ação enquanto estiver ativo e desfaz ao soltar. Na área, é enquanto alguém está dentro; no botão, ele alterna.
4. Em cada ligação escolha o evento (ao ativar ou ao desativar), a ação (abrir, fechar, alternar…) e um atraso extra.
5. Aperte **P** e clique no ativador para testar.

### Ativadores e ouvintes no próprio objeto

Um objeto pode disparar coisas sozinho, sem botão separado:

1. Clique com o botão direito no objeto e use **Adicionar ativador** com um destes gatilhos:
   - **Interagir:** o jogador aperta E olhando para o objeto, ou clica nele na simulação.
   - **Encostar:** o jogador encosta no objeto.
   - **Área em volta:** o jogador chega a 1,5 m do objeto.
   - **Interagir ou encostar:** qualquer um dos dois.
2. **Adicionar ouvinte**, no mesmo menu, faz o objeto reagir: porta deslizante, mostrar/esconder, animação ou luz.
3. Um objeto pode ter vários componentes. Eles aparecem em **Componentes**, no painel do objeto, onde dá para selecionar, tirar ou adicionar outros. Com o ativador selecionado, os gatilhos ligam e desligam um por um.
4. Para ligar, arraste a bolinha azul do componente até a porta, como num botão comum. A bolinha fica numa haste em cima do objeto. Pelo MCP, `ligar` também aceita o próprio objeto como `de`: usa o ativador dele ou cria um "interagir".
5. O componente acompanha o objeto ao mover, girar, escalar ou redimensionar. Duplicar, apagar e salvar como preset levam os componentes junto.

### Placa de pressão, temporizador e lógica E/OU

- **Placa de pressão:** vai no chão. Dispara quando uma caixa ou o jogador pisa nela e desativa quando sai. O chão e as paredes não contam. Já vem no modo Contínuo: a porta fica aberta enquanto tem algo em cima.
- **Temporizador:** dispara a cada intervalo. Em Vezes, 0 significa sem fim. Pode **começar ligado** ou esperar outro ativador. Para isso, arraste a bolinha de uma alavanca até o temporizador e use as ações Ligar, Desligar ou Alternar.
- **Lógica E/OU:** as entradas são ligações de outros ativadores até ela. A ação padrão é **Entrada**: segue o estado de quem liga, ligando ao ativar e desligando ao desativar. No modo **E**, a lógica dispara quando todas as entradas estão ligadas; no **OU**, basta uma. Quando a condição deixa de valer, a lógica desativa. As entradas aparecem no painel dela.
- **Ouvinte flag:** define, limpa ou alterna uma flag do jogo. No runtime genérico, o jogo lê com `CMOuvinte.flags.has("nome")`.

No jogo, o temporizador e a lógica não aparecem: o cubo e o relógio só existem no editor.

Presets novos ficam em `nucleo/presets.gd` (dados) e `runtime/ouvinte.gd` (o que a ação faz).

## Arquivos

- `nome.mapa.json`: o mapa em si. É texto, dá para fazer diff, e é o que o MCP edita.
- `nome.tscn`: gerado ao salvar. Pode ser instanciado no jogo.
  - `Gerado/` é refeito a cada salvamento.
  - `Manual/` é seu e nunca é apagado: ponha ali o que fizer à mão no editor 3D.
- Arquivo > Exportar glTF… gera um `.glb`; ativadores e ouvintes viram marcadores vazios.

## Cantos arredondados dos menus

Os menus são janelas próprias. Para os cantos arredondados não ficarem pretos, o projeto precisa permitir transparência por pixel: Projeto > Configurações > Display > Window > Per Pixel Transparency > Allowed. O projeto do construtor já vem com isso ligado. Sem essa opção, os menus ficam de canto reto.

Os itens dos menus têm os mesmos ícones de traço fino das barras. Isso vale para o Arquivo, o alvo do snap, o Q, o Shift+Espaço, o Shift+A, o botão direito e os submenus de ativador e ouvinte. Cada ícone é desenhado em SVG e rasterizado já na escala da interface. Assim, ele fica nítido a 100% e a 150%. No código, o ícone vem de `CMIcone.textura(nome)`.

Todos os menus flutuantes (contexto, Shift+A e submenus, ☰, listas de opções) têm um fundo de destaque que desliza de um item para outro, como nas barras; ele segue o item em foco, então vale para mouse e teclado. A borda dos menus é uma cor sólida (não branco translúcido, que vira um aro claro sobre janelas sem transparência de verdade). Fechar um menu fecha os submenus abertos. Os diálogos de arquivo e de "Salvar como preset" usam o mesmo fundo escuro dos painéis.

## Kits

`kit.json` define a grade, os materiais (cores do gray box), as pastas de modelos (`.tscn`, `.glb`, `.gltf` e MeshLibrary) e, se quiser, `"bibliotecas"` com MeshLibrary de outras pastas. Os presets do usuário ficam em `presets/` ao lado do `kit.json`. O kit genérico está em `kits/generico/`. Para usar os modelos de um jogo, aponte `pastas_modelos` para as pastas dele.

## MCP (para a IA montar mapas)

Configure o cliente MCP com o conteúdo de `mcp/exemplo.mcp.json`. Precisa só de Python 3, sem pacotes.

- **Editor aberto na aba Mapa**: os comandos vão ao vivo pela porta 47820 e o mapa muda na tela. Também funcionam `captura`, `camera`, `selecionar`, `desfazer` e `refazer`.
- **Editor fechado**: cada comando roda a Godot headless sobre o `.mapa.json`. Use `mapa_novo` ou `mapa_abrir` com `caminho` primeiro.

Provas:


`CM_PORTA` muda a porta da ponte, no servidor e na tela.

Linha de comando direta:

```
godot --headless --path . --script res://addons/construtor_de_mapas/nucleo/cli.gd -- res://demo/sala.mapa.json bloco_criar '{"forma":"caixa","min":[0,0,0],"max":[2,3,0.5]}'
```

## Barras

- **Ferramentas:** um clique numa ferramenta da barra de baixo, ou o número dela, marca a ferramenta. Um segundo clique desmarca e volta para Selecionar.
- **Fundo de seleção:** a ferramenta marcada tem um fundo azulado sem borda, que desliza até a nova ao trocar. É assim na barra de baixo, nas formas, em Vértice/Aresta/Face e nas ferramentas do topo (`CMBarraDeslizante`).
- **Ativador e ouvinte:** saíram da barra. Estão no Shift+A, no botão direito e nos componentes do objeto; as teclas 4 e 5 continuam valendo.
- **Formas do bloco:** aparecem como ícones, e o nome fica na dica.
