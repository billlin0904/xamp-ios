#import "XAMPCore.h"
#import <AVFoundation/AVFoundation.h>
#include <metadata/taglibmetareader.h>
#include <player/ios/pcmplayer.h>
#include <stream/ios/pcmfilestream.h>
#include <stream/ios/dsd64stream.h>
#include <output_device/ios/remoteiooutput.h>
#include <exception>
#include <vector>
#include <SimpleConverter.hpp>
#include <base/ios/furigana.h>

namespace {
void setError(NSError** error, const char* text) {
    if (error) *error = [NSError errorWithDomain:@"XAMPCore" code:1
        userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithUTF8String:text] ?: @"XAMP core error"}];
}
void requireDoPRoute(bool unityVolume, double expectedRate = 176400) {
    if (expectedRate != 176400 && expectedRate != 352800 && expectedRate != 384000)
        throw std::invalid_argument("Unsupported DoP carrier rate");
    AVAudioSession* session = AVAudioSession.sharedInstance;
    NSArray<AVAudioSessionPortDescription*>* outputs = session.currentRoute.outputs;
    // Some USB DACs are exposed as Headphones/LineOut. No model or UID whitelist.
    const BOOL wired = [@[AVAudioSessionPortUSBAudio, AVAudioSessionPortHeadphones, AVAudioSessionPortLineOut] containsObject:outputs.firstObject.portType ?: @""];
    if (outputs.count != 1 || !wired || session.outputNumberOfChannels != 2 ||
        session.sampleRate != expectedRate || (unityVolume && session.outputVolume != 1.0f))
        throw std::runtime_error("DoP requires wired stereo USB audio at " + std::to_string(uint32_t(expectedRate)) + " Hz and system volume 100%");
}
NSDictionary<NSString*, NSNumber*>* dsdFormatDictionary(const xamp::stream::ios::DsdStreamFormat& format) {
    return @{@"sourceRate":@(format.sourceRate), @"pcmRate":@(format.pcmRate),
        @"dsdRate":@(format.dsdRate), @"carrierRate":@(format.carrierRate),
        @"usesPCMResampling":@(format.sourceRate != format.pcmRate)};
}
xamp::stream::ios::DsdStreamFormat dsdFormatAtURL(NSURL* url, bool direct128) {
    xamp::stream::ios::PcmFileStream probe;
    probe.openNative(url.fileSystemRepresentation);
    return xamp::stream::ios::Dsd64Stream::formatForSourceRate(probe.sourceSampleRate(), direct128);
}
NSString* string(const std::wstring& value) {
    static_assert(sizeof(wchar_t) == 4);
    return [[NSString alloc] initWithBytes:value.data() length:value.size() * sizeof(wchar_t)
        encoding:NSUTF32LittleEndianStringEncoding] ?: @"";
}
}
@implementation XAMPFuriganaSegment
- (instancetype)initWithText:(NSString*)text reading:(NSString*)reading {
    if ((self = [super init])) { _text = [text copy]; _reading = [reading copy]; } return self;
}
@end
@implementation XAMPFurigana {
    std::unique_ptr<xamp::base::ios::FuriganaReader> _reader;
}
- (instancetype)initWithDictionaryURL:(NSURL*)url error:(NSError**)error {
    if ((self = [super init])) {
        try { _reader = std::make_unique<xamp::base::ios::FuriganaReader>(url.fileSystemRepresentation); }
        catch (const std::exception& e) { setError(error, e.what()); return nil; }
        catch (...) { setError(error, "Unable to load MeCab dictionary"); return nil; }
    } return self;
}
- (NSArray<XAMPFuriganaSegment*>*)convert:(NSString*)text error:(NSError**)error {
    try {
        NSData* data = [text dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
        std::wstring input(data.length / sizeof(wchar_t), L'\0');
        [data getBytes:input.data() length:data.length];
        NSMutableArray<XAMPFuriganaSegment*>* result = [NSMutableArray array];
        for (const auto& segment : _reader->convert(input))
            [result addObject:[[XAMPFuriganaSegment alloc] initWithText:string(segment.text) reading:string(segment.furigana)]];
        return result;
    } catch (const std::exception& e) { setError(error, e.what()); return nil; }
      catch (...) { setError(error, "MeCab lyric reading failed"); return nil; }
}
@end
@implementation XAMPOpenCC {
    std::unique_ptr<opencc::SimpleConverter> _converter;
}
- (instancetype)initWithConfigURL:(NSURL*)url error:(NSError**)error {
    if ((self = [super init])) {
        try {
            _converter = std::make_unique<opencc::SimpleConverter>(url.fileSystemRepresentation,
                std::vector<std::string>{url.URLByDeletingLastPathComponent.fileSystemRepresentation});
        } catch (const std::exception& e) { setError(error, e.what()); return nil; }
          catch (...) { setError(error, "Unable to load OpenCC dictionaries"); return nil; }
    }
    return self;
}
- (NSString*)convert:(NSString*)text error:(NSError**)error {
    try {
        NSData* utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
        auto converted = _converter->Convert(std::string_view(static_cast<const char*>(utf8.bytes), utf8.length));
        return [[NSString alloc] initWithBytes:converted.data() length:converted.size() encoding:NSUTF8StringEncoding];
    } catch (const std::exception& e) { setError(error, e.what()); return nil; }
      catch (...) { setError(error, "OpenCC conversion failed"); return nil; }
}
@end
@implementation XAMPResamplerOptions
- (instancetype)init { if ((self = [super init])) { _engine = 0; _quality = 2; _minimumPhase = NO; } return self; }
@end
static xamp::stream::ios::ResamplerSettings resampling(XAMPResamplerOptions* options) {
    if (options.engine < 0 || options.engine > 3 || options.quality < 0 || options.quality > 2)
        throw std::invalid_argument("Invalid resampler options");
    return {static_cast<xamp::stream::ios::ResamplerEngine>(options.engine), int(options.quality), bool(options.minimumPhase)};
}

@implementation XAMPCore
+ (NSDictionary<NSString*, id>*)metadataAtURL:(NSURL*)url error:(NSError**)error {
    try {
        xamp::metadata::TaglibMetadataReader reader;
        reader.open(url.fileSystemRepresentation);
        auto result = reader.extract();
        if (!result) { setError(error, "Unable to read audio metadata"); return nil; }
        const auto& t = *result;
        NSMutableDictionary* fields = [@{@"title":string(t.title), @"artist":string(t.artist),
            @"album":string(t.album), @"albumArtist":string(t.album_artist), @"disc":@(t.disc),
            @"duration":@(t.duration), @"sampleRate":@(t.sample_rate),
            @"bitRate":@(t.bit_rate), @"track":@(t.track), @"year":@(t.year)} mutableCopy];
        // A malformed optional ReplayGain tag must not hide valid track tags.
        try {
            if (auto gain = reader.readReplayGain()) {
                fields[@"replayGainTrack"] = @(gain->track_gain);
                fields[@"replayGainAlbum"] = @(gain->album_gain);
            }
        } catch (...) {}
        return fields;
    } catch (const std::exception& e) { setError(error, e.what()); return nil; }
      catch (...) { setError(error, "Metadata reader failed"); return nil; }
}
+ (BOOL)validateDoPClientFormatWithError:(NSError**)error {
    return [self validateDoPClientFormatAtSampleRate:176400 error:error];
}
+ (BOOL)validateDoPClientFormatAtSampleRate:(double)rate error:(NSError**)error {
    try {
        requireDoPRoute(false, rate); // Never starts audio or requires unity volume.
        xamp::output_device::ios::RemoteIOOutput output;
        output.openDoP(rate, [](void*, int32_t*, uint32_t) noexcept {}, nullptr);
        return YES; // Local output closes without ever calling start().
    } catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to negotiate integer DoP client format"); return NO; }
}
+ (NSDictionary<NSString*, NSNumber*>*)dsdFormatForSampleRate:(double)rate direct128:(BOOL)direct error:(NSError**)error {
    try { return dsdFormatDictionary(xamp::stream::ios::Dsd64Stream::formatForSourceRate(rate, direct)); }
    catch (const std::exception& e) { setError(error, e.what()); return nil; }
    catch (...) { setError(error, "Invalid DSD source rate"); return nil; }
}
+ (NSDictionary<NSString*, NSNumber*>*)dsdFormatAtURL:(NSURL*)url direct128:(BOOL)direct error:(NSError**)error {
    try { return dsdFormatDictionary(dsdFormatAtURL(url, direct)); }
    catch (const std::exception& e) { setError(error, e.what()); return nil; }
    catch (...) { setError(error, "Unable to inspect DSD source"); return nil; }
}
+ (NSData*)artworkAtURL:(NSURL*)url {
    try {
        xamp::metadata::TaglibMetadataReader reader;
        reader.open(url.fileSystemRepresentation);
        auto cover = reader.readEmbeddedCover();
        if (!cover || cover->empty() || cover->size() > 16 * 1024 * 1024) return nil;
        return [NSData dataWithBytes:cover->data() length:cover->size()];
    } catch (...) { return nil; }
}
+ (double)validateURL:(NSURL*)url error:(NSError**)error {
    try {
        xamp::stream::ios::PcmFileStream stream;
        stream.open(url.fileSystemRepresentation, 48000);
        return stream.duration();
    } catch (const std::exception& e) { setError(error, e.what()); return 0; }
      catch (...) { setError(error, "Audio validation failed"); return 0; }
}
@end

@implementation XAMPCoreDecoder {
    std::unique_ptr<xamp::stream::ios::PcmFileStream> _stream;
    std::vector<float> _buffer;
}
- (instancetype)init {
    if ((self = [super init])) {
        _stream = std::make_unique<xamp::stream::ios::PcmFileStream>();
        _buffer.resize(8192 * 2);
    }
    return self;
}
- (BOOL)loadURL:(NSURL*)url sampleRate:(double)rate error:(NSError**)error {
    return [self loadURL:url sampleRate:rate resampler:[XAMPResamplerOptions new] error:error];
}
- (BOOL)loadURL:(NSURL*)url sampleRate:(double)rate resampler:(XAMPResamplerOptions*)options error:(NSError**)error {
    try { _stream->open(url.fileSystemRepresentation, rate, resampling(options)); return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to open decoder"); return NO; }
}
- (NSData*)readFrames:(uint32_t)frames error:(NSError**)error {
    try {
        if (frames == 0 || frames > 8192) throw std::invalid_argument("Read 1...8192 PCM frames per chunk");
        const auto count = _stream->read(_buffer.data(), frames);
        return [NSData dataWithBytes:_buffer.data() length:count * 2 * sizeof(float)];
    } catch (const std::exception& e) { setError(error, e.what()); return nil; }
      catch (...) { setError(error, "Unable to decode PCM"); return nil; }
}
- (BOOL)seekTo:(double)seconds error:(NSError**)error {
    try { _stream->seek(seconds); return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to seek decoder"); return NO; }
}
- (double)duration { return _stream->duration(); }
@end

@implementation XAMPCoreDSDDecoder {
    xamp::stream::ios::Dsd64Stream _dsd;
    std::array<uint16_t, 8192 * 2> _payload;
    std::array<int32_t, 8192 * 2> _output;
    uint8_t _marker;
}
- (BOOL)loadDSD128URL:(NSURL*)url error:(NSError**)error {
    try { _dsd.open(url.fileSystemRepresentation, {}, true); _marker = 0x05; return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to open direct DSD128 converter"); return NO; }
}
- (double)sourceSampleRate { return _dsd.format().sourceRate; }
- (double)pcmSampleRate { return _dsd.format().pcmRate; }
- (double)dsdSampleRate { return _dsd.format().dsdRate; }
- (double)carrierSampleRate { return _dsd.format().carrierRate; }
- (BOOL)usesPCMResampling { return _dsd.usesPCMResampling(); }
- (BOOL)loadURL:(NSURL*)url error:(NSError**)error {
    return [self loadURL:url resampler:[XAMPResamplerOptions new] error:error];
}
- (BOOL)loadURL:(NSURL*)url resampler:(XAMPResamplerOptions*)options error:(NSError**)error {
    try { _dsd.open(url.fileSystemRepresentation, resampling(options)); _marker = 0x05; return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to open DSD converter"); return NO; }
}
- (NSData*)readFrames:(uint32_t)frames error:(NSError**)error {
    try {
        auto count = _dsd.read(_payload.data(), frames);
        for (uint32_t i = 0; i < count; ++i) {
            for (size_t ch = 0; ch < 2; ++ch)
                _output[i * 2 + ch] = xamp::stream::ios::dopSample(_payload[i * 2 + ch], _marker);
            _marker = _marker == 0x05 ? 0xfa : 0x05;
        }
        return [NSData dataWithBytes:_output.data() length:count * 8];
    } catch (const std::exception& e) { setError(error, e.what()); return nil; }
    catch (...) { setError(error, "DSD conversion failed"); return nil; }
}
- (BOOL)seekTo:(double)seconds error:(NSError**)error {
    try { _dsd.seek(seconds); _marker = 0x05; return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to seek DSD converter"); return NO; }
}
- (double)duration { return _dsd.duration(); }
@end

@implementation XAMPCorePlayer {
    std::unique_ptr<xamp::player::ios::PcmPlayer> _player;
    id _routeObserver;
    id _interruptObserver;
    BOOL _observingVolume;
}
- (instancetype)init {
    if ((self = [super init])) {
        _player = std::make_unique<xamp::player::ios::PcmPlayer>();
        __weak XAMPCorePlayer* weakSelf = self;
        void (^invalidate)(NSNotification*) = ^(NSNotification* note) {
            XAMPCorePlayer* strongSelf = weakSelf;
            if (strongSelf) strongSelf->_player->invalidateDoP();
        };
        _routeObserver = [NSNotificationCenter.defaultCenter addObserverForName:AVAudioSessionRouteChangeNotification object:nil queue:nil usingBlock:invalidate];
        _interruptObserver = [NSNotificationCenter.defaultCenter addObserverForName:AVAudioSessionInterruptionNotification object:nil queue:nil usingBlock:invalidate];
        [AVAudioSession.sharedInstance addObserver:self forKeyPath:@"outputVolume" options:NSKeyValueObservingOptionNew context:nullptr];
        _observingVolume = YES;
    }
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:_routeObserver];
    [NSNotificationCenter.defaultCenter removeObserver:_interruptObserver];
    if (_observingVolume) [AVAudioSession.sharedInstance removeObserver:self forKeyPath:@"outputVolume"];
}
- (void)observeValueForKeyPath:(NSString*)keyPath ofObject:(id)object change:(NSDictionary*)change context:(void*)context {
    if ([keyPath isEqualToString:@"outputVolume"]) _player->invalidateDoP();
}
- (BOOL)loadDoPURL:(NSURL*)url error:(NSError**)error {
    return [self loadDoPURL:url resampler:[XAMPResamplerOptions new] error:error];
}
- (BOOL)loadDoPURL:(NSURL*)url resampler:(XAMPResamplerOptions*)options error:(NSError**)error {
    _player->stop();
    try {
        requireDoPRoute(true);
        _player->openDoP(url.fileSystemRepresentation, resampling(options)); return YES;
    } catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to open USB DoP output"); return NO; }
}
- (BOOL)loadDSD128URL:(NSURL*)url error:(NSError**)error {
    _player->stop();
    try {
        const auto format = dsdFormatAtURL(url, true);
        requireDoPRoute(true, format.carrierRate);
        _player->openDoP(url.fileSystemRepresentation, {}, true); return YES;
    } catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to open direct DSD128 USB output"); return NO; }
}
- (BOOL)loadURL:(NSURL*)url outputSampleRate:(double)rate error:(NSError**)error {
    return [self loadURL:url outputSampleRate:rate resampler:[XAMPResamplerOptions new] error:error];
}
- (BOOL)loadURL:(NSURL*)url outputSampleRate:(double)rate resampler:(XAMPResamplerOptions*)options error:(NSError**)error {
    try { _player->open(url.fileSystemRepresentation, rate, resampling(options)); return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to load audio"); return NO; }
}
- (BOOL)playWithError:(NSError**)error {
    try { _player->play(); return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to start playback"); return NO; }
}
- (BOOL)seekTo:(double)seconds error:(NSError**)error {
    try { _player->seek(seconds); return YES; }
    catch (const std::exception& e) { setError(error, e.what()); return NO; }
    catch (...) { setError(error, "Unable to seek"); return NO; }
}
- (void)pause { _player->pause(); }
- (void)stop { _player->stop(); }
- (double)duration { return _player->duration(); }
- (double)position { return _player->position(); }
- (BOOL)isPlaying { return _player->isPlaying(); }
- (BOOL)isFinished { return _player->isFinished(); }
- (BOOL)hasError { return _player->hasError(); }
@end
