# Frente Leste: pelotão contra pelotão

Protótipo jogável: um pelotão alemão (3 grupos de 10) contra um pelotão soviético (3 seções de 10) num campo de 300 x 300 m em volta de uma vila em ruínas, em 1941. Só infantaria por enquanto (os tanques vêm no próximo passo), com bonecos low-poly animados por código.

## Como rodar

**Jeito fácil (Windows):** abre o `FrenteLeste.exe` (vem num zip separado). Não precisa instalar nada. O Windows pode avisar que o arquivo é de "editor desconhecido": clica em "Mais informações" → "Executar assim mesmo".

**Pelo Godot (pra mexer no projeto):**

1. Baixe o **Godot 4.3** (versão padrão, não precisa da .NET): https://godotengine.org/download/archive/4.3-stable/
2. Descompacte esta pasta em qualquer lugar.
3. Abra o Godot, clique em **Import**, escolha o arquivo `project.godot` desta pasta e clique em **Import & Edit**.
4. Aperte **F5** (ou o botão de play no canto superior direito).

Na primeira abertura o Godot importa o projeto, o que leva alguns segundos.

## Controles

| Tecla | Ação |
| --- | --- |
| Clique esquerdo / arrastar | Seleciona soldado / caixa de seleção (Shift adiciona) |
| 1 / 2 / 3 | Seleciona o grupo inteiro (apertar duas vezes centraliza a câmera nele) |
| ` (crase) | Seleciona o esquadrão todo |
| Esc | Tira a seleção |
| Clique direito no chão | Move; ao chegar, os soldados procuram cobertura sozinhos |
| Clique direito em inimigo visível | Fogo concentrado nele |
| G | O soldado selecionado mais perto lança granada onde está o cursor |
| Z / X / C / V | Em pé / agachado / deitado / postura automática |
| H | Segurar posição (não procura cobertura sozinho) |
| Espaço | Pausa (dá pra dar ordens pausado) |
| WASD ou setas | Move a câmera |
| Q / E | Gira a câmera |
| Roda do mouse | Zoom |
| F1 | Esconde a ajuda |
| R | Reinicia |

A partida **começa pausada** (fase de posicionamento): dá as ordens iniciais e aperta Espaço.

Os teus soldados só andam quando tu manda, mas resolvem sozinhos o resto: cobertura, granada, resgate, curativo. Os grupos inimigos avançam cada um pela sua faixa do mapa e vão ajudar onde o pelotão deles fizer contato. Uma partida dura em média uns 7 minutos de jogo.

## O campo de batalha

- **Relevo de verdade**: morros suaves, uma crista baixa na frente de cada linha de partida (de cima dá pra vigiar; atrás dela ninguém te vê), uma **ravina** de 4,5 m de fundo cruzando o mapa ao sul da vila (caminho coberto pra flanquear) e crateras de artilharia. O terreno bloqueia visão e bala de verdade, e beirada de cratera ou de ravina vira cobertura sozinha.
- **Trigal**: não protege de bala, mas esconde. Agachado no trigo é difícil de ver; deitado, quase invisível.
- **Bosques**: os troncos param bala e dão cobertura; dentro do bosque é mais difícil ver alguém.
- **Duas fazendas em ruínas** nas cristas, carcaças de veículos e postes ao longo da estrada.
- O mapa é espelhado: os dois lados têm exatamente o mesmo terreno.

## Como ler a tela

- **Anel embaixo dos teus soldados:** verde normal, amarelo suprimido, laranja **pinned** (preso no chão), vermelho em pânico ou recuando.
- **Texto em cima da cabeça:** SUPPRESSED, PINNED, PANIC, FALLING BACK, RELOADING, NO AMMO, TAKING AMMO, WOUNDED, GRENADE!, DAZED, DOWN (com os segundos até sangrar até a morte), RESCUE, SURRENDERED.
- **Balão branco mais acima:** o que o soldado gritou, na língua dele ("Granate!", "Deckung!", "Sani!" / "Granata!", "Lozhis!", "Sanitar!").
- **Anel vermelho piscando:** soldado teu caído, esperando resgate.
- **Prévia de cobertura:** com soldados selecionados, aparecem marcadores em volta do cursor. Verde = protegido das ameaças conhecidas, amarelo = proteção parcial, cinza = exposto. Marcador alto = cobertura alta (o soldado se inclina pra atirar), baixo = cobertura baixa (atira por cima).
- **"?" vermelho:** onde um inimigo foi visto ou ouvido pela última vez. Vai sumindo em 20 segundos.
- **Linha branca:** o caminho que os soldados selecionados vão seguir.
- **Som:** tiro de fuzil, metralhadora e submetralhadora são diferentes; o estalo seco é bala passando perto de um soldado teu. Os sons são gerados por código (placeholder).

## Mecânicas

- **Cobertura pela geometria**: na largada, o jogo lança raios em 8 direções a partir de cada ponto perto de obstáculo. Se o raio na altura do joelho bate em algo, ali é cobertura; se bate também na altura da cabeça, é cobertura alta. No mapa atual são mais de 7.600 pontos, sem nada marcado à mão.
- **Tiro físico**: cada bala é um raio. A cobertura protege porque bloqueia o raio de verdade, não porque existe um bônus de defesa.
- **Inclinar e levantar pra atirar**: atrás de cobertura alta o soldado se inclina pela quina; atrás de muro baixo ou cerca viva ele levanta pra atirar. Enquanto faz isso, fica exposto.
- **Supressão**: bala passando a menos de 2,5 m aumenta a supressão. Suprimido erra mais; acima de 65 fica **pinned** (deita, para de avançar e quase não atira).
- **Moral**: cai com supressão, ferimento e morte de colega (pior se for o oficial), e sobe perto do oficial quando o fogo para. Abaixo de 25 o soldado recua; abaixo de 10 entra em pânico e foge do mapa.
- **Névoa de guerra com linha de visão real**: tu só vê inimigo que algum soldado teu está enxergando. Deitado e em cobertura é mais difícil de ver; quem atira se revela.
- **IA tática sem trapaça**: a IA só sabe o que os soldados dela viram ou ouviram. Avança em lances (metade cobre, metade corre), monta base de fogo com a metralhadora, manda um time flanquear e depois assaltar, recua quando está em desvantagem e se reagrupa.
- **Granadas** (inspirado no Defilade): o soldado lança sozinho em inimigo entrincheirado ou agrupado a 8–28 m, e precisa levantar pra lançar (fica exposto; se levar tiro com o pino puxado, a granada cai no pé dele). A granada voa em arco de verdade, quica na parede e explode depois do pavio. Parede bloqueia estilhaço; deitado reduz o dano. Quem vê a granada cair grita e mergulha pra um lugar que a explosão não alcança, ou, raramente, pega e devolve. Quem fica perto da explosão fica atordoado por alguns segundos.
- **Esquadrão de 10**: sargento, metralhador, municiador, 5 fuzileiros, **padioleiro** e **atirador de elite**.
- **Padioleiro** (braçadeira com cruz vermelha, só pistola): corre atrás de quem caiu a até 45 m, faz o curativo 2x mais rápido e, quando o fogo acalma, enfaixa quem está ferido mas de pé.
- **Atirador de elite** (Kar98k com luneta ZF39 / Mosin com luneta PU): enxerga mais longe, é mais difícil de ver, prioriza oficial, metralhador e o sniper inimigo, nunca atira "no escuro" e troca de posição depois de alguns tiros. Age sozinho, fora das ordens do esquadrão.
- **Bonecos animados**: andar, agachar, mirar, deitar, rastejar, lançar granada, arrastar ferido andando de costas, ferido deitado de barriga pra cima, mãos pro alto. Capacete e equipamento diferentes pra cada lado (Stahlhelm e cantil vs. SSh-40 e o capote enrolado no ombro).
- **Feridos e resgate** (inspirado no Defilade): tiro no corpo que mataria derruba em vez de matar (tiro na cabeça mata). O caído rasteja pra cobertura se consegue, grita pelo padioleiro e sangra até morrer em 45–80 s. O colega mais perto corre até ele, arrasta pra cobertura e faz o curativo, enquanto o resto do esquadrão dá fogo de cobertura. Quem volta fica com menos vida máxima; caindo pela terceira vez, morre.
- **Rendição rara**: soldado sozinho, com moral no chão e inimigo a menos de 12 m pode se render. O prisioneiro fala: a posição dos colegas dele aparece pro outro lado.
- **Pular muro baixo**: os muros de pedra baixos dá pra pular (mais devagar); o caminho só passa por cima quando compensa em relação a dar a volta. Cerca viva e parede de casa não.
- **Fim de munição**: sem pente reserva, metralhadora e submetralhadora param de dar rajada e passam a tiro único mirado.
- **Munição por calibre**: com pouca bala, o soldado vai até um morto que use o mesmo calibre e pega a munição (o fuzileiro alemão pode pegar 7,92 mm da MG 34; o soviético, 7,62 mm do DP-28). Sem munição e sem nada por perto, o soldado da IA se retira.

## Limitações conhecidas (vêm nos próximos marcos)

- Saque de armas do inimigo e inventário completo vêm no Marco 3.
- A batalha se passa em 1941. O esquadrão soviético usa armamento da época: sargento com SVT-40 (fuzil semiautomático), metralhadora DP-28, e fuzis Mosin (em 1941 a PPSh-41 ainda era rara nos esquadrões). Com pelotões no mapa grande, 20 batalhas IA contra IA deram 11 a 8 pros alemães e 1 empate por tempo (duração média de 7 min).
- Sem tanques (Marco 2) e sem controle direto (Marco 3).
- Qualquer soldado faz curativo de emergência; o padioleiro é só mais rápido. Ainda não tem maca. O ferido arrastado também não atira de pistola (no Defilade atira).
- As animações são procedurais e simples (sem ossos nem captura de movimento); o mergulho ainda é um deslizar agachado.
- Mapa fixo (o procedural vem no Marco 5). A vila do centro é a mesma do protótipo anterior.
- Ordens são por soldado ou por seleção; ainda não tem ordem de grupo do tipo "flanquear pela esquerda".

## Mods

Armas, granadas e esquadrões estão em `data/weapons.json`, `data/grenades.json` e `data/factions.json` (incluindo as falas de cada lado, em `shouts`). Dá pra mudar alcance, cadência, dispersão, dano, pente, nomes e composição do esquadrão sem tocar em código.

## Testes automáticos (para desenvolvimento)

Batalha IA contra IA sem janela, que imprime um resumo no final:

```
godot --headless --path . --fixed-fps 30 -- --autobattle --seconds=480 --seed=1
```

Outras opções depois do `--`: `--play-soviet` (jogar com os soviéticos), `--test-orders`, `--test-grenade`, `--test-rescue`, `--shots=10,20 --shot-dir=PASTA` (salva screenshots).
