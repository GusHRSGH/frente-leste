# Grande campanha: a repaginada total

Pedido do usuário (31/dez/2026): "repaginada TOTAL no modo grand campaign", inspirada em Hearts of Iron IV e Steel Division 2, "só o ouro e com cara de triplo A". Das inspirações só entram mecânica e sensação; arte, textos, mapas e nomes são nossos.

Estado: **etapas 1 (tabuleiro) e 2 (linhas de frente) feitas, falta ele avaliar.** Próxima: etapa 3, logística e ar. As províncias ainda só dão nome aos lugares.

## Etapa 2: como funciona

- Regras em `scripts/core/front_command.gd` (funções estáticas que recebem o modelo `m`); `front_model.gd` guarda o estado (`armies`, `cmd`, `pockets`, `trust`, `task`) e dá o passo da hora. Índice do exército = `time * COUNT + k`, e `u.army` é esse número.
- `cmd` = exército do jogador (0 a 4, ou -1 para o front inteiro). Use `m.leads(i)` para saber se o jogador manda na divisão; comparar só o time está errado.
- `u.hand` = movida na mão, fora do plano até `rejoin`. `u.spear` = em qual seta está. `u.cut` = horas cercada.
- O estado-maior paga de `hq`, nunca do estoque do jogador (`clerk`); mensagem para o jogador só quando não é o `clerk`.
- Desenho: `_draw_plans` em `campaign_theatre.gd` (linha cheia = tipo 5 da fita, tracejada = tipo 6), nomes e cercos em `_write_armies` (`campaign_tokens.gd`), folha do exército em `_front_sheet` (`operation.gd`).
- Equilíbrio: `EDGE` (`men` = força do atacante, `second` = reservas do atacante e do defensor, `rest` = horas entre ofensivas da IA atacante, a alavanca que mais pesa; `men` sozinho quase não muda nada até virar de repente). Medido: Barbarossa 7 de 8 para o atacante, Bagration 4 de 6. Simular 6+ sementes por operação.

## O que ele escolheu

| Tema | Decisão |
|---|---|
| Escala | Duas camadas: o front oriental inteiro vivo, e um exército que é do jogador dentro dele |
| Período | Operações históricas, 5 a 10 horas cada |
| Tempo | Real, com pausa |
| Coração | Manobra e cerco, tropas com história, economia e as batalhas 3D |
| Território | Províncias (centenas de regiões pequenas) |
| Ordens | Linha de frente, seta de ofensiva com preparação, linha de recuo, e mover uma divisão na mão |
| Resto do front | IA; o jogador pede apoio, reservas e ofensivas, e recebe objetivos do alto comando |
| Divisões | Históricas, com companhias reais; anexa apoio e refaz perdas |
| Economia | Logística do exército: combustível, munição, reposição, trens, pedidos e prioridades. Sem fábricas |
| Personagens | Generais com perfil, veteranos, diário da campanha, decisões e dilemas |
| Batalhas 3D | **Todas as que ele quiser**, sem o limite de hoje (uma a cada 6 horas) |
| Do mapa para a batalha | Reforço por fases conforme a distância, falta de suprimento, ajuda dos vizinhos, terreno, clima, hora e trincheiras |
| Aviação | Esquadrões com missão por região (superioridade, bombardeio, reconhecimento) |
| Inteligência | Fichas inimigas estimadas, precisas com reconhecimento |
| Derrota | A guerra segue, mas a confiança do alto comando cai: corta reforços e pode afastar o jogador |
| Tabuleiro | Mapa 3D com relevo, rios, florestas, cidades, ferrovias, neve, lama, nuvens, dia e noite |
| Tropas no mapa | Nossos soldados e tanques de perto, fichas militares de longe |
| Painéis | Escuros, metal e vidro, da família da interface da batalha |
| Ajuda | Chefe de estado-maior que aconselha e ensina, mais alertas no topo |
| Som | Música sombria que muda com a guerra, front que se ouve conforme a câmera, sala de comando |
| Operações | Barbarossa primeiro (molde); depois Inverno de Moscou, Bagration e Kursk |
| Entrega | Por etapas, cada uma com vídeo para ele avaliar |

## Etapas

1. **Tabuleiro novo:** terreno 3D, províncias, câmera do front inteiro até o chão, clima e hora, fichas que viram modelos, painéis novos.
2. **Linhas de frente:** exércitos, linha, seta de ofensiva, recuo, cerco, o front inteiro com IA e os pedidos ao alto comando.
3. **Logística e ar:** combustível, munição, trens e depósitos por província; missões aéreas; reconhecimento e estimativas.
4. **Gente:** generais, veteranos, diário, decisões, confiança do alto comando, conselheiro.
5. **Batalha ligada ao mapa:** jogar qualquer combate, fases, suprimento, vizinhos, trincheiras; o resultado volta.
6. **As outras operações:** Inverno de Moscou, Bagration, Kursk.

## Riscos conhecidos

- Kursk e Bagration pedem tanques de 1943 e 1944 que não existem no jogo. Moscou pede fardas e campo de inverno.
- Cidades grandes ainda são quarteirões de madeira e barro: não há prédio de pedra.
- O equilíbrio (`EDGE`) é sensível e só foi medido IA contra IA.
- PC médio: modelos 3D no mapa só perto da câmera, com limite de quantidade.
