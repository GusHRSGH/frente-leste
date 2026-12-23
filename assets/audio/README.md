# Estrutura de Áudio Externo — Frente Leste 1941

O `AudioManager` / `SoundBank` carrega automaticamente qualquer arquivo `.ogg`, `.wav` ou `.mp3` colocado nas pastas abaixo (suportando variações numeradas como `rifle_01.ogg`, `rifle_02.ogg`). Enquanto a pasta estiver vazia, o jogo usa o sintetizador procedural integrado como fallback automático.

```text
assets/audio/
├─ ui/
│  ├─ hover_01.ogg
│  ├─ click_01.ogg
│  └─ order_confirm_01.ogg
├─ ambience/
│  ├─ menu_wind.ogg
│  ├─ wind.ogg
│  ├─ rain.ogg
│  ├─ crickets.ogg
│  └─ distant_front.ogg
├─ sfx/
│  ├─ rifle_01.ogg, rifle_02.ogg
│  ├─ smg_01.ogg
│  ├─ mg_01.ogg
│  ├─ cannon_01.ogg
│  ├─ explosion_01.ogg
│  └─ tank_engine_01.ogg
└─ voices/
   ├─ de/   (Wehrmacht — alemão)
   │  ├─ select_01.ogg, move_01.ogg, attack_01.ogg
   │  ├─ under_fire_01.ogg, reload_01.ogg, grenade_01.ogg
   │  └─ casualty_01.ogg, capture_01.ogg, retreat_01.ogg, victory_01.ogg
   └─ ru/   (Exército Vermelho — russo)
      ├─ select_01.ogg, move_01.ogg, attack_01.ogg
      ├─ under_fire_01.ogg, reload_01.ogg, grenade_01.ogg
      └─ casualty_01.ogg, capture_01.ogg, retreat_01.ogg, victory_01.ogg
```

Os arquivos do menu (`music/menu_*`, `ambience/menu_wind`, `menu_radio`, `far_*`, `ui/paper_*`, `ui/stamp_01`) são sintetizados por `tools/compose_menu_audio.py`. Nada é gravação.
