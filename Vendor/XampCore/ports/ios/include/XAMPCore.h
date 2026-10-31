#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Objective-C++ boundary: no C++ exceptions or owning pointers cross into Swift.
@interface XAMPCore : NSObject
+ (nullable NSDictionary<NSString*, id>*)metadataAtURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(metadata(at:));
/// Negotiates the current wired 176.4k stereo integer client without starting audio.
/// Success does NOT establish DAC DoP decoding capability or bit integrity.
+ (BOOL)validateDoPClientFormatWithError:(NSError**)error NS_SWIFT_NAME(validateDoPClientFormat());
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

/// DSD64 conversion/DoP framing without opening an audio device. Integer frames
/// are signed 24-bit left aligned in 32-bit stereo, little endian on arm64.
@interface XAMPCoreDSDDecoder : NSObject
@property(nonatomic, readonly) double duration;
- (BOOL)loadURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(load(url:));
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
- (BOOL)loadDoPURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(loadDoP(url:));
- (BOOL)playWithError:(NSError**)error NS_SWIFT_NAME(play());
- (BOOL)seekTo:(double)seconds error:(NSError**)error NS_SWIFT_NAME(seek(to:));
- (void)pause;
- (void)stop;
@end
NS_ASSUME_NONNULL_END
