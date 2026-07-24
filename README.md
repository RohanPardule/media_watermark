# media_watermark

Flutter package to overlay a logo watermark on photos and videos before upload.

- **Photos**: composited with the [`image`](https://pub.dev/packages/image) package.
- **Videos**: overlaid with FFmpeg via [`ffmpeg_kit_flutter_new`](https://pub.dev/packages/ffmpeg_kit_flutter_new).

The logo is placed in the bottom-left corner by default, scaled to about 12% of media width with a 3% margin.

## Installation

```yaml
dependencies:
  media_watermark: ^1.0.0
```

For local development:

```yaml
dependencies:
  media_watermark:
    path: ../media_watermark_package
```

## Usage

Load your logo once, then stamp media before upload:

```dart
import 'package:media_watermark/media_watermark.dart';

final watermark = await MediaWatermark.fromAsset(
  'assets/images/my_logo.png',
);

final photoPath = await watermark.stampPhoto('/path/to/photo.jpg');
final videoPath = await watermark.stampVideo('/path/to/video.mp4');
```

You can also load the logo from bytes or a file:

```dart
final fromFile = await MediaWatermark.fromFile('/path/to/logo.png');
final fromBytes = MediaWatermark.fromBytes(logoBytes);
```

Customize sizing and output:

```dart
final watermark = await MediaWatermark.fromAsset(
  'assets/images/my_logo.png',
  options: const WatermarkOptions(
    logoWidthRatio: 0.15,
    marginRatio: 0.04,
    jpegQuality: 90,
    tempFilePrefix: 'myapp_wm',
  ),
);
```

On failure, `stampPhoto` and `stampVideo` return the original source path so uploads can continue without blocking the user.

## Platform notes

- Photo watermarking works on all platforms supported by Flutter.
- Video watermarking requires FFmpeg native binaries provided by `ffmpeg_kit_flutter_new` (Android and iOS).

## Publishing

```bash
flutter pub publish --dry-run
flutter pub publish
```

## License

MIT
