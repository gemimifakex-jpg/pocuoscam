#import <AVFoundation/AVFoundation.h>

// Fontes de video do FreeCam.
// O tweak troca os frames que SAEM da lente pelos frames desta fonte.

typedef NS_ENUM(NSInteger, FCBridgeSourceMode) {
    FCBridgeSourceModeLive = 0,   // lente real (passe direto - LordVCAM modo classico)
    FCBridgeSourceModeVideoFile,  // video da galeria em loop
    FCBridgeSourceModeStream      // HLS/RTMP stream (ex.: OBS no PC)
};

@interface FCVideoSource : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) FCBridgeSourceMode mode;
// URL do video local (assets-library:// ou file://) ou do stream HLS
@property (nonatomic, copy) NSString *sourceURL;
// Espelhar horizontalmente? (a maldicao do espelho, agora opcional!)
@property (nonatomic, assign) BOOL mirror;

// Pede o frame atual como CMSampleBuffer pronto pra entrega.
// Se nil, o tweak cai no fallback (frame da lente real).
- (nullable CMSampleBufferRef)currentSampleBufferForSize:(CGSize)size
                                        connectionIsFront:(BOOL)front;

// Alterna modo ao toque (gesto/giro) - usado pelo controle flutuante opcional
- (void)cycleMode;

@end