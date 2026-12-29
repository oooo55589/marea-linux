#!/bin/bash
# Convierte una carpeta de paquetes .deb en un repositorio apt firmado. Uso: ./repositorio.sh CARPETA CLAVE
# CLAVE es la huella de una clave que ya está en el llavero de gpg; aquí ni se crea ni se guarda.
set -euo pipefail
cd "$1"
rm -f Packages Packages.gz Release InRelease
apt-ftparchive packages . > Packages
gzip -9nk Packages
apt-ftparchive -o APT::FTPArchive::Release::Origin=Marea -o APT::FTPArchive::Release::Label=Marea \
    -o APT::FTPArchive::Release::Architectures=amd64 release . > ../Release.nuevo
mv ../Release.nuevo Release
gpg --batch --yes --local-user "$2" --digest-algo SHA512 --clearsign --output InRelease Release
