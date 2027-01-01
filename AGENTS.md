---
description: Regras obrigatórias de entrega, validação visual, assets 3D e GitHub para o projeto Ostfront.
---

# Regras do Projeto — Ostfront

1. **Idioma e estilo:** Responder sempre em **PT-BR**, de forma direta e prática. Validar as alterações antes da entrega.
2. **Prints reais obrigatórios em TODA mudança (Godot 4.3 GPU):** Após qualquer alteração visual, de UI/ícones, modelo 3D, textura ou mapa, rodar o Godot 4.3 no renderizador GPU real, confirmar 0 erros de script/shader e **capturar e embutir prints reais no chat** mostrando exatamente o que foi alterado.
3. **Arquivos locais + executável único atualizado (`build/Ostfront.exe`) em TODA mudança:**
   - Garantir que todos os arquivos modificados estejam salvos na pasta local do projeto (`ostfront/`).
   - Exportar **apenas 1 executável** Windows atualizado em `build/Ostfront.exe`, mantendo a pasta `build/` limpa (apenas `.gdignore` e `Ostfront.exe`), verificando antes se `Ostfront.exe` está aberto (`Get-Process -Name "Ostfront"`) e fazendo smoke-test de inicialização. Exportar com `tools/windows_exe.py` (ícone e nome do jogo no programa).
4. **Atualizar no GitHub em TODA mudança (obrigatório sem exceção):** Nunca encerrar uma tarefa que altere qualquer arquivo do projeto (código, shaders, cenas, UI, modelos 3D, texturas, áudio ou configurações) sem antes executar `git add -A`, `git commit` com mensagem clara em inglês (respeitando `.gitignore`, sem subir `build/` nem `.godot/`) e `git push` para o remoto no GitHub (`origin`), informando o hash do commit e o caminho/tamanho de `build/Ostfront.exe` ao usuário.
5. **Modelos 3D da IA (TRELLIS 2):**
   - Nunca manter modelos antigos/MakeHuman ativos quando houver um modelo gerado pela IA para aquele soldado/prop.
   - Preservar `tools/blender/donor_rig.glb` intacto como doador do esqueleto de 39 ossos (não sobrescrever nem deixar o Godot importar `tools/blender/` — manter `tools/blender/.gdignore`).
