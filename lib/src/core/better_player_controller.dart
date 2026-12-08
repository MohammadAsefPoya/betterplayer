import 'dart:async';
import 'dart:io';
import 'package:better_player/better_player.dart';
import 'package:better_player/src/configuration/better_player_controller_event.dart';
import 'package:better_player/src/core/better_player_utils.dart';
import 'package:better_player/src/subtitles/better_player_subtitle.dart';
import 'package:better_player/src/subtitles/better_player_subtitles_factory.dart';
import 'package:better_player/src/video_player/video_player.dart';
import 'package:better_player/src/video_player/video_player_platform_interface.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

///Class used to control overall Better Player behavior. Main class to change
///state of Better Player.
class BetterPlayerController {
  static const String _durationParameter = "duration";
  static const String _fromDurationParameter = "fromDuration";
  static const String _progressParameter = "progress";
  static const String _originParameter = "origin";
  static const String _bufferedParameter = "buffered";
  static const String _volumeParameter = "volume";
  static const String _speedParameter = "speed";
  static const String _dataSourceParameter = "dataSource";
  static const String _authorizationHeader = "Authorization";

  ///Manager responsible for playback telemetry collection and reporting.
  late final BetterPlayerTelemetryManager _telemetryManager =
      BetterPlayerTelemetryManager(this);

  ///The unique session ID for this controller instance.
  ///Created once and never changed until controller dispose.
  String get sessionId => _telemetryManager.sessionId;

  ///Telemetry manager instance.
  BetterPlayerTelemetryManager get telemetryManager => _telemetryManager;

  ///General configuration used in controller instance.
  final BetterPlayerConfiguration betterPlayerConfiguration;

  ///Playlist configuration used in controller instance.
  final BetterPlayerPlaylistConfiguration? betterPlayerPlaylistConfiguration;

  ///List of event listeners, which listen to events.
  final List<Function(BetterPlayerEvent)?> _eventListeners = [];

  ///Stream controller which emits network logs (chunks, manifests, keys, etc.).
  final StreamController<BetterPlayerNetworkLog> _networkLogStreamController =
      StreamController.broadcast();

  ///List of network log listeners.
  final List<Function(BetterPlayerNetworkLog)?> _networkLogListeners = [];

  ///Stream of video chunk and network request logs.
  Stream<BetterPlayerNetworkLog> get networkLogStream =>
      _networkLogStreamController.stream;

  ///List of files to delete once player disposes.
  final List<File> _tempFiles = [];

  ///Stream controller which emits stream when control visibility changes.
  final StreamController<bool> _controlsVisibilityStreamController =
      StreamController.broadcast();

  ///Instance of video player controller which is adapter used to communicate
  ///between flutter high level code and lower level native code.
  VideoPlayerController? videoPlayerController;

  ///Controls configuration
  late BetterPlayerControlsConfiguration _betterPlayerControlsConfiguration;

  ///Controls configuration
  BetterPlayerControlsConfiguration get betterPlayerControlsConfiguration =>
      _betterPlayerControlsConfiguration;

  ///Expose all active eventListeners
  List<Function(BetterPlayerEvent)?> get eventListeners =>
      _eventListeners.sublist(1);

  /// Defines a event listener where video player events will be send.
  Function(BetterPlayerEvent)? get eventListener =>
      betterPlayerConfiguration.eventListener;

  ///Flag used to store full screen mode state.
  bool _isFullScreen = false;

  ///Flag used to store full screen mode state.
  bool get isFullScreen => _isFullScreen;

  ///Time when last progress event was sent
  int _lastPositionSelection = 0;

  ///Currently used data source in player.
  BetterPlayerDataSource? _betterPlayerDataSource;

  ///Currently used data source in player.
  BetterPlayerDataSource? get betterPlayerDataSource => _betterPlayerDataSource;

  ///List of BetterPlayerSubtitlesSources.
  final List<BetterPlayerSubtitlesSource> _betterPlayerSubtitlesSourceList = [];

  ///List of BetterPlayerSubtitlesSources.
  List<BetterPlayerSubtitlesSource> get betterPlayerSubtitlesSourceList =>
      _betterPlayerSubtitlesSourceList;
  BetterPlayerSubtitlesSource? _betterPlayerSubtitlesSource;

  ///Currently used subtitles source.
  BetterPlayerSubtitlesSource? get betterPlayerSubtitlesSource =>
      _betterPlayerSubtitlesSource;

  ///Subtitles lines for current data source.
  List<BetterPlayerSubtitle> subtitlesLines = [];

  ///List of tracks available for current data source. Used only for HLS / DASH.
  List<BetterPlayerAsmsTrack> _betterPlayerAsmsTracks = [];

  ///List of tracks available for current data source. Used only for HLS / DASH.
  List<BetterPlayerAsmsTrack> get betterPlayerAsmsTracks =>
      _betterPlayerAsmsTracks;

  ///Currently selected player track. Used only for HLS / DASH.
  BetterPlayerAsmsTrack? _betterPlayerAsmsTrack;

  ///Currently selected player track. Used only for HLS / DASH.
  BetterPlayerAsmsTrack? get betterPlayerAsmsTrack => _betterPlayerAsmsTrack;

  ///Timer for next video. Used in playlist.
  Timer? _nextVideoTimer;

  ///Time for next video.
  int? _nextVideoTime;

  ///Stream controller which emits next video time.
  final StreamController<int?> _nextVideoTimeStreamController =
      StreamController.broadcast();

  Stream<int?> get nextVideoTimeStream => _nextVideoTimeStreamController.stream;

  ///Has player been disposed.
  bool _disposed = false;

  ///Was player playing before automatic pause.
  bool? _wasPlayingBeforePause;

  ///Currently used translations
  BetterPlayerTranslations translations = BetterPlayerTranslations();

  ///Has current data source started
  bool _hasCurrentDataSourceStarted = false;

  ///Has current data source initialized
  bool _hasCurrentDataSourceInitialized = false;

  ///Stream which sends flag whenever visibility of controls changes
  Stream<bool> get controlsVisibilityStream =>
      _controlsVisibilityStreamController.stream;

  ///Current app lifecycle state.
  AppLifecycleState _appLifecycleState = AppLifecycleState.resumed;

  ///Last error state posted as an exception event, to mark repeats.
  String? _lastPostedErrorKey;

  ///Flag which determines if controls (UI interface) is shown. When false,
  ///UI won't be shown (show only player surface).
  bool _controlsEnabled = true;

  ///Flag which determines if controls (UI interface) is shown. When false,
  ///UI won't be shown (show only player surface).
  bool get controlsEnabled => _controlsEnabled;

  ///Overridden aspect ratio which will be used instead of aspect ratio passed
  ///in configuration.
  double? _overriddenAspectRatio;

  ///Overridden fit which will be used instead of fit passed in configuration.
  BoxFit? _overriddenFit;

  ///Was Picture in Picture opened.
  bool _wasInPipMode = false;

  ///Was player in fullscreen before Picture in Picture opened.
  bool _wasInFullScreenBeforePiP = false;

  ///Was controls enabled before Picture in Picture opened.
  bool _wasControlsEnabledBeforePiP = false;

  ///GlobalKey of the BetterPlayer widget
  GlobalKey? _betterPlayerGlobalKey;

  ///Getter of the GlobalKey
  GlobalKey? get betterPlayerGlobalKey => _betterPlayerGlobalKey;

  ///StreamSubscription for VideoEvent listener
  StreamSubscription<VideoEvent>? _videoEventStreamSubscription;

  ///Are controls always visible
  bool _controlsAlwaysVisible = false;

  ///Are controls always visible
  bool get controlsAlwaysVisible => _controlsAlwaysVisible;

  ///List of all possible audio tracks returned from ASMS stream
  List<BetterPlayerAsmsAudioTrack>? _betterPlayerAsmsAudioTracks;

  ///List of all possible audio tracks returned from ASMS stream
  List<BetterPlayerAsmsAudioTrack>? get betterPlayerAsmsAudioTracks =>
      _betterPlayerAsmsAudioTracks;

  ///Selected ASMS audio track
  BetterPlayerAsmsAudioTrack? _betterPlayerAsmsAudioTrack;

  ///Selected ASMS audio track
  BetterPlayerAsmsAudioTrack? get betterPlayerAsmsAudioTrack =>
      _betterPlayerAsmsAudioTrack;

  ///Selected videoPlayerValue when error occurred.
  VideoPlayerValue? _videoPlayerValueOnError;

  ///The most recent seek which has not completed successfully.
  Duration? _pendingSeekPosition;
  int _seekRequestId = 0;

  ///The play state requested by this controller, including after an error.
  bool? _requestedPlayState;

  ///Flag which holds information about player visibility
  bool _isPlayerVisible = true;

  final StreamController<BetterPlayerControllerEvent>
      _controllerEventStreamController = StreamController.broadcast();

  ///Stream of internal controller events. Shouldn't be used inside app. For
  ///normal events, use eventListener.
  Stream<BetterPlayerControllerEvent> get controllerEventStream =>
      _controllerEventStreamController.stream;

  ///Flag which determines whether are ASMS segments loading
  Set<String> _asmsSegmentsInFlight = <String>{};
  final Map<String, int> _asmsSegmentFailures = <String, int>{};
  final Map<String, DateTime> _asmsSegmentNextRetryAt = <String, DateTime>{};
  final List<Timer> _asmsSegmentRetryTimers = <Timer>[];
  int _subtitleSelectionVersion = 0;

  /// Flag which determines whether ASMS metadata was loaded successfully.
  bool _asmsDataLoadedSuccessfully = false;

  /// Flag which determines whether ASMS metadata loading is in progress.
  bool _asmsDataLoadInProgress = false;

  /// Flag which determines whether last ASMS metadata loading attempt failed.
  bool _asmsDataLoadFailed = false;

  ///List of loaded ASMS segments
  final List<String> _asmsSegmentsLoaded = [];

  ///Currently displayed [BetterPlayerSubtitle].
  BetterPlayerSubtitle? renderedSubtitle;

  /// Default subtitle delay.
  Duration _subtitleDelay = Duration.zero;

  /// Current subtitle delay (can be negative or positive).
  Duration get subtitleDelay => _subtitleDelay;

  /// Set subtitle delay and notify listeners.
  /// Positive = subtitles appear later, negative = earlier.
  void setSubtitleDelay(Duration delay) {
    _subtitleDelay = delay;
    _postEvent(
      BetterPlayerEvent(
        BetterPlayerEventType.changedSubtitles,
        parameters: {"delay": delay},
      ),
    );
  }

  BetterPlayerController(
    this.betterPlayerConfiguration, {
    this.betterPlayerPlaylistConfiguration,
    BetterPlayerDataSource? betterPlayerDataSource,
  }) {
    this._betterPlayerControlsConfiguration =
        betterPlayerConfiguration.controlsConfiguration;
    _eventListeners.add(eventListener);
    if (betterPlayerDataSource != null) {
      setupDataSource(betterPlayerDataSource);
    }
  }

  ///Get BetterPlayerController from context. Used in InheritedWidget.
  static BetterPlayerController of(BuildContext context) {
    final betterPLayerControllerProvider = context
        .dependOnInheritedWidgetOfExactType<BetterPlayerControllerProvider>()!;

    return betterPLayerControllerProvider.controller;
  }

  ///Setup new data source in Better Player.
  Future setupDataSource(
    BetterPlayerDataSource betterPlayerDataSource, {
    dynamic episodeId,
    dynamic channelId,
    dynamic eventId,
    String? platform,
    String? deviceType,
    String? os,
    String? ip,
    String? fileUrl,
    BetterPlayerTelemetryConfiguration? telemetryConfiguration,
  }) async {
    final effectiveTelemetryConfig =
        telemetryConfiguration ?? betterPlayerDataSource.telemetryConfiguration;
    if (effectiveTelemetryConfig != null && effectiveTelemetryConfig.hasValue) {
      final effectiveIp = ip ?? betterPlayerDataSource.ip;
      final effectiveFileUrl = fileUrl ??
          betterPlayerDataSource.fileUrl ??
          BetterPlayerTelemetryUtils.cleanFileUrl(betterPlayerDataSource.url);

      // Arms the session; it begins on the first play request.
      _telemetryManager.prepareSession(
        configuration: effectiveTelemetryConfig,
        telemetryData: BetterPlayerTelemetryData(
          episodeId: episodeId ?? betterPlayerDataSource.episodeId,
          channelId: channelId ?? betterPlayerDataSource.channelId,
          eventId: eventId ?? betterPlayerDataSource.eventId,
          platform: platform ?? betterPlayerDataSource.platform,
          deviceType: deviceType ?? betterPlayerDataSource.deviceType,
          os: os ?? betterPlayerDataSource.os,
          ip: effectiveIp,
          fileUrl: effectiveFileUrl,
        ),
      );
    } else {
      _telemetryManager.prepareSession();
    }
    return _setupDataSourceWithConfiguration(betterPlayerDataSource);
  }

  Future<void> _setupDataSourceWithConfiguration(
      BetterPlayerDataSource betterPlayerDataSource,
      {bool recovering = false}) async {
    postEvent(BetterPlayerEvent(BetterPlayerEventType.setupDataSource,
        parameters: <String, dynamic>{
          _dataSourceParameter: betterPlayerDataSource,
        }));
    _postControllerEvent(BetterPlayerControllerEvent.setupDataSource);
    _hasCurrentDataSourceStarted = false;
    _hasCurrentDataSourceInitialized = false;
    _asmsDataLoadedSuccessfully = false;
    _asmsDataLoadInProgress = false;
    _asmsDataLoadFailed = false;
    _betterPlayerDataSource = betterPlayerDataSource;
    if (!recovering) {
      _pendingSeekPosition = null;
      _requestedPlayState = null;
      _videoPlayerValueOnError = null;
    }
    _betterPlayerSubtitlesSourceList.clear();

    ///Build videoPlayerController if null
    if (videoPlayerController == null) {
      videoPlayerController = VideoPlayerController(
          bufferingConfiguration:
              betterPlayerDataSource.bufferingConfiguration);
      videoPlayerController?.addListener(_onVideoPlayerChanged);
    }

    ///Clear asms tracks
    betterPlayerAsmsTracks.clear();
    _betterPlayerAsmsAudioTracks = [];
    _betterPlayerAsmsAudioTrack = null;

    ///Setup subtitles
    final List<BetterPlayerSubtitlesSource>? betterPlayerSubtitlesSourceList =
        betterPlayerDataSource.subtitles;
    if (betterPlayerSubtitlesSourceList != null) {
      _betterPlayerSubtitlesSourceList
          .addAll(betterPlayerDataSource.subtitles!);
    }

    if (_isDataSourceAsms(betterPlayerDataSource)) {
      _setupAsmsDataSource(betterPlayerDataSource).then((dynamic value) {
        _setupSubtitles();
      });
    } else {
      _setupSubtitles();
    }

    ///Process data source
    await _setupDataSource(betterPlayerDataSource, recovering: recovering);
    setTrack(BetterPlayerAsmsTrack.defaultTrack());
  }

  ///Alias for [setupDataSource] with telemetry parameters.
  Future setDataSource(
    BetterPlayerDataSource betterPlayerDataSource, {
    dynamic episodeId,
    dynamic channelId,
    dynamic eventId,
    String? platform,
    String? deviceType,
    String? os,
    String? ip,
    String? fileUrl,
    BetterPlayerTelemetryConfiguration? telemetryConfiguration,
  }) =>
      setupDataSource(
        betterPlayerDataSource,
        episodeId: episodeId,
        channelId: channelId,
        eventId: eventId,
        platform: platform,
        deviceType: deviceType,
        os: os,
        ip: ip,
        fileUrl: fileUrl,
        telemetryConfiguration: telemetryConfiguration,
      );

  ///Configure subtitles based on subtitles source.
  void _setupSubtitles() {
    final hasNoneSubtitlesSource = _betterPlayerSubtitlesSourceList.any(
      (element) => element.type == BetterPlayerSubtitlesSourceType.none,
    );
    if (!hasNoneSubtitlesSource) {
      _betterPlayerSubtitlesSourceList.add(
        BetterPlayerSubtitlesSource(type: BetterPlayerSubtitlesSourceType.none),
      );
    }
    final defaultSubtitle = _betterPlayerSubtitlesSourceList
        .firstWhereOrNull((element) => element.selectedByDefault == true);

    ///Setup subtitles (none is default)
    setupSubtitleSource(
        defaultSubtitle ?? _betterPlayerSubtitlesSourceList.last,
        sourceInitialize: true);
  }

  ///Check if given [betterPlayerDataSource] is HLS / DASH-type data source.
  bool _isDataSourceAsms(BetterPlayerDataSource betterPlayerDataSource) =>
      (BetterPlayerAsmsUtils.isDataSourceHls(betterPlayerDataSource.url) ||
          betterPlayerDataSource.videoFormat == BetterPlayerVideoFormat.hls) ||
      (BetterPlayerAsmsUtils.isDataSourceDash(betterPlayerDataSource.url) ||
          betterPlayerDataSource.videoFormat == BetterPlayerVideoFormat.dash);

  ///Configure HLS / DASH data source based on provided data source and configuration.
  ///This method configures tracks, subtitles and audio tracks from given
  ///master playlist.
  Future _setupAsmsDataSource(BetterPlayerDataSource source) async {
    if (_asmsDataLoadedSuccessfully || _asmsDataLoadInProgress) {
      return _asmsDataLoadedSuccessfully;
    }

    _asmsDataLoadInProgress = true;
    _asmsDataLoadFailed = false;

    try {
      final String? data = await BetterPlayerAsmsUtils.getDataFromUrl(
        source.url,
        _getHeaders(),
      );

      if (data == null) {
        _asmsDataLoadFailed = true;
        return false;
      }

      final BetterPlayerAsmsDataHolder response =
          await BetterPlayerAsmsUtils.parse(data, source.url);

      /// Load tracks
      if (source.useAsmsTracks == true) {
        _betterPlayerAsmsTracks = response.tracks ?? [];
      }

      /// Load subtitles
      if (source.useAsmsSubtitles == true) {
        _betterPlayerSubtitlesSourceList.removeWhere(
          (element) =>
              element.asmsIsSegmented != null ||
              element.asmsSegments != null ||
              element.asmsSegmentsTime != null,
        );

        final List<BetterPlayerAsmsSubtitle> asmsSubtitles =
            response.subtitles ?? [];
        for (final BetterPlayerAsmsSubtitle asmsSubtitle in asmsSubtitles) {
          _betterPlayerSubtitlesSourceList.add(
            BetterPlayerSubtitlesSource(
              type: BetterPlayerSubtitlesSourceType.network,
              name: asmsSubtitle.name,
              urls: asmsSubtitle.realUrls,
              language: asmsSubtitle.language,
              asmsIsSegmented: asmsSubtitle.isSegmented,
              asmsSegmentsTime: asmsSubtitle.segmentsTime,
              asmsSegments: asmsSubtitle.segments,
              selectedByDefault: asmsSubtitle.isDefault,
            ),
          );
        }
      }

      ///Load audio tracks
      if (source.useAsmsAudioTracks == true && _isDataSourceAsms(source)) {
        _betterPlayerAsmsAudioTracks = response.audios ?? [];
        await _refreshNativeAudioTracks();
      }

      _asmsDataLoadedSuccessfully = true;
      _asmsDataLoadFailed = false;

      /// Post custom event only when all ASM data has been parsed successfully.
      _postEvent(BetterPlayerEvent(BetterPlayerEventType.dataLoaded));
      return true;
    } catch (exception) {
      _asmsDataLoadFailed = true;
      BetterPlayerUtils.log("ASMS metadata load failed: $exception");
      return false;
    } finally {
      _asmsDataLoadInProgress = false;
    }
  }

  Future<void> _refreshNativeAudioTracks() async {
    final source = _betterPlayerDataSource;
    final controller = videoPlayerController;
    if (!Platform.isAndroid ||
        source?.useAsmsAudioTracks != true ||
        controller?.value.initialized != true) {
      return;
    }
    List<Map<String, dynamic>>? nativeTracks;
    try {
      nativeTracks = await controller!.getAudioTracks();
    } catch (error) {
      BetterPlayerUtils.log('Could not read native audio tracks: $error');
      return;
    }
    if (source != _betterPlayerDataSource ||
        nativeTracks == null ||
        nativeTracks.isEmpty) {
      return;
    }
    _betterPlayerAsmsAudioTracks = nativeTracks
        .map((track) {
          final rawLang = track['language'] as String?;
          final lang = (rawLang != null && rawLang.trim().isNotEmpty)
              ? rawLang.trim()
              : 'und';
          return BetterPlayerAsmsAudioTrack(
            id: track['id'] as int?,
            label: track['label'] as String?,
            language: lang,
            formatId: track['formatId'] as String?,
            nativeTrackId: track['nativeTrackId'] as String?,
            isSelected: track['selected'] == true,
          );
        })
        .toList();
    _betterPlayerAsmsAudioTrack = _betterPlayerAsmsAudioTracks!
        .firstWhereOrNull((track) => track.isSelected);
  }

  Future<void> _retryAsmsDataSourceIfNeeded() async {
    final source = _betterPlayerDataSource;
    if (source == null || !_isDataSourceAsms(source)) {
      return;
    }
    if (_asmsDataLoadedSuccessfully ||
        _asmsDataLoadInProgress ||
        !_asmsDataLoadFailed) {
      return;
    }

    final bool loaded = await _setupAsmsDataSource(source) == true;
    if (loaded) {
      _setupSubtitles();
      _postControllerEvent(BetterPlayerControllerEvent.changeSubtitles);
    }
  }

  ///Setup subtitles to be displayed from given subtitle source.
  Future<void> setupSubtitleSource(BetterPlayerSubtitlesSource subtitlesSource,
      {bool sourceInitialize = false}) async {
    final version = ++_subtitleSelectionVersion;
    final hadVisibleSubtitles =
        subtitlesLines.isNotEmpty || renderedSubtitle != null;
    final previousSource = _betterPlayerSubtitlesSource;
    final isSourceChanged =
        !sourceInitialize && previousSource != subtitlesSource;
    _betterPlayerSubtitlesSource = subtitlesSource;
    subtitlesLines.clear();
    renderedSubtitle = null;
    _asmsSegmentsLoaded.clear();
    _asmsSegmentsInFlight = <String>{};
    _asmsSegmentFailures.clear();
    _asmsSegmentNextRetryAt.clear();
    for (final timer in _asmsSegmentRetryTimers) {
      timer.cancel();
    }
    _asmsSegmentRetryTimers.clear();

    if (isSourceChanged) {
      final isFromNone = previousSource == null ||
          previousSource.type == BetterPlayerSubtitlesSourceType.none;
      final isToNone =
          subtitlesSource.type == BetterPlayerSubtitlesSourceType.none;

      _postEvent(BetterPlayerEvent(
        BetterPlayerEventType.changedSubtitles,
        parameters: <String, dynamic>{
          'from': isFromNone ? 'none' : previousSource?.language,
          'to': isToNone ? 'none' : subtitlesSource.language,
          'isFromNone': isFromNone,
          'isToNone': isToNone,
        },
      ));
    }

    if (hadVisibleSubtitles || subtitlesSource.asmsIsSegmented == true) {
      _notifySubtitlesChanged(sourceInitialize: sourceInitialize);
    }

    if (subtitlesSource.type != BetterPlayerSubtitlesSourceType.none) {
      if (subtitlesSource.asmsIsSegmented == true) {
        await _loadAsmsSubtitlesSegments(
            videoPlayerController?.value.position ?? Duration.zero);
        return;
      }
      final subtitlesParsed =
          await BetterPlayerSubtitlesFactory.parseSubtitles(subtitlesSource);
      if (version != _subtitleSelectionVersion) return;
      subtitlesLines.addAll(subtitlesParsed);
    }

    if (!hadVisibleSubtitles || subtitlesSource.type != BetterPlayerSubtitlesSourceType.none) {
      _notifySubtitlesChanged(sourceInitialize: sourceInitialize);
    }
  }

  void _notifySubtitlesChanged({bool sourceInitialize = false}) {
    _postEvent(BetterPlayerEvent(BetterPlayerEventType.changedSubtitles));
    if (!_disposed && !sourceInitialize) {
      _postControllerEvent(BetterPlayerControllerEvent.changeSubtitles);
    }
    videoPlayerController?.refresh();
  }

  ///Load the segment at [position] and the next five segments in the window.
  Future<void> _loadAsmsSubtitlesSegments(Duration position) async {
    final source = _betterPlayerSubtitlesSource;
    if (source?.asmsIsSegmented != true) return;
    final version = _subtitleSelectionVersion;
    final windowEnd = position +
        Duration(milliseconds: 5 * (source!.asmsSegmentsTime ?? 5000));
    final segments = source.asmsSegments
            ?.where((segment) =>
                segment.endTime > position && segment.startTime < windowEnd)
            .toList() ??
        [];
    final inFlight = _asmsSegmentsInFlight;
    await Future.wait(segments.map((segment) async {
      final url = segment.realUrl;
      final retryAt = _asmsSegmentNextRetryAt[url];
      if (retryAt != null && DateTime.now().isBefore(retryAt)) return;
      if (_asmsSegmentsLoaded.contains(url) || !inFlight.add(url)) return;
      try {
        final subtitles =
            await BetterPlayerSubtitlesFactory.parseSegment(source, url);
        if (version != _subtitleSelectionVersion ||
            source != _betterPlayerSubtitlesSource) return;
        final segmentDuration = segment.endTime - segment.startTime;
        final cuesAreSegmentRelative = segment.startTime > Duration.zero &&
            subtitles.isNotEmpty &&
            subtitles.every((cue) =>
                cue.start != null &&
                cue.end != null &&
                cue.start! < segment.startTime &&
                cue.end! <= segmentDuration);
        subtitlesLines.addAll(cuesAreSegmentRelative
            ? subtitles.map((cue) => cue.shiftedBy(segment.startTime))
            : subtitles);
        _asmsSegmentsLoaded.add(url);
        _asmsSegmentFailures.remove(url);
        _asmsSegmentNextRetryAt.remove(url);
        _notifySubtitlesChanged();
      } catch (error) {
        if (version != _subtitleSelectionVersion) return;
        BetterPlayerUtils.log('Load ASMS subtitle segment failed: $error');
        final failures = (_asmsSegmentFailures[url] ?? 0) + 1;
        _asmsSegmentFailures[url] = failures;
        _asmsSegmentNextRetryAt[url] =
            DateTime.now().add(Duration(seconds: failures < 3 ? failures : 3));
        if (failures < 3) {
          _asmsSegmentRetryTimers.add(Timer(Duration(seconds: failures), () {
            if (version == _subtitleSelectionVersion) {
              _loadAsmsSubtitlesSegments(
                  videoPlayerController?.value.position ?? position);
            }
          }));
        }
      } finally {
        inFlight.remove(url);
      }
    }));
  }

  ///Get VideoFormat from BetterPlayerVideoFormat (adapter method which translates
  ///to video_player supported format).
  VideoFormat? _getVideoFormat(
      BetterPlayerVideoFormat? betterPlayerVideoFormat) {
    if (betterPlayerVideoFormat == null) {
      return null;
    }
    switch (betterPlayerVideoFormat) {
      case BetterPlayerVideoFormat.dash:
        return VideoFormat.dash;
      case BetterPlayerVideoFormat.hls:
        return VideoFormat.hls;
      case BetterPlayerVideoFormat.ss:
        return VideoFormat.ss;
      case BetterPlayerVideoFormat.other:
        return VideoFormat.other;
    }
  }

  ///Internal method which invokes videoPlayerController source setup.
  Future _setupDataSource(BetterPlayerDataSource betterPlayerDataSource,
      {bool recovering = false}) async {
    switch (betterPlayerDataSource.type) {
      case BetterPlayerDataSourceType.network:
        await videoPlayerController?.setNetworkDataSource(
          betterPlayerDataSource.url,
          headers: _getHeaders(),
          useCache:
              _betterPlayerDataSource!.cacheConfiguration?.useCache ?? false,
          maxCacheSize:
              _betterPlayerDataSource!.cacheConfiguration?.maxCacheSize ?? 0,
          maxCacheFileSize:
              _betterPlayerDataSource!.cacheConfiguration?.maxCacheFileSize ??
                  0,
          cacheKey: _betterPlayerDataSource?.cacheConfiguration?.key,
          showNotification: _betterPlayerDataSource
              ?.notificationConfiguration?.showNotification,
          title: _betterPlayerDataSource?.notificationConfiguration?.title,
          author: _betterPlayerDataSource?.notificationConfiguration?.author,
          imageUrl:
              _betterPlayerDataSource?.notificationConfiguration?.imageUrl,
          notificationChannelName: _betterPlayerDataSource
              ?.notificationConfiguration?.notificationChannelName,
          overriddenDuration: _betterPlayerDataSource!.overriddenDuration,
          formatHint: _getVideoFormat(_betterPlayerDataSource!.videoFormat),
          licenseUrl: _betterPlayerDataSource?.drmConfiguration?.licenseUrl,
          certificateUrl:
              _betterPlayerDataSource?.drmConfiguration?.certificateUrl,
          drmHeaders: _betterPlayerDataSource?.drmConfiguration?.headers,
          activityName:
              _betterPlayerDataSource?.notificationConfiguration?.activityName,
          clearKey: _betterPlayerDataSource?.drmConfiguration?.clearKey,
          videoExtension: _betterPlayerDataSource!.videoExtension,
        );

        break;
      case BetterPlayerDataSourceType.file:
        final file = File(betterPlayerDataSource.url);
        if (!file.existsSync()) {
          BetterPlayerUtils.log(
              "File ${file.path} doesn't exists. This may be because "
              "you're acessing file from native path and Flutter doesn't "
              "recognize this path.");
        }

        await videoPlayerController?.setFileDataSource(
            File(betterPlayerDataSource.url),
            showNotification: _betterPlayerDataSource
                ?.notificationConfiguration?.showNotification,
            title: _betterPlayerDataSource?.notificationConfiguration?.title,
            author: _betterPlayerDataSource?.notificationConfiguration?.author,
            imageUrl:
                _betterPlayerDataSource?.notificationConfiguration?.imageUrl,
            notificationChannelName: _betterPlayerDataSource
                ?.notificationConfiguration?.notificationChannelName,
            overriddenDuration: _betterPlayerDataSource!.overriddenDuration,
            activityName: _betterPlayerDataSource
                ?.notificationConfiguration?.activityName,
            clearKey: _betterPlayerDataSource?.drmConfiguration?.clearKey);
        break;
      case BetterPlayerDataSourceType.memory:
        final file = await _createFile(_betterPlayerDataSource!.bytes!,
            extension: _betterPlayerDataSource!.videoExtension);

        if (file.existsSync()) {
          await videoPlayerController?.setFileDataSource(file,
              showNotification: _betterPlayerDataSource
                  ?.notificationConfiguration?.showNotification,
              title: _betterPlayerDataSource?.notificationConfiguration?.title,
              author:
                  _betterPlayerDataSource?.notificationConfiguration?.author,
              imageUrl:
                  _betterPlayerDataSource?.notificationConfiguration?.imageUrl,
              notificationChannelName: _betterPlayerDataSource
                  ?.notificationConfiguration?.notificationChannelName,
              overriddenDuration: _betterPlayerDataSource!.overriddenDuration,
              activityName: _betterPlayerDataSource
                  ?.notificationConfiguration?.activityName,
              clearKey: _betterPlayerDataSource?.drmConfiguration?.clearKey);
          _tempFiles.add(file);
        } else {
          throw ArgumentError("Couldn't create file from memory.");
        }
        break;

      default:
        throw UnimplementedError(
            "${betterPlayerDataSource.type} is not implemented");
    }
    await _initializeVideo(recovering: recovering);
  }

  ///Create file from provided list of bytes. File will be created in temporary
  ///directory.
  Future<File> _createFile(List<int> bytes,
      {String? extension = "temp"}) async {
    final String dir = (await getTemporaryDirectory()).path;
    final File temp = File(
        '$dir/better_player_${DateTime.now().millisecondsSinceEpoch}.$extension');
    await temp.writeAsBytes(bytes);
    return temp;
  }

  ///Initializes video based on configuration. Invoke actions which need to be
  ///run on player start.
  Future _initializeVideo({bool recovering = false}) async {
    await setLooping(betterPlayerConfiguration.looping);
    await _videoEventStreamSubscription?.cancel();
    _videoEventStreamSubscription = null;

    _videoEventStreamSubscription = videoPlayerController
        ?.videoEventStreamController.stream
        .listen(_handleVideoEvent);

    final fullScreenByDefault = betterPlayerConfiguration.fullScreenByDefault;
    if (betterPlayerConfiguration.autoPlay && !recovering) {
      if (fullScreenByDefault && !isFullScreen) {
        enterFullScreen();
      }
      if (_isAutomaticPlayPauseHandled()) {
        if (_appLifecycleState == AppLifecycleState.resumed &&
            _isPlayerVisible) {
          await play(origin: BetterPlayerPlaybackOrigin.system);
        } else {
          _wasPlayingBeforePause = true;
        }
      } else {
        await play(origin: BetterPlayerPlaybackOrigin.system);
      }
    } else {
      if (fullScreenByDefault) {
        enterFullScreen();
      }
    }

    final startAt = betterPlayerConfiguration.startAt;
    if (startAt != null && !recovering) {
      await seekTo(startAt);
    }
  }

  ///Method which is invoked when full screen changes.
  Future<void> _onFullScreenStateChanged() async {
    if (videoPlayerController?.value.isPlaying == true && !_isFullScreen) {
      enterFullScreen();
      videoPlayerController?.removeListener(_onFullScreenStateChanged);
    }
  }

  ///Enables full screen mode in player. This will trigger route change.
  void enterFullScreen() {
    _isFullScreen = true;
    _postControllerEvent(BetterPlayerControllerEvent.openFullscreen);
  }

  ///Disables full screen mode in player. This will trigger route change.
  void exitFullScreen() {
    _isFullScreen = false;
    _postControllerEvent(BetterPlayerControllerEvent.hideFullscreen);
  }

  ///Enables/disables full screen mode based on current fullscreen state.
  void toggleFullScreen() {
    _isFullScreen = !_isFullScreen;
    if (_isFullScreen) {
      _postControllerEvent(BetterPlayerControllerEvent.openFullscreen);
    } else {
      _postControllerEvent(BetterPlayerControllerEvent.hideFullscreen);
    }
  }

  ///Start video playback. Play will be triggered only if current lifecycle state
  ///is resumed. Pass [origin] [BetterPlayerPlaybackOrigin.system] when the app
  ///starts playback on its own (after an ad or a dialog, autoplay), so
  ///telemetry does not report it as a viewer action.
  Future<void> play({
    BetterPlayerPlaybackOrigin origin = BetterPlayerPlaybackOrigin.user,
  }) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    _requestedPlayState = true;
    if (_appLifecycleState == AppLifecycleState.resumed) {
      _telemetryManager.notifyPlayRequested(origin: origin);
      await videoPlayerController!.play();
      _hasCurrentDataSourceStarted = true;
      _wasPlayingBeforePause = null;
      _postEvent(BetterPlayerEvent(BetterPlayerEventType.play,
          parameters: <String, dynamic>{_originParameter: origin}));
      _postControllerEvent(BetterPlayerControllerEvent.play);
    }
  }

  ///Enables/disables looping (infinity playback) mode.
  Future<void> setLooping(bool looping) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    await videoPlayerController!.setLooping(looping);
  }

  ///Stop video playback. Pass [origin] [BetterPlayerPlaybackOrigin.system]
  ///when the app pauses on its own (ads, dialogs, episode change), so
  ///telemetry does not report it as a viewer pause.
  Future<void> pause({
    BetterPlayerPlaybackOrigin origin = BetterPlayerPlaybackOrigin.user,
  }) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    _requestedPlayState = false;
    _telemetryManager.notifyPauseRequested(origin: origin);
    await videoPlayerController!.pause();
    _postEvent(BetterPlayerEvent(BetterPlayerEventType.pause,
        parameters: <String, dynamic>{_originParameter: origin}));
  }

  ///Move player to specific position/moment of the video.
  Future<void> seekTo(Duration moment) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }
    if (videoPlayerController?.value.duration == null) {
      throw StateError("The video has not been initialized yet.");
    }

    final Duration fromDuration = videoPlayerController!.value.position;
    final requestId = ++_seekRequestId;
    _pendingSeekPosition = moment;
    await videoPlayerController!.seekTo(moment);
    if (requestId == _seekRequestId) {
      _pendingSeekPosition = null;
    }

    _postEvent(BetterPlayerEvent(BetterPlayerEventType.seekTo,
        parameters: <String, dynamic>{
          _durationParameter: moment,
          _fromDurationParameter: fromDuration,
        }));

    final Duration? currentDuration = videoPlayerController!.value.duration;
    if (currentDuration == null) {
      return;
    }
    if (moment > currentDuration) {
      _postEvent(BetterPlayerEvent(BetterPlayerEventType.finished));
    } else {
      cancelNextVideoTimer();
    }
  }

  ///Set volume of player. Allows values from 0.0 to 1.0.
  Future<void> setVolume(double volume) async {
    if (volume < 0.0 || volume > 1.0) {
      BetterPlayerUtils.log("Volume must be between 0.0 and 1.0");
      throw ArgumentError("Volume must be between 0.0 and 1.0");
    }
    if (videoPlayerController == null) {
      BetterPlayerUtils.log("The data source has not been initialized");
      throw StateError("The data source has not been initialized");
    }
    await videoPlayerController!.setVolume(volume);
    _postEvent(BetterPlayerEvent(
      BetterPlayerEventType.setVolume,
      parameters: <String, dynamic>{_volumeParameter: volume},
    ));
  }

  ///Set playback speed of video. Allows to set speed value between 0 and 2.
  Future<void> setSpeed(double speed) async {
    if (speed <= 0 || speed > 2) {
      BetterPlayerUtils.log("Speed must be between 0 and 2");
      throw ArgumentError("Speed must be between 0 and 2");
    }
    if (videoPlayerController == null) {
      BetterPlayerUtils.log("The data source has not been initialized");
      throw StateError("The data source has not been initialized");
    }
    await videoPlayerController?.setSpeed(speed);
    _postEvent(
      BetterPlayerEvent(
        BetterPlayerEventType.setSpeed,
        parameters: <String, dynamic>{
          _speedParameter: speed,
        },
      ),
    );
  }

  ///Flag which determines whenever player is playing or not.
  bool? isPlaying() {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }
    return videoPlayerController!.value.isPlaying;
  }

  ///Flag which determines whenever player is loading video data or not.
  bool? isBuffering() {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }
    return videoPlayerController!.value.isBuffering;
  }

  ///Show or hide controls manually
  void setControlsVisibility(bool isVisible) {
    _controlsVisibilityStreamController.add(isVisible);
  }

  ///Enable/disable controls (when enabled = false, controls will be always hidden)
  void setControlsEnabled(bool enabled) {
    if (!enabled) {
      _controlsVisibilityStreamController.add(false);
    }
    _controlsEnabled = enabled;
  }

  ///Internal method, used to trigger CONTROLS_VISIBLE or CONTROLS_HIDDEN event
  ///once controls state changed.
  void toggleControlsVisibility(bool isVisible) {
    _postEvent(isVisible
        ? BetterPlayerEvent(BetterPlayerEventType.controlsVisible)
        : BetterPlayerEvent(BetterPlayerEventType.controlsHiddenEnd));
  }

  ///Send player event. Shouldn't be used manually.
  void postEvent(BetterPlayerEvent betterPlayerEvent) {
    _postEvent(betterPlayerEvent);
  }

  ///Send player event to all listeners.
  void _postEvent(BetterPlayerEvent betterPlayerEvent) {
    _telemetryManager.handlePlayerEvent(betterPlayerEvent);
    for (final Function(BetterPlayerEvent)? eventListener in _eventListeners) {
      if (eventListener != null) {
        eventListener(betterPlayerEvent);
      }
    }
  }

  ///Listener used to handle video player changes.
  void _onVideoPlayerChanged() async {
    final VideoPlayerValue currentVideoPlayerValue =
        videoPlayerController?.value ??
            VideoPlayerValue(duration: const Duration());

    if (currentVideoPlayerValue.hasError) {
      _videoPlayerValueOnError ??= currentVideoPlayerValue;
      final errorDetails = videoPlayerController?.errorDetails;
      final errorKey =
          '${currentVideoPlayerValue.errorDescription}|$errorDetails';
      final isRepeat = errorKey == _lastPostedErrorKey;
      _lastPostedErrorKey = errorKey;
      _postEvent(
        BetterPlayerEvent(
          BetterPlayerEventType.exception,
          parameters: <String, dynamic>{
            "exception": currentVideoPlayerValue.errorDescription,
            if (errorDetails is Map) "errorDetails": errorDetails,
            // The listener reports the same error state on every value
            // change; only the first report is a new error occurrence.
            "isRepeat": isRepeat,
          },
        ),
      );
    } else {
      _lastPostedErrorKey = null;
    }
    _telemetryManager.handlePositionTick();
    if (currentVideoPlayerValue.initialized &&
        !_hasCurrentDataSourceInitialized) {
      _hasCurrentDataSourceInitialized = true;
      _refreshNativeAudioTracks();
      _postEvent(BetterPlayerEvent(BetterPlayerEventType.initialized));
    }
    if (currentVideoPlayerValue.isPip) {
      _wasInPipMode = true;
    } else if (_wasInPipMode) {
      _postEvent(BetterPlayerEvent(BetterPlayerEventType.pipStop));
      _wasInPipMode = false;
      if (!_wasInFullScreenBeforePiP) {
        exitFullScreen();
      }
      if (_wasControlsEnabledBeforePiP) {
        setControlsEnabled(true);
      }
      videoPlayerController?.refresh();
    }

    if (_betterPlayerSubtitlesSource?.asmsIsSegmented == true) {
      _loadAsmsSubtitlesSegments(currentVideoPlayerValue.position);
    }

    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPositionSelection > 500) {
      _lastPositionSelection = now;
      _postEvent(
        BetterPlayerEvent(
          BetterPlayerEventType.progress,
          parameters: <String, dynamic>{
            _progressParameter: currentVideoPlayerValue.position,
            _durationParameter: currentVideoPlayerValue.duration
          },
        ),
      );
    }
  }

  ///Add event listener which listens to player events.
  void addEventsListener(Function(BetterPlayerEvent) eventListener) {
    _eventListeners.add(eventListener);
  }

  ///Remove event listener. This method should be called once you're disposing
  ///Better Player.
  void removeEventsListener(Function(BetterPlayerEvent) eventListener) {
    _eventListeners.remove(eventListener);
  }

  ///Add listener for network logs and video chunks.
  void addNetworkLogListener(Function(BetterPlayerNetworkLog) listener) {
    _networkLogListeners.add(listener);
  }

  ///Remove listener for network logs.
  void removeNetworkLogListener(Function(BetterPlayerNetworkLog) listener) {
    _networkLogListeners.remove(listener);
  }

  ///Flag which determines whenever player is playing live data source.
  bool isLiveStream() {
    if (_betterPlayerDataSource == null) {
      BetterPlayerUtils.log("The data source has not been initialized");
      throw StateError("The data source has not been initialized");
    }
    return _betterPlayerDataSource!.liveStream == true;
  }

  ///Flag which determines whenever player data source has been initialized.
  bool? isVideoInitialized() {
    if (videoPlayerController == null) {
      BetterPlayerUtils.log("The data source has not been initialized");
      throw StateError("The data source has not been initialized");
    }
    return videoPlayerController?.value.initialized;
  }

  ///Start timer which will trigger next video. Used in playlist. Do not use
  ///manually.
  void startNextVideoTimer() {
    if (_nextVideoTimer == null) {
      if (betterPlayerPlaylistConfiguration == null) {
        BetterPlayerUtils.log(
            "BettterPlayerPlaylistConifugration has not been set!");
        throw StateError(
            "BettterPlayerPlaylistConifugration has not been set!");
      }

      _nextVideoTime =
          betterPlayerPlaylistConfiguration!.nextVideoDelay.inSeconds;
      _nextVideoTimeStreamController.add(_nextVideoTime);
      if (_nextVideoTime == 0) {
        return;
      }

      _nextVideoTimer =
          Timer.periodic(const Duration(milliseconds: 1000), (_timer) async {
        if (_nextVideoTime == 1) {
          _timer.cancel();
          _nextVideoTimer = null;
        }
        if (_nextVideoTime != null) {
          _nextVideoTime = _nextVideoTime! - 1;
        }
        _nextVideoTimeStreamController.add(_nextVideoTime);
      });
    }
  }

  ///Cancel next video timer. Used in playlist. Do not use manually.
  void cancelNextVideoTimer() {
    _nextVideoTime = null;
    _nextVideoTimeStreamController.add(_nextVideoTime);
    _nextVideoTimer?.cancel();
    _nextVideoTimer = null;
  }

  ///Play next video form playlist. Do not use manually.
  void playNextVideo() {
    _nextVideoTime = 0;
    _nextVideoTimeStreamController.add(_nextVideoTime);
    _postEvent(BetterPlayerEvent(BetterPlayerEventType.changedPlaylistItem));
    cancelNextVideoTimer();
  }

  ///Setup track parameters for currently played video. Can be only used for HLS or DASH
  ///data source.
  void setTrack(BetterPlayerAsmsTrack track) {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }
    _postEvent(BetterPlayerEvent(BetterPlayerEventType.changedTrack,
        parameters: <String, dynamic>{
          "id": track.id,
          "width": track.width,
          "height": track.height,
          "bitrate": track.bitrate,
          "frameRate": track.frameRate,
          "codecs": track.codecs,
          "mimeType": track.mimeType,
          "name": track.displayName,
        }));

    videoPlayerController!
        .setTrackParameters(track.width, track.height, track.bitrate);
    _betterPlayerAsmsTrack = track;
  }

  ///Check if player can be played/paused automatically
  bool _isAutomaticPlayPauseHandled() {
    return !(_betterPlayerDataSource
                ?.notificationConfiguration?.showNotification ==
            true) &&
        betterPlayerConfiguration.handleLifecycle;
  }

  ///Listener which handles state of player visibility. If player visibility is
  ///below 0.0 then video will be paused. When value is greater than 0, video
  ///will play again. If there's different handler of visibility then it will be
  ///used. If showNotification is set in data source or handleLifecycle is false
  /// then this logic will be ignored.
  void onPlayerVisibilityChanged(double visibilityFraction) async {
    _isPlayerVisible = visibilityFraction > 0;
    if (_disposed) {
      return;
    }
    _postEvent(
        BetterPlayerEvent(BetterPlayerEventType.changedPlayerVisibility));

    if (_isAutomaticPlayPauseHandled()) {
      if (betterPlayerConfiguration.playerVisibilityChangedBehavior != null) {
        betterPlayerConfiguration
            .playerVisibilityChangedBehavior!(visibilityFraction);
      } else {
        if (visibilityFraction == 0) {
          _wasPlayingBeforePause ??= isPlaying();
          pause(origin: BetterPlayerPlaybackOrigin.system);
        } else {
          if (_wasPlayingBeforePause == true && !isPlaying()!) {
            play(origin: BetterPlayerPlaybackOrigin.system);
          }
        }
      }
    }
  }

  ///Set different resolution (quality) for video
  void setResolution(String url) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }
    final position = await videoPlayerController!.position;
    final wasPlayingBeforeChange = isPlaying()!;
    pause(origin: BetterPlayerPlaybackOrigin.system);
    await setupDataSource(betterPlayerDataSource!.copyWith(url: url));
    seekTo(position!);
    if (wasPlayingBeforeChange) {
      play(origin: BetterPlayerPlaybackOrigin.system);
    }

    // Get current video size (width & height)
    final size = videoPlayerController!.value.size;
    final width = size?.width ?? 0;
    final height = size?.height ?? 0;

    _postEvent(BetterPlayerEvent(
      BetterPlayerEventType.changedResolution,
      parameters: <String, dynamic>{
        "url": url,
        "width": width,
        "height": height,
      },
    ));
  }

  ///Setup translations for given locale. In normal use cases it shouldn't be
  ///called manually.
  void setupTranslations(Locale locale) {
    // ignore: unnecessary_null_comparison
    if (locale != null) {
      final String languageCode = locale.languageCode;
      translations = betterPlayerConfiguration.translations?.firstWhereOrNull(
              (translations) => translations.languageCode == languageCode) ??
          _getDefaultTranslations(locale);
    } else {
      BetterPlayerUtils.log("Locale is null. Couldn't setup translations.");
    }
  }

  ///Setup default translations for selected user locale. These translations
  ///are pre-build in.
  BetterPlayerTranslations _getDefaultTranslations(Locale locale) {
    final String languageCode = locale.languageCode;
    switch (languageCode) {
      case "pl":
        return BetterPlayerTranslations.polish();
      case "zh":
        return BetterPlayerTranslations.chinese();
      case "hi":
        return BetterPlayerTranslations.hindi();
      case "tr":
        return BetterPlayerTranslations.turkish();
      case "vi":
        return BetterPlayerTranslations.vietnamese();
      case "es":
        return BetterPlayerTranslations.spanish();
      default:
        return BetterPlayerTranslations();
    }
  }

  ///Flag which determines whenever current data source has started.
  bool get hasCurrentDataSourceStarted => _hasCurrentDataSourceStarted;

  ///Set current lifecycle state. If state is [AppLifecycleState.resumed] then
  ///player starts playing again. if lifecycle is in [AppLifecycleState.paused]
  ///state, then video playback will stop. If showNotification is set in data
  ///source or handleLifecycle is false then this logic will be ignored.
  void setAppLifecycleState(AppLifecycleState appLifecycleState) {
    if (appLifecycleState == AppLifecycleState.paused) {
      // Going to the background is a normal flush, not the end of a session.
      _telemetryManager.flush();
      _telemetryManager.handleAppBackgrounded();
    } else if (appLifecycleState == AppLifecycleState.resumed) {
      _telemetryManager.handleAppResumed();
    }
    if (_isAutomaticPlayPauseHandled()) {
      _appLifecycleState = appLifecycleState;
      if (appLifecycleState == AppLifecycleState.resumed) {
        if (_wasPlayingBeforePause == true && _isPlayerVisible) {
          play(origin: BetterPlayerPlaybackOrigin.system);
        }
      }
      if (appLifecycleState == AppLifecycleState.paused) {
        if (Platform.isIOS && (videoPlayerController?.value.isPip ?? false)) {
          return;
        }
        _wasPlayingBeforePause ??= isPlaying();
        pause(origin: BetterPlayerPlaybackOrigin.system);
      }
    }
  }

  // ignore: use_setters_to_change_properties
  ///Setup overridden aspect ratio.
  void setOverriddenAspectRatio(double aspectRatio) {
    _overriddenAspectRatio = aspectRatio;
  }

  ///Get aspect ratio used in current video. If aspect ratio is null, then
  ///aspect ratio from BetterPlayerConfiguration will be used. Otherwise
  ///[_overriddenAspectRatio] will be used.
  double? getAspectRatio() {
    return _overriddenAspectRatio ?? betterPlayerConfiguration.aspectRatio;
  }

  // ignore: use_setters_to_change_properties
  ///Setup overridden fit.
  void setOverriddenFit(BoxFit fit) {
    _overriddenFit = fit;
  }

  ///Get fit used in current video. If fit is null, then fit from
  ///BetterPlayerConfiguration will be used. Otherwise [_overriddenFit] will be
  ///used.
  BoxFit getFit() {
    return _overriddenFit ?? betterPlayerConfiguration.fit;
  }

  ///Enable Picture in Picture (PiP) mode. [betterPlayerGlobalKey] is required
  ///to open PiP mode in iOS. When device is not supported, PiP mode won't be
  ///open.
  Future<void>? enablePictureInPicture(GlobalKey betterPlayerGlobalKey) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    final bool isPipSupported =
        (await videoPlayerController!.isPictureInPictureSupported()) ?? false;

    if (isPipSupported) {
      _wasInFullScreenBeforePiP = _isFullScreen;
      _wasControlsEnabledBeforePiP = _controlsEnabled;
      setControlsEnabled(false);
      if (Platform.isAndroid) {
        _wasInFullScreenBeforePiP = _isFullScreen;
        await videoPlayerController?.enablePictureInPicture(
            left: 0, top: 0, width: 0, height: 0);
        enterFullScreen();
        _postEvent(BetterPlayerEvent(BetterPlayerEventType.pipStart));
        return;
      }
      if (Platform.isIOS) {
        final RenderBox? renderBox = betterPlayerGlobalKey.currentContext!
            .findRenderObject() as RenderBox?;
        if (renderBox == null) {
          BetterPlayerUtils.log(
              "Can't show PiP. RenderBox is null. Did you provide valid global"
              " key?");
          return;
        }
        final Offset position = renderBox.localToGlobal(Offset.zero);
        return videoPlayerController?.enablePictureInPicture(
          left: position.dx,
          top: position.dy,
          width: renderBox.size.width,
          height: renderBox.size.height,
        );
      } else {
        BetterPlayerUtils.log("Unsupported PiP in current platform.");
      }
    } else {
      BetterPlayerUtils.log(
          "Picture in picture is not supported in this device. If you're "
          "using Android, please check if you're using activity v2 "
          "embedding.");
    }
  }

  ///Disable Picture in Picture mode if it's enabled.
  Future<void>? disablePictureInPicture() {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }
    return videoPlayerController!.disablePictureInPicture();
  }

  // ignore: use_setters_to_change_properties
  ///Set GlobalKey of BetterPlayer. Used in PiP methods called from controls.
  void setBetterPlayerGlobalKey(GlobalKey betterPlayerGlobalKey) {
    _betterPlayerGlobalKey = betterPlayerGlobalKey;
  }

  ///Check if picture in picture mode is supported in this device.
  Future<bool> isPictureInPictureSupported() async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    final bool isPipSupported =
        (await videoPlayerController!.isPictureInPictureSupported()) ?? false;

    return isPipSupported && !_isFullScreen;
  }

  ///Handle VideoEvent when remote controls notification / PiP is shown
  void _handleVideoEvent(VideoEvent event) async {
    switch (event.eventType) {
      case VideoEventType.play:
        _requestedPlayState = true;
        if (videoPlayerController != null &&
            videoPlayerController!.value.isPlaying != true) {
          videoPlayerController!.value =
              videoPlayerController!.value.copyWith(isPlaying: true);
        }
        _telemetryManager.notifyPlayRequested(
            origin: BetterPlayerPlaybackOrigin.native);
        _postEvent(BetterPlayerEvent(BetterPlayerEventType.play,
            parameters: <String, dynamic>{
              _originParameter: BetterPlayerPlaybackOrigin.native
            }));
        break;
      case VideoEventType.pause:
        _requestedPlayState = false;
        if (videoPlayerController != null &&
            videoPlayerController!.value.isPlaying != false) {
          videoPlayerController!.value =
              videoPlayerController!.value.copyWith(isPlaying: false);
        }
        _postEvent(BetterPlayerEvent(BetterPlayerEventType.pause,
            parameters: <String, dynamic>{
              _originParameter: BetterPlayerPlaybackOrigin.native
            }));
        break;
      case VideoEventType.seek:
        _postEvent(
          BetterPlayerEvent(
            BetterPlayerEventType.seekTo,
            parameters: <String, dynamic>{
              if (event.position != null) _durationParameter: event.position,
              _fromDurationParameter:
                  videoPlayerController?.value.position ?? Duration.zero,
            },
          ),
        );
        break;
      case VideoEventType.completed:
        final VideoPlayerValue? videoValue = videoPlayerController?.value;
        _postEvent(
          BetterPlayerEvent(
            BetterPlayerEventType.finished,
            parameters: <String, dynamic>{
              _progressParameter: videoValue?.position,
              _durationParameter: videoValue?.duration
            },
          ),
        );
        break;
      case VideoEventType.bufferingStart:
        _postEvent(BetterPlayerEvent(BetterPlayerEventType.bufferingStart));
        break;
      case VideoEventType.bufferingUpdate:
        _postEvent(BetterPlayerEvent(BetterPlayerEventType.bufferingUpdate,
            parameters: <String, dynamic>{
              _bufferedParameter: event.buffered,
            }));
        break;
      case VideoEventType.bufferingEnd:
        _postEvent(BetterPlayerEvent(BetterPlayerEventType.bufferingEnd));
        _retryAsmsDataSourceIfNeeded();
        break;
      case VideoEventType.videoSizeChanged:
        final size = event.size;
        if (size != null) {
          _postEvent(
            BetterPlayerEvent(
              BetterPlayerEventType.videoSizeChanged,
              parameters: <String, dynamic>{
                "width": size.width.toInt(),
                "height": size.height.toInt(),
              },
            ),
          );
        }
        break;
      case VideoEventType.networkLog:
        if (event.networkLogData != null) {
          final log = BetterPlayerNetworkLog.fromMap(event.networkLogData!);
          _telemetryManager.handleNetworkLog(log);
          if (!_networkLogStreamController.isClosed) {
            _networkLogStreamController.add(log);
          }
          for (final listener in _networkLogListeners) {
            listener?.call(log);
          }
          _postEvent(
            BetterPlayerEvent(
              BetterPlayerEventType.networkLog,
              parameters: <String, dynamic>{
                'networkLog': log,
                ...event.networkLogData!,
              },
            ),
          );
        }
        break;
      case VideoEventType.firstFrame:
        _telemetryManager.handleFirstFrame();
        break;
      case VideoEventType.recoveredError:
        _telemetryManager.handleRecoveredError(event.errorDetails);
        break;
      default:

        ///TODO: Handle when needed
        break;
    }

    if (event.eventType == VideoEventType.initialized) {
      _retryAsmsDataSourceIfNeeded();
    }
  }

  ///Setup controls always visible mode
  void setControlsAlwaysVisible(bool controlsAlwaysVisible) {
    _controlsAlwaysVisible = controlsAlwaysVisible;
    _controlsVisibilityStreamController.add(controlsAlwaysVisible);
  }

  ///Retry data source if playback failed.
  Future<void> retryDataSource(
      {Duration? resumePosition, bool? playOnSuccess}) async {
    final dataSource = _betterPlayerDataSource;
    if (dataSource == null) {
      throw StateError("The data source has not been initialized");
    }
    final position = resumePosition ??
        _pendingSeekPosition ??
        _videoPlayerValueOnError?.position ??
        videoPlayerController?.value.position ??
        Duration.zero;
    final shouldPlay = playOnSuccess ??
        _requestedPlayState ??
        videoPlayerController?.value.isPlaying ??
        false;

    try {
      await _setupDataSourceWithConfiguration(dataSource, recovering: true);
      await seekTo(position);
      if (shouldPlay) {
        await play(origin: BetterPlayerPlaybackOrigin.system);
      } else {
        await pause(origin: BetterPlayerPlaybackOrigin.system);
      }
      final duration = videoPlayerController!.value.duration;
      final expectedPosition = duration == null
          ? position
          : position < Duration.zero
              ? Duration.zero
              : position > duration
                  ? duration
                  : position;
      if (expectedPosition > Duration.zero) {
        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (true) {
          final actualPosition =
              await videoPlayerController!.position ?? Duration.zero;
          if (actualPosition > Duration.zero &&
              actualPosition + const Duration(seconds: 2) >= expectedPosition) {
            break;
          }
          if (DateTime.now().isAfter(deadline)) {
            throw StateError('Retry did not restore the playback position');
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      _videoPlayerValueOnError = null;
    } catch (_) {
      _pendingSeekPosition = position;
      _requestedPlayState = shouldPlay;
      rethrow;
    }
  }

  ///Select [audioTrack] in an HLS or DASH stream. Completes when native
  ///playback has selected that track, or throws if selection fails.
  Future<void> setAudioTrack(BetterPlayerAsmsAudioTrack audioTrack) async {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    final previousTrack = _betterPlayerAsmsAudioTrack;
    if (previousTrack == audioTrack) {
      return;
    }

    final isDefault = audioTrack.id == null &&
        audioTrack.nativeTrackId == null &&
        audioTrack.formatId == null &&
        (audioTrack.label == null ||
            audioTrack.label == translations.generalDefault);
    await videoPlayerController!.setAudioTrack(
        isDefault ? null : audioTrack.label, isDefault ? null : audioTrack.id,
        nativeTrackId: audioTrack.nativeTrackId,
        formatId: audioTrack.formatId,
        language: isDefault ? null : audioTrack.language);
    _betterPlayerAsmsAudioTrack = isDefault ? null : audioTrack;
    if (!isDefault) {
      await _refreshNativeAudioTracks();
    }

    _postEvent(BetterPlayerEvent(
      BetterPlayerEventType.changedAudioTrack,
      parameters: <String, dynamic>{
        'from': previousTrack?.language,
        'to': isDefault ? null : audioTrack.language,
      },
    ));
  }

  ///Enable or disable audio mixing with other sound within device.
  void setMixWithOthers(bool mixWithOthers) {
    if (videoPlayerController == null) {
      throw StateError("The data source has not been initialized");
    }

    videoPlayerController!.setMixWithOthers(mixWithOthers);
  }

  ///Clear all cached data. Video player controller must be initialized to
  ///clear the cache.
  Future<void> clearCache() async {
    return VideoPlayerController.clearCache();
  }

  ///Build headers map that will be used to setup video player controller. Apply
  ///DRM headers if available.
  Map<String, String?> _getHeaders() {
    final headers = betterPlayerDataSource!.headers ?? {};
    if (betterPlayerDataSource?.drmConfiguration?.drmType ==
            BetterPlayerDrmType.token &&
        betterPlayerDataSource?.drmConfiguration?.token != null) {
      headers[_authorizationHeader] =
          betterPlayerDataSource!.drmConfiguration!.token!;
    }
    return headers;
  }

  ///PreCache a video. On Android, the future succeeds when
  ///the requested size, specified in
  ///[BetterPlayerCacheConfiguration.preCacheSize], is downloaded or when the
  ///complete file is downloaded if the file is smaller than the requested size.
  ///On iOS, the whole file will be downloaded, since [maxCacheFileSize] is
  ///currently not supported on iOS. On iOS, the video format must be in this
  ///list: https://github.com/sendyhalim/Swime/blob/master/Sources/MimeType.swift
  Future<void> preCache(BetterPlayerDataSource betterPlayerDataSource) async {
    final cacheConfig = betterPlayerDataSource.cacheConfiguration ??
        const BetterPlayerCacheConfiguration(useCache: true);

    final dataSource = DataSource(
      sourceType: DataSourceType.network,
      uri: betterPlayerDataSource.url,
      useCache: true,
      headers: betterPlayerDataSource.headers,
      maxCacheSize: cacheConfig.maxCacheSize,
      maxCacheFileSize: cacheConfig.maxCacheFileSize,
      cacheKey: cacheConfig.key,
      videoExtension: betterPlayerDataSource.videoExtension,
    );

    return VideoPlayerController.preCache(dataSource, cacheConfig.preCacheSize);
  }

  ///Stop pre cache for given [betterPlayerDataSource]. If there was no pre
  ///cache started for given [betterPlayerDataSource] then it will be ignored.
  Future<void> stopPreCache(
      BetterPlayerDataSource betterPlayerDataSource) async {
    return VideoPlayerController.stopPreCache(betterPlayerDataSource.url,
        betterPlayerDataSource.cacheConfiguration?.key);
  }

  /// Sets the new [betterPlayerControlsConfiguration] instance in the
  /// controller.
  void setBetterPlayerControlsConfiguration(
      BetterPlayerControlsConfiguration betterPlayerControlsConfiguration) {
    this._betterPlayerControlsConfiguration = betterPlayerControlsConfiguration;
  }

  /// Add controller internal event.
  void _postControllerEvent(BetterPlayerControllerEvent event) {
    if (!_controllerEventStreamController.isClosed) {
      _controllerEventStreamController.add(event);
    }
  }

  ///Dispose BetterPlayerController. When [forceDispose] parameter is true, then
  ///autoDispose parameter will be overridden and controller will be disposed
  ///(if it wasn't disposed before).
  void dispose({bool forceDispose = false}) {
    if (!betterPlayerConfiguration.autoDispose && !forceDispose) {
      return;
    }
    if (!_disposed) {
      // Start the final telemetry flush while the video controller still has
      // its last position available.
      _telemetryManager.dispose(isFinal: true);
      for (final timer in _asmsSegmentRetryTimers) {
        timer.cancel();
      }
      _asmsSegmentRetryTimers.clear();
      if (videoPlayerController != null) {
        pause(origin: BetterPlayerPlaybackOrigin.system);
        videoPlayerController!.removeListener(_onFullScreenStateChanged);
        videoPlayerController!.removeListener(_onVideoPlayerChanged);
        videoPlayerController!.dispose();
      }
      _eventListeners.clear();
      _networkLogListeners.clear();
      _nextVideoTimer?.cancel();
      _nextVideoTimeStreamController.close();
      _controlsVisibilityStreamController.close();
      _networkLogStreamController.close();
      _videoEventStreamSubscription?.cancel();
      _disposed = true;
      _controllerEventStreamController.close();

      ///Delete files async
      _tempFiles.forEach((file) => file.delete());
    }
  }
}
