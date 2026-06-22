#!/bin/sh
# install-pi.sh — instala o camcam-pi como kiosk no Raspberry Pi (Bookworm Lite).
# Rode ESTE script NO próprio Pi, por SSH, na pasta que contém camcam-pi.sh e
# camcam-pi.service. Usa sudo (precisa de senha de admin).
set -eu

cd "$(dirname "$0")"

DEST="$HOME/camcam"
LAUNCHER="$DEST/camcam-pi.sh"
CONF="$DEST/camcam-pi.conf"
UNIT_SRC="camcam-pi.service"
UNIT_DST="/etc/systemd/system/camcam-pi.service"
RUN_USER="$(id -un)"

if [ ! -f camcam-pi.sh ] || [ ! -f "$UNIT_SRC" ]; then
    echo "erro: rode na pasta que contém camcam-pi.sh e camcam-pi.service." >&2
    exit 1
fi

# 1. Dependências: mpv (player DRM) + v4l-utils (debug da câmera).
echo "── instalando dependências (mpv, v4l-utils) ──"
sudo apt-get update
sudo apt-get install -y mpv v4l-utils

# 2. Launcher + config.
mkdir -p "$DEST"
cp camcam-pi.sh "$LAUNCHER"
chmod +x "$LAUNCHER"
if [ -f camcam-pi.conf.example ] && [ ! -f "$CONF" ]; then
    cp camcam-pi.conf.example "$CONF"
    echo "config criada: $CONF (edite resolução/fit/rotação se precisar)"
fi

# 3. Grupos: acesso a DRM (/dev/dri), câmera (/dev/video*) e teclado da tty.
sudo usermod -aG video,render,input "$RUN_USER"

# 4. Unit systemd com usuário e caminho reais preenchidos.
sudo sed -e "s#__USER__#$RUN_USER#" -e "s#__LAUNCHER__#$LAUNCHER#" \
    "$UNIT_SRC" | sudo tee "$UNIT_DST" >/dev/null

# 5. Libera a tty1 (o getty disputaria o DRM com o mpv).
sudo systemctl disable --now getty@tty1.service 2>/dev/null || true

# 6. (Re)carrega e habilita no boot + inicia agora.
sudo systemctl daemon-reload
sudo systemctl enable --now camcam-pi.service

echo
echo "── instalado ──"
echo "launcher : $LAUNCHER"
echo "config   : $CONF"
echo "unit     : $UNIT_DST"
echo "logs     : journalctl -u camcam-pi -f"
echo
echo "status:"
systemctl --no-pager --lines=0 status camcam-pi.service || true
echo
echo "A câmera já deve estar em fullscreen na tela HDMI."
echo "Se você acabou de ser adicionado aos grupos video/render/input,"
echo "reinicie uma vez (sudo reboot) para garantir as permissões no boot."
