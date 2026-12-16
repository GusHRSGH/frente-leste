# Front Leste: Marco 1 (esquadrão contra esquadrão)

Protótipo do primeiro marco do documento de design: 8 alemães contra 8 soviéticos numa vila em ruínas, só infantaria, com gráfico de formas simples.

## Como rodar

1. Baixe o **Godot 4.3** (versão padrão, não precisa da .NET): https://godotengine.org/download/archive/4.3-stable/
2. Descompacte esta pasta em qualquer lugar.
3. Abra o Godot, clique em **Import**, escolha o arquivo `project.godot` desta pasta e clique em **Import & Edit**.
4. Aperte **F5** (ou o botão de play no canto superior direito).

Na primeira abertura o Godot importa o projeto, o que leva alguns segundos.

## Controles

| Tecla | Ação |
| --- | --- |
| Clique esquerdo / arrastar | Seleciona soldado / caixa de seleção (Shift adiciona) |
| 1 a 8 | Seleciona o soldado pelo número (apertar duas vezes centraliza a câmera nele) |
| ` (crase) | Seleciona o esquadrão todo |
| Esc | Tira a seleção |
| Clique direito no chão | Move; ao chegar, os soldados procuram cobertura sozinhos |
| Clique direito em inimigo visível | Fogo concentrado nele |
| Z / X / C / V | Em pé / agachado / deitado / postura automática |
| H | Segurar posição (não procura cobertura sozinho) |
| Espaço | Pausa (dá pra dar ordens pausado) |
| WASD ou setas | Move a câmera |
| Q / E | Gira a câmera |
| Roda do mouse | Zoom |
| F1 | Esconde a ajuda |
| R | Reinicia |

A partida **começa pausada** (fase de posicionamento): dá as ordens iniciais e aperta Espaço.

## Como ler a tela

- **Anel embaixo dos teus soldados:** verde normal, amarelo suprimido, laranja **pinned** (preso no chão), vermelho em pânico ou recuando.
- **Texto em cima da cabeça:** SUPPRESSED, PINNED, PANIC, FALLING BACK, RELOADING, NO AMMO, TAKING AMMO, WOUNDED.
- **Prévia de cobertura:** com soldados selecionados, aparecem marcadores em volta do cursor. Verde = protegido das ameaças conhecidas, amarelo = proteção parcial, cinza = exposto. Marcador alto = cobertura alta (o soldado se inclina pra atirar), baixo = cobertura baixa (atira por cima).
- **"?" vermelho:** onde um inimigo foi visto ou ouvido pela última vez. Vai sumindo em 20 segundos.
- **Linha branca:** o caminho que os soldados selecionados vão seguir.
- **Som:** tiro de fuzil, metralhadora e submetralhadora são diferentes; o estalo seco é bala passando perto de um soldado teu. Os sons são gerados por código (placeholder).

## O que o Marco 1 testa

- **Cobertura pela geometria**: na largada, o jogo lança raios em 8 direções a partir de cada ponto perto de obstáculo. Se o raio na altura do joelho bate em algo, ali é cobertura; se bate também na altura da cabeça, é cobertura alta. São 584 pontos gerados nesse mapa, sem nada marcado à mão.
- **Tiro físico**: cada bala é um raio. A cobertura protege porque bloqueia o raio de verdade, não porque existe um bônus de defesa.
- **Inclinar e levantar pra atirar**: atrás de cobertura alta o soldado se inclina pela quina; atrás de muro baixo ou cerca viva ele levanta pra atirar. Enquanto faz isso, fica exposto.
- **Supressão**: bala passando a menos de 2,5 m aumenta a supressão. Suprimido erra mais; acima de 65 fica **pinned** (deita, para de avançar e quase não atira).
- **Moral**: cai com supressão, ferimento e morte de colega (pior se for o oficial), e sobe perto do oficial quando o fogo para. Abaixo de 25 o soldado recua; abaixo de 10 entra em pânico e foge do mapa.
- **Névoa de guerra com linha de visão real**: tu só vê inimigo que algum soldado teu está enxergando. Deitado e em cobertura é mais difícil de ver; quem atira se revela.
- **IA tática sem trapaça**: a IA só sabe o que os soldados dela viram ou ouviram. Avança em lances (metade cobre, metade corre), monta base de fogo com a metralhadora, manda um time flanquear e depois assaltar, recua quando está em desvantagem e se reagrupa.
- **Munição por calibre**: com pouca bala, o soldado vai até um morto que use o mesmo calibre e pega a munição (o fuzileiro alemão pode pegar 7,92 mm da MG 34; o soviético, 7,62 mm do DP-28). Sem munição e sem nada por perto, o soldado da IA se retira.

## Limitações conhecidas (vêm nos próximos marcos)

- Saque de armas do inimigo e inventário completo vêm no Marco 3.
- A batalha se passa em 1941. O esquadrão soviético usa armamento da época: sargento com SVT-40 (fuzil semiautomático), metralhadora DP-28, e fuzis Mosin (em 1941 a PPSh-41 ainda era rara nos esquadrões). Em 20 batalhas IA contra IA deu 10 a 9, com 1 empate: equilibrado.
- Sem tanques (Marco 2), sem controle direto (Marco 3), sem animação: os soldados são cápsulas.
- Ferido não cai nem pode ser resgatado ainda.
- Mapa fixo, feito à mão (o procedural vem no Marco 5).

## Mods

Armas e esquadrões estão em `data/weapons.json` e `data/factions.json`. Dá pra mudar alcance, cadência, dispersão, dano, pente, nomes e composição do esquadrão sem tocar em código.

## Testes automáticos (para desenvolvimento)

Batalha IA contra IA sem janela, que imprime um resumo no final:

```
godot --headless --path . --fixed-fps 30 -- --autobattle --seconds=480 --seed=1
```

Outras opções depois do `--`: `--play-soviet` (jogar com os soviéticos), `--test-orders`, `--shots=10,20 --shot-dir=PASTA` (salva screenshots).
