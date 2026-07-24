import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:media_watermark/media_watermark.dart';

void main() {
  group('MediaWatermark', () {
    late Uint8List logoBytes;
    late String sourcePhotoPath;

    setUp(() async {
      final logo = img.Image(width: 100, height: 40);
      img.fill(logo, color: img.ColorRgba8(255, 0, 0, 200));
      logoBytes = Uint8List.fromList(img.encodePng(logo));

      final photo = img.Image(width: 400, height: 300);
      img.fill(photo, color: img.ColorRgba8(0, 128, 255, 255));
      sourcePhotoPath = '${Directory.systemTemp.path}/media_watermark_test.jpg';
      await File(sourcePhotoPath).writeAsBytes(img.encodeJpg(photo));
    });

    tearDown(() async {
      final source = File(sourcePhotoPath);
      if (await source.exists()) {
        await source.delete();
      }
    });

    test('fromBytes stamps a photo and returns a new file path', () async {
      final watermark = MediaWatermark.fromBytes(logoBytes);
      final outputPath = await watermark.stampPhoto(sourcePhotoPath);

      expect(outputPath, isNot(sourcePhotoPath));
      expect(await File(outputPath).exists(), isTrue);
      await File(outputPath).delete();
    });

    test('returns original path when photo cannot be decoded', () async {
      final invalidPath =
          '${Directory.systemTemp.path}/media_watermark_invalid.bin';
      await File(invalidPath).writeAsBytes([1, 2, 3]);

      final watermark = MediaWatermark.fromBytes(logoBytes);
      final outputPath = await watermark.stampPhoto(invalidPath);

      expect(outputPath, invalidPath);
      await File(invalidPath).delete();
    });

    test('WatermarkOptions uses expected defaults', () {
      const options = WatermarkOptions();

      expect(options.logoWidthRatio, 0.12);
      expect(options.marginRatio, 0.03);
      expect(options.jpegQuality, 88);
    });
  });
}
