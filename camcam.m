// camcam — câmera fullscreen para kiosk
// Estúdio AB · instalação OCI BH · Mac mini Late 2014 / High Sierra 10.13.6
//
// Pega a câmera padrão (única conectada) e mostra o vídeo em fullscreen, sem
// controles, cursor oculto. ESC ou Cmd+Q encerra (saída limpa, para manutenção).
//
// Preview via AVCaptureVideoPreviewLayer = composição na GPU, sem transcode:
// o caminho mais leve possível para o hardware antigo.

#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>

// ── Parâmetros ────────────────────────────────────────────────────────────
// Enquadramento: ResizeAspectFill preenche a tela (corta sobra); troque por
// AVLayerVideoGravityResizeAspect para mostrar tudo com tarjas.
// (Macro porque a constante da AVFoundation é extern, não compile-time.)
#define kVideoGravity AVLayerVideoGravityResizeAspectFill

// Espera pela câmera no boot: o USB/UVC pode demorar a enumerar após ligar.
static const int    kDeviceRetries   = 20;    // tentativas
static const double kDeviceRetrySec  = 0.5;   // intervalo entre tentativas

// ── View que hospeda o preview e captura o teclado ─────────────────────────
@interface CamView : NSView
@end

@implementation CamView
- (BOOL)acceptsFirstResponder { return YES; }   // recebe keyDown sem clique
- (BOOL)isOpaque              { return YES; }

- (void)keyDown:(NSEvent *)event {
    // ESC (keyCode 53) encerra. Cmd+Q é tratado pelo menu padrão.
    if (event.keyCode == 53) {
        [NSApp terminate:nil];
        return;
    }
    [super keyDown:event];
}
@end

// ── Delegate da aplicação ──────────────────────────────────────────────────
@interface AppDelegate : NSObject <NSApplicationDelegate>
@property (strong) NSWindow         *window;
@property (strong) AVCaptureSession *session;
@end

@implementation AppDelegate

- (AVCaptureDevice *)waitForCamera {
    // Tenta algumas vezes: no boot a câmera pode ainda não ter enumerado.
    for (int i = 0; i < kDeviceRetries; i++) {
        AVCaptureDevice *dev =
            [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
        if (dev) return dev;
        fprintf(stderr, "camcam: sem câmera, tentativa %d/%d\n",
                i + 1, kDeviceRetries);
        [NSThread sleepForTimeInterval:kDeviceRetrySec];
    }
    return nil;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    AVCaptureDevice *device = [self waitForCamera];
    if (!device) {
        // Sem câmera: sai limpo. O LaunchAgent (KeepAlive em crash) NÃO relança
        // em exit(0), evitando loop de respawn. Religar resolve quando houver câmera.
        fprintf(stderr, "camcam: nenhuma câmera encontrada — encerrando.\n");
        exit(0);
    }

    NSError *error = nil;
    AVCaptureDeviceInput *input =
        [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
    if (!input) {
        fprintf(stderr, "camcam: erro ao abrir a câmera: %s\n",
                error.localizedDescription.UTF8String);
        exit(1);   // falha real → KeepAlive relança
    }

    self.session = [[AVCaptureSession alloc] init];
    if ([self.session canSetSessionPreset:AVCaptureSessionPresetHigh]) {
        self.session.sessionPreset = AVCaptureSessionPresetHigh;
    }
    [self.session addInput:input];

    // Janela borderless cobrindo a tela principal.
    NSScreen *screen = [NSScreen mainScreen];
    NSRect frame = screen.frame;
    self.window = [[NSWindow alloc] initWithContentRect:frame
                                              styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    self.window.level = NSMainMenuWindowLevel + 1;   // por cima da menu bar
    self.window.backgroundColor = [NSColor blackColor];
    self.window.opaque = YES;

    CamView *view = [[CamView alloc] initWithFrame:frame];
    view.wantsLayer = YES;
    view.layer.backgroundColor = [NSColor blackColor].CGColor;

    AVCaptureVideoPreviewLayer *preview =
        [AVCaptureVideoPreviewLayer layerWithSession:self.session];
    preview.frame = view.bounds;
    preview.videoGravity = kVideoGravity;
    preview.autoresizingMask = kCALayerWidthSizable | kCALayerHeightSizable;
    [view.layer addSublayer:preview];

    self.window.contentView = view;
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:view];

    // Esconde Dock e menu bar; bloqueia troca de app (Cmd+Tab) no kiosk.
    [NSApp setPresentationOptions:NSApplicationPresentationHideDock |
                                  NSApplicationPresentationHideMenuBar |
                                  NSApplicationPresentationDisableProcessSwitching];
    [NSCursor hide];

    [self.session startRunning];
}

- (void)applicationWillTerminate:(NSNotification *)note {
    [NSCursor unhide];
    [self.session stopRunning];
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
