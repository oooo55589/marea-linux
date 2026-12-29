#!/bin/bash
# Repositorios apt de prueba para probar.py, con marea-sistema re-empaquetado y claves desechables.
# Uso: repos.sh CARPETA_DEBS DESTINO
set -euo pipefail

raiz=$(cd "$(dirname "$0")/.." && pwd)
deb=("$1"/marea-sistema_*_amd64.deb)
destino=$(mkdir -p "$2" && cd "$2" && pwd)
obra=$(mktemp -d)
export GNUPGHOME=$obra/gnupg
trap 'gpgconf --kill all || true; rm -rf "$obra"' EXIT
mkdir -m 700 "$GNUPGHOME"
for c in buena ajena; do
    gpg --batch --quiet --pinentry-mode loopback --passphrase '' --quick-gen-key "$c@prueba" rsa3072 sign never
done
gpg --armor --export buena@prueba > "$destino/clave.asc"
dpkg-deb -R "${deb[0]}" "$obra/base"

repo() { # NOMBRE VERSION CLAVE
    local d=$obra/$1 v=$2
    cp -a "$obra/base" "$d"
    sed -i "s/^Version:.*/Version: $v/" "$d/DEBIAN/control"
    sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"Marea $v\"/; s/^VERSION=.*/VERSION=\"$v, basada en Debian 13\"/" "$d"/usr/{lib,share/marea}/os-release
    # El ajuste cambia también en el paquete: así se ve que dpkg respeta el del usuario.
    [ -f "$d/etc/sysctl.d/60-marea.conf" ]
    echo "# versión $v" >> "$d/etc/sysctl.d/60-marea.conf"
    rm -f "$d/DEBIAN/md5sums"
    if [ "$1" = rota ]; then
        [ -f "$d/DEBIAN/postinst" ] || echo '#!/bin/sh' > "$d/DEBIAN/postinst"
        sed -i '1a exit 1' "$d/DEBIAN/postinst"
        chmod 755 "$d/DEBIAN/postinst"
    fi
    mkdir "$destino/$1"
    dpkg-deb --root-owner-group -b "$d" "$destino/$1/marea-sistema_${v}_amd64.deb" >/dev/null
    bash "$raiz/repositorio.sh" "$destino/$1" "$3@prueba"
    rm -rf "$d"
}

repo mala 9.7 ajena
repo sinfirma 9.7 buena
rm -f "$destino/sinfirma/InRelease" "$destino/sinfirma/Release.gpg"
repo alterada 9.7 buena
# Un byte distinto y el mismo tamaño: tiene que fallar por la suma.
f=$destino/alterada/marea-sistema_9.7_amd64.deb
pos=$(($(stat -c %s "$f") / 2))
byte=$(od -An -tu1 -j "$pos" -N1 "$f")
printf "\\$(printf %o $(((byte + 1) % 256)))" | dd of="$f" bs=1 seek="$pos" conv=notrunc status=none
repo buena 9.8 buena
repo rota 9.9 buena
repo arreglada 9.10 buena
