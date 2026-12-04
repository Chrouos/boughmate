#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <math.h>

typedef void (*SnapshotReader)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*NotificationRegistrar)(dispatch_queue_t);
typedef Boolean (*TransportSender)(int, NSDictionary *);
typedef void (*PositionSetter)(double);

static NSString *const mediaKeyPrefix = @"kMRMediaRemoteNowPlayingInfo";

static id field(NSDictionary *metadata, NSString *name, Class type) {
    id value = metadata[[mediaKeyPrefix stringByAppendingString:name]];
    return [value isKindOfClass:type] ? value : nil;
}

static void sendMessage(NSDictionary *message) {
    NSData *payload = [NSJSONSerialization dataWithJSONObject:message options:0 error:NULL];
    if (!payload) return;
    fwrite(payload.bytes, 1, payload.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

@interface SystemPlayback : NSObject
@property(nonatomic) SnapshotReader readSnapshot;
@property(nonatomic) TransportSender sendTransport;
@property(nonatomic) PositionSetter setPosition;
@property(nonatomic, strong) dispatch_queue_t queue;
@property(nonatomic, strong) dispatch_source_t timer;
@property(nonatomic, strong) NSMutableData *input;
@property(nonatomic, copy) NSData *lastSnapshot;
@property(nonatomic, copy) NSString *lastArtwork;
@property(nonatomic, copy) NSString *connectionState;
@property(nonatomic) NSUInteger requestNumber;
@property(nonatomic) BOOL readingSnapshot;
@property(nonatomic) BOOL hasTrack;
- (void)start;
@end

@implementation SystemPlayback

- (void)start {
    self.queue = dispatch_queue_create("app.boughmate.system-media", DISPATCH_QUEUE_SERIAL);
    self.input = [NSMutableData data];
    __weak SystemPlayback *weakSelf = self;
    NSFileHandle.fileHandleWithStandardInput.readabilityHandler = ^(NSFileHandle *handle) {
        NSData *bytes = handle.availableData;
        if (bytes.length == 0) exit(0);
        SystemPlayback *playback = weakSelf;
        if (playback) dispatch_async(playback.queue, ^{ [playback acceptInput:bytes]; });
    };

    self.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, self.queue);
    dispatch_source_set_timer(self.timer, DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC, NSEC_PER_MSEC * 150);
    dispatch_source_set_event_handler(self.timer, ^{ [weakSelf refresh]; });
    dispatch_resume(self.timer);
}

- (void)refresh {
    if (self.readingSnapshot) return;
    self.readingSnapshot = YES;
    NSUInteger request = ++self.requestNumber;
    self.readSnapshot(self.queue, ^(NSDictionary *metadata) {
        if (!self.readingSnapshot || self.requestNumber != request) return;
        self.readingSnapshot = NO;
        [self publish:metadata ?: @{}];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1800 * NSEC_PER_MSEC), self.queue, ^{
        if (self.readingSnapshot && self.requestNumber == request) {
            self.readingSnapshot = NO;
            [self reportConnection:@"timedOut"];
        }
    });
}

- (void)reportConnection:(NSString *)state {
    if ([self.connectionState isEqualToString:state]) return;
    self.connectionState = state;
    sendMessage(@{@"type": @"connection", @"state": state});
}

- (void)publish:(NSDictionary *)metadata {
    NSString *title = field(metadata, @"Title", NSString.class);
    NSNumber *duration = field(metadata, @"Duration", NSNumber.class);
    NSNumber *elapsed = field(metadata, @"ElapsedTime", NSNumber.class);
    self.hasTrack = title.length && duration && elapsed && isfinite(duration.doubleValue)
        && duration.doubleValue > 0 && isfinite(elapsed.doubleValue) && elapsed.doubleValue >= 0;
    BOOL recovered = ![self.connectionState isEqualToString:@"connected"];
    [self reportConnection:self.hasTrack ? @"connected" : @"waitingForPlayback"];
    if (!self.hasTrack) {
        self.lastSnapshot = nil;
        self.lastArtwork = nil;
        return;
    }

    NSNumber *rate = field(metadata, @"PlaybackRate", NSNumber.class);
    NSDate *timestamp = field(metadata, @"Timestamp", NSDate.class);
    double validRate = isfinite(rate.doubleValue) ? MAX(0, rate.doubleValue) : 0;
    NSMutableDictionary *packet = [@{
        @"type": @"nowPlaying", @"title": title, @"duration": duration, @"elapsed": elapsed,
        @"playing": validRate > 0 ? @YES : @NO, @"rate": @(validRate),
    } mutableCopy];
    NSString *artist = field(metadata, @"Artist", NSString.class);
    if (artist.length) packet[@"artist"] = artist;
    if (timestamp && isfinite(timestamp.timeIntervalSince1970)) {
        packet[@"timestamp"] = @(timestamp.timeIntervalSince1970);
    }

    NSData *artwork = field(metadata, @"ArtworkData", NSData.class);
    NSString *artworkID = field(metadata, @"ArtworkIdentifier", NSString.class);
    NSString *artworkKey = nil;
    if (artwork.length && artwork.length <= 4 * 1024 * 1024) {
        artworkKey = artworkID.length ? artworkID
            : [NSString stringWithFormat:@"%lu:%lu", (unsigned long)artwork.length, (unsigned long)artwork.hash];
        packet[@"artworkKey"] = artworkKey;
    }

    NSData *signature = [NSJSONSerialization dataWithJSONObject:packet options:NSJSONWritingSortedKeys error:NULL];
    if (!recovered && [signature isEqualToData:self.lastSnapshot]) return;
    self.lastSnapshot = signature;
    if (artworkKey && (recovered || ![artworkKey isEqualToString:self.lastArtwork])) {
        packet[@"artwork"] = [artwork base64EncodedStringWithOptions:0];
    }
    self.lastArtwork = artworkKey;
    sendMessage(packet);
}

- (void)acceptInput:(NSData *)bytes {
    [self.input appendData:bytes];
    if (self.input.length > 4096) {
        self.input.length = 0;
        return;
    }
    const uint8_t newline = '\n';
    NSData *delimiter = [NSData dataWithBytes:&newline length:1];
    while (self.input.length) {
        NSRange range = [self.input rangeOfData:delimiter options:0 range:NSMakeRange(0, self.input.length)];
        if (range.location == NSNotFound) return;
        NSData *line = [self.input subdataWithRange:NSMakeRange(0, range.location)];
        [self.input replaceBytesInRange:NSMakeRange(0, NSMaxRange(range)) withBytes:NULL length:0];
        NSString *command = [[NSString alloc] initWithData:line encoding:NSUTF8StringEncoding];
        if (command) [self handleCommand:command];
    }
}

- (void)handleCommand:(NSString *)command {
    if (!self.hasTrack) return;
    NSDictionary<NSString *, NSNumber *> *transport = @{@"toggle": @2, @"next": @4, @"previous": @5};
    NSNumber *operation = transport[command];
    if (operation && self.sendTransport) {
        self.sendTransport(operation.intValue, nil);
    } else if ([command hasPrefix:@"seek "] && self.setPosition) {
        NSScanner *scanner = [NSScanner scannerWithString:[command substringFromIndex:5]];
        scanner.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        double seconds;
        if (![scanner scanDouble:&seconds] || !scanner.isAtEnd || !isfinite(seconds) || seconds < 0) return;
        self.setPosition(seconds);
    } else {
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 200 * NSEC_PER_MSEC), self.queue, ^{ [self refresh]; });
}
@end

__attribute__((visibility("default")))
void boughmate_media_run(void *interpreter, void *call) {
    (void)interpreter;
    (void)call;
    @autoreleasepool {
        void *framework = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LOCAL | RTLD_NOW);
        SnapshotReader read = framework ? dlsym(framework, "MRMediaRemoteGetNowPlayingInfo") : NULL;
        if (!read) {
            sendMessage(@{@"type": @"connection", @"state": @"helperUnavailable"});
            return;
        }

        SystemPlayback *playback = [SystemPlayback new];
        playback.readSnapshot = read;
        playback.sendTransport = dlsym(framework, "MRMediaRemoteSendCommand");
        playback.setPosition = dlsym(framework, "MRMediaRemoteSetElapsedTime");
        [playback start];

        NotificationRegistrar registerNotifications = dlsym(framework, "MRMediaRemoteRegisterForNowPlayingNotifications");
        if (registerNotifications) registerNotifications(playback.queue);
        for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                                 @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                                 @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *event) {
                (void)event;
                dispatch_async(playback.queue, ^{ [playback refresh]; });
            }];
        }
        CFRunLoopRun();
        dispatch_source_cancel(playback.timer);
        NSFileHandle.fileHandleWithStandardInput.readabilityHandler = nil;
    }
}
