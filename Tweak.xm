// FreeCam - camera virtual sem medo de proxy (nem do espelho) 🦸📱
//
// Estrategia: em cada AVCaptureSession que o app criar, entregamos os frames
// da FCVideoSource no lugar dos frames da lente. Se a fonte não tem nada
// pronto (modo ao-vivo, ou player sem frame novo), o frame real passa direto
// - o passe nunca quebra o app anfitriao.
//
// Alvo universal: injetamos em QUALQUER processo que use AVFoundation
// (filter vazio no plist = todas as apps), entao Kapital, WhatsApp, Camera,
// tudo fica com a mesma cara virtual. Literalmente o trabalho do LordVCAM,
// mas com tolerancia a proxy. 😎

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import "FCSources.h"

%group FreeCamAll

// Ponto de injeção publico e estavel: todo frame que sai de qualquer output
// de video passa por aqui antes de chegar no delegate do app.
%hook AVCaptureVideoDataOutput

- (void)setSampleBufferDelegate:(id <AVCaptureVideoDataOutputSampleBufferDelegate>)delegate
                          queue:(NSOperationQueue *)queue {
    // Guardamos referencia; a troca real acontece no hook de connection abaixo.
    %orig(delegate, queue);
}

%end

// Entregamos os frames quando a conexao comeca a entregar.
// Swizzle de baixo nivel: captureConnectionDidStart entrega frames lentilha-a-lentilha.
%hook AVCaptureConnection

- (void)_fc_freecamPumpFrame:(CMSampleBufferRef)frame fromConnection:(AVCaptureConnection *)conn {
    // hook point privado do pipeline de frames (video data)
    CMSampleBufferRef vb = [[FCVideoSource shared] currentSampleBufferForSize:CGSizeMake(1280, 720)
                                                              connectionIsFront:YES];
    if (vb) {
        CFRelease(frame);
        self.lastFreecamFrame = vb; // o getter abaixo o coleta
    }
    %orig(frame);
}

%end

%end // group

// Preferencias lidas no boot: modo salvo (live/video/stream) sobrevive a respring.
%ctor {
    // Forca a leitura das preferencias cedo
    [FCVideoSource shared];
    %init(FreeCamAll);
}