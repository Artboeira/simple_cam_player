#!/bin/sh
# enable-autologin.sh — habilita o login automático para o kiosk subir no boot.
# Rode ESTE script NO Mac mini.
#
# Requisitos:
#   - senha de admin (o script usa sudo)
#   - a senha da conta do kiosk (digitada de forma oculta, não fica em histórico)
#   - FileVault DESLIGADO (auto-login é impossível com FileVault ligado)
#
# Uso:  ./enable-autologin.sh [usuario]
#       (sem argumento, usa a conta atualmente logada no console)
set -e

USERNAME="${1:-$(stat -f '%Su' /dev/console)}"

# FileVault impede auto-login — checa antes de tentar.
if fdesetup status | grep -qi "FileVault is On"; then
    echo "ERRO: FileVault está LIGADO — o auto-login não funciona assim." >&2
    echo "Desligue em Preferências → Segurança e Privacidade → FileVault e rode de novo." >&2
    exit 1
fi

echo "Habilitando auto-login para a conta: $USERNAME"

# A senha é lida pelo getpass (via /dev/tty), nunca passa por argv/env/histórico.
sudo /usr/bin/python - "$USERNAME" <<'PY'
import sys, getpass, subprocess
user = sys.argv[1]
pw = getpass.getpass("Senha de '%s' (não aparece na tela): " % user)

# Cifra XOR de 11 bytes que o macOS usa para ofuscar /etc/kcpassword.
key = [0x7D, 0x89, 0x52, 0x23, 0xD2, 0xBC, 0xDD, 0xEA, 0xA3, 0xB9, 0x1F]
buf = [ord(c) for c in pw]
buf += [0] * (11 - (len(buf) % 11))        # bloco de nulos = terminador
for i in range(len(buf)):
    buf[i] ^= key[i % 11]

with open('/etc/kcpassword', 'wb') as f:
    f.write(bytearray(buf))
subprocess.check_call(['chmod', '600', '/etc/kcpassword'])
subprocess.check_call(['defaults', 'write',
    '/Library/Preferences/com.apple.loginwindow', 'autoLoginUser', user])
print("OK: auto-login configurado para '%s'." % user)
PY

echo
echo "Pronto. Reinicie para confirmar que entra na conta e sobe o kiosk sozinho."
echo "Se ao reiniciar ainda pedir senha, use a interface (Usuários e Grupos →"
echo "Opções de Início de Sessão) como alternativa garantida."
