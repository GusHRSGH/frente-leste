# Under Orders: Ostfront | Credits

**Creator and project lead**  
[Gustavo Henrique Rodrigues Santana](https://github.com/GusHRSGH) · @GusHRSGH  
Engine · [Godot Engine](https://godotengine.org/)

## Motion capture

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

Some movements were captured from videos made with Google Flow.

## The campaign's map

- **Heights:** *Terrain Tiles*, accessed 31 December 2026 from https://registry.opendata.aws/terrain-tiles. Reprojected, resampled, exaggerated and shaded by us (`tools/campaign_relief.py`). The tiles for this country are made from: Europe terrain data produced using Copernicus data and information funded by the European Union - EU-DEM layers; ETOPO1 global terrain, U.S. National Oceanic and Atmospheric Administration; GMTED2010 and SRTM terrain, courtesy of the U.S. Geological Survey.

- *Europe 1:2,000,000*, GSGS 4464, War Office, London 1944, public domain. Scans: Institute of Geography and Spatial Organization, Polish Academy of Sciences (RCIN), by way of the Internet Archive: [Central Europe](https://archive.org/details/rcin.org.pl.WA51_166411_PANC218-5-r1944_Europe-1-2-000-000-_155273), [West Central Russia](https://archive.org/details/rcin.org.pl.WA51_166644_PANC218-6-r1944_Europe-1-2-000-000-_155278), [Scandinavia](https://archive.org/details/rcin.org.pl.WA51_166311_PANC218-2-r1944_Europe-1-2-000-000-_154849), [North West Russia](https://archive.org/details/rcin.org.pl.WA51_166356_PANC218-3-r1944_Europe-1-2-000-000-_155268). Joined, coloured and overprinted by us.
- Forests and fields: Winkler, Karina; Fuchs, Richard; Rounsevell, Mark D A; Herold, Martin (2020): *HILDA+ Global Land Use Change between 1960 and 2019*. PANGAEA, <https://doi.org/10.1594/PANGAEA.921846>, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Year 1960, cut out and generalised by us.

## Soldiers, equipment and weapon finish

Pictures edited with [FLUX.2 klein 4B](https://huggingface.co/black-forest-labs/FLUX.2-klein-4b-fp8) by Black Forest Labs (Apache License 2.0), cut out with BiRefNet and turned into models with TRELLIS 2, all on our own machine. Bodies, fitting, rig and textures by our own tools.

## Pictures in the unit files

Cut and reduced by `tools/history_pictures.py`, all by way of Wikimedia Commons.

- *Taschenbuch Russisches Heer*, Oberkommando des Heeres, January 1941: [pages 52 and 53](https://commons.wikimedia.org/wiki/File:Taschebuch_Russisches_Heer_(OKH_Januar_1941)_German_WWII_booklet_on_Soviet_Russian_Red_Army_-_Rote_Armee_Uniformen_Kavallerist_Sergeant_Don-Kosak_cavalry_infantry_cosak_uniforms_-_No_known_copyright.jpg), [page 47](https://commons.wikimedia.org/wiki/File:Taschebuch_Russisches_Heer_(OKH_Januar_1941)_German_WWII_booklet_on_Soviet_Russian_Red_Army_-_M%C3%BCtze_Stahlhelm_Uniformen_Rote_Armee_Waffengattung_Farbe_caps_corps_colours_-_No_known_copyright.jpg). Marked public domain there.
- *Uniformtafel der Roten Armee*, about 1940, Hauptstaatsarchiv Stuttgart: [wall chart](https://commons.wikimedia.org/wiki/File:Uniform-_und_Abzeichentafel_der_Roten_Armee_42_x_59_cm_Hauptstaatsarchiv_Stuttgart._Soviet_Red_Army_WWII_uniforms_and_rank_insignia_German_text_wall_chart_ca_1940_No_known_copyright_restrictions.jpg). Marked public domain there.
- *Handbook on German Military Forces*, TM-E 30-451, Military Intelligence Division, US War Department, 1943: [plate I](https://commons.wikimedia.org/wiki/File:1943_Handbook_On_German_Military_Forces_Page_066_TM-E_30-451_Army_(Wehrmacht_)_continental_uniforms_officers_and_enlisted_men_-_no_known_copyright.jpg), [plate II](https://commons.wikimedia.org/wiki/File:1943_Handbook_On_German_Military_Forces_Page_067_TM-E_30-451_Army_(Wehrmacht_)_continental_uniforms_mobile_troops_-_no_known_copyright.jpg). A work of the US government; the uploads are marked [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), and our cuts of them are offered on the same terms. Changed: single figures cut out, what stood beside them removed, paper toned.

## Menu music

Instruments: [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE) by Versilian Studios (CC0 1.0). Arrangements by our own `tools/compose_songs.py`. Melodies in the public domain: Korobeiniki (folk song, 1861), The Internationale (Pierre De Geyter, 1888), Smelo, tovarishchi (Leonid Radin, 1896), Ein Heller und ein Batzen and Wenn die Soldaten (traditional, 19th century), Der gute Kamerad (Friedrich Silcher, 1825).

Elegy, Lacrimosa and Chorus are our own tunes (`tools/compose_laments.py`), played on the same instruments and on the tubular bell of the [Versilian Community Sample Library](https://github.com/sgossner/VCSL) (CC0 1.0).

Their choir: Wilkins, Julia; Seetharaman, Prem; Wahl, Alison; Pardo, Bryan (2018): *VocalSet: A Singing Voice Dataset* (1.2), <https://doi.org/10.5281/zenodo.1442513>, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Single held notes, retuned and layered by us.

## Models and audio

- [Models, vegetation and individual licences](../assets/models/tanks/CREDITS.md)
- [Field recordings, modifications and licences](FIELD_AUDIO.md)
- [Audio production notes](../assets/audio/README.md)

See each source for its own terms.
