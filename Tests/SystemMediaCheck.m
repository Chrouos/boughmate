#import "../Sources/SystemMedia/SystemMedia.m"
#include <assert.h>
#include <unistd.h>

@interface SystemPlayback (TestAccess)
- (void)publish:(NSDictionary *)metadata;
@end

int main(void) {
    @autoreleasepool {
        int output[2];
        assert(pipe(output) == 0);
        int original = dup(STDOUT_FILENO);
        assert(original >= 0 && dup2(output[1], STDOUT_FILENO) >= 0);
        close(output[1]);

        SystemPlayback *playback = [SystemPlayback new];
        NSMutableDictionary *sample = [@{
            @"kMRMediaRemoteNowPlayingInfoTitle": @"Example",
            @"kMRMediaRemoteNowPlayingInfoArtist": @"Artist",
            @"kMRMediaRemoteNowPlayingInfoDuration": @60,
            @"kMRMediaRemoteNowPlayingInfoElapsedTime": @24,
            @"kMRMediaRemoteNowPlayingInfoPlaybackRate": @1,
            @"kMRMediaRemoteNowPlayingInfoArtworkData": [@"cover" dataUsingEncoding:NSUTF8StringEncoding],
        } mutableCopy];
        [playback publish:sample];
        [playback publish:sample];
        sample[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] = @0;
        [playback publish:sample];
        [playback publish:@{}];
        assert(dup2(original, STDOUT_FILENO) >= 0);
        close(original);

        NSFileHandle *reader = [[NSFileHandle alloc] initWithFileDescriptor:output[0] closeOnDealloc:YES];
        NSString *stream = [[NSString alloc] initWithData:reader.readDataToEndOfFile encoding:NSUTF8StringEncoding];
        NSMutableArray<NSDictionary *> *packets = [NSMutableArray array];
        for (NSString *line in [stream componentsSeparatedByString:@"\n"]) {
            if (!line.length) continue;
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            NSDictionary *packet = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            assert([packet isKindOfClass:NSDictionary.class]);
            [packets addObject:packet];
        }
        assert(packets.count == 4);
        assert([packets[0][@"state"] isEqual:@"connected"]);
        assert([packets[1][@"title"] isEqual:@"Example"] && [packets[1][@"elapsed"] isEqual:@24]);
        assert(CFGetTypeID((__bridge CFTypeRef)packets[1][@"playing"]) == CFBooleanGetTypeID());
        assert([packets[1][@"playing"] boolValue] && [packets[1][@"artwork"] isEqual:@"Y292ZXI="]);
        assert(CFGetTypeID((__bridge CFTypeRef)packets[2][@"playing"]) == CFBooleanGetTypeID());
        assert(![packets[2][@"playing"] boolValue] && packets[2][@"artwork"] == nil);
        assert([packets[3][@"state"] isEqual:@"waitingForPlayback"]);
        puts("PASS native media packet types, deduplication, artwork, and stop state");
    }
}
