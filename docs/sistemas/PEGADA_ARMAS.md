# Como o soldado segura a arma

Pedido (23/dez/2026): "melhorar a maneira como os personagens seguram as armas". Estado: **construído** (dez/2026). Falta o usuário jogar e avaliar.

## O que estava errado antes (fotografado e medido, 8 armas × 5 poses)

- **A mão não fecha.** Nos 9 modelos de soldado (e nos LOD1) nenhum vértice está preso aos ossos dos dedos: `_fingers` gira os ossos e nada se mexe. Nos dois `su_crew` nem a mão tem vértice dominante no osso dela.
- O punho, e não a palma, é levado ao ponto de pegada: a palma fica a 8 cm dele.
- A mão esquerda vem por cima do cano, em vez de segurar por baixo; mirando em pé com fuzil fica a 12–15 cm do ponto.
- Mirando, o olho fica 17 cm ao lado e 14 cm acima da linha do cano (deitado: 8 e 14).
- MG em pé: as mãos ficam no peito, fora da arma. Pistola: solta da mão. Deitado: mãos abaixo da arma.
- Recarga: as mãos passam por cima da arma sem pegar peça nenhuma.
- Uniforme soviético rasga na axila com os braços erguidos.
- Só o Kar98k (e o ZF) tem modelo do Blender; as outras armas são blocos em código.

## Decisões do usuário

| Tema | Resposta |
|---|---|
| Parado | Varia por soldado: diagonal no peito, baixa na coxa, no ombro pela bandoleira |
| Movimento | Muda com o ritmo: andando baixa e pronta; trote na diagonal; corrida numa mão só |
| Mira | Encaixe completo: coronha no ombro, bochecha na madeira, olho atrás da mira |
| Alerta | Meia altura, olhando por cima; só encosta o rosto para atirar |
| Metralhadora | Só atira apoiada (deitado, ou bipé em muro, janela, saco de areia); em pé só carrega |
| Carregar MG | No ombro longe do inimigo; baixa, pela alça, no perigo |
| Submetralhadora | No ombro de longe; do quadril muito perto ou de surpresa |
| Pistola | Uma mão, braço esticado, corpo de lado; no coldre quando não precisa |
| Parede e colega | Recolhe o cano: não atravessa parede nem aponta para amigo |
| Cobertura | Apoia a arma de verdade e ganha precisão, com menos coice |
| Estado | Cansaço, medo, ferimento no braço, veterano × novato: todos aparecem na arma |
| Tiro de fuzil | Pesado e completo: ombro recua, cano sobe, abaixa um pouco, mão no ferrolho, cápsula voa, mira de novo |
| Recarga | Uma por arma, com a peça visível na mão (pente, carregador, tambor, prato, fita) |
| Modelos | Refazer as outras armas no Blender junto, já com os pontos de cada mão |
| Uniforme soviético | Arrumar a axila junto |
| Entrega | Tudo de uma vez, no fim |

## Como funciona

- **`scripts/units/weapon_hold.gd`** (um por `SoldierModel`, em `model.hold`) decide tudo sobre a arma. Roda depois do corpo posado e antes de resolver os braços:
  1. `choose()` transforma o pedido do soldado (`aim`, `carry`, `low`…) na pegada: `port` (diagonal), `lowready`, `belly`, `sling`, `trail` (uma mão), `ready` (alerta), `aim`, `rest_aim`, `assault` (quadril), `prone_aim`, `prone_carry`, `reload`, `shoulder` e `hip` (MG), `pistol_low`, `holster`.
  2. `target()` põe a arma no corpo; `_sight()` dobra pescoço e cabeça até o olho direito cair em `eye`, e a arma cede até 9 cm para encontrá-lo.
  3. `_grasp()` calcula a mão inteira (posição e giro): `fist` fecha em volta de um eixo, `cup` apoia a palma. O punho sai disso; a palma é que toca a arma.
  4. `_reload()`, `_work_bolt()`, `_shot_kick()`, `_eject()`: recarga, ferrolho, coice e cápsula. As peças móveis são `Bolt`, `Mag` e `Bipod` do glb.
- **Pontos de cada arma:** `WeaponMesh.HOLD`. Arma nova precisa de uma linha ali.
- **O que o soldado manda** (`_model_pose`): `alert`, `cheek`, `rest` (altura da borda), `hip`, `wall` (0–1, cano recolhido), `tired`, `skill`.
- **Regras de jogo** (`soldier.gd`): `_needs_support()` (MG e fuzil anticarro) só dispara com `_supported()`: deitado, ou espiando por cima de cobertura baixa. `_heavy_spot()` acha de onde dá. Apoiado na borda, a dispersão cai 35%. Submetralhadora a menos de 9 m atira do quadril: 40% mais rápido para mirar, 35% mais dispersão. Cansaço soma até 50% de dispersão.
- **Desempenho:** 60 homens no `village300`: cerca de 48 fps, contra 51 antes (ruído de ±4). Depois da correção da linha de frente, ~229 (ver "Exposto, flanqueado e equilíbrio" em `COVER_ANIMACAO.md`).
- **De longe (LOD 1 e 2)** a arma volta a ser uma malha só e os dedos guardam a última pegada; o pente e a cápsula só existem de perto.

## Medido depois (10 armas, 7 poses)

| | Antes | Depois |
|---|---|---|
| Palma direita ao punho | 8 cm | menos de 0,5 cm |
| Mão esquerda ao ponto de apoio | 12–17 cm | menos de 0,5 cm |
| Olho à linha de mira | 17 cm ao lado, 14 acima | menos de 1 cm (deitado com Mosin e MP40, até 2,3 cm) |

## Revisto com os corpos novos (25/dez/2026)

- `shoulder`: a arma vai mais para fora e girada (`wide`, `roll`), senão o tambor da MG34 e o prato da DP-28 entram no rosto. `hip` afasta da caixa de munição e, de joelhos, aponta para fora do joelho.
- Trote (`port`) só depois de 0,6 s nesse ritmo (`_held`, `_trot`): quem acelera para a corrida só passa por ele, e o fuzil subia e descia como bastão.
- Granada na mão: modelo do exército (`Gear.loose`), atravessada no punho fechado; `Soldier._shown()` a tira do cinto enquanto ele arma o braço.
- O arremesso do jogo é o da captura (`throw_stand`, `throw_cover`, `throw_prone`). `_throw_pose` é só reserva: não julgue por ela.

## Validação geral das animações (25/dez/2026)

Mexeu em animação, pegada ou clipe? Rode `tools/anim_check.gd` (uns 15 s por parte, sem janela):
- `-- lab acts germany`, `-- lab acts soviet`, `-- lab moves germany`, `-- lab moves soviet`, `-- lab falls`: podem rodar ao mesmo tempo, cada um com seu `APPDATA`.
- `--fixed-fps 30 ... -- battle --autobattle --seconds=420 --seed=5`: mede os homens de uma batalha.
- Olhe `BAD`: mão longe da arma, arma na cabeça, pé no chão, junta ao contrário, salto num quadro. Restam casos de 1 a 3 cm e trocas rápidas de braço (até ~0,45 m num passo de 1/30 s).
- Foto das ações: `tools/act_gallery.gd`.

O que saiu daí:
- Troca de movimento anda uma parte do que **falta** em cada passo (`_ease_arms`, `_clip_fade`). Interpolar a partir de uma pose fixa fazia o corpo girar pelo lado errado.
- Mãos com outro trabalho (corda, pá, torniquete, mesa) ficam em `_work_hands` e rodam **mesmo sem arma à vista**; antes, quem tinha pistola no coldre ficava com os braços parados.
- `_keep_clear`: a arma desvia da cabeça e do chão no caminho entre duas pegadas.
- `_spade_off`: a pá vem até onde os braços alcançam.
- **Meça também com `--close`** (os dois lados a ~45 m): o tiroteio de perto mostrou o que a bancada não mostra, porque lá o chão é plano. `ANIM_TRACE=1` imprime cada tranco de perna.
- Barranco: `_update_visuals` só deixa o homem se inclinar para fora até onde o chão não o engole; `_off_the_bank` sobe quem está ajoelhado ou sentado na encosta; `_keep_clear` olha o terreno sob o cano.
- `diving` (fuga da granada) usa a corrida e termina em `dive_cover`; antes deslizava ajoelhado a 4,7 m/s.
- `_ease_legs`, `_ease_head`: o mesmo que `_ease_arms`, para pernas e cabeça. Pescoço vira no máximo 1,25 rad.
- Custo: +8% no pior caso (240 homens a 25 m: 34,0 → 36,7 ms por quadro no `model_bench`).
- Ainda aparece, raro: tranco de braço de um quadro ao trocar recarga por outra ação, e pé ~10 cm dentro da borda de um buraco ao mirar inclinado.

## Cada um corre do seu jeito (26/dez/2026)

- **Capturas:** variantes com o nome `passo:quem` (`run:b`, `run:bm` = espelhada), cortadas em `OTHERS` de `tools/retarget_clips.py`. `ClipLibrary.kind()` devolve o passo sem o sufixo: compare sempre por ele, nunca `== "run"`.
- **Quem usa qual:** `GAITS`, `_roll_gaits` e `_own_gait` em `soldier.gd`. O homem tem o dele (semente do modelo) e às vezes sai diferente. `sprint:c` (abaixado), `limp:b` e `limp:bm` (dobrados) saíram: ele achou "todo torto". Seja qual for a soma de inclinações, `_straight_back` prende o tronco em `RUN_BACK`: ~23° para a frente (32° sob fogo), 3° de lado, 14° de giro. As pernas ficam na linha da corrida por `LEG_LINE`, e a malha delas é posta sobre os ossos por `_true_legs` (`body_mesh.gd`).
- **Jeito do corpo:** `MANNERS` em `soldier_model.gd` (inclinação, ombro, torção, quadril, queixo). Olhada para trás, tropeço, cansaço: `_run_moods` e `_on_the_run`.
- **Mão livre:** `_left_hand` em `weapon_hold.gd` (balança, segura o capacete, segura o bornal). Só no sprint com a arma numa mão.
- **Parado:** 12 posturas (`IDLES_ALL`), troca o peso a cada 9 a 16 s. Homens colocados à mão (menu, estúdio) ficam na sua.
- **Mãos vazias:** médico, arma nas costas ou pistola no coldre. Cinco jeitos em `ARMS_FREE` (`soldier_model.gd`): o da captura, punhos altos, curto e pesado, curvado, cotovelos para trás. As pernas continuam sendo da captura; os braços seguem a mesma fase. Troca a cada 4 a 9 s, quase sempre para o jeito dele.
- **Fuga:** `"rout"` = 1 em pânico, 0,7 recuando ou com a batalha perdida. Quatro jeitos em `ARMS_ROUT`; quase caindo e de um lado para o outro saíram por parecerem tortos. Olha para trás (só com a cabeça) e tropeça mais. Quem ainda tem a arma na mão solta só o braço livre.
- Reprovadas por emenda ruim ou pé sem apoio: `69_13`, `22_01`, `91_*`, `17_03`, `77_15`, `77_29`, `77_32` a `77_34`.

## Peso no movimento (26/dez/2026)

- **Corrida numa mão não aparecia:** `choose()` ainda usava os limites de quando o soldado corria a 3,35 m/s; o sprint de hoje é 2,90. Limites: 1,60 (trote, diagonal) e 2,50 (sprint, uma mão). Mudou `SoldierMoveConfig`? Confira esses dois números.
- `_clip_weight` (`soldier_model.gd`): o que a captura não traz. Quadril que cai e gira a cada passo, ombro ao contrário, corpo inclinado na corrida. As coxas desfazem o giro do quadril, então os pés continuam onde a captura pôs.
- `_hips_up`: andando, a perna de apoio quase estica. `toes` (em `_feet`): o pé da frente desce pelo calcanhar.
- `_leopard`: rastejar com um joelho puxado de lado, depois o outro. As pernas da captura só arrastavam.
- `_heavy_hands`: a arma chega um instante depois do corpo a cada passo e balança um pouco.
- `_worn_sling`: com o fuzil pendurado, a tira passa pelo ombro e a mão segura nela. A tira solta (peça `sling` do glb) some.
- `_ease_arms` tem um teto de giro por passo: os trancos de braço da bancada (`limb jumps`) foram de 43 para 0. Deixe em 0.
- Ao arrancar, `soldier_animator.gd` inclinava para trás e para o lado; agora é para a frente.
- Para ver um ciclo de passos fora da batalha, o modelo precisa de `gait` **e** de andar de verdade; parado no lugar, `_feet` segura os pés e tudo parece errado.

## Fraco ou de fora

- Resolvido (23/dez/2026): a mão do ferrolho vem de baixo e pelo lado, a cabeça sai da coronha e o fuzil desce um pouco; ela passa a 22–30 cm do rosto (era 13–19).
- Resolvido (23/dez/2026): ao deitar e levantar, a metralhadora fica na horizontal ao lado do corpo (antes tombava junto com o quadril e ficava em pé, cano no chão).
- Ferimento no braço direito aparece só na mira tremida; não troca a arma de mão.
- IA contra IA no `village300` continua pendendo para os soviéticos (5×1 em 6 partidas decididas de 8; antes desta mudança, 5×0): quem decide são os tanques.
- Cenário "flanqueado" do Modo Dev ficou mais duro: ~16% de sobreviventes (6 homens contra 9 com MG); subiu para ~24% com as regras de `COVER_ANIMACAO.md`.
- Metralhadora em janela usa a mesma regra da cobertura baixa; não há bipé no parapeito com pose própria.
- Medição por folha de fotos e números; o jogo com mouse e teclado ainda não foi testado por pessoa.

## Ordem em que foi construído

1. Mãos novas com dedos presos aos ossos, nos 9 corpos; axila do uniforme soviético.
2. Armas no Blender (ficha em `docs/modelos/` antes de cada uma), com pontos marcados: punho, mão de apoio, coronha, mira, ferrolho, carregador, bipé.
3. Pegada: a palma vai ao ponto, os dedos fecham na arma, a cabeça vai à mira.
4. Posturas: parado, ritmos, alerta, mira, quadril, ombro, pistola, metralhadora.
5. Mundo: recolher o cano, apoiar na borda, metralhadora só apoiada (mexe na IA e no equilíbrio).
6. Tiro, ferrolho e recarga de cada arma.
7. Estado do soldado na arma.
8. Medir de novo (alvo: palma a até 2 cm, olho a até 2 cm da mira), notas de cover, batalhas, desempenho.

## Notas de cover antes e depois (Modo Dev, nota de 0 a 100)

| Cenário | Antes | Depois |
|---|---|---|
| Avanço sob fogo | 87 | 98 |
| Quina | 67 | 66 |
| Sacos de areia | 78 | 91 |
| Trincheira | 63 | 88 |
| Janela | 78 | 81 |
| Flanqueado | 66 | 42 |

Deitada, a metralhadora ficou mais precisa; a dispersão base subiu para compensar (MG 34 de 1,4 para 1,8; DP-28 de 1,5 para 1,9). Avanço, quina, sacos, trincheira e janela foram medidos antes dessa compensação.

## Dentro dos veículos (30/dez/2026)

- **Tripulação à vista:** `vehicle_crew.gd`, só em veículo aberto. As mãos vão para o volante (que gira) ou para os punhos da arma, pontos medidos no modelo e guardados em `def.men` do `measures.json`.
- **Passageiros:** `vehicle_ride.gd`. Entrar: anda até a porta, espera a vez, sobe, passa por cima, senta. Sair: levanta, passa, desce. Enquanto `holds()` for verdadeiro o veículo fica parado; todo teste que manda andar logo depois do embarque precisa esperar por isso.
- **Sentado:** arma no modo `"sit"` (`weapon_hold.gd`): fuzil em pé entre os joelhos, submetralhadora no colo, mãos nos joelhos se não há arma.
- **Portas e tampas:** `leaves` no `measures.json` (`def`): `[peça, eixo, graus, portas que ela serve]`. As peças `Leaf0`, `Leaf1` são recortadas do casco por `tools/blender/real_vehicles/leaves.py`.
- **Tripulação abandonando:** `crew_out` (30/12/2026). O homem nasce **dentro** do veículo, espera a vez (`inside`), sai pela escotilha (`emerge`) ou do banco (`over`) e percorre cada metro. Nunca o crie no chão com o corpo puxado: é o teleporte que o usuário viu. Nenhum homem pode andar mais de ~0,22 m num tique.
- **Caminhões:** sem lona, homens à vista nos bancos (`tools/blender/real_vehicles/troop_beds.py`). Tripulação usa a porta da cabine (`_cab`).
- **Pular pela lateral:** andando (até `JUMP_BELOW`) ou pegando fogo, ninguém faz fila: `door` -1 ou -2, na altura `side_h`.
- **Depois de pular** (30/12/2026): ele cai, fica de joelho ou agachado um instante (`_tumble`) e sai correndo com os próprios passos. Não volte com `dive_cover` nem com o corpo puxado: deitava torto e deslizava.
- **Vidro, grade e rodas** do Opel e do ZiS-5 são pintura na textura: `tools/blender/real_vehicles/lorry_paint.py`, uma vez depois de assar.
- **Área de acerto = modelo na tela** (pedido do usuário): tudo em `tank.gd` que vira posição no mundo leva `VEHICLE_SCALE`; os dados (`def`, blindagem) ficam em metros reais e o ponto do tiro é dividido por ela em `hit_info`.
- **Voltar ao tanque:** `man_up` (subir, `cross`, `hatch`), ver `IA_COMBATE.md`.
- Quem chega já embarcado usa `embark_soldier(s, true)`, sem a cena de subir.

## Som das armas (31/dez/2026, amostra C escolhida por ele)

- O peso já vem **dentro** de cada gravação (`tools/audio/dress_guns.py`). Rodar sempre a partir das gravações sem corpo (commit `93f1f03`); em cima das prontas, dobra o grave.
- O eco do campo é código: `Sound._after()` espera o fim da rajada e `_roll()` toca um só rolar. Rua e casa seguem com o eco antigo.
- `cap` em `_start()`: perto da câmera todo som bate no teto; tetos iguais deixam o eco tão alto quanto o tiro.
- **Canhões:** ele escolheu a amostra 2 (`tools/audio/tank_takes.py`).
- **Explosões, tanque destruído e ricochete** (versão A, escolhida por ele em 31/12/2026): `tools/audio/blasts.py`. Gravações livres da USC, seis faixas, cada uma levada por uma curva; as curvas são números nossos. A tomada já é inteira: não pôr camada em cima no código.
- **Motores e passos** (aprovados por ele em 31/12/2026): `tools/audio/engines.py` faz parado e andando de 13 tipos (`Tank.RUNS_AS` diz quem usa qual; a velocidade e o peso já vêm na gravação, não acelerar por código); `tools/audio/steps.py` faz `run_<chão>`, `step_<chão>`, `run_gear`, `kit_walk` e `crawl`. Rodar os passos sempre a partir do commit `31db30f`.
- **`build/sounds_local/` (só no PC dele):** pasta que substitui sons por outros do próprio jogador. **Nunca** entra no Git, no exe nem em `assets/`. Som de outro jogo só fica ali.
