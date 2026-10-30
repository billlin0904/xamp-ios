#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Objective-C++ boundary: no C++ exceptions or owning pointers cross into Swift.
@interface XAMPCore : NSObject
+ (nullable NSDictionary<NSString*, id>*)metadataAtURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(metadata(at:));
+ (nullable NSData*)artworkAtURL:(NSURL*)url NS_SWIFT_NAME(artwork(at:));
+ (double)validateURL:(NSURL*)url error:(NSError**)error __attribute__((swift_error(nonnull_error))) NS_SWIFT_NAME(validate(url:));
@end

/// Chunked decoding for waveform analysis; never called on the render thread.
@interface XAMPCoreDecoder : NSObject
@property(nonatomic, readonly) double duration;
- (BOOL)loadURL:(NSURL*)url sampleRate:(double)rate error:(NSError**)error NS_SWIFT_NAME(load(url:sampleRate:));
- (nullable NSData*)readFrames:(uint32_t)frames error:(NSError**)error NS_SWIFT_NAME(read(frames:));
- (BOOL)seekTo:(double)seconds error:(NSError**)error NS_SWIFT_NAME(seek(to:));
@end

@interface XAMPCorePlayer : NSObject
@property(nonatomic, readonly) double duration;
@property(nonatomic, readonly) double position;
@property(nonatomic, readonly) BOOL isPlaying;
@property(nonatomic, readonly) BOOL isFinished;
@property(nonatomic, readonly) BOOL hasError;
- (BOOL)loadURL:(NSURL*)url outputSampleRate:(double)rate error:(NSError**)error NS_SWIFT_NAME(load(url:sampleRate:));
- (BOOL)playWithError:(NSError**)error NS_SWIFT_NAME(play());
- (BOOL)seekTo:(double)seconds error:(NSError**)error NS_SWIFT_NAME(seek(to:));
- (void)pause;
- (void)stop;
@end
NS_ASSUME_NONNULL_END
