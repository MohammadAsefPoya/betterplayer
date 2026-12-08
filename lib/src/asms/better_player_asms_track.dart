/// Represents HLS / DASH track which can be played within player
class BetterPlayerAsmsTrack {
  ///Id of the track
  final String? id;

  ///Width in px of the track
  final int? width;

  ///Height in px of the track
  final int? height;

  ///Bitrate in px of the track
  final int? bitrate;

  ///Frame rate of the track
  final int? frameRate;

  ///Codecs of the track
  final String? codecs;

  ///mimeType of the video track
  final String? mimeType;

  ///Name of the track from the manifest (HLS `NAME` attribute of
  ///`#EXT-X-STREAM-INF`), e.g. "1080p". Null when the manifest has none.
  final String? name;

  BetterPlayerAsmsTrack(
    this.id,
    this.width,
    this.height,
    this.bitrate,
    this.frameRate,
    this.codecs,
    this.mimeType, {
    this.name,
  });

  factory BetterPlayerAsmsTrack.defaultTrack() {
    return BetterPlayerAsmsTrack('', 0, 0, 0, 0, '', '');
  }

  ///True for the "Auto" (adaptive) track: width, height and bitrate are all 0.
  bool get isAuto =>
      (width ?? 0) == 0 && (height ?? 0) == 0 && (bitrate ?? 0) == 0;

  ///Quality label: [name] when present, otherwise "<height>p". Null for the
  ///auto track or when neither name nor height is known.
  String? get displayName {
    if (isAuto) {
      return null;
    }
    final String? trimmedName = name?.trim();
    if (trimmedName != null && trimmedName.isNotEmpty) {
      return trimmedName;
    }
    if (height != null && height! > 0) {
      return "${height}p";
    }
    return null;
  }

  @override
  // ignore: unnecessary_overrides
  int get hashCode => super.hashCode;

  @override
  bool operator ==(dynamic other) {
    return other is BetterPlayerAsmsTrack &&
        width == other.width &&
        height == other.height &&
        bitrate == other.bitrate &&
        frameRate == other.frameRate &&
        codecs == other.codecs &&
        mimeType == other.mimeType;
  }
}
