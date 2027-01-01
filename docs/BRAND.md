# Under Orders: Ostfront | Visual identity

Use **Under Orders: Ostfront** on first mention and **Ostfront** thereafter. In the full logo, center the series name **UNDER ORDERS** above **OSTFRONT**, flanked by red rules. The compact icon keeps the compass needle. Keep dates out of the title.

[Wide banner](../.github/ostfront.png) · [Social preview](../.github/social-preview.jpg)

A whole compass needle lies across the first O, on its pin, with the red half to the east: *Ost* is east. Always draw both halves; the red half alone reads as an arrow. The icon uses the same outline on a dark field. Keep the lettering in ivory and allow at least half a letter height of clear space.

The banner, social preview, header capsule and wallpaper use in-engine views of the company on the march, captured in Godot at 3840 × 2160 with `tools/loading_shots.gd` and lettered by `tools/promo_art.py`.

## Artwork

- [Editable vector wordmark](../.github/branding/wordmark.svg)
- [Transparent wordmark](../assets/branding/wordmark.png) and [full logo](../assets/branding/logo.png)
- [Vector icon](../assets/branding/ostfront.svg) and [Windows icon](../assets/branding/ostfront.ico)
- [Painted icon, 512 × 512](../assets/branding/ostfront.png), [first picture](../assets/branding/boot_splash.png) and [mouse pointer](../assets/branding/pointer.png)
- [Steam header capsule, 920 × 430](../.github/branding/steam-header.png)
- [Desktop wallpaper, 3840 × 2160](../.github/branding/ostfront-4k.jpg)

The painted icon, the `.ico`, the vectors, the wordmark, the full logo, the first picture and the pointer come from `python tools/brand.py`. Edit the script, not the images, then import. Sizes up to 32 pixels are drawn flat, without wear.

The loading screen uses six in-engine views of the march, without flag or tanks: `tools/loading_shots.gd` takes them and `tools/loading_grade.py` tones them down.

## Windows builds

The export target is `build/Ostfront.exe`. Export with:

```powershell
python tools/windows_exe.py "C:/path/to/Godot_v4.3-stable_win64_console.exe"
```

It copies the export template to `build/template/`, writes the icon, name and version into the copy, exports from it and removes it. A plain export from the editor stops with a missing template, so a build with the engine's icon cannot slip out. The window icon and the executable icon are separate. When building with an embedded pack, test the exported file before distribution. See the [Godot Windows icon guide](https://docs.godotengine.org/en/4.3/tutorials/export/changing_application_icon_for_windows.html).

## Repository description

Real-time tactics on the Eastern Front. Command infantry and armour, plan orders while paused and take direct control of tanks. Built with Godot.

## Suggested topics

`godot` · `godot4` · `gdscript` · `real-time-tactics` · `strategy-game` · `ww2` · `eastern-front` · `wargame`
