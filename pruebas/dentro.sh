#!/bin/sh
# Pruebas que corren dentro de la máquina virtual, con el usuario de la sesión en vivo.
# Habla con probar.py por el puerto serie. Uso: sh dentro.sh uefi|bios|poca|instalar|instalado|diagnostico
exec >/dev/ttyS0 2>&1
echo; echo "@@HOLA"

foto() { echo "@@FOTO $1"; sleep 2; }
teclas() { echo "@@TECLAS $*"; sleep 1; }
escribe() { echo "@@ESCRIBE $1"; sleep $((${#1} / 5 + 2)); }
abre() { setsid -f "$@" >/tmp/salida.txt 2>&1; }
si() { nombre=$1; shift; if "$@" >/tmp/si.txt 2>&1; then echo "BIEN  $nombre"; else echo "FALLO $nombre: $(head -c 400 /tmp/si.txt)"; fi; }
no() { nombre=$1; shift; if "$@" >/tmp/si.txt 2>&1; then echo "FALLO $nombre: $(head -c 400 /tmp/si.txt)"; else echo "BIEN  $nombre"; fi; }
hasta() { limite=$1; shift; while [ "$limite" -gt 0 ]; do "$@" >/dev/null 2>&1 && return 0; sleep 2; limite=$((limite - 2)); done; return 1; }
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
    for a in claude:Claude agy:Gemini; do
        orden=${a%:*}
        abre xfce4-terminal --title="${a#*:}" -x marea-asistente "$orden"; sleep 4
        foto "$orden-pregunta"; teclas ret
        si "$orden se instala desde su web" hasta 200 test -e "$HOME/.local/bin/$orden"
        sleep 25; foto "$orden-abierto"; fuera marea-asistente; fuera xfce4-terminal
    done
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

"$1"
echo "@@FIN"
