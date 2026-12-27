"""Icône d'Éclipse. `icone.py dessine` crée icon.svg et icon.ico ; `icone.py pose <jeu.exe>` la met dans l'exécutable."""
import ctypes, io, math, os, struct, sys
from ctypes import wintypes as w

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JOUR, NUIT, ENCRE, CRAIE, LUNE = '#ff7a3d', '#0d1424', '#1d0b1f', '#fff1df', '#5fe6d2'


def dessin(taille, net=8):
    """Moitié jour, moitié nuit, l'astre à cheval ; les rayons ne sont dessinés que s'ils restent lisibles."""
    from PIL import Image, ImageDraw
    n = taille * net
    im = Image.new('RGBA', (n, n))
    d = ImageDraw.Draw(im)
    u = n / 256
    d.rectangle((0, 0, 128 * u, n), fill=JOUR)
    d.rectangle((128 * u, 0, n, n), fill=NUIT)
    r = 62 if taille >= 40 else 84
    if taille >= 40:
        nb = 40 if taille >= 96 else 24
        for i in range(nb):
            a = math.tau * (i + 0.5) / nb
            lg = 14 + 16 * (0.5 + 0.5 * math.cos(2 * a + 0.9)) ** 2
            p = [(128 + math.cos(a) * q) * u for q in (r + 14, r + 14 + lg)]
            q = [(128 + math.sin(a) * q) * u for q in (r + 14, r + 14 + lg)]
            ep = (6 if taille >= 96 else 10) * u
            c = LUNE if math.cos(a) > 0 else ENCRE
            d.line((p[0], q[0], p[1], q[1]), fill=c, width=int(ep))
            for k in (0, 1):
                d.ellipse((p[k] - ep / 2, q[k] - ep / 2, p[k] + ep / 2, q[k] + ep / 2), fill=c)
    b = (128 * u - r * u, 128 * u - r * u, 128 * u + r * u, 128 * u + r * u)
    d.pieslice(b, 90, 270, fill=ENCRE)
    d.pieslice(b, 270, 450, fill=CRAIE)
    m = Image.new('L', (n, n))
    ImageDraw.Draw(m).rounded_rectangle((0, 0, n - 1, n - 1), 54 * u, fill=255)
    im.putalpha(m)
    return im.resize((taille, taille), Image.LANCZOS)


def ico():
    tailles = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    f = []
    for t in tailles:
        im = dessin(t)
        o = io.BytesIO()
        if t == 256:
            im.save(o, 'PNG')
        else:     # format classique, compris partout
            px = im.transpose(1).convert('RGBA').tobytes('raw', 'BGRA')
            o.write(struct.pack('<IiiHHIIiiII', 40, t, t * 2, 1, 32, 0, len(px), 0, 0, 0, 0) + px + bytes(((t + 31) // 32 * 4) * t))
        f.append(o.getvalue())
    tete, pos = struct.pack('<HHH', 0, 1, len(f)), 6 + 16 * len(f)
    for t, x in zip(tailles, f):
        tete += struct.pack('<BBBBHHII', t % 256, t % 256, 0, 0, 1, 32, len(x), pos)
        pos += len(x)
    return tete + b''.join(f)


def svg():
    """Pour la fenêtre et la barre des tâches : le moteur la réduit lui-même, elle reste donc sans rayons."""
    s = '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256"><clipPath id="c"><rect width="256" height="256" rx="54"/></clipPath><g clip-path="url(#c)">'
    s += f'<rect width="128" height="256" fill="{JOUR}"/><rect x="128" width="128" height="256" fill="{NUIT}"/>'
    return s + f'<path d="M128 44A84 84 0 0 0 128 212Z" fill="{ENCRE}"/><path d="M128 44A84 84 0 0 1 128 212Z" fill="{CRAIE}"/></g></svg>\n'


def pose(exe):
    """Remplace les icônes de l'exécutable, comme le ferait un éditeur de ressources."""
    k = ctypes.WinDLL('kernel32', use_last_error=True)
    P = ctypes.c_void_p
    k.BeginUpdateResourceW.restype = P
    k.BeginUpdateResourceW.argtypes = [w.LPCWSTR, w.BOOL]
    k.UpdateResourceW.argtypes = [P, P, P, w.WORD, P, w.DWORD]
    k.EndUpdateResourceW.argtypes = [P, w.BOOL]
    with open(os.path.join(ICI, 'icon.ico'), 'rb') as f:
        b = f.read()
    n = struct.unpack_from('<H', b, 4)[0]
    h = k.BeginUpdateResourceW(exe, False)
    ok = bool(h)
    groupe = struct.pack('<HHH', 0, 1, n)
    nom = ctypes.create_unicode_buffer('GODOT_ICON')     # nom du groupe déjà présent dans l'exécutable de Godot
    for i in range(n):
        e = b[6 + 16 * i:22 + 16 * i]
        lg, pos = struct.unpack_from('<II', e, 8)
        ok = ok and k.UpdateResourceW(h, 3, i + 1, 1033, b[pos:pos + lg], lg)
        groupe += e[:12] + struct.pack('<H', i + 1)
    ok = ok and k.UpdateResourceW(h, 14, ctypes.addressof(nom), 1033, groupe, len(groupe))
    ok = ok and k.EndUpdateResourceW(h, False)
    if not ok:
        sys.exit('icône non posée : erreur %d' % ctypes.get_last_error())
    print('icône posée')


if sys.argv[1] == 'dessine':
    open(os.path.join(ICI, 'icon.ico'), 'wb').write(ico())
    open(os.path.join(ICI, 'icon.svg'), 'w', encoding='utf8', newline='\n').write(svg())
else:
    pose(sys.argv[2])
