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
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "PSVideoSource.h"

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

// Gesto universal: SHAKE = proxima fonte 🐷
%hook UIApplication

- (void)motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    if (motion == UIEventSubtypeMotionShake) {
        [[PSVideoSource shared] cycleMode];
        PSFlash(PSModeName([PSVideoSource shared].mode));
        return; // engole o shake no Pocuoscam
    }
    %orig;
}

%end

%end // group

%ctor {
    [PSVideoSource shared];
    %init(PocuoscamAll);
}