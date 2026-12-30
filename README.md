# Fish Lector

App de barra de menú para macOS que lee en voz alta, con [Fish Audio](https://fish.audio), el texto que seleccionas en OpenBot o en Hermes.

- Selecciona texto en OpenBot o en Hermes y pulsa el altavoz que aparece junto al cursor.
- Para otro texto, cópialo y elige **Leer texto copiado** en el menú del altavoz de la barra superior.

## Requisitos

- macOS 13 o posterior, con las herramientas de línea de comandos de Xcode.
- Python 3.
- El CLI de Bitwarden Secrets Manager (`bws`) 2.1.0: descárgalo de las [versiones oficiales](https://github.com/bitwarden/sdk-sm/releases) y déjalo en `tools/bws-2.1.0/bws`. Git no lo incluye.

## Claves

El repositorio no contiene claves. En cada lectura, la app:

1. Lee `BWS_ACCESS_TOKEN` de `~/.secrets`.
2. Pide a Bitwarden el secreto `FISH_AUDIO_API_KEY`.
3. Lo usa en memoria, sin guardarlo ni mostrarlo.

El texto que se lee se envía a Fish Audio.

## Compilar

```sh
./build.sh --no-install   # solo compila, en build/
./build.sh                # compila e instala en ~/Applications
```

Al reinstalar, macOS puede volver a pedir el permiso de Accesibilidad.

## Agregar otra app

Suma su identificador a `targetApps` en `main.swift` y vuelve a instalar.

## Cambiar la voz

Escribe el ID de una voz de Fish Audio en `~/.config/fish-lector/voice`. No hace falta reinstalar.
