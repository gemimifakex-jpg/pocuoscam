#import "PSVideoSource.h"

@interface PSVideoSource ()
@property (nonatomic, strong) AVPlayer *player;        // video arquivo OU stream
@property (nonatomic, strong) AVPlayerItemVideoOutput *videoOut;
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
        [_d registerDefaults:@{ @"psMode": @(PSSourceModeLive),
                                @"psMirror": @NO }];
        _mode = (PSSourceMode)[(NSNumber *)[_d objectForKey:@"psMode"] integerValue];
        _mirror = [(NSNumber *)[_d objectForKey:@"psMirror"] boolValue];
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

- (void)rebuildPlayer {
    [self.player pause];
    self.player = nil;
    self.videoOut = nil;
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
    item.loopNumberOfTimes = 999999; // loop infinito (o porquinho não para nunca)
    self.player = [AVPlayer playerWithPlayerItem:item];
    [self.player play];
}

- (CMSampleBufferRef)currentSampleBufferForSize:(CGSize)size connectionIsFront:(BOOL)front {
    if (_mode == PSSourceModeLive || !self.player) return NULL;

    CMTime hostTime = kCMTimeZero;
    CMTime itemTime = [self.videoOut itemTimeForHostTime:CACurrentMediaTime()];
    if (![self.videoOut hasNewPixelBufferForItemTime:itemTime]) return NULL;

    CVPixelBufferRef pb = [self.videoOut copyPixelBufferForItemTime:itemTime itemTimeForDisplay:&hostTime];
    if (!pb) return NULL;

    // TODO v2: espelhamento via affine transform quando mirror=YES
    CMSampleBufferRef sb = NULL;
    CMSampleBufferCreateForImageBuffer(kCFAllocatorDefault, pb, true, NULL, NULL,
                                       self.videoOut.pixelBufferInput, hostTime, &sb);
    CVImageBufferRelease(pb);
    return sb; // caller libera
}

@end