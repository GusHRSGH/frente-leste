# Ostfront — roteamento local de modelos Antigravity

Objetivo: reduzir chamadas desnecessárias aos modelos mais fortes, preservando a assinatura Google e o fluxo Godot 4.3. O roteador é uma ferramenta de desenvolvimento, não faz parte do jogo.

## Instalação no Windows

1. Instale Python 3.9+ e a CLI oficial pelo [guia Antigravity](https://antigravity.google/docs/getting-started/?platform=windows).
2. Abra PowerShell na raiz do repositório e rode `agy login` (mesma conta Google usada no aplicativo), `agy models` e `agy usage`.
3. No `agy`, execute `/config` e desative **Use AI Credits**. Isso deve gravar `"useG1Credits": false` em `$HOME/.gemini/antigravity-cli/settings.json`. Preserve as demais chaves. Não configure `modelProvider` de API nem variáveis de API/Cloud.
4. Se o plano incluir Orchestrator, em `/model` escolha Neon High (planner) e Helium Medium/High (executor). Extra só se necessário. Orchestrator usa as preferências salvas; não recebe `--effort` isolado.
5. Confirme que o projeto está confiável para a CLI, que as permissões não autorizam comandos de publicação automaticamente e que o Git está limpo. Trabalhe em uma branch de trabalho.

## Uso na raiz

```powershell
# Sem rede ou cota: classifica e mostra a política
py tools/model_router/router.py "Corrigir pathfinding dos soldados"

# Plano somente, uma chamada paga pela cota incluída na conta
py tools/model_router/router.py "Melhorar a IA dos soldados" --execute

# Edição local + baseline + teste após a implementação
py tools/model_router/router.py "Corrigir scripts/world/nav_grid.gd" --execute --apply --godot "C:\Godot\Godot_v4.3-stable_win64_console.exe"

# Regressão de 8 seeds, 480 segundos simulados cada (bem mais demorada)
py tools/model_router/router.py "Otimizar scripts/ai/squad_commander.gd" --execute --apply --full --godot "C:\Godot\Godot_v4.3-stable_win64_console.exe"
```

Ajuste o caminho do Godot para seu executável. Use `python3` no Linux. `--tier simple|standard|complex|critical` substitui a classificação. `--attempts 1|2|3` limita chamadas (padrão 2).

## Política inicial

| Classe | Exemplos do projeto | Preferência |
|---|---|---|
| Simples | README, textos, labels | Hydrogen Low |
| Normal | HUD, manutenção, scripts comuns | Helium Medium |
| Complexa | IA, combate, mapas, navegação, shaders | Orchestrator; Neon Extra se regressão |
| Crítica | arquitetura, determinismo, concorrência | Neon Extra; Orchestrator como alternativa |

O roteador analisa palavras e caminhos localmente (heurística, não IA). Descobre IDs efetivamente anunciados por `agy models`; não presume acesso Premium. Quando o plano não oferece os modelos fortes, pode usar Helium Extra como último recurso. O fallback de classe crítica não é necessariamente um modelo mais forte; o plano fica limitado aos modelos disponíveis. Uma regressão após a tentativa solicita correção ao próximo candidato, mantendo o diff, sem repetir além do limite. Erros de autenticação, permissões, quota, configuração, timeout do agente ou ausência de mudanças interrompem a execução, sem tentativa de burlar o limite. Se o catálogo não contiver IDs reconhecidos, atualize a CLI ou adapte os nomes em FAMILIES após verificar `agy models`.

Todos os modelos de uma cota compartilhada continuam consumindo a mesma cota. A ferramenta não estima saldo exato, não usa chaves externas e não garante gratuidade se a conta tiver outro mecanismo de faturamento além dos controles documentados. O script imprime métricas de tokens que a CLI disponibilizar; compare rodadas equivalentes antes de concluir uma economia percentual. Não execute simultaneamente em uma mesma cópia do repositório.

## Validação

A execução de edição exige baseline sem alterações pendentes, Godot 4.3 e importação + batalha seeded headless concluídas. Verifica códigos de saída, erros conhecidos e presença de resumo. Repete a mesma validação após cada tentativa. A opção full amplia seeds e duração, mas **não** substitui todos os cenários extras do `tools/run_tests.sh`. Para uma entrega completa, rode também os testes existentes no Git Bash (que precisa de `timeout`) ou WSL com Godot disponível.

`scripts/qa/qa_smoke_test.gd` é a QA visual do projeto. Alterações visuais exigem rodar a QA com GPU real e revisar os prints de `qa_captures/`, sem subir as capturas. Headless não prova qualidade visual, FPS real ou correção funcional da tarefa. O agente não deve publicar nesta etapa intermediária: revise o diff, valide visualmente quando necessário, faça o export Windows e o commit/push conforme AGENTS.md após aprovar a entrega.

Testes unitários (sem assinatura ou API):

```powershell
py -m unittest discover -s tools/model_router -v
```

O ambiente de preparação não tinha a CLI autenticada nem a cópia completa dos assets: os testes unitários são simulados; execução real depende da instalação local, do catálogo e das permissões. O roteador não é uma extensão do seletor visual do Antigravity. Não chama outro agente por dentro de uma conversa já aberta; inicia uma sessão CLI por tentativa. Não automatiza merge ou a validação visual.

## Documentação oficial verificada em 01/01/2027

- [Modelos e Orchestrator](https://antigravity.google/docs/models/)
- [CLI headless](https://antigravity.google/docs/cli/headless/)
- [Flags, configuração e permissões da CLI](https://antigravity.google/docs/cli/reference/)
- [Planos, cotas e créditos](https://antigravity.google/docs/plans/)
- [Autenticação](https://antigravity.google/docs/install/?tab=cli)
