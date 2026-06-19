#!/bin/sh
# install.sh — instala o camcam como kiosk no Mac mini (High Sierra 10.13.6).
# Rode ESTE script no próprio Mac mini, na pasta que contém o binário 'camcam'
# e o 'com.estudioab.camcam.plist'.
set -e

cd "$(dirname "$0")"

DEST="$HOME/camcam"
BIN="$DEST/camcam"
AGENTS="$HOME/Library/LaunchAgents"
PLIST="$AGENTS/com.estudioab.camcam.plist"
LABEL="com.estudioab.camcam"

if [ ! -f camcam ]; then
    echo "erro: binário 'camcam' não encontrado nesta pasta." >&2
    echo "compile na máquina de dev com ./build.sh e copie o binário pra cá." >&2
    exit 1
fi

# 1. Binário
mkdir -p "$DEST"
cp camcam "$BIN"
chmod +x "$BIN"
# Remove quarantine caso o arquivo tenha vindo por download/AirDrop.
xattr -d com.apple.quarantine "$BIN" 2>/dev/null || true

# 2. LaunchAgent com o caminho real preenchido
mkdir -p "$AGENTS"
sed "s#__CAMCAM_PATH__#$BIN#" com.estudioab.camcam.plist > "$PLIST"

# 3. (Re)carrega no launchd
launchctl unload "$PLIST" 2>/dev/null || true
launchctl load -w "$PLIST"

echo "── instalado ──"
echo "binário : $BIN"
echo "agent   : $PLIST"
echo "log     : /tmp/camcam.log"
echo
echo "FALTA habilitar o auto-login para subir sozinho no boot:"
echo "  Preferências do Sistema → Usuários e Grupos → Opções de Início de Sessão"
echo "  → 'Início de sessão automático' = este usuário."
echo
echo "O kiosk já deve estar rodando agora. ESC ou Cmd+Q encerra."
