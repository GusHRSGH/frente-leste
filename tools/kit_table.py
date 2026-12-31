"""Real sizes and detail of the carried pieces, and where each has its tile in the gear picture."""

ATLAS = (4096, 2048)
STRIP_Y, STRIP = 1600, (1024, 60)  # below this line: the straps, one strip of so many pixels each

# size: wide, high, deep in metres (0 = in proportion). shine: 0 cloth, 0.3 leather, 0.5 painted steel, 0.9 bare metal.
PIECES = {
    'de_helmet': dict(size=(0, 0, 0), tris=3600, exact=True, far=420, tile=512, shine=0.42, origin='rim'),
    'de_medhelmet': dict(size=(0, 0, 0), tris=3600, exact=True, far=420, tile=512, shine=0.42, origin='rim'),
    'de_fieldcap': dict(size=(0, 0, 0.262), tris=2400, exact=True, far=160, tile=256, shine=0.0, origin='rim'),
    'de_cap': dict(size=(0, 0, 0), tris=6400, exact=True, keep=True, far=420, tile=512, shine=0.05, origin='rim'),
    'de_beret': dict(size=(0, 0, 0), tris=5000, exact=True, keep=True, far=300, tile=256, shine=0.0, origin='rim'),
    'su_helmet': dict(size=(0, 0, 0), tris=3600, exact=True, far=420, tile=512, shine=0.42, origin='rim'),
    'su_medhelmet': dict(size=(0, 0, 0), tris=3600, exact=True, far=420, tile=512, shine=0.42, origin='rim'),
    'su_pilotka': dict(size=(0, 0, 0.262), tris=2400, exact=True, far=160, tile=256, shine=0.0, origin='rim'),
    'su_cap': dict(size=(0, 0, 0), tris=6400, exact=True, keep=True, far=420, tile=512, shine=0.05, origin='rim'),
    'su_tanker': dict(size=(0, 0, 0), tris=12000, exact=True, keep=True, far=520, tile=512, shine=0.24, origin='rim'),
    'de_pouch': dict(size=(0.165, 0.095, 0.05), tris=420, tile=256, shine=0.32),
    'de_pouch_mp': dict(size=(0.150, 0.215, 0.05), tris=420, tile=256, shine=0.03),
    'de_breadbag': dict(size=(0.235, 0.215, 0.065), tris=480, tile=512, shine=0.0),
    'de_canteen': dict(size=(0.125, 0.235, 0.080), tris=520, tile=256, shine=0.1),
    'de_mask': dict(size=(0.255, 0.115, 0.115), tris=480, tile=256, shine=0.5),
    'de_spade': dict(size=(0.155, 0.52, 0.045), tris=460, tile=256, shine=0.2),
    'de_bayonet': dict(size=(0.050, 0.42, 0.030), tris=300, tile=256, shine=0.5),
    'de_pack': dict(size=(0.36, 0.37, 0.15), tris=1000, tile=512, shine=0.02),
    'de_aframe': dict(size=(0.31, 0.34, 0.13), tris=1000, tile=512, shine=0.05),
    'de_holster': dict(size=(0.125, 0.22, 0.055), tris=380, tile=256, shine=0.36),
    'de_mapcase': dict(size=(0.20, 0.235, 0.035), tris=360, tile=256, shine=0.34),
    'de_medbag': dict(size=(0.27, 0.225, 0.095), tris=460, tile=512, shine=0.02),
    'de_ammobox': dict(size=(0.29, 0.185, 0.095), turn=90, tris=480, tile=256, shine=0.5),
    'de_tent': dict(size=(0.36, 0.115, 0.115), tris=520, tile=256, shine=0.0),
    'de_binoc': dict(size=(0.155, 0.125, 0.055), tris=600, tile=256, shine=0.5),
    'su_pouch': dict(size=(0.150, 0.110, 0.05), tris=420, tile=256, shine=0.3),
    'su_drumpouch': dict(size=(0.185, 0.195, 0.075), tris=440, tile=256, shine=0.0),
    'su_panbag': dict(size=(0.29, 0.29, 0.10), tris=520, tile=256, shine=0.0),
    'su_sidor': dict(size=(0.34, 0.42, 0.19), tris=1000, tile=512, shine=0.0),
    'su_gasbag': dict(size=(0.225, 0.27, 0.085), tris=480, tile=512, shine=0.0),
    'su_canteen': dict(size=(0.135, 0.205, 0.075), tris=460, tile=256, shine=0.03),
    'su_spade': dict(size=(0.155, 0.50, 0.040), tris=440, tile=256, shine=0.05),
    'su_holster': dict(size=(0.125, 0.22, 0.050), tris=380, tile=256, shine=0.32),
    'su_mapcase': dict(size=(0.215, 0.245, 0.035), tris=360, tile=256, shine=0.3),
    'su_medbag': dict(size=(0.28, 0.225, 0.095), tris=460, tile=512, shine=0.0),
    'su_binoc': dict(size=(0.155, 0.125, 0.055), tris=600, tile=256, shine=0.45),
    'su_coat': dict(size=(0.44, 0.135, 0.135), tris=560, tile=256, shine=0.0),
    'de_m24': dict(size=(0.066, 0.365, 0.066), tris=320, tile=256, shine=0.3, origin='mid'),
    'de_bundle': dict(size=(0.175, 0.365, 0.175), tris=700, tile=256, shine=0.35, origin='mid'),
    'su_rgd33': dict(size=(0.056, 0.20, 0.056), tris=300, tile=256, shine=0.45, origin='mid'),
    'su_bundle': dict(size=(0.16, 0.21, 0.16), tris=700, tile=256, shine=0.45, origin='mid'),
    'su_bottle': dict(size=(0.070, 0.245, 0.070), tris=300, tile=256, shine=0.8, origin='mid'),
    # New ones go to the end: whoever comes earlier keeps his tile.
    'su_helmet36': dict(size=(0, 0, 0), tris=3800, exact=True, far=420, tile=512, shine=0.42, origin='rim'),
    'su_capgreen': dict(size=(0, 0, 0), tris=6400, exact=True, keep=True, far=420, tile=512, shine=0.05, origin='rim'),
    'su_sailorcap': dict(size=(0, 0, 0), tris=5200, exact=True, keep=True, far=380, tile=256, shine=0.05, origin='rim'),
    'de_blackcap': dict(size=(0, 0, 0.262), tris=2400, exact=True, far=160, tile=256, shine=0.0, origin='rim'),
    'de_leaf': dict(size=(0, 0, 0), tris=4200, exact=True, like='de_helmet', far=700, tile=256, shine=0.0, origin='rim'),
    'de_helmband': dict(size=(0, 0, 0), tris=700, exact=True, like='de_helmet', far=120, tile=256, shine=0.0, origin='rim'),
}
STRAPS = ['de_belt', 'de_strap', 'su_belt', 'su_strap', 'mg_belt', 'de_buckle', 'su_buckle']


def strip_of(name):
    """u0, v0, u1, v1 of a strap's strip."""
    y = STRIP_Y + STRAPS.index(name) * STRIP[1]
    return [0.0, (y + 4) / ATLAS[1], STRIP[0] / ATLAS[0], (y + STRIP[1] - 4) / ATLAS[1]]


def _lay_out():
    at, x, y = {}, 0, 0
    big = [n for n in PIECES if PIECES[n]['tile'] == 512]
    small = [n for n in PIECES if PIECES[n]['tile'] == 256]
    for n in big:
        at[n] = (x, y, 512)
        x += 512
        if x >= ATLAS[0]:
            x, y = 0, y + 512
    # the rest of the last row of large tiles is left; the small ones begin below it
    y += 512 if x else 0
    x = 0
    for n in small:
        at[n] = (x, y, 256)
        x += 256
        if x >= ATLAS[0]:
            x, y = 0, y + 256
    assert y + (256 if x else 0) <= STRIP_Y, y
    return at


_AT = _lay_out()


def tile_of(name):
    return _AT[name]
