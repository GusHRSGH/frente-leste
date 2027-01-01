# Carreira de soldado — pelotão e próximos passos

## Primeira entrega jogável

No mapa da carreira, pressione Tab ou abra Squad e escolha um nome. A ficha mostra a unidade, a função, a especialidade e o histórico de cada companheiro registrado. O memorial preserva a ficha dos mortos. Reposições recebem outra matrícula e começam sem bônus.

Na infantaria, a especialidade melhora em 3 pontos percentuais por batalha e 2 por resgate, até 15%. O bônus acelera a mira, a recarga, a recuperação da supressão ou o atendimento, conforme a ficha. Tripulações têm histórico, mas ainda não recebem bônus de especialidade.

O primeiro salvamento após a migração preserva o arquivo antigo em `user://ostfront_soldier.cfg.v1.bak`. As contagens antigas de batalhas são mantidas. O diário individual começa a registrar detalhes a partir da atualização.

O restante deste documento descreve a proposta de evolução. Hospital de companheiros, reserva, justificativas e revisão das ordens continuam planejados.

## Como seria uma missão

Antes da saída, o jogador vê quem está disponível e recebe a ordem de manter uma ponte até a chegada de reforços. O veterano que operava a metralhadora continua no hospital. O substituto conhece a arma, mas ainda precisa de orientação. O jogador pode escolher proteger a ponte a partir de uma casa lateral. Se um companheiro cair, pode deixar a posição para retirá-lo. Ao voltar, o relatório mostra por quanto tempo a ponte ficou protegida, quem se perdeu e o que o comandante considerou na avaliação.

## 1. Pelotão persistente

- Dar a cada militar um identificador permanente. Hoje a carreira identifica os companheiros pelo nome. Preservar nomes iguais sem misturar prontuários, transferências ou baixas.
- Exibir na ficha função, unidade de origem, campanhas, batalhas ao lado do jogador, ferimentos, feitos e especialidade. Só registrar feitos que a simulação confirmou.
- Começar com especialidades ligadas a ações existentes. Um socorrista estabiliza feridos mais rápido, um municiador ajuda na reposição de munição e um veterano de metralhadora recupera a pontaria mais rápido após uma rajada. Ajustar os valores depois de medir o efeito em combate.
- Separar a familiaridade de cada substituto com o pelotão da confiança do comandante no jogador. O recém-chegado mantém sua competência básica. Missões em conjunto e ajuda mútua liberam gradualmente vantagens de coordenação.
- Mostrar as mudanças antes da partida e no relatório. Durante a batalha, limitar os avisos a alterações que exigem uma decisão imediata.

## 2. Feridos, baixas e reposição

- Distinguir militar apto, ferido no campo, evacuado, em recuperação e morto. Registrar o último evento confirmado. Um desaparecimento ou uma referência de cena perdida não confirma morte.
- Usar o relógio da campanha para a recuperação. Mostrar a previsão de retorno e retirar o ferido da escala até a alta. O resgate deve influenciar a chance de evacuação.
- Registrar a morte uma única vez no memorial com função, local, data e histórico. O mesmo militar não pode reaparecer como reposição.
- Quando um veterano voltar e a vaga estiver ocupada, oferecer uma escolha de escala entre ele e o substituto. O outro fica na reserva com o histórico preservado.
- Manter as regras existentes para a morte do personagem do jogador. Confirmar em teste a sucessão por um companheiro sem duplicá-lo na escala.

## 3. Ordens com liberdade de execução

- Definir objetivo, área, prazo e restrições explícitas antes da ação. Começar por defender uma posição, conquistar um ponto e acompanhar uma unidade. Permitir rotas e coberturas alternativas.
- Separar o resultado da ordem individual do resultado global da batalha. Registrar tempo de defesa, controle do ponto, ameaça, perdas no grupo, resgates e interrupções por ferimento.
- Quando houver desvio relevante, oferecer justificativas apoiadas pelos eventos da partida, como socorrer um ferido ou contornar fogo inimigo. Permitir encerrar sem justificativa.
- O comandante considera primeiro o objetivo, depois as perdas relacionadas à decisão e a justificativa. Evitar atribuir ao jogador baixas fora do seu controle. Preservar a opção de jogar sem punições por desobediência.
- Exibir o motivo de cada mudança de confiança e o efeito sobre promoções. Evitar que eliminações por si só anulem uma ordem abandonada.

| Situação | Avaliação proposta |
|---|---|
| Objetivo cumprido por flanco, sem violar restrições | Reconhecer iniciativa |
| Posição perdida após resgate confirmado | Reconhecer o resgate e explicar o custo da posição perdida |
| Ferimento impede concluir a ordem | Interromper a avaliação de obediência |
| Abandono sem justificativa, com baixa evitável comprovada | Reduzir confiança e explicar a decisão |

## 4. Entregas e validação

1. Migrar o salvamento com cópia de segurança e versão de dados. Testar nomes repetidos, salvamentos antigos e retomada antes e depois da batalha. Entregar fichas e histórico.
2. Integrar evacuação, hospital, retorno e reserva. Simular duas operações com baixas, substituições e alta. Conferir memorial e escala depois de salvar e reabrir.
3. Integrar especialidades e familiaridade. Comparar as mesmas ações com e sem especialista e verificar se perder um veterano afeta o pelotão sem inviabilizar a missão.
4. Integrar objetivos, justificativas e avaliação. Repetir cada caso da tabela para os dois exércitos e nos níveis de disciplina existentes. Conferir se o mesmo resultado não é contabilizado duas vezes.
5. Validar a sequência completa em GPU, desde a ficha até a missão seguinte, incluindo o retorno de um ferido. Manter os testes de campanha e carreira existentes.

A primeira entrega jogável proposta cobre infantaria. Tripulações e guarnições continuam compatíveis com os salvamentos e entram na expansão das especialidades depois da validação da infantaria.
