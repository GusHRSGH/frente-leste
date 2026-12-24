![OSTFRONT](.github/ostfront.png)

<p align="center">Estratégia em tempo real na Frente Oriental · Godot 4.3 · Em desenvolvimento</p>

[Como jogar](#como-rodar) · [Controles](#controles) · [Campo de batalha](#o-campo-de-batalha) · [Mecânicas](#mecânicas) · [Mods](#mods)

Em Ostfront, você comanda a infantaria e os blindados alemães ou soviéticos. Antes de atravessar uma estrada, escolha de onde seus soldados vão dar cobertura. Ao posicionar um tanque, leve em conta o ângulo da blindagem e o que a tripulação consegue enxergar.

O campo de batalha tem o aspecto de uma maquete em movimento. Os soldados usam animações por captura de movimento, e a simulação física determina quais obstáculos detêm os disparos.

## Como rodar

**Windows** · Se você já tem uma versão compilada, abra o executável da distribuição. Este repositório contém o projeto para abrir no Godot.

**Pelo Godot (pra mexer no projeto):**

1. Baixe o **Godot 4.3** (versão padrão, não precisa da .NET): https://godotengine.org/download/archive/4.3-stable/
2. Descompacte esta pasta em qualquer lugar.
3. Abra o Godot, clique em **Import**, escolha o arquivo `project.godot` desta pasta e clique em **Import & Edit**.
4. Aperte **F5** (ou o botão de play no canto superior direito).

Na primeira abertura o Godot importa o projeto, o que leva alguns segundos.

## Menu, opções e pausa

O jogo abre num **posto de comando**, visto de cima, com a hora do dia sorteada (entardecer, noite ou amanhecer). Qualquer tecla desce a câmera até a **mesa de mapa**, e os papéis em cima dela são o menu (mouse, ou setas + Enter; Esc volta a subir):

- **PLAY** (ordem do dia): entra direto na batalha com as últimas escolhas, que estão escritas no papel.
- **CUSTOMIZE:** mapa, modo, lado, dificuldade, clima, tamanho da força e tanques. Hoje só o **Eastern Sector** está liberado; os outros mapas aparecem como "coming soon".
- **SANDBOX:** monta a batalha do teu jeito: mapa (ou o gerador de mapas), as tropas e os tanques de cada lado.
- **WATCH BATTLE:** IA contra IA, modo espectador. A velocidade muda como na batalha normal.
- **NEWS** (telegrama): o que mudou na versão.
- **FIELD MANUAL, CREDITS** e **DEV MODE:** nas tiras de papel do canto. O Dev Mode é a bancada de testes; veja "Modo Dev".
- **Opções:** Vídeo (janela/tela cheia, tamanho, sombras, escala da interface, limite de FPS, detalhe dos soldados), Áudio (geral, efeitos, ambiente, música e a música do menu: Elegy, Lacrimosa, Chorus ou as três se alternando, que é o padrão), Jogo (idioma, velocidade da câmera, ajuda, registro de eventos, pausar quando um homem cai, pausar quando aparece tanque inimigo) e **Teclas** (clica na tecla e aperta a nova; se ela já era de outra ação, as duas trocam). Tudo é salvo sozinho.
- **Idioma:** inglês (padrão) ou português, troca na hora, até no meio da batalha (o registro de eventos já mostrado também muda). Os gritos dos soldados continuam em alemão e russo.

**Dificuldade** mexe em três coisas do inimigo: qualidade da tropa (experiência e moral), tamanho da força (Fácil: um tanque a menos; Difícil: um grupo a mais) e esperteza (com que frequência os comandantes de grupo reavaliam a situação e tentam flanquear).

**Esc** no meio da partida abre o menu de pausa: Continuar, Opções, Reiniciar, Voltar ao menu, Sair. Pra tirar a seleção, clica no chão vazio.

No fim da batalha aparece o **relatório**: vitória/derrota e o motivo, baixas dos dois lados, feridos salvos e que sangraram, fugas e rendições, precisão, granadas, tiros de tanque (acertos e perfurações), o destino de cada tanque e o melhor combatente de cada lado. Botões: Revanche, Menu e "Ver o campo" (Esc mostra/esconde o relatório).

## Controles

As teclas abaixo são as padrão; todas (menos números, Esc e mouse) podem ser trocadas em Opções → Teclas.

| Tecla | Ação |
| --- | --- |
| Clique esquerdo / arrastar | Seleciona soldado / caixa de seleção (Shift adiciona) |
| 1 a 9 | Seleciona pelo número do cartão: primeiro os grupos, depois os tanques (duas vezes centraliza a câmera). Clique direito no chão move o tanque; em tanque ou soldado inimigo, manda ele atirar ali |
| ` (crase) | Seleciona o esquadrão todo |
| Clique nos cartões (canto inferior esquerdo) | Seleciona o grupo/tanque do cartão (duas vezes centraliza; Shift adiciona) |
| Arrastar com o botão direito | Os selecionados formam uma linha ao longo do traço, na mesma ordem esquerda-direita em que estão (ninguém cruza o caminho do outro) |
| Shift + clique direito | Adiciona um ponto de rota: eles terminam a ordem atual e seguem pro próximo (só o último ponto termina em cobertura) |
| B | Painel de reforços (modo Captura de pontos) |
| T | Assume o comando do tanque selecionado (T ou Esc de novo devolve pra IA). Veja "Dirigir tanque" |
| N | Painel de apoio de fogo: barragem de morteiro, de obus e cortina de fumaça. Escolhe o item e clica no alvo |
| M | Mostra/esconde o minimapa. Clique esquerdo nele move a câmera; clique direito manda os selecionados pra lá |
| Esc | Menu de pausa (clicar no chão vazio tira a seleção) |
| Clique direito no chão | Move; ao chegar, os soldados procuram cobertura sozinhos |
| Clique direito em inimigo visível | Fogo concentrado nele |
| G | O soldado selecionado mais perto lança granada onde está o cursor. Com um morteiro selecionado, pede uma missão de 4 disparos ali |
| Z / X / C / V | Em pé / agachado / deitado / postura automática |
| H | Segurar posição (não procura cobertura sozinho) |
| J | Cavar posição: os selecionados cavam onde estão, virados pro inimigo. J de novo para. Pra cavar em outro lugar, use DIG IN na roda de ordens |
| Espaço | Pausa (dá pra dar ordens pausado) |
| WASD ou setas | Move a câmera (o mouse encostado na borda da tela também; dá pra desligar em Opções → Jogo) |
| Q / E | Gira a câmera |
| Roda do mouse | Zoom |
| F | A câmera segue o soldado selecionado |
| Segurar o botão direito | Abre a roda de ordens; solta em cima da ordem |
| F3 | Painel de desempenho |
| F1 | Esconde a ajuda |
| R | Reinicia |
| - / = | Batalha mais lenta / mais rápida: ½x, 1x, 2x, 4x (ou os botões no canto superior esquerdo) |

**Velocidade da batalha:** ½x, 1x, 2x e 4x. Dá pra trocar a qualquer hora, e a pausa guarda a velocidade escolhida. Quando o inimigo aparece depois de um tempo quieto (ou surge um tanque), ela volta sozinha pra 1x; isso se desliga em Opções → Jogo. No 4x o jogo dá passos maiores na simulação, então 2x é o mais fiel; se o PC não acompanhar, a batalha anda mais devagar em vez de travar a imagem.

**Modos de jogo** (em CUSTOMIZE):

| Modo | O que é |
| --- | --- |
| Platoon Battle | Pelotão contra pelotão: quebra o inimigo antes que ele te quebre |
| Capture Points | Cinco bandeiras, reforços e partida longa |
| Hold the Line | Tu defende a vila contra ondas (5, 6 ou 7 pela dificuldade), cada uma de uma direção e mais forte. Quebrar uma onda dá pontos |
| Last Stand | A mesma defesa, sem fim. O recorde de ondas fica salvo |
| Breakthrough | Tomar três linhas em sequência contra o relógio. Cada linha dá tempo e pontos |
| Defence in Depth | O contrário: segurar as três linhas até o tempo do inimigo acabar |
| The Crossing | Um objetivo no meio do mapa; ganha quem segurar 4 minutos no total |
| Meeting Engagement | Os exércitos chegam em três levas e disputam três bandeiras |
| Encircled | Tu está cercado: passa metade dos homens pela linha EXIT, com inimigo na frente e atrás |
| Raid | Explodir três depósitos. Fica com homens no círculo pra armar a carga e sai: o pavio dura 10 s. A primeira explosão acorda o inimigo |
| Armour Clash | Só tanque contra tanque, com 2600 pontos e até 7 por lado |

**Pelotão contra pelotão, montado por ti:** no menu, cada lado tem 1500 pontos. Clique num cartão põe uma unidade, botão direito tira; *Auto* sorteia, *Clear* limpa. O que sobrar vira reserva para usar na batalha. O inimigo monta um exército de valor parecido (80%, 100% ou 120% do teu, conforme a dificuldade).

Na fase de posicionamento, clica num cartão e depois dentro da tua zona (linha tracejada) para pôr a unidade no chão; Shift continua com o mesmo cartão, botão direito desiste. Ordens dentro da zona movem os homens na hora. Depois que a batalha começa, a unidade comprada chega pela borda do mapa.

**Casas:** no *Setor Leste* as khatas e casas de toras têm porta, janelas e chão de verdade. Botão direito em cima da casa manda o grupo entrar; a casa abre enquanto houver gente dentro. Parede para bala, janela não. Igreja, celeiro e galpão continuam fechados.

A partida **começa pausada** (fase de posicionamento): dá as ordens iniciais e aperta Espaço.

Os teus soldados só andam quando tu manda, mas resolvem sozinhos o resto: cobertura, granada, resgate, curativo. Os grupos inimigos avançam cada um pela sua faixa do mapa e vão ajudar onde o pelotão deles fizer contato. Os tanques acompanham a infantaria sozinhos (ficam um pouco atrás, de vigia), caçam os tanques inimigos e só recebem ordem se tu quiser dar. Com os tanques na mesa, uma partida dura em média uns 3 a 5 minutos de jogo.

## Movimento e animação

- **O passo move o soldado:** ele avança só o que a pessoa filmada avançou, e o pé apoiado fica travado no chão. Por isso o ritmo é mais lento e pesado: demora pra arrancar e pra frear.
- **Virar:** curva leve ele faz correndo; curva fechada ele freia, gira pisando e arranca de novo.
- **Atirar da cobertura:** atrás de cobertura baixa ele sobe com a arma baixa, leva ao ombro, atira, olha o resultado e desce. Na quina, dá um passo pro lado, atira e volta.
- **Escondido não enxerga:** ele espia de tempos em tempos, e aí a cabeça pode ser atingida.
- **Sinais:** o líder faz o gesto e o grupo (3 ou mais) obedece junto, logo depois.
- **A arma nas mãos:** cada soldado segura do seu jeito parado (na diagonal, baixa ou no ombro) e muda com o ritmo: baixa andando, na diagonal no trote, numa mão só na corrida. Com inimigo por perto a arma sobe a meia altura; pra atirar ele encosta a bochecha e olha pela mira. Cansaço, medo, ferimento no braço e inexperiência fazem a mira balançar. De frente pra parede ou com colega na linha, ele recolhe o cano.
- **Cavar posição (J):** cada soldado abre o próprio buraco com a pá, em uns 45 segundos. Com metade pronta já protege quase tanto quanto inteiro. Ele para de cavar pra atirar ou se abaixar e continua quando acalma; se tu mandar andar, ele larga, e o buraco fica pra quem quiser usar. Obus em cima ou tanque passando tapa o buraco. A IA também cava quando segura uma bandeira sem cobertura.
- **Metralhadora e fuzil anticarro só atiram apoiados:** deitado no bipé ou em cima do muro, da janela ou dos sacos de areia. Em pé ele só carrega (no ombro longe do inimigo, pela alça no perigo). Qualquer arma apoiada na cobertura acerta mais.
- **Submetralhadora:** no ombro de longe; a menos de 9 m, do quadril, mais rápido e menos preciso.
- **Recarga por arma:** pente no fuzil, carregador, tambor, prato ou fita, com a peça na mão; no fuzil dá pra ver o ferrolho e a cápsula saindo.
- **Morte:** o corpo perde a força e desaba no próprio peso, sem voar nem levantar os braços; a arma escapa da mão, cai e fica no chão. Só explosão empurra, e só bem de perto ela tira o homem do chão.
- **Movimentos capturados:** recarga, ferimentos, resgate, medo na cobertura, rendição e tripulação saindo do tanque.

## Modo Dev

No menu ou com **F10** dentro do Sandbox. Monta uma cena (objetos, grupos, tanques), aperta PLAY e RESET volta ao começo. Mostra a cobertura em raio-X, os tiros, o que a IA pensa e o que cada lado enxerga (**Tab**). Teclas `[` `]` mudam a velocidade e `.` avança um passo. Tem cenários prontos com nota e um estúdio de animação. A tela é só em inglês.

## O campo de batalha

Esta seção e as três seguintes descrevem mapas que hoje aparecem como "coming soon" no Single Player.


- **Relevo de verdade**: morros suaves, uma crista baixa na frente de cada linha de partida (de cima dá pra vigiar; atrás dela ninguém te vê), uma **ravina** de 4,5 m de fundo cruzando o mapa ao sul da vila (caminho coberto pra flanquear) e crateras de artilharia. O terreno bloqueia visão e bala de verdade, e beirada de cratera ou de ravina vira cobertura sozinha.
- **Trigal**: não protege de bala, mas esconde. Agachado no trigo é difícil de ver; deitado, quase invisível.
- **Bosques**: os troncos param bala e dão cobertura; dentro do bosque é mais difícil ver alguém.
- **Duas fazendas em ruínas** nas cristas, carcaças de veículos e postes ao longo da estrada.
- O mapa é espelhado: os dois lados têm exatamente o mesmo terreno.

## Vila ucraniana (400 m, nova a cada batalha)

Este mapa é **gerado na hora**: cada partida sorteia uma vila diferente (mesmo tipo de lugar, arranjo novo). A metade leste é o espelho da oeste, então continua justo pros dois lados.

- **Como é a vila:** uma rua de terra comprida com as chácaras dos dois lados. Cada uma tem a **khata** (casa caiada de barro, rodapé escuro, janelas pintadas com moldura entalhada e postigos, telhado grosso de palha), a **komora** (celeiro de toras), o **khliv** (estábulo de tábuas), palheiros, poço de alavanca, cerca de vime com portão e o pomar de cerejeira ou macieira no fundo. Algumas casas já estão em ruínas. Na praça do meio, a **igreja de madeira** com cúpulas e o soviete da vila. Ao sul, depois da ravina, o **kolkhoz** (estábulos de tijolo, trator abandonado, carroça); ao norte, uma **khutir** (fazenda isolada). Girassol e trigo nos campos, bosques nas bordas.
- **Dentro das casas:** parede divisória com vão de porta, o **fogão de barro** com a boca e as panelas, o canto dos ícones com a toalha bordada (rushnyk), mesa, bancos, cama com travesseiros, baú. O **telhado some** quando a câmera chega perto, pra tu ver quem está lá dentro.
- **Entrar na casa:** com soldados selecionados, clica com o botão direito **dentro** de uma casa. O grupo se espalha pelas janelas e portas e atira dali. Peitoril de janela dá pra pular (o soldado entra e sai pela janela).
- **Destruição:** cada pedaço de parede, cerca, telhado e móvel tem vida própria.
  - Bala fura e derruba tábua, vime e palha; parede de barro, toras e tijolo só caem com explosivo.
  - Granada de canhão abre buraco na parede; granada de mão quebra cerca e parede fina.
  - **Tanque passa por cima** de cerca, carroça, palheiro e arame e deixa tudo no chão.
  - Caiu parede demais, o **telhado desaba** (e machuca quem está dentro). Os escombros viram monte que dá pra pular e que serve de cobertura.
  - **Palha pega fogo:** molotov ou granada de canhão podem incendiar o telhado e o palheiro. O fogo espalha pras casas vizinhas, quem está dentro sai correndo, e no fim o telhado cai e sobram as paredes pretas.
- **Crateras novas:** explosão em campo aberto **cava o chão de verdade**. A cratera vira cobertura (a IA usa), muda o caminho dos tanques e fica até o fim.
- **Linhas de defesa:** cada lado tem uma trincheira em zigue-zague na sua crista, ninhos de MG com sacos de areia, um bunker de toras, arame farpado na frente e ouriços tchecos na estrada (só bloqueiam tanque).
- **Girassol** esconde mais que trigo: agachado ou deitado lá dentro é quase impossível te ver. Pomar esconde um pouco.
- Funciona nos dois modos (pelotão contra pelotão e captura com as cinco bandeiras: A kolkhoz, B khutir, C praça da igreja, D e E no espelho).

## Floresta bielorrussa (320 m, nova a cada batalha)

Também é **gerado na hora**, com a metade leste espelhada. É mata fechada: combate de perto, pouca visão, e tanque só anda por estrada e clareira.

- **A mata:** uns 3 mil pinheiros (casca cinza embaixo e alaranjada em cima), abetos escuros e bétulas brancas, samambaia, arbusto, toco e galho no chão. Troncos velhos caídos (com a raiz arrancada) dão cobertura baixa e se pula por cima. Manchas de **capoeira** (abetinho novo bem junto) escondem quase tudo: só se vê quem está ali quando se tromba com ele.
- **A copa some perto da câmera:** num círculo em volta de onde tu olha, as copas se desfazem pra tu enxergar os soldados embaixo. De longe a floresta aparece inteira.
- **Árvore é destrutível:** o tronco segura bala e serve de cobertura. Granada de canhão perto **derruba a árvore**, que cai pro lado oposto da explosão e vira um tronco deitado (cobertura que se pula), deixando o toco lascado.
- **O que tem no mapa:**
  - No meio, um **povoado na clareira** com casas de **toras sem caiação** (moldura branca ou azul nas janelas, telhado de duas águas de tábua ou palha), galpão, lenha empilhada, cerca de varas (*zherdi*, dá pra ver e atirar através) e o poço.
  - A noroeste, a **serraria** (A): pilhas de toras (a melhor cobertura da floresta), galpão e carroça.
  - A sudoeste, o **pântano**: água parada preta, montinhos de capim, junco e bétulas mortas. **Anda-se devagar** lá dentro e tanque não entra; uma **estrada de toras** (*gat'*) atravessa. Do lado, o **prado de feno** com o celeiro (B).
  - Um **riacho** no fundo de uma baixada ao norte.
  - **Fortificações:** *zaseka* (árvores derrubadas atravessadas na estrada, com a copa pro inimigo: soldado passa por cima, tanque não), abrigo de toras (*zemlyanka*), ninho de MG, tocas na borda da clareira.
- **Tanques:** só estrada, clareira, prado e o aceiro (faixa aberta) na borda de cada lado.
- Funciona nos dois modos (bandeiras: A serraria, B prado do pântano, C povoado, D e E no espelho).

## Captura de pontos (Vale do rio, 500 m)

A partida longa: **cinco bandeiras** (A a E), uns **25 minutos**.

- **Bandeiras:** A e B começam alemãs, D e E soviéticas, a C (a vila do centro) começa neutra. Uma bandeira vira pro lado que tem gente dentro do círculo enquanto o outro não tem ninguém (um tanque com tripulação conta como dois homens; mais gente vira mais rápido). Com os dois lados dentro, ela fica **disputada** (círculo amarelo) e não mexe. Pra tomar a bandeira do inimigo, primeiro tu baixa ela até neutra, depois sobe a tua.
- **Pontos de vitória:** cada lado começa com 500. Enquanto o inimigo tem mais bandeiras que tu, os teus vão sangrando (mais rápido quanto maior a diferença, e bem mais rápido se ele tem todas). Cada homem e tanque perdido também custa. Zerou, perdeu. Se o tempo (40 min) acabar, ganha quem tem mais pontos.
- **Pontos de comando (PC):** entram o tempo todo, um pouco mais rápido pra cada bandeira tua. Com eles tu compra **reforços** no painel (tecla **B**): grupo de fuzileiros (10), grupo de assalto (6, com submetralhadoras), equipe de MG (3), dupla de atiradores (2), padioleiros (2) e tanques (Pz 38(t); do lado soviético T-26 e BT-7). Eles chegam pela tua borda do mapa, na altura da tua bandeira mais recuada, depois de 20 a 45 segundos. Limite: 60 homens e 4 tanques por lado.
- **A IA** planeja os dois lados do mesmo jeito: cada grupo recebe uma bandeira pra tomar ou segurar (a próxima linha de bandeiras, nunca pulando lá pro fundo do inimigo), um grupo fica guardando a bandeira da frente, quem vê bandeira sua sendo atacada volta pra defender, e os tanques apoiam o grupo que está indo pra bandeira. A IA também junta pontos e compra reforços.
- **Na tela:** no topo, a barra de pontos de vitória (alemão à esquerda, soviético à direita), as cinco bandeiras (a cor sobe e desce conforme são tomadas; borda amarela = disputada), o tempo que falta e os teus PC. No canto inferior direito, o **minimapa** com as bandeiras, os teus homens, os inimigos que alguém teu está vendo agora e pra onde a câmera olha. No canto inferior esquerdo, os **cartões**: um por grupo (um ponto por homem: branco inteiro, amarelo pregado, vermelho caído; barra de moral; o que o grupo está fazendo) e um por tanque (tripulação, munição, estado).
- **O mapa:** a vila no centro, duas aldeias nas encostas do norte (B e D) e duas fazendas depois da ravina, no sul (A e E). Cada lado começa atrás da sua própria crista. A ravina cruza o mapa todo e é o caminho coberto pra chegar nas fazendas.

Dá pra jogar a captura no mapa pequeno também (escolhe *Aldeia da colina* depois de escolher o modo), mas lá fica tudo bem mais apertado.

## Clima, luz e som

- **Quatro opções de clima** em Nova batalha → Clima: *Fim de tarde* (sol baixo dourado, sombras longas), *Manhã com névoa* (neblina que vai levantando ao longo de uns 5 minutos), *Chuva* (céu fechado, terreno molhado e brilhante, barulho de chuva) e *Sorteado* (padrão: cada partida cai num diferente).
- **O clima mexe no jogo**: na névoa os soldados enxergam ~55% da distância normal no começo (vai subindo até ~95% quando a névoa abre); na chuva, ~75%. Vale pros dois lados, e pra IA também.
- **O som ambiente segue o lugar, a hora e o clima**: onde a câmera olha decide o que se ouve. Campo tem cotovia e capim; mata tem tentilhão, cuco, pica-pau e folhas; vila tem galo, galinha, cachorro, vaca e andorinha; o rio corre. De manhã há mais pássaros; coruja, só de noite; na chuva os pássaros calam e vêm goteira, porta batendo e trovão. O vento sopra em rajadas. Tiro perto cala os pássaros, levanta o bando e faz o cachorro latir. Não há grilos.
- **Os soldados fazem barulho**: pano, correia e equipamento a cada movimento (a lata da máscara de gás alemã bate diferente do kit soviético), e a bota soa conforme o chão: capim, terra, lama, madeira, água.
- **Cada arma tem o seu som**, com várias gravações sorteadas sem repetir a última, em três distâncias: perto, média e longe (de longe o som chega depois do clarão). O eco muda no campo aberto, na mata e entre as casas.
- **Efeitos**: explosão com bola de fogo, coluna de fumaça e anel de poeira; a **cratera fica** no chão (as últimas 160 ficam); fogo e fumaça de tanque queimando; colunas de fumaça no horizonte.
- **Mapa mais vivo**: capim, flores, pedras e arbustos que balançam com o vento, e o trigal ondulando. Isso é **só visual**: não bloqueia bala, nem visão, nem movimento (quem esconde de verdade continua sendo o trigal e o bosque).
- **Eastern Sector povoado**: quintais com cerca de vime, tábua ou varas, carroças, palheiros, lenha, poços e colmeias; pomares, choupos na beira da estrada, salgueiros e junco no rio; trincheiras revestidas com sacos de areia, caixas e ouriços; ruínas, postes caídos e carcaças. Estes objetos **valem no jogo**: seguram bala, dão cobertura, quebram com explosão e quase todos são amassados por tanque.
- **Rio**: só se atravessa pelas três pontes, a pé ou de tanque.
- Oclusão de ambiente (SSAO) liga com Sombras em "Alta" nas Opções.

## Como ler a tela

- **Anel embaixo dos teus soldados:** verde normal, amarelo suprimido, laranja **pinned** (preso no chão), vermelho em pânico ou recuando.
- **Texto em cima da cabeça:** SUPPRESSED, PINNED, PANIC, FALLING BACK, RELOADING, NO AMMO, TAKING AMMO, WOUNDED, GRENADE!, DAZED, DOWN (com os segundos até sangrar até a morte), RESCUE, SURRENDERED.
- **Balão branco mais acima:** o que o soldado gritou, na língua dele ("Granate!", "Deckung!", "Sani!" / "Granata!", "Lozhis!", "Sanitar!").
- **Anel vermelho piscando:** soldado teu caído, esperando resgate.
- **Prévia de cobertura:** com soldados selecionados, aparecem marcadores em volta do cursor. Verde = protegido das ameaças conhecidas, amarelo = proteção parcial, cinza = exposto. Marcador alto = cobertura alta (o soldado se inclina pra atirar), baixo = cobertura baixa (atira por cima).
- **"?" vermelho:** onde um inimigo foi visto ou ouvido pela última vez. Vai sumindo em 20 segundos.
- **Linha branca:** o caminho que os soldados selecionados vão seguir.
- **Som:** tiro de fuzil, metralhadora e submetralhadora são diferentes; o estalo seco é bala passando perto de um soldado teu. Os sons são gerados por código (placeholder).

## Mecânicas

- **Cobertura pela geometria**: na largada, o jogo lança raios em 8 direções a partir de cada ponto perto de obstáculo. Se o raio na altura do joelho bate em algo, ali é cobertura; se bate também na altura da cabeça, é cobertura alta. No mapa atual são mais de 7.600 pontos, sem nada marcado à mão.
- **Tiro físico**: cada bala é um raio. A cobertura protege porque bloqueia o raio de verdade, não porque existe um bônus de defesa.
- **Inclinar e levantar pra atirar**: atrás de cobertura alta o soldado se inclina pela quina; atrás de muro baixo ou cerca viva ele levanta pra atirar. Enquanto faz isso, fica exposto.
- **Supressão**: bala passando a menos de 2,5 m aumenta a supressão. Suprimido erra mais; acima de 65 fica **pinned** (deita, para de avançar e quase não atira).
- **Moral**: cai com supressão, ferimento e morte de colega (pior se for o oficial), e sobe perto do oficial quando o fogo para. Abaixo de 25 o soldado recua; abaixo de 10 entra em pânico e foge do mapa.
- **Névoa de guerra com linha de visão real**: tu só vê inimigo que algum soldado teu está enxergando. Deitado e em cobertura é mais difícil de ver; quem atira se revela.
- **IA tática sem trapaça**: a IA só sabe o que os soldados dela viram ou ouviram. Avança em lances (metade cobre, metade corre), monta base de fogo com a metralhadora, manda um time flanquear e depois assaltar, recua quando está em desvantagem e se reagrupa.
- **Granadas** (inspirado no Defilade): o soldado lança sozinho em inimigo entrincheirado ou agrupado a 8–28 m, e precisa levantar pra lançar (fica exposto; se levar tiro com o pino puxado, a granada cai no pé dele). A granada voa em arco de verdade, quica na parede e explode depois do pavio. Parede bloqueia estilhaço; deitado reduz o dano. Quem vê a granada cair grita e mergulha pra um lugar que a explosão não alcança, ou, raramente, pega e devolve. Quem fica perto da explosão fica atordoado por alguns segundos.
- **Esquadrão de 10**: sargento, metralhador, municiador, 5 fuzileiros, **padioleiro** e **atirador de elite**.
- **Padioleiro** (braçadeira com cruz vermelha, só pistola): corre atrás de quem caiu a até 45 m, faz o curativo 2x mais rápido e, quando o fogo acalma, enfaixa quem está ferido mas de pé.
- **Atirador de elite** (Kar98k com luneta ZF39 / Mosin com luneta PU): enxerga mais longe, é mais difícil de ver, prioriza oficial, metralhador e o sniper inimigo, nunca atira "no escuro" e troca de posição depois de alguns tiros. Age sozinho, fora das ordens do esquadrão.
- **Uniforme e equipamento**: capacete e equipamento diferentes pra cada lado (Stahlhelm e cantil vs. SSh-40 e o capote enrolado no ombro).
- **Feridos e resgate** (inspirado no Defilade): tiro na cabeça mata na hora, e o tiro no corpo que acaba com a vida dele mata na hora em cerca de 2 de cada 3 vezes; nas outras ele cai ferido. O caído rasteja pra cobertura se consegue, grita pelo padioleiro e sangra até morrer em 45–80 s. O colega mais perto corre até ele, arrasta pra cobertura e faz o curativo, enquanto o resto do esquadrão dá fogo de cobertura. Quem volta fica com menos vida máxima; caindo pela terceira vez, morre.
- **Rendição rara**: soldado sozinho, com moral no chão e inimigo a menos de 12 m pode se render. O prisioneiro fala: a posição dos colegas dele aparece pro outro lado.
- **Pular muro baixo**: os muros de pedra baixos dá pra pular (mais devagar); o caminho só passa por cima quando compensa em relação a dar a volta. Cerca viva e parede de casa não.
- **Fim de munição**: sem pente reserva, metralhadora e submetralhadora param de dar rajada e passam a tiro único mirado.
- **Munição por calibre**: com pouca bala, o soldado vai até um morto que use o mesmo calibre e pega a munição (o fuzileiro alemão pode pegar 7,92 mm da MG 34; o soviético, 7,62 mm do DP-28). Sem munição e sem nada por perto, o soldado da IA se retira.

## Tanques (simulação de dano completa)

- **Os modelos**: Pz.Kpfw. 38(t) Ausf. E (blindagem frontal reforçada: 50 mm) e Ausf. C (25 mm, a versão antiga ainda em uso), canhão de 37 mm, 4 tripulantes. T-26 de torre cônica ( 45 mm, 3 tripulantes, comandante acumula a função de atirador) e BT-7 (o rápido, blindagem fina).
- **Granada física**: cada tiro de canhão é um projétil com velocidade e queda de verdade. Ao bater, o jogo calcula a placa atingida (frente, lado, traseira, topo; casco ou torre), a espessura e a inclinação. Penetração cai com a distância (dados de 100 e 500 m). Ângulo muito fechado faz **ricochete**. Tudo aparece no log: "17 mm efetivos a 25° contra 47 mm de penetração: PENETRA".
- **Dentro do tanque**: a granada que entra atravessa o interior e acerta o que estiver no caminho. Cada **tripulante** pode ser ferido ou morto um a um (por estilhaço da blindagem e pela carga explosiva da granada), e cada **módulo** pode ser danificado: motor, transmissão, tanque de combustível, **munição**, canhão, rádio, aparelhos de visão e lagarta.
- **Consequências**: motor ou combustível pegam fogo (a tripulação abandona). Munição atingida pode **explodir** e arremessar a torre. Com o canhão destruído o tanque recua. Sem atirador, outro tripulante assume o posto (mais lento). Lagarta quebrada imobiliza, e a tripulação conserta depois de um tempo, se ninguém estiver por perto. Tripulação que abandona sai com pistola e corre pra trás.
- **IA de tanque**: prioriza o inimigo que consegue furar. Procura posição **hull-down** (só a torre aparecendo por cima da crista). Angula a blindagem. O mais rápido sai pelo flanco se o canhão não vence a frente do inimigo. Mira onde dá pra ver (se o casco está escondido, mira a torre). Troca AP/HE conforme o alvo. Faz parada curta pra atirar. Recua quando apanha e volta quando a tripulação se recompõe.
- **Escotilha aberta x fechada**: com o comandante pra fora, o tanque enxerga longe e pra todo lado, mas ele leva tiro. Sob fogo ou com infantaria perto, fecha tudo e passa a ver só pelas frestas (campo de visão estreito, metralhadora bem menos precisa).
- **Infantaria contra tanque** (sem arma anticarro):
  - **Carga concentrada** (Geballte Ladung / feixe de RGD-33) e **coquetel molotov** em alguns soldados. Eles vão atrás do tanque pelo lado cego, congelam na cobertura quando a torre vira pra eles, rastejam o último trecho e levantam pra lançar.
  - A carga no **deck do motor** ou na lagarta resolve; o molotov no motor põe fogo.
  - Tanque com escolta de infantaria é quase intocável. **Tanque sozinho é presa.**
  - Sem nada pra lançar, os soldados **atiram nas frestas de visão**, pra cegar e forçar a tripulação a fechar, e fogem do caminho de tanque andando.
- **Teste de blindagem** (`--test-armor`): cada canhão contra cada tanque, a 100/300/500 m, de frente/lado/traseira e com 30° de ângulo. Bate com o histórico: o 37 mm alemão fura o T-26 e o BT-7 em qualquer face; o 45 mm soviético só fura a frente do 38(t) Ausf. E de perto (~100 m) e de frente reta, mas fura lado e traseira sempre.

## Dirigir tanque, fuzil anticarro, morteiro e artilharia (Fatia 2)

- **Dirigir tanque na mão**: seleciona um tanque teu e aperta **T**.
  - **WASD** dirige (A/D giram o casco), o **mouse** mira a torre, **botão esquerdo** atira, **botão direito** alterna entre a câmera atrás do tanque e a **luneta do atirador** (a roda do mouse dá zoom na luneta). **1, 2, 3** escolhem a munição (AP, HE...) do próximo carregamento.
  - O anel na mira mostra pra onde o canhão aponta de verdade: verde = pronto e na mira, amarelo = pronto mas a torre ainda girando, vermelho = não dá (recarregando, sem atirador, canhão destruído).
  - **Painel do tanque** no canto inferior esquerdo: silhueta com os módulos coloridos pelo dano (lagarta vermelha se rompeu), tripulação posto a posto, munição e barra de recarga, velocímetro e bússola (casco, torre e câmera).
  - A luneta é diferente por lado: alemã com retículo de postes, soviética com chevron e marcas de distância.
- **Fuzil anticarro** (reforço "Equipe de fuzil anticarro", 90 pontos): alemão PzB 39, soviético PTRD-41. Dois atiradores e um fuzileiro. Deitam e caçam tanques leves; furam Pz II, Pz 38(t), T-26, BT-7, T-40 e o lado dos médios de perto. Guardam metade da munição pra tanque e só atiram em infantaria até 200 m.
- **Morteiro leve** (reforço "Morteiro leve", 100 pontos): alemão leGrW 36, soviético 50-PM 40 (50 mm). Monta em uns 6 s e atira sozinho em infantaria visível (prefere MG e grupos), mas não perto dos teus homens. O primeiro disparo erra mais, depois ajusta. Com ele selecionado, **G** pede uma missão de 4 disparos no cursor.
- **Apoio fora do mapa** (tecla **N**): barragem de morteiro 8 cm / 82 mm, barragem de obus 10,5 cm / 122 mm e cortina de fumaça.
  - Paga com pontos de comando (no modo captura, os mesmos dos reforços; nos outros modos, uma reserva que enche devagar).
  - **Precisa de um oficial vivo que enxergue o alvo** (o círculo no cursor fica verde ou vermelho).
  - Leva tempo: a bateria aponta (20 a 40 s), manda um tiro de regulação, corrige (melhor se o oficial ainda vê o ponto) e só então vem a salva. Dá pra ouvir o assobio antes de cair.
  - A fumaça dura uns 60 s e corta a visão de soldados e tanques.
  - A IA também pede apoio quando vê infantaria agrupada longe dos homens dela.

## Limitações conhecidas (vêm nos próximos marcos)

- Saque de armas do inimigo e inventário completo vêm no Marco 3.
- O esquadrão soviético usa armamento da época: sargento com SVT-40 (fuzil semiautomático), metralhadora DP-28, e fuzis Mosin (naquele período, a PPSh-41 ainda era rara nos esquadrões). Com tanques, 16 batalhas IA contra IA deram 10 a 5 pros alemães e 1 empate por tempo. A tripulação alemã é melhor; os soviéticos compensam com número.
- Nas batalhas IA contra IA os tanques ficam de vigia atrás das cristas, então quase nunca chegam perto o bastante pra levar carga ou molotov. É contigo: se tu mandar um tanque sozinho pra vila, ele vai sofrer.
- Tanque não tem interior visível, e a torre arremessada é só a animação simples.
- Qualquer soldado faz curativo de emergência; o padioleiro é só mais rápido. Ainda não tem maca. O ferido arrastado também não atira de pistola (no Defilade atira).
- Nem tudo é captura: a mira deitado, por exemplo, ainda é calculada por código.
- A freada e a meia-volta capturadas só valem para quem está em pé; agachado, ele ainda para e gira do jeito antigo.
- O ritmo novo dos soldados deixa as partidas mais longas. As durações citadas neste texto são de antes dessa mudança.
- Um grupo pego pelo flanco sofre muito: nos testes de seis homens contra nove com metralhadora, só um em cada quatro sobrevive.
- Atacar pelo flanco ainda custa caro: nos testes, perto de metade do grupo sobrevive.
- A bala para em qualquer obstáculo sólido, até em tábua fina. A penetração por material está planejada.
- O PTRD-41 só chegou à frente em agosto/setembro; está no jogo pra os soviéticos terem fuzil anticarro (em junho eles praticamente não tinham).
- O mapa de 500 m leva uns 10 segundos pra ser montado quando a batalha começa (terreno, caminhos e os 16 mil pontos de cobertura são calculados na hora).
- A IA de captura é simples: ela não tenta adivinhar onde tu vai atacar, só reage ao que os homens dela veem. Ela também não guarda reforço pra uma ofensiva grande, compra conforme junta.
- A tradução do registro de eventos é feita por modelos de frase: se aparecer alguma linha em inglês no meio do português, é frase que escapou do dicionário (`data/lang/pt.json`).
- O som é todo sintetizado pelo próprio jogo (não tem gravação). Eu conferi por espectrograma, mas não consigo ouvir: se algo soar estranho, me fala.
- Cerca de madeira só na vila gerada. Ela é de verdade: vime e tábua param pouca bala e quebram com tiro, então não confia nelas como cobertura.
- Não tem vozes gravadas ainda, então não tem volume de voz nas opções.
- Os dois mapas antigos continuam fixos e sem destruição (as casas deles são do sistema velho). Só os mapas gerados (*Vila ucraniana* e *Floresta bielorrussa*) têm casa com interior, destruição e cratera nova.
- **Mapas adicionados:**
  - **Rio com Ponte** (River Crossing): 800×600m, rio largo (80-120m) com 3 pontes estratégicas (uma intacta, uma danificada, uma destruída). Zona de vila em ruínas no ocidente.
  - **Cidade Pequena** (Small Town): 600×600m, cidade compacta 400×400m no centro com grade de ruas, setor industrial, estação ferroviária e zona de defesas.
- As ordens de grupo são de formação (linha, fila de pontos); ainda não tem ordem pronta do tipo "flanquear pela esquerda".

## Créditos das animações

- Parte dos movimentos vem de vídeos feitos no Google Flow, convertidos em captura.
- The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

Detalhes em `docs/sistemas/COVER_ANIMACAO.md`.

## Mods

Armas, granadas, esquadrões e **tanques** estão em `data/weapons.json`, `data/grenades.json`, `data/factions.json` e `data/vehicles.json` (blindagem placa por placa com espessura e inclinação, penetração, tripulação, módulos, velocidade) (incluindo as falas de cada lado, em `shouts`). Dá pra mudar alcance, cadência, dispersão, dano, pente, nomes e composição do esquadrão sem tocar em código.

## Testes automáticos (para desenvolvimento)

Batalha IA contra IA sem janela, que imprime um resumo no final:

```
godot --headless --path . --fixed-fps 30 -- --autobattle --seconds=480 --seed=1
```

Outras opções depois do `--`: `--play-soviet` (jogar com os soviéticos), `--no-tanks` (só infantaria), `--swap-squads` (cada lado luta com o esquadrão do outro), `--test-armor` (tabela de penetração), `--test-at` (um tanque sozinho na frente dos soviéticos, pra testar molotov e carga), `--mode=hold|last_stand|breakthrough|defence|crossing|meeting|encircled|raid|armour` (os modos; `tools/mode_check.gd` joga um deles até o fim com IA dos dois lados), `--test-orders`, `--test-grenade`, `--test-rescue`, `--test-vault`, `--test-drive` (a IA dirige um tanque no modo manual; `--test-drive=sight` usa a luneta), `--test-buy=atr,mortar` (no modo captura, compra esses reforços de graça pros dois lados), `--test-support` (pede fumaça e barragem), `--test-structures` (na vila gerada: obus numa casa, incêndio, cratera, tanque na cerca e um grupo entrando na casa), `--map=ukr_village|by_forest --map-seed=N` (escolhe o mapa gerado número N; na floresta o `--test-structures` também derruba uma árvore), `--shots=10,20 --shot-dir=PASTA` (salva screenshots). Depuração: `--debug-tanks`, `--debug-shots`, `--debug-armor`, `--debug-clear`.

Pra jogar pelo terminal sem passar pelo menu basta passar qualquer opção depois do `--` (o menu só aparece sem argumentos). Outras: `--difficulty=0|1|2`, `--squads=1|2|3`, `--spectator`, `--lang=pt|en`. Testes de interface (com janela): `--menu --menu-page=main|new|watch|options --menu-shot=SEGUNDOS --shot-dir=PASTA` fotografa o menu; `--menu --menu-auto=start` aperta "Começar" sozinho; `--ui-test=pause|options|report --shot-dir=PASTA` fotografa a pausa, as opções ou o relatório.

Os testes de modo (`--test-grenade` etc.) precisam de `--autobattle --seconds=40` junto. `tools/run_tests.sh` roda várias batalhas e o teste de tanque sozinho e falha se aparecer erro de script.
