# Modo soldado: um homem dentro da grande campanha

Pedido do usuário (01/jan/2027): "um novo modo de jogo onde você é um soldado específico no Grande campanha, a IA comanda todo o resto, te dá ordens e quando sua divisão e o seu batalhão participa de um conflito, você joga com ele em terceira pessoa. Você pode ser de um veículo, metralhadora, a unidade que quiser."

Estado: **primeira versão feita (01/jan/2027), falta ele avaliar.** Ok dele: "Pode começar, aproveita e adiciona uma maior quantidade na variação de nomes".

## Onde está cada coisa

- `scripts/core/soldier_battle.gd`: a batalha de um homem só (quem ele é, ordens, sargento, companheiros, mãos, morte). É `battle.soldier_mode`; `battle.as_soldier` diz ao resto do jogo que a IA comanda os dois lados.
- `scripts/core/soldier_career.gd`: a carreira (homens, confiança, patente, diário, memorial, próximo combate, montagem da batalha). Salvo em `user://ostfront_soldier.cfg`.
- `scripts/ui/soldier_page.gd`: a página, herda de `operation.gd` (mesmo mapa). `scripts/ui/soldier_hud.gd`: a tela da batalha.
- Câmera: `_man_cam` em `camera_rig.gd`. O corpo é desenhado entre dois passos da física (`glide` em `soldier.gd`), senão treme. Em 1ª pessoa é a **arma que vai até o olho** (`_before_his_eyes` em `weapon_hold.gd`, `view_point` em `soldier_model.gd`), e as mãos vão atrás; o contrário enterrava a câmera na arma.
- Brilho branco no chão contra o sol: o Godot 4.3 **ignora** `light_specular` no sol. Corte no material (`low_eye` no shader de `terrain.gd`, `metallic_specular` em `fx.gd`).
- Duração (pedido: 15 a 25 min; medido em 3 batalhas: ataque 14,5, defesa 14, encontro 19): reforços em `_rules` (`operation.gd`), `BREAK_LONG` e os 840 s sem debandada em `collapse.gd`, só com `as_soldier`.
- Canhão: não anda com o ataque; é rebocado (`_gun_place`, `_tow`; tecla E).
- Movimento à mão: raio contra o mundo (`_way_is_clear`), não a grade; por isso ele entra em casas.
- Céu de nuvens e luz de interior: `_open_sky`. A casa não abre o teto; só os vidros somem com a câmera dentro (`look_out`).
- Nomes: `tools/soldier_names.py` (edite o script, não o json).
- **Nó nulo fecha o .exe** (no Godot aberto é só um SCRIPT ERROR): `get_parent_node_3d()` devolve nulo com `top_level`, que é o caso do corpo caindo. Mexeu em câmera, corpo ou morte? Rode `scripts/qa/fall_smoke.gd` **com janela** ("FALL PASS"); sem janela o erro não aparece. Queda do jogo: retrato em `%LOCALAPPDATA%/CrashDumps`, registro em `logs/godot.log`.
- Testes: `--as-soldier [--soldier-role=ID --soldier-rank=N --soldier-death=ID]` numa batalha solta; `scripts/qa/career_smoke.gd` vive quatro carreiras sem jogar.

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
