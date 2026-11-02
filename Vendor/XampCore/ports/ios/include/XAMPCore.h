#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface XAMPFuriganaSegment : NSObject
@property(nonatomic, readonly) NSString* text;
@property(nonatomic, readonly) NSString* reading;
@end
/// Source-built MeCab/IPADIC; invoke from a serial actor, never the audio thread.
@interface XAMPFurigana : NSObject
- (nullable instancetype)initWithDictionaryURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(init(dictionaryURL:));
- (nullable NSArray<XAMPFuriganaSegment*>*)convert:(NSString*)text error:(NSError**)error NS_SWIFT_NAME(convert(_:));
@end

/// Source-built OpenCC with bundle-local dictionaries; use from a serial actor.
@interface XAMPOpenCC : NSObject
- (nullable instancetype)initWithConfigURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(init(configURL:));
- (nullable NSString*)convert:(NSString*)text error:(NSError**)error NS_SWIFT_NAME(convert(_:));
@end

/// Stable bridge settings: Apple=0, SoXR=1, r8brain=2, libsamplerate=3.
@interface XAMPResamplerOptions : NSObject
@property(nonatomic) NSInteger engine;
@property(nonatomic) NSInteger quality; // 0 fast, 1 balanced, 2 best.
@property(nonatomic) BOOL minimumPhase; // SoXR only.
@end

/// Objective-C++ boundary: no C++ exceptions or owning pointers cross into Swift.
@interface XAMPCore : NSObject
+ (nullable NSDictionary<NSString*, id>*)metadataAtURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(metadata(at:));
/// Negotiates the current wired 176.4k stereo integer client without starting audio.
/// Success does NOT establish DAC DoP decoding capability or bit integrity.
+ (BOOL)validateDoPClientFormatWithError:(NSError**)error NS_SWIFT_NAME(validateDoPClientFormat());
+ (BOOL)validateDoPClientFormatAtSampleRate:(double)rate error:(NSError**)error NS_SWIFT_NAME(validateDoPClientFormat(sampleRate:));
+ (nullable NSDictionary<NSString*, NSNumber*>*)dsdFormatForSampleRate:(double)rate direct128:(BOOL)direct error:(NSError**)error NS_SWIFT_NAME(dsdFormat(sampleRate:direct128:));
+ (nullable NSDictionary<NSString*, NSNumber*>*)dsdFormatAtURL:(NSURL*)url direct128:(BOOL)direct error:(NSError**)error NS_SWIFT_NAME(dsdFormat(at:direct128:));
+ (nullable NSData*)artworkAtURL:(NSURL*)url NS_SWIFT_NAME(artwork(at:));
+ (double)validateURL:(NSURL*)url error:(NSError**)error __attribute__((swift_error(nonnull_error))) NS_SWIFT_NAME(validate(url:));
@end

/// Chunked decoding for waveform analysis; never called on the render thread.
@interface XAMPCoreDecoder : NSObject
@property(nonatomic, readonly) double duration;
- (BOOL)loadURL:(NSURL*)url sampleRate:(double)rate error:(NSError**)error NS_SWIFT_NAME(load(url:sampleRate:));
- (BOOL)loadURL:(NSURL*)url sampleRate:(double)rate resampler:(XAMPResamplerOptions*)options error:(NSError**)error NS_SWIFT_NAME(load(url:sampleRate:resampler:));
- (nullable NSData*)readFrames:(uint32_t)frames error:(NSError**)error NS_SWIFT_NAME(read(frames:));
- (BOOL)seekTo:(double)seconds error:(NSError**)error NS_SWIFT_NAME(seek(to:));
@end

/// DSD64 conversion/DoP framing without opening an audio device. Integer frames
/// are signed 24-bit left aligned in 32-bit stereo, little endian on arm64.
@interface XAMPCoreDSDDecoder : NSObject
@property(nonatomic, readonly) double duration;
@property(nonatomic, readonly) double sourceSampleRate;
@property(nonatomic, readonly) double pcmSampleRate;
@property(nonatomic, readonly) double dsdSampleRate;
@property(nonatomic, readonly) double carrierSampleRate;
@property(nonatomic, readonly) BOOL usesPCMResampling;
- (BOOL)loadDSD128URL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(loadDSD128(url:));
- (BOOL)loadURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(load(url:));
- (BOOL)loadURL:(NSURL*)url resampler:(XAMPResamplerOptions*)options error:(NSError**)error NS_SWIFT_NAME(load(url:resampler:));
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
- (BOOL)loadURL:(NSURL*)url outputSampleRate:(double)rate resampler:(XAMPResamplerOptions*)options error:(NSError**)error NS_SWIFT_NAME(load(url:sampleRate:resampler:));
- (BOOL)loadDoPURL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(loadDoP(url:));
- (BOOL)loadDoPURL:(NSURL*)url resampler:(XAMPResamplerOptions*)options error:(NSError**)error NS_SWIFT_NAME(loadDoP(url:resampler:));
- (BOOL)loadDSD128URL:(NSURL*)url error:(NSError**)error NS_SWIFT_NAME(loadDSD128(url:));
- (BOOL)playWithError:(NSError**)error NS_SWIFT_NAME(play());
- (BOOL)seekTo:(double)seconds error:(NSError**)error NS_SWIFT_NAME(seek(to:));
- (void)pause;
- (void)stop;
@end
NS_ASSUME_NONNULL_END
