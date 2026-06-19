# camcam — câmera fullscreen em kiosk

Estúdio AB · instalação OCI BH. Ao ligar o Mac mini, ele pega a câmera conectada
e mostra o vídeo em **fullscreen**, sem controles, cursor oculto. Roda no boot e
se relança sozinho em caso de crash.

- **Alvo:** Mac mini Late 2014 (Intel) · macOS High Sierra 10.13.6
- **Stack:** app nativo Objective-C + AVFoundation (`AVCaptureVideoPreviewLayer`,
  preview na GPU, zero transcode). Sem nenhuma dependência externa.
- **Saída:** `ESC` ou `Cmd+Q` encerra de forma limpa (para manutenção).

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

- **Sair do kiosk:** `ESC` ou `Cmd+Q`. Saída limpa não relança (o `KeepAlive` só
  age em crash). Para voltar: `launchctl start com.estudioab.camcam` ou reinicie.
- **Parar de vez:** `launchctl unload ~/Library/LaunchAgents/com.estudioab.camcam.plist`
- **Logs:** `/tmp/camcam.log` (inclui as tentativas de achar a câmera no boot).
- **Sem câmera no boot:** o app tenta por ~10 s (20×0,5 s) e então encerra limpo,
  sem ficar em loop. Conecte a câmera e religue (ou `launchctl start ...`).

## Ajustes rápidos (em `camcam.m`, recompilar depois)

- **Enquadramento:** `kVideoGravity` — `ResizeAspectFill` (preenche, corta sobra)
  ou `AVLayerVideoGravityResizeAspect` (mostra tudo, com tarjas).
- **Espera pela câmera:** `kDeviceRetries` / `kDeviceRetrySec`.

## Fora de escopo

- Reconexão automática se a câmera cair durante a operação (o app não re-tenta em
  runtime; um crash é relançado pelo `KeepAlive`, mas desconexão de USB sem crash
  não reabre o stream sozinha).
- Seleção entre várias câmeras ou vários monitores: assume **uma** câmera e o
  display principal.
