# IA de combate (30/dez/2026, falta o usuário avaliar)

Pedido dele: inimigos passavam um ao lado do outro sem atirar. Escolhas: encontro = para e atira; homens do jogador reagem e depois seguem a ordem; de perto há corpo a corpo, queima-roupa, susto e rendição; o inimigo trabalha em grupo, embosca, procura e recua.

## O homem (`scripts/units/soldier.gd`)

- `_meet`: em marcha e com inimigo visível perto (`MEET`, `MEET_CLOSE`), para com o caminho guardado (`halted`), atira e retoma. `_shelter` corre para uma cobertura e lembra o destino (`_resume`). `is_moving()` é falso enquanto `halted`.
- Ordem do jogador no meio do tiroteio vale: `_go_free` dá 3 s sem parar.
- `_close_quarters` (até 14 m): susto conforme a experiência (`shocked_until`), pistola se o carregador acabou, carga (`charging`) sem munição ou se for corajoso. `_grapple` começa o duelo.
- `scripts/units/melee.gd`: o duelo (estocada, coronhada, defesa); poses em `weapon_hold.gd` (`BLOWS`) e `soldier_model.gd` (`_fight`, `_fix_bayonet`).
- Sob fogo (`_shot_at`): ziguezague (`_weave`), corrida mais rápida e lances em dupla (`_my_bound`: um deitado atirando, outro correndo; `_send_on` dá o tapa no ombro).
- `_may_fall`: queda rara de corpo inteiro, mais provável cansado, carregado ou na lama. A ordem continua.
- `_land_in_cover`: desliza de joelhos atrás de muro baixo, se joga sob fogo pesado; `_slam` bate as costas no muro alto.
- `_update_fear`: novato congela (`frozen_until`); quem está ao lado e calmo o sacode. O tremor sai de `p["fear"]` no `soldier_model.gd`.

## O grupo (`scripts/ai/squad_commander.gd`)

- Modos: `advance`, `engage`, `ambush`, `retreat`. Emboscada só se ninguém atirou neles e quase ninguém foi visto; abre fogo a `SPRING` metros.
- `_send_round`: um grupo livre dá a volta enquanto o outro segura. `_look_about`: vasculha três pontos em volta do último contato. `_fall_back`: recua por metades, com fumaça, até o grupo amigo mais próximo.

## Tanque largado

Tripulação que saiu sem fogo volta quando se acalma (`own_tank` no soldado, `can_recrew`/`take_post` em `tank.gd`). O jogador também pode mandar homens a pé: botão direito no tanque. Dois a bordo bastam para ele voltar à luta.

## Medir

Batalhas de IA contra IA de 480 s em três sementes ficaram em 478×450, 417×491 e 419×468 pontos. Mudou alguma regra? Confira se os homens não ignoram inimigo visível por mais de alguns segundos e se a partida não ficou parada.
