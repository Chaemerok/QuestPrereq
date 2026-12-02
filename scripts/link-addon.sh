#!/usr/bin/env bash
# Enlaza la carpeta del addon dentro de WoW Forever (macOS / Linux con Wine).
# Uso: ./scripts/link-addon.sh "/Applications/World of Warcraft" [_forever_]
set -euo pipefail

WOW_PATH="${1:?Indica la ruta de World of Warcraft}"
FLAVOR="${2:-_forever_}"
SRC="$(cd "$(dirname "$0")/.." && pwd)"   # el addon es la raíz del repositorio
ADDONS="$WOW_PATH/$FLAVOR/Interface/AddOns"
TARGET="$ADDONS/QuestPrereq"

[ -d "$WOW_PATH/$FLAVOR" ] || { echo "No existe $WOW_PATH/$FLAVOR. ¿Has iniciado WoW Forever al menos una vez?"; exit 1; }
mkdir -p "$ADDONS"

if [ -L "$TARGET" ]; then
    if [ "$(readlink "$TARGET")" = "$SRC" ]; then echo "Ya enlazado: $TARGET -> $SRC"; exit 0; fi
    echo "El enlace apuntaba a $(readlink "$TARGET"); se cambia a $SRC"
    rm "$TARGET"   # borra solo el enlace
elif [ -e "$TARGET" ]; then
    echo "Ya existe una carpeta real en $TARGET. Muévela o bórrala antes de enlazar."; exit 1
fi

ln -s "$SRC" "$TARGET"
echo "Enlazado: $TARGET -> $SRC"
