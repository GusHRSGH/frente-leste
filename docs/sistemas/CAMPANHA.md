# Grande campanha por turnos: avaliação (24/dez/2026)

Pedido do usuário: um mapa da Alemanha à União Soviética, movimentação por turnos, e as batalhas jogadas ou assistidas dentro do nosso combate (a mecânica do modo de campanha do Steel Division 2; nada de arte, nomes de fase ou missões dele).

**Veredito: é viável.** A camada de turnos é nova, mas simples de rodar. O combate, que é a parte difícil, já existe. Nada foi construído ainda.

## O que foi medido no jogo (RTX 4050, 12 threads)

| Medida | Valor | O que isso decide |
| --- | --- | --- |
| Carregar uma batalha (tela real) | 26 s no Setor Leste, 21 s na vila e na floresta | Dá pra jogar 1 ou 2 batalhas por turno sem cansar |
| Simular uma batalha sem imagem, sozinha | 3,9x o tempo real com ~65 homens | Uma batalha de 8 min leva ~2 min |
| Idem, com 5 ou 6 batalhas ao mesmo tempo | 1,5x a 2,9x cada | Não dá pra simular de verdade todas as batalhas de um turno |
| Assistir em 2x / 4x | 2,0x exato / ~3,5x reais | "Ver a batalha" já funciona com o modo espectador |
| Duração dos modos novos, IA contra IA | 3 a 15 min | Tamanho certo para batalha de campanha |

Conclusão: a batalha que o jogador não quer ver é resolvida por **fórmula**, calibrada com dezenas de batalhas reais rodadas uma vez, fora do jogo.

## O que já existe e serve

- Exército entra na batalha como lista (`Settings.battle.roster`), e o relatório sai com baixas por lado (`build_report`).
- Modos com sentido de campanha: ataque = Breakthrough, defesa = Defence ou Hold the Line, encontro = Meeting, cerco = Encircled, reide = Raid, ponte = The Crossing.
- Mapas gerados por número (seed): a mesma região pode ter sempre o mesmo campo de batalha.
- Clima, dificuldade, modo espectador e velocidade.

## O que falta construir

1. **Mapa estratégico:** regiões ligadas por estrada e ferrovia, com terreno, dono, cidade e suprimento.
2. **Grupos de combate:** cada peça do mapa carrega os seus pelotões, com baixas, experiência e cansaço que continuam entre as batalhas.
3. **Turno:** mover, atacar, reforçar, encerrar; e a IA que joga o outro lado.
4. **Resolução por fórmula** das batalhas que ninguém quer ver.
5. **Ida e volta:** a batalha devolve quem sobrou (hoje só devolve números por lado, não por unidade).
6. **Salvar e carregar** a campanha entre turnos. No meio de uma batalha, não: seria caro e fica fora.
7. **Suprimento, cerco e eventos** (chuva, lama, inverno).

## Riscos, sem maquiagem

- **Variedade de mapas:** só o Setor Leste está liberado. Vila, floresta, rio e cidade pequena existem, mas precisam subir ao padrão dele, senão a campanha repete o mesmo cenário.
- **Inverno não existe** no visual. Uma campanha até Moscou para antes, ou precisa dele.
- **Escala:** a batalha aguenta ~60 homens por lado. Cada batalha representa um pedaço do choque, não a divisão inteira.
- **IA estratégica** é o que mais pesa na diversão e o mais difícil de acertar sem muita partida jogada.
- **Equilíbrio:** vantagem acumulada pode decidir a campanha cedo. Precisa de reforço e suprimento que freiem quem avança demais.

## Proposta: em etapas, cada uma jogável

1. **Protótipo:** ~12 regiões da fronteira a Minsk, 3 ou 4 grupos por lado, turnos, batalha jogada, assistida ou por fórmula, e salvar. Serve para descobrir se é divertido.
2. **Campanha de verão de 1941:** ~40 regiões até Smolensk e Kiev, IA melhor, suprimento e cerco, mapas liberados.
3. **Até Moscou:** lama, inverno, eventos e os dois lados completos.

Recomendação: começar pela etapa 1 e só seguir se a volta do turno prender.
