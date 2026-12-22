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
- `scripts/dev/cover_lab.gd`: cenário repetível com números.

```
Godot --headless --path . --fixed-fps 30 res://scenes/main.tscn -- --sandbox --map=sandbox_flat --dev-cover=open|sandbags|crates --seed=1 --seconds=40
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
8. Cavar, memória do perigo, cover vivo, personalidade. Câmera a 6 m.
