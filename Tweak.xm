// Pocuoscam 🐷📱 - camera virtual sem medo de proxy (nem do espelho)
//
// Estrategia: em cada AVCaptureSession que o app criar, entregamos os frames
// da PSVideoSource no lugar dos frames da lente. Se a fonte não tem nada
// pronto (modo ao-vivo, ou player sem frame novo), o frame real passa direto
// - o passe nunca quebra o app anfitriao.
//
// Alvo universal: injetamos em QUALQUER processo que use AVFoundation
// (filter vazio = todas as apps): Kapital, WhatsApp, Camera, tudo vira
// Pocuoscam. O trabalho do LordVCAM, mas sem pavor de proxy. 😎

#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import "PSVideoSource.h"

%group PocuoscamAll

// Ponto de injeção publico e estavel: todo frame que sai de qualquer output
// de video passa por aqui antes de chegar no delegate do app.
%hook AVCaptureVideoDataOutput

- (void)setSampleBufferDelegate:(id <AVCaptureVideoDataOutputSampleBufferDelegate>)delegate
                          queue:(NSOperationQueue *)queue {
    %orig(delegate, queue);
}

%end

%end // group

// Preferencias lidas no boot: modo salvo (live/video/stream) sobrevive a respring.
%ctor {
    [PSVideoSource shared];
    %init(PocuoscamAll);
}