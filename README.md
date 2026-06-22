# camcam — câmeras fullscreen em kiosk

Estúdio AB · instalação OCI BH. Mostra câmera(s) em **fullscreen**, sem
controles, cursor oculto. Sobe no boot e se relança sozinho em caso de crash.

Há **dois alvos**, cada um numa branch:

| Alvo | Branch | Hardware | Config |
|---|---|---|---|
| **macOS** | `main` | Mac mini Late 2014 · High Sierra 10.13.6 | 2 telas / 2 câmeras USB |
| **Raspberry Pi** | `rasp_mode` | Raspberry Pi 3 Model B+ · Raspberry Pi OS Bookworm Lite | 1 tela / 1 câmera USB |

Você está lendo a branch **`rasp_mode`**. O guia do Pi está
[mais abaixo](#raspberry-pi-3-b-1-câmera-usb-1-tela); a seção macOS abaixo é a
referência do alvo original (os arquivos do Mac seguem versionados aqui).

---

# macOS — Mac mini (2 telas / 2 câmeras)

Ao ligar o Mac mini, ele abre uma janela **fullscreen por tela** e mostra uma
câmera em cada.

- **Alvo:** Mac mini Late 2014 (Intel) · macOS High Sierra 10.13.6
- **Stack:** app nativo Objective-C + AVFoundation (`AVCaptureVideoPreviewLayer`,
  preview na GPU, zero transcode). Uma `AVCaptureSession` por câmera. Sem
  nenhuma dependência externa.

## Controle ao vivo (teclado)

| Tecla | Efeito |
|---|---|
| `ESPAÇO` | troca as câmeras entre as duas telas |
| `S` | salva o mapeamento atual (sobrevive ao reboot) |
| `ESC` / `Cmd+Q` | encerra de forma limpa (para manutenção) |

O fluxo de setup é: ligar → ajustar com `ESPAÇO` até cada câmera estar na tela
certa → `S` para gravar. No próximo boot já sobe configurado.

O mapeamento é salvo em `~/camcam/cameras.conf` (uma linha por tela, com o
`uniqueID` da câmera — estável por porta USB).

### 1 câmera presente

Com apenas uma câmera conectada, ela é **espelhada nas duas telas**. Quando a
segunda câmera aparece (hotplug USB), ela assume sozinha a tela que estava
espelhando — sem precisar reiniciar.

No 10.13 **não há prompt de permissão de câmera** (isso só existe a partir do
Mojave 10.14), então o app abre direto.

## Arquivos

| Arquivo | Onde roda |
|---|---|
| `camcam.m` | fonte do app |
| `build.sh` | **na máquina de dev** — cross-compila p/ Intel/10.13 |
| `camcam` | binário gerado (commitar não é necessário) |
| `com.estudioab.camcam.plist` | template do LaunchAgent |
| `install.sh` | **no Mac mini** — instala binário + agent + carrega |

## 1. Compilar (na máquina de desenvolvimento)

```sh
./build.sh
```

Gera o binário `camcam` (Mach-O x86_64, deployment target 10.13). Roda tanto no
Mac mini quanto nesta máquina via Rosetta.

## 2. Levar para o Mac mini

Copie a pasta inteira (precisa de `camcam`, `com.estudioab.camcam.plist` e
`install.sh`). Use `scp` ou pen drive — evita o atributo de quarantine. Ex.:

```sh
scp camcam com.estudioab.camcam.plist install.sh usuario@macmini.local:~/camcam-setup/
```

## 3. Instalar (no Mac mini)

```sh
cd ~/camcam-setup
./install.sh
```

O script copia o binário para `~/camcam/`, instala o LaunchAgent em
`~/Library/LaunchAgents/` e carrega no `launchd`. O kiosk já sobe na hora.

## 4. Habilitar auto-login (no Mac mini)

Necessário para subir sozinho no boot (a interface gráfica exige sessão logada):

> Preferências do Sistema → **Usuários e Grupos** → **Opções de Início de Sessão**
> → **Início de sessão automático** = o usuário do kiosk.

Reinicie e confirme que o vídeo sobe em fullscreen sozinho.

## Operação e manutenção

- **Trocar câmera de tela:** `ESPAÇO`. Para fixar a escolha: `S`.
- **Sair do kiosk:** `ESC` ou `Cmd+Q`. Saída limpa não relança (o `KeepAlive` só
  age em crash). Para voltar: `launchctl start com.estudioab.camcam` ou reinicie.
- **Parar de vez:** `launchctl unload ~/Library/LaunchAgents/com.estudioab.camcam.plist`
- **Logs:** `/tmp/camcam.log` (inclui tentativas de achar câmera, câmeras ativas
  e trocas/salvamentos).
- **Mapeamento:** `~/camcam/cameras.conf` — apagar este arquivo volta ao
  preenchimento automático (câmeras na ordem de enumeração).
- **Sem câmera no boot:** o app tenta por ~10 s (20×0,5 s) e então encerra limpo,
  sem ficar em loop. Conecte a câmera e religue (ou `launchctl start ...`).

## Ajustes rápidos (em `camcam.m`, recompilar depois)

- **Enquadramento:** `kVideoGravity` — `ResizeAspectFill` (preenche, corta sobra)
  ou `AVLayerVideoGravityResizeAspect` (mostra tudo, com tarjas).
- **Espera pela câmera:** `kDeviceRetries` / `kDeviceRetrySec`.

## Fora de escopo

- Mais de 2 telas/câmeras: o código enumera N telas e N câmeras genericamente,
  mas a troca por `ESPAÇO` opera só entre as **duas primeiras** telas.
- Mapear câmera por arrumação física dos monitores: a ordem de `[NSScreen
  screens]` não segue o arranjo físico — por isso a escolha é por `ESPAÇO`
  (ajusta na hora, sem adivinhar geometria).

---

# Raspberry Pi 3 B+ (1 câmera USB, 1 tela)

Ao ligar o Pi, ele sobe **direto na imagem da câmera em fullscreen**, sem
desktop, sem login gráfico. Roda no boot e se relança em caso de crash.

- **Alvo:** Raspberry Pi 3 Model B+ · **Raspberry Pi OS Bookworm Lite** (sem desktop)
- **Stack:** `mpv` rodando **direto no DRM/KMS** (sem X/Wayland), lançado pelo
  **systemd** na tty1. Câmera **USB UVC** (`/dev/video0`). Sem app custom — o
  caminho mais leve e robusto no Linux é orquestrar um player consagrado.
- **Por que difere do Mac:** no macOS não há player de kiosk pronto, por isso o
  app é nativo. No Pi o oposto é o idiomático; o systemd faz o papel do
  LaunchAgent (`Restart=on-failure` ≈ `KeepAlive{SuccessfulExit=false}`).

## Arquivos (Pi)

| Arquivo | Onde roda |
|---|---|
| `camcam-pi.sh` | launcher: espera a câmera e abre o `mpv` fullscreen |
| `camcam-pi.service` | template do serviço systemd |
| `camcam-pi.conf.example` | config (resolução, fit, rotação) |
| `install-pi.sh` | **no Pi** — instala deps, serviço e habilita no boot |

## 1. Gravar o cartão (no computador de dev)

Use o **Raspberry Pi Imager**:

1. SO: **Raspberry Pi OS (other) → Raspberry Pi OS Lite (64-bit)**.
2. Na engrenagem de opções (⚙️), pré-configure para instalar **sem teclado**:
   - **hostname** (ex. `camcam.local`),
   - **habilitar SSH** (senha ou chave),
   - **usuário/senha**,
   - **Wi-Fi** (se não for usar cabo).
3. Gravar, inserir no Pi.

## 2. Conectar e acessar

Conecte a **webcam USB** + a **tela HDMI**, ligue. Do computador de dev:

```sh
ssh usuario@camcam.local
```

## 3. Instalar (no Pi, por SSH)

Copie a pasta para o Pi (precisa de `camcam-pi.sh`, `camcam-pi.service`,
`camcam-pi.conf.example` e `install-pi.sh`) e rode:

```sh
scp camcam-pi.sh camcam-pi.service camcam-pi.conf.example install-pi.sh usuario@camcam.local:~/camcam-setup/
ssh usuario@camcam.local
cd ~/camcam-setup
./install-pi.sh
```

O script instala `mpv`/`v4l-utils`, copia o launcher para `~/camcam/`, gera o
serviço em `/etc/systemd/system/camcam-pi.service`, libera a tty1 (desliga o
`getty@tty1`), e habilita + inicia no boot. A câmera já deve subir na hora.

## 4. Reiniciar e confirmar

```sh
sudo reboot
```

Um reboot também garante as permissões dos grupos `video/render/input` recém
adicionados. Ao voltar, o Pi entra direto na imagem da câmera, sem login.

## Operação e manutenção

- **Parar (manutenção):** tecla `q` no teclado do Pi (saída limpa, **não**
  relança) ou `sudo systemctl stop camcam-pi`.
- **Iniciar de novo:** `sudo systemctl start camcam-pi`.
- **Parar de vez (não sobe mais no boot):** `sudo systemctl disable --now camcam-pi`.
- **Logs:** `journalctl -u camcam-pi -f` (inclui o laço de espera e o mpv subindo).
- **Status:** `systemctl status camcam-pi`.

## Ajustes (em `~/camcam/camcam-pi.conf`, depois `sudo systemctl restart camcam-pi`)

- **Enquadramento:** `FIT=fill` (preenche, corta sobra) · `FIT=contain` (mostra
  tudo, com tarjas).
- **Rotação** (tela em retrato): `ROTATE=90|180|270`.
- **Resolução/taxa:** `WIDTH`/`HEIGHT`/`FPS`.
- **Travamento de imagem no Pi 3:** troque para `FORMAT=yuyv422` com
  `WIDTH=640`/`HEIGHT=480` — decode mais leve.
- **Imagem não aparece:** a câmera UVC pode ter criado 2 nós; tente
  `DEVICE=/dev/video1`. `v4l2-ctl --list-devices` ajuda a identificar.

## Sem câmera no boot

O launcher tenta por ~10 s (20×0,5 s) e então encerra **limpo** (exit 0), sem
loop de respawn (o `Restart=on-failure` só age em crash). Conecte a câmera e
reinicie (ou `sudo systemctl restart camcam-pi`).

## Fora de escopo (Pi)

- Múltiplas câmeras/telas e troca por tecla (`ESPAÇO`/`S` do Mac) — aqui é 1+1 fixo.
- Gravação, timelapse e processamento — só preview ao vivo.
- Câmera CSI (libcamera/rpicam) — a decisão foi câmera **USB UVC**.
