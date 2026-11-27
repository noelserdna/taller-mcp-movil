#!/usr/bin/env bash
# Comprobación rápida antes de salir a escena. No cambia nada: solo mira y dice qué falla.
#   ./3-comprobar.sh
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1
PKG=com.danielealbano.androidremotecontrolmcp
bien() { echo "  [ok]    $1"; }
mal()  { echo "  [FALLA] $1"; FALLOS=$((FALLOS+1)); }
FALLOS=0
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"kit","version":"1"}}}'
mcp_ok() { curl -s -m 8 -X POST "$1" -H "Authorization: $2" -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' -d "$INIT" 2>/dev/null | grep -q serverInfo; }

echo "Herramientas"
for c in docker adb claude scrcpy; do command -v "$c" >/dev/null && bien "$c" || mal "$c no está en el PATH"; done

echo "WordPress"
docker info >/dev/null 2>&1 && bien "Docker en marcha" || mal "Docker no responde (abre Docker Desktop)"
# Sin «-o /dev/null»: con MSYS_NO_PATHCONV el curl de Windows no entiende esa ruta y falla (código 23).
curl -s -m 5 http://localhost:8888/wp-login.php >/dev/null && bien "WordPress responde en http://localhost:8888" || mal "WordPress no responde → ./1-wordpress.sh"
if [ -s .credenciales ]; then
  B="$(printf 'admin:%s' "$(sed -n 's/^AppPassword: //p' .credenciales | tr -d '\r\n')" | base64 | tr -d '\r\n')"
  mcp_ok http://localhost:8888/wp-json/mcp/mcp-adapter-default-server "Basic $B" && bien "MCP de WordPress responde" || mal "MCP de WordPress no responde → ./1-wordpress.sh"
else mal "falta .credenciales → ./1-wordpress.sh"; fi

echo "Móvil"
if [ "$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device"' | wc -l | tr -d ' ')" = "1" ]; then
  bien "un móvil conectado por adb"
  adb shell dumpsys accessibility | grep -q "Bound services:{.*Android Remote Control MCP" && bien "Accesibilidad enlazada" || mal "Accesibilidad sin enlazar → ./2-movil.sh"
  adb shell pgrep -f mobilecli >/dev/null 2>&1 && mal "el ayudante de mobile-mcp está vivo y bloquea la Accesibilidad → ./2-movil.sh" || bien "sin ayudante de mobile-mcp"
  adb shell dumpsys power | grep -q "mWakefulness=Awake" && bien "pantalla encendida" || mal "pantalla apagada: enciende y desbloquea el móvil"
else mal "no hay un móvil (y solo uno) conectado por adb"; fi
if [ -s .credenciales-movil ] && command -v claude >/dev/null; then
  U="$(claude mcp get android-redmi 2>/dev/null | sed -n 's/.*URL: *//p' | tr -d '\r' | head -1)"
  if [ -n "$U" ]; then
    mcp_ok "$U" "Bearer $(tr -d '\r\n' < .credenciales-movil)" && bien "MCP del móvil responde en $U" || mal "MCP del móvil no responde en $U → ./2-movil.sh"
  else mal "android-redmi no está registrado en Claude Code → ./2-movil.sh"; fi
else mal "falta .credenciales-movil o claude → ./2-movil.sh"; fi

echo
[ "$FALLOS" = 0 ] && echo "Todo en orden." || echo "$FALLOS comprobación(es) con fallo."
