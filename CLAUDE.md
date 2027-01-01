# Ostfront: notas para o Claude

Jogo de estratégia tática em tempo real (RTS) da Segunda Guerra, Frente Oriental, Alemanha × URSS no verão de 1941. Feito em **Godot 4.3**, GDScript. Começou low-poly e todo em código; hoje é uma maquete realista, com soldados de IA (TRELLIS 2) e animação capturada.

Regra de origem dos assets (dez/2026):
- Modelos saem de **scripts nossos no Blender** (`tools/blender/`) ou de código GDScript.
- Exceções combinadas: soldados e alguns props vêm de IA de imagem→3D (**TRELLIS 2**), no lugar do antigo corpo MakeHuman CC0. Terreno e vegetação podem usar assets licenciados (CC0 ou de uso livre), sempre com a licença conferida.
- Nada de Men of War, Gates of Hell ou Defilade, nem convertido nem "inspirado de perto". Imagem de entrada para IA de 3D também não pode vir desses jogos.
- Som é gravação real com licença livre conferida e crédito em `docs/FIELD_AUDIO.md`; nada de som sintetizado (pedido do usuário, 29/12/2026). Isso vale para as falas: **nada de voz gerada por IA** (ele recusou ElevenLabs, "sem graça", e Chatterbox, "muito ruins", em 30/12/2026). Músicas do menu, exceção: `tools/compose_songs.py` (marchas) e `tools/compose_laments.py` (Elegy, Lacrimosa, Chorus; o coro sai de `tools/choir.py`, cantores do VocalSet, CC BY 4.0).

Inspirações: **Defilade**, **Call to Arms: Gates of Hell** e **Men of War**.
- Pode copiar mecânicas e sensação.
- Não pode copiar arte, modelos, animações, nome ou fases de nenhum deles.

O README.md (em português) descreve o jogo para o jogador: controles, mecânicas, limitações e flags de teste.

## Sobre o usuário e como trabalhar

- Gustavo Henrique Rodrigues Santana é o criador de Ostfront.
- Conversa em PT-BR, leve, informal, de amigo, com gírias e memes quando couber.
  - Explicar o raciocínio, sem enrolação.
  - Ser honesto sobre o que não foi verificado. Não concordar só pra agradar.
- Quando ele diz "só vai" ou vai dormir ou trabalhar, trabalhar de forma autônoma, sem ficar perguntando.
- Gosta de questionários com opções (AskUserQuestion) quando pede "me faça perguntas".
- **Entregas:**
  - Ao fim de cada marco, exportar o .exe em `build/` e mandar prints + relatório em PT-BR com ressalvas honestas: o que ficou fraco, o que não foi testado.
  - **GitHub 100% atualizado, menos a build** (pedido de 23/dez/2026): código, dados, README e notas sobem sempre; o .exe fica só no PC dele, nunca no GitHub.
  - Para a fatia de animação, ele escolheu **uma entrega só, no fim**.
- **Commits:**
  - Dar push em `origin master` a cada mudança (regra do `AGENTS.md`, mais nova).
  - Mensagem em inglês, sem identificador de modelo e sem linha Co-Authored-By.
  - O git não está no PATH: `$env:Path += ";C:\Program Files\Git\cmd"; git commit ...`
- **Acompanhamento:** ele costuma seguir pelo celular (Remote Control). Mande prints com SendUserFile e dê notícias curtas. Arquivo acima de ~30 MB não chega no celular.

## Em andamento (22/dez/2026): cover, animação e Modo Dev

Decisões, medições e ordem de construção em `docs/sistemas/COVER_ANIMACAO.md`. Ler antes de mexer em cover, tiro ou animação.

- Animações capturadas: `tools/video_to_mocap.py` (vídeo → captura, precisa do ComfyUI ligado), `tools/retarget_clips.py` (captura → `data/anim_moves.json`), `scripts/units/soldier_acts.gd` (o que cada movimento faz). Conferir com `tools/act_gallery.gd`.
- **O passo move o soldado:** a velocidade sai da captura (`adv` no `anim_moves.json`), não de uma constante solta. Ver "O passo move o soldado" no documento.
- Soldado escondido no cover não enxerga por cima; ele espia de tempos em tempos.
- Ordem do jogador para 3 ou mais soldados sai 0,45 s depois do sinal do líder (`after_signal`).
- O comandante do tanque é um `SoldierModel` em `tank_model.gd`, não faz parte do modelo do tanque.

## Onde paramos (23/dez/2026) e próximos passos

Último marco: a morte refeita só com física (ver "A morte" em `docs/sistemas/COVER_ANIMACAO.md`). Antes dele, `a7f336d`: o passo capturado move o soldado; o usuário jogou e gostou. Falta ele jogar e avaliar a morte, a letalidade maior e o tamanho dos soldados de perto (era 1,0 por bug, voltou a 0,56).

- **Arsenal por data (31/dez/2026):** toda batalha tem data (`scripts/core/era.gd`); arma, tropa ou veículo novo precisa de `era` (e `until`/`before`) em `data/factions.json`. Fontes e pendências em `docs/sistemas/ARSENAL_DATAS.md`.
- **Rework dos uniformes (31/dez/2026, primeira parte feita, falta ele avaliar):** pedido dele: "tudo exatamente histórico". Insígnias por arma, patente e data saem de `Wardrobe.badge()` e da função `badge` no `UNIFORM_SHADER`; farda de cada veículo em `Wardrobe.VEHICLES`. Anos do arsenal em `docs/sistemas/ARSENAL_DATAS.md`. Fontes, erros atuais e lista em `docs/sistemas/UNIFORMES.md`; sem fonte lá, não entra.
- **Fardas e mangas (30/dez/2026, APROVADAS por ele) e cenas do menu (falta ele avaliar):** pedido dele: "muito mais skins", com respeito histórico, e mangas arregaçadas. Tudo em `scripts/units/wardrobe.gd` (a esquadra sorteia o depósito, o homem sorteia a farda) e `bare_arms.gd`; ver "Fardas e mangas" em `docs/sistemas/INVENTARIO.md`. Menu em `menu_crew.gd`: `TALK` (discussão no mapa, um relógio para os três), `_smoke` (cigarro dividido), `_verge` (quem parou na marcha), `man_tank` (tripulação; o assento é medido no casco por `MenuTraffic.seat`). Prints: some `--menu-clock=S`, `--menu-side=0|1`, `--menu-tank=ID`; `--menu-place` vai até 8.
- **Rosto, corpo parado e mãos (30/dez/2026, APROVADO por ele, "aprovado pra caralho"; ligado em todos):** escolhas dele: rosto mais escondido (sombra do capacete, fuligem, barba; **sem** gola ou cachecol), olhos que piscam e se mexem, peso no corpo, homens que reagem uns aos outros.
  - Corpo: `WAITS` em `tools/retarget_clips.py` (`--waits` grava só essas), `_wait`, `_breathe` e `_living_eyes` em `soldier_model.gd`; olhos (`EYES` por corpo) e sujeira no `UNIFORM_SHADER`.
  - Mãos: `tools/blender/hand_model.py` esculpe e pinta, `tools/hand_mesh.gd` grava `hands.res` (uma mão para todos os corpos; ossos 39 a 46 = terceira junta dos dedos). Dedos em `_hand_life` (`LOOSE`/`SHUT`), punho na bandoleira em `_gesture`/`_take_post` (`weapon_hold.gd`).
  - Postura: ele recusou a primeira versão por parecer afeminada. **Mão solta sempre fechada**, pulso firme, dedos juntos, pés afastados, quadril quieto (`_bearing` em `soldier_model.gd`); nada de mão no rosto, no quadril ou no peito.
- **Grande campanha nova (01/jan/2027, etapas 1 e 2 de 6 feitas, falta ele avaliar):** pedido dele: repaginada total, com linhas de frente no estilo Hearts of Iron e fases no estilo Steel Division. Decisões e etapas em `docs/sistemas/GRANDE_CAMPANHA.md`: ler antes de mexer no modo. Exércitos, ofensivas, cerco e alto comando em `scripts/core/front_command.gd`. O tabuleiro é `scripts/campaign/` (`campaign_theatre.gd` chão, luz, clima e setas; `campaign_tokens.gd` fichas, nomes, homens e tanques; `campaign_country.gd` alturas e províncias; `campaign_kit.gd` metal dos painéis) e as folhas continuam em `scripts/ui/operation.gd`. Relevo, rios, bosques e províncias saem de `tools/campaign_relief.py` (Python do ComfyUI, ~90 s; rode depois do `campaign_map.py`, porque marca as baías como água no `campaign_ground.json`), painéis e ícones de `tools/campaign_ui.py`. Enquanto a campanha está aberta o menu 3D dorme (`rest()` em `menu_diorama.gd`) e a paleta é a escura (`UiKit.set_paper(false)`).
- **Modo soldado (01/jan/2027, primeira versão feita, falta ele avaliar):** pedido dele: ser um homem só na grande campanha, em 3ª e 1ª pessoa, com a IA comandando o resto. Decisões, arquivos e testes em `docs/sistemas/MODO_SOLDADO.md`. No código, `battle.as_soldier`: quem mexer em ordem, aviso ou recurso do jogador confere se ele vale ali. Sem voz de IA, sem minimapa.
- **Cara do jogo (31/dez/2026, falta ele avaliar):** pedido dele: ícone no executável, tela de carregamento e "tudo para dar cara ao jogo". Logo escolhida por ele: o O com a **bússola inteira** (a seta vermelha sozinha "não fazia sentido"). Ícone, logo, abertura e ponteiro saem de `tools/brand.py`; artes do GitHub de `tools/promo_art.py`. Carregamento: autoload `Loading` (`scripts/ui/loading_screen.gd`); para trocar entre menu e batalha use sempre `Loading.travel()`, nunca `change_scene` direto. O `_ready` da batalha roda sem quadros, então `Loading.step(texto, fração)` pinta a janela na hora; as frações são tempo medido. Etapa nova e demorada no `main.gd` precisa de um `step` (e da fração em `MARKS`); laço de mais de 2 s chama `Loading.beat()`, senão o Windows diz "não está respondendo". Versão nova: `VERSION` em `main_menu.gd` e `config/version` no `project.godot`.
- **Luz que se mexe (31/dez/2026, APROVADA por ele em vídeo):** ele pediu "iluminação dinâmica" e escolheu o pacote completo. Tudo em `scripts/world/living_light.gd` (criado por `weather.gd`): sombra do fogo, do sinalizador e da explosão grande (`SHADED`: 0, 1 ou 3 fogos conforme a opção de sombras), sol andando em 25 min (`EnvironmentController.WAY` e `advance`; a hora vem de `battle.sim_time`), sombra de nuvem (`cloud_shade.gdshader`, uma passada na tela), farol de blecaute, lampião nas janelas (`lamp` no `house.gdshader`) e relâmpago com trovão gravado. Entardecer nunca vira noite de verdade: não mexa em `visibility` por causa disso. Cor nova que muda com a hora entra em `_shade()`, não em `apply_in_game()`. Veículo novo com farol: ponha em `tools/vehicle_lamps.py` e rode; ele mede na malha e para se não houver farol ali. Luz de fogo saturada deixa a terra cor de sangue: mantenha perto de (1.0, 0.68, 0.40).
- **Uma luz só (30/dez/2026, falta ele avaliar):** ele viu caminhão escuro ao lado de soldado claro. A luz da sombra (`fill`, emissão) de homens, equipamento, veículos, canhões e aviões sai de `BodyMesh.set_fill_light()`, uma parte da luz ambiente; quem monta a luz de uma cena chama essa função. Material novo com `fill`: `BodyMesh.add_filled()`. Nunca dê brilho próprio só a um deles.
- **Quepes, boina e capacete de tanquista (30/dez/2026, falta ele avaliar):** pedido dele: o alinhamento incomodava muito. Refeitos à mão e medidos em cada cabeça; ver a seção de mesmo nome em `docs/sistemas/INVENTARIO.md`.
- **Skirmish até 3x3 (30/dez/2026, falta ele avaliar):** pedido dele, no estilo Men of War (só a mecânica), com dificuldade por IA. Regras em `scripts/core/skirmish.gd` (herda de Capture; níveis em `LEVELS`, limites por comandante em `MEN`/`TANKS`), página em `scripts/ui/skirmish_page.gd`, lista na batalha em `commanders_panel.gd`. Cada unidade tem `cmdr`; no `main.gd`, `mine(u)` = do jogador, `ai_led(u)` = da IA: use os dois em vez de comparar só o time. Teste: `--mode=versus --seats=2x3:hard`. Acima de 80 homens (`crowded`), quem está longe ou fora da tela dá um passo a cada 2 ou 3 (`soldier._physics_process`).
- **Casas (31/dez/2026):** o visual das duas khatas foi aprovado ("Refazer as casas"); as três casas de tora, o celeiro e a igreja foram refeitos no mesmo nível, **falta ele avaliar**. Os 7 modelos saem de `tools/blender/props/houses.py` + `tools/house_textures.py` (`blender -b --factory-startup -P houses.py -- assets/models/houses NOME`), com `assets/shaders/house.gdshader` (o alfa do vértice diz o material). Todas têm interior e quebram, inclusive igreja (a torre desce no entulho com a cúpula em cima) e celeiro. As medidas ficam em `PLAN` de `house_room.gd` e têm de bater com o modelo: portas, janelas, `of` (clay/log/brick), `top`/`head` (alturas se não forem as de sempre), `ridge`, `spires`, `annex`, `bulk` (o que ocupa o chão: feno, caixotes; a igreja está fechada e serve de depósito do kolkhoz, como era comum nos anos 30). Destruição em `house_wreck.gd`: fura o próprio modelo pelo shader e refaz parede, colisão, cobertura e passagem; o material da casa precisa ter `void vertex() {`, `void fragment() {` e `ALBEDO = c * tint`. No mapa de inverno as casas ainda são só cenário (não entram em `NavGrid.rooms`).
- **Gritos, explosões e caminhões (30/dez/2026, falta ele avaliar):** ele achou as vozes "sem entonação", as explosões fracas e o andar tático torto. Gritos sem palavra são gravações CC0 tocadas por `sound.cry()` (`scream`, `moan`, `warcry`); as falas são só 22 gravações de gente (`assets/audio/voices/de/d`, `de/f`, `ru/d`), e `_resting` em `voice_callout_system.gd` faz a fala com poucas gravações descansar mais. Ele recusou gritos agudos ("femininos ou de anime"): confira a altura antes de pôr um grito novo (até ~290 Hz; o quarto número em `takes` engrossa). Explosão: camadas em `sound.explosion()`, terra na forma `ERUPT` do `volume_fx.gdshader`. SNEAK só abaixa com inimigo perto (`_stoops`).
- **Guerra mais sombria e suja (30/dez/2026, falta ele avaliar):** pedido dele: lama, fuligem e sangue nos homens, campo destruído, céu pesado e rastro humano. Ver "Rastro da guerra" em `docs/modelos/INVENTARIO_MAPA.md`.
- **IA de combate, portas dos veículos e corrida sob fogo (30/dez/2026, falta ele avaliar):** ver `docs/sistemas/IA_COMBATE.md` e "Dentro dos veículos" em `docs/sistemas/PEGADA_ARMAS.md`.
- **Corpos limpos, equipamento separado e inventário (25/dez/2026, falta ele avaliar):** ver `docs/sistemas/INVENTARIO.md`. Os 18 corpos do Modddif, com o equipamento fundido no pano, deram lugar a corpos só de uniforme (FLUX.2 klein + TRELLIS 2, `tools/bare_*.py`, `rig_bare_soldiers.py`, `body_paint.py`); cinto, bolsas, mochilas, capacetes e granadas são peças à parte (`gear.gd`, `gear.glb`, `data/gear_fit.json`). O que aparece no homem sai sempre de `Inventory.pieces()`: nunca pendure equipamento por outro caminho. As ferramentas dos corpos antigos (`rig_trellis2_soldiers.py`, `uniform_paint.py`, `soldier_paint.py`, `soldier_weights.py` como comando) não servem para estes.
- **Textura e passo refinados (26/dez/2026, falta ele avaliar):** pedido dele: textura e animação "perfeitinhas". Textura em `tools/body_paint.py` (rosto só pela foto da frente; pano sem mancha de luz), barra da calça em `raise_legs`, chapéus e alças em `tools/gear_fit.py`; ver "Acabamento" em `docs/sistemas/INVENTARIO.md`. Passo, inércia da arma e bandoleira: "Peso no movimento" em `docs/sistemas/PEGADA_ARMAS.md`. Mudou corpo? Refaça também os retratos (`tools/unit_faces.gd`).
- **Corridas variadas e pescoço limpo (26/dez/2026, falta ele avaliar):** pedido dele. Variantes de passo `run:b` etc. (compare com `ClipLibrary.kind()`), jeito de cada um, mão no capacete, olhada, tropeço: "Cada um corre do seu jeito" em `docs/sistemas/PEGADA_ARMAS.md`. Pescoço, nuca e queixo: `tidy_head` e `settle_collar` em `tools/body_paint.py`.
- **Pano, couro e lona com cara de front (26/dez/2026, falta ele avaliar):** pedido dele, com 9 fotos de referência só como alvo de acabamento (nunca entram na geração). Fotos do pano em `tools/cloth_paint.py`, desgaste em `worn()` no `body_paint.py`, correias, fivelas e peças em `tools/kit_atlas.py`. Ver "Pano, couro e lona" em `docs/sistemas/INVENTARIO.md`.
- **Rostos novos, capacetes e texturas (26/dez/2026, falta ele avaliar):** pedidos dele: capacete "certinho na cabeça" e rework dos rostos ("4 olhos"). Rosto gerado em cima do relevo da própria cabeça: `tools/face_paint.py` (nunca cole foto de rosto de frente numa cabeça). Ele **não quer rosto hiper-realista** (vale da estranheza): simples, com cara de jogo, sem deformação; o acabamento é `plain()` + `new_face()`. Capacetes à mão em `kit_handmade.py` (`steel_hat`), ajuste em `gear_fit.py`. Ver "Rostos" e "Capacetes" em `docs/sistemas/INVENTARIO.md`. Trigo e horta: `tools/foliage_cards.py`.
- **(Substituídos pelos corpos limpos acima)** **Soldados do Modddif (25/dez/2026):** os 18 corpos de hoje foram gerados por ele no Modddif e integrados com o GPT (`docs/MODDDIF_SOLDIERS.md`); a linha seguinte descreve os anteriores. **Não rode `rig_trellis2_soldiers.py` nem `uniform_paint.py` em cima deles:** apagam a arte nova. Pesos de cabeça, pescoço e ombro: `python tools/soldier_weights.py nome` uma vez em cada `.glb` novo (e no `_lod1`), depois `--import`. Pintura (costas trocadas, capacete e nuca borrados, braçadeira torta, textura esticada) consertada por `tools/soldier_paint.py` (usar o Python do ComfyUI; recebe a pasta com os `.glb` do Modddif): rode **uma vez** num corpo novo, depois `--import`. As vistas que ele pinta são as fichas de `assets/refs/soldiers/` ajustadas ao modelo, em `raw/views/` (fora do Git).
- **Torniquete e faixa branca (feito, 25/dez/2026, falta ele avaliar):** pedido dele: ferido num braço ou perna, o soldado amarra a própria ferida e a faixa fica. Regra em `soldier.gd` (`open_wounds`, `_tend_wound`, `_update_tying`), gesto calculado em `soldier_model.gd` (`tie_hand`) sobre o clipe `sit_cover`, faixa no shader (`bands`, `chest_band`; declarar igual em `UNIFORM_SHADER` e `KIT_SHADER`). O alfa da cor do vértice diz se o ponto é braço. Se afrouxar ou apertar a regra, conte "ties a tourniquet" em batalhas de captura (hoje: 2 a 12 em 8 min).
- **Histórias, balão de vidro e ícones (feito, 25/dez/2026, falta ele avaliar):** histórias e falas sobre o que acabou de acontecer em `tools/soldier_stories.txt` (`>` conta, `<` escuta; depois `python tools/soldier_chats.py`), regras em `soldier_chat.gd` (`_pick`, `_fits`, `_resume`), emblemas em `tools/chat_emblems.py`. Ícones: `scripts/ui/unit_icon.gd`, tirados dos modelos por `tools/unit_icons.gd` + `tools/unit_icons.py` (rode de novo se mudar a forma de um tanque ou arma). Teste: `--test-chat` imprime as falas (só com janela e câmera perto).
- **Velocidade dos tanques (25/dez/2026, falta ele avaliar):** pedido dele: velocidades reais. `speed_field`/`speed_road` são reais (m/s) e `tank.gd` multiplica por `WorldMetrics.VEHICLE_SCALE`, porque o mundo é maquete; `kmh()` devolve a real. Campo: `FIELD_KMH` em `tools/tank_data.py`. Estrada: 60% da máxima (`ROAD_MARCH`), a máxima só dirigindo à mão. `tank.speed` é em metros do mundo, não compare com km/h.
- **Caminho da ordem (25/dez/2026):** ele recusou setas, linha reta e pegadas grandes; ficou com pegadas **pequenas e discretas** (`scripts/ui/march_trail.gd`, desenhadas no shader). Para veículo, **pontinhos brancos** até onde ele vai parar (31/dez/2026): nada de linhas de esteira na rota. O sulco que a esteira deixa no chão é outra coisa e continua contínuo.
- **Cartões das unidades (25/dez/2026, falta ele avaliar):** retrato do soldado por tipo de grupo, `tools/unit_faces.gd` → `assets/ui/unit_icons/face_*.png` (rode de novo se os corpos mudarem).
  - **Veículos, canhões e aviões (31/dez/2026):** cartão pintado sombrio, igual ao dos soldados; nada de foto crua do modelo 3D. `tools/unit_portraits.gd` fotografa o modelo do jogo em `raw/cards/` e `tools/card_paint.py` pinta por cima no ComfyUI → `assets/ui/unit_portraits/*.jpg`. Modelo novo = rodar os dois só para ele. Não dê um cartão antigo como referência de estilo: o tanque dele vaza para o desenho.
- **Modo seguir (feito, 25/dez/2026, falta ele avaliar):** pedido dele. `scripts/ui/follow_view.gd` (quem é seguido, faixa no topo, Tab, morte) e `start_follow` em `scripts/camera_rig.gd` (distância, ângulo e altura em `FOLLOW`). É a única vista baixa fora do Modo Dev e do tanque dirigido; pôr `follow = null` devolve o zoom de antes.
- **Soldados refeitos (24/dez/2026, falta ele avaliar):** pedido dele: remodelagem MUITO grande, "cara de outro jogo". São 11 corpos (fuzileiros com sufixo `_b` = segundo rosto, sorteado por homem). Ordem: `tools/soldier_heads.py` (ComfyUI; corpo inteiro em 1536, já com rosto bom; `--missing` faz só o que falta; `--heads` gera a cabeça à parte, só para quem estiver em `GRAFT`, hoje ninguém) → `tools/blender/rig_trellis2_soldiers.py -- --only=nome` (`soldier_shell.py` preenche o corpo por dentro se a malha vazar, fecha e corta a textura em poucas peças grandes) → `python tools/uniform_paint.py` (cor de época em `CLOTH`, escreve `_col/_mask/_nrm/_aux.webp`; aux = sombra das dobras, brilho, couro/aço) → `--import`. O `.glb` do jogo vai sem imagem; a versão com imagem fica em `raw/rigged/` (fora do Git). O `.glb` também vai **sem cor por vértice**: o jogo guarda ali a posição no corpo, e com cor pronta a lama cobre o homem inteiro. Shader em `body_mesh.gd` (`UNIFORM_SHADER`), equipamento sorteado em `field_kit.gd` (já não existe). O Modddif que ele sugeriu proíbe robô nos termos: só entra se ele gerar e mandar o `.glb`.
- **Fantasma da ordem (24/dez/2026, falta ele avaliar):** `scripts/ui/move_ghosts.gd`; o lugar de cada um sai de `plan_move()` no `main.gd`, e a ordem usa **o mesmo** plano. Mudou onde o soldado para? Mude em `plan_move`, senão o fantasma mente.
- **Marcha da IA (24/dez/2026):** longe do inimigo os grupos trotam juntos (`_march` em `squad_commander.gd`); lances só no trecho final. Antes ninguém brigava nos primeiros 8 minutos da captura.
- **Rio e ponte (24/dez/2026, falta ele avaliar):** ponte em `bridge_builder.gd`, água em `water_body.gd`, margens em `river_system.gd` (`_bay`).
- **Um mapa só (24/dez/2026):** ele mandou apagar todos os outros mapas; só existe o `eastern_sector_1941` (mais o campo vazio do Sandbox e o gerador). O próximo será o de **inverno**. Onde este arquivo cita `village300`, `valley500`, `ukr_village`, `by_forest`, `river_crossing`, `small_town` ou `eastern_region`, é histórico: não existem mais (estão no Git, commit `3ffc4d1`). `ukr_build.gd` ficou porque a igreja e os poços do mapa atual saem dele.
- **Geração do mapa (feito, 24/dez/2026, falta ele avaliar):** escolhas dele: vila-rua real, avanço rápido de 1941 (quase sem trincheira), props no Blender + modelos livres (pedir ok com a lista antes de baixar; até agora nada foi baixado), tudo gerado com regras. Como funciona: `docs/modelos/INVENTARIO_MAPA.md`. Regra: nada no mapa sem motivo para estar ali. Mudou uma regra? Rode `tools/map_audit.gd` em 30+ sementes.
- **Hastear bandeira (feito, 24/dez/2026, falta ele avaliar):** pedido dele: ficar na zona não captura mais; um soldado mandado de propósito sobe a bandeira na corda, dois sobem mais rápido. Regra e tempos em `capture.gd` (`HOIST`, `TWO_MEN`, `LOWER`, `send`, `haul`, `_man_ropes` = IA); o soldado em `soldier.gd` (`take_flag`, `_update_flag`); ordem em `main.gd` (`order_flag`, `flag_under`, tecla K). O gesto é calculado (`haul_hand` em `soldier_model.gd`), com as mãos presas ao avanço da corda. `present` só diz quem está no círculo.
- **Campo e vegetação (feito, 24/dez/2026, falta ele avaliar):** escolhas dele: trigo denso e variado, trigo abre e amassa + contorno só nos selecionados, desempenho equilibrado. `scripts/world/crop_map.gd` (onde há trigo, direção das fileiras e mapa do que foi pisado; o GLSL dele é usado pelo trigo **e** pelo chão, mude nos dois ao mesmo tempo), `grass_field.gd` (trigo e capim), `organic_trees.gd` (`_grow`, `_grow_spruce`; `single()` para árvore destrutível), `scenery.gd` `_verges`, contorno em `soldier_model.gd` `set_outline`. Cartas das folhas: `tools/foliage_cards.py`, com mipmaps ligados e bias negativo no shader (sem o bias a folha vira placa sólida).
- **Interface e controles da batalha (feito, 24/dez/2026, falta ele avaliar):** escolhas dele: barra fina embaixo, detalhes e ordens só com seleção, reforços fechados (B), ícone na cabeça só quando importa, um clique = grupo, dois = soldado, UI em inglês. `scripts/ui/command_bar.gd` (faixa, dados da seleção e botões; a lista de ordens é `ORDERS`), `scripts/ui/order_cursor.gd` (ponteiro por alvo, destino de cada um, linhas de tiro), `soldier_head_tags.gd` (`trouble()`), `diorama_hud.gd` (topo, cartas, bandeiras clicáveis). No `main.gd`: `give_order`/`armed_order` (ordem na mão até o clique), `ORDER_HOW`, `move_order` (movimento normal zera o modo). ASSAULT = lances (`_my_bound` no soldier). Câmera: `glide_to` para deslizar; atribuir `position` pula.
- **Modos e velocidade (feito, 24/dez/2026, falta ele avaliar):** lista em `scripts/data/battle_modes.gd`, regras em `scripts/core/operation.gd` (Operation herda de Platoon e de Capture; é `battle.capture` e `battle.platoon` ao mesmo tempo). `tools/mode_check.gd` joga um modo até o fim com IA. Velocidade: `battle.set_speed` (até 2x o passo da simulação é o mesmo; no 4x dobra). Botões do HUD não podem ter foco, senão o ESPAÇO aperta o último clicado.
- **Grande campanha em tempo real, com mapa de verdade (25/dez/2026, falta ele avaliar):** pedidos dele: mapa real da época (ferrovias, estradas, florestas) que afete a marcha e a batalha; tempo real com pausa; ordens melhores, batalhas que pesam, logística, inimigo e eventos. Fica no branch `prototype/eastern-front`. Ver `docs/EASTERN_FRONT.md`.
  - Mapa: `tools/campaign_map.py` (Python do ComfyUI) junta 4 folhas de 1944 e lê delas o terreno (`data/campaign_ground.json`, `campaign_roads.json`). Edite o script, não a imagem; depois `--import`, senão o jogo mostra o mapa velho. Escaneados em `raw/maps44/` (fora do Git, origem em `docs/CREDITS.md`). HILDA+ é CC BY 4.0: o crédito é obrigatório.
  - Regras em `scripts/core/front_model.gd` (`step()` = 1 hora, `LINE_UP`, `EDGE` = equilíbrio, `KM`), tabuleiro em `scripts/campaign/`, folhas em `operation.gd` (de `ui`). Teste: `scripts/qa/front_smoke.gd` ("ALL PASS"). O equilíbrio é muito sensível: 1 ou 2 pontos em `EDGE` viram o resultado; simule 6+ sementes de cada operação.
  - Batalha: `country()` descreve o lugar e vira `WorldPipeline.country`; vazio = mapa de sempre. O lugar da luta sai de `_spots`/`_thick_of_it` em `scripts/core/operation.gd`. Teste solto: `--country=woods:0.8,town:2`.
  - Folhas que abrem sobre os homens: `show_through` em `organic_trees.gd`, chamado por `_look_through_leaves` no `main.gd`.
  - Falta: prédios de cidade (só há casas de madeira e barro) e tanques próprios de 1944.
- **Bandeiras (decisão dele, 24/dez/2026):** símbolos reais da época. Alemanha: bandeira nacional de 1935-45 com a suástica, só como contexto histórico, com troca pela Balkenkreuz em Opções / Game (`german_flag`). URSS: a de 1936, 1:2. Nunca a tricolor do Império. Desenho em `tools/flags.py` (edite o script, não a imagem); textura e proporção em `FlagTextureProvider`. Se for publicar ou vender, rever a lei de cada país.
- **Som refeito (24/dez/2026, falta ele avaliar):** trocado em 29/dez/2026 por gravações CC0 do Freesound (`tools/audio/field_cuts.py`); ver `assets/audio/README.md`. Ele achou o grilo de dia sem sentido: grilo não volta. Todo som ambiente precisa de lugar, hora e clima (`LIFE` em `ambience_controller.gd`). Ele liberou pesquisar sons na internet (licença conferida, e pedir antes de baixar).
- **Vozes e conversas (feito, 24/dez/2026, falta ele avaliar):** pedido dele: vozes sem sobrepor, resposta ao selecionar, gritos e respostas perto do combate, mais altas. `scripts/audio/voice_callout_system.gd` dá a palavra a um por vez (`man()` = soldado pede para gritar, `answer()` = resposta ao jogador). Falas: só gravações de gente. Balões de conversa: `scripts/ui/soldier_chat.gd`, textos em `tools/soldier_chats.txt` + `python tools/soldier_chats.py` (edite o txt, não o json; toda versão de uma fala precisa casar com todas as outras do assunto).
- **Pelotão, casas e props (feito, 24/dez/2026, falta ele avaliar):**
  - `scripts/core/platoon.gd` (pontos, posicionamento, reserva, compras da IA), `scripts/ui/army_picker.gd` (escolha no menu). `battle.army()` devolve captura ou pelotão. Teste: `--roster=rifle:2,pz3:1`.
  - `scripts/world/structures/house_room.gd`: porta, janelas e sala das casas (medidas em `PLAN`). `NavGrid.rooms` faz o caminho passar pela porta; a sala fica fora da grade, com `CoverPoint.room` em cada janela. O modelo é cortado na altura do peito enquanto há gente dentro.
  - `set_dresser.gd`: cada prop tem um motivo para estar ali. Fora do mapa por parecerem fracos: tanques destruídos, ruínas soltas, bunker, barraca e porão. As casas de barro e de tora quebram desde 30/dez/2026 (`house_wreck.gd`); igreja e celeiro desde 31/dez/2026.
  - `fow_overlay.gd` pinta pela profundidade da tela, então morro não fura. A linha do front saiu a pedido dele (31/dez/2026): não volte com ela.
  - Fotos dos cartões: `tools/unit_thumbs.gd`. No menu, tanque é símbolo, não foto.
- **Mapa vivo e tanques (feito, 23/dez/2026, falta ele avaliar):** ver `docs/modelos/INVENTARIO_MAPA.md`. Props em `scripts/world/props/`, capim e trigo em `scripts/world/grass_field.gd`, acabamento dos tanques em `tools/blender/tank_finish.py` + `PAINT_SHADER`. Referências de tanque do Google Flow e modelos do Modddif dependem de o usuário mandar os arquivos (os termos do site proíbem automação). Confira o tanque **no mapa**, não só na galeria: a luz da batalha é bem mais escura.
- **Tanques lapidados (feito, 24/dez/2026, falta ele avaliar):** os 10 modelos refeitos: torres arredondadas, para-lamas acima da esteira, rodas próprias de cada tanque e textura assada. `tank_lib.run()` monta e chama `tank_finish.finish()`, que assa `<id>_col/_nrm/_orm.webp` ao lado do `.glb`; os quatro arquivos vão juntos para `assets/models/vehicles/`. `TANK_DRAFT=1` assa um rascunho em ~25 s, só para ver a forma.
- **Soldados:** os 9 modelos ativos são de IA (TRELLIS 2, `5f40a77`), nos dois lados. As seções sobre MakeHuman abaixo são histórico; não reativar (regra do `AGENTS.md`).
- **Exposto, flanco e equilíbrio (feito, 23/dez/2026, falta ele avaliar):** ver a seção de mesmo nome em `docs/sistemas/COVER_ANIMACAO.md`. Meça equilíbrio no `ukr_village` (espelhado) ou no mapa liberado, não no `village300`, que favorece o oeste.
- **Mapas:** a lista e o que está liberado ficam em `scripts/data/map_catalog.gd`. Hoje só `eastern_sector_1941` está liberado no Single Player.
- **Modo Dev:** itens 1 (editor) e 2 (ver os dois lados) prontos; faltam controle, teste de tiro, resultado por morte e props novos.
- **Cover, ainda por fazer:** penetração por material, controle híbrido com fantasmas, memória do perigo, câmera a 6 m.
- **Menu refeito de novo (25/dez/2026, falta ele avaliar):** ele achou "artificial"; escolheu manter a mesa de comando e "câmera viaja". Cada página é um lugar: `PLACES` em `menu_diorama.gd` (`go_to`). Os homens da mesa seguem `"desk"` em `menu_crew.gd` (batidas com inclinação, onde cada mão apoia, dedo que percorre o mapa, para quem olham); mãos em `_rest_hands` (`weapon_hold.gd`), quadril e olhar em `bend`/`eyes` (`soldier_model.gd`; mais de 0,8 rad de virada torce a gola). Objetos: `tools/blender/props/post_props.py`. Céu: `assets/shaders/menu_sky.gdshader`.
- **Menu sem trincheira: "A Coluna" (27/dez/2026, falta ele avaliar):** pedido dele: o público dos shorts criticou os homens na trincheira por parecer Defilade; quer algo **original**. A abertura é a companhia marchando sem fim numa estrada na crista (`scripts/ui/menu_column.gd`; alemães para a direita, soviéticos para a esquerda) e o posto virou uma parada na beira da estrada (carroça, lona, placa, mensageiro). A mesa de papéis ficou. **Não volte com trincheira redonda, anel de sacos, mastro com cabos ou trigo em volta**, no menu ou em arte de divulgação. `"reload_t"` parado é `-1.0`; com `0.0` o homem fica recarregando. Placa: `tools/sign_paint.py` (letras são pinceladas nossas; ele recusou fonte), depois `--import`. Homem do menu precisa de `go_on_stage()` (`soldier_model.gd`), senão anima 1 a cada 8 passos quando meio fora do quadro.
- **Músicas e seleção do menu (27/dez/2026, músicas aprovadas por ele: "Combinaram!"):** pedido dele: canções soviéticas e alemãs em clima **sombrio**, "marcha fúnebre". Já recusou peças calmas nossas ("não combinaram") e remix com batida eletrônica ("beat animado", "artificial"): **nada de bumbo/palma/chimbal eletrônico nem instrumento sintetizado nas canções.** Hoje: `tools/compose_songs.py`, seis canções de domínio público em tom menor, tocadas por instrumentos gravados (VSCO 2 CE, CC0, em `raw/vsco2/`, fora do Git). O número salvo 4 = todas; peças novas entram depois do 10. Fora: Katyusha, Tri tankista e Erika (ainda têm dono) e qualquer hino da SS. **Passar o mouse não faz som** (ele mandou tirar): `scripts/ui/menu_touch.gd` só anima o botão e toca um toque seco no clique; os papéis usam mola em `menu_table.gd`.
- **Efeitos volumétricos (25/dez/2026, falta ele avaliar):** pedido dele: sangue "névoa e poeira", explosão "realista de guerra", tanque destruído bem trabalhado. Tudo que é fumaça, poeira, fogo e névoa sai de `scripts/fx/vfx_manager.gd` (`cloud`, `carry`, `bit`, `throw`) com `assets/shaders/volume_fx.gdshader`; `fx.gd` só diz o que aconteceu. Ele reclamou de fogo em "círculos", de jato lateral sem origem (só a escotilha da torre solta fogo) e de tampa lisa sob a torre (hoje `open_well` em `tank_model.gd`). A torre voa em ~1/3 das explosões (`turret_fate` em `tank.gd`). Ruído: `tools/vfx_noise.py`.
- **Cabeça, rosto e fuga (31/dez/2026, falta ele avaliar):** pedido dele: rosto mais natural, cabeça menor, corrida variada de mãos vazias (médico) e recuo desesperado.
  - Cabeça: `HEAD_SIZE` em `soldier_model.gd` escala o osso e tudo que está nele. Hoje 0,95 x 0,965 x 0,94: o original ele achou grande, e 0,87 x 0,91 x 0,86 "pequenas demais"; não saia dessa faixa. Medida na cabeça = medida do modelo x `HEAD_SIZE` (veja `EYE` em `weapon_hold.gd`).
  - Rosto: `even_light` em `tools/body_paint.py` tira a luz da foto e iguala os dois lados. No shader, traço do olho mais fino que um pixel tem de ficar mais fraco, nunca mais grosso: de longe virava óculos escuros.
  - Corrida: `ARMS_FREE`, `ARMS_ROUT` e `_free_arms` em `soldier_model.gd`; `"rout"` na pose vem de `_runs_for_it()` em `soldier.gd`.
- **Corrida reta e som dos passos (31/dez/2026):** pedido dele: ninguém "corre todo torto". Tronco preso em `RUN_BACK` (`_straight_back`), pernas em `LEG_LINE` (`_feet`, `_true_boot`). A causa que faltava era o **modelo**: pernas abertas presas a ossos retos (14 cm no `de_rifleman`); `_true_legs` em `body_mesh.gd` traz a malha para cima do osso ao carregar. Ao conferir corrida, filmar por trás e **desenhar os ossos por cima**: o cálculo dizia reto e a imagem não. Som: ele rejeitou a primeira versão ("abafado, sem peso, não bate com o pé") e aprovou de ouvido a **amostra A**: `_boots` (todo passo dos 4 mais perto, inteiro, `NEAREST`), equipamento grave nos 2 mais perto, `_run_crowd` (gravação de um grupo, em laço). Não cortar o ataque do passo nem sortear quais passos tocam. Som novo: sempre mandar amostras antes de pôr no jogo.
  - As inclinações se somavam (clipe + `MANNERS` + medo + `suppressed` + freada). A última palavra é `_straight_back` com `RUN_BACK` em `soldier_model.gd`: gesto novo no tronco de quem anda ou corre em pé vem antes dela. Não volte com `sprint:c`, `limp:b`, `limp:bm` nem com jeito que balança ou torce os ombros.
  - Andando: `footstep()` em `scripts/fx/sound.gd` toca no máximo `FEET` passos por segundo, por mais homens que haja; acima de 1,5 m/s vale `_boots`. O metal do equipamento é agudo: raro e baixo, nunca junto de cada passo.
- **Mira, fumaça e tanque no caminho (31/dez/2026, falta ele avaliar):** pedidos dele depois do vídeo e jogando. O que importa para quem mexer:
  - Controle direto: o corpo desenhado (`pivot`) gira mais devagar que `facing`; o giro dos ombros (`_manual_twist`) sai do corpo desenhado e o tiro espera o cano chegar na mira (`_on_mark`, `barrel_off` em `soldier.gd`).
  - Fumaça não cega a menos de `SMOKE_NEAR` (7 m do mundo) em `smoke_blocks` (`main.gd`). Antes, inimigos passavam lado a lado sem reagir.
  - As rotas não conhecem veículos: `_round_hulls` em `soldier.gd` contorna o casco e empurra quem está dentro. Não vale para quem vai embarcar.
  - Sentar e levantar passam pelo joelho (`_between_seats` em `soldier_model.gd`, ato `get_up`).
  - Bala traçante: `assets/shaders/tracer.gdshader`, 240 m/s. Devagar, os tiros se juntam e viram barra.
  - Fogo não anda com o vento: no furo do tanque só fumaça (`armor_penetration`); `_let_go` apaga o fogo da torre que voa.
- **Catorze bugs visuais do vídeo (31/dez/2026, falta ele avaliar):** pedido dele: "Conserta todos". O que importa para quem mexer:
  - **Tiro não é explosão:** ele reclamou que "os tiros parecem uma mini explosão". Impacto de bala = esguicho fino na altura da canela (`bullet_impact`), some em meio segundo, nada de disco de poeira nem jato escuro; clarão do cano pequeno, a luz não acende o chão (`muzzle_flash`).
  - Controle direto: o soldado anda na direção da tecla (`_manual_way` em `soldier.gd`), o corpo só acompanha; mirando, o quadril fica a no máximo `SIDE_STEP` da mira.
  - Chão contra a luz: brilho rasante vem do `SPECULAR` no Godot; mantenha perto de 0,1, também nas poças, e sem `METALLIC`. Fora do mapa: `FAR_COUNTRY` em `terrain.gd`.
  - Interior da casa: `INSIDE` e `_stove()` em `house_room.gd`. Vidro some quando a casa está aberta.
  - Ferido sentado: `_sit_down()` em `soldier_model.gd` encosta quadril e botas no chão de verdade.
  - Cobertura no fantasma: escudinho desenhado (`_badge`), sem texto.
- **Vinte pontos do playtest (31/dez/2026, APROVADOS por ele: "ficou excepcional"):** ver o CHANGELOG. O que importa para quem mexer:
  - Saíram a pedido dele: linha de front, "?" do inimigo perdido, coluna de fumaça do menu, círculo de apoio preso.
  - Falas de combate: `tools/soldier_combat.txt` + `python tools/soldier_chats.py`; entram por `Sound.shout()` → `SoldierChat.cry()` e por `_look_round()`. História só com 15 s sem luta por perto (`_fight_at`).
  - Tronco tem corpo na camada 8 (`OrganicTrees.TRUNK_LAYER`): segura bala e visão de soldado, não de veículo. `trunk_near()` acha o mais próximo.
  - Reforço entra pela borda: `entry_point`, `send_in` e `hurry` em `capture.gd` (quem está fora da tela avança barato por `_slip`).
  - Fantasma de veículo e canhão usa material próprio: uniforme por instância não chega para tantas peças (somem da tela).
  - Guarnição de canhão e metralhadora se veste pelo depósito `line` (nada de quepe). Canos: `tools/slim_flak.py` afina o que vem de modelo pronto.
- **Veículos gastos, tralha e pintura (31/dez/2026, falta ele avaliar):** pedido dele: visual no nível de Gates of Hell (só como régua de qualidade; formas vêm de medidas e fotos reais). Passos em `tools/blender/real_vehicles/README.md` ("Acabamento de guerra"): `tank_weather.py` sobre os mapas limpos, depois `stowage_fit.py`. Mudou um modelo? Rode os dois de novo.
- **Aviões que caem e Stuka que mergulha (31/dez/2026, falta ele avaliar):** pedido dele: fogo e queda realistas, "cair em espiral", Stuka com altura para mergulhar e sirene verdadeira. Tudo em `scripts/core/air.gd` (`_draw_fate`, `_fall`, `_crash`, `DIVE_FROM`). Fumaça em corpos seguidos do `smoke_trails.gd` que se sobrepõem (sem isso aparecem buracos). A sirene é do filme de 1940 (ARC 44317, rolo 7): não volte com tom gerado; tom e volume seguem `wail`. Ele achou o mergulho rápido demais a 96 m/s: hoje ~55 m/s constantes (freio de mergulho). O som da queda toca **uma vez só**, sem laço (`from` em `_voice`); ele notou a repetição. Queda tem de ser **alta e grossa**: o uivo agudo parecia a sirene, e ele escolheu de ouvido a amostra B (Lancaster; corte `roar` no `field_cuts.py`). Ela toca num canal próprio (`FALL_BUS`), fora do compressor dos efeitos, que achatava o volume. Fogo não solta baforada clara avulsa (`carry` em `vfx_manager.gd`): ele reclama de círculos.
- **Água, poeira e fumaça em massa única (31/dez/2026, água aprovada por ele em vídeo):** ele reclamou de "1 pixel por quadradinho" na água e de fumaça/poeira em partículas soltas; quer "tudo como se fosse um aglomerado". O que fica ao longo de um caminho (poeira de esteira, escapamento, motor furado, lata de fumaça no ar) sai de `scripts/fx/smoke_trails.gd` (`feed`) com `assets/shaders/volume_trail.gdshader`, nunca de `cloud()` repetido. As ondas do rio são simuladas em `scripts/fx/water_waves.gd` (`push`) e lidas no `EASTERN_WATER_SHADER`. A primeira versão ficou "gelatina": onda não pode ter lado sombreado; ela aparece pelo reflexo do céu (`light()` próprio), fina, quebrada e curta.
- **Granada de fumaça e poeira de explosão (31/dez/2026, aprovadas por ele em vídeo):** granada, lata do tanque e obus fumígeno queimam no lugar e a fumaça se espalha devagar (`scripts/fx/smoke_bank.gd`). Tudo sai da idade da lata em `battle.sim_time`: o mesmo registro em `battle.smokes` desenha a nuvem e bloqueia a visão (`settle`), então não crie nuvem de cortina só visual; use `battle.light_smoke()`. Toda explosão deixa um corpo só de poeira em volta por ~10 s (`scripts/fx/blast_dust.gd`, `blasts.burst()`): anel + miolo, sem bloquear visão. Pedido dele: "nada exagerado", como na vida real. Ele gostou, mas achou a primeira versão "estranhamente densa": a borda tem de ser rala e deixar ver o chão através (`soft` ~1 no `volume_trail.gdshader`, `dense` baixo).
- **Luz sombria (25/dez/2026, falta ele avaliar):** pedido dele: mapas "mais dark". Valores em `atmosphere_config.gd`. Sombrio não é escuro: baixe o sol e a cor, não o `ambient_energy`.
- **Clarão branco:** `pow()` de cor negativa na borda (MSAA) vira valor inválido e o brilho espalha. Em shader, sempre `max(COLOR.rgb, vec3(0.0))` antes do `pow`.
- **Menu principal (refeito de novo, 01/jan/2027, falta ele avaliar):** pedido dele: a mesa com papéis estava "batida". Escolhas dele: **clicar no que se vê** (sem lista), painéis de **metal**, batalha montada **por etapas**; reclamou de "opções demais juntas", "mapa sem imagem" e falta de animação em quem é escolhido. Papel não volta ao menu.
  - `menu_spots.gd`: as seis opções (`ORDER`, `TAGS`), etiqueta, área clicável, teclado. `menu_diorama.gd`: `spot()` diz onde cada uma fica, `OVER` é a vista geral, `PLACES` a câmera de cada página (o 4º número empurra o assunto para a esquerda, o painel cobre a direita), `notice()`/`answer()` ao passar e ao clicar. `menu_crew.gd`: homem com `"spot"` olha para quem vê (`heed`), `"answer"` é o gesto do clique. `menu_traffic.gd`: `wake()` liga o motor e vira a torre.
  - `setup_page.gd`: batalha por etapas para `new`, `skirmish`, `watch` e `sandbox`; usa `SkirmishPage`, `SandboxSetupPage`, `ArmyPicker` e `UnitHistory` como pedaços. Mapa novo precisa de foto: `tools/map_pictures.gd` (com `--map=`, `--weather=`, `--map-seed=`, `--spectator`, `--out=`) e depois `tools/map_pictures.py PASTA`, que grava `assets/ui/maps/ID_0.jpg` e `_1.jpg`.
  - Metal: `UiKit.steel` (só no menu) usa as placas de `CampaignKit`; a interface da batalha continua de vidro escuro. Som: só ao clicar, sempre gravação de `assets/audio/foley`; **nada ao passar o mouse** (pedido dele).
  - Mapa da mesa: `tools/menu_paper.py`. Músicas: `tools/compose_songs.py` e `tools/compose_laments.py`. Os dois geram os arquivos de `assets/`; edite o script, não o arquivo.
  - **Tanque no menu (30/dez/2026):** ele pediu tanque de verdade ao fundo; vale para a cena 3D (`scripts/ui/menu_traffic.gd`: um parado e colunas passando). Foto de tanque na divulgação continua fora.
  - **Abertura sorteada (30/dez/2026, falta ele avaliar):** `_draw_opening` em `menu_diorama.gd` sorteia hora (`HOURS`), estrada (`TRAFFIC`) e lugar da câmera (`SHOTS`), sem repetir a anterior. O tanque parado fica sempre em `HALT`, porque agora é a opção Skirmish.
  - Prints: `--menu --menu-shot=PASTA [--menu-page=NOME] [--menu-step=0..2] [--menu-table] [--menu-over=OPÇÃO] [--menu-hour=0..4] [--menu-place=0..8] [--menu-road=0..4]`.
- **Cavar posição (feito, 23/dez/2026, falta ele avaliar):** `scripts/world/foxholes.gd`; ver a seção de mesmo nome em `docs/sistemas/COVER_ANIMACAO.md`.
- **Como o soldado segura a arma (feito, 23/dez/2026, falta ele avaliar):** `scripts/units/weapon_hold.gd`; ver `docs/sistemas/PEGADA_ARMAS.md`. Metralhadora e fuzil anticarro só atiram apoiados.
- **Armas:** todas do Blender (`tools/blender/small_arms.py` e `kar98k.py`), com `Bolt`, `Mag` e `Bipod` separados e pontos de pegada em `WeaponMesh.HOLD`.
- **Corpos dos soldados:** `tools/blender/rig_trellis2_soldiers.py` refaz os 11 a partir do modelo cru do TRELLIS 2 (`soldier_shell.py` fecha a malha e assa a textura; `soldier_arms.py` mede o braço, troca a mão por uma com dedos e pesa os ossos).
- **Freada, meia-volta, ferrolho e soldado contra a luz (feito, 23/dez/2026, falta ele avaliar):** ver "Animações: como funciona" em `docs/sistemas/COVER_ANIMACAO.md`.

**Ideias mais antigas, anteriores aos modelos de IA (conferir se ainda valem):**
- Oficial (quepe, pistola, binóculo), médico (braçadeira), tanquista e patentes no corpo novo.
- Lama, molhado e escurecer do shader do corpo também no corpo HQ (hoje o HQ é pulado em `_apply_env` e no tint).
- LOD de longe derivado do corpo HQ, no lugar do boneco em código.
- Dobras ainda discretas: a simulação move o pano só ~5 cm. Ideias que faltam testar: 2 cortes de subdivisão, menos rigidez de compressão, simular numa pose, ou padrão de dobras desenhado no normal map.
- A reclamação de **controles e interface** continua aberta na batalha (o menu foi refeito em 23/dez/2026).

**Sempre:**
- Nunca colocar dados pessoais do usuário (e-mail etc.) em arquivos, commits ou requisições externas.

## Histórico até 18/dez/2026

O que veio depois está no `git log` e em `docs/sistemas/`. Commits na ordem:

| Commit | Conteúdo |
|---|---|
| a9250c9 … 753ecfe | Base: soldados, ferimentos, granadas, pulo de muro, médico, atirador |
| 67a87f2 | Pelotão × pelotão no mapa de 300 m |
| e54e203 | Tanques leves (Pz 38(t) × T-26/BT-7) com dano completo |
| 617b4d2 | Fatia 0: menu, opções, pausa, PT/EN, dificuldade, relatório |
| 9cb3ddb | Fatia 3: clima (4 presets), luz, som ambiente, cenário, efeitos |
| f6d53ce | **Fatia 1**: modo captura com 5 bandeiras no vale de 500 m, pontos de comando, reforços, minimapa, cartões de unidade, formação em linha (arrastar botão direito), pontos de rota com Shift, câmera na borda da tela |
| d0d9a5b | **Fatia de animação**: corpo com esqueleto em código, ragdoll, animações, armas, insígnias, câmera de perto (já no master) |
| 84ec021, 787cc99 | **Tanques no Blender**: T-34 e os outros 8, com variantes históricas e reforços novos |
| (vários) | **Fatia 2**: dirigir tanque, painel, fuzil anticarro, morteiro, artilharia e fumaça; mapas `ukr_village` e `by_forest` |
| d4ac1ec | **Soldado alemão realista**: corpo MakeHuman CC0, uniforme com pano simulado, kit e M35, no detalhe "Detalhado" |

Na Fatia 1, a IA contra IA deu partidas de 20–36 min (média ~27, meta 25) e equilíbrio 2×2. O usuário jogou e achou "insano".

### Fatia de animação e design dos soldados (feita, no master)

O usuário pediu: "animações para os bonecos, mais estilo Defilade". As 30 respostas do questionário:

**Corpo**
1. Estilo **quase realista**, não caixinhas.
2. Proporção realista.
3. Uniformes **bem históricos**:
   - Alemão: Feldgrau, Stahlhelm M35, botas altas, suspensórios em Y, bornal, porta-máscara de gás.
   - Soviético: gimnastyorka cáqui, SSh-40 ou pilotka, perneiras enroladas, rolo do capote (skatka) no ombro.
4. Variação entre soldados: altura e porte, equipamento, cabeça (capacete, pilotka, rede, barba) e desgaste (lama, poeira, tons diferentes).
5. **Malha gerada em código com esqueleto** (Skeleton3D + Skin, corpo contínuo com dobras nas juntas). Sem modelo de terceiros.
6. Desempenho: **200+ soldados na tela**. Usar LOD (`visibility_range`, malha simples de longe) e atualizar poses distantes com menos frequência.
7. Rosto **detalhado**, com geometria e expressão (gritando, dor).
8. Uniforme **misto**: cores lisas com detalhes em geometria; lama e sujeira em shader nas pernas e botas.

**Animações**
9. Movimento: andar, correr e sprint; agachado andando; rastejar; transições (se jogar no chão, levantar, virar, parar com inércia).
10. Combate: mirar e atirar com recuo; ferrolho a cada tiro (Kar98k e Mosin); recarga com pente; troca de carregador (MP40, PPSh); granada (tirar, armar, arremessar, também deitado); corpo a corpo (coronhada, baioneta).
11. Reação: **ragdoll realista é prioridade** ("tomou tiro, cai"); supressão; ser atingido; mortes variadas; pânico e rendição.
12. Apoio: médico (ajoelhar, enfaixar, arrastar pelo colarinho); ferido (contorcer, rastejar segurando o ferimento, pedir ajuda); idle vivo; gestos de comando do oficial.

**Ragdoll e ferimentos**
13. Ragdoll com **física real nos ossos**. O impacto empurra na direção do tiro e a explosão arremessa. Depois de parado, congela (sem custo).
    - Sugestão: ragdoll próprio por verlet, com partículas por junta, restrições de distância e colisão com `terrain.height_at`. É mais leve e previsível que PhysicalBone3D e funciona em modo headless. Avaliar.
14. Ferido também cai com física por ~1 s e depois "reassume" o corpo para rastejar ou ser arrastado.
15. A região do acerto importa:
    - cabeça: cai mole
    - perna: cai de lado
    - tronco: tranco pra trás
    - braço: segura o braço
    - Hoje `take_hit` só sabe se foi na cabeça (`head: bool`); passar a região/direção.
16. Sangue discreto: respingo pequeno e mancha escura no chão.

**Armas e detalhes**
17. Armas reconhecíveis: Kar98k, Mosin, MP40, PPSh-41 (tambor), MG34, DP-28 (prato), Luger/TT, com as mãos encaixadas.
18. **Dedos articulados**, mas só visíveis e atualizados de perto. Usar LOD: mão em bloco de longe.
19. Equipe de MG completa: atirador deitado no bipé, auxiliar alimentando a fita ou trocando o cano, carregador com caixas.
20. Cobertura: encostar no muro e espiar; atirar da janela; deitado na borda da trincheira ou cratera; pular muro com as mãos.
21. Tanquistas:
    - comandante na escotilha com binóculo
    - abandonar o tanque
    - uniforme próprio: alemão de preto com boina; soviético com capacete acolchoado de couro
    - tanquista saindo em chamas
22. Moral visível no corpo. Alta: firme. Baixa: curvado, olhando pros lados, mira tremendo.
23. Som sincronizado com a animação: passos por terreno, tilintar de equipamento, ferrolho e recarga, queda do corpo e da arma. O som é cortado de gravações por `tools/audio/field_cuts.py` e tocado por `scripts/fx/sound.gd`.
24. Câmera: **zoom até ~3 m** (inclinando para mais horizontal de perto) **e** tecla de seguir soldado.
25. Ritmo: **peso realista**, com inércia e antecipação. A recarga leva o tempo real.
26. IK nos pés só de perto, desligado de longe.
27. Ambiente no soldado: vapor da respiração (neblina e chuva), uniforme molhado na chuva, lama subindo nas botas com o tempo, poeira ao se jogar no chão.
28. Insígnias **detalhadas**, com patentes distintas (cabo, sargento, tenente), águia alemã no peito, estrela soviética, oficial com quepe, binóculo e pistola.

**Organização**
29. Ordem: **corpo + esqueleto + LOD → ragdoll → animações → detalhes** (uniformes, insígnias, ambiente).
30. Entrega única no fim.

**O que foi feito** (dez/2026):
- `body_mesh.gd`: corpo inteiro em código, uma malha com pesos de osso (39 ossos, 10 de dedos), 3 LODs. Uniformes, capacetes, pilotka, quepes, tanquistas, kit e insígnias por patente.
- `weapon_mesh.gd`: Kar98k (e com luneta), Mosin (e PU), SVT-40, MP40, PPSh-41, MG34, DP-28, Luger, TT.
- `ragdoll.gd`: verlet de 15 juntas, colide com `height_fn`, congela parado. Morto cai pela região e direção do tiro ou da explosão; ferido cai ~1 s e reassume.
- `soldier_model.gd`: poses procedurais, marcha com cadência e passos, IK de braço (mãos na arma) e de pé (só de perto), ferrolho, recarga, granada, médico, arrasto, rendição, pânico, moral, ferido segurando o ferimento, sons de foley.
- Câmera: zoom até 3 m (fica mais horizontal) e tecla F para seguir soldado.
- Ambiente: lama acumula, molhado na chuva, vapor da respiração em névoa e chuva.

**O que ficou de fora ou fraco** (para a próxima rodada):
- Corpo a corpo: o jogo não tem essa mecânica, então não há animação.
- Ragdoll não colide com muros e casas, só com o terreno.
- Cobertura: não há pose específica de encostar no muro ou atirar da janela; usa as poses normais com `lean`.
- Equipe de MG: auxiliar não alimenta a fita nem troca o cano; o atirador usa o bipé deitado.
- Tanquistas: não há comandante na escotilha com binóculo (o tanque não mostra tripulação fora).
- Rosto: tem olhos, nariz, boca e mandíbula que abre, mas de perto ainda parece de manequim.

### Modelos no Blender (dez/2026, em andamento)

O usuário quer tropas e armas **muito fiéis**. Decisões do questionário:
- **Método:** scripts Python nossos que rodam o Blender sem janela e exportam `.glb`. Continua "feito por nós": nada baixado de terceiros, o modelo sai de código nosso. A regra antiga "sem modelos importados" passa a ser "modelos só de scripts nossos no Blender".
- **Ordem:** rodízio, um item de cada vez (arma, peça de uniforme, rosto...).
- **Fidelidade:** fiel na distância de jogo e no zoom de 3 m. Marcas de fábrica e números de série ficam de fora.
- **Desempenho:** opção "Detalhe dos soldados" em Opções → Vídeo (`Settings.video.soldier_detail`: 0 Básico, 1 Normal, 2 Detalhado).
  - Detalhado usa os modelos do Blender.
  - Normal e Básico usam os modelos em código, que continuam como reserva.
  - Básico também encurta as distâncias de LOD do corpo.

Como funciona:
- **Blender portátil** em `C:\Users\Diplomat 2\Blender\blender-5.3.1-windows-x64\blender.exe` (sem instalador; o MSI travou no UAC).
- **Scripts** em `tools/blender/`:
  - `lib.py`: seções lofteadas, tubos, textura de madeira gerada, export.
  - um script por item, por exemplo `kar98k.py`.
  - `preview.py`: renderiza vistas pra conferir.
  - Rodar: `blender -b --factory-startup -P tools/blender/kar98k.py -- assets/models/weapons/kar98k.glb`. Depois `G --headless --path . --import`.
- **Fichas de referência** em `docs/modelos/` (PT-BR), uma por item, escritas antes de modelar.
- **Convenção das armas:** a mesma de `weapon_mesh.gd` (+X direita, +Y cima, boca do cano em −Z, punho na origem). `lib.P()` converte pro Blender.
- **No jogo:** `WeaponMesh.get_weapon` carrega `res://assets/models/weapons/<id>.glb` quando o detalhe é 2. O id vem de `hq_id()`. Se o arquivo não existir, usa o modelo em código. A arma do Blender usa os materiais do glb (sem os efeitos de molhado e escurecer do shader do corpo).
- **Testes:** `--detail=N` força o nível. Galeria: `G --path . -s tools/anim_gallery.gd -- out.png kar 60 --detail=2`.
- **Feito:** todas as armas de mão (dez/2026).

### Soldado realista (MakeHuman CC0 + uniforme nosso, dez/2026, em andamento)

O usuário quer soldados com qualidade de Gates of Hell. Decisão: "Misturar os dois". Terreno e vegetação podem usar assets licenciados. Soldados e tanques continuam "nossos", com uma exceção: o corpo base é **MakeHuman CC0** (plugin MPFB 2.0.18 no Blender portátil). Uniforme, equipamento e capacete são gerados pelos nossos scripts.

- **Gerar:** `blender -b -P tools/blender/soldier_body.py -- build/mh/de.glb 1 de`.
  - Roda sem `--factory-startup`, porque o MPFB é uma extensão do usuário.
  - Copie o glb para `assets/models/soldiers/de_rifleman.glb` e rode `--import`.
  - Leva ~2,5 min.
- **Pré-visualizar:** `blender -b --factory-startup -P tools/blender/mh_preview.py -- build/mh/de.glb build/mh/de` renderiza full, back, head, mid, legs e feet.
- **Scripts:**
  - `soldier_body.py`: corpo, ajuste ao esqueleto de 39 ossos, roupa.
  - `uniform_lib.py`: peças derivadas do corpo, gola, bota, material `cloth` com `wear` e `seams`.
  - `cloth_sim.py`: simula o pano (grupo `grow` com `shrink_max` negativo, porque o Blender ignora `rest_shape_key`) e assa as dobras em textura de 2048 (cor + normal).
  - `gear_lib.py` e `de_kit.py`: cinto, porta-cartuchos, suspensórios em Y, bornal, cantil, pá, baioneta, porta-máscara, botões, bolsos, águia, ombreiras, Litzen, capacete M35. Tudo numa malha só, com cor por vértice.
- **No jogo:**
  - `BodyMesh.hq_id(look)` escolhe o corpo. Hoje só existe o alemão de capacete; tanquista, médico (falta a braçadeira) e oficial ainda usam o boneco em código.
  - Só é usado no detalhe 2, e só no LOD0.
  - Cor por vértice do glTF é linear: `vertex_color_is_srgb = false`.
  - O pano é dupla face, porque aparece por dentro nas barras e punhos.
- **Galeria:** `G --path . -s tools/anim_gallery.gd -- out.png hq 20 --detail=2`.
- **Falta:**
  - soviético
  - variação de rosto e corpo (hoje é um rosto só)
  - patentes, oficial, médico
  - lama, molhado e escurecer do shader no corpo HQ
  - mandíbula
  - LOD próprio de longe (usa o boneco em código)
- **Armadilha:** os `.gd` são CRLF. `.Replace` do PowerShell com várias linhas falha calado; use a ferramenta Edit.

### Remodelagem dos tanques (questionário de dez/2026; modelos feitos, dano e tripulação a fazer)

O usuário pediu "bem preciso". Decisões:
- **Elenco (9 tanques):** os 4 atuais (Pz 38(t) C/E, T-26 obr. 1939, BT-7 obr. 1937) remodelados, mais Panzer III, T-34, KV-1, Panzer IV Ausf. E/F, Pz II e T-40/T-60.
- **Variantes reais misturadas,** sorteadas na proporção de junho de 1941 (ex.: T-34 obr. 1940 com L-11 e obr. 1941 com F-34; Pz III com 3,7 cm e 5 cm).
- **Tripulação:** comandante na escotilha com binóculo fora de combate; tripulantes saem pelas escotilhas reais quando atingido, às vezes em chamas. Usa os bonecos (`role: crew`).
- **Esteiras:** elos individuais que andam e dobram na roda motriz; rodas sobem e descem com o terreno; o casco inclina ao frear e arrancar.
- **Pintura:** histórica e gasta. Alemão Panzergrau, soviético 4BO; cruz, número tático, símbolo de divisão, slogans soviéticos; poeira, lama, tinta descascada.
- **Dano:** furo de penetração ou marca de ricochete no ponto do impacto; peças que caem (esteira rompida, para-lamas, ferramentas, escotilha); carcaça queimada e torre arremessada.
- **Equipamento externo:** kit fiel de fábrica e bagagem variada por tanque.
- **Escopo:** só modelos e unidades (blindagem e canhão com dados reais, jogáveis e nos reforços). Dirigir na mão e painel continuam na Fatia 2.
- Modelos pelo pipeline do Blender (ficha em `docs/modelos/` antes de cada um); o modelo em código continua como reserva nos detalhes Normal e Básico.

**Feito: T-34** (obr. 1940 com L-11, `t34_40`, e obr. 1941 com F-34, `t34`; sorteio por `"variants"` no `vehicles.json`, resolvido em `main.spawn_tank`). Nos reforços soviéticos por 420.
- `tools/blender/t34.py` gera `assets/models/vehicles/t34.glb` com peças separadas: Hull, Turret, Gun_f34/Gun_l11, Hatch, Wheel, Sprocket, Idler, LinkA/LinkB, Opt_* (carga sorteada). Lê rodas e esteira de `"gear"` no `vehicles.json`.
- `tank_model.gd` `_build_hq`: monta as peças; `tick(delta, speed)` (chamado por `tank._update_visuals`) roda a esteira (72 elos em MultiMesh pelo contorno convexo das rodas), cada roda segue o chão via `height_fn`, e o `body` inclina ao frear/arrancar. Esteira mais lenta do lado de dentro na curva. Atualiza menos de longe e para acima de 140 m.
- Pintura: shader `PAINT_SHADER` (texturas assadas por `tank_finish.py` + poeira por altura e em cima + `scorch`).
- Galeria: `G --path . -s tools/tank_gallery.gd -- out.png t34,t34_40 three_q|side|front|rear|top|close|track [velocidade] --detail=2`.
- Teste: `--tanks=pz38t,pz38t|t34,t26` escolhe os tanques iniciais (alemães|soviéticos).
- Corrigido junto: tanque que cortava caminho a 3,5 m do ponto da rota e ficava travado de frente pra um declive (ex.: a vaga soviética z −24 no village300).
- Falta no T-34: comandante ainda é o boneco antigo; furo no ponto do impacto, peças caindo e esteira rompida caída ficam pra etapa de dano de todos os tanques.

**Feito: os outros 8 tanques** (dez/2026). Ficha de cada um em `docs/modelos/`.

| Tanque | Script | Variantes (ids no vehicles.json) |
|---|---|---|
| Pz III | `pz3.py` | H 5 cm (`pz3`), F 3,7 cm (`pz3_f`) |
| Pz IV | `pz4.py` | E (`pz4`), F (`pz4_f`) |
| Pz II | `pz2.py` | C (`pz2`), F (`pz2_f`) |
| Pz 38(t) | `pz38t.py` | E (`pz38t`), C (`pz38t_c`) |
| KV-1 | `kv1.py` | obr. 1940 L-11 (`kv1_40`), obr. 1941 F-32 (`kv1`), KV-1E (`kv1e`) |
| T-40/T-60 | `t40.py` (o nome do glb escolhe qual) | `t40`, `t60` (sorteado como variante do t40) |
| T-26 | `t26.py` | obr. 1933 (`t26_33`), obr. 1939 (`t26`) |
| BT-7 | `bt7.py` | obr. 1937 (`bt7`), obr. 1935 (`bt7_35`) |

- `tools/blender/tank_lib.py`: peças comuns (materiais, rodas, motriz, tensora, roletes, elos, cúpula, MG em esfera, rebites, parafusos, ferramentas, carga sorteada). `soviet45.py`: as duas torres de 45 mm do T-26/BT-7.
- `tools/tank_data.py` (rodar com `python`): escreve as entradas de tanque no `vehicles.json` (dados de jogo, `gear`, variantes) e calcula o número de elos. **Edite o tank_data.py, não o json à mão**, senão a próxima rodada apaga.
- Convenções das peças no glb, lidas por `tank_model._build_hq`:
  - `Hull`, `Turret`, `Hatch`, `Gun_<id>`; nomes trocáveis por `hull_model`/`turret_model`/`hatch_model` no def (ex.: `Turret_33`).
  - `Var_<tag>`: peça do casco que aparece só se a tag está em `def.show`. `TVar_<tag>`: o mesmo, presa na torre.
  - `Opt_*`: carga do casco (sorteada). `TOpt_*`: carga da torre (50%). Peças de torre exportam com `origin` no pivô da torre.
  - `gear`: `rollers` (roletes de retorno), `cross` (Balkenkreuz), `num` [x, y, z, inclinação, pixel_size], `cmd` (comandante), `hatch_open`.
- `tank.gd`: estação `gunner` (com atirador separado o tanque mira 25% mais rápido); `gun.clip`/`clip_reload` para canhão automático (Pz II, T-60, DShK do T-40).
- Reforços novos: Pz II 180, Pz III 340, Pz IV 360; T-40 140, KV-1 520.
- O T-60 é fora de época (chegou à frente em set/1941); ficou por pedido do elenco.

### Fatias seguintes, já combinadas com o usuário

- **Fatia 2 (feita, dez/2026):** dirigir tanque na mão; painel do tanque; fuzil anticarro; morteiro leve de 50 mm; artilharia fora do mapa e fumaça. (Panzer III e T-34 já vieram na remodelagem.)
  - Questionário: WASD + mouse mira; câmera atrás + luneta do atirador; painel com silhueta e dano, tripulação, munição e recarga, velocímetro e direção; artilharia exige **oficial vivo com linha de visão** ao alvo.
  - Dirigir: tecla T (`drive_tank`), `scripts/vehicles/tank_driver.gd` (`battle.driver`), modo manual em `tank.gd` (`_manual_gun`, `fire_block`, `select_round`, `gun_direction`), câmera de perseguição e luneta em `camera_rig.gd`, painel `scripts/ui/tank_panel.gd` (TankPanel, tudo em `_draw`).
  - Fuzil anticarro: armas `pzb39`/`ptrd41` (type `atr`, bloco `at` vira um Shell AP). Soldado: `is_atr()`, `_atr_tank_target`, `_fire_atr`. Calibre < 20 mm no tanque usa o ramo `small` de `_penetration`/`_shell_path` (bala que fere e quebra pouco).
  - Morteiro: armas `legrw36`/`rm40` (type `mortar`, bloco `shell`). Soldado: `_mortar_target`, `_mortar_combat`, `order_mortar` (tecla G com morteiro selecionado). Shell `make_mortar()` com assobio.
  - Apoio: `scripts/core/support.gd` (Support, `battle.support`), painel `scripts/ui/support_panel.gd` (tecla N). Catálogo em `factions.json` → `"support"`. Pontos: `capture.cp` no modo captura, senão reserva própria. Fases: rádio → tiro de regulação → correção → salva. IA pede em grupos agrupados, guarda 170 pontos na captura.
  - Fumaça: `fx.smoke_screen` (sprites grandes; a escala de CPUParticles3D não chega no billboard) e `battle.smokes`; `has_los` checa fumaça, `has_los_solid` só o mundo (explosão e granada usam esse).
  - Reforços novos: "atr" 90 e "mortar" 100 nos dois lados.
  - Testes: `--test-drive[=sight]`, `--test-buy=atr,mortar` (captura), `--test-support`, `--debug-shots` (imprime tiros manuais, `[atr]`, `[mortar]`). `tools/fx_smoke_test.gd` renderiza a fumaça isolada.
  - Fraco/não verificado: jogo real com mouse e teclado (só testado por script); IA contra IA na captura deu 4×2 pros soviéticos em 6 seeds (variância alta); boneco do morteiro só ajoelha ao lado do tubo; PTRD fora de época (ago/set 1941).
- **Mocap:** o usuário vai gravar mocap com o celular (Rokoko Vision, FBX). O roteiro dos clipes está em `docs/mocap/ROTEIRO.md`, com um lote piloto de 5 clipes. Os clipes entram em `docs/mocap/clipes/`. As animações do Defilade não podem ser copiadas, só a sensação.
- **Mapas e estruturas** (questionário de dez/2026):
  - Paisagens: vila ucraniana, floresta bielorrussa, rio com ponte e cidade pequena. Todas fictícias, mas com cara autêntica da região.
  - Tamanho: varia por mapa. Cidade e floresta são menores; rio e estepe, maiores.
  - Os mapas são **gerados aleatoriamente** a cada partida, a partir do tipo.
  - **Destruição completa:** tanque derruba muro e cerca, artilharia abre buraco na casa, telhado de palha pega fogo e desaba.
  - **Casas com interior:** soldado entra pela porta e atira da janela; o telhado some quando a câmera chega perto.
  - Elementos no mapa:
    - trincheiras e crateras
    - fortificações: sacos de areia, ninho de MG, arame farpado, ouriço tcheco, bunker
    - vegetação densa: trigo e girassol que escondem soldado deitado, sebes, palheiros
  - **Terreno deforma** com explosões, e a cratera vira cobertura.
  - Estruturas **detalhadas como os bonecos**: toras, janelas entalhadas, fogão de barro, móveis, ícones.
  - Modos: captura, ataque e defesa, escaramuça e travessia (tomar ou explodir a ponte).
  - Hora do dia: amanhecer, dia, entardecer ou noite, sorteada ou escolhida no menu.
  - **PC do usuário é médio** (GTX 1650 / RX 570). Detalhe e destruição precisam de LOD e de opções de gráfico baixo.
  - **Feito na 1ª rodada (dez/2026):** mapa `ukr_village` (vila ucraniana 400 m, gerada por seed, metade oeste espelhada). Casas com interior, telhado que some de perto, destruição por peça, fogo na palha, crateras que deformam o terreno, ordem de guarnecer casa (botão direito dentro dela), trincheiras, girassol.
    - Código: `scripts/world/gen/ukr_village_gen.gd` (planta), `scripts/world/structures/` (`structures.gd` gerente, `building.gd`, `piece_body.gd`, `geo.gd` primitivas, `ukr_build.gd` construtores).
    - Teste: `--map=ukr_village --map-seed=N --test-structures`.
  - **Feito na 2ª rodada (dez/2026):** mapa `by_forest` (floresta bielorrussa 320 m, gerada, espelhada). ~3000 árvores como peças destrutíveis (`scripts/world/structures/forest_build.gd`, agrupadas em Buildings de 16 m; obus derruba e vira tronco deitado `deadwood`). Copa na camada `canopy` com shader que abre um círculo em volta da câmera (`Structures.canopy_material`). Terreno: `forest`, `clearings`, `meadows`, `swamps` (zona `swamp`: lento, sem tanque, água plana em `swamp_level`), `thickets` (zona `thicket`: esconde muito). Casas de toras (`khata` com `style: log`), cerca de varas (`fence kind: pole`), `logpile`, `abatis` (zaseka).
    - Gerador: `scripts/world/gen/by_forest_gen.gd`. Mapas gerados listados em `MapDefs.GENERATED`.
    - Falta: rio com ponte, cidade; hora do dia; modos ataque/defesa e travessia; os mapas antigos não usam o sistema novo.

## Arquitetura (o essencial)

- `scenes/menu.tscn`: o menu (`scripts/ui/main_menu.gd`). `scenes/main.tscn`: a batalha (`scripts/main.gd`, que é grande e é o "battle", com acesso a tudo).
- **Autoloads:**
  - `Settings` (`scripts/core/settings.gd`): opções, teclas e `Settings.battle` (escolhas do menu).
  - `L` (`scripts/core/lang.gd`): tradução. `L.t()` para a interface, `L.w()` para palavras, log em PT via `data/lang/pt.json`.
- **Soldado:**
  - `scripts/units/soldier.gd`: lógica, estados, IA individual, ferimentos.
  - `scripts/units/soldier_model.gd`: corpo e animação (usa `body_mesh.gd`, `weapon_mesh.gd`, `ragdoll.gd`).
- **Interface do modelo:**
  - `model.build(faction, weapon_type, role, {weapon_name, rank, seed})`
    - weapon_type: rifle, smg, mg, pistol. rank: private, corporal, nco, officer.
    - role: rifleman, officer, mg, assistant, medic, sniper, crew…
  - Antes do build: `model.height_fn` (terreno), `model.sound`, `model.fx`.
  - `model.animate(dt, p)`, onde `p` vem de `soldier._model_pose()`:
    - `pose`: stand, crouch, kneel, prone, crawl, down, dragged, surrender, drag, treat, throw
    - `gun`: aim, carry, slung, none, low
    - `moving`, `speed`, `throw_t`, `throw_prone`, `suppression`, `morale`, `wound`, `reload_t`, `panic`, `officer`, `mg_deployed`, `aim_pitch`, `calling`
  - Eventos: `on_fire()`, `hit(region, dir)`, `fall(region, dir, blast, dead, vel)`, `darken()`, `set_env(mud, wet, dust)`, `set_burning()`, `muzzle_world()`.
  - Regiões do tiro (calculadas em `main.fire_shot`): head, torso, arm_l, arm_r, leg_l, leg_r; `none` = cai sem empurrão.
  - Morto: o modelo roda o ragdoll no próprio `_physics_process` (o soldado morto não roda mais).
  - `soldier.facing` define o rumo. O modelo olha para −Z.
  - `soldier.lean` é o deslocamento ao espiar na cobertura.
  - `battle.grid.vault_lift()` dá a altura durante o pulo do muro.
  - `soldier.seen` e `set_seen()` controlam a visibilidade dos inimigos.
  - O modelo só anima se `seen` ou se for do time do jogador.
- **Outros arquivos:**
  - `scripts/vehicles/tank.gd` e `tank_model.gd`: tanques.
  - `scripts/ai/squad_commander.gd`: IA do grupo.
  - `scripts/core/capture.gd`: modo captura.
- **Mundo:**
  - `scripts/world/`: terreno (`terrain.gd`, com mapa de alturas e `height_at`), nav_grid, cover_map, village (casas e muros), scenery, weather.
  - Mapas em `scripts/world/maps.gd` (`MapDefs`: village300, valley500, ukr_village gerado). `battle.structures` (Structures) existe em todo mapa, mas só tem peças no gerado.
- **Dados:** `data/weapons.json`, `factions.json`, `vehicles.json`, `grenades.json`, `lang/pt.json`.
- **UI:** `scripts/ui/` (hud, diorama_hud, command_bar, order_cursor, soldier_head_tags, capture_ui, minimap, options_panel, overlay, ui_kit).
- **Traduções:**
  - Toda string nova de interface ou log em inglês precisa da tradução em `tools/mkpt.py`.
  - Depois rode `python tools/mkpt.py`, que regenera `data/lang/pt.json`.
  - Não edite o pt.json à mão.
- **Física:** 30 ticks/s. A simulação é determinística por seed nos testes headless.

## Comandos e testes

`G` = executável do Godot 4.3, em `C:\Users\Diplomat 2\Godot\Godot_v4.3-stable_win64_console.exe`. No PowerShell, rode com `Start-Process ... -PassThru -NoNewWindow -RedirectStandardOutput/-RedirectStandardError` e `WaitForExit()`. Em Windows, `Godot_v4.3-stable_win64_console.exe` mostra a saída no terminal.

- **Rodar o jogo:** `G --path .`
- **Batalha headless de IA contra IA** (imprime resumo):
  - `G --headless --path . --fixed-fps 30 -- --autobattle --seconds=480 --seed=1`
  - Mapas e modos: `--map=eastern_sector_1941|sandbox_flat|blueprint`, `--mode=capture`
- **Regressão:** `GODOT=G bash tools/run_tests.sh 3 200`
  - Precisa de bash; em Windows, Git Bash.
  - Falha se aparecer `SCRIPT ERROR`.
- **Screenshots:**
  - `--shots=T1,T2 --shot-dir=PASTA`
  - Posição da câmera: `--cam=x,z,dist,yaw`
  - Clima: `--weather=0..3`
  - `--spectator`
  - `--ui-test=pause|options|report|fx|capture`
- **Galeria do boneco** (bom para iterar): `G --path . -s tools/anim_gallery.gd -- saida.png MODO [yaw]`
  - MODO: poses, poses_a, poses_b, close, face, weapons, gait, ragdoll, lod. A antiga `tools/pose_gallery.gd` também funciona.
- **Desempenho do boneco:** `G --path . -s tools/model_bench.gd -- N distancia_camera [role]` (240 soldados: ~4–8 ms por quadro de animação).
- **Câmera seguindo um soldado nas screenshots:** `--follow-cam=D` (D em metros).
- **Testes de modo** (junto com `--autobattle --seconds=40`): `--test-grenade`, `--test-rescue`, `--test-vault`, `--test-orders`, `--test-at`, `--test-waypoints`.
- **Exportar Windows:** `python tools/windows_exe.py CAMINHO_DO_GODOT [build/Ostfront.exe]` (põe ícone, nome e versão no molde do Godot e exporta; o export direto falha de propósito, por falta do molde)
  - Precisa dos export templates 4.3 instalados.
  - Para conferir: `--export-pack` para um .pck e depois `G --headless --main-pack X.pck -- --autobattle ...`.
- Depois de criar um `class_name` novo, rode uma vez `G --headless --path . --import` para registrar.
- Ruído que pode ignorar em headless: `Parameter "m" is null` / `mesh_storage`, "ObjectDB instances leaked at exit".

## Armadilhas já conhecidas

- GDScript: `.get()` em Dictionary sem tipo retorna Variant. `var x := d.get(...)` dá erro de inferência; use tipo explícito (`var x: Color = d.get(...)`).
- Lambdas capturam variáveis locais por valor.
- O mapa de 500 m leva ~10 s pra carregar (cover map ~3,7 s, terreno ~1,1 s). Por isso existe a tela "Preparando o campo de batalha...".
- No modo captura, os reforços do jogador chegam e ficam parados na borda esperando ordem. É intencional; os da IA andam sozinhos.
- Desempenho: com 200+ soldados, evitar trabalho por frame em GDScript para quem está longe ou fora da tela.
