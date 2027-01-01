# Grande campanha: a repaginada total

Pedido do usuário (31/dez/2026): "repaginada TOTAL no modo grand campaign", inspirada em Hearts of Iron IV e Steel Division 2, "só o ouro e com cara de triplo A". Das inspirações só entram mecânica e sensação; arte, textos, mapas e nomes são nossos.

Estado: **plano fechado com ele, nada construído ainda.** O modo atual está em `docs/EASTERN_FRONT.md` e continua jogável até o novo estar no lugar.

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

- O terreno de hoje foi lido de folhas impressas, sem altitude. Relevo de verdade pede dados públicos de elevação: mostrar arquivo, origem, licença e tamanho e **pedir ok antes de baixar**.
- Kursk e Bagration pedem tanques de 1943 e 1944 que não existem no jogo. Moscou pede fardas e campo de inverno.
- Cidades grandes ainda são quarteirões de madeira e barro: não há prédio de pedra.
- O equilíbrio atual é muito sensível (`EDGE`) e não serve para as regras novas: refazer com simulações, 6 ou mais sementes por lado.
- PC médio: modelos 3D no mapa só perto da câmera, com limite de quantidade.
- Salvos antigos não abrem no modo novo.
