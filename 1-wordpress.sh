#!/usr/bin/env bash
# Paso 1 — WordPress local con Docker y su conexión MCP en Claude Code.
# Se ejecuta en Git Bash (Windows), o en cualquier terminal de Linux/macOS con Docker.
# Se puede repetir las veces que haga falta: no borra nada.
#
#   ./1-wordpress.sh          arranca (e instala la primera vez) y registra el MCP
#   ./1-wordpress.sh stop     para los contenedores (los datos se conservan)
#   ./1-wordpress.sh borrar   lo borra todo, datos incluidos, para empezar de cero
set -euo pipefail
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1          # Git Bash: no convertir /var/www/html en una ruta de Windows

URL="http://localhost:8888"
MCP_URL="$URL/wp-json/mcp/mcp-adapter-default-server"
dc() { docker compose "$@"; }
wp() { dc exec -T wordpress wp --allow-root --path=/var/www/html "$@"; }

command -v docker >/dev/null || { echo "No encuentro «docker». Instala Docker Desktop y ábrelo."; exit 1; }
docker info >/dev/null 2>&1   || { echo "Docker no responde. Abre Docker Desktop, espera a que arranque y repite."; exit 1; }

case "${1:-}" in
  stop)   dc stop; exit 0 ;;
  borrar) dc down -v; rm -f .credenciales; echo "Borrado. Vuelve a ejecutar ./1-wordpress.sh"; exit 0 ;;
esac

dc up -d

echo "Esperando a WordPress (la primera vez descarga las imágenes y tarda unos minutos)..."
listo=""
for _ in $(seq 1 120); do
  # Sin «-o /dev/null»: con MSYS_NO_PATHCONV el curl de Windows no entiende esa ruta.
  codigo="$(curl -s -w '\n%{http_code}' "$URL/wp-login.php" 2>/dev/null | tail -n 1 || true)"
  case "$codigo" in 200|302) listo=1; break ;; esac
  sleep 2
done
[ -n "$listo" ] || { echo "WordPress no responde en $URL. Mira «docker compose logs wordpress»."; exit 1; }

# WP-CLI dentro del contenedor de WordPress.
dc exec -T wordpress sh -c 'command -v wp >/dev/null || { curl -fsSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar && chmod +x /usr/local/bin/wp; }'

for _ in $(seq 1 30); do wp db check >/dev/null 2>&1 && break; sleep 2; done

if ! wp core is-installed 2>/dev/null; then
  ADMIN_PASS="$(dc exec -T wordpress php -r 'echo bin2hex(random_bytes(12));')"
  wp core install --url="$URL" --title="Taller MCP en directo" \
    --admin_user=admin --admin_password="$ADMIN_PASS" --admin_email=admin@example.com --skip-email
  wp language core install es_ES --activate || true
  wp option update timezone_string "Europe/Madrid"
  wp rewrite structure '/%postname%/'
  wp post delete 1 --force || true
  wp post create --post_status=publish --post_title="Bienvenidos al taller MCP" \
    --post_content="MCP (Model Context Protocol) permite que una IA use tus herramientas: una web, un CRM o el móvil que llevas en el bolsillo."
  wp post create --post_status=publish --post_title="Próximo evento: MCP en directo en el MIL" \
    --post_content="Viernes 27 de noviembre a las 18:00 en Madrid Innovation Lab. Taller en directo y networking con cervezas y pizzas."
  printf 'Usuario: admin\nContraseña: %s\n' "$ADMIN_PASS" > .credenciales
fi

# Los ficheros subidos los escribe Apache (www-data).
dc exec -T wordpress sh -c 'mkdir -p /var/www/html/wp-content/uploads && chown -R www-data:www-data /var/www/html/wp-content/uploads'

wp plugin activate mcp-adapter taller-mcp

# Contraseña de aplicación: la que usa la IA en vez de la contraseña del administrador.
if ! grep -q '^AppPassword:' .credenciales 2>/dev/null; then
  APP_PASS="$(wp user application-password create admin "claude-taller-$(date +%s)" --porcelain | tr -d '\r\n')"
  printf 'AppPassword: %s\n' "$APP_PASS" >> .credenciales
fi
chmod 600 .credenciales 2>/dev/null || true
APP_PASS="$(sed -n 's/^AppPassword: //p' .credenciales | tr -d '\r\n')"
BASIC="$(printf 'admin:%s' "$APP_PASS" | base64 | tr -d '\r\n')"

# Comprobación de punta a punta: el servidor MCP de WordPress responde con esa contraseña.
respuesta="$(curl -s -X POST "$MCP_URL" -H "Authorization: Basic $BASIC" \
  -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"kit","version":"1"}}}' || true)"
case "$respuesta" in
  *serverInfo*) echo "MCP de WordPress: responde." ;;
  *) echo "AVISO: el MCP de WordPress no ha respondido como se esperaba:"; echo "  ${respuesta:0:300}" ;;
esac

# Registro en Claude Code (ámbito «user»: disponible en cualquier carpeta de este ordenador).
if command -v claude >/dev/null; then
  claude mcp remove wordpress-local -s user >/dev/null 2>&1 || true
  claude mcp add --transport http -s user wordpress-local "$MCP_URL" --header "Authorization: Basic $BASIC"
  echo "Registrado en Claude Code como «wordpress-local»."
else
  echo "AVISO: no encuentro «claude» en esta terminal. Instala Claude Code y repite este script para registrar el MCP."
fi

echo
echo "Listo: $URL  (panel: $URL/wp-admin)"
echo "Usuario y contraseñas en $(pwd)/.credenciales (no lo enseñes en pantalla)."
