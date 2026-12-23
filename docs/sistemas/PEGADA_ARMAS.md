# Como o soldado segura a arma

Pedido (23/dez/2026): "melhorar a maneira como os personagens seguram as armas". Estado: decidido, ainda não construído.

## O que está errado hoje (fotografado e medido, 8 armas × 5 poses)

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

## Ordem de construção

1. Mãos novas com dedos presos aos ossos, nos 9 corpos; axila do uniforme soviético.
2. Armas no Blender (ficha em `docs/modelos/` antes de cada uma), com pontos marcados: punho, mão de apoio, coronha, mira, ferrolho, carregador, bipé.
3. Pegada: a palma vai ao ponto, os dedos fecham na arma, a cabeça vai à mira.
4. Posturas: parado, ritmos, alerta, mira, quadril, ombro, pistola, metralhadora.
5. Mundo: recolher o cano, apoiar na borda, metralhadora só apoiada (mexe na IA e no equilíbrio).
6. Tiro, ferrolho e recarga de cada arma.
7. Estado do soldado na arma.
8. Medir de novo (alvo: palma a até 2 cm, olho a até 2 cm da mira), notas de cover, batalhas, desempenho.
