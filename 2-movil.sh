#!/usr/bin/env bash
# Paso 2 — Conecta el móvil (Android Remote Control MCP) con Claude Code.
# Se ejecuta en Git Bash (Windows), o en cualquier terminal de Linux/macOS con adb.
# Se puede repetir las veces que haga falta (por ejemplo, tras desenchufar el cable).
#
#   ./2-movil.sh          móvil por cable USB (recomendado en la sala: no depende del Wi‑Fi)
#   ./2-movil.sh wifi     móvil y ordenador en la misma red Wi‑Fi (el cable solo hace falta para configurarlo)
#   ./2-movil.sh token    genera un token nuevo (hay que reiniciar Claude Code después)
#
# Requisitos en el móvil: la app instalada, Depuración USB activada y el móvil desbloqueado.
set -euo pipefail
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1

PKG=com.danielealbano.androidremotecontrolmcp
NS=com.danielealbano.androidremotecontrolmcp
ACC="$PKG/$NS.services.accessibility.McpAccessibilityService"
PUERTO=8080
NOMBRE=android-redmi
MODO="${1:-usb}"
FICHERO=.credenciales-movil

command -v adb >/dev/null || { echo "No encuentro «adb». En Windows: winget install Google.PlatformTools (y abre una terminal nueva)."; exit 1; }

n="$(adb devices | awk 'NR>1 && $2=="device"' | wc -l | tr -d ' ')"
if [ "$n" != "1" ]; then
  adb devices
  echo "Tiene que haber exactamente un móvil en estado «device»."
  echo "  · «unauthorized»: desbloquea el móvil y acepta «¿Permitir depuración USB?»."
  echo "  · lista vacía: cambia de cable o de puerto, y en el móvil elige «Transferencia de archivos»."
  exit 1
fi
adb shell pm path "$PKG" >/dev/null 2>&1 || { echo "La app Android Remote Control MCP no está instalada en este móvil. Mira la guía (docs/)."; exit 1; }

# --- Token: se guarda aquí para reutilizarlo; solo cambia si se pide -------------------
if [ "$MODO" = "token" ]; then rm -f "$FICHERO"; MODO=usb; fi
NUEVO=""
if [ ! -s "$FICHERO" ]; then
  TOKEN="$(openssl rand -hex 24 2>/dev/null || head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  printf '%s\n' "$TOKEN" > "$FICHERO"; chmod 600 "$FICHERO" 2>/dev/null || true
  NUEVO=1
fi
TOKEN="$(tr -d '\r\n' < "$FICHERO")"

# --- MIUI: permitir el inicio automático (se pierde al reiniciar el móvil) -------------
adb shell appops set "$PKG" 10008 allow >/dev/null 2>&1 || true

# --- Configuración de la app (solo se puede hacer por adb) -----------------------------
adb shell am broadcast -a "$NS.ADB_CONFIGURE" -n "$PKG/$NS.services.mcp.AdbConfigReceiver" \
  --es bearer_token "$TOKEN" --ez bearer_token_enabled true \
  --es binding_address "0.0.0.0" --ei port "$PUERTO" --ez https_enabled false >/dev/null

trampolin() { adb shell am start -n "$PKG/$NS.services.mcp.AdbServiceTrampolineActivity" --es action "$1" >/dev/null 2>&1 || true; }
if [ -n "$NUEVO" ]; then trampolin stop; sleep 2; fi
trampolin start
sleep 3

# --- Accesibilidad: sin ella no hay toques ni lectura de pantalla ----------------------
enlazada() { adb shell dumpsys accessibility | grep -q "Bound services:{.*Android Remote Control MCP"; }
if ! enlazada; then
  # El ayudante de mobile-mcp (si se usó) suspende la Accesibilidad mientras vive.
  adb shell pkill -f mobilecli >/dev/null 2>&1 || true
  adb shell settings put secure enabled_accessibility_services '""' >/dev/null 2>&1 || true
  sleep 1
  adb shell settings put secure enabled_accessibility_services "$ACC"
  adb shell settings put secure accessibility_enabled 1
  sleep 3
fi
if enlazada; then echo "Accesibilidad: enlazada."
else echo "AVISO: la Accesibilidad no está enlazada. En el móvil: Ajustes → Ajustes adicionales → Accesibilidad → Apps descargadas → Android Remote Control MCP → activar (y aceptar el aviso de MIUI)."
fi

# --- Dirección del servidor según el modo ----------------------------------------------
if [ "$MODO" = "wifi" ]; then
  IP="$(adb shell ip -f inet addr show wlan0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p' | head -1 | tr -d '\r')"
  [ -n "$IP" ] || { echo "El móvil no tiene Wi‑Fi. Conéctalo a la misma red que el ordenador o usa el modo USB."; exit 1; }
  BASE="http://$IP:$PUERTO"
else
  adb forward "tcp:$PUERTO" "tcp:$PUERTO" >/dev/null
  BASE="http://localhost:$PUERTO"
fi

respuesta=""
for _ in 1 2 3 4 5; do
  respuesta="$(curl -s -m 8 -X POST "$BASE/mcp" -H "Authorization: Bearer $TOKEN" \
    -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"kit","version":"1"}}}' || true)"
  case "$respuesta" in *serverInfo*) break ;; esac
  sleep 2
done
case "$respuesta" in
  *serverInfo*) echo "MCP del móvil: responde en $BASE/mcp" ;;
  *) echo "AVISO: el servidor del móvil no responde en $BASE/mcp."
     echo "  · Abre la app en el móvil y comprueba que el servidor está en marcha."
     [ "$MODO" = "wifi" ] && echo "  · Muchas redes de eventos aíslan los dispositivos entre sí: prueba el modo USB (./2-movil.sh)."
     echo "  Respuesta: ${respuesta:0:200}" ;;
esac

# --- Registro en Claude Code -----------------------------------------------------------
if command -v claude >/dev/null; then
  claude mcp remove "$NOMBRE" -s user >/dev/null 2>&1 || true
  claude mcp add --transport http -s user "$NOMBRE" "$BASE/mcp" --header "Authorization: Bearer $TOKEN"
  echo "Registrado en Claude Code como «$NOMBRE» ($MODO). Si Claude Code estaba abierto, ciérralo y ábrelo."
else
  echo "AVISO: no encuentro «claude» en esta terminal. Instala Claude Code y repite este script."
fi
