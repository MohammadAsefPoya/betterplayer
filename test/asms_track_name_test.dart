import 'package:better_player/src/asms/better_player_asms_track.dart';
import 'package:better_player/src/hls/better_player_hls_utils.dart';
import 'package:flutter_test/flutter_test.dart';

const String _manifestWithoutNames = '''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="fas",LANGUAGE="fas",DEFAULT=YES,AUTOSELECT=YES,URI="audio/fas/stream.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="hin",LANGUAGE="hin",DEFAULT=NO,AUTOSELECT=YES,URI="audio/hin/stream.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,AUDIO="aud",SUBTITLES="sub"
1080p/stream.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,AUDIO="aud",SUBTITLES="sub"
720p/stream.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=854x480,AUDIO="aud",SUBTITLES="sub"
480p/stream.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=600000,RESOLUTION=640x360,AUDIO="aud",SUBTITLES="sub"
360p/stream.m3u8
''';

const String _manifestWithNames = '''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="Movie.af",DEFAULT=YES,AUTOSELECT=YES,LANGUAGE="per",CHANNELS="2",URI="audio/audio-1/index.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="Movie.af",DEFAULT=NO,AUTOSELECT=YES,LANGUAGE="eng",CHANNELS="2",URI="audio/audio-2/index.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=2161000,CODECS="avc1.4D4028,mp4a.40.2",RESOLUTION=1920x808,FRAME-RATE=23.976,NAME="1080p",AUDIO="audio",SUBTITLES="subtitles"
1080p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1234000,CODECS="avc1.4D401F,mp4a.40.2",RESOLUTION=1280x538,FRAME-RATE=23.976,NAME="720p",AUDIO="audio",SUBTITLES="subtitles"
720p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=732000,CODECS="avc1.4D401E,mp4a.40.2",RESOLUTION=854x360,FRAME-RATE=23.976,NAME="480p",AUDIO="audio",SUBTITLES="subtitles"
480p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=520000,CODECS="avc1.4D4015,mp4a.40.2",RESOLUTION=640x270,FRAME-RATE=23.976,NAME="360p",AUDIO="audio",SUBTITLES="subtitles"
360p/index.m3u8
''';

void main() {
  const url = 'https://example.com/movie/master.m3u8';

  test('manifest without NAME: name is null, label falls back to height',
      () async {
    final tracks =
        await BetterPlayerHlsUtils.parseTracks(_manifestWithoutNames, url);

    expect(tracks.length, 5);
    expect(tracks.first.isAuto, isTrue);
    expect(tracks.first.displayName, isNull);
    expect(tracks.skip(1).map((t) => t.name), everyElement(isNull));
    expect(tracks.skip(1).map((t) => t.displayName),
        ['1080p', '720p', '480p', '360p']);
    expect(tracks[2].height, 720);
    expect(tracks[2].bitrate, 2500000);
  });

  test('manifest with NAME: name is parsed and used as label', () async {
    final tracks =
        await BetterPlayerHlsUtils.parseTracks(_manifestWithNames, url);

    expect(tracks.length, 5);
    expect(tracks.first.isAuto, isTrue);
    expect(tracks.first.displayName, isNull);
    expect(
        tracks.skip(1).map((t) => t.name), ['1080p', '720p', '480p', '360p']);
    expect(tracks.skip(1).map((t) => t.displayName),
        ['1080p', '720p', '480p', '360p']);
    expect(tracks[1].width, 1920);
    expect(tracks[1].height, 808);
    expect(tracks[1].bitrate, 2161000);
  });

  test('displayName falls back to height, then null', () {
    expect(BetterPlayerAsmsTrack('', 1280, 720, 1, 0, '', '').displayName,
        '720p');
    expect(
        BetterPlayerAsmsTrack('', 1280, 720, 1, 0, '', '', name: '  ')
            .displayName,
        '720p');
    expect(BetterPlayerAsmsTrack('', null, null, 500000, 0, '', '').displayName,
        isNull);
    expect(BetterPlayerAsmsTrack.defaultTrack().displayName, isNull);
  });

  test('name does not affect track equality', () {
    expect(
        BetterPlayerAsmsTrack('', 1920, 808, 2161000, 0, '', '', name: '1080p'),
        BetterPlayerAsmsTrack('', 1920, 808, 2161000, 0, '', ''));
  });
}
