// camcam — câmeras fullscreen para kiosk (2 telas / 2 câmeras)
// Estúdio AB · instalação OCI BH · Mac mini Late 2014 / High Sierra 10.13.6
//
// Abre uma janela fullscreen por tela conectada e mostra uma câmera em cada,
// sem controles, cursor oculto. O mapeamento câmera↔tela é escolhido AO VIVO:
//
//   ESPAÇO  troca as câmeras entre as duas telas
//   S       salva o mapeamento atual (sobrevive ao reboot)
//   ESC     encerra de forma limpa (para manutenção)  · Cmd+Q idem
//
// Com apenas 1 câmera presente, ela é espelhada nas duas telas; quando a 2ª
// câmera aparece (hotplug USB) ela assume sozinha a tela que estava espelhando.
//
// Preview via AVCaptureVideoPreviewLayer = composição na GPU, sem transcode:
// o caminho mais leve possível para o hardware antigo. Uma AVCaptureSession por
// câmera (o macc não tem multi-cam numa só sessão como o iOS).

#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>

// ── Parâmetros ────────────────────────────────────────────────────────────
// Enquadramento: ResizeAspectFill preenche a tela (corta sobra); troque por
// AVLayerVideoGravityResizeAspect para mostrar tudo com tarjas.
// (Macro porque a constante da AVFoundation é extern, não compile-time.)
#define kVideoGravity AVLayerVideoGravityResizeAspectFill

// Espera por (pelo menos uma) câmera no boot: o USB/UVC pode demorar a enumerar.
static const int    kDeviceRetries   = 20;    // tentativas
static const double kDeviceRetrySec  = 0.5;   // intervalo entre tentativas

// ── Controle exposto para a view de captura de teclado ─────────────────────
@protocol CamControl <NSObject>
- (void)swapCameras;   // ESPAÇO: troca as câmeras entre as telas
- (void)saveConfig;    // S: persiste o mapeamento atual
@end

// ── Janela kiosk: borderless PRECISA poder virar key p/ receber keyDown ────
@interface KioskWindow : NSWindow
@end
@implementation KioskWindow
- (BOOL)canBecomeKeyWindow  { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
@end

// ── View que hospeda o preview e captura o teclado ─────────────────────────
@interface CamView : NSView
@property (weak) id<CamControl> controller;
@end

@implementation CamView
- (BOOL)acceptsFirstResponder { return YES; }   // recebe keyDown sem clique
- (BOOL)isOpaque              { return YES; }

- (void)keyDown:(NSEvent *)event {
    switch (event.keyCode) {
        case 53:  [NSApp terminate:nil];            return;  // ESC encerra
        case 49:  [self.controller swapCameras];    return;  // ESPAÇO troca
    }
    // 'S' salva (compara caractere, independe de layout de teclado).
    if ([event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"s"]) {
        [self.controller saveConfig];
        return;
    }
    [super keyDown:event];
}
@end

// ── Delegate da aplicação ──────────────────────────────────────────────────
@interface AppDelegate : NSObject <NSApplicationDelegate, CamControl>
@property (strong) NSMutableArray<NSWindow *>                  *windows;  // 1 por tela
@property (strong) NSMutableArray<AVCaptureVideoPreviewLayer *> *layers;  // 1 por tela
@property (strong) NSMutableArray<AVCaptureSession *>          *sessions; // 1 por câmera viva
@property (strong) NSMutableArray<NSString *>                  *camUIDs;  // uniqueID alinhado a sessions
@property (strong) NSMutableArray<NSString *>                  *screenAssign; // uniqueID preferido por tela
@end

@implementation AppDelegate

// ── Caminho do arquivo de mapeamento ───────────────────────────────────────
- (NSString *)configPath {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"camcam/cameras.conf"];
}

// Persistência: uma linha por tela, com o uniqueID da câmera preferida.
// Linha vazia = "sem preferência" (será preenchida automaticamente).
- (void)loadConfig {
    self.screenAssign = [NSMutableArray array];
    NSString *raw = [NSString stringWithContentsOfFile:[self configPath]
                                              encoding:NSUTF8StringEncoding
                                                 error:NULL];
    if (!raw) return;
    for (NSString *line in [raw componentsSeparatedByString:@"\n"]) {
        NSString *uid = [line stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceCharacterSet]];
        [self.screenAssign addObject:uid];
    }
}

- (void)saveConfig {
    NSString *path = [self configPath];
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *body = [self.screenAssign componentsJoinedByString:@"\n"];
    if ([body writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]) {
        fprintf(stderr, "camcam: mapeamento salvo em %s\n", path.UTF8String);
    } else {
        fprintf(stderr, "camcam: FALHA ao salvar mapeamento em %s\n", path.UTF8String);
    }
}

// ── Espera por ao menos uma câmera no boot ─────────────────────────────────
- (BOOL)waitForAnyCamera {
    for (int i = 0; i < kDeviceRetries; i++) {
        if ([AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo].count > 0) return YES;
        fprintf(stderr, "camcam: sem câmera, tentativa %d/%d\n", i + 1, kDeviceRetries);
        [NSThread sleepForTimeInterval:kDeviceRetrySec];
    }
    return NO;
}

// ── Uma janela fullscreen + preview layer por tela (sem sessão ainda) ──────
- (void)setupWindows {
    self.windows = [NSMutableArray array];
    self.layers  = [NSMutableArray array];

    for (NSScreen *screen in [NSScreen screens]) {
        NSRect frame = screen.frame;

        NSWindow *win = [[KioskWindow alloc] initWithContentRect:frame
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        win.level = NSMainMenuWindowLevel + 1;   // por cima da menu bar
        win.backgroundColor = [NSColor blackColor];
        win.opaque = YES;

        CamView *view = [[CamView alloc] initWithFrame:frame];
        view.controller = self;
        view.wantsLayer = YES;
        view.layer.backgroundColor = [NSColor blackColor].CGColor;

        AVCaptureVideoPreviewLayer *preview = [[AVCaptureVideoPreviewLayer alloc] init];
        preview.frame = view.bounds;
        preview.videoGravity = kVideoGravity;
        preview.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
        [view.layer addSublayer:preview];

        win.contentView = view;
        [win setFrame:frame display:YES];   // garante a janela na tela certa
        [win makeKeyAndOrderFront:nil];
        [win makeFirstResponder:view];

        [self.windows addObject:win];
        [self.layers  addObject:preview];
    }
}

// ── Re-enumera câmeras: cria sessões novas, remove as que sumiram ──────────
- (void)rebuildDevices {
    NSArray<AVCaptureDevice *> *devs =
        [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo];

    NSMutableArray<NSString *> *liveUIDs = [NSMutableArray array];
    for (AVCaptureDevice *d in devs) [liveUIDs addObject:d.uniqueID];

    // Remove sessões de câmeras desconectadas.
    for (NSInteger i = (NSInteger)self.sessions.count - 1; i >= 0; i--) {
        if (![liveUIDs containsObject:self.camUIDs[i]]) {
            [self.sessions[i] stopRunning];
            [self.sessions removeObjectAtIndex:i];
            [self.camUIDs  removeObjectAtIndex:i];
        }
    }

    // Cria sessão para cada câmera nova.
    for (AVCaptureDevice *d in devs) {
        if ([self.camUIDs containsObject:d.uniqueID]) continue;

        NSError *err = nil;
        AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:d error:&err];
        if (!input) {
            fprintf(stderr, "camcam: erro ao abrir câmera %s: %s\n",
                    d.localizedName.UTF8String, err.localizedDescription.UTF8String);
            continue;
        }
        AVCaptureSession *sess = [[AVCaptureSession alloc] init];
        if ([sess canSetSessionPreset:AVCaptureSessionPresetHigh]) {
            sess.sessionPreset = AVCaptureSessionPresetHigh;
        }
        [sess addInput:input];
        [sess startRunning];
        [self.sessions addObject:sess];
        [self.camUIDs  addObject:d.uniqueID];
        fprintf(stderr, "camcam: câmera ativa: %s (%s)\n",
                d.localizedName.UTF8String, d.uniqueID.UTF8String);
    }

    [self autoFillAssignments];
    [self applyAssignments];
}

// Preenche telas sem preferência válida com câmeras ainda não atribuídas.
// É isto que faz a 2ª câmera "assumir sozinha" a tela espelhada ao aparecer.
- (void)autoFillAssignments {
    while (self.screenAssign.count < self.windows.count) {
        [self.screenAssign addObject:@""];
    }
    NSMutableArray<NSString *> *unassigned = [self.camUIDs mutableCopy];
    [unassigned removeObjectsInArray:self.screenAssign];   // tira as já preferidas

    for (NSUInteger s = 0; s < self.windows.count; s++) {
        NSString *cur = self.screenAssign[s];
        BOOL valid = cur.length && [self.camUIDs containsObject:cur];
        if (!valid && unassigned.count > 0) {
            self.screenAssign[s] = unassigned.firstObject;
            [unassigned removeObjectAtIndex:0];
        }
    }
}

- (AVCaptureSession *)sessionForUID:(NSString *)uid {
    if (!uid.length) return nil;
    NSUInteger idx = [self.camUIDs indexOfObject:uid];
    return (idx == NSNotFound) ? nil : self.sessions[idx];
}

// Aponta cada preview layer para a sessão da sua câmera preferida; sem ela,
// espelha a primeira câmera disponível (fallback de 1 câmera).
- (void)applyAssignments {
    for (NSUInteger s = 0; s < self.layers.count; s++) {
        AVCaptureSession *sess = [self sessionForUID:self.screenAssign[s]];
        if (!sess && self.sessions.count > 0) sess = self.sessions.firstObject;  // espelho
        if (self.layers[s].session != sess) self.layers[s].session = sess;
    }
}

// ── CamControl: troca ao vivo ──────────────────────────────────────────────
- (void)swapCameras {
    if (self.screenAssign.count < 2) return;
    NSString *tmp = self.screenAssign[0];
    self.screenAssign[0] = self.screenAssign[1];
    self.screenAssign[1] = tmp;
    [self applyAssignments];
    fprintf(stderr, "camcam: câmeras trocadas entre as telas\n");
}

// ── Hotplug: câmera conectada/desconectada em runtime ──────────────────────
- (void)devicesChanged:(NSNotification *)note {
    fprintf(stderr, "camcam: mudança de hardware de câmera — re-enumerando\n");
    [self rebuildDevices];
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.sessions = [NSMutableArray array];
    self.camUIDs  = [NSMutableArray array];

    [self setupWindows];
    if (self.windows.count == 0) {
        fprintf(stderr, "camcam: nenhuma tela encontrada — encerrando.\n");
        exit(0);
    }

    [self loadConfig];

    if (![self waitForAnyCamera]) {
        // Sem câmera: sai limpo. O LaunchAgent (KeepAlive em crash) NÃO relança
        // em exit(0), evitando loop de respawn. Religar resolve quando houver câmera.
        fprintf(stderr, "camcam: nenhuma câmera encontrada — encerrando.\n");
        exit(0);
    }

    [self rebuildDevices];

    // Escuta conexão/desconexão de câmeras para reatribuir em runtime.
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(devicesChanged:)
               name:AVCaptureDeviceWasConnectedNotification    object:nil];
    [nc addObserver:self selector:@selector(devicesChanged:)
               name:AVCaptureDeviceWasDisconnectedNotification object:nil];

    // Esconde Dock e menu bar; bloqueia troca de app (Cmd+Tab) no kiosk.
    [NSApp setPresentationOptions:NSApplicationPresentationHideDock |
                                  NSApplicationPresentationHideMenuBar |
                                  NSApplicationPresentationDisableProcessSwitching];
    [NSCursor hide];
}

- (void)applicationWillTerminate:(NSNotification *)note {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSCursor unhide];
    for (AVCaptureSession *s in self.sessions) [s stopRunning];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {
    return YES;
}
@end

// ── Menu mínimo só para habilitar o atalho Cmd+Q ──────────────────────────
static void installQuitMenu(void) {
    NSMenu *menubar = [[NSMenu alloc] init];
    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    [menubar addItem:appItem];
    NSMenu *appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:@"Quit"
                       action:@selector(terminate:)
                keyEquivalent:@"q"];
    appItem.submenu = appMenu;
    NSApp.mainMenu = menubar;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        installQuitMenu();
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app activateIgnoringOtherApps:YES];
        [app run];
    }
    return 0;
}
