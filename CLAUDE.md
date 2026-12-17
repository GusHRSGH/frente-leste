# Frente Leste 1941: notas para o Claude

Jogo de estratégia tática em tempo real (RTS) da Segunda Guerra, Frente Oriental, Alemanha × URSS no verão de 1941. Feito em **Godot 4.3**, GDScript, estilo low-poly, tudo gerado em código: não há modelos, texturas nem áudio importados.

Inspirações: **Defilade**, **Call to Arms: Gates of Hell** e **Men of War**.
- Pode copiar mecânicas e sensação.
- Não pode copiar arte, modelos, animações, nome ou fases de nenhum deles.

O README.md (em português) descreve o jogo para o jogador: controles, mecânicas, limitações e flags de teste.

## Sobre o usuário e como trabalhar

- Brasileiro, 20 anos, estuda Relações Internacionais. **Não programa:** o Claude constrói, o usuário joga e dá feedback.
- Conversa em PT-BR, leve, informal, de amigo, com gírias e memes quando couber.
  - Explicar o raciocínio, sem enrolação.
  - Ser honesto sobre o que não foi verificado. Não concordar só pra agradar.
- Quando ele diz "só vai" ou vai dormir ou trabalhar, trabalhar de forma autônoma, sem ficar perguntando.
- Gosta de questionários com opções (AskUserQuestion) quando pede "me faça perguntas".
- **Entregas:**
  - Ao fim de cada marco, exportar o .exe do Windows e mandar zip + prints + relatório em PT-BR com ressalvas honestas: o que ficou fraco, o que não foi testado.
  - Para a fatia de animação, ele escolheu **uma entrega só, no fim**.
- **Commits:**
  - Só locais, nunca dar push.
  - Mensagem em inglês, sem identificador de modelo.
- Nunca colocar dados pessoais do usuário (e-mail etc.) em arquivos, commits ou requisições externas.

## Estado atual (dez/2026)

Commits na ordem:

| Commit | Conteúdo |
|---|---|
| a9250c9 … 753ecfe | Base: soldados, ferimentos, granadas, pulo de muro, médico, atirador |
| 67a87f2 | Pelotão × pelotão no mapa de 300 m |
| e54e203 | Tanques leves (Pz 38(t) × T-26/BT-7) com dano completo |
| 617b4d2 | Fatia 0: menu, opções, pausa, PT/EN, dificuldade, relatório |
| 9cb3ddb | Fatia 3: clima (4 presets), luz, som ambiente, cenário, efeitos |
| f6d53ce | **Fatia 1**: modo captura com 5 bandeiras no vale de 500 m, pontos de comando, reforços, minimapa, cartões de unidade, formação em linha (arrastar botão direito), pontos de rota com Shift, câmera na borda da tela |

Na Fatia 1, a IA contra IA deu partidas de 20–36 min (média ~27, meta 25) e equilíbrio 2×2. O usuário jogou e achou "insano".

### Próximo trabalho: animações e design dos soldados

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
23. Som sincronizado com a animação: passos por terreno, tilintar de equipamento, ferrolho e recarga, queda do corpo e da arma. O som é procedural, em `scripts/fx/sound.gd`.
24. Câmera: **zoom até ~3 m** (inclinando para mais horizontal de perto) **e** tecla de seguir soldado.
25. Ritmo: **peso realista**, com inércia e antecipação. A recarga leva o tempo real.
26. IK nos pés só de perto, desligado de longe.
27. Ambiente no soldado: vapor da respiração (neblina e chuva), uniforme molhado na chuva, lama subindo nas botas com o tempo, poeira ao se jogar no chão.
28. Insígnias **detalhadas**, com patentes distintas (cabo, sargento, tenente), águia alemã no peito, estrela soviética, oficial com quepe, binóculo e pistola.

**Organização**
29. Ordem: **corpo + esqueleto + LOD → ragdoll → animações → detalhes** (uniformes, insígnias, ambiente).
30. Entrega única no fim.

Nada dessa fatia foi implementado ainda.

### Fatias seguintes, já combinadas com o usuário

- **Fatia 2:** dirigir tanque na mão; painel do tanque; Panzer III e T-34; fuzil anticarro; morteiro leve de 50 mm; artilharia fora do mapa e fumaça compradas com pontos de comando.
  - Os itens anticarro e de morteiro e a artilharia também entram no catálogo de reforços em `data/factions.json`.

## Arquitetura (o essencial)

- `scenes/menu.tscn`: o menu (`scripts/ui/main_menu.gd`). `scenes/main.tscn`: a batalha (`scripts/main.gd`, que é grande e é o "battle", com acesso a tudo).
- **Autoloads:**
  - `Settings` (`scripts/core/settings.gd`): opções, teclas e `Settings.battle` (escolhas do menu).
  - `L` (`scripts/core/lang.gd`): tradução. `L.t()` para a interface, `L.w()` para palavras, log em PT via `data/lang/pt.json`.
- **Soldado:**
  - `scripts/units/soldier.gd`: lógica, estados, IA individual, ferimentos.
  - `scripts/units/soldier_model.gd`: corpo e animação. É **isso** que a fatia de animação vai substituir.
- **Interface atual do modelo** (manter compatível ou atualizar `soldier.gd`):
  - `model.build(faction: Dictionary, weapon_type: String, role: String)`
    - weapon_type: rifle, smg, mg, pistol
    - role: rifleman, officer, mg, assistant, medic, sniper, crew…
  - `model.animate(dt, p)`, onde `p` vem de `soldier._model_pose()`:
    - `pose`: stand, crouch, kneel, prone, crawl, down, surrender, drag, throw
    - `gun`: aim, carry, slung, none
    - `moving`, `speed`, `throw_t`
  - `model.darken(amount)` na morte.
  - A queda na morte hoje é um tween no `pivot`, em `soldier._update_visuals()`. O ragdoll entra aqui.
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
  - Mapas em `scripts/world/maps.gd` (`MapDefs`: village300, valley500).
- **Dados:** `data/weapons.json`, `factions.json`, `vehicles.json`, `grenades.json`, `lang/pt.json`.
- **UI:** `scripts/ui/` (hud, capture_ui, minimap, unit_cards, options_panel, overlay, ui_kit).
- **Traduções:**
  - Toda string nova de interface ou log em inglês precisa da tradução em `tools/mkpt.py`.
  - Depois rode `python tools/mkpt.py`, que regenera `data/lang/pt.json`.
  - Não edite o pt.json à mão.
- **Física:** 30 ticks/s. A simulação é determinística por seed nos testes headless.

## Comandos e testes

`G` = executável do Godot 4.3. Em Windows, `Godot_v4.3-stable_win64_console.exe` mostra a saída no terminal.

- **Rodar o jogo:** `G --path .`
- **Batalha headless de IA contra IA** (imprime resumo):
  - `G --headless --path . --fixed-fps 30 -- --autobattle --seconds=480 --seed=1`
  - Mapas e modos: `--map=village300|valley500`, `--mode=capture`
- **Regressão:** `GODOT=G bash tools/run_tests.sh 3 200`
  - Precisa de bash; em Windows, Git Bash.
  - Falha se aparecer `SCRIPT ERROR`.
- **Screenshots:**
  - `--shots=T1,T2 --shot-dir=PASTA`
  - Posição da câmera: `--cam=x,z,dist,yaw`
  - Clima: `--weather=0..3`
  - `--spectator`
  - `--ui-test=pause|options|report|fx|capture`
- **Galeria de poses** (bom para iterar no boneco): `G --path . -s tools/pose_gallery.gd -- saida.png [yaw]`
- **Testes de modo** (junto com `--autobattle --seconds=40`): `--test-grenade`, `--test-rescue`, `--test-vault`, `--test-orders`, `--test-at`, `--test-waypoints`.
- **Exportar Windows:** `G --headless --path . --export-release "Windows Desktop" build/FrenteLeste.exe`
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
