#import <AVFoundation/AVFoundation.h>

// Fontes de video do Pocuoscam 🐷📱
// O tweak troca os frames que SAEM da lente pelos frames desta fonte.

typedef NS_ENUM(NSInteger, PSSourceMode) {
    PSSourceModeLive = 0,   // lente real (passe direto - modo LordVCAM classico)
    PSSourceModeVideoFile,  // video da galeria em loop
    PSSourceModeStream      // HLS/rede stream (ex.: OBS no PC)
};

@interface PSVideoSource : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) PSSourceMode mode;
// URL do video local (assets-library:// ou file://) ou do stream HLS
@property (nonatomic, copy) NSString *sourceURL;
// Espelhar horizontalmente? (a maldicao do espelho, agora opcional!)
@property (nonatomic, assign) BOOL mirror;

// Pede o frame atual como CMSampleBuffer pronto pra entrega.
// Se NULL, o tweak cai no fallback (frame da lente real).
- (nullable CMSampleBufferRef)currentSampleBufferForSize:(CGSize)size
                                        connectionIsFront:(BOOL)front;

// Conveniencia usada pelo pump: dado o frame da lente, devolve o frame da
// fonte com as MESMAS dimensoes (ou nil = manter o frame da lente).
- (nullable CMSampleBufferRef)sampleBufferReplacing:(CMSampleBufferRef)lens;

// Alterna modo ao toque (controle flutuante opcional)
- (void)cycleMode;

@end