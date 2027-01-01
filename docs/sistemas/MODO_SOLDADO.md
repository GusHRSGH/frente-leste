# Modo soldado: um homem dentro da grande campanha

Pedido do usuário (01/jan/2027): "um novo modo de jogo onde você é um soldado específico no Grande campanha, a IA comanda todo o resto, te dá ordens e quando sua divisão e o seu batalhão participa de um conflito, você joga com ele em terceira pessoa. Você pode ser de um veículo, metralhadora, a unidade que quiser."

Estado: **só o plano, nada construído.** Falta o ok dele para começar.

## O que ele escolheu

| Tema | Decisão |
|---|---|
| Quem você é | Um homem **pronto**, de uma divisão do mapa, com nome e história; o jogo mostra alguns e ele escolhe |
| Morte | **Opção ao começar:** assumir outro do batalhão, ferido que volta, ou uma vida só |
| Câmera | **3ª e 1ª pessoa**, uma tecla troca |
| Funções | **Todas já na primeira versão:** infantaria, metralhadora, tanque e apoio (médico, morteiro, canhão e fuzil anticarro) |
| Ordens | Sargento gesticula e fala em balão, com marcador discreto no lugar |
| Desobedecer | **Opção ao começar** (resposta dele: "O jogador pode optar"): liberdade, consequência ou rigor de guerra |
| Carreira | De raso até sargento, com ordens simples à própria esquadra |
| Entre batalhas | Mapa do front e diário, **e** um botão que pula direto para o próximo combate |
| Dano | Igual ao de todos no jogo |
| Tela | Equilibrada: munição, postura, bússola e marcador dos companheiros. Sem minimapa |
| Batalha | 15 a 25 minutos, uma companhia de cada lado, em fases |
| Peso no mapa | Pouco, mas real: o resultado conta para a divisão, como hoje |
| Esquadra | Mesmos homens do começo ao fim, ajudam e são ajudados, conversam em balão (**sem voz de IA**) |
| Trocar de função | Entre batalhas, por transferência ou curso |
| Tanque | Dirige, mira e atira ao mesmo tempo, como já é hoje |
| Entrega | **Uma só, no fim** |

## O que já existe e serve

- Controle direto de soldado (`scripts/units/soldier_driver.gd`, `manual_*` em `soldier.gd`), tanque (`tank_driver.gd`) e canhão (`field_gun.gd`).
- Câmera que segue (`start_follow` em `camera_rig.gd`), mas a 11,5 m e de cima: a de ombro é nova.
- Exércitos que a IA comanda sozinha (`front_command.gd`); basta ninguém ser do jogador.
- Batalha montada a partir da divisão e do lugar do mapa, com resultado que volta (`platoon`, `country`, `led` em `front_model.gd`).
- Feridas, torniquete, médico, arrasto, inventário, gestos do líder, conversas em balão.

## O que é novo

1. **Câmera e controles:** ombro com desvio de parede, primeira pessoa com braços e arma, mira, encostar e espiar, pular muro, entrar em casa e veículo.
2. **Funções:** metralhadora apoiada, morteiro e médico na mão (hoje o controle direto só atira em linha reta).
3. **Sargento:** traduz a ordem da IA para a esquadra em ordem para você, e vê se foi cumprida.
4. **Carreira:** lista de homens, confiança, patente, medalhas, feridas, transferência, memorial e as regras escolhidas.
5. **Batalha em fases:** marcha, contato, ataque ou defesa, fim. Morreu no meio: a batalha segue e a regra de morte decide o resto.
6. **Campanha:** a divisão em destaque, tempo que corre até o combate dela, diário e cartas.
7. **Interface e salvo próprios**, ao lado do modo de comandante.

## Ordem de trabalho

Entrega única, mas cada passo termina jogável e testado antes do próximo: 1 câmera e infantaria, 2 sargento e fases, 3 ligação com a campanha e carreira, 4 metralhadora e apoio, 5 tanque e canhão, 6 primeira pessoa, 7 acabamento, equilíbrio e vídeo.

## Riscos

- **O mundo foi feito para ser visto de cima.** Na altura dos olhos aparecem chão, paredes, interiores e horizonte de perto. É o maior risco: medir no passo 1, antes do resto.
- Primeira pessoa mostra mãos e armas a 30 cm; a qualidade atual foi pensada para 3 m.
- Câmera baixa vê longe: mais coisas na tela ao mesmo tempo. Medir o desempenho, o PC alvo é médio.
- Dano igual ao de todos pode matar em segundos sem culpa do jogador. O sargento e a cobertura têm de ensinar a sobreviver.
- O controle direto já deu muito problema de mira e direção (ver "Mira, fumaça e tanque no caminho" no CLAUDE.md).
- Referências (Men of War, Gates of Hell e outras) só para mecânica e sensação.
