---
description: Regras obrigatórias de entrega, validação visual, assets 3D e GitHub para o projeto Frente Leste 1941.
---

# Regras do Projeto — Frente Leste 1941

1. **Idioma e estilo:** Responder sempre em **PT-BR**, de forma direta e prática. O usuário não programa; o agente executa, valida e entrega pronto.
2. **Validação visual obrigatória (Godot 4.3):** Após qualquer alteração visual, de modelo 3D, textura ou mapa, rodar o Godot 4.3 no renderizador GPU real, verificar ausência de erros de script/shader e **incluir prints no chat** para o usuário validar.
3. **Build único (`build/FrenteLeste.exe`):** Ao final de toda entrega/marco, exportar **apenas 1 executável** Windows em `build/FrenteLeste.exe` e manter a pasta `build/` limpa (sem zips antigos nem pastas sobrando, mantendo apenas `.gdignore` e `FrenteLeste.exe`).
   - Antes de exportar, verificar se `FrenteLeste.exe` está aberto (`Get-Process -Name "FrenteLeste"`). Se estiver travado, avisar o usuário ou encerrar/substituir conforme apropriado.
4. **Subir no GitHub em TODA mudança no jogo (obrigatório sem exceção):** Nunca encerrar uma tarefa que altere qualquer arquivo do projeto (código, shaders, cenas, modelos 3D, texturas, áudio ou configurações) sem antes executar `git add -A`, `git commit` com mensagem clara (respeitando `.gitignore`, sem subir `build/` nem `.godot/`) e `git push origin master` para `https://github.com/GusHRSGH/frente-leste.git`, informando o hash do commit ao usuário.
5. **Modelos 3D da IA (TRELLIS 2):**
   - Nunca manter modelos antigos/MakeHuman ativos quando houver um modelo gerado pela IA para aquele soldado/prop.
   - Preservar `tools/blender/donor_rig.glb` intacto como doador do esqueleto de 39 ossos (não sobrescrever nem deixar o Godot importar `tools/blender/` — manter `tools/blender/.gdignore`).
   - Todos os assets devem ser originais/CC0 ou gerados por nós (nunca rips de outros jogos).
