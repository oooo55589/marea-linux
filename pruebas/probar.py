"""Arranca la ISO en QEMU como si fuera un USB y sigue las órdenes de dentro.sh.

Uso: python3 probar.py MAREA.iso CARPETA_RESULTADOS [uefi] [bios] [instalar]

La ISO no se modifica. El guion de pruebas va en un segundo disco virtual y se lanza tecleando
en una terminal, como haría una persona. Dentro escribe por el puerto serie:
  @@FOTO nombre | @@TECLAS a b | @@ESCRIBE texto | @@CLIC x y | @@FIN
y todo lo demás se guarda en informe.txt.
"""
import json
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

AQUI = Path(__file__).resolve().parent
ISO, SALIDA = Path(sys.argv[1]).resolve(), Path(sys.argv[2])
PARTES = sys.argv[3:] or ["uefi", "bios", "instalar"]
SALIDA.mkdir(parents=True, exist_ok=True)
INFORME = open(SALIDA / "informe.txt", "a", encoding="utf-8", buffering=1)
ANCHO, ALTO = 1600, 900
# Teclas de la distribución española que no coinciden con su nombre en QEMU.
ES = {" ": ["spc"], "-": ["slash"], "/": ["shift", "7"], ".": ["dot"], ",": ["comma"], ";": ["shift", "comma"], "?": ["shift", "minus"]}
fallos = []


def anotar(texto):
    print(texto, flush=True)
    INFORME.write(texto + "\n")
    if texto.startswith("FALLO"):
        fallos.append(texto)


class Maquina:
    def __init__(self, nombre, uefi, red, disco=None, iso=True):
        self.nombre, self.fotos = nombre, 0
        self.dir = Path(tempfile.mkdtemp(prefix=f"vm-{nombre}-"))
        guion = self.dir / "guion.img"
        subprocess.run(["mkfs.vfat", "-n", "PRUEBAS", "-C", str(guion), "4096"], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["mcopy", "-i", str(guion), str(AQUI / "dentro.sh"), "::dentro.sh"], check=True)
        orden = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", "8192", "-display", "none",
                 "-device", f"virtio-vga,xres={ANCHO},yres={ALTO}", "-device", "qemu-xhci", "-device", "usb-tablet",
                 "-qmp", f"unix:{self.dir}/qmp,server=on,wait=off", "-serial", f"unix:{self.dir}/serie,server=on,wait=off",
                 "-drive", f"if=virtio,format=raw,file={guion}"]
        if uefi:
            shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.ms.fd", self.dir / "vars.fd")
            orden += ["-machine", "q35,smm=on", "-global", "driver=cfi.pflash01,property=secure,value=on",
                      "-drive", "if=pflash,format=raw,unit=0,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.ms.fd",
                      "-drive", f"if=pflash,format=raw,unit=1,file={self.dir}/vars.fd"]
        else:
            orden += ["-machine", "q35"]
        if iso:
            orden += ["-drive", f"if=none,id=usb,format=raw,readonly=on,file={ISO}", "-device", "usb-storage,drive=usb,bootindex=1"]
        if disco:
            orden += ["-drive", f"if=virtio,format=qcow2,file={disco}"]
        orden += ["-nic", "user,model=virtio-net-pci" if red else "none"]
        self.proceso = subprocess.Popen(orden)
        self.serie = self.enchufe("serie")
        self.qmp = self.enchufe("qmp").makefile("rw")
        self.qmp.readline()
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
            if "return" in r or "error" in r:
                return r

    def foto(self, nombre):
        self.fotos += 1
        self.pedir("screendump", filename=str((SALIDA / f"{self.nombre}-{self.fotos:02d}-{nombre}.png").resolve()), format="png")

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

    def seguir(self, modo, limite):
        """Lanza dentro.sh en una terminal y atiende sus peticiones hasta @@FIN."""
        self.teclas("ctrl", "alt", "t")
        time.sleep(5)
        self.escribir(f"sudo mount -L PRUEBAS /mnt; setsid -f sh /mnt/dentro.sh {modo}; exit")
        self.foto("terminal")
        self.teclas("ret")
        fin, resto = time.time() + limite, b""
        self.serie.settimeout(5)
        while time.time() < fin:
            try:
                resto += self.serie.recv(65536)
            except TimeoutError:
                continue
            *lineas, resto = resto.split(b"\n")
            for linea in lineas:
                linea = linea.decode(errors="replace").rstrip("\r")
                orden, _, dato = linea.partition(" ")
                if orden == "@@FIN":
                    return
                if orden == "@@FOTO":
                    self.foto(dato)
                elif orden == "@@TECLAS":
                    self.teclas(*dato.split())
                elif orden == "@@ESCRIBE":
                    self.escribir(dato)
                elif orden == "@@CLIC":
                    self.clic(*map(int, dato.split()))
                else:
                    anotar(linea)
        self.foto("sin-respuesta")
        anotar(f"FALLO {self.nombre}: el guion no terminó en {limite} s")

    def apagar(self):
        self.proceso.terminate()
        self.proceso.wait(30)


def uefi():
    m = Maquina("uefi", uefi=True, red=True)
    try:
        for espera, nombre in ((9, "menu-arranque"), (9, "arrancando"), (22, "a-los-40s"), (35, "inicio")):
            time.sleep(espera)
            m.foto(nombre)
        m.seguir("uefi", 1200)
    finally:
        m.apagar()


def bios():
    m = Maquina("bios", uefi=False, red=False)
    try:
        time.sleep(75)
        m.foto("inicio-sin-internet")
        m.seguir("bios", 1800)
    finally:
        m.apagar()


def instalar():
    disco = Path(tempfile.mkdtemp()) / "disco.qcow2"
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disco), "40G"], check=True)
    m = Maquina("instalar", uefi=True, red=False, disco=disco)
    try:
        time.sleep(75)
        m.seguir("instalar", 1800)
    finally:
        m.apagar()


for parte in PARTES:
    anotar(f"\n### {parte}")
    try:
        {"uefi": uefi, "bios": bios, "instalar": instalar}[parte]()
    except Exception as error:  # una parte rota no debe ocultar las demás
        anotar(f"FALLO {parte}: {error!r}")
anotar(f"\n{len(fallos)} fallos")
sys.exit(bool(fallos))
