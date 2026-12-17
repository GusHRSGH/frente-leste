# Roteiro de mocap: Frente Leste 1941

Este roteiro lista todas as animações que o soldado do jogo faz hoje no código, mais as que estão no questionário mas ainda não existem.

Cada linha é um clipe para gravar. A coluna **Código** diz onde aquilo é usado no jogo, para o Claude saber onde encaixar cada clipe.

---

## 1. O app: Rokoko Vision (grátis)

- **O que é:** um site de mocap por vídeo, então funciona com Android ou iPhone. Você grava com a câmera normal do celular e manda o vídeo pelo navegador (do PC ou do próprio celular).
- **Onde:** rokoko.com/products/vision. Precisa criar uma conta grátis; essa parte é contigo.
- **Plano grátis:**
  - 1 câmera.
  - Exporta em **FBX**, que é o formato que eu preciso.
  - Limite de **~15 s por clipe**. Por isso todos os clipes daqui têm 15 s ou menos.
  - As fontes divergem sobre existir também um limite por mês. Confira na página de preços antes de gravar tudo.
- **Plano B no iPhone:** o app **MoCáp** é grátis e exporta BVH, mas guarda só 2 gravações no histórico grátis. Exporte cada uma logo depois de gravar.
- **Plano C:** o **Rush Motion** (iPhone) é grátis até 20 s por take e exporta BVH. Tem review reclamando de esqueleto torto.

## 2. Como gravar (leia antes, faz MUITA diferença)

1. **Celular parado**, num tripé ou apoiado em livros, na horizontal, a uns 3–4 m de você e na altura do quadril.
2. **Corpo inteiro no quadro o tempo todo**, pés incluídos. Se o pé sair do quadro, a animação daquele pé vira lixo.
3. **Ângulo de 3/4** (uns 45° de lado), não de frente. Com uma câmera só, de frente ele erra a profundidade.
4. **Roupa justa e de cor diferente do fundo.** Nada de moletom largo nem casaco. Boa luz, sem contraluz.
5. **Comece e termine cada clipe parado em pé, braços relaxados, por 1 segundo.**
6. **Para os loops** (andar, correr, rastejar), atravesse a cena na diagonal e faça pelo menos 3–4 ciclos completos. Eu recorto um ciclo limpo.
7. **No chão** (deitado, rastejando), baixe o celular para uns 50 cm do chão e se afaste um pouco. Use um colchonete ou tapete. Joelho e cotovelo agradecem.
8. **Peso realista:** mova-se como se o equipamento pesasse 20 kg. Esse é o segredo da "sensação Defilade": antecipação antes de cada movimento e inércia no fim.
9. **Grave cada clipe 2 vezes.** Eu escolho a melhor.
10. **Nome do arquivo:** só o ID mais um nome curto, tipo `L03_corrida_fuzil.fbx`.

### Adereços (props)

| Arma | Use | Tamanho real |
|---|---|---|
| Fuzil (Kar98k, Mosin, SVT) | cabo de vassoura | ~1,1–1,2 m |
| Submetralhadora (MP40, PPSh) | pedaço de pau, régua grande ou rodo sem a borracha | ~0,8 m |
| Metralhadora (MG34, DP-28) | vassoura + mochila pesada no ombro | ~1,2 m, pesada (12 kg) |
| Pistola (Luger, TT) | controle remoto ou celular velho | pequena |
| Granada alemã (cabo) | colher de pau | ~35 cm |
| Granada soviética | garrafinha ou lata | pequena |

### O que NÃO precisa gravar (fica no código)

- **Mirar no alvo.** O código vira o tronco e a arma para onde está o inimigo.
- **Recuo de cada tiro.**
- **Pé se ajustando ao terreno** (IK).
- **Dedos e rosto.** Mocap de celular não pega isso direito.
- **Morte com ragdoll.** É física: o corpo cai sozinho conforme o tiro.
- **O "corpo curvado" de moral baixa e supressão.** Vira uma camada por cima de qualquer clipe.

---

## 3. Prioridades

- **A:** o essencial. Sem isso o boneco não anda nem atira. **Comece por aqui.**
- **B:** deixa rico: variações por arma, reações, ferido.
- **C:** coisas que o jogo ainda **não tem**. Gravar agora adianta o trabalho, mas eu vou precisar programar a mecânica.

> **Sugestão honesta:** grave primeiro só o **Lote Piloto** (seção 15): 5 clipes. Me manda, eu monto o adaptador e você vê no jogo se ficou bom. Só depois você grava o resto. Evita gravar 150 clipes e descobrir que o ângulo estava errado.

---

## 4. Calibração

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| C01 | T-pose | Em pé, braços abertos na horizontal, palmas pra baixo, olhando pra frente. Grave **no começo de cada sessão**. | 5 s | – | A | retarget |
| C02 | A-pose | Igual, com os braços a 45° pra baixo | 5 s | – | A | retarget |

## 5. Parado (idle)

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| I01 | Parado com fuzil | Em pé, fuzil nas duas mãos em diagonal na frente do corpo (porte de prontidão); troca o peso de um pé pro outro, respira, olha em volta | 12 s | sim | A | `stand` + `carry` |
| I02 | Parado com fuzil a tiracolo | Fuzil pendurado no ombro, mãos livres, relaxado | 12 s | sim | B | `stand` + `slung` |
| I03 | Parado com submetralhadora | SMG na frente do peito, cano pra baixo | 12 s | sim | A | `stand` + `carry` (smg) |
| I04 | Parado com metralhadora | MG apoiada no ombro ou segurada pela alça, pesada | 12 s | sim | B | `stand` + `carry` (mg) |
| I05 | Parado oficial | Pistola no coldre, mão no cinto, postura ereta e confiante | 12 s | sim | B | `officer` |
| I06 | Agachado parado | Agachado, joelho direito quase no chão, fuzil baixo | 12 s | sim | A | `crouch` + `low` |
| I07 | Ajoelhado parado | Um joelho no chão, fuzil no colo | 12 s | sim | A | `kneel` |
| I08 | Deitado parado | De barriga pra baixo, fuzil apoiado nos antebraços, cabeça levantada olhando | 12 s | sim | A | `prone` + `prone_carry` |
| I09 | Parado nervoso | Como o I01, mas olhando rápido pros lados, ombros encolhidos | 12 s | sim | B | moral baixa |
| I10 | Encolhido sob fogo | Agachado, cabeça afundada nos ombros, se encolhendo como se balas passassem perto | 12 s | sim | B | `suppression` alta |
| I11 | Deitado sob fogo | Deitado, cara colada no chão, mão no capacete | 10 s | sim | B | pinned + `prone` |

## 6. Locomoção (loops)

Para cada uma: atravesse a cena na diagonal, com 3–4 ciclos completos.

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| L01 | Andar com fuzil | Passo de patrulha, fuzil em porte | 12 s | sim | A | `stand` + moving, vel. baixa |
| L02 | Andar rápido com fuzil | Passo apressado, sem correr | 12 s | sim | A | vel. média |
| L03 | Correr com fuzil | Corrida de combate, fuzil nas duas mãos | 10 s | sim | A | vel. alta |
| L04 | Sprint com fuzil | Correndo com tudo, fuzil numa mão balançando | 8 s | sim | A | vel. máxima |
| L05 | Andar com SMG | – | 12 s | sim | B | smg |
| L06 | Correr com SMG | – | 10 s | sim | B | smg |
| L07 | Andar com MG | Peso no ombro, passo mais curto | 12 s | sim | B | mg |
| L08 | Correr com MG | Pesado, desajeitado | 10 s | sim | B | mg |
| L09 | Andar oficial | Pistola na mão ou no coldre, olhando pros lados | 12 s | sim | B | officer |
| L10 | Correr oficial | – | 10 s | sim | B | officer |
| L11 | Andar agachado | Agachado, fuzil baixo, passos curtos e rápidos | 12 s | sim | A | `crouch` + moving |
| L12 | Rastejar | Rastejo de cotovelos e joelhos (estilo leopardo), fuzil nos braços | 15 s | sim | A | `crawl` |
| L13 | Andar de costas | Andando pra trás, fuzil apontado pra frente | 10 s | sim | B | recuar atirando |
| L14 | Andar de lado, esquerda | Passo cruzado, fuzil mirando pra frente | 10 s | sim | C | (novo) strafe |
| L15 | Andar de lado, direita | – | 10 s | sim | C | (novo) strafe |
| L16 | Mancando (perna esquerda ferida) | Arrastando a perna esquerda, mão nela | 12 s | sim | B | `wound: leg_l` |
| L17 | Mancando (perna direita ferida) | – | 12 s | sim | B | `wound: leg_r` |
| L18 | Andar segurando o braço esquerdo | Braço esquerdo ferido colado no corpo, fuzil só na direita | 12 s | sim | B | `wound: arm_l` |
| L19 | Andar segurando o braço direito | – | 12 s | sim | B | `wound: arm_r` |
| L20 | Correr em pânico | Sem arma (ou largando), mãos no capacete, olhando pra trás | 10 s | sim | B | `panic` |
| L21 | Recuar correndo | Correndo agachado, olhando pra trás por cima do ombro | 10 s | sim | B | RETREATING |

## 7. Transições

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| T01 | Em pé → agachar | Com fuzil | 3 s | – | A | stand→crouch |
| T02 | Agachado → levantar | – | 3 s | – | A | crouch→stand |
| T03 | Em pé → ajoelhar | – | 3 s | – | B | stand→kneel |
| T04 | Ajoelhado → levantar | – | 3 s | – | B | kneel→stand |
| T05 | Se jogar no chão parado | De pé, mergulha pro chão protegendo o fuzil, apoia nas mãos e deita | 4 s | – | A | stand→prone (dive) |
| T06 | Se jogar no chão correndo | Correndo e se jogando pra frente (o famoso "abaixa!") | 5 s | – | A | dive |
| T07 | Deitado → levantar | Empurra o chão, fica de joelhos, levanta, pesado | 4 s | – | A | prone→stand |
| T08 | Deitado → agachado | – | 3 s | – | B | prone→crouch |
| T09 | Agachado → deitar | – | 3 s | – | B | crouch→prone |
| T10 | Virar 90° esquerda (parado) | Pés acompanhando o giro | 3 s | – | B | giro |
| T11 | Virar 90° direita | – | 3 s | – | B | giro |
| T12 | Virar 180° | – | 3 s | – | B | giro |
| T13 | Começar a correr | De parado até correndo, com inclinação pra frente | 4 s | – | B | início com inércia |
| T14 | Parar de correr | Freando com inércia, um passo extra | 4 s | – | B | parada com inércia |
| T15 | Pular muro baixo | Corre, apoia uma mão no muro (use uma cadeira ou caixa de ~70 cm), passa as pernas por cima e aterrissa | 6 s | – | A | vault |

## 8. Combate com armas

Fuzil de ferrolho: Kar98k e Mosin (mesmo movimento, a Mosin é um pouco mais comprida).

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| W01 | Levantar o fuzil e mirar, em pé | Do porte até a coronha no ombro, bochecha encostada | 3 s | – | A | carry→aim |
| W02 | Mirando em pé (segurar) | Mira parada, respirando, leve balanço | 8 s | sim | A | `aim` |
| W03 | Tiro + ferrolho em pé | Atira (pequeno tranco), mão direita abre o ferrolho: sobe, puxa, empurra, desce. Volta a mirar. Repita 3× | 12 s | – | A | `on_fire` + bolt |
| W04 | Mirar + tiro + ferrolho agachado | – | 12 s | – | A | crouch aim |
| W05 | Mirar + tiro + ferrolho ajoelhado | – | 12 s | – | B | kneel aim |
| W06 | Mirar + tiro + ferrolho deitado | – | 12 s | – | A | `prone_aim` |
| W07 | Recarregar com pente, em pé | Abre o ferrolho, pega o pente na cartucheira da cintura, encaixa em cima, empurra as balas com o polegar, fecha o ferrolho (~4 s reais) | 8 s | – | A | reload rifle |
| W08 | Recarregar com pente, ajoelhado | – | 8 s | – | B | reload rifle |
| W09 | Recarregar com pente, deitado | Rola um pouco de lado pra alcançar a cartucheira | 8 s | – | A | reload rifle prone |
| W10 | Abaixar a arma (sair da mira) | – | 2 s | – | B | aim→carry |

Fuzil semiautomático (SVT-40):

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| W11 | SVT: 3 tiros seguidos em pé | Sem ferrolho, recuo mais rápido | 6 s | – | C | svt |
| W12 | SVT: trocar carregador | Carregador destacável por baixo | 8 s | – | C | svt reload |

Submetralhadoras:

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| W13 | SMG: mirar e rajada em pé | Rajada curta: o corpo segura a vibração, o cano sobe um pouco | 8 s | – | A | smg aim |
| W14 | SMG: rajada da cintura | Atirando da cintura, avançando | 8 s | – | B | smg low |
| W15 | SMG: rajada agachado | – | 8 s | – | B | – |
| W16 | SMG: rajada deitado | – | 8 s | – | B | – |
| W17 | MP40: trocar carregador em pé | Aperta o botão, tira o pente reto, pega outro no bolso do peito, encaixa, puxa o ferrolho (~3 s) | 6 s | – | A | reload smg |
| W18 | PPSh: trocar tambor em pé | Tambor pesado: segura embaixo, tira girando, encaixa, puxa o ferrolho (~5 s) | 8 s | – | A | reload smg (ppsh) |
| W19 | MP40: trocar carregador deitado | – | 8 s | – | B | – |
| W20 | PPSh: trocar tambor deitado | – | 8 s | – | B | – |

Metralhadoras:

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| W21 | MG: deitar e armar o bipé | Corre, deita, abre o bipé, se ajeita atrás da arma | 6 s | – | A | `mg_deployed` |
| W22 | MG: atirando deitado | Ombro firme, corpo vibrando, rajadas | 10 s | sim | A | prone_aim mg |
| W23 | MG34: trocar fita deitado | Abre a tampa, tira a fita, põe a nova, fecha a tampa, engatilha | 10 s | – | A | reload mg |
| W24 | DP-28: trocar prato deitado | Tira o prato de cima girando, encaixa o novo | 8 s | – | B | reload mg (dp) |
| W25 | MG: atirar em pé da cintura | Desesperado, segurando pela alça | 8 s | – | C | (novo) |
| W26 | MG: levantar e desmontar | Fecha o bipé, levanta com a arma | 5 s | – | B | sair do deploy |

Pistola:

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| W27 | Pistola: sacar do coldre | – | 3 s | – | B | pistol |
| W28 | Pistola: mirar e atirar em pé | Uma mão, ou duas | 8 s | – | B | pistol aim |
| W29 | Pistola: trocar carregador | – | 6 s | – | B | reload pistol |
| W30 | Pistola: atirar agachado | – | 8 s | – | C | – |

## 9. Granadas

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| G01 | Granada alemã em pé | Tira do cinto, desenrosca a tampa da base, puxa a cordinha, arma o braço atrás e arremessa por cima, acompanhando com o corpo | 6 s | – | A | `throw` |
| G02 | Granada soviética em pé | Tira do bolso, arma e arremessa | 6 s | – | A | `throw` |
| G03 | Granada agachado | Arremesso mais curto, sem levantar tudo | 6 s | – | B | throw crouch |
| G04 | Granada ajoelhado | – | 6 s | – | B | – |
| G05 | Granada deitado | Rola de lado e lança por cima | 6 s | – | A | `throw_prone` |
| G06 | Devolver granada inimiga | Vê a granada no chão, corre, pega e joga de volta rápido | 5 s | – | B | `thrown_back` |
| G07 | Granada anticarro (feixe) | Mais pesada: balança o braço e lança em arco curto, depois se joga no chão | 7 s | – | B | arma anticarro |

## 10. Reações

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| R01 | Tiro no peito (de frente), aguenta | Tranco pra trás, cambaleia, se recupera | 3 s | – | B | `hit(torso)` |
| R02 | Tiro nas costas, aguenta | Tranco pra frente | 3 s | – | B | `hit(torso)` |
| R03 | Tiro no braço esquerdo | Gira o ombro, leva a mão no braço | 3 s | – | B | `hit(arm_l)` |
| R04 | Tiro no braço direito | – | 3 s | – | B | `hit(arm_r)` |
| R05 | Tiro na perna esquerda | O joelho cede, quase cai | 3 s | – | B | `hit(leg_l)` |
| R06 | Tiro na perna direita | – | 3 s | – | B | `hit(leg_r)` |
| R07 | Bala passando perto | Encolhe, abaixa a cabeça, olha pro lado do tiro | 3 s | – | B | supressão |
| R08 | Explosão perto, atordoado | Cambaleia, mão no ouvido, desorientado | 6 s | – | B | `dazed` |
| R09 | Ferido caindo de lado | Começa a cair (o ragdoll continua) | 2 s | – | C | `fall` (vivo) |
| R10 | Morte: cai de joelhos | Joelhos cedem e tomba pra frente. Só o início; a física termina. **Grave no colchão!** | 3 s | – | C | morte variada |
| R11 | Morte: gira e cai | – | 3 s | – | C | morte variada |

## 11. Ferido no chão (`down`)

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| D01 | Ferido na barriga | Deitado de costas, mão apertando a barriga, se contorcendo | 15 s | sim | A | `down`, wound torso |
| D02 | Ferido na perna esquerda | Deitado, segurando a coxa | 15 s | sim | B | `down`, leg_l |
| D03 | Ferido na perna direita | – | 15 s | sim | B | `down`, leg_r |
| D04 | Ferido no braço | Segurando o braço junto ao peito | 15 s | sim | B | `down`, arm |
| D05 | Ferido na cabeça | Mão na testa, meio grogue | 15 s | sim | B | `down`, head |
| D06 | Pedindo ajuda | Deitado, levanta um braço e acena chamando (grite pra ficar natural) | 10 s | sim | A | `calling` |
| D07 | Rastejando de costas | Empurrando com os calcanhares e cotovelos | 15 s | sim | A | `down` + moving |
| D08 | Rastejando de bruços, ferido | Rastejo lento, uma mão no ferimento | 15 s | sim | B | `crawl` + wound |
| D09 | Ferido levantando de novo | Depois de tratado: se apoia e levanta devagar | 5 s | – | B | recover |
| D10 | Sendo arrastado (passivo) | Deitado mole, braços pra cima, deixando alguém te puxar pela gola (se tiver ajudante) | 10 s | sim | C | `dragged` |

## 12. Médico, apoio e moral

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| M01 | Médico enfaixando | Ajoelhado ao lado de alguém deitado (use uma almofada), enrolando bandagem com as duas mãos | 15 s | sim | A | `treat` |
| M02 | Médico chegando e ajoelhando | Corre agachado, cai de joelhos ao lado do ferido | 4 s | – | B | chegada |
| M03 | Agarrar a gola | Abaixa, agarra a "gola" com as duas mãos e começa a puxar | 3 s | – | B | início do `drag` |
| M04 | Arrastar ferido de costas | Curvado, andando pra trás puxando peso (puxe uma mochila pesada ou um saco) | 15 s | sim | A | `drag` |
| M05 | Soltar o ferido | – | 3 s | – | B | fim do `drag` |
| M06 | Revistar corpo (pegar munição) | Ajoelha ao lado, mexe nos bolsos, pega e guarda | 6 s | – | B | `scavenge` |
| M07 | Se render | Larga a arma, levanta as mãos, cabeça baixa | 4 s | – | A | `surrender` (entrada) |
| M08 | Rendido parado | Mãos pra cima, nervoso, olhando em volta | 12 s | sim | A | `surrender` |
| M09 | Rendido de joelhos | Ajoelha com as mãos na cabeça | 10 s | sim | C | (novo) |
| M10 | Pânico parado | Agachado, mãos no capacete, balançando | 12 s | sim | B | `panic` |
| M11 | Oficial: "avançar!" | Andando, braço esquerdo acena pra frente gritando | 4 s | – | A | sinal do oficial |
| M12 | Oficial: apontar direção | Aponta com o braço esticado | 3 s | – | B | ordem |
| M13 | Oficial: "abaixem!" | Braço abaixando com a palma pra baixo | 3 s | – | C | (novo) |
| M14 | Gritar ordem | Mão em concha na boca | 3 s | – | C | `shout` |

## 13. Tanquistas

| ID | Animação | Como gravar | Dur. | Loop | Prio | Código |
|---|---|---|---|---|---|---|
| K01 | Sair da escotilha | Empurra o corpo pra cima com os braços, passa a perna e pula do tanque (use uma cama ou um sofá como tanque) | 6 s | – | B | `spawn_crewman` |
| K02 | Tanquista em chamas | Corre se debatendo, batendo no corpo, e se joga e rola no chão | 10 s | – | B | `set_burning` |
| K03 | Tanquista com pistola correndo | – | 10 s | sim | C | crew |
| K04 | Comandante na escotilha com binóculo | Da cintura pra cima, olhando pelo binóculo, virando | 12 s | sim | C | (novo) |

## 14. Coisas que o jogo ainda não tem (prioridade C)

Estão no seu questionário, mas eu ainda preciso programar a mecânica. Gravar já adianta.

| ID | Animação | Como gravar | Dur. | Loop | Prio |
|---|---|---|---|---|---|
| X01 | Coronhada | Gira o fuzil e acerta com a coronha | 3 s | – | C |
| X02 | Estocada de baioneta | Avança com o fuzil, estoca e puxa | 3 s | – | C |
| X03 | Encostar no muro | De costas pra parede, fuzil na frente | 10 s | sim | C |
| X04 | Espiar pela esquerda e atirar | Do X03: sai pela quina, atira, volta | 8 s | – | C |
| X05 | Espiar pela direita e atirar | – | 8 s | – | C |
| X06 | Atirar da janela | Fuzil apoiado no parapeito (use uma mesa) | 10 s | – | C |
| X07 | Deitado na borda da trincheira | Apoiado na borda, atirando | 10 s | – | C |
| X08 | Pular dentro da trincheira | – | 4 s | – | C |
| X09 | Auxiliar da MG: alimentar a fita | Deitado ao lado, segurando e guiando a fita | 12 s | sim | C |
| X10 | Auxiliar da MG: trocar o cano | Destrava, tira o cano quente com uma luva, põe o novo | 10 s | – | C |
| X11 | Carregador de munição | Andando com duas caixas pesadas, uma em cada mão | 12 s | sim | C |
| X12 | Oficial com binóculo, em pé | – | 10 s | sim | C |
| X13 | Morteiro: pôr a granada no tubo | Ajoelhado, solta a granada no tubo e se abaixa tapando os ouvidos (Fatia 2) | 5 s | – | C |
| X14 | Fuzil anticarro deitado | Atirar com tranco forte e recarregar (Fatia 2) | 10 s | – | C |

---

## 15. Lote Piloto (grave ESTE primeiro)

São 5 clipes que testam tudo o que importa no adaptador: em pé, chão, loop, mãos na arma e transição.

1. **C01**: T-pose
2. **I01**: parado com fuzil
3. **L03**: correr com fuzil
4. **T05**: se jogar no chão
5. **W03**: tiro + ferrolho em pé

Coloque os `.fbx` na pasta `docs/mocap/clipes/` do projeto (ou me mande zipado) e me avise.

## Resumo

| Grupo | Clipes | Só prioridade A |
|---|---|---|
| Calibração | 2 | 2 |
| Parado | 11 | 5 |
| Locomoção | 21 | 6 |
| Transições | 15 | 6 |
| Armas | 30 | 13 |
| Granadas | 7 | 3 |
| Reações | 11 | 0 |
| Ferido | 10 | 3 |
| Médico, apoio e moral | 14 | 5 |
| Tanquistas | 4 | 0 |
| Ainda não existe | 14 | 0 |
| **Total** | **139** | **43** |
