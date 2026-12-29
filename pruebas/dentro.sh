#!/bin/sh
# Pruebas que corren dentro de la máquina virtual, con el usuario de la sesión en vivo.
# Habla con probar.py por el puerto serie. Uso: sh dentro.sh uefi|bios|poca|instalar|instalado|diagnostico|actualizar1|2|3|apps|carga
# Las fases actualizar* y apps corren como root.
exec >/dev/ttyS0 2>&1
echo; echo "@@HOLA"

foto() { echo "@@FOTO $1"; sleep 2; }
teclas() { echo "@@TECLAS $*"; sleep 1; }
escribe() { echo "@@ESCRIBE $1"; sleep $((${#1} / 5 + 2)); }
abre() { setsid -f "$@" >/tmp/salida.txt 2>&1; }
si() { nombre=$1; shift; if "$@" >/tmp/si.txt 2>&1; then echo "BIEN  $nombre"; else echo "FALLO $nombre: $(head -c 400 /tmp/si.txt)"; fi; }
no() { nombre=$1; shift; if "$@" >/tmp/si.txt 2>&1; then echo "FALLO $nombre: $(head -c 400 /tmp/si.txt)"; else echo "BIEN  $nombre"; fi; }
hasta() { limite=$1; shift; while [ "$limite" -gt 0 ]; do "$@" >/dev/null 2>&1 && return 0; sleep 2; limite=$((limite - 2)); done; return 1; }
# El proceso principal de Firefox. Por su ejecutable: el nombre cambia según quién lo abra. Los auxiliares tienen PID mayor.
zorro() {
    for p in $(pgrep -u "$(id -u)" .); do
        [ "$(readlink "/proc/$p/exe")" = /usr/lib/firefox-esr/firefox-esr ] && { echo "$p"; return 0; }
    done
    return 1
}
icono() { # ARCHIVO [ver]: lo abre como el menú, o solo comprueba que se entiende
    python3 - "$@" <<'PY'
import sys
from gi.repository import Gio
app = Gio.DesktopAppInfo.new_from_filename(sys.argv[1])
assert app and app.get_commandline(), "el menú no entiende este icono"
if len(sys.argv) < 3:
    app.launch([], None)
PY
}
escucha_fuera() { ss -Hltn | awk '{print $4}' | grep -vE '^(127\.|\[::1\])'; }
fuera() { pkill -f "$1"; sleep 1; }

preguntar_api() { # NOMBRE MENSAJES_EXTRA
    cat > /tmp/p.json <<FIN
{"model":"qwen3:4b","stream":false,"think":true,"options":{"num_ctx":4096},
 "messages":[{"role":"user","content":"¿Cuál es la capital de Francia y cuánto es 17 por 3?"}$2]}
FIN
    curl -sm 600 -d @/tmp/p.json http://127.0.0.1:11434/api/chat > /tmp/r.json
    python3 - "$1" <<'FIN'
import json, sys
try:
    r = json.load(open("/tmp/r.json"))
    m = r["message"]
    dicho = (m.get("content") or m.get("thinking") or "")
    bien = "51" in dicho and "Par" in dicho
    print("BIEN " if bien else "FALLO", f"qwen3:4b contesta sin internet ({sys.argv[1]}):",
          f"{r['total_duration'] / 1e9:.0f} s, {r['eval_count']} fichas, {r['eval_count'] / r['eval_duration'] * 1e9:.1f} por segundo:", json.dumps(m, ensure_ascii=False)[:900])
except Exception as e:
    print("FALLO qwen3:4b:", repr(e), open("/tmp/r.json").read()[:500])
FIN
}

uefi() {
    si "navegador abierto solo" pgrep -f firefox-esr
    si "bienvenida abierta sola" pgrep -f marea-bienvenida
    no "el instalador no se abre solo" pgrep -x calamares
    si "animaciones (picom)" pgrep -x picom
    si "Secure Boot aceptado" sh -c "od -An -tu1 /sys/firmware/efi/efivars/SecureBoot-* | grep -q '1$'"
    si "zram activo" grep zram0 /proc/swaps
    si "cortafuegos activo" sh -c "sudo ufw status | grep -qiE 'status: active|estado: activo'"
    sudo ufw status verbose | sed -n 1,4p
    no "la IA no gasta memoria hasta usarla" pgrep -x ollama
    no "nada escucha hacia fuera" escucha_fuera
    si "teclado español" sh -c "setxkbmap -query | grep -E 'layout: +es'"
    si "idioma español" sh -c "echo $LANG | grep es_ES"
    si "codex incluido" codex --version
    echo "Servicios fallidos: $(systemctl --failed --no-legend)"
    systemd-analyze
    systemd-analyze blame | head -12
    echo "Segundos desde el núcleo hasta la barra: $(ps -o lstart= -C xfce4-panel | head -1) / $(uptime -s)"
    cat /etc/apt/sources.list
    echo "Firmware: $(ls /lib/firmware/iwlwifi-* | wc -l) de wifi Intel, $(ls /lib/firmware/i915 | wc -l) de gráficos Intel"

    teclas meta_l; foto menu; teclas esc
    abre marea-chat; sleep 4; foto chat; fuera marea-chat
    si "nombre Marea" grep -qx 'NAME="Marea"' /etc/os-release
    ls -l /etc/os-release /usr/lib/os-release*; dpkg-divert --list '*os-release*'
    for i in /usr/share/applications/marea-*.desktop; do si "el icono ${i##*/} se puede abrir" icono "$i" ver; done
    icono /usr/share/applications/marea-codex.desktop; sleep 8; foto codex-icono; si "codex abre desde su icono" pgrep -x codex
    fuera xfce4-terminal; pkill -x codex
    for a in claude:claude agy:gemini; do
        orden=${a%:*}
        icono "/usr/share/applications/marea-${a#*:}.desktop"; sleep 6
        foto "$orden-pregunta"; teclas ret
        si "$orden se instala desde su web" hasta 200 test -e "$HOME/.local/bin/$orden"
        sleep 25; foto "$orden-abierto"; fuera marea-asistente; fuera xfce4-terminal
    done
    no "desde el USB la pantalla no se bloquea" pgrep -f bin/light-locker
    si "reloj en hora por internet" hasta 60 sh -c "timedatectl show -p NTPSynchronized --value | grep -x yes"
    si "Firefox no se ha caído" sh -c "! find ~ -name '*.extra' | grep ."
    abre xfce4-terminal --maximize -x marea-informe; sleep 90; foto informe
    si "el informe no enseña usuario, red ni direcciones" sh -c "! grep -E '/home/|([0-9]{1,3}[.]){3}[0-9]{1,3}|https?://' ~/informe-marea.txt"
    cat ~/informe-marea.txt; fuera marea-informe
    fuera firefox-esr; fuera marea-bienvenida
    abre thunar; sleep 5; foto archivos; fuera thunar; fuera Thunar
    sleep 60; foto escritorio
    echo "Memoria en reposo (MB):"; free -m; ps -eo rss,comm --sort=-rss | head -14
}

bios() {
    no "la máquina no tiene internet" curl -sm 5 https://www.google.com
    no "sin internet no se abre un navegador con error" pgrep -f firefox-esr
    fuera marea-bienvenida
    abre marea-chat; sleep 4
    escribe "Por que el cielo es azul? Explicalo en dos frases."; teclas ret; foto ia-preparando
    si "la IA se enciende al preguntar" hasta 60 pgrep -x ollama
    sleep 40; foto ia-1; sleep 50; foto ia-2
    cat /tmp/salida.txt
    preguntar_api directa ',{"role":"assistant","content":"","thinking":"Respondo directamente y de forma breve."}'
    preguntar_api razonando ''
    foto ia-3
    echo "Memoria con la IA cargada (MB):"; free -m
    no "la IA solo escucha en este equipo" escucha_fuera
    fuera marea-chat
    systemd-analyze
    sleep 345
    no "la IA se apaga sola a los 5 minutos" pgrep -x ollama
}

poca() { # 3 GB de memoria: el escritorio va y la IA avisa en vez de colgar el equipo
    si "navegador abierto con 3 GB" pgrep -f firefox-esr
    fuera marea-bienvenida
    abre marea-chat; sleep 4
    escribe "Hola"; teclas ret; sleep 15; foto ia-sin-memoria
    si "el chat sigue vivo" pgrep -f marea-chat
    curl -s http://127.0.0.1:11434/api/ps | tee /tmp/ps.json; echo
    si "la IA no se carga sin memoria" grep -q '"models":\[\]' /tmp/ps.json
    fuera marea-chat
    echo "Memoria con el navegador abierto (MB):"; free -m
}

instalar() {
    fuera marea-bienvenida; pkill -x picom
    abre marea-instalar; sleep 15; foto instalador-1
    si "el instalador se abre" pgrep -x calamares
    cat /tmp/salida.txt | tail -20
    si "el instalador no toca el disco al abrirse" sh -c "! lsblk -no PARTTYPE /dev/vda | grep -q ."
}

instalado() { # arranque desde el disco, sin la ISO
    si "arranca desde el disco" sh -c "findmnt -no SOURCE / | grep /dev/vda"
    si "navegador abierto solo" hasta 60 pgrep -f firefox-esr
    si "bienvenida abierta sola" pgrep -f marea-bienvenida
    sleep 10; foto navegador
    si "zram activo" grep zram0 /proc/swaps
    si "cortafuegos activo" grep -x ENABLED=yes /etc/ufw/ufw.conf
    si "servicio del cortafuegos" systemctl is-active ufw
    no "sin restos del instalador" sh -c "dpkg -l calamares live-boot user-setup | grep ^ii"
    no "sudo pide contraseña" sudo -kn true
    si "idioma español" sh -c "echo $LANG | grep es_ES"
    si "Secure Boot aceptado" sh -c "od -An -tu1 /sys/firmware/efi/efivars/SecureBoot-* | grep -q '1$'"
    echo "Servicios fallidos: $(systemctl --failed --no-legend)"
    systemd-analyze; df -h /; free -m
    fuera firefox-esr; fuera marea-bienvenida
    sleep 45; foto escritorio
    echo "Memoria en reposo (MB):"; free -m
    echo "@@SINRED"; sleep 5
    no "sin internet" curl -sm 5 https://www.google.com
    preguntar_api instalado ',{"role":"assistant","content":"","thinking":"Respondo directamente y de forma breve."}'
    abre marea-chat; sleep 4
    escribe "Que es una marea? Dilo en una frase."; teclas ret; sleep 60; foto ia
}

# Actualizaciones automáticas, contra los repositorios de repos.sh que sirve probar.py.
version() { dpkg-query -W -f='${Version}' marea-sistema; }
paquete() { dpkg-query -W -f='${db:Status-Abbrev}' marea-sistema; }
reposo() { hasta 900 sh -c '! systemctl show -p ActiveState --value apt-daily.service apt-daily-upgrade.service | grep -qE "ing$"' || echo "FALLO apt sigue ocupado"; }
datos() { si "archivo del usuario y ajuste modificado intactos" sha256sum -c /var/lib/marea-prueba/sumas; }

fuente() { # REPO
    reposo
    si "clave de pruebas descargada" curl -sfm 30 -o /usr/share/keyrings/marea.asc http://10.0.2.2:8000/clave.asc
    find /var/lib/apt/lists /var/cache/apt/archives -type f -delete
    rm -f /etc/apt/sources.list.d/marea.sources # es un enlace al archivo del paquete: la de pruebas va aparte
    printf 'Enabled: yes\nTypes: deb\nURIs: http://10.0.2.2:8000/%s/\nSuites: /\nSigned-By: /usr/share/keyrings/marea.asc\n' "$1" > /etc/apt/sources.list.d/marea.sources
}

actualiza() { # REPO: la automática de verdad, con los mismos servicios que lanzan los timers
    reposo
    rm -rf /var/lib/apt/periodic/*
    desde=$(date +%s)
    systemctl start apt-daily.service
    systemctl start apt-daily-upgrade.service
    # Sin esto, un servidor inalcanzable parecería un rechazo correcto.
    si "la actualización automática llegó a $1" sh -c "journalctl -q -u apt-daily -u apt-daily-upgrade --since @$desde | grep -q '10.0.2.2:8000/$1'"
}

rechazo() { # REPO MOTIVO
    fuente "$1"; antes=$(version); actualiza "$1"
    si "$1: sigue la $antes (hay $(version))" test "$(version)" = "$antes"
    { LC_ALL=C apt-get update; LC_ALL=C apt-get -y -d install marea-sistema; } 2>&1 | grep -E '^(Err|W:|E:)|sqv|Missing key|Hash' > /tmp/motivo.txt
    cat /tmp/motivo.txt
    si "$1: apt lo rechaza por $2" sh -c "grep -q '8000/$1' /tmp/motivo.txt && grep -qE '$2' /tmp/motivo.txt"
}

actualizar1() {
    for t in apt-daily apt-daily-upgrade; do si "$t.timer activo" systemctl is-active "$t.timer"; done
    systemctl stop apt-daily.timer apt-daily-upgrade.timer # que no se crucen con las pruebas
    echo 'APT::Periodic::Verbose "3";' > /etc/apt/apt.conf.d/99prueba # deja en el diario lo que hace apt
    si "fuente de Marea de fábrica" grep -q '^Signed-By: /usr/share/keyrings/marea.asc' /etc/apt/sources.list.d/marea.sources
    si "60-marea.conf es un ajuste del paquete" sh -c "dpkg-query -W -f='\${Conffiles}' marea-sistema | grep -q 60-marea.conf"
    mkdir -p /var/lib/marea-prueba
    echo "Documento del usuario" > /home/prueba/documento.txt; chown prueba: /home/prueba/documento.txt
    echo "# ajuste del usuario" >> /etc/sysctl.d/60-marea.conf
    sha256sum /home/prueba/documento.txt /etc/sysctl.d/60-marea.conf > /var/lib/marea-prueba/sumas

    rechazo mala 'Missing key|NO_PUBKEY|signature'
    rechazo sinfirma 'is not signed'
    rechazo alterada 'Hash Sum mismatch'

    fuente buena; apt-get update -q
    unattended-upgrade --dry-run --debug 2>&1 | grep -iE 'allowed origins|fuentes permitidas|marea' > /tmp/origenes.txt
    head -30 /tmp/origenes.txt
    si "origen de seguridad de Debian permitido" grep -iE '(origins|permitidas).*Debian-Security' /tmp/origenes.txt
    si "origen de Marea permitido" grep -iE '(origins|permitidas).*origin=Marea' /tmp/origenes.txt

    si "marea-actualizaciones no" marea-actualizaciones no
    si "estado: apagadas" test "$(marea-actualizaciones estado)" = apagadas
    fuente buena; antes=$(version); actualiza buena
    si "apagadas no actualiza (hay $(version))" test "$(version)" = "$antes"
    si "marea-actualizaciones si" marea-actualizaciones si
    si "estado: encendidas" test "$(marea-actualizaciones estado)" = encendidas

    arranque=$(cat /proc/sys/kernel/random/boot_id)
    fuente buena; actualiza buena
    si "se actualiza sola a 9.8 (hay $(version))" test "$(version)" = 9.8
    datos
    sleep 60
    no "no programa un reinicio" test -e /run/systemd/shutdown/scheduled
    si "no se reinicia sola" test "$(cat /proc/sys/kernel/random/boot_id)" = "$arranque"
}

actualizar2() {
    systemctl stop apt-daily.timer apt-daily-upgrade.timer
    si "9.8 tras reiniciar (hay $(version))" test "$(version)" = 9.8
    si "nombre Marea 9.8" grep -x 'PRETTY_NAME="Marea 9.8"' /etc/os-release
    datos
    fallidos=$(systemctl --failed --no-legend)
    si "sin servicios fallidos: $fallidos" test -z "$fallidos"
    si "la IA local responde" hasta 90 curl -sfm 60 http://127.0.0.1:11434/api/version

    fuente rota; actualiza rota
    echo "Estado de dpkg: $(paquete) $(version)"; dpkg --audit
    si "la 9.9 rota se queda sin configurar" sh -c "[ '$(version)' = 9.9 ] && [ '$(paquete)' != 'ii ' ]"
}

actualizar3() {
    systemctl stop apt-daily.timer apt-daily-upgrade.timer
    echo "Estado de dpkg al arrancar: $(paquete) $(version)"
    si "navegador vivo" hasta 90 pgrep -u prueba -f firefox-esr
    si "panel vivo" pgrep -u prueba -x xfce4-panel
    foto a-medio-configurar
    fuente arreglada; actualiza arreglada
    si "se recupera sola a 9.10 (hay $(paquete) $(version))" sh -c "[ '$(version)' = 9.10 ] && [ '$(paquete)' = 'ii ' ]"
    audit=$(dpkg --audit)
    si "dpkg --audit limpio: $audit" test -z "$audit"
    datos
    foto recuperada
}

diagnostico() { # lo que cambia en un equipo real o no se miró antes: navegador desde las IA, reloj, procesador y bloqueo
    grep -m1 'model name' /proc/cpuinfo; grep -m1 ^flags /proc/cpuinfo | grep -oE 'avx[^ ]*' | tr '\n' ' '; echo
    df -h / /tmp; free -m; cat /proc/cmdline
    echo "Reloj:"; timedatectl; dpkg -l systemd-timesyncd chrony ntpsec exo-utils light-locker 2>&1 | grep -E '^(ii|un)|no '
    pgrep -a light-locker; ls /etc/xdg/autostart; xset q | sed -n '/Screen Saver/,$p'
    echo "Navegador para las IA: $(xdg-settings get default-web-browser 2>&1)"
    fuera firefox-esr; fuera marea-bienvenida
    xdg-open https://example.com >/tmp/xdg.txt 2>&1; echo "xdg-open: $?"; cat /tmp/xdg.txt; sleep 12; foto xdg-open
    si "xdg-open abre el navegador" pgrep -f firefox-esr
    fuera firefox-esr
    for a in codex:Codex claude:Claude agy:Gemini; do
        orden=${a%:*}
        abre xfce4-terminal --title="${a#*:}" -x marea-asistente "$orden"; sleep 5
        [ "$orden" = codex ] || { teclas ret; hasta 200 test -e "$HOME/.local/bin/$orden"; sleep 15; }
        sleep 10; foto "$orden-1"
        for n in 2 3 4; do teclas ret; sleep 12; foto "$orden-$n"; done
        if pgrep -f firefox-esr >/dev/null; then echo "NOTA  $orden ha abierto el navegador"; else echo "NOTA  $orden no ha abierto el navegador"; fi
        fuera firefox-esr; fuera marea-asistente; fuera xfce4-terminal; pkill -x "$orden"
    done
    abre marea-chat; sleep 4; escribe "Hola"; teclas ret; sleep 60; foto ia
    for p in $(pgrep ollama); do sudo grep -oE '/[^ ]*ggml[^ ]*' "/proc/$p/maps" | sort -u; done
    sudo journalctl -u ollama-motor --no-pager | cut -c1-400 | tail -60
    du -sm "$HOME" /tmp 2>/dev/null; free -m; df -h /
}

usuario() { sudo -u prueba env DISPLAY=:0 XAUTHORITY=/home/prueba/.Xauthority LANG=es_ES.UTF-8 \
    XDG_RUNTIME_DIR=/run/user/$(id -u prueba) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u prueba)/bus XDG_CURRENT_DESKTOP=XFCE "$@"; }

apps() { # como root: programas de fuera en Marea ya instalada, con los permisos de la persona
    fuera firefox-esr; fuera marea-bienvenida
    usuario setsid -f marea-tienda >/tmp/tienda.txt 2>&1; sleep 60; foto tienda; cat /tmp/tienda.txt | tail -5
    si "la tienda se abre" pgrep -x gnome-software
    ps -o rss,comm -C gnome-software; pkill -x gnome-software
    si "Flathub viene configurado" sh -c "flatpak remotes --system | grep -q flathub"
    no "Flathub no instala sin contraseña" usuario timeout 60 flatpak install -y --noninteractive flathub org.gnome.clocks
    si "se instala una app de Flathub" flatpak install -y --noninteractive flathub org.gnome.clocks
    usuario setsid -f flatpak run org.gnome.clocks >/tmp/reloj.txt 2>&1; sleep 25; foto app-flathub; tail -3 /tmp/reloj.txt
    si "la app de Flathub se abre" pgrep -f gnome-clocks
    usuario flatpak kill org.gnome.clocks; sleep 3

    apt-get update -q >/dev/null
    usuario mkdir -p /home/prueba/Descargas
    usuario sh -c 'cd ~/Descargas && apt-get download galculator && mv galculator_*.deb calculadora.deb'
    echo "Programa que abre los .deb: $(usuario xdg-mime query default application/vnd.debian.binary-package)"
    usuario setsid -f xdg-open /home/prueba/Descargas/calculadora.deb >/tmp/deb.txt 2>&1; sleep 10; foto deb-aviso; cat /tmp/deb.txt
    no "nada se instala antes de contestar" dpkg -s galculator
    escribe "si"; teclas ret; sleep 10; foto deb-contrasena
    no "nada se instala antes de la contraseña" dpkg -s galculator
    escribe "prueba1234"; teclas ret
    si "el .deb se instala" hasta 180 dpkg -s galculator
    sleep 5; foto deb-instalado; teclas ret
    usuario setsid -f galculator >/dev/null 2>&1; sleep 6; foto deb-abierto
    si "el programa del .deb se abre" pgrep -x galculator
    df -h /
}

roto() { # errores del sistema y procesos caídos desde el arranque
    sudo journalctl -b --no-pager -o short-monotonic | grep -iE 'segfault|general protection|trap |oom|out of memory|I/O error|squashfs error|core-dump|dumped core|exited on signal|SIGILL|SIGBUS|crash' | cut -c1-260 | tail -25
}

vivo() { # QUÉ_SE_HIZO: ¿sigue el mismo Firefox y sin caídas nuevas?
    c=$(find ~ -name '*.extra' | wc -l)
    if [ "$(zorro)" = "$principal" ] && [ "$c" = "$caidas" ]; then echo "BIEN  Firefox sigue tras $1"
    else echo "FALLO Firefox tras $1: proceso $principal -> $(zorro), caídas $caidas -> $c"; foto "caida"; fi
    caidas=$c; principal=$(zorro)
}

firefox() { # lo que la persona contó: Ctrl+C, páginas de acceso y Firefox abierto desde una terminal
    fuera marea-bienvenida; kill $(zorro); hasta 20 sh -c '! pgrep -f ^[^\ ]*firefox-esr'; caidas=0
    abre xfce4-terminal --title=Lanzador -x sh -c 'xdg-open https://example.com; sleep 900'
    hasta 40 zorro; sleep 12; principal=$(zorro); foto desde-terminal
    ps -eo pid,ppid,pgid,sid,tty,comm | grep -E 'firefox|exo|xdg|PID'
    p=$(pgrep -f 'sleep 900' | head -1); sudo kill -s INT -- "-$(ps -o pgid= -p "$p" | tr -d ' ')"; sleep 5; vivo "Ctrl+C en la terminal que lo abrió"
    fuera xfce4-terminal; sleep 4; vivo "cerrar esa terminal"
    zorro >/dev/null || { abre firefox-esr https://example.com; sleep 15; principal=$(zorro); }

    for u in https://es.wikipedia.org/wiki/Marea https://github.com/login https://accounts.google.com https://claude.ai/login https://auth.openai.com/log-in; do
        firefox-esr --new-tab "$u" >/dev/null 2>&1; sleep 14
        teclas ctrl a; teclas ctrl c; sleep 2; vivo "Ctrl+C en $u"
        teclas tab; teclas tab; escribe "prueba"; teclas ctrl a; teclas ctrl c; teclas ctrl v; teclas ctrl v; sleep 3; vivo "copiar y pegar en $u"
        teclas shift f10; sleep 2; teclas esc; foto "pagina"
    done
    for t in "ctrl o" "ctrl s" "ctrl p" "ctrl f" "ctrl shift b"; do
        # shellcheck disable=SC2086
        teclas $t; sleep 6; foto "tecla"; teclas esc; sleep 2; vivo "$t"
    done
    echo "Dónde quedan los informes de Firefox si se fuerza una caída:"
    echo "Se fuerza en: $(tr '\0' ' ' < "/proc/$(zorro)/cmdline")"
    kill -SEGV "$(zorro)"; sleep 30; foto forzada
    si "sale la ventana de caídas" pgrep -f /crashreporter
    si "el informe de caída no se envía solo" grep -q '"submit_report": *false' ~/.config/mozilla/firefox/"Crash Reports"/crashreporter_settings.json
    find ~ -name '*.extra' -o -name '*.dmp' -o -name 'crashreporter*'
    extra=$(find ~ -name '*.extra' | head -1)
    [ -z "$extra" ] || python3 -c 'import json,sys; print(sorted(json.load(open(sys.argv[1]))))' "$extra"
    roto
}

medir() { # una línea por minuto: qué recurso se va agotando
    echo "MIDE $(cut -d. -f1 /proc/uptime)s | libres MB: / $(df -Pm / | awk 'NR==2{print $4}'), shm $(df -Pm /dev/shm | awk 'NR==2{print $4}'), tmp $(df -Pm /tmp | awk 'NR==2{print $4}'), run $(df -Pm "/run/user/$(id -u)" | awk 'NR==2{print $4}'), inodos / $(df -Pi / | awk 'NR==2{print $4}') | memoria $(free -m | awk 'NR==2{print $7}'), swap usado $(free -m | awk 'NR==3{print $3}') | procesos $(ps -e --no-headers | wc -l), hilos $(ps -eL --no-headers | wc -l), archivos $(cut -f1 /proc/sys/fs/file-nr), clientes X $(ss -xH state connected | grep -c X11-unix)"
}

abren() { # MOMENTO: ¿se abren programas nuevos?
    # La carpeta tiene que existir: si no, Firefox solo enseña «falta el perfil».
    perfil=$(mktemp -d /tmp/pXXXX)
    for t in "xfce4-terminal --disable-server --title=Nueva -x sleep 20:x" "firefox-esr --no-remote --profile $perfil about:blank:x"; do
        orden=${t%:*}
        # shellcheck disable=SC2086
        setsid -f $orden >/tmp/abre.txt 2>&1; sleep 14
        if pgrep -f -- "${orden#* }" >/dev/null; then echo "BIEN  $1: abre ${orden%% *}"; else echo "NOTA  $1: NO abre ${orden%% *}: $(tail -c 300 /tmp/abre.txt)"; fi
        foto "$1"; pkill -f -- "profile /tmp/p"; sleep 7
    done
    if codex --version >/tmp/c.txt 2>&1; then echo "BIEN  $1: codex responde"; else echo "NOTA  $1: codex falla ($?): $(head -c 300 /tmp/c.txt)"; fi
}

desgaste() { # más de una hora de uso real: ¿qué se agota?
    fuera marea-bienvenida; principal=$(zorro); caidas=0; medir
    abre marea-chat; sleep 4; escribe "Hola"; teclas ret; sleep 40
    vuelta=0
    while [ "$vuelta" -lt 14 ]; do
        vuelta=$((vuelta + 1)); echo "Vuelta $vuelta"
        for u in https://www.youtube.com https://es.wikipedia.org/wiki/Especial:Aleatoria https://elpais.com https://claude.ai/login https://www.google.com/maps; do
            firefox-esr --new-tab "$u" >/dev/null 2>&1; sleep 10; teclas ctrl a; teclas ctrl c
        done
        medir
        case $vuelta in 2 | 5 | 8) for a in claude:https://claude.ai/install.sh agy:https://antigravity.google/cli/install.sh; do
            rm -f "$HOME/.local/bin/${a%%:*}"; curl -fsSL "${a#*:}" | timeout 200 bash 2>&1 | tail -2; done ;; esac
        setsid -f xfce4-terminal --title=Codex -x codex >/dev/null 2>&1; sleep 12; pkill -x codex
        curl -sm 200 -d '{"model":"qwen3:4b","prompt":"Cuenta algo","stream":false,"options":{"num_predict":200,"num_ctx":4096}}' http://127.0.0.1:11434/api/generate | tail -c 120; echo
        sleep 60; medir; vivo "la vuelta $vuelta"
        [ $((vuelta % 4)) = 0 ] && { foto "vuelta-$vuelta"; abren "vuelta-$vuelta"; }
    done
    du -xsm "$HOME"/.[a-z]* "$HOME"/* /var/* /tmp 2>/dev/null | sort -rn | head -15; roto
}

abrecierra() { # abrir y cerrar todo muchas veces: ¿alguien deja conexiones, procesos o memoria sin soltar?
    fuera marea-bienvenida; kill $(zorro); sleep 5; medir
    quien() { ps -eo comm --no-headers | sort | uniq -c | sort -rn | head -12 | awk '{printf "%s×%s  ", $2, $1}'; echo; ps -eo rss,comm --no-headers --sort=-rss | head -5 | awk '{printf "%s %d MB  ", $2, $1/1024}'; echo; }
    quien; fin=$(($(date +%s) + 2700)); n=0
    while [ "$(date +%s)" -lt "$fin" ]; do
        n=$((n + 1))
        abre firefox-esr https://claude.ai/login; sleep 9; teclas ctrl a; teclas ctrl c; teclas ctrl q; hasta 10 sh -c '! pgrep -f ^[^\ ]*firefox-esr'; kill $(zorro)
        abre xfce4-terminal; sleep 3; escribe "exit"; teclas ret
        abre marea-bienvenida; sleep 3; teclas alt f4; fuera marea-bienvenida
        abre marea-chat; sleep 3; escribe "Hola"; teclas ret; sleep 6; teclas alt f4; fuera marea-chat
        for a in claude codex agy; do
            abre xfce4-terminal --title=IA -x marea-asistente $a; sleep 4
            [ "$n" = 1 ] && [ $a != codex ] && { teclas ret; hasta 200 test -e "$HOME/.local/bin/$a"; sleep 20; }
            sleep 4; teclas alt f4; sleep 1; teclas ret; pkill -x xfce4-terminal; pkill -x $a
        done
        [ $((n % 3)) = 0 ] && { echo "Vuelta $n"; medir; quien; }
        [ $((n % 9)) = 0 ] && { foto "vuelta-$n"; abren "vuelta-$n"; }
    done
    si "se siguen abriendo programas tras $n vueltas" xclients; roto
}
xclients() { [ "$(ss -xH state connected | grep -c X11-unix)" -lt 150 ]; }

llena() { # la capa de escritura del USB vive en memoria: ¿qué pasa si se llena?
    fuera marea-bienvenida; principal=$(zorro); caidas=0; medir; abren antes
    dd if=/dev/zero of="$HOME/relleno" bs=1M 2>&1 | tail -1; medir
    abren llena; foto llena
    firefox-esr --new-tab https://claude.ai/login >/dev/null 2>&1; sleep 15; teclas ctrl a; teclas ctrl c; sleep 3; foto firefox-llena; vivo "llenarse la capa"
    roto; rm -f "$HOME/relleno"; medir; abren despues; roto
}

sinusb() { # el USB deja de responder: lo que no esté ya en memoria no se puede leer
    fuera marea-bienvenida; principal=$(zorro); caidas=0; medir; abren antes
    if systemctl cat marea-en-memoria >/dev/null 2>&1; then
        si "Marea entera en memoria" hasta 300 sh -c "vmtouch /run/live/medium/live/filesystem.squashfs | grep -q ' 100%'"
        vmtouch /run/live/medium/live/filesystem.squashfs; medir
    fi
    roto
    echo "@@SACAUSB"; sleep 15; foto sin-usb
    abren sinusb; foto sinusb-despues
    firefox-esr --new-tab https://claude.ai/login >/dev/null 2>&1; sleep 15; teclas ctrl a; teclas ctrl c; sleep 3; foto firefox-sinusb
    vivo "perder el USB"; abre thunar; sleep 6; foto archivos-sinusb; sudo dmesg | tail -15
}

carga() { # uso real en vivo: muchas pestañas, vídeo, WebGL y la IA cargada a la vez
    fuera marea-bienvenida
    ls /usr/lib/firefox-esr | tr '\n' ' '; echo; df -h / /dev/shm /tmp
    principal=$(zorro)
    n=0
    for u in https://es.wikipedia.org/wiki/Espa%C3%B1a https://www.openstreetmap.org/#map=14/40.4168/-3.7038 https://get.webgl.org/ https://www.youtube.com/watch?v=aqz-KE-bpKQ https://elpais.com https://github.com/torvalds/linux https://www.google.com/maps https://web.whatsapp.com https://www.twitch.tv https://upload.wikimedia.org/wikipedia/commons/transcoded/c/c0/Big_Buck_Bunny_4K.webm/Big_Buck_Bunny_4K.webm.720p.vp9.webm; do
        firefox-esr --new-tab "$u" >/dev/null 2>&1; sleep 12; n=$((n + 1)); foto "pestana-$n"
    done
    si "Firefox sigue vivo con 10 pestañas" test "$(zorro)" = "$principal"
    echo "Memoria:"; free -m; df -h / /dev/shm; roto
    abre marea-chat; sleep 4; escribe "Cuentame un cuento largo."; teclas ret; sleep 90; foto con-ia
    for n in 1 2 3 4 5 6; do teclas ctrl tab; sleep 10; done; foto con-ia-y-pestanas
    si "Firefox sigue vivo con la IA cargada" test "$(zorro)" = "$principal"
    echo "Procesos de Firefox: $(pgrep -c -f firefox-esr)"; free -m; df -h / /dev/shm
    setsid -f xfce4-terminal --title=Codex -x marea-asistente codex >/dev/null 2>&1; sleep 15; foto codex-con-carga
    si "codex abre con carga" pgrep -x codex
    echo "Caídas:"; roto
}

"$1"
echo "@@FIN"
case $1 in actualizar[12]) sleep 5; systemctl reboot ;; esac
