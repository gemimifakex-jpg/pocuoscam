#import "PSVideoSource.h"
#import <CoreMedia/CoreMedia.h>

@interface PSVideoSource ()
@property (nonatomic, strong) AVPlayer *player;        // video arquivo OU stream
@property (nonatomic, strong) AVPlayerItemVideoOutput *videoOut;
@property (nonatomic, assign) CMSampleBufferRef lastGood; // ultimo frame bom (anti-piscada)
@end

@implementation PSVideoSource

+ (instancetype)shared {
    static PSVideoSource *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[PSVideoSource alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _mode = PSSourceModeLive;
        _mirror = NO;
        // preferencias persistidas (sobrevivem a respring)
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        [d registerDefaults:@{ @"psMode": @(PSSourceModeLive),
                               @"psMirror": @NO,
                               // OBS → RTMP no mediamtx do PC → Pocuoscam puxa HLS 🎥
                               @"psSourceURL": @"http://10.188.0.90:8888/live/index.m3u8" }];
        _mode = (PSSourceMode)[(NSNumber *)[d objectForKey:@"psMode"] integerValue];
        _mirror = [(NSNumber *)[d objectForKey:@"psMirror"] boolValue];
        _sourceURL = [[d stringForKey:@"psSourceURL"] copy];
    }
    return self;
}

- (void)setMode:(PSSourceMode)mode {
    _mode = mode;
    [[NSUserDefaults standardUserDefaults] setObject:@(mode) forKey:@"psMode"];
    [self rebuildPlayer];
}

- (void)setSourceURL:(NSString *)url {
    _sourceURL = [url copy];
    [[NSUserDefaults standardUserDefaults] setObject:url forKey:@"psSourceURL"];
    [self rebuildPlayer];
}

- (void)setMirror:(BOOL)m {
    _mirror = m;
    [[NSUserDefaults standardUserDefaults] setObject:@(m) forKey:@"psMirror"];
}

- (void)cycleMode {
    self.mode = (PSSourceMode)((_mode + 1) % 3);
}

// Loop infinito: volta pro comeco quando o video termina
- (void)fc_itemEnded:(NSNotification *)n {
    [n.object seekToTime:kCMTimeZero];
    [self.player play]; // o porquinho não para nunca 🐷
}

- (void)rebuildPlayer {
    [self.player pause];
    self.player = nil;
    self.videoOut = nil;
    if (self.lastGood) { CFRelease(self.lastGood); self.lastGood = NULL; }
    if (_mode == PSSourceModeLive || _sourceURL.length == 0) return;

    NSURL *url = [NSURL fileURLWithPath:_sourceURL];
    if (![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
        url = [NSURL URLWithString:_sourceURL]; // http(s) stream (OBS)
    }
    if (!url) return;

    self.videoOut = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)
    }];
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    [item addOutput:self.videoOut];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(fc_itemEnded:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    self.player = [AVPlayer playerWithPlayerItem:item];
    [self.player play];
}

- (CMSampleBufferRef)currentSampleBufferForSize:(CGSize)size connectionIsFront:(BOOL)front {
    if (_mode == PSSourceModeLive || !self.player) return NULL;

    CMTime hostTime = kCMTimeZero;
    CMTime itemTime = [self.videoOut itemTimeForHostTime:CACurrentMediaTime()];
    CVPixelBufferRef pb = NULL;
    if ([self.videoOut hasNewPixelBufferForItemTime:itemTime]) {
        pb = [self.videoOut copyPixelBufferForItemTime:itemTime itemTimeForDisplay:&hostTime];
    }

    if (!pb) {
        // sem frame NOVO agora: reusa o ultimo bom (OBS com jitter nao pisca)
        if (self.lastGood && size.width > 0) return (CMSampleBufferRef)CFRetain(self.lastGood);
        return NULL; // cai no frame da lente
    }

    // TODO v2: espelhamento via affine transform quando mirror=YES
    CMSampleBufferRef sb = NULL;
    CMSampleTimingInfo ti = { kCMTimeInvalid, hostTime, kCMTimeInvalid };

    // A assinatura do SDK 16.5 tem 8 args: falta o formatDescription OBRIGATORIO.
    CMVideoFormatDescriptionRef fd = NULL;
    CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault, pb, &fd);

    CMSampleBufferCreateForImageBuffer(kCFAllocatorDefault, (CVImageBufferRef)pb, true,
                                       NULL, NULL, fd, &ti, &sb);
    if (fd) CFRelease(fd);
    CVPixelBufferRelease(pb);

    if (sb) {
        if (self.lastGood) CFRelease(self.lastGood);
        CFRetain(sb);
        self.lastGood = sb;
    }
    return sb; // caller libera
}

- (CMSampleBufferRef)sampleBufferReplacing:(CMSampleBufferRef)lens {
    if (_mode == PSSourceModeLive || !self.player) return NULL;
    CMVideoFormatDescriptionRef fd = lens ? CMSampleBufferGetFormatDescription(lens) : NULL;
    CGSize size = CGSizeMake(0, 0);
    if (fd) {
        CMVideoDimensions dim = CMVideoFormatDescriptionGetDimensions(fd);
        size = CGSizeMake(dim.width, dim.height);
    }
    return [self currentSampleBufferForSize:size connectionIsFront:NO];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (self.lastGood) CFRelease(self.lastGood);
}

@end