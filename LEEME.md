# Marea

![Escritorio de Marea con el menú abierto](capturas/escritorio-menu.png)

Un sistema en español, ligero y con inteligencia artificial que funciona sin internet. Primero se prueba desde un USB sin tocar el disco; después, si te gusta, se instala. Está basado en Debian 13.

> **Antes de empezar**
>
> - Grabar Marea en un USB **borra todo lo que haya en ese USB**. Si dentro tienes el instalador de Windows, también se pierde.
> - Instalar Marea **puede borrar todo el disco del ordenador**. Copia antes en otro sitio lo que quieras conservar.

## Qué necesitas

- Un USB de **8 GB o más** que se pueda borrar.
- Un ordenador de 64 bits, Intel o AMD.

| | Memoria | Disco |
| --- | --- | --- |
| Escritorio y navegador | 4 GB (probado en máquina virtual con 3 GB) | 16 GB |
| Además, la IA local | 8 GB (probado en máquina virtual con 8 GB) | 16 GB |
| Cómodo (estimado) | 16 GB | 64 GB |

Marea recién instalada ocupa unos 6 GB. Si no hay memoria libre para la IA, el chat lo avisa y el resto sigue funcionando.

## 1. Descargar y unir

Si ya tienes `marea-1.1.iso` en `Claude Apps\Sistema operativo`, está unida y comprobada: salta al paso 2.

1. En la [página de descargas](https://github.com/oooo55589/marea-linux/releases), abre la más reciente que se llame «Marea … (construcción …)», no «Actualización de Marea», y baja a una misma carpeta todos los archivos `.parte` y el que termina en `.iso.sha256`.
2. Baja también [unir-iso.cmd](https://github.com/oooo55589/marea-linux/raw/main/unir-iso.cmd) a esa carpeta y haz doble clic. Une las partes y comprueba el resultado.
3. Debe decir **«Lista y correcta»**. Si dice que no está bien, borra la ISO y las partes y vuelve a bajarlas.

## 2. Grabar el USB

1. Baja balenaEtcher de su web oficial: <https://etcher.balena.io>.
2. Desenchufa los demás USB y deja solo el que vas a borrar.
3. En Etcher: **Flash from file** (elige la ISO), **Select target** (elige tu USB; mira bien el nombre y el tamaño) y **Flash**.
4. Al terminar, Windows puede ofrecer «formatear el disco». Di que **no**.

También sirve **Rufus** (<https://rufus.ie>): elige tu USB y la ISO, pulsa **Empezar** y, cuando pregunte cómo grabarla, marca **Escribir en modo Imagen DD**. También borra todo el USB.

## 3. Arrancar desde el USB

1. Apaga el ordenador de pruebas y enchufa el USB.
2. Enciéndelo y pulsa varias veces seguidas la tecla del menú de arranque:
   - **HP**: `Esc` y luego `F9`. Para entrar en la BIOS: `Esc` y luego `F10`.
   - Otras marcas: suele ser `F12`, `F11`, `F8` o `Esc`.
3. Elige el USB. Puede salir con el nombre de la marca o como «USB» o «UEFI».
4. En el menú de Marea, elige **Probar Marea (no toca el disco)**.

**Si la pantalla se queda negra**, apaga manteniendo pulsado el botón, vuelve a empezar y elige **Gráficos seguros (si la pantalla se queda negra)**. Irá más lento, pero sirve para probar e instalar.

Con 12 GB de memoria o más, Marea se copia entera a la memoria durante el primer minuto. Si el USB falla después, los programas siguen abiertos. No quites el USB a propósito: la IA local lo sigue usando.

Puedes dejar Secure Boot activado: Marea usa el arranque firmado de Debian.

## 4. Probar antes de instalar

Marea entra sola, sin contraseña. Si algún programa la pide mientras usas el USB, es `live`. Comprueba esto con calma:

- **Wifi**: elige tu red en «Primeros pasos». El navegador se abre en Google en cuanto hay internet.
- **Sonido**: pon un vídeo.
- **Teclado**: escribe una ñ y una tilde.
- **Pantalla**: que se vea nítida y que cambie el brillo.
- **IA local**: hazle una pregunta. La primera respuesta tarda más.

Si algo falla, **no instales todavía**. Al apagar se olvida todo y el ordenador queda como estaba.

## 5. Instalar

1. Copia en otro sitio lo que quieras conservar de ese ordenador.
2. Enchufa el cargador y abre **Instalar Marea**. Nunca se abre solo.
3. Elige idioma, zona y teclado.
4. En el paso «Particiones», mira arriba qué disco está elegido. **Borrar el disco** deja solo Marea: se pierden Windows y todos los archivos de ese disco.
5. Crea tu usuario y tu contraseña. Apúntala: nadie puede recuperarla por ti.
6. Revisa el resumen. Nada se escribe en el disco hasta que pulsas **Instalar** y después **Instalar ahora**.
7. Al terminar, marca **Reiniciar ahora**, pulsa **Hecho** y quita el USB.

## Qué hace cada icono

| Icono | Para qué sirve |
| --- | --- |
| Firefox | Navegador. Se abre solo en Google en cuanto hay internet. |
| Primeros pasos | Elegir el wifi, abrir tus cuentas y la IA. |
| IA local | Preguntar a `qwen3:4b` sin internet. Nada sale del equipo. |
| Claude Code | Se descarga de la web de Anthropic la primera vez. Pide tu cuenta. |
| Codex | Ya incluido. Pide tu cuenta de ChatGPT. |
| Gemini (Antigravity) | Se descarga de la web de Google la primera vez. Pide tu cuenta. |
| Tienda de aplicaciones | Programas de Debian y de Flathub. |
| Informe de problemas | Resume qué falla en una pantalla, sin datos personales, para hacerle una foto. |
| Instalar Marea | Pasa Marea al disco. Pide confirmación antes de borrar. |

Si no quieres que Google y «Primeros pasos» se abran al entrar, quita la marca de abajo en «Primeros pasos».

## Instalar otros programas

- **Tienda de aplicaciones**: busca el programa y pulsa instalar. Es lo más seguro.
- **Archivos `.deb`**: ábrelos con doble clic. Marea enseña qué es, avisa y pide tu contraseña. Un `.deb` de fuera tiene control total del equipo mientras se instala: usa solo los de la web oficial del programa.
- **Archivos `.exe`**: no funcionan. Son de Windows. Busca el programa en la tienda o una versión para Linux.

Desde el USB también puedes instalar, pero ocupa memoria y se pierde al apagar.

## Copiar y pegar en las ventanas de terminal

En las ventanas de Claude Code, Codex y Gemini, el texto se copia con solo seleccionarlo y se pega con `Ctrl+Mayús+V`. Ahí `Ctrl+C` corta el programa.

## Actualizaciones

En Marea ya instalada, la seguridad de Debian se pone al día sola, una vez al día y con el cargador puesto. Nunca reinicia sin permiso. Las mejoras propias de Marea van por el mismo camino, siempre firmadas. Se pueden apagar en «Primeros pasos».

Claude Code y Gemini los actualizan sus propios programas. Codex y el motor de la IA local llegan con las mejoras de Marea. El modelo `qwen3:4b` no cambia solo.

## Si algo falla

Abre **Informe de problemas** en el menú, espera un par de minutos y haz una foto. No enseña tu nombre, tu wifi ni las páginas que has visitado.

## Si el ordenador tiene gráfica NVIDIA

Marea usa los controladores libres. En los portátiles con gráfica Intel y NVIDIA, lo normal es que la pantalla vaya por la Intel. La IA usa el procesador, no la NVIDIA.

## Qué se ha probado

En máquina virtual: arranque en UEFI con Secure Boot y en BIOS antigua, escritorio, navegador, IA sin internet, instalación completa borrando el disco (en UEFI), tienda, un `.deb`, actualizaciones firmadas y seguir funcionando tras desconectar el USB.

En un ordenador real: arranca en un HP Pavilion. La instalación en un ordenador real está sin confirmar.

Sin probar: otros ordenadores, «Gráficos seguros», instalar en BIOS antigua, con cifrado o junto a otro sistema.

**Pendiente:** en una de las pruebas de instalación en máquina virtual, la pantalla se quedó negra al entrar por primera vez. No se ha repetido, pero la causa sigue sin aclarar.

Si al entrar en Marea ya instalada la pantalla se queda negra, mueve el ratón o pulsa una tecla y escribe otra vez la contraseña.
