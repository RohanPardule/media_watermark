import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:media_watermark/src/watermark_options.dart';
import 'package:path/path.dart' as p;

/// Overlays a logo image onto photos and videos (bottom-left by default).
class MediaWatermark {
  MediaWatermark._(this._logoBytes, {this.options = const WatermarkOptions()});

  final Uint8List _logoBytes;
  final WatermarkOptions options;

  String? _cachedLogoFilePath;

  /// Creates a watermark helper from raw logo bytes.
  factory MediaWatermark.fromBytes(
    Uint8List logoBytes, {
    WatermarkOptions options = const WatermarkOptions(),
  }) {
    return MediaWatermark._(logoBytes, options: options);
  }

  /// Loads a logo image from the filesystem.
  static Future<MediaWatermark> fromFile(
    String path, {
    WatermarkOptions options = const WatermarkOptions(),
  }) async {
    final bytes = await File(path).readAsBytes();
    return MediaWatermark.fromBytes(bytes, options: options);
  }

  /// Loads a logo image from a Flutter asset bundle.
  static Future<MediaWatermark> fromAsset(
    String assetName, {
    AssetBundle? bundle,
    WatermarkOptions options = const WatermarkOptions(),
  }) async {
    final data = await (bundle ?? rootBundle).load(assetName);
    return MediaWatermark.fromBytes(
      data.buffer.asUint8List(),
      options: options,
    );
  }

  /// Alias for [stampPhoto].
  Future<String> stampBottomLeft(String sourcePath) => stampPhoto(sourcePath);

  /// Bakes the logo into a photo. Returns the original path on failure.
  Future<String> stampPhoto(String sourcePath) async {
    try {
      final sourceBytes = await File(sourcePath).readAsBytes();
      var photo = img.decodeImage(sourceBytes);
      if (photo == null) return sourcePath;

      photo = img.bakeOrientation(photo);

      final logo = img.decodeImage(_logoBytes);
      if (logo == null) return sourcePath;

      final targetLogoWidth = (photo.width * options.logoWidthRatio)
          .round()
          .clamp(options.minLogoWidth, options.maxLogoWidth);
      final scaledLogo = img.copyResize(
        logo,
        width: targetLogoWidth,
        interpolation: img.Interpolation.average,
      );

      final margin = (photo.width * options.marginRatio)
          .round()
          .clamp(options.minMargin, options.maxMargin);
      final dstX = margin;
      final dstY = (photo.height - scaledLogo.height - margin)
          .clamp(0, photo.height - 1);

      img.compositeImage(
        photo,
        scaledLogo,
        dstX: dstX,
        dstY: dstY,
        blend: img.BlendMode.alpha,
      );

      final outPath = p.join(
        Directory.systemTemp.path,
        '${options.tempFilePrefix}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await File(outPath).writeAsBytes(
        img.encodeJpg(photo, quality: options.jpegQuality),
      );
      return outPath;
    } catch (e, st) {
      debugPrint('MediaWatermark.stampPhoto failed: $e\n$st');
      return sourcePath;
    }
  }

  /// Overlays the logo on a video via FFmpeg. Returns the original path on
  /// failure; use [tryStampVideo] to find out that it failed.
  Future<String> stampVideo(String sourcePath) async =>
      await tryStampVideo(sourcePath) ?? sourcePath;

  /// Overlays the logo on a video and re-encodes it to a format every phone
  /// plays: H.264 High profile, 8-bit 4:2:0, AAC stereo, at most
  /// [WatermarkOptions.maxVideoDimension] px and
  /// [WatermarkOptions.maxVideoFrameRate] fps. HDR video is tone mapped to SDR.
  ///
  /// Returns null when the video could not be processed.
  Future<String?> tryStampVideo(String sourcePath) async {
    try {
      final logoPath = await _ensureLogoFile();
      final isHdr = await _isHdrVideo(sourcePath);

      // Each later attempt drops an option that a given FFmpeg build or
      // source file might not support, so a playable file is still produced.
      final attempts = <_VideoEncodeAttempt>[
        if (isHdr) const _VideoEncodeAttempt(toneMapHdr: true, capFps: true),
        const _VideoEncodeAttempt(toneMapHdr: false, capFps: true),
        const _VideoEncodeAttempt(toneMapHdr: false, capFps: false),
      ];

      for (final attempt in attempts) {
        final outPath = p.join(
          Directory.systemTemp.path,
          '${options.tempFilePrefix}_${DateTime.now().microsecondsSinceEpoch}.mp4',
        );
        final session = await FFmpegKit.executeWithArguments(
          _videoArguments(sourcePath, logoPath, outPath, attempt),
        );

        final returnCode = await session.getReturnCode();
        final outFile = File(outPath);
        if (ReturnCode.isSuccess(returnCode) &&
            await outFile.exists() &&
            await outFile.length() > 0) {
          return outPath;
        }

        final failLogs = await session.getAllLogsAsString();
        debugPrint(
          'MediaWatermark.stampVideo ffmpeg failed ($attempt): $failLogs',
        );
        if (await outFile.exists()) await outFile.delete();
      }
      return null;
    } catch (e, st) {
      debugPrint('MediaWatermark.stampVideo failed: $e\n$st');
      return null;
    }
  }

  List<String> _videoArguments(
    String sourcePath,
    String logoPath,
    String outPath,
    _VideoEncodeAttempt attempt,
  ) {
    final maxSize = options.maxVideoDimension;
    final prepareVideo = [
      // Tone map HDR (HLG / PQ, e.g. iPhone footage) to SDR BT.709 so colours
      // are not washed out once converted to 8-bit.
      if (attempt.toneMapHdr)
        'zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,'
            'tonemap=tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv',
      // Fit within maxSize x maxSize (1080p for 16:9 or 9:16), never upscale.
      "scale=w='min($maxSize,iw)':h='min($maxSize,ih)'"
          ':force_original_aspect_ratio=decrease:force_divisible_by=2',
      'format=yuv420p',
    ].join(',');

    // In scale2ref, iw refers to the reference (the video) and mdar to the
    // logo, so the logo is logoWidthRatio of the video width at its own aspect.
    final filter = '[0:v]$prepareVideo[base];'
        '[1:v][base]scale2ref=w=iw*${options.logoWidthRatio}:h=ow/mdar[wm][ref];'
        '[ref][wm]overlay=x=W*${options.marginRatio}'
        ':y=H-h-H*${options.marginRatio}:format=auto,format=yuv420p[out]';

    return [
      '-y',
      '-i',
      sourcePath,
      '-i',
      logoPath,
      '-filter_complex',
      filter,
      '-map',
      '[out]',
      // First audio track only: iPhones can add a spatial-audio track that
      // FFmpeg cannot decode.
      '-map',
      '0:a:0?',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '23',
      '-profile:v',
      'high',
      // 8-bit 4:2:0: 10-bit (High 10) H.264 has no hardware decoder on most
      // phones and fails to play.
      '-pix_fmt',
      'yuv420p',
      if (attempt.capFps) ...['-fpsmax', '${options.maxVideoFrameRate}'],
      if (attempt.toneMapHdr) ...[
        '-colorspace',
        'bt709',
        '-color_primaries',
        'bt709',
        '-color_trc',
        'bt709',
      ],
      '-c:a',
      'aac',
      '-b:a',
      '128k',
      '-ac',
      '2',
      '-movflags',
      '+faststart',
      outPath,
    ];
  }

  /// Whether the first video stream uses an HDR transfer (HLG or PQ).
  Future<bool> _isHdrVideo(String path) async {
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final streams = session.getMediaInformation()?.getStreams() ?? const [];
      for (final stream in streams) {
        if (stream.getType() != 'video') continue;
        final transfer = stream.getAllProperties()?['color_transfer'];
        return transfer == 'arib-std-b67' || transfer == 'smpte2084';
      }
    } catch (e) {
      debugPrint('MediaWatermark: could not probe $path: $e');
    }
    return false;
  }

  /// Writes a reasonably sized logo PNG to temp for FFmpeg overlays.
  Future<String> _ensureLogoFile() async {
    if (_cachedLogoFilePath != null &&
        await File(_cachedLogoFilePath!).exists()) {
      return _cachedLogoFilePath!;
    }

    final decoded = img.decodeImage(_logoBytes);
    if (decoded == null) {
      throw StateError('Unable to decode watermark logo');
    }

    final prepared = decoded.width > options.maxLogoWidthForVideo
        ? img.copyResize(decoded, width: options.maxLogoWidthForVideo)
        : decoded;

    final path = p.join(
      Directory.systemTemp.path,
      '${options.tempFilePrefix}_logo.png',
    );
    await File(path).writeAsBytes(img.encodePng(prepared));
    _cachedLogoFilePath = path;
    return path;
  }
}

class _VideoEncodeAttempt {
  const _VideoEncodeAttempt({required this.toneMapHdr, required this.capFps});

  final bool toneMapHdr;
  final bool capFps;

  @override
  String toString() => 'toneMapHdr: $toneMapHdr, capFps: $capFps';
}
