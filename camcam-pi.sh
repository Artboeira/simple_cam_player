#!/bin/sh
# camcam-pi.sh — kiosk de câmera fullscreen para Raspberry Pi 3 B+.
# Estúdio AB · instalação OCI BH · 1 webcam USB (UVC) → 1 tela HDMI, só preview.
#
# Roda direto no DRM/KMS (sem desktop, sem X) via mpv. Lançado pelo systemd na
# tty1. Espera a câmera enumerar no boot; sem ela, sai limpo (exit 0) para o
# systemd NÃO entrar em loop de respawn (Restart=on-failure).
#
# Config opcional em ~/camcam/camcam-pi.conf (key=value) — ver camcam-pi.conf.example.
set -eu

# ── Defaults (sobrescrevíveis pela config) ─────────────────────────────────
DEVICE=/dev/video0      # UVC às vezes cria 2 nós (video0 captura + video1 meta);
                        # se a imagem não vier, tente /dev/video1 aqui.
WIDTH=1280
HEIGHT=720
FPS=30
FORMAT=mjpeg            # mjpeg (leve, recomendado) | yuyv422 (cru, fallback p/ travamento)
FIT=fill               # fill = preenche e corta · contain = mostra tudo com tarjas
ROTATE=0               # 0 | 90 | 180 | 270 (instalação em retrato)

# Espera por câmera no boot (USB/UVC pode demorar a enumerar). Espelha o
# kDeviceRetries/kDeviceRetrySec do app macOS (~10 s total).
RETRIES=20
RETRY_SEC=0.5

# ── Carrega config do operador, se existir ─────────────────────────────────
CONF="${HOME}/camcam/camcam-pi.conf"
if [ -f "$CONF" ]; then
    # shellcheck disable=SC1090
    . "$CONF"
fi

log() { echo "camcam-pi: $*"; }

# ── Espera por ao menos a câmera configurada ───────────────────────────────
i=1
while [ "$i" -le "$RETRIES" ]; do
    if [ -e "$DEVICE" ]; then
        break
    fi
    log "sem câmera em $DEVICE, tentativa $i/$RETRIES"
    sleep "$RETRY_SEC"
    i=$((i + 1))
done

if [ ! -e "$DEVICE" ]; then
    # Saída limpa: Restart=on-failure NÃO relança em exit 0 — evita loop de
    # respawn. Conecte a câmera e reinicie (ou systemctl restart camcam-pi).
    log "nenhuma câmera encontrada — encerrando limpo."
    exit 0
fi

# ── Monta enquadramento e rotação ──────────────────────────────────────────
# panscan=1.0 preenche e corta (≈ AVLayerVideoGravityResizeAspectFill);
# panscan=0 ajusta com tarjas (≈ AVLayerVideoGravityResizeAspect).
case "$FIT" in
    contain) PANSCAN=0.0 ;;
    *)       PANSCAN=1.0 ;;
esac

log "abrindo $DEVICE ${WIDTH}x${HEIGHT}@${FPS} ($FORMAT, fit=$FIT, rotate=$ROTATE)"

# exec: o mpv vira o processo do serviço (DRM master na tty1).
exec mpv \
    --no-config \
    --really-quiet \
    --vo=drm \
    --profile=low-latency \
    --untimed \
    --fs \
    --no-osc \
    --cursor-autohide=always \
    --no-input-default-bindings \
    --panscan="$PANSCAN" \
    --video-rotate="$ROTATE" \
    --demuxer-lavf-format=video4linux2 \
    --demuxer-lavf-o="input_format=${FORMAT},video_size=${WIDTH}x${HEIGHT},framerate=${FPS}" \
    "av://v4l2:${DEVICE}"
