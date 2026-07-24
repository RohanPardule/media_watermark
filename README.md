# media_watermark

A lightweight Flutter package for baking a logo watermark into photos and videos before upload.

Use it when your app needs to brand user-generated media — for example, news posts, social uploads, or UGC workflows — without building custom image compositing or FFmpeg pipelines.

## Features

- **Photo watermarking** — composites a PNG/JPEG logo onto images using pure Dart (`image` package)
- **Video watermarking** — overlays a logo on videos via FFmpeg (`ffmpeg_kit_flutter_new`)
- **Bottom-left placement** — logo scaled to ~12% of media width with a ~3% margin (configurable)
- **Flexible logo sources** — load from assets, files, or raw bytes
- **Graceful fallback** — returns the original file path if stamping fails, so uploads are not blocked
- **EXIF-aware photos** — respects image orientation before compositing

## Platform support

| Feature | Android | iOS | Web | Desktop |
|---------|---------|-----|-----|---------|
| `stampPhoto` | ✅ | ✅ | ✅ | ✅ |
| `stampVideo` | ✅ | ✅ | ❌ | ❌ |

Video watermarking depends on native FFmpeg binaries bundled by `ffmpeg_kit_flutter_new`.

## Installation

Add to `pubspec.yaml`:

```yaml
dependencies:
  media_watermark: ^1.0.0
```

If you are developing the package locally:

```yaml
dependencies:
  media_watermark:
    path: ../media_watermark_package
```

Then run:

```bash
flutter pub get
```

### Asset setup

When loading the logo from your app bundle, declare it in your app's `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/images/my_logo.png
```

Use a PNG with transparency for best results on photos and videos.

## Quick start

```dart
import 'package:media_watermark/media_watermark.dart';

// Create once and reuse across uploads.
final watermark = await MediaWatermark.fromAsset(
  'assets/images/my_logo.png',
);

final stampedPhoto = await watermark.stampPhoto('/path/to/photo.jpg');
final stampedVideo = await watermark.stampVideo('/path/to/video.mp4');
```

## Usage

### Load a logo

```dart
// From Flutter assets (most common)
final watermark = await MediaWatermark.fromAsset('assets/images/logo.png');

// From filesystem
final watermark = await MediaWatermark.fromFile('/path/to/logo.png');

// From bytes (e.g. downloaded or generated)
final watermark = MediaWatermark.fromBytes(logoBytes);
```

### Stamp media

```dart
// Photos — output is a new JPEG in the system temp directory
final outputPath = await watermark.stampPhoto(sourcePhotoPath);

// Videos — output is a new MP4 in the system temp directory
final outputPath = await watermark.stampVideo(sourceVideoPath);

// Alias for photo stamping
final outputPath = await watermark.stampBottomLeft(sourcePhotoPath);
```

### Upload workflow example

Typical pattern before sending media to your API:

```dart
Future<List<String>> prepareMediaForUpload({
  required MediaWatermark watermark,
  required List<({String path, bool isVideo, bool isAudio})> items,
}) async {
  final paths = <String>[];

  for (final item in items) {
    if (item.isAudio) {
      paths.add(item.path);
      continue;
    }

    if (item.isVideo) {
      paths.add(await watermark.stampVideo(item.path));
    } else {
      paths.add(await watermark.stampPhoto(item.path));
    }
  }

  return paths;
}
```

### Reuse a single instance

`MediaWatermark` caches the prepared logo file for video processing. Create one instance per logo and reuse it across multiple stamps:

```dart
class WatermarkService {
  WatermarkService._();
  static final WatermarkService instance = WatermarkService._();

  MediaWatermark? _watermark;

  Future<MediaWatermark> get watermark async {
    _watermark ??= await MediaWatermark.fromAsset(
      'assets/images/my_logo.png',
      options: const WatermarkOptions(
        tempFilePrefix: 'myapp_wm',
      ),
    );
    return _watermark!;
  }
}
```

## Configuration

Pass `WatermarkOptions` when creating a `MediaWatermark` instance:

```dart
final watermark = await MediaWatermark.fromAsset(
  'assets/images/my_logo.png',
  options: const WatermarkOptions(
    logoWidthRatio: 0.15,   // logo width as fraction of media width
    marginRatio: 0.04,      // padding from edges
    jpegQuality: 90,        // photo output quality (1–100)
    tempFilePrefix: 'myapp_wm',
  ),
);
```

### Options reference

| Option | Default | Description |
|--------|---------|-------------|
| `logoWidthRatio` | `0.12` | Logo width as a fraction of media width |
| `marginRatio` | `0.03` | Edge padding as a fraction of media width |
| `jpegQuality` | `88` | JPEG quality for stamped photos |
| `tempFilePrefix` | `media_watermark` | Prefix for temp output files |
| `maxLogoWidthForVideo` | `400` | Max logo width in px for FFmpeg prep |
| `minLogoWidth` | `48` | Minimum scaled logo width for photos |
| `maxLogoWidth` | `280` | Maximum scaled logo width for photos |
| `minMargin` | `8` | Minimum photo margin in pixels |
| `maxMargin` | `48` | Maximum photo margin in pixels |

## Behavior notes

### Output files

- Stamped photos are written as JPEG to the system temp directory.
- Stamped videos are written as H.264 MP4 with AAC audio.
- Output filenames include a timestamp to avoid collisions.

### Error handling

If decoding, compositing, or FFmpeg fails, the original `sourcePath` is returned. Errors are logged via `debugPrint` in debug builds. Your upload flow can compare paths to detect whether stamping succeeded:

```dart
final result = await watermark.stampPhoto(sourcePath);
final wasStamped = result != sourcePath;
```

### Logo recommendations

- Prefer PNG with an alpha channel.
- Very large source logos are downscaled automatically for video processing.
- Keep the logo simple; small overlays read better on mobile screens.

## Requirements

- Dart SDK `^3.5.0`
- Flutter `>=3.24.0`

## Dependencies

- [`image`](https://pub.dev/packages/image) — photo compositing
- [`ffmpeg_kit_flutter_new`](https://pub.dev/packages/ffmpeg_kit_flutter_new) — video overlay
- [`path`](https://pub.dev/packages/path) — temp file paths

## License

MIT — see [LICENSE](LICENSE).
