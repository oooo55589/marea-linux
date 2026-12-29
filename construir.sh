#!/bin/bash
# Construye la ISO de Marea. Se ejecuta como root en Debian 13 (lo hace GitHub Actions en un contenedor).
# Uso: ./construir.sh CARPETA_SALIDA
set -euo pipefail

VERSION=1.0
OLLAMA=v0.40.26
OLLAMA_SHA=af4d3fd9162092b20626fcf1c28903d45fffe4b32a58a10343121467122a802d
CODEX=0.180.0
CODEX_SHA=2cb8bcc392ab7d5a18e767bbd7350fbd88d499ada25d6ba7baaf33dc10b70cb2

repo=$(cd "$(dirname "$0")" && pwd)
salida=$(mkdir -p "$1" && cd "$1" && pwd)
obra=$(mktemp -d "${TMPDIR:-/var/tmp}/marea.XXXX")

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -qy --no-install-recommends live-build curl ca-certificates zstd xz-utils squashfs-tools python3 \
    librsvg2-bin fonts-cabin fonts-ebgaramond imagemagick xorriso mtools dosfstools isolinux syslinux-common >/dev/null

bajar() { # URL SHA256 DESTINO
    curl -fsSL --retry 5 --retry-all-errors "$1" -o "$3"
    echo "$2  $3" | sha256sum -c --quiet
}

cd "$obra"
cp -r "$repo/config" config
raiz=config/includes.chroot_after_packages

echo "== Arte"
python3 "$repo/arte/generar.py" arte
fondos=$raiz/usr/share/backgrounds/marea
iconos=$raiz/usr/share/icons/hicolor/scalable/apps
mkdir -p "$fondos" "$iconos"
rsvg-convert -w 1920 arte/fondo.svg -o "$fondos/fondo.png"
rsvg-convert -w 1920 arte/fondo-liso.svg -o "$fondos/fondo-liso.png"
cp arte/marea*.svg "$iconos/"
cp -r arte/xfwm4 "$raiz/usr/share/themes/Marea/xfwm4"
logo=$raiz/usr/share/plymouth/themes/marea/logo.png
rsvg-convert -w 150 arte/marea.svg -o "$logo"
marca=$raiz/etc/calamares/branding/marea
rsvg-convert -w 128 arte/marea.svg -o "$marca/marea.png"
convert "$fondos/fondo.png" -resize 800x450 "$marca/bienvenida.png"

echo "== Menú de arranque"
mkdir -p config/bootloaders
menu=config/bootloaders/grub-pc
cp -rL /usr/share/live/build/bootloaders/grub-pc "$menu"
convert "$fondos/fondo-liso.png" -resize '800x600^' -gravity center -extent 800x600 \
    "$logo" -gravity north -geometry +0+110 -composite "PNG24:$menu/splash.png"
cp "$repo/arte/grub-theme.txt" "$menu/live-theme/theme.txt"
cp "$repo/arte/grub.cfg" "$menu/grub.cfg"
sed -i '/^play /d; /^insmod play/d' "$menu/config.cfg"
echo 'set timeout=5' >> "$menu/config.cfg"

echo "== Asistentes"
bajar "https://github.com/ollama/ollama/releases/download/$OLLAMA/ollama-linux-amd64.tar.zst" $OLLAMA_SHA ollama.tar.zst
# Solo CPU: las bibliotecas de CUDA, MLX y Vulkan pesan mucho y no se han podido probar.
tar --zstd -xf ollama.tar.zst -C "$raiz/usr/local" --exclude='*cuda*' --exclude='*mlx*' --exclude='*vulkan*' --exclude='*rocm*'
rm ollama.tar.zst
bajar "https://github.com/openai/codex/releases/download/rust-v$CODEX/codex-package-x86_64-unknown-linux-musl.tar.gz" $CODEX_SHA codex.tar.gz
mkdir -p "$raiz/opt/codex" "$raiz/usr/share/doc/codex" "$raiz/usr/share/doc/ollama"
tar -xzf codex.tar.gz -C "$raiz/opt/codex"
rm codex.tar.gz
ls -R "$raiz/opt/codex" | head -30
ln -s /opt/codex/bin/codex "$raiz/usr/local/bin/codex"
curl -fsSL "https://raw.githubusercontent.com/openai/codex/rust-v$CODEX/LICENSE" "https://raw.githubusercontent.com/openai/codex/rust-v$CODEX/NOTICE" > "$raiz/usr/share/doc/codex/copyright"
curl -fsSL "https://raw.githubusercontent.com/ollama/ollama/$OLLAMA/LICENSE" > "$raiz/usr/share/doc/ollama/copyright"

echo "== Modelo qwen3:4b"
# Va en su propia capa sin comprimir: el modelo casi no se comprime y así se lee más rápido.
registro=https://registry.ollama.ai/v2/library/qwen3
modelos=capa/var/lib/ollama/models
ficha=$modelos/manifests/registry.ollama.ai/library/qwen3/4b
mkdir -p "$modelos/blobs" "$(dirname "$ficha")"
curl -fsSL "$registro/manifests/4b" -o "$ficha"
for suma in $(grep -o 'sha256:[0-9a-f]\{64\}' "$ficha" | cut -d: -f2 | sort -u); do
    bajar "$registro/blobs/sha256:$suma" "$suma" "$modelos/blobs/sha256-$suma"
done
chown -R 890:890 capa/var/lib/ollama
chmod 755 capa capa/var capa/var/lib
mkdir -p config/includes.binary/live
mksquashfs capa config/includes.binary/live/modelo.squashfs -noI -noD -noF -noX -no-progress -quiet
rm -r capa

echo "== Sistema"
lb config noauto \
    --distribution trixie --architectures amd64 --archive-areas "main non-free-firmware" \
    --security true --updates true --apt-recommends false --apt-source-archives false --cache false \
    --debian-installer none --binary-images iso-hybrid --bootloaders "grub-pc,grub-efi" --uefi-secure-boot enable \
    --firmware-chroot false --firmware-binary false --memtest none --zsync false \
    --chroot-squashfs-compression-type zstd --chroot-squashfs-compression-level 19 \
    --iso-application "Marea $VERSION" --iso-volume MAREA --iso-publisher Marea --iso-preparer Marea --image-name marea \
    --bootappend-live "boot=live components quiet splash loglevel=3 username=marea user-fullname=Marea hostname=marea locales=es_ES.UTF-8 keyboard-layouts=es timezone=Europe/Madrid"
if ! lb build > "$salida/construccion.log" 2>&1; then
    tail -n 150 "$salida/construccion.log"
    exit 1
fi

mv ./*.iso "$salida/marea-$VERSION.iso"
cp chroot.packages.live "$salida/paquetes.txt" || cp ./*.packages "$salida/paquetes.txt"
cd "$salida"
sha256sum "marea-$VERSION.iso" > "marea-$VERSION.iso.sha256"
ls -l
