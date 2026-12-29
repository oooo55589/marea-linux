#!/bin/bash
# Construye la ISO de Marea. Se ejecuta como root en Debian 13 (lo hace GitHub Actions en un contenedor).
# Uso: ./construir.sh CARPETA_SALIDA
set -euo pipefail

OLLAMA=v0.40.26
OLLAMA_SHA=af4d3fd9162092b20626fcf1c28903d45fffe4b32a58a10343121467122a802d
CODEX=0.180.0
CODEX_SHA=2cb8bcc392ab7d5a18e767bbd7350fbd88d499ada25d6ba7baaf33dc10b70cb2

repo=$(cd "$(dirname "$0")" && pwd)
VERSION=$(cat "$repo/VERSION")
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
cp -r "$repo/paquete" marea-sistema
raiz=marea-sistema
sed -i "s/@VERSION@/$VERSION/" config/includes.chroot_after_packages/etc/calamares/branding/marea/branding.desc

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
marca=config/includes.chroot_after_packages/etc/calamares/branding/marea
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
mkdir -p marea-sistema/etc/flatpak/remotes.d marea-ollama/usr/share/doc/marea-ollama marea-codex/{opt/codex,usr/bin,usr/share/doc/marea-codex,etc/codex}
bajar "https://github.com/ollama/ollama/releases/download/$OLLAMA/ollama-linux-amd64.tar.zst" $OLLAMA_SHA ollama.tar.zst
# Solo CPU: las bibliotecas de CUDA, MLX y Vulkan pesan mucho y no se han podido probar.
tar --zstd -xf ollama.tar.zst -C marea-ollama/usr --exclude='*cuda*' --exclude='*mlx*' --exclude='*vulkan*' --exclude='*rocm*'
rm ollama.tar.zst
bajar "https://github.com/openai/codex/releases/download/rust-v$CODEX/codex-package-x86_64-unknown-linux-musl.tar.gz" $CODEX_SHA codex.tar.gz
tar -xzf codex.tar.gz -C marea-codex/opt/codex
rm codex.tar.gz
ln -s /opt/codex/bin/codex marea-codex/usr/bin/codex
# Codex se pone al día con Marea: su propio aviso propondría órdenes que aquí no sirven.
echo 'check_for_update_on_startup = false' > marea-codex/etc/codex/config.toml
curl -fsSL "https://raw.githubusercontent.com/openai/codex/rust-v$CODEX/LICENSE" "https://raw.githubusercontent.com/openai/codex/rust-v$CODEX/NOTICE" > marea-codex/usr/share/doc/marea-codex/copyright
curl -fsSL "https://raw.githubusercontent.com/ollama/ollama/$OLLAMA/LICENSE" > marea-ollama/usr/share/doc/marea-ollama/copyright

echo "== Paquetes"
bajar https://dl.flathub.org/repo/flathub.flatpakrepo 3371dd250e61d9e1633630073fefda153cd4426f72f4afa0c3373ae2e8fea03a \
    marea-sistema/etc/flatpak/remotes.d/flathub.flatpakrepo
fuente=marea-sistema/usr/share/marea/marea.sources
# Sin clave pública en el repositorio de código, la ISO sale con las actualizaciones de Marea sin conectar.
[ -s marea-sistema/usr/share/keyrings/marea.asc ] && sed -i 's/^Enabled: .*/Enabled: yes/' "$fuente"
cat > marea-sistema/usr/share/marea/os-release <<OS
PRETTY_NAME="Marea $VERSION"
NAME="Marea"
VERSION_ID="13"
VERSION="$VERSION, basada en Debian 13"
VERSION_CODENAME=trixie
DEBIAN_VERSION_FULL=13
ID=debian
HOME_URL="https://github.com/oooo55589/marea-linux"
SUPPORT_URL="https://github.com/oooo55589/marea-linux/issues"
OS
cp marea-sistema/usr/share/marea/os-release marea-sistema/usr/lib/os-release
mkdir -p "$salida/paquetes" config/packages.chroot
empaquetar() { # CARPETA VERSIÓN DESCRIPCIÓN DEPENDENCIAS
    local d=$1
    chmod -R u=rwX,go=rX "$d"
    [ "$d" != marea-sistema ] || chmod 755 "$d"/usr/bin/* "$d"/usr/local/bin/*
    mkdir -p "$d/DEBIAN"
    [ ! -d "$repo/debian/$d" ] || install -m 755 "$repo/debian/$d"/* "$d/DEBIAN/"
    (cd "$d" && find etc -type f -printf '/%p\n') > "$d/DEBIAN/conffiles" 2>/dev/null || rm -f "$d/DEBIAN/conffiles"
    cat > "$d/DEBIAN/control" <<CONTROL
Package: $d
Version: $2
Architecture: amd64
Maintainer: Marea <193518827+oooo55589@users.noreply.github.com>
Section: misc
Priority: optional
Homepage: https://github.com/oooo55589/marea-linux
${4:+Depends: $4
}Description: $3
CONTROL
    dpkg-deb --root-owner-group -Zxz -b "$d" "$salida/paquetes"
}
empaquetar marea-sistema "$VERSION" "Aspecto, ajustes y programas propios de Marea" \
    "marea-ollama, curl, libnotify-bin, pkexec, python3-gi, gir1.2-gtk-3.0, gir1.2-nm-1.0, unattended-upgrades, xfce4-terminal"
empaquetar marea-ollama "${OLLAMA#v}" "Motor de la IA local (Ollama, solo procesador)"
empaquetar marea-codex "$CODEX" "Codex de OpenAI para la terminal"
cp "$salida"/paquetes/*.deb config/packages.chroot/
rm -r marea-sistema marea-ollama marea-codex
ls -l "$salida/paquetes"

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
