# Pentagon Builder

**Editor de mapas**

Monte em gray box, solte portas e janelas
que furam as paredes sozinhas, pinte com materiais de cor chapada e ligue botões a portas sem escrever código.
Roda **dentro do editor da Godot**, como plugin, e também como **programa para Windows**.

[English](README.md)

<img src="marca/logo_512.png" width="160" alt="Pentagon Builder">

![Editor](docs/img/01-editor.png)

## O que tem

- **Edição como no Blender:** `G` move, `R` gira, `S` escala, trava de eixo, valor digitado, gizmos e snap.
- **Edição de malha:** vértice, aresta e face, extrusão, inset, chanfro, corte em anel, faca e espelho ao vivo.
- **Paredes que se adaptam:** muros por traço com pilares e portões; portas e janelas furam a parede; alvenaria
  opcional em volta dos vãos.
- **Gatilhos sem programar:** botão, alavanca, placa de pressão, temporizador, porta deslizante, luz.
- **Visual:** materiais prontos de cor chapada, as suas texturas, clima de dia, entardecer e noite.
- **Saída:** cena `.tscn` para a Godot e `.glb` para o resto.
- **IA:** um servidor MCP local deixa um assistente montar mapas no editor aberto.

| | |
|---|---|
| ![Portas e janelas](docs/img/02-portas-e-janelas.png) | ![Materiais](docs/img/03-materiais.png) |

## Como pegar

### Programa (Windows)

Baixe o `pentagon-builder-…-windows.zip` em [Releases](../../releases), descompacte e abra o
`PentagonBuilder.exe`. Não precisa de Godot. O programa não é assinado, então o SmartScreen do Windows pode
pedir confirmação ("Mais informações" → "Executar assim mesmo").

Os seus arquivos ficam em `Documentos/Pentagon Builder/`: mapas, modelos importados (`.glb`), materiais e
músicas. Arraste um `.glb` ou uma imagem para a janela para importar.

### Plugin da Godot (4.7 ou mais nova)

Editor de mapas para Godot 4.

1. Copie `addons/construtor_de_mapas/` para o seu projeto (funciona em projetos C#). Copie também `kits/generico/`
   se quiser os modelos de exemplo e os estilos de muro.
2. Ative em *Projeto → Configurações do Projeto → Plugins*.
3. Abra a aba **Mapa**, no topo do editor.

## Comandos principais

| Ação | Comando |
|---|---|
| Orbitar / arrastar / zoom | botão do meio / Shift + meio / roda |
| Voar | segure o direito + `WASD`, `Q`/`E` desce/sobe, `Shift` corre |
| Enquadrar a seleção | `F` ou duplo clique |
| Adicionar no cursor | `Shift+A` |
| Buscar um comando | `F1` ou `F3` |
| Tela cheia (programa) | `F11` ou `Alt+Enter` |
| Mover / girar / escalar | `G` / `R` / `S`, depois `X` `Y` `Z`, digite o valor, `Enter` |
| Modo edição (malha) | `Tab`, depois `1` vértice, `2` aresta, `3` face |
| Corte em anel / inset / chanfro | `Ctrl+R` / `I` / `Ctrl+B` |
| Espelho | `Ctrl+M` |
| Liga/desliga o snap | `Shift+Tab` (segure `Ctrl` para inverter) |
| Cancelar | `Esc` ou botão direito |
| Salvar | `Ctrl+S` |

O guia completo está em [docs/guide.pt-BR.md](docs/guide.pt-BR.md).

## MCP (opcional)

O `mcp/servidor.py` conversa com o editor aberto só por `127.0.0.1`. Veja `mcp/exemplo.mcp.json`. Ele cria, muda e
salva mapas: conecte apenas assistentes em que você confia. No programa, a porta só abre se você definir a variável
de ambiente `CM_PORTA`.

## Música

Vêm dez faixas lo-fi (fora da MIT, veja abaixo). Você também pode pôr os seus `.ogg`, `.mp3` ou `.wav` em `Documentos/Pentagon Builder/Minhas músicas`
(programa) ou `res://minhas_musicas/` (plugin): eles aparecem como "Minhas músicas".

## Licença

Código: [MIT](LICENSE).

Músicas: só uso não comercial (veja [LICENSE-MUSIC.txt](addons/construtor_de_mapas/sons/musica/LICENSE-MUSIC.txt)).

Som de elástico (esticar): fora da MIT, só uso não comercial
(veja [LICENSE-SFX.txt](addons/construtor_de_mapas/sons/LICENSE-SFX.txt)).

Alguns estalos e cliques da interface vêm de sons CC0 do [OpenGameArt](https://opengameart.org)
("bubbles-pop", "bubble-sound-effects", "pop-effect-sounds", "pop-sounds"); os outros sons são sintetizados por
código. Feito com a [Godot Engine](https://godotengine.org/license).
