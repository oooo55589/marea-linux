"""Arranca la ISO en QEMU como si fuera un USB y sigue las órdenes de dentro.sh.

Uso: python3 probar.py MAREA.iso CARPETA_RESULTADOS [uefi] [bios] [poca] [instalar] [actualizar]

La ISO no se modifica. El guion de pruebas va en un segundo disco virtual y se lanza tecleando
en una terminal, como haría una persona. Dentro escribe por el puerto serie:
  @@HOLA | @@FOTO nombre | @@TECLAS a b | @@ESCRIBE texto | @@SINRED | @@SACAUSB | @@FIN
y todo lo demás se guarda en informe.txt.
«actualizar» necesita los .deb en la carpeta paquetes/ junto a la ISO y el puerto 8000 libre.
"""
import csv
import functools
import http.server
import json
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

AQUI = Path(__file__).resolve().parent
ISO, SALIDA = Path(sys.argv[1]).resolve(), Path(sys.argv[2])
PARTES = sys.argv[3:] or ["uefi", "bios", "poca", "instalar"]
SALIDA.mkdir(parents=True, exist_ok=True)
INFORME = open(SALIDA / "informe.txt", "a", encoding="utf-8", buffering=1)
ANCHO, ALTO = 1600, 900
CLAVE = "prueba1234"  # solo existe dentro de la máquina virtual desechable
# Teclas de la distribución española que no coinciden con su nombre en QEMU.
ES = {" ": ["spc"], "-": ["slash"], "/": ["shift", "7"], ".": ["dot"], ",": ["comma"], ";": ["shift", "comma"], "?": ["shift", "minus"]}
fallos = []


def anotar(texto):
    print(texto, flush=True)
    INFORME.write(texto + "\n")
    if texto.startswith("FALLO"):
        fallos.append(texto)


class Maquina:
    def __init__(self, nombre, uefi, red, disco=None, iso=True, memoria=8192, vars_=None):
        self.nombre, self.fotos = nombre, 0
        self.dir = Path(tempfile.mkdtemp(prefix=f"vm-{nombre}-"))
        guion = self.dir / "guion.img"
        subprocess.run(["mkfs.vfat", "-n", "PRUEBAS", "-C", str(guion), "4096"], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["mcopy", "-i", str(guion), str(AQUI / "dentro.sh"), "::dentro.sh"], check=True)
        discos = ["-drive", f"if=virtio,format=qcow2,file={disco}"] if disco else []
        orden = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", str(memoria), "-display", "none",
                 "-device", f"virtio-vga,xres={ANCHO},yres={ALTO}", "-device", "qemu-xhci", "-device", "usb-tablet",
                 "-qmp", f"unix:{self.dir}/qmp,server=on,wait=off", "-serial", f"unix:{self.dir}/serie,server=on,wait=off",
                 *discos, "-drive", f"if=virtio,format=raw,file={guion}"]
        if uefi:
            shutil.copy(vars_ or "/usr/share/OVMF/OVMF_VARS_4M.ms.fd", self.dir / "vars.fd")
            orden += ["-machine", "q35,smm=on", "-global", "driver=cfi.pflash01,property=secure,value=on",
                      "-drive", "if=pflash,format=raw,unit=0,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.ms.fd",
                      "-drive", f"if=pflash,format=raw,unit=1,file={self.dir}/vars.fd"]
        else:
            orden += ["-machine", "q35"]
        if iso:
            orden += ["-drive", f"if=none,id=usb,format=raw,readonly=on,file={ISO}", "-device", "usb-storage,id=lapiz,drive=usb,bootindex=1"]
        orden += ["-nic", "user,id=red,model=virtio-net-pci" if red else "none"]
        self.proceso = subprocess.Popen(orden)
        self.serie = self.enchufe("serie")
        self.qmp = self.enchufe("qmp").makefile("rw")
        self.qmp.readline()
        self.reinicios = 0
        self.pedir("qmp_capabilities")

    def enchufe(self, nombre):
        for _ in range(50):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(str(self.dir / nombre))
                return s
            except OSError:
                time.sleep(0.2)
        raise RuntimeError("QEMU no arranca")

    def pedir(self, orden, **datos):
        self.qmp.write(json.dumps({"execute": orden, "arguments": datos}) + "\n")
        self.qmp.flush()
        while True:
            r = json.loads(self.qmp.readline())
            self.reinicios += r.get("event") == "RESET"
            if "error" in r:
                raise RuntimeError(r["error"]["desc"])
            if "return" in r:
                return r

    def foto(self, nombre):
        self.fotos += 1
        self.capturar(SALIDA / f"{self.nombre}-{self.fotos:02d}-{nombre}.png")

    def capturar(self, ruta):
        self.pedir("screendump", filename=str(ruta.resolve()), format="png")

    def leer(self):
        """Lo que se ve en pantalla: [(renglón, texto, x, y)] con el centro de cada palabra."""
        png, grande = self.dir / "p.png", self.dir / "g.png"
        self.capturar(png)
        subprocess.run(["convert", str(png), "-colorspace", "Gray", "-resize", "200%", str(grande)], check=True)
        tsv = subprocess.run(["tesseract", str(grande), "-", "-l", "spa", "--psm", "11", "tsv"],
                             check=True, capture_output=True, text=True).stdout
        return [((f["block_num"], f["par_num"], f["line_num"]), f["text"].lower(),
                 (int(f["left"]) + int(f["width"]) // 2) // 2, (int(f["top"]) + int(f["height"]) // 2) // 2)
                for f in csv.DictReader(tsv.splitlines(), delimiter="\t", quoting=csv.QUOTE_NONE) if (f["text"] or "").strip()]

    def buscar(self, frase, limite=60):
        """Espera a que la frase aparezca; devuelve el centro de la aparición más baja, o None."""
        buscadas, fin = frase.lower().split(), time.time() + limite
        while True:
            palabras = self.leer()
            halladas = []
            for i in range(len(palabras) - len(buscadas) + 1):
                tramo = palabras[i:i + len(buscadas)]
                if len({p[0] for p in tramo}) == 1 and all(b in p[1] for b, p in zip(buscadas, tramo)):
                    halladas.append((sum(p[2] for p in tramo) // len(tramo), tramo[0][3]))
            if halladas:
                return max(halladas, key=lambda h: h[1])
            if time.time() > fin:
                return None
            time.sleep(3)

    def pulsar(self, frase, limite=60):
        lugar = self.buscar(frase, limite)
        if not lugar:
            self.foto("no-encuentro")
            raise RuntimeError(f"no aparece «{frase}» en pantalla")
        self.clic(*lugar)
        time.sleep(3)

    def teclas(self, *nombres):
        self.pedir("send-key", keys=[{"type": "qcode", "data": n} for n in nombres])
        time.sleep(0.15)

    def escribir(self, texto):
        for c in texto:
            self.teclas(*(ES.get(c) or (["shift", c.lower()] if c.isupper() else [c])))

    def clic(self, x, y):
        self.pedir("input-send-event", events=[{"type": "abs", "data": {"axis": e, "value": int(v * 32767 / t)}}
                                               for e, v, t in (("x", x, ANCHO), ("y", y, ALTO))])
        for abajo in (True, False):
            time.sleep(0.15)
            self.pedir("input-send-event", events=[{"type": "btn", "data": {"button": "left", "down": abajo}}])

    def listo(self):
        """Espera a que el escritorio termine de cargar: la máquina de GitHub a veces va lenta."""
        if not self.buscar("primeros pasos", 300):
            self.foto("sin-escritorio")
            raise RuntimeError("el escritorio no aparece")
        time.sleep(10)

    def esperar_reinicio(self, antes, limite=300):
        """Espera el RESET de QEMU: hasta entonces la pantalla que se ve es la de antes."""
        fin = time.time() + limite
        while self.reinicios == antes:
            if time.time() > fin:
                raise RuntimeError("la máquina no se reinicia")
            time.sleep(3)
            self.pedir("query-status")  # los avisos de QEMU se leen al pedir algo

    def seguir(self, modo, limite, clave=None, intentos=2, root=False):
        """Lanza dentro.sh en una terminal y atiende sus peticiones hasta @@FIN."""
        self.teclas("ctrl", "alt", "t")
        time.sleep(8)
        self.escribir("sudo mount -L PRUEBAS /mnt")
        self.teclas("ret")
        time.sleep(3)
        if clave:
            self.escribir(clave)
            self.teclas("ret")
            time.sleep(3)
        # Como root va con systemd-run: en el sistema instalado sudo pide contraseña y sin terminal no puede.
        self.escribir(f"sudo systemd-run sh /mnt/dentro.sh {modo}; exit" if root else
                      f"sudo chmod 666 /dev/ttyS0; setsid -f sh /mnt/dentro.sh {modo}; exit")
        self.foto("terminal")
        self.teclas("ret")
        inicio, resto, vivo = time.time(), b"", False
        fin = inicio + limite
        self.serie.settimeout(5)
        while time.time() < fin:
            try:
                resto += self.serie.recv(65536)
            except TimeoutError:
                if not vivo and time.time() > inicio + 60:
                    if intentos > 1:
                        self.foto("reintento")
                        return self.seguir(modo, limite, clave, intentos - 1, root)
                    break
                continue
            *lineas, resto = resto.split(b"\n")
            for linea in lineas:
                linea = linea.decode(errors="replace").rstrip("\r")
                orden, _, dato = linea.partition(" ")
                if orden == "@@FIN":
                    return
                if orden == "@@HOLA":
                    vivo = True
                elif orden == "@@FOTO":
                    self.foto(dato)
                elif orden == "@@TECLAS":
                    self.teclas(*dato.split())
                elif orden == "@@ESCRIBE":
                    self.escribir(dato)
                elif orden == "@@SACAUSB":
                    self.pedir("device_del", id="lapiz")
                elif orden == "@@SINRED":
                    self.pedir("set_link", name="red", up=False)
                else:
                    anotar(linea)
        self.foto("sin-respuesta")
        anotar(f"FALLO {self.nombre}: el guion {'no terminó en %d s' % limite if vivo else 'no llegó a empezar'}")

    def apagar(self):
        self.proceso.terminate()
        self.proceso.wait(30)


def uefi():
    m = Maquina("uefi", uefi=True, red=True)
    try:
        for espera, nombre in ((4, "menu-4s"), (3, "menu-7s"), (11, "arrancando"), (22, "a-los-40s"), (35, "inicio")):
            time.sleep(espera)
            m.foto(nombre)
        m.listo()
        m.seguir("uefi", 1200)
    finally:
        m.apagar()


def bios():
    m = Maquina("bios", uefi=False, red=False)
    try:
        m.listo()
        m.foto("inicio-sin-internet")
        m.seguir("bios", 1800)
    finally:
        m.apagar()


def poca():
    m = Maquina("poca", uefi=False, red=True, memoria=3072)
    try:
        m.listo()
        m.foto("inicio-3gb")
        m.seguir("poca", 600)
    finally:
        m.apagar()


def diagnostico():
    m = Maquina("diagnostico", uefi=True, red=True)
    try:
        m.listo()
        m.seguir("diagnostico", 1500)
    finally:
        m.apagar()


def en_vivo(modo, limite, memoria=16384):
    """Partes que son solo la sesión del USB y un guion."""
    m = Maquina(modo, uefi=True, red=True, memoria=memoria)
    try:
        m.listo()
        m.seguir(modo, limite)
    finally:
        m.apagar()


def firefox():
    m = Maquina("firefox", uefi=True, red=True)
    try:
        m.listo()
        m.seguir("firefox", 1500)
    finally:
        m.apagar()


def carga(memoria):
    m = Maquina(f"carga{memoria // 1024}", uefi=True, red=True, memoria=memoria)
    try:
        m.listo()
        m.seguir("carga", 1800)
    finally:
        m.apagar()


def instalar_en_disco():
    """Instala en un disco virtual nuevo; devuelve el disco y las variables UEFI para arrancarlo."""
    disco = Path(tempfile.mkdtemp()) / "disco.qcow2"
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disco), "40G"], check=True)
    m = Maquina("instalar", uefi=True, red=False, disco=disco)
    try:
        m.listo()
        m.foto("en-vivo")
        m.seguir("instalar", 300)
        for paso in ("bienvenida", "ubicacion", "teclado"):
            m.buscar("siguiente")
            m.foto(paso)
            m.pulsar("siguiente")
        m.buscar("borrar el disco")
        m.foto("particiones")
        m.pulsar("borrar el disco")
        m.foto("borrar-elegido")
        m.pulsar("siguiente")
        m.escribir("Prueba")  # el instalador ya deja el cursor en el nombre
        for _ in range(3):  # usuario y nombre del equipo se rellenan solos
            m.teclas("tab")
        m.escribir(CLAVE)
        m.teclas("tab")
        m.escribir(CLAVE)
        m.foto("usuario")
        m.pulsar("siguiente")
        m.foto("resumen")
        m.teclas("alt", "i")
        time.sleep(3)
        m.foto("confirmacion")
        if m.buscar("instalar ahora", 10):
            m.pulsar("instalar ahora")
        else:
            m.teclas("alt", "i")
        inicio = time.time()
        while time.time() < inicio + 2400:
            m.foto("instalando")
            if m.buscar("reiniciar ahora", 90):
                break
            if m.buscar("instalación fall", 0):
                break
        m.foto("final")
        if not m.buscar("reiniciar ahora", 0):
            raise RuntimeError("la instalación no terminó bien")
        anotar(f"BIEN  instalación completa en {(time.time() - inicio) / 60:.0f} minutos")
    finally:
        m.apagar()
    return disco, m.dir / "vars.fd"


def entrar(d, aviso=None):
    """Entra con la contraseña en el sistema instalado; «aviso» es un texto que debe salir nada más entrar."""
    d.buscar("iniciar sesión", 300)
    d.foto("entrada")
    d.escribir(CLAVE)
    d.foto("clave")
    d.teclas("ret")
    if aviso:  # la notificación dura poco: se busca antes que nada
        anotar(f"{'BIEN ' if d.buscar(aviso, 120) else 'FALLO'} aviso «{aviso}» al entrar")
        d.foto("aviso")
    for espera in (3, 12, 30):
        time.sleep(espera)
        d.foto("tras-entrar")
    if not d.buscar("primeros pasos", 60):
        anotar("AVISO la primera entrada no llegó al escritorio; se repite")
        d.teclas("shift")
        time.sleep(5)
        d.foto("segundo-intento")
        d.escribir(CLAVE)
        d.teclas("ret")
    d.listo()
    d.foto("escritorio")


def instalar():
    disco, variables = instalar_en_disco()
    # Segundo arranque: solo el disco, sin la ISO.
    d = Maquina("instalado", uefi=True, red=True, disco=disco, iso=False, vars_=variables)
    try:
        entrar(d)
        d.seguir("instalado", 1500, CLAVE)
    finally:
        d.apagar()


def apps():
    disco, variables = instalar_en_disco()
    d = Maquina("apps", uefi=True, red=True, disco=disco, iso=False, vars_=variables)
    try:
        entrar(d)
        d.seguir("apps", 2400, CLAVE, root=True)
    finally:
        d.apagar()


def actualizar():
    repos = Path(tempfile.mkdtemp(prefix="repos-"))
    subprocess.run(["bash", str(AQUI / "repos.sh"), str(ISO.parent / "paquetes"), str(repos)], check=True)
    # Desde la máquina virtual, este equipo es 10.0.2.2.
    servidor = http.server.ThreadingHTTPServer(("127.0.0.1", 8000),
                                               functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(repos)))
    threading.Thread(target=servidor.serve_forever, daemon=True).start()
    try:
        disco, variables = instalar_en_disco()
        d = Maquina("actualizar", uefi=True, red=True, disco=disco, iso=False, vars_=variables)
        try:
            for fase, limite in ((1, 2400), (2, 1500), (3, 1500)):
                antes = d.reinicios
                entrar(d, "actualizado" if fase == 2 else None)
                d.seguir(f"actualizar{fase}", limite, CLAVE, root=True)
                if fase < 3:
                    d.esperar_reinicio(antes)
        finally:
            d.apagar()
    finally:
        servidor.shutdown()
        servidor.server_close()


for parte in PARTES:
    anotar(f"\n### {parte}")
    try:
        {"uefi": uefi, "bios": bios, "poca": poca, "instalar": instalar, "actualizar": actualizar, "apps": apps, "firefox": firefox, "desgaste": lambda: en_vivo("desgaste", 6000),
         "abrecierra": lambda: en_vivo("abrecierra", 6000), "llena": lambda: en_vivo("llena", 1200), "sinusb": lambda: en_vivo("sinusb", 900), "diagnostico": diagnostico,
         "carga8g": lambda: carga(8192), "carga16g": lambda: carga(16384)}[parte.rstrip("0123456789")]()
    except Exception as error:  # una parte rota no debe ocultar las demás
        anotar(f"FALLO {parte}: {error!r}")
anotar(f"\n{len(fallos)} fallos")
sys.exit(bool(fallos))
