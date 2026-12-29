"""Dibuja el arte de Marea: una carta náutica inventada, el logotipo y los iconos.

Uso: python3 generar.py CARPETA_SALIDA
"""
import math
import random
import sys
from pathlib import Path

# Colores de una carta náutica: hondo casi blanco, bajío azul, tierra amarilla y avisos en magenta.
PAPEL, SONDA, BAJIO, ORILLA = "#F3F8F8", "#DCECF0", "#BFDDE5", "#9ECBD8"
TIERRA, COSTA, TINTA, MAGENTA = "#EFDFA8", "#7A6A35", "#17323F", "#A8276F"
ANCHO, ALTO, PASO = 1920, 1080, 10


def ruido(semilla, escala):
    azar = random.Random(semilla)
    tabla = {}

    def valor(i, j):
        return tabla.setdefault((i, j), azar.random())

    # Se rellena en orden fijo para que el dibujo salga igual en cada construcción.
    for i in range(-2, int(ANCHO / escala) + 4):
        for j in range(-2, int(ALTO / escala) + 4):
            valor(i, j)

    def f(x, y):
        x, y = x / escala, y / escala
        i, j = math.floor(x), math.floor(y)
        u, v = x - i, y - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        a = valor(i, j) * (1 - u) + valor(i + 1, j) * u
        b = valor(i, j + 1) * (1 - u) + valor(i + 1, j + 1) * u
        return a * (1 - v) + b * v - 0.5

    return f


CAPAS = [(ruido(21, 420), 1.0), (ruido(22, 190), 0.5), (ruido(23, 85), 0.22), (ruido(24, 38), 0.07)]


def altura(x, y):
    """Positivo es tierra; negativo, fondo del mar."""
    h = sum(f(x, y) * peso for f, peso in CAPAS)
    h += 1.25 * (x / ANCHO - 0.80) + 0.55 * (y / ALTO - 0.55)
    for cx, cy, radio, alto in ((1010, 800, 120, .62), (1180, 235, 85, .66), (560, 925, 75, .75)):
        h += alto * math.exp(-((x - cx) ** 2 + (y - cy) ** 2) / radio ** 2)
    return h


def contornos(nivel, malla, nx, ny):
    """Marching squares con borde bajo, para que todas las curvas queden cerradas."""
    siguiente = {}

    def corte(a, b):
        (i, j), (k, l) = a, b
        va, vb = malla[a], malla[b]
        t = (nivel - va) / (vb - va)
        t = min(max(t, 0.02), 0.98)
        return (round((i + (k - i) * t) * PASO, 1), round((j + (l - j) * t) * PASO, 1))

    for i in range(-1, nx):
        for j in range(-1, ny):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            dentro = [malla[p] >= nivel for p in q]
            cruces = [n for n in range(4) if dentro[n] != dentro[(n + 1) % 4]]
            # Orientación fija: lo alto siempre queda al mismo lado.
            sal = [n for n in cruces if dentro[n]]
            ent = [n for n in cruces if not dentro[n]]
            if len(cruces) == 4:
                pares = [(sal[0], ent[0]), (sal[1], ent[1])]
            else:
                pares = list(zip(sal, ent))
            for s, e in pares:
                pa = corte(q[s], q[(s + 1) % 4])
                pb = corte(q[e], q[(e + 1) % 4])
                siguiente.setdefault(pa, []).append(pb)
    trozos = []
    while siguiente:
        inicio = next(iter(siguiente))
        punto, curva = inicio, []
        while punto in siguiente:
            curva.append(punto)
            destinos = siguiente[punto]
            nuevo = destinos.pop()
            if not destinos:
                del siguiente[punto]
            punto = nuevo
        if len(curva) < 7:
            continue
        medio = lambda a, b: f"{(a[0] + b[0]) / 2:.1f} {(a[1] + b[1]) / 2:.1f}"
        d = "M" + medio(curva[-1], curva[0])
        for n, p in enumerate(curva):
            d += f"Q{p[0]} {p[1]} {medio(p, curva[(n + 1) % len(curva)])}"
        trozos.append(d + "Z")
    return "".join(trozos)


def rosa(cx, cy, r):
    s = [f'<g transform="translate({cx} {cy})" fill="none" stroke="{MAGENTA}" stroke-width="1.2" opacity=".62">']
    s.append(f'<circle r="{r}"/><circle r="{r * .82:.1f}"/><circle r="{r * .5:.1f}"/>')
    for g in range(0, 360, 5):
        largo = .82 if g % 30 == 0 else (.9 if g % 10 == 0 else .95)
        a = math.radians(g)
        s.append(f'<path d="M{math.sin(a) * r:.1f} {-math.cos(a) * r:.1f}L{math.sin(a) * r * largo:.1f} {-math.cos(a) * r * largo:.1f}"/>')
    s.append(f'<path fill="{MAGENTA}" stroke="none" d="M0 {-r * 1.2:.1f}L{r * .09:.1f} {-r * .5:.1f}L0 {-r * .58:.1f}L{-r * .09:.1f} {-r * .5:.1f}Z"/>')
    s.append(f'<path d="M0 {-r * .5:.1f}V{r * .8:.1f}M{-r * .5:.1f} 0H{r * .5:.1f}"/></g>')
    return "".join(s)


def carta(con_textos=True):
    nx, ny = ANCHO // PASO + 1, ALTO // PASO + 1
    malla = {}
    for i in range(-1, nx + 1):
        for j in range(-1, ny + 1):
            borde = i < 0 or j < 0 or i == nx or j == ny
            malla[i, j] = -9 if borde else altura(i * PASO, j * PASO)
    s = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {ANCHO} {ALTO}" width="{ANCHO}" height="{ALTO}">',
         f'<rect width="{ANCHO}" height="{ALTO}" fill="{PAPEL}"/>']
    s.append(f'<path fill="none" stroke="{TINTA}" stroke-opacity=".10" d="'
             + "".join(f"M{x} 0V{ALTO}" for x in range(240, ANCHO, 360))
             + "".join(f"M0 {y}H{ANCHO}" for y in range(180, ALTO, 360)) + '"/>')
    for nivel, color in ((-.62, None), (-.47, None), (-.34, SONDA), (-.22, SONDA), (-.12, BAJIO), (-.05, ORILLA)):
        relleno = f'fill="{color}"' if color else 'fill="none"'
        s.append(f'<path {relleno} fill-rule="evenodd" stroke="#4F8DA0" stroke-opacity=".55" stroke-width="1" d="{contornos(nivel, malla, nx, ny)}"/>')
    s.append(f'<path fill="{TIERRA}" fill-rule="evenodd" stroke="{COSTA}" stroke-width="1.8" d="{contornos(0, malla, nx, ny)}"/>')
    for nivel in (.14, .28, .42, .56):
        s.append(f'<path fill="none" stroke="{COSTA}" stroke-opacity=".38" stroke-width="1" d="{contornos(nivel, malla, nx, ny)}"/>')
    if con_textos:
        azar = random.Random(7)
        s.append(f'<g font-family="Cabin, sans-serif" font-size="13" fill="{TINTA}" fill-opacity=".45" text-anchor="middle">')
        for x in range(70, ANCHO, 118):
            for y in range(60, ALTO - 40, 92):
                px, py = x + azar.uniform(-34, 34), y + azar.uniform(-26, 26)
                h = altura(px, py)
                if h < -.08 and math.hypot(px - 330, py - 420) > 165 \
                        and not (520 < px < 1010 and 410 < py < 500) and not (580 < px < 800 and 105 < py < 185):
                    s.append(f'<text x="{px:.0f}" y="{py:.0f}">{max(1, round((-h) ** 1.5 * 95))}</text>')
        s.append("</g>")
        s.append(rosa(330, 420, 118))
        nombres = ((760, 470, 46, 5, "Mar de Fondo", 0), (690, 145, 24, 1, "Canal de los Lunes", -8),
                   (1225, 1062, 21, 1, "Punta Siesta", 0), (1425, 395, 21, 1, "Monte Abril", 0))
        s.append(f'<g font-family="EB Garamond, serif" font-style="italic" fill="{TINTA}" fill-opacity=".72" text-anchor="middle">')
        for x, y, cuerpo, aire, texto, giro in nombres:
            s.append(f'<text x="{x}" y="{y}" font-size="{cuerpo}" letter-spacing="{aire}" transform="rotate({giro} {x} {y})">{texto}</text>')
        s.append("</g>")
    s.append("</svg>")
    return "".join(s)


def logo(lado=256, fondo=True):
    """Tres isóbatas alrededor de una boya."""
    base = f'<rect width="64" height="64" rx="15" fill="{BAJIO}"/>' if fondo else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="{lado}" height="{lado}">{base}'
            f'<path fill="{SONDA}" stroke="{TINTA}" stroke-width="2.6" d="M10 35C8 19 22 9 36 10C50 11 58 23 54 36C50 50 38 55 27 54C17 53 11 46 10 35Z"/>'
            f'<path fill="{PAPEL}" stroke="{TINTA}" stroke-width="2.6" d="M18 35C17 25 26 18 35 19C44 20 48 27 46 35C44 43 36 47 29 46C22 45 18 41 18 35Z"/>'
            f'<circle cx="34" cy="32" r="6.5" fill="{MAGENTA}"/></svg>')


def icono(fondo, dibujo):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">'
            f'<rect x="3" y="3" width="58" height="58" rx="14" fill="{fondo}"/>{dibujo}</svg>')


def cono(y, arriba, color):
    return f'<path fill="{color}" d="M32 {y}L42 {y + 14}H22Z"/>' if arriba else f'<path fill="{color}" d="M32 {y + 14}L42 {y}H22Z"/>'


# Las marcas cardinales reales (norte, sur, este) distinguen los tres asistentes sin copiar logotipos ajenos.
def terminal(y1, a1, y2, a2, tinta, linea):
    return (cono(y1, a1, tinta) + cono(y2, a2, tinta)
            + f'<path fill="none" stroke="{linea}" stroke-width="4" stroke-linecap="round" d="M20 51H44"/>')


ICONOS = {
    "marea-ia": icono(TINTA, f'<path fill="{TIERRA}" d="M32 23L4 13V31ZM32 23L60 13V31Z" opacity=".8"/><path fill="{PAPEL}" d="M27 28H37L41 53H23Z"/><rect x="26" y="17" width="12" height="11" rx="2" fill="{MAGENTA}"/><path fill="{MAGENTA}" d="M25.500 35H38.200L39.200 42H24.400Z"/>'),
    "marea-claude": icono(TIERRA, terminal(13, True, 29, True, TINTA, MAGENTA)),
    "marea-codex": icono(SONDA, terminal(13, False, 29, False, TINTA, MAGENTA)),
    "marea-gemini": icono(MAGENTA, terminal(13, True, 29, False, PAPEL, TIERRA)),
    "marea-bienvenida": icono(ORILLA, f'<circle cx="32" cy="32" r="19" fill="{PAPEL}" stroke="{TINTA}" stroke-width="3"/><path fill="{MAGENTA}" d="M32 14L38 32H26Z"/><path fill="{TINTA}" d="M32 50L26 32H38Z"/>'),
    "marea-instalar": icono(TINTA, f'<path fill="none" stroke="{PAPEL}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" d="M32 14V38M22 29L32 39L42 29"/><path fill="none" stroke="{TIERRA}" stroke-width="5" stroke-linecap="round" d="M17 50H47"/>'),
}


def boton(dibujo, color, fondo="none"):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="30" height="32" viewBox="0 0 30 32">'
            f'<circle cx="15" cy="16" r="10.5" fill="{fondo}"/><path fill="none" stroke="{color}" stroke-width="1.8" stroke-linecap="round" d="{dibujo}"/></svg>')


def tema_ventanas(carpeta):
    """Tema de bordes para xfwm4."""
    carpeta.mkdir(parents=True, exist_ok=True)
    formas = {"close": "M11 12L19 20M19 12L11 20", "maximize": "M11 12H19V20H11Z", "hide": "M11 19H19",
              "shade": "M11 13H19", "stick": "M15 13V19M12 16H18", "menu": "M11 13H19M11 16H19M11 19H19"}
    for nombre, forma in formas.items():
        rojo = nombre == "close"
        estados = {"active": boton(forma, TINTA), "inactive": boton(forma, "#7F939C"),
                   "prelight": boton(forma, "#FFFFFF" if rojo else TINTA, MAGENTA if rojo else BAJIO),
                   "pressed": boton(forma, "#FFFFFF", "#7E1A52" if rojo else "#4F8DA0")}
        for estado, svg in estados.items():
            (carpeta / f"{nombre}-{estado}.svg").write_text(svg, encoding="utf-8")
            if nombre in ("maximize", "shade", "stick"):
                (carpeta / f"{nombre}-toggled-{estado}.svg").write_text(svg, encoding="utf-8")
    liso = '<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}"><rect width="{w}" height="{h}" fill="{c}"/>{x}</svg>'
    for estado, fondo, linea in (("active", SONDA, "#4F8DA0"), ("inactive", PAPEL, "#A9BCC3")):
        for n in range(1, 6):
            (carpeta / f"title-{n}-{estado}.svg").write_text(liso.format(w=8, h=32, c=fondo, x=f'<rect width="8" height="1" fill="{linea}"/>'), encoding="utf-8")
        esquinas = {"top-left": (6, 32, f'<path fill="{linea}" d="M0 0H6V1H1V32H0Z"/>'),
                    "top-right": (6, 32, f'<path fill="{linea}" d="M0 0H6V32H5V1H0Z"/>'),
                    "left": (1, 8, f'<rect width="1" height="8" fill="{linea}"/>'),
                    "right": (1, 8, f'<rect width="1" height="8" fill="{linea}"/>'),
                    "bottom": (8, 1, f'<rect width="8" height="1" fill="{linea}"/>'),
                    "bottom-left": (12, 1, f'<rect width="12" height="1" fill="{linea}"/>'),
                    "bottom-right": (12, 1, f'<rect width="12" height="1" fill="{linea}"/>')}
        for parte, (w, h, extra) in esquinas.items():
            (carpeta / f"{parte}-{estado}.svg").write_text(liso.format(w=w, h=h, c=fondo, x=extra), encoding="utf-8")
    (carpeta / "themerc").write_text(
        f"active_text_color={TINTA}\ninactive_text_color=#7F939C\ntitle_font=Cabin Bold 11\n"
        "button_layout=O|HMC\nbutton_offset=6\nbutton_spacing=0\ntitle_alignment=center\n"
        "full_width_title=true\ntitle_shadow_active=false\ntitle_shadow_inactive=false\n"
        "title_vertical_offset_active=0\ntitle_vertical_offset_inactive=0\nshow_app_icon=false\n", encoding="utf-8")


if __name__ == "__main__":
    salida = Path(sys.argv[1])
    salida.mkdir(parents=True, exist_ok=True)
    (salida / "fondo.svg").write_text(carta(), encoding="utf-8")
    (salida / "fondo-liso.svg").write_text(carta(False), encoding="utf-8")
    (salida / "marea.svg").write_text(logo(), encoding="utf-8")
    for nombre, svg in ICONOS.items():
        (salida / f"{nombre}.svg").write_text(svg, encoding="utf-8")
    tema_ventanas(salida / "xfwm4")
