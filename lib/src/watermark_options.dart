/// Layout and encoding options for [MediaWatermark].
class WatermarkOptions {
  const WatermarkOptions({
    this.logoWidthRatio = 0.12,
    this.marginRatio = 0.03,
    this.jpegQuality = 88,
    this.tempFilePrefix = 'media_watermark',
    this.maxLogoWidthForVideo = 400,
    this.minLogoWidth = 48,
    this.maxLogoWidth = 280,
    this.minMargin = 8,
    this.maxMargin = 48,
    this.maxVideoDimension = 1920,
    this.maxVideoFrameRate = 30,
  });

  /// Logo width as a fraction of media width.
  final double logoWidthRatio;

  /// Edge padding as a fraction of media width.
  final double marginRatio;

  /// JPEG output quality for stamped photos (1-100).
  final int jpegQuality;

  /// Prefix for temporary output files written to the system temp directory.
  final String tempFilePrefix;

  /// Maximum logo width in pixels when preparing the logo file for FFmpeg.
  final int maxLogoWidthForVideo;

  /// Lower bound for scaled logo width on photos.
  final int minLogoWidth;

  /// Upper bound for scaled logo width on photos.
  final int maxLogoWidth;

  /// Lower bound for photo margin in pixels.
  final int minMargin;

  /// Upper bound for photo margin in pixels.
  final int maxMargin;

  /// Longest side, in pixels, of re-encoded videos (larger ones are scaled
  /// down; 1920 means 1080p for 16:9 and 9:16 footage).
  final int maxVideoDimension;

  /// Highest frame rate of re-encoded videos; slower videos keep their rate.
  final int maxVideoFrameRate;
}
