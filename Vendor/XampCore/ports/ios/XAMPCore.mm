#import "XAMPCore.h"
#include <metadata/taglibmetareader.h>
#include <player/ios/pcmplayer.h>
#include <stream/ios/pcmfilestream.h>
#include <exception>
#include <vector>

namespace {
void setError(NSError** error, const char* text) {
    if (error) *error = [NSError errorWithDomain:@"XAMPCore" code:1
        userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithUTF8String:text] ?: @"XAMP core error"}];
}
NSString* string(const std::wstring& value) {
    static_assert(sizeof(wchar_t) == 4);
    return [[NSString alloc] initWithBytes:value.data() length:value.size() * sizeof(wchar_t)
        encoding:NSUTF32LittleEndianStringEncoding] ?: @"";
}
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
            @"album":string(t.album), @"duration":@(t.duration), @"sampleRate":@(t.sample_rate),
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
    try { _stream->open(url.fileSystemRepresentation, rate); return YES; }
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

@implementation XAMPCorePlayer {
    std::unique_ptr<xamp::player::ios::PcmPlayer> _player;
}
- (instancetype)init {
    if ((self = [super init])) _player = std::make_unique<xamp::player::ios::PcmPlayer>();
    return self;
}
- (BOOL)loadURL:(NSURL*)url outputSampleRate:(double)rate error:(NSError**)error {
    try { _player->open(url.fileSystemRepresentation, rate); return YES; }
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
