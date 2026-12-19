---
name: frente-leste-3d-pipeline
description: >-
  Use when generating 3D soldiers or props via local ComfyUI (TRELLIS 2),
  rigging/optimizing GLBs in Blender 4.3, validating screenshots in Godot 4.3,
  or exporting FrenteLeste.exe and FrenteLeste.zip.
---

# Pipeline 3D Local — Frente Leste 1941

## Ferramentas Locais Instaladas

- **Godot 4.3-stable:** `C:\Users\Diplomat 2\Tools\godot-4.3\Godot_v4.3-stable_win64_console.exe`
- **Blender 4.3.2:** `C:\Users\Diplomat 2\Tools\blender-4.3\blender-4.3.2-windows-x64\blender.exe`
- **ComfyUI (TRELLIS 2):** `C:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\ComfyUI_windows_portable\run_nvidia_gpu.bat` (API em `http://127.0.0.1:8188`).
  - Sempre verificar primeiro se `http://127.0.0.1:8188` já está respondendo antes de iniciar o `.bat` (não abrir uma segunda instância).

## 1. Rigging de Soldados 3D da IA (39 ossos)

Usar `tools/blender/rig_ai_soldier.py` (ele lê o esqueleto doador de `tools/blender/donor_rig.glb`, alinha `yaw=180°`, `apose=38°`, `altura=1.78m`, decima para ~22k polígonos e exporta `.glb` pronto para o Godot):

```powershell
& "C:\Users\Diplomat 2\Tools\blender-4.3\blender-4.3.2-windows-x64\blender.exe" -b -P "tools\blender\rig_ai_soldier.py" -- "<entrada_trellis2.glb>" "assets\models\soldiers\<id>.glb" 180 38 1.78
```

## 2. Otimização de Props 3D da IA

Usar `tools/blender/prep_ai_prop.py` (centraliza X/Y, apoia no chão `Z=0`, aplica altura real em metros e decima para 5k–10k polígonos):

```powershell
& "C:\Users\Diplomat 2\Tools\blender-4.3\blender-4.3.2-windows-x64\blender.exe" -b -P "tools\blender\prep_ai_prop.py" -- "<entrada.glb>" "assets\models\props\<id>.glb" <altura_m> <yaw_deg> <target_tris>
```

## 3. Importação e Validação Visual no Godot 4.3

1. Importar novos `.glb` em modo headless:
   ```powershell
   & "C:\Users\Diplomat 2\Tools\godot-4.3\Godot_v4.3-stable_win64_console.exe" --headless --path . --import
   ```
2. Capturar prints reais no renderizador GPU (usar `--` antes dos argumentos de usuário e `--hq-body` para forçar LOD HQ de soldados):
   ```powershell
   & "C:\Users\Diplomat 2\Tools\godot-4.3\Godot_v4.3-stable_win64_console.exe" --path . scenes/main.tscn -- --map=ukr_village --seed=1 --weather=1 --shots=1 --shot-dir="<dir>" --follow-cam=5 --hq-body
   ```
3. Inspecionar os prints com `read_file` e embuti-los no chat (copiando antes para o diretório de artifacts).

## 4. Exportar `.exe` + `.zip` e Subir no GitHub

```powershell
$running = Get-Process -Name "FrenteLeste" -ErrorAction SilentlyContinue
$targetExe = if ($running) { "build\FrenteLeste_Novo.exe" } else { "build\FrenteLeste.exe" }
& "C:\Users\Diplomat 2\Tools\godot-4.3\Godot_v4.3-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" $targetExe
Compress-Archive -Path $targetExe -DestinationPath "build\FrenteLeste.zip" -Force
git add -A
git commit -m "<mensagem objetiva>"
git push origin master
```
