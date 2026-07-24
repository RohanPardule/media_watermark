import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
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

  /// Overlays the logo on a video via FFmpeg. Returns the original path on failure.
  Future<String> stampVideo(String sourcePath) async {
    try {
      final logoPath = await _ensureLogoFile();
      final outPath = p.join(
        Directory.systemTemp.path,
        '${options.tempFilePrefix}_${DateTime.now().millisecondsSinceEpoch}.mp4',
      );

      final filter =
          '[1:v][0:v]scale2ref=w=iw*${options.logoWidthRatio}:h=ow/mdar[wm][base];'
          '[base][wm]overlay=x=W*${options.marginRatio}:y=H-h-H*${options.marginRatio}:format=auto';

      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        sourcePath,
        '-i',
        logoPath,
        '-filter_complex',
        filter,
        '-c:v',
        'libx264',
        '-preset',
        'veryfast',
        '-crf',
        '23',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-movflags',
        '+faststart',
        outPath,
      ]);

      final returnCode = await session.getReturnCode();
      if (ReturnCode.isSuccess(returnCode) && await File(outPath).exists()) {
        return outPath;
      }

      final failLogs = await session.getAllLogsAsString();
      debugPrint('MediaWatermark.stampVideo ffmpeg failed: $failLogs');
      return sourcePath;
    } catch (e, st) {
      debugPrint('MediaWatermark.stampVideo failed: $e\n$st');
      return sourcePath;
    }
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
