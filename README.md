# Tu IA toma el control de tu móvil (y de tu web). MCP en directo

<p align="center">
  <a href="https://noelserdna.github.io/taller-mcp-movil/"><img src="docs/qr.png" alt="Código QR que abre la guía del taller" width="240"></a><br>
  <b>Escanea para abrir la guía:</b> <a href="https://noelserdna.github.io/taller-mcp-movil/">noelserdna.github.io/taller-mcp-movil</a>
</p>

Material del taller «MCP en directo» (Madrid Innovation Lab, 27 de noviembre de 2026). Con él, Claude
Code maneja un móvil Android de verdad y publica borradores en un WordPress local, todo por
[MCP (Model Context Protocol)](https://modelcontextprotocol.io).

La demo del taller cabe en una frase:

> Mira las notificaciones de mi móvil, haz una foto y publica un borrador en la web con ella.

## Atajo: que la IA lo monte todo

Instala [Claude Code](https://claude.com/claude-code), abre una terminal en una carpeta vacía,
escribe `claude` y pega este prompt. Hará todos los pasos y solo te parará para lo que exige tus
manos (aceptar avisos en el móvil, conceder la Accesibilidad, reiniciar Claude Code).
Si ya lo tienes todo montado, solo lo comprueba y responde con una lista de checks: ✅, ❌ con
su arreglo o ✋ si te toca a ti, y «Todo en verde» al final.

```text
Antes de hacer nada, comprueba qué está ya hecho y no lo repitas. Quiero montar el taller «MCP en directo» en este ordenador para controlar mi móvil Android con MCP.

1. Clona https://github.com/noelserdna/taller-mcp-movil en esta carpeta y lee su CLAUDE.md y su README.md antes de nada.
2. Mira qué sistema tengo y qué falta de esto: git, adb (platform-tools), scrcpy y Docker. Instala lo que falte con el gestor de paquetes de mi sistema (winget en Windows, Homebrew en macOS). Si hace falta permiso de administrador, reiniciar o abrir Docker Desktop, avísame y espera.
3. Cuando Docker esté en marcha, ejecuta bash 1-wordpress.sh.
4. Pídeme que conecte el móvil por USB, lo desbloquee y acepte la depuración USB. Comprueba con adb devices.
5. Si la app Android Remote Control MCP (com.danielealbano.androidremotecontrolmcp) no está instalada, descarga el APK «-gms-release» de la última versión en https://github.com/danielealbano/android-remote-control-mcp/releases e instálalo con adb install. Después explícame paso a paso cómo conceder la Accesibilidad en mi móvil y espera a que te lo confirme.
6. Ejecuta bash 2-movil.sh y luego bash 3-comprobar.sh. Arregla lo que falle.
7. Dime cuándo tengo que cerrar y abrir Claude Code para que cargue los servidores MCP.

No muestres en pantalla ni copies a ningún documento los tokens ni las contraseñas.

Al terminar (o si ya estaba todo hecho), responde solo con esta lista de comprobación, una línea por punto: ✅ si está bien, ❌ si falla (y cómo lo arreglas) o ✋ si me toca a mí:
- Git, adb, scrcpy y Docker instalados
- Docker en marcha
- WordPress responde en http://localhost:8888
- Servidor MCP wordpress-local registrado
- Móvil conectado («device» en adb devices)
- App Android Remote Control MCP instalada
- Accesibilidad de la app enlazada
- Servidor del móvil responde (adb forward activo)
- Servidor MCP android-redmi registrado
- bash 3-comprobar.sh sin fallos
- Claude Code reiniciado con los dos servidores cargados
Cierra con una línea: «Todo en verde» si todo es ✅, o qué falta.
```

La [guía](https://noelserdna.github.io/taller-mcp-movil/) tiene un prompt así en cada sección: preparar
Windows, la parte A, la parte B, el WordPress, el juego, el diagnóstico, la revisión de seguridad y
el apagado final.

## Qué hay aquí

| Ruta | Para qué |
|---|---|
| [`docs/index.html`](https://noelserdna.github.io/taller-mcp-movil/) | La guía paso a paso (es la página del QR) |
| `1-wordpress.sh` | Levanta WordPress con Docker y lo registra en Claude Code como MCP `wordpress-local` |
| `2-movil.sh` | Configura el móvil por adb y lo registra como MCP `android-redmi` (por cable o por Wi‑Fi) |
| `3-comprobar.sh` | Diagnóstico de solo lectura: dice qué falla y qué script lo arregla |
| `ver-pantalla.sh` | Muestra la pantalla del móvil en el ordenador con scrcpy |
| `docker-compose.yml` | WordPress + MariaDB en `http://localhost:8888` |
| `plugins/taller-mcp/` | Plugin propio con dos habilidades MCP: listar entradas y crear **borradores** (nunca publica) |
| `plugins/mcp-adapter/` | El [MCP Adapter oficial de WordPress](https://github.com/WordPress/mcp-adapter) (GPL‑2.0) |
| `juego/` | Tres en raya para jugar contra la IA desde el móvil ([versión publicada](https://tres-en-raya-mcp.andresleontest.workers.dev)) |
| `eventos/receptor.py` | Receptor de prueba para el Event Channel de la app del móvil |
| `CLAUDE.md` | Instrucciones para Claude Code: montaje, trampas conocidas y reglas de seguridad |

## Qué necesitas

- Un móvil con **Android 13 o superior** y la app
  [Android Remote Control MCP](https://github.com/danielealbano/android-remote-control-mcp) instalada,
  con el permiso de Accesibilidad concedido. La guía explica cómo (parte B).
- [Claude Code](https://claude.com/claude-code), adb, Docker y, si quieres proyectar, scrcpy.
- Un cable USB que transmita datos.

### Instalación en Windows

En **PowerShell**:

```powershell
winget install Git.Git
winget install Google.PlatformTools
winget install Genymobile.scrcpy
winget install Docker.DockerDesktop
```

Abre Docker Desktop y espera a «Engine running». **Cierra y abre la terminal** para que encuentre
los programas nuevos. Los scripts se ejecutan en **Git Bash**, no en PowerShell ni en CMD.

### Instalación en macOS

```bash
brew install --cask android-platform-tools
brew install scrcpy
```

Y un gestor de contenedores compatible con `docker compose`. Comprueba que los contenedores llegan
a la red local: en el ensayo, OrbStack no llegaba por el permiso «Red local» de macOS.

## Montaje

Con el móvil enchufado, desbloqueado y con la depuración USB aceptada:

```bash
bash 1-wordpress.sh     # WordPress en http://localhost:8888 y el MCP wordpress-local
bash 2-movil.sh         # el móvil por cable y el MCP android-redmi (o: bash 2-movil.sh wifi)
bash 3-comprobar.sh     # todo debe salir [ok]
```

Cierra y abre Claude Code **en esta carpeta** para que cargue los dos servidores MCP y lea
`CLAUDE.md`. Después pídele: «comprueba que todo va».

Los scripts se pueden repetir: no borran nada, salvo `bash 1-wordpress.sh borrar`. Si desenchufas
el cable o reinicias el móvil, vuelve a ejecutar `bash 2-movil.sh`.

Para que la IA pueda guardar fotos, da a la app permiso de escritura en `Pictures`
(Settings → Storage).

## Las demos

- «Mira las notificaciones de mi móvil, haz una foto y publica un borrador en la web con ella».
- «Abre https://tres-en-raya-mcp.andresleontest.workers.dev en el móvil y juega conmigo: yo soy X y tú O».

## Seguridad

Darle a una IA el control de un móvil es serio. Antes de usarlo, lee el apartado de seguridad de
la [guía](https://noelserdna.github.io/taller-mcp-movil/#seguridad). Lo mínimo:

- Usa un móvil secundario, o cierra banca, monederos y mensajería.
- Deja activado el token y desactivadas las herramientas de shell de la app.
- Todo lo que la IA lee en el móvil es contenido no fiable: un mensaje puede intentar darle órdenes.
- La IA solo crea borradores en WordPress; publicar lo decide una persona.
- Los scripts guardan las contraseñas en `.credenciales` y `.credenciales-movil`, que están en
  `.gitignore`. No las subas a ningún sitio.

## Probado con

Redmi Note 10 Pro (Android 13, MIUI 14), Android Remote Control MCP 1.13.0, MCP Adapter 0.7.2 y
WordPress 7.1.5, en un Mac y en un portátil con Windows 10 (Docker Desktop, adb 1.0.41,
scrcpy 5.0.1).
