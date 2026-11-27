#!/usr/bin/env bash
# Muestra la pantalla del móvil en una ventana del ordenador, para proyectarla.
# Solo mira: no envía toques ni teclas, y deja el sonido en el móvil (el juego habla).
#   ./ver-pantalla.sh
command -v scrcpy >/dev/null || { echo "No encuentro «scrcpy». En Windows: winget install Genymobile.scrcpy (y abre una terminal nueva)."; exit 1; }
exec scrcpy --no-control --no-audio --window-title "Movil" "$@"
