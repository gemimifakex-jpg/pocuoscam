#import "FCSources.h"

@interface FCVideoSource ()
@property (nonatomic, strong) AVPlayer *player;        // video arquivo OU HLS
@property (nonatomic, strong) AVPlayerItemVideoOutput *videoOut;
@end

@implementation FCVideoSource

+ (instancetype)shared {
    static FCVideoSource *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[FCVideoSource alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _mode = FCBridgeSourceModeLive;
        _mirror = NO;
        // preferencias persistidas (defaults do bundle do tweak)
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        [_d registerDefaults:@{ @"fcMode": @(FCBridgeSourceModeLive),
                                @"fcMirror": @NO }];
        _mode = (FCBridgeSourceMode)[(NSNumber *)[_d objectForKey:@"fcMode"] integerValue];
        _mirror = [(NSNumber *)[_d objectForKey:@"fcMirror"] boolValue];
    }
    return self;
}

- (void)setMode:(FCBridgeSourceMode)mode {
    _mode = mode;
    [[NSUserDefaults standardUserDefaults] setObject:@(mode) forKey:@"fcMode"];
    [self rebuildPlayer];
}

- (void)setSourceURL:(NSString *)url {
    _sourceURL = [url copy];
    [[NSUserDefaults standardUserDefaults] setObject:url forKey:@"fcSourceURL"];
    [self rebuildPlayer];
}

- (void)setMirror:(BOOL)m {
    _mirror = m;
    [[NSUserDefaults standardUserDefaults] setObject:@(m) forKey:@"fcMirror"];
}

- (void)cycleMode {
    self.mode = (FCBridgeSourceMode)((_mode + 1) % 3);
}

- (void)rebuildPlayer {
    [self.player pause];
    self.player = nil;
    self.videoOut = nil;
    if (_mode == FCBridgeSourceModeLive || _sourceURL.length == 0) return;

    NSURL *url = [NSURL fileURLWithPath:_sourceURL];
    if (![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
        url = [NSURL URLWithString:_sourceURL]; // http(s) HLS do OBS
    }
    if (!url) return;

    self.videoOut = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)
    }];
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    [item addOutput:self.videoOut];
    item.loopNumberOfTimes = 999999; // loop infinito (self eterna)
    self.player = [AVPlayer playerWithPlayerItem:item];
    [self.player play];
}

- (CMSampleBufferRef)currentSampleBufferForSize:(CGSize)size connectionIsFront:(BOOL)front {
    if (_mode == FCBridgeSourceModeLive || !self.player) return NULL;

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