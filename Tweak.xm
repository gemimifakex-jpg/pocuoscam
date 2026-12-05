// Pocuoscam 🐷📱 - camera virtual sem medo de proxy (nem do espelho)
//
// Estrategia v2 (pump de verdade):
//   1. quando um app define seu delegate de video, embrulhamos ele num
//      PSDelegateProxy;
//   2. todo frame que a lente entrega passa pelo proxy;
//   3. se o Pocuoscam tem frame fresco (video da galeria / OBS HLS), o proxy
//      troca os pixels ANTES de entregar ao delegate do app;
//   4. sem frame pronto -> passa o frame da lente direto (nunca quebra).
//
// Gesto: chacoalhe o aparelho (shake) para alternar CAMERA -> VIDEO -> OBS.

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "PSVideoSource.h"

@class SBLockScreenManager;

// ---------------------------------------------------------------------------
// PSDelegateProxy: substitui os pixels e repassa tudo pro delegate real
// ---------------------------------------------------------------------------
@interface PSDelegateProxy : NSObject
@property (nonatomic, weak) id inner;
@end

@implementation PSDelegateProxy {
    __weak id _inner;
}

- (instancetype)initWithInner:(id)inner {
    if ((self = [super init])) _inner = inner;
    return self;
}

- (BOOL)respondsToSelector:(SEL)aSelector {
    return [_inner respondsToSelector:aSelector] || [super respondsToSelector:aSelector];
}

- (BOOL)conformsToProtocol:(Protocol *)protocol {
    if ([_inner conformsToProtocol:protocol]) return YES;
    return protocol == @protocol(AVCaptureVideoDataOutputSampleBufferDelegate);
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    NSMethodSignature *sig = [_inner methodSignatureForSelector:aSelector];
    return sig ?: [super methodSignatureForSelector:aSelector];
}

- (void)forwardInvocation:(NSInvocation *)invocation {
    SEL sel = invocation.selector;
    if (sel == @selector(captureOutput:didOutputSampleBuffer:fromConnection:)) {
        CMSampleBufferRef orig = nil;
        [invocation getArgument:&orig atIndex:2];
        CMSampleBufferRef repl = [[PSVideoSource shared] sampleBufferReplacing:orig];
        if (repl) {
            [invocation setArgument:&repl atIndex:2];
            [invocation retainArguments];
            [invocation invokeWithTarget:_inner];
            CFRelease(repl); // o cache interno continua forte
            return;
        }
    }
    [invocation invokeWithTarget:_inner];
}

@end

// ---------------------------------------------------------------------------
// Feedback visual: toast central com o nome do modo novo
// ---------------------------------------------------------------------------
static void PSFlash(NSString *msg) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        for (UIWindow *win in UIApplication.sharedApplication.windows) {
            if (!win.isHidden && win.alpha > 0.1 && !CGRectIsEmpty(win.frame)
                && win.rootViewController) { w = win; break; }
        }
#pragma clang diagnostic pop
        if (!w) return;
        UILabel *l = [[UILabel alloc] initWithFrame:w.bounds];
        l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = [UIColor whiteColor];
        l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        l.font = [UIFont boldSystemFontOfSize:26];
        l.layer.cornerRadius = 18;
        l.frame = CGRectInset(w.bounds, w.bounds.size.width * 0.2, 0);
        l.center = CGPointMake(CGRectGetMidX(w.bounds), CGRectGetMidY(w.bounds));
        l.text = msg;
        [w addSubview:l];
        l.alpha = 0;
        [UIView animateWithDuration:0.18 animations:^{ l.alpha = 1; } completion:^(BOOL f) {
            [UIView animateWithDuration:0.5 delay:0.7 options:0
                              animations:^{ l.alpha = 0; }
                              completion:^(BOOL f2) { [l removeFromSuperview]; }];
        }];
    });
}

static NSString *PSModeName(PSSourceMode m) {
    switch (m) {
        case PSSourceModeLive:      return @"📷 Pocuoscam: CAMERA";
        case PSSourceModeVideoFile: return @"🎬 Pocuoscam: VIDEO";
        case PSSourceModeStream:    return @"🎥 Pocuoscam: OBS AO VIVO";
    }
    return @"🐷";
}

// ---------------------------------------------------------------------------
// Janela flutuante: colar/confirmar a URL do stream (estilo LordVCAM)
// ---------------------------------------------------------------------------
@interface PSPanel : NSObject
+ (void)show;
@end

@implementation PSPanel

static UIView *ps_panel = nil;
static UITextField *ps_field = nil;

+ (UIWindow *)topWindow {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *win in UIApplication.sharedApplication.windows) {
        if (!win.isHidden && win.alpha > 0.1 && !CGRectIsEmpty(win.frame)
            && win.rootViewController) { continue; } // procura a de cima
    }
    UIWindow *best = nil;
    for (UIWindow *win in UIApplication.sharedApplication.windows) {
        if (win.isHidden || win.alpha <= 0.1 || CGRectIsEmpty(win.frame)) continue;
        if (!best || win.windowLevel >= best.windowLevel) best = win;
    }
#pragma clang diagnostic pop
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return best ?: [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
}

+ (void)dismiss {
    [ps_panel.superview removeFromSuperview];
    ps_panel = nil; ps_field = nil;
}

+ (void)connect:(UIButton *)btn {
    NSString *url = [ps_field.text stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [ps_field resignFirstResponder];
    if (url.length > 4) {
        [PSVideoSource shared].sourceURL = url;
        [[PSVideoSource shared] setMode:PSSourceModeStream];
        PSFlash(@"🎥 Pocuoscam conectado!");
    }
    [self dismiss];
}

+ (void)fechar:(UIButton *)btn {
    [ps_field resignFirstResponder];
    [self dismiss];
}

+ (void)show {
    static NSTimeInterval lastShow = 0;
    if (ps_panel) return; // ja ta na tela
    NSTimeInterval now = CACurrentMediaTime();
    if (now - lastShow < 1.5) return; // anti-duplo-disparo (hook + notificacao)
    lastShow = now;
    if (ps_panel) { [self dismiss]; }
    UIWindow *w = [self topWindow];
    if (!w) {
        // nenhum window do app: cria a nossa propria (flutua sobre tudo)
        static UIWindow *fallback = nil;
        if (!fallback) {
            fallback = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
            fallback.windowLevel = (UIWindowLevel)UIWindowLevelAlert + 1;
            UIViewController *vc = [UIViewController new];
            vc.view.backgroundColor = [UIColor clearColor];
            vc.view.userInteractionEnabled = YES;
            fallback.rootViewController = vc;
            fallback.backgroundColor = [UIColor clearColor];
        }
        fallback.hidden = NO;
        w = fallback;
    }

    CGFloat cw = 300, ch = 150;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake((CGRectGetMidX(w.bounds) - cw / 2),
                                                             (CGRectGetMidY(w.bounds) - ch / 2), cw, ch)];
    card.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.92];
    card.layer.cornerRadius = 18;
    card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                            UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, cw - 32, 22)];
    title.text = @"🐷 Pocuoscam — conectar stream";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:15];
    [card addSubview:title];

    UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(16, 44, cw - 32, 36)];
    tf.text = [PSVideoSource shared].sourceURL ?: @"rtmp://10.188.0.90:1935/live";
    tf.placeholder = @"rtmp:// ou http:// (HLS)...";
    tf.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    tf.textColor = [UIColor whiteColor];
    tf.tintColor = [UIColor whiteColor];
    tf.keyboardAppearance = UIKeyboardAppearanceDark;
    tf.font = [UIFont systemFontOfSize:13];
    tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.returnKeyType = UIReturnKeyDone;
    [card addSubview:tf];
    ps_field = tf;

    UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
    ok.frame = CGRectMake(cw / 2 - 70, 92, 140, 40);
    ok.backgroundColor = [UIColor systemBlueColor];
    ok.layer.cornerRadius = 12;
    [ok setTitle:@"CONECTAR 🎥" forState:UIControlStateNormal];
    [ok setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    ok.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [ok addTarget:self action:@selector(connect:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:ok];

    // botaozinho de fechar no cantinho
    UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
    x.frame = CGRectMake(cw - 42, 6, 36, 36);
    [x setTitle:@"✕" forState:UIControlStateNormal];
    [x setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
    x.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [x addTarget:self action:@selector(fechar:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:x];

    card.transform = CGAffineTransformMakeScale(0.7, 0.7);
    [w addSubview:card];
    ps_panel = card;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.22 animations:^{ card.transform = CGAffineTransformIdentity; }];
        [tf becomeFirstResponder];
    });
}

@end

%group PocuoscamAll

// Ponto de injeção: todo app que configurar delegate de video ganha o proxy.
%hook AVCaptureVideoDataOutput

- (void)setSampleBufferDelegate:(id <AVCaptureVideoDataOutputSampleBufferDelegate>)delegate
                          queue:(NSOperationQueue *)queue {
    id finalDelegate = delegate;
    if (delegate && ![delegate isKindOfClass:[PSDelegateProxy class]]) {
        PSDelegateProxy *proxy = [[PSDelegateProxy alloc] initWithInner:delegate];
        // o delegate interno guarda fraco: nos penduramos FORTE no proprio output
        objc_setAssociatedObject(self, "PSProxy", proxy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        finalDelegate = proxy;
    }
    %orig(finalDelegate, queue);
}

%end

// Volume ↓ e depois Volume ↑ (em 1.2s) = abre a janela flutuante 🔽🔼
// (os botoes fisicos chegam nos metodos volumeDown:/volumeUp: do UIApplication)
static int ps_volSeq = 0;
static NSTimeInterval ps_volLast = 0;

%hook UIApplication

- (void)motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    if (motion == UIEventSubtypeMotionShake) {
        [[PSVideoSource shared] cycleMode];
        PSFlash(PSModeName([PSVideoSource shared].mode));
        return; // engole o shake no Pocuoscam
    }
    %orig;
}

- (void)volumeDown:(UISlider *)slider {
    ps_volSeq = 1;
    ps_volLast = CACurrentMediaTime();
    %orig;
}

- (void)volumeUp:(UISlider *)slider {
    if (ps_volSeq == 1 && CACurrentMediaTime() - ps_volLast < 1.2) {
        ps_volSeq = 0;
        [PSPanel show];
        return; // engole o 2o clique pra nao subir o volume
    }
    ps_volSeq = 0;
    %orig;
}

%end

// Plano C: no SpringBoard os botoes fisicos passam pelo SBLockScreenManager
// e esse caminho abre o painel JA NA TELA INICIAL, sem precisar de app 🏠
%hook SBLockScreenManager

- (void)handleVolumeDownButtonPress {
    ps_volSeq = 1;
    ps_volLast = CACurrentMediaTime();
    %orig;
}

- (void)handleVolumeUpButtonPress {
    if (ps_volSeq == 1 && CACurrentMediaTime() - ps_volLast < 1.2) {
        ps_volSeq = 0;
        [PSPanel show];
        return;
    }
    ps_volSeq = 0;
    %orig;
}

%end

%end // group

%ctor {
    NSLog(@"🐷 POCUOSCAM ctor v0.5.3 em %@", NSBundle.mainBundle.bundleIdentifier);
    [PSVideoSource shared];

    // PROVA DE INJECAO: se esse arquivo aparecer, o dylib ta vivo
    NSString *bootMsg = [NSString stringWithFormat:@"pocuoscam vivo em %@", [NSProcessInfo processInfo].processName];
    [bootMsg writeToFile:@"/var/tmp/pocuoscam.boot" atomically:YES encoding:NSUTF8StringEncoding error:nil];

    BOOL isSB = [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        PSFlash(@"🐷 Pocuoscam vivo!"); // prova visual
        if (isSB) [PSPanel show];
    });
    if (isSB) {
        // tecla extra: tenta de novo em 6s e 12s caso a primeira falhe
        for (int i = 1; i <= 2; i++) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((2 + 5 * i) * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ [PSPanel show]; });
        }
    }

    // Plano B do gesto: a notificacao de volume do sistema pega os botoes
    // fisicos mesmo quando o hook volumeUp:/volumeDown: nao dispara.
    [[NSNotificationCenter defaultCenter]
        addObserverForName:@"AVSystemController_SystemVolumeDidChangeNotification"
                    object:nil queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
            static float lastVol = -1;
            static int seq = 0;
            static NSTimeInterval t = 0;
            float v;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            v = MPMusicPlayerController.systemMusicPlayer.volume;
#pragma clang diagnostic pop
            if (lastVol < 0) { lastVol = v; return; }
            double d = v - lastVol;
            lastVol = v;
            if (fabs(d) < 0.01) return;
            if (d < 0) { seq = 1; t = CACurrentMediaTime(); }
            else if (seq == 1 && CACurrentMediaTime() - t < 1.5) {
                seq = 0;
                [PSPanel show];
            }
        }];

    %init(PocuoscamAll);
}