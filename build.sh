#!/bin/sh
# build.sh — cross-compila o camcam para Intel / High Sierra 10.13.
# Roda na máquina de desenvolvimento (Apple Silicon, macOS atual).
# Gera um binário x86_64 que roda no Mac mini Late 2014 e também aqui via Rosetta.
set -e

cd "$(dirname "$0")"

clang -fobjc-arc -O2 \
  -target x86_64-apple-macos10.13 -mmacosx-version-min=10.13 \
  -Wno-deprecated-declarations \
  -framework Cocoa -framework AVFoundation -framework CoreMedia -framework QuartzCore \
  camcam.m -o camcam

# Assinatura ad-hoc: reduz atrito com Gatekeeper ao rodar o binário local.
codesign -s - camcam

echo "── build ok ──"
file camcam        # deve reportar: Mach-O 64-bit executable x86_64
