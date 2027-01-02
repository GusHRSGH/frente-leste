# Revisão dos personagens a curta distância

## Referência inspecionada

Consultei a instalação local de Call to Arms – Panzer Elite na biblioteca do Steam.
Li o índice do arquivo `call_to_arms_pe/Content/Paks/pakchunk0-Windows.pak` e conferi
os dados de geometria dos personagens dentro dele. A pasta de personagens continha
os conjuntos GER e USA. A parte soviética do Ostfront usa referências do próprio projeto.

Verifiquei se havia posições finitas, grupos de três índices e índices dentro dos
limites dos vértices para pelo menos um nível de detalhe de cada uma das 315 malhas
identificadas, 180 alemãs e 135 americanas. É uma leitura estrutural dos dados
cozidos do Unreal. Ela não testa as animações, os materiais em execução ou o
encaixe das peças no jogo de origem.

| Malha alemã | Triângulos no nível mais detalhado identificado |
| --- | ---: |
| Soldado completo | 27.311 |
| Corpo avulso | 8.924 |
| Cabeça avulsa | 5.264 |
| Capacete avulso | 1.236 |
| Cinturão equipado | 7.265 |
| Acessórios | 4.426 |
| Cobertura do oficial | 578 |

São arquivos independentes. Os quatro níveis do soldado completo têm 27.311,
8.133, 2.710 e 541 triângulos. A divisão entre cabeça, uniforme, capacete e
equipamento orientou os ajustes de silhueta e acabamento. Nenhum arquivo do
Panzer Elite é dependência do Ostfront.

## Como conferir no Ostfront

Os 18 corpos mantêm as malhas-base e a animação do projeto. O material usa os
retratos originais em `assets/refs/faces`, preparados por `tools/pack_faces.gd`.
Ao trocar um retrato, preserve o alinhamento frontal, gere o WebP e confira
se o recurso importado mantém os níveis de mipmap.

As posições em `BodyMesh.JACKET` usam metros e a postura de repouso. O primeiro
vetor indica as alturas dos botões. O segundo indica a distância do bolso ao
centro do peito e as alturas do topo, botão e base. Os dois casacos cruzados
alemães usam o fechamento original. O capacete e o quepe recebem sua forma
no espaço local de cada peça antes da montagem no esqueleto.

Para comparar em Godot 4.3 com GPU, a partir da raiz do projeto, use o caminho
do executável da engine na variável de ambiente GODOT.

```powershell
& $env:GODOT --path . --fixed-fps 30 -s tools/uniform_review.gd -- res://qa_captures/review --detail=2
& $env:GODOT --path . --fixed-fps 30 -s tools/uniform_review.gd -- res://qa_captures/turn --detail=2 --turn
```

O primeiro comando confere os 18 pares de corpo e rosto e grava dez retratos.
O segundo grava seis tomadas de 90 quadros. Verifique a aba dos capacetes,
a marca dos médicos, a transição da pele na mandíbula, o contato das correias
com o peito e o espaço entre o carregador e a túnica durante o giro.
