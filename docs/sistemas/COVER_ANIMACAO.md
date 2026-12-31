# Cover, animação e Modo Dev

Questionário respondido em 22/dez/2026. Entrega combinada: **tudo no fim**, numa entrega só.

## Decisões do usuário

| Tema | Decisão |
|---|---|
| Material | **Penetração real.** Cada material tem resistência: fuzil e MG atravessam cerca, tábua e palha; param em pedra, toras grossas e sacos de areia. Sebe e trigo só escondem. Cover que se gasta ficou de fora. |
| Controle | **Híbrido.** O jogador manda o grupo e vê o fantasma de cada homem com a cor da proteção; cada um se ajusta se for flanqueado; dá pra corrigir um soldado na mão. |
| Tiro no cover | Espiar e voltar, tiro cego, apoiar a arma, revezar com o parceiro. |
| Features nossas | Cavar posição, memória do perigo, cover vivo (tanque, carcaça, cratera), personalidade (veterano x recruta). |
| Animação | Vídeos gerados no **Google Flow até acabar o crédito**, avaliados e classificados pelo Claude; o que faltar vem de bibliotecas de mocap. **O Claude opera o Flow**; o usuário só faz o login. |
| Licença do mocap | Uso **só pessoal**: pode usar biblioteca não comercial. Anotar origem e licença de cada clipe; se um dia publicar, esses clipes têm que ser trocados. |
| Movimentos obrigatórios | Entrar no cover, colado no muro, pular e trocar, reação ao fogo. |
| Câmera | Aproximar até ~6 m (hoje o mínimo é 26 m). |
| Modo Dev | Raio-X do cover, cabeça da IA, estúdio de animação, cenários prontos. |

## O que existia em 22/dez/2026

- `cover_map.gd`: pontos gerados por raios em 8 direções, só baixo/alto. Sem material.
- Bala para em qualquer sólido; não atravessa nada.
- Os 51 clipes em `assets/animations/soldiers/` **não tocam na batalha**. `SoldierModel` anda por pose calculada e usa o `SoldierAnimator` só como camada extra. O carregador guarda o caminho do arquivo, mas nunca coloca o clipe no `AnimationPlayer`.
- Sem clipe: recuo, recarga, levar tiro, encolher, espiar, tiro cego, colado no muro, janela.
- O passo vídeo -> `sam3d_raw/*.glb` não está no repositório (só o retarget, `tools/blender/retarget_sam3d_to_soldier.py`). Descobrir como foi feito antes de gerar vídeos novos.

## Feito

- Props do Sandbox (sacos e caixotes) têm colisão, bloqueiam caminho e geram cover. Antes eram só visuais.
- `sandbox_flat` ficou vazio de verdade (construía as 4 casas da vila antiga).
- O soldado não atira mais no próprio cover: `_can_hit` julga pela altura real do cano em repouso, e a supressão também levanta ou inclina.
- `scripts/dev/dev_scenarios.gd`: 9 cenários repetíveis com números e nota (cover, flanco, trincheira, avanço).

```
Godot --headless --path . --fixed-fps 30 res://scenes/main.tscn -- --sandbox --map=sandbox_flat --dev-scenario=all --dev-runs=3 --seconds=30
```

Abrir a cena da batalha direto: pelo menu, sem `--autobattle`, ela nunca começa.

### Medição (6 x 6 a 42 m, 40 s, 3 sementes por cenário)

| Tiros alemães que bateram no próprio cover | Antes | Depois |
|---|---|---|
| Sacos de areia | 80 de 329 (24%) | 5 de 169 (3%) |
| Caixotes | 157 de 297 (53%) | 6 de 130 (5%) |

Alemães vivos no fim, depois da correção: campo aberto 9 de 18, sacos 5 de 18, caixotes 7 de 18. Amostra pequena, mas **o cover ainda não mostra vantagem**: para atirar, o homem fica de pé com o corpo todo por 1,6 s, e passa 50% a 66% do tempo em pé atrás dos sacos. É o alvo número um do cover novo.

## Ordem de construção

1. Modo Dev: menu, raio-X, cabeça da IA, cenários, câmera livre e lenta.
2. Exposição parcial (só cabeça e arma acima do cover) e ritmo de espiar. Meta: com cover, sobreviver claramente mais do que em campo aberto.
3. Material e penetração; esconder x proteger.
4. Nota da posição: proteção, linha de tiro, flanco, distância, perigo lembrado.
5. Controle híbrido com fantasmas.
6. Clipes tocando na batalha (corpo por clipe; mãos, mira e pés por código). Vídeos no Flow e mocap.
7. Movimentos de cover, tiro cego, arma apoiada, revezamento.
8. Cavar (feito), memória do perigo, cover vivo, personalidade. Câmera a 6 m.

## Modo Dev (pronto)

- Menu > DEV MODE, ou F10 dentro de uma batalha do Sandbox. Teclas: `[` `]` velocidade, `.` um passo.
- `scripts/dev/dev_mode.gd` painel e tempo; `dev_xray.gd` raio-X, tiros, linhas de tiro e cabeça da IA; `dev_scenarios.gd` cenários com nota.
- Nota = 50 sobreviver + 35 baixas no inimigo + 15 não acertar a própria cobertura. Comparar sempre com OPEN.
- `scenes/anim_studio.tscn` (`scripts/dev/anim_studio.gd`): os clipes num soldado do jogo, ao lado da pose de hoje. Notas em `user://anim_ratings.json`.
- Clipes: `python tools/retarget_clips.py` lê `sam3d_raw/` e grava `data/anim_clips.json`, que `ClipLibrary` lê. Os GLBs de `assets/animations/soldiers/` (retarget antigo) perdiam a inclinação do quadril e o apoio no chão: não usar.
- Na captura, o ponto `Nose` fica na garganta: usar os olhos para a direção da cabeça.

Linha de base, 3 rodadas de 30 s (nota / vivos / visto pelo inimigo / em pé):

| Cenário | Nota | Vivos | Visto | Em pé |
|---|---|---|---|---|
| open | 60 | 38% | 99% | 18% |
| sandbags | 51 | 33% | 58% | 58% |
| crates | 50 | 55% | 32% | 36% |
| wall_mg | 48 | 44% | 2% | 63% |
| corner | 60 | 72% | 25% | 9% |
| window | 46 | 66% | 11% | 18% |
| trench | 62 | 44% | 21% | 53% |
| flank | 31 | 5% | 86% | 63% |
| advance | 79 | 66% | 50% | 58% |

O jogo dá "100% coberto" a um homem em pé atrás de cobertura baixa: é o primeiro ponto a corrigir.

## Clipes na batalha (pronto)

- `tools/retarget_clips.py` também grava `data/anim_moves.json`, com os pedaços que a batalha usa. A escolha fica nas tabelas `LOOPS`, `HOLDS` e `SHOTS` no topo do arquivo: trocar um clipe é trocar uma linha e rodar o script.
- `soldier_model.gd`, `_clip_layer`: o clipe manda no corpo; arma, mãos, cabeça, coice e terreno continuam calculados por cima. Mirando ou recarregando, o clipe dá só as pernas.
- Todo ciclo começa no apoio do pé esquerdo, então andar, correr e disparar se misturam sem tropeço.
- Continuam calculados (sem clipe): mira deitado, granada, arrastar e tratar ferido, ferido no chão, rendição, mortos (ragdoll).
- Comparar com o antigo: Modo Dev > "Captured clips". Custo medido: +16 us por homem por passo (68 -> 84).
- O pé que escorregava foi resolvido em 23/dez/2026: ver "O passo move o soldado".
- Para refilmar no Flow: rastejar baixo (o atual levanta o quadril) e pular obstáculo com o corpo passando por cima.

## Modo Dev 2: decisões do usuário (a fazer)

Tela: um painel só, texto em inglês. Mapas: plano e vila. Não precisa salvar cenas em arquivo.

1. Prévia e edição (PRONTO, `scripts/dev/dev_build.gd`)
   - Prop: janela 3D girando no painel e fantasma no chão no tamanho real (verde cabe, vermelho não cabe). Mostrar medidas, material e o que atravessa.
   - Esquadrão: fantasma da formação com a direção, ficha (arma, alcance, munição, precisão, moral, experiência) e alcance de visão e tiro no chão.
   - Depois de colocar: arrastar, girar, apagar um só, duplicar, desfazer e refazer. Encaixe livre, com ímã na ponta do vizinho segurando uma tecla.
   - Monta pausado, PLAY começa, RESET devolve a cena de antes da luta.
2. Ver os dois lados (PRONTO; Tab troca de lado, botões ALL / BLUE KNOWS / RED KNOWS): sem névoa, tecla que troca a câmera de lado, e visão só do azul ou só do vermelho. Sem tela dividida.
3. Controle: dar ordem aos dois lados, forçar ação (ajoelhar, deitar, recarregar, granada, pânico), ligar e desligar a IA (lado ou homem), mudar vida, moral, medo, munição e experiência.
4. Tiro: atirar onde clicar, ver o que atravessa, explosão com círculo de dano, mapa de perigo no chão.
5. Resultado: como cada um morreu (quem, arma, de onde, se estava no cover) e comparação com a nota anterior. Sem replay e sem placar duplo.
6. Props novos: cercas e sebes, trincheira e cratera, casas, tanque destruído.

"O que atravessa" depende da penetração por material, que ainda não existe na batalha: fazer junto com o item 4.

### Como funciona o editor (item 1)

- A cena é uma lista (`items`): prop, esquadrão ou tanque, com posição, direção e semente. Desfazer troca a lista; RESET monta a lista de novo, com os mesmos homens nos mesmos lugares.
- `sandbox_controller.gd` separa a aparência do prop (`prop_model`) da parte sólida (`prop_shape`). Prop novo = entrada nesses dois, em `PROP_CARDS` e em `PROP_INFO`.
- `main.gd`: `squad_spots` diz onde cada homem nasce; o fantasma e o esquadrão de verdade usam a mesma conta.
- WATCH transforma o cenário em cena editável. Diferença: no RESET, quem chegaria depois (cenário FLANKED) já aparece no campo.
- RESET não desfaz crateras, manchas no chão nem casas quebradas da vila.
- Corrigido junto: tanque colocado com o jogo pausado criava cover fantasma no centro do mapa; carcaça removida deixava o chão bloqueado.
- A caixa sólida do tanque tem o tamanho real, mas o desenho usa 78% dele: a bala pode parar um pouco antes da lataria. Ainda não corrigido.

## Espiar e voltar (pronto)

- `soldier.gd`: `_measure_cover` mede a altura da cobertura na direção da ameaça; o homem se abaixa até sumir atrás dela, `_begin_peek` sobe só até o cano passar da borda, atira uma vez (ou uma rajada) e `_end_peek` desce. Fogo por perto faz descer antes; supressão e pouca experiência alongam o tempo escondido.
- Enquanto espia, `add_suppression` não desconta a cobertura.
- `cover_map.gd`, `has_view`: entre pontos parecidos, ganha o que dá linha de tiro. Protegido e sem alvo por 7 s: procura outro ponto perto.
- Medição (vivos no fim; antes = 3 rodadas de 25 s, depois = 4 de 15 s, então a comparação entre colunas é só aproximada):

| Cenário | Antes | Depois |
|---|---|---|
| open | 44% | 58% |
| sandbags | 44% | 79% |
| crates | 50% | 79% |
| wall_mg | 72% | 83% |
| trench | 61% | 75% |
| corner | 78% | 79% |
| advance | 86% | 88% |
| window | 83% | 75% |
| flank | 6% | 50% |

- Ainda fraco: na janela ninguém acerta quase nada (4% de baixas no inimigo).

## Animações: decisões do usuário (22/dez/2026)

Pedido: jogo muito rico em animação capturada, para vários cenários, o mais fluido possível. Entregar tudo junto, no fim.

- Origem: biblioteca de mocap para o comum, Flow para o que é só nosso. O usuário não vai gravar a si mesmo. Os 51 vídeos saíram do Google Flow e viraram 3D no ComfyUI do PC dele; pode trocar por caminho melhor.
- Estilo: realista pesado (cansado, com peso, demora um pouco para virar e levantar).
- Sinais do líder: parar e abaixar, avançar e reunir, apontar inimigo, abrir e flanquear. O grupo inteiro obedece junto.
- Espiar: só a cabeça por cima, só a cabeça de lado, espiada rápida sob fogo, capacete de isca. Espiar vale no jogo: escondido não enxerga, espiando enxerga com pequeno risco.
- Recarga: fuzil, submetralhadora, metralhadora em dupla, versões deitado e atrás de cover.
- Ferimentos: reação por parte do corpo, várias mortes capturadas que terminam em física, caído se arrastando, atordoado por explosão.
- Duplas: socorro completo, arrastar e carregar, tapa no ombro, ajudar a pular.
- Emoção: medo no cover, cansaço, veterano e novato, rendição e fuga.
- Terreno: pular e escalar, trincheira, mergulhar no cover, portas e casas.
- Armas: granadas, tiro às cegas, caçar tanque, tripulação.
- Descanso: vigiar, cuidar das coisas, conversar, clima.
- Tanques: hoje o comandante fora da escotilha faz parte do modelo. Rever todos: tirar do modelo e usar um tripulante animado.

## Animações: como funciona

- `scripts/units/soldier_acts.gd`: tabela do que um soldado pode fazer além de andar e atirar. Para cada movimento: corpo todo, da cintura para cima ou só o braço esquerdo; onde fica a arma; que objeto tem na mão; em que momento o objeto sai.
- `soldier.gd`: `do_act(nome, segundos)` começa um movimento. `_act_pose` escolhe o que combina com o estado (ferido, atordoado, recarregando, espiando, preso no cover). `BUSY` são os que impedem de atirar e andar.
- `soldier_model.gd`: `_clip_layer` toca os de corpo todo, `_act_layer` sobrepõe os de braço e cintura, `_place_gun` põe a arma, `fall` entrega o corpo à física.
- `main.gd`: `signal_group` faz o líder sinalizar; `after_signal` solta a ordem 0,45 s depois, para todos juntos. Líder sob fogo ou grupo com menos de 3: a ordem sai na hora.
- Ver um movimento: Modo Dev, bloco ANIMATION; ou `G --path . -s tools/act_gallery.gd -- saida.png peek_over,hunker 60`.

### O passo move o soldado (23/dez/2026)

Pedido do usuário: "o personagem acompanhar a animação". Respostas: animação manda 100%, arrancar e parar bem pesado, curva depende do ângulo, e sair do cover pra atirar era o pior ponto.

- Cada ciclo de marcha em `anim_moves.json` guarda `adv` (quanto o corpo avança em cada quadro da captura) e `con` (qual pé está no chão). `soldier._gait_step` é dono da fase e anda exatamente esse tanto. Não existe mais velocidade "solta": pra mudar a velocidade, troque a captura ou `GAIT_RATE` em `soldier_move_config.gd`.
- Velocidades: caminhada tática 1,00, trote 2,25, corrida 2,90, agachado 0,68, rastejar 0,38 m/s desde 30/12/2026, com cadência ~15% maior: homem pequeno pisa mais rápido, e no ritmo antigo parecia câmera lenta (o trote era 2,75 e a corrida 4,25, impossíveis pro tamanho das pernas).
- `soldier_model._feet`: pé apoiado fica travado no chão; parado, o corpo que gira ou se desloca dá passos.
- Curva: até 70° faz a curva correndo; acima disso freia, gira pisando e arranca.
- Cover baixo: sobe em ~0,55 s com a arma baixa, leva ao ombro, atira, olha o resultado e desce. Quina: passo pro lado e volta mais rápida (`LEAN_*`). Só 70% do deslocamento conta pro corpo que pode ser atingido (`LEAN_BODY`); o desenho sai um pouco mais pra arma não entrar na parede.
- Notas em 23/dez/2026 (8 rodadas de 15 s; nota / vivos): quina 64 / 70%, janela 67 / 87%, trincheira 72 / 75%, sacos 66 / 64%. Flanco (medido um pouco antes do último ajuste): 48 / 41%.
- **Freada e meia-volta capturadas (23/dez/2026):** `ONCE` em `tools/retarget_clips.py` gera `stop` (CMU 16_08), `turn` (CMU 91_26) e os espelhos `_m`.
  - Freada: `Soldier._brake` começa quando o que falta andar cabe no clipe (0,8 a 1,15 do tamanho) e o pé certo está na frente; o último passo cai no ponto. Só em pé, correndo, sem ferimento na perna.
  - Meia-volta: `_about_turn`, para mais de 120° parado; leva 1,2 s e nunca volta atrás. Entre 70° e 120° continua o giro antigo, com passos.
  - Medido com a câmera vendo todos: 30 freadas e 24 meias-voltas; a sola escorrega ~9 cm por freada e 2 cm por meia-volta. Fora da tela o modelo atualiza a cada 8 quadros, então medir sem câmera dá número falso.
- **Soldado contra a luz (23/dez/2026):** `BodyMesh.set_shadow_fill` acende de leve a própria cor da farda; `environment_controller.gd` liga a força ao sol (0,65 de dia, quase nada à noite). Só nos soldados, não no cenário nem nas armas.
- Falta: freada agachado e andando, e medir a duração de partidas inteiras.
- A batalha roda a 30 passos por segundo; até 40 m da câmera o corpo é desenhado entre os dois últimos (`_keep_picture`/`_process`).

### Espiar e enxergar

- Escondido atrás de cover e parado, o olho do soldado fica abaixo da borda: ele não enxerga por cima.
- De tempos em tempos põe a cabeça para fora (`look_t`): 1,3 a 2,1 s, ou 0,75 s sob fogo. Nesse tempo enxerga, e a cabeça pode ser atingida. Preso pelo fogo, não espia.
- Muro alto: espia pela lateral, se houver lateral livre.
- O lado inteiro lembra de um inimigo visto por 2,5 s (`SIGHT_MEMORY`), senão o duelo de espiar e atirar não funciona.

### Exposto, flanqueado e equilíbrio (23/dez/2026)

Regras novas em `soldier.gd`:

- `_open_to(threats)`: dos cinco inimigos conhecidos mais próximos, quais têm linha limpa até ele e contra quais o cover dele não serve. Com alguém nessa lista, a proteção do lugar vale zero: ele procura cover contra esses, ou mais longe deles, ou deita.
- `_keeps_low()`: sem nada na frente e com tiro perto (ou inimigo descoberto a menos de 90 m), atira no máximo de joelho, nunca de pé.
- MG e fuzil anticarro já deitados e com alvo não são tirados do lugar pelo grupo (`squad_commander._covering`).

Cenário "flanqueado", 45 s: 16% vivos antes (120 rodadas), 24% depois (160 rodadas). Ganho pequeno: seis homens contra nove com MG continuam perdendo. Nos outros cenários (40 rodadas) a diferença ficou dentro do ruído, de -7 a +8 pontos. Com 40 rodadas o mesmo código deu 18% e 27%: **para decidir regra, use 80 ou mais**.

Testado e descartado: deitar sempre que descoberto. Piorou os seis cenários medidos com ela.

Equilíbrio, IA contra IA:

| Mapa | Teste | Resultado |
|---|---|---|
| `ukr_village` (espelhado), só infantaria, 6 sementes | baixas causadas, alemão x soviético | 42 x 45 |
| O mesmo, com os esquadrões trocados | baixas causadas, esquadrão alemão x soviético | 42 x 56 |
| `eastern_sector_1941`, captura, ~14 min, 3 sementes | pontos restantes, alemão x soviético | 500 x 468, 453 x 459, 447 x 432 (nenhuma terminou) |
| `village300`, só infantaria, 8 sementes | vitórias | 7 x 0 (e 5 x 1 com os esquadrões trocados: é o lado oeste do mapa) |
| `village300`, 2 tanques contra 4, 8 sementes | vitórias | 0 x 7 |

Nenhuma arma nem lista de tanques foi alterada. No `village300`, um tanque a mais ou a menos vira o resultado inteiro. `--swap-squads` dá a cada lado o esquadrão do outro, para separar arma de terreno.

Tanque (`tank.gd`): ele mandava a si mesmo avançar para ter tiro limpo e parava meio segundo depois, ficando atrás da crista a batalha toda. Agora vai até o ponto com linha de tiro (`_clear_spot`) e desiste por 15 s de um alvo inalcançável.

Linha de frente (`frontline_overlay.gd`, retirada em 31/dez/2026 a pedido do usuário): recalculava um mapa de 128 x 128 em GDScript a cada quadro, mesmo invisível. Agora só calcula com a câmera longe (85 m ou mais), 2 vezes por segundo, em 64 x 64. De perto o jogo foi de ~50 para ~229 fps no PC de desenvolvimento (RTX 4050).

### A morte (23/dez/2026)

Pedido do usuário: "deixar ela de maneira fria, como se fosse a vida real e natural". Respostas: apaga e desaba; mais mortes na hora; o corpo assenta e a arma cai de verdade; explosão com empurrão realista.

- Só física, sem queda capturada. Os clipes `fall_*` continuam no JSON, mas a morte não usa mais.
- `ragdoll.gd` roda no tamanho do boneco (0,56), a 90 passos/s. As pernas cedem em `give` segundos; braços e cabeça caem na hora. Depois de `landed` o corpo só perde energia. Junta tem limite, membro não atravessa o tronco, e parede ou degrau seguram (`block`).
- `soldier_model.fall`: o modelo vira `top_level` e parte da pose que está na tela (`_rd_fix` guarda a diferença), para não haver salto. Zera `_acc_dt`: o tempo guardado pela economia de longe não pode cair dentro da queda.
- Ferido: `on_settled` leva o soldado para onde o corpo parou, virado como ele caiu, antes de retomar os movimentos.
- `dropped_gun.gd`: a arma que cai. O ferido a recolhe quando volta a segurar a arma.
- Chance de matar na hora: `FATAL_TORSO`, `FATAL_LIMB`, `FATAL_BLAST` em `soldier.gd`. Em 3 batalhas (village300, ~110 s): de 50% para 79% das baixas.
- Medido: o salto no primeiro instante era de 4 a 31 m/s (39 ao retomar o corpo); em 205 quedas sorteadas em 3 mapas, nenhuma junta passou de 5,1 m/s e nenhum corpo parou com membro no ar.
- Junto: o soldado perto da câmera era desenhado no tamanho 1,0 em vez de 0,56 (`_home` corrige).

### Cavar posição (23/dez/2026)

Escolha do usuário no questionário de mecânicas novas. `scripts/world/foxholes.gd` (`battle.foxholes`) cuida dos buracos; `soldier.gd` (`order_dig`, `_update_dig`, `stop_digging`) cuida de quem cava.

- **Por que não usa o terreno:** a malha do chão tem 1 a 3 m, grande demais para um buraco de um homem. Cada buraco é uma malha própria. O shader do chão abre a cova consultando `pit_map` (o custo não depende de quantos buracos há) e `terrain.height_at()` soma `Foxholes.shape()`. `base_at()` dá o chão sem buracos.
- **Medidas:** fundo a 0,30 m e monte de terra de 0,44 m na frente, 0,35 m dos lados e 0,12 m atrás. O monte é sólido, então o mapa de cobertura, o tiro e a visão funcionam como em qualquer muro.
- **Tempo:** `SECS` = 45 s por homem, uma pazada a cada 2,5 s. O colisor é refeito a cada 25%.
- **Quando para:** inimigo a menos de 90 m, supressão, recarga, granada. Volta sozinho. Ordem de andar cancela.
- **Dentro do buraco pronto ninguém deita** (o corpo atravessaria a parede): senta abaixo da borda. A metralhadora apoia no monte.
- **Some:** obus em cima (`blast`) e tanque passando (`crush`).
- **IA:** `squad_commander._hold_flag` manda cavar quem está na bandeira sem cobertura e sem inimigo a menos de 60 m; um em cada três fica de guarda por 25 s.
- **Animação:** o corpo ajoelhado vem da captura `tube_load`; tronco, braços e pá são feitos em código (`SoldierModel.SPADE`), porque não temos captura de alguém cavando.

Medição (6 x 6 a 42 m, 60 s, 80 batalhas por cenário): sobrevivem 81% entrincheirados e 42% em campo aberto. Sacos de areia deram 73%, medidos antes do conserto abaixo. Com o buraco pela metade foram 85%, mas em só 16 batalhas. Cenários `foxhole` e `scrape` no Modo Dev.

Consertos que vieram junto: `cover_map.rebuild_area` apagava os pontos de cobertura dos cantos e não os refazia (acontecia perto de toda cratera); dois pedidos próximos de recálculo perdiam parte da área; limpar a grama varria o mapa inteiro (208 ms no Setor Leste, agora ~3,5 ms com o resto da primeira pazada).

### Incluir um movimento novo

1. Vídeo em mp4, de corpo inteiro, câmera parada. Ligar o ComfyUI e rodar `python tools/video_to_mocap.py PASTA` (uns 30 s por vídeo de 6 s na RTX 4050).
2. Pôr em `ACTS` no `tools/retarget_clips.py` o trecho (primeiro e último quadro) e rodar o script. Ele grava `data/anim_moves.json`.
3. Pôr o nome em `soldier_acts.gd` e conferir na galeria.

### Origem e licença

- Os movimentos com nome em inglês comum vêm de vídeos gerados pelo usuário no Google Flow e capturados no PC dele com SAM 3D Body.
- Caminhada, trote e corrida: CMU 35_01, 35_17 e 09_01 (conversão em github.com/sfd158/cmu-mocap). Os `.bvh` ficam em `assets/animations/cmu_raw/`, fora do git.
- Os que têm código `NN_NN` vêm do CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu), na conversão BVH de Bruce Hahne. Uso livre, inclusive comercial; pede-se o crédito: "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."
- Homem parado (`wait_a` a `wait_h`): CMU 40_10, 40_11, 18_08, 56_02 e 80_28, com o deslocamento do quadril. O jogo só sorteia `wait_c`, `wait_f`, `wait_g` e `wait_h`; as outras juntam os pés e balançam o quadril.
- Os arquivos brutos ficam só no PC (`assets/animations/sam3d_raw` e `cmu_raw`, fora do git). O jogo usa apenas os JSON de `data/`.
