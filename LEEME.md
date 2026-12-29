# Marea

Un sistema en español, ligero y con inteligencia artificial que funciona sin internet. Se prueba desde un USB sin tocar el disco. Está basado en Debian 13.

> **Estado: sin construir.** Todavía no existe ninguna ISO y nada de lo que sigue se ha probado. Estas instrucciones valen para cuando se publique la primera.

## Qué necesitas

- Un PC de 64 bits (Intel o AMD) con 8 GB de memoria; con 16 GB la IA va más cómoda.
- Un USB **vacío** de 8 GB o más. Al grabarlo se borra entero.

**No uses el USB de instalación de Windows que ya tienes.** Grabar Marea encima lo borraría. Guárdalo aparte y desenchúfalo mientras grabas el otro.

## Descargar

1. En la página de descargas, baja todos los archivos `.parte`, `partes.sha256` y el archivo que termina en `.iso.sha256`, a la misma carpeta.
2. Copia `unir-iso.cmd` a esa carpeta y haz doble clic. Une las partes y comprueba que la ISO está bien.

## Grabar el USB

1. Baja [balenaEtcher](https://etcher.balena.io).
2. Elige la ISO, elige tu USB vacío (mira bien el nombre y el tamaño) y pulsa **Flash**.
3. Si Windows ofrece «formatear el disco» al terminar, di que no.

## Probar sin borrar nada

1. Apaga el PC, enchufa el USB y enciende pulsando la tecla del menú de arranque (suele ser F12, F11, F9 o Esc).
2. Elige el USB y después **Probar Marea (no toca el disco)**.
3. Al apagar se olvida todo lo que hayas hecho y el PC vuelve a arrancar como siempre.

## Qué hace cada icono

| Icono | Para qué sirve |
| --- | --- |
| Firefox | Navegador. Se abre solo en Google en cuanto hay internet. |
| Primeros pasos | Elegir el wifi, abrir tus cuentas y la IA. |
| IA local | Preguntar a `qwen3:4b` sin internet. Nada sale del equipo. |
| Claude Code | Se descarga de la web de Anthropic la primera vez. Pide tu cuenta. |
| Codex | Ya incluido. Pide tu cuenta de ChatGPT. |
| Gemini (Antigravity) | Se descarga de la web de Google la primera vez. Pide tu cuenta. |
| Instalar Marea | Pasa Marea al disco. Nunca se abre solo y pide confirmación antes de borrar. |

Antes de instalar, copia en otro sitio todo lo que quieras conservar.
