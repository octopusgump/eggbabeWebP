import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ConversionProfile: String, CaseIterable, Identifiable, Sendable {
  case balanced
  case compact
  case quality88
  case fidelity

  public var id: String { rawValue }

  public static let defaultProfile: ConversionProfile = .balanced

  public static let selectorOrder: [ConversionProfile] = [
    .compact, .balanced, .quality88, .fidelity,
  ]

  public var qualityLabel: String {
    switch self {
    case .compact: "Q75"
    case .balanced: "Q82"
    case .quality88: "Q88"
    case .fidelity: "Q92"
    }
  }

  public var qualityValue: Int {
    switch self {
    case .compact: 75
    case .balanced: 82
    case .quality88: 88
    case .fidelity: 92
    }
  }

  public var title: String {
    switch self {
    case .balanced: "小程序推荐"
    case .compact: "更省空间"
    case .quality88: "均衡画质"
    case .fidelity: "高保真"
    }
  }

  public var detail: String {
    switch self {
    case .balanced: "使用 Q82 有损压缩；超过 450 KB 会自动优化，透明通道会保留。"
    case .compact: "使用 Q75 有损压缩，优先减小体积；透明通道会保留。"
    case .quality88: "使用 Q88 有损压缩，优先保留细节；透明通道会保留。"
    case .fidelity: "场景图使用 Q92，透明素材完全无损。"
    }
  }

  public var targetFileSize: Int64? {
    switch self {
    case .balanced: 450_000
    case .compact: 350_000
    case .quality88, .fidelity: nil
    }
  }

  public var maximumFileSize: Int64? {
    switch self {
    case .balanced, .compact: 500_000
    case .quality88, .fidelity: nil
    }
  }
}

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
  case webP
  case jpeg
  case png

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .webP: "WebP"
    case .jpeg: "JPEG"
    case .png: "PNG"
    }
  }

  public var fileExtension: String {
    switch self {
    case .webP: "webp"
    case .jpeg: "jpg"
    case .png: "png"
    }
  }

  public var systemImage: String {
    switch self {
    case .webP: "sparkles.rectangle.stack"
    case .jpeg: "photo"
    case .png: "checkerboard.rectangle"
    }
  }

  public var summary: String {
    switch self {
    case .webP: "体积更小，支持透明"
    case .jpeg: "照片兼容性最好"
    case .png: "无损保留像素与透明"
    }
  }

  public var supportsQualitySelection: Bool { self != .png }

  public func profileDetail(_ profile: ConversionProfile) -> String {
    switch self {
    case .webP:
      return profile.detail
    case .jpeg:
      let suffix = profile.targetFileSize == nil ? "" : "；大图会继续优化体积"
      return "使用 JPEG Q\(profile.qualityValue) 有损压缩\(suffix)。透明区域会铺成白色。"
    case .png:
      return "PNG 使用无损重新编码并移除非必要元数据；不会降低画质，质量档位不适用。"
    }
  }
}

public struct PixelSize: Sendable, Equatable {
  public let width: Int
  public let height: Int

  public init(width: Int, height: Int) {
    self.width = width
    self.height = height
  }

  public static let miniProgramPanorama = PixelSize(width: 2823, height: 1672)
}

public enum OutputLayout: String, CaseIterable, Identifiable, Sendable {
  case original
  case miniProgramPanorama

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .original: "保持原尺寸"
    case .miniProgramPanorama: "小程序三屏全景"
    }
  }

  public var shortLabel: String {
    switch self {
    case .original: "原尺寸"
    case .miniProgramPanorama: "2823 × 1672"
    }
  }

  public var detail: String {
    switch self {
    case .original:
      "只转换格式与压缩体积，不改变图片尺寸或透明通道。"
    case .miniProgramPanorama:
      "完整保留原画面，智能补充上下或左右缺少的区域，输出 2823 × 1672 不透明图片。"
    }
  }

  public var targetSize: PixelSize? {
    switch self {
    case .original: nil
    case .miniProgramPanorama: .miniProgramPanorama
    }
  }
}

public struct SmartFillGeometry: Sendable, Equatable {
  public let targetSize: PixelSize
  public let fittedWidth: Int
  public let fittedHeight: Int
  public let horizontalPadding: Int
  public let verticalPadding: Int

  public static func plan(inputSize: PixelSize, targetSize: PixelSize) -> SmartFillGeometry {
    guard inputSize.width > 0, inputSize.height > 0,
      targetSize.width > 0, targetSize.height > 0
    else {
      return SmartFillGeometry(
        targetSize: targetSize,
        fittedWidth: 0,
        fittedHeight: 0,
        horizontalPadding: 0,
        verticalPadding: 0
      )
    }

    let scale = min(
      Double(targetSize.width) / Double(inputSize.width),
      Double(targetSize.height) / Double(inputSize.height)
    )
    let fittedWidth = min(targetSize.width, Int((Double(inputSize.width) * scale).rounded()))
    let fittedHeight = min(targetSize.height, Int((Double(inputSize.height) * scale).rounded()))
    return SmartFillGeometry(
      targetSize: targetSize,
      fittedWidth: fittedWidth,
      fittedHeight: fittedHeight,
      horizontalPadding: max(0, targetSize.width - fittedWidth),
      verticalPadding: max(0, targetSize.height - fittedHeight)
    )
  }
}

public struct ImageMetadata: Sendable, Equatable {
  public let width: Int
  public let height: Int
  public let hasAlpha: Bool
  public let hasAlphaChannel: Bool
  public let fileSize: Int64

  public init(
    width: Int,
    height: Int,
    hasAlpha: Bool,
    fileSize: Int64,
    hasAlphaChannel: Bool? = nil
  ) {
    self.width = width
    self.height = height
    self.hasAlpha = hasAlpha
    self.hasAlphaChannel = hasAlphaChannel ?? hasAlpha
    self.fileSize = fileSize
  }
}

public enum ImageInspectionError: LocalizedError {
  case unreadable(URL)
  case missingDimensions(URL)

  public var errorDescription: String? {
    switch self {
    case .unreadable(let url): "无法读取图片：\(url.lastPathComponent)"
    case .missingDimensions(let url): "无法获取图片尺寸：\(url.lastPathComponent)"
    }
  }
}

public enum ImageInspector {
  public static func inspect(_ url: URL) throws -> ImageMetadata {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    else {
      throw ImageInspectionError.unreadable(url)
    }

    guard let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
      let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
    else {
      throw ImageInspectionError.missingDimensions(url)
    }

    guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
      throw ImageInspectionError.unreadable(url)
    }

    let hasAlphaChannel =
      (properties[kCGImagePropertyHasAlpha] as? NSNumber)?.boolValue
      ?? imageHasAlphaChannel(image)
    let hasAlpha = hasAlphaChannel && containsTransparentPixels(image)
    let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init) ?? 0
    return ImageMetadata(
      width: width,
      height: height,
      hasAlpha: hasAlpha,
      fileSize: fileSize,
      hasAlphaChannel: hasAlphaChannel
    )
  }

  private static func imageHasAlphaChannel(_ image: CGImage) -> Bool {
    switch image.alphaInfo {
    case .premultipliedLast, .premultipliedFirst, .last, .first, .alphaOnly:
      true
    case .none, .noneSkipLast, .noneSkipFirst:
      false
    @unknown default:
      true
    }
  }

  private static func containsTransparentPixels(_ image: CGImage) -> Bool {
    let width = image.width
    let height = image.height
    guard width > 0, height > 0, width <= Int.max / 4 else { return true }
    let bytesPerRow = width * 4
    guard height <= Int.max / bytesPerRow else { return true }

    var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
    return pixels.withUnsafeMutableBytes { buffer in
      guard
        let context = CGContext(
          data: buffer.baseAddress,
          width: width,
          height: height,
          bitsPerComponent: 8,
          bytesPerRow: bytesPerRow,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        )
      else {
        return true
      }

      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      for alphaOffset in stride(from: 3, to: buffer.count, by: 4) {
        if buffer[alphaOffset] < 255 { return true }
      }
      return false
    }
  }
}

public enum SmartFillError: LocalizedError {
  case unreadable(URL)
  case renderingFailed
  case writeFailed(URL)

  public var errorDescription: String? {
    switch self {
    case .unreadable(let url): "无法为图片补边：\(url.lastPathComponent)"
    case .renderingFailed: "智能补边渲染失败。"
    case .writeFailed(let url): "无法写入智能补边图片：\(url.lastPathComponent)"
    }
  }
}

public enum SmartFillRenderer {
  public static func render(
    inputURL: URL,
    outputURL: URL,
    targetSize: PixelSize = .miniProgramPanorama
  ) throws -> ImageMetadata {
    let rendered = try renderedImage(inputURL: inputURL, targetSize: targetSize)
    guard
      let destination = CGImageDestinationCreateWithURL(
        outputURL as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
      )
    else {
      throw SmartFillError.writeFailed(outputURL)
    }
    CGImageDestinationAddImage(destination, rendered, nil)
    guard CGImageDestinationFinalize(destination) else {
      throw SmartFillError.writeFailed(outputURL)
    }
    return try ImageInspector.inspect(outputURL)
  }

  public static func renderedImage(
    inputURL: URL,
    targetSize: PixelSize = .miniProgramPanorama
  ) throws -> CGImage {
    guard
      let imageSource = CGImageSourceCreateWithURL(inputURL as CFURL, nil),
      let source = CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
    else {
      throw SmartFillError.unreadable(inputURL)
    }
    let targetRect = CGRect(
      x: 0,
      y: 0,
      width: targetSize.width,
      height: targetSize.height
    )
    guard let context = opaqueContext(size: targetSize) else {
      throw SmartFillError.renderingFailed
    }

    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(targetRect)
    let plan = SmartFillGeometry.plan(
      inputSize: PixelSize(width: source.width, height: source.height),
      targetSize: targetSize
    )
    let paddingFraction = max(
      CGFloat(plan.horizontalPadding) / max(1, targetRect.width),
      CGFloat(plan.verticalPadding) / max(1, targetRect.height)
    )
    if paddingFraction <= 0.12 {
      let fitted = try fittedImage(
        source,
        size: PixelSize(width: plan.fittedWidth, height: plan.fittedHeight)
      )
      drawProtectedCenter(fitted, in: targetRect, on: context)
    } else {
      try drawSoftBackground(source, in: targetRect, on: context)
      let sourceSize = CGSize(width: source.width, height: source.height)
      let fittedRect = aspectRect(source: sourceSize, target: targetRect, fill: false)
      drawMirroredEdges(source, fitted: fittedRect, target: targetRect, on: context)
      context.interpolationQuality = .high
      context.draw(source, in: fittedRect)
    }

    guard let rendered = context.makeImage() else {
      throw SmartFillError.renderingFailed
    }
    return rendered
  }

  private static func opaqueContext(size: PixelSize) -> CGContext? {
    guard size.width > 0, size.height > 0 else { return nil }
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
      | CGImageAlphaInfo.noneSkipLast.rawValue
    return CGContext(
      data: nil,
      width: size.width,
      height: size.height,
      bitsPerComponent: 8,
      bytesPerRow: size.width * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: bitmapInfo
    )
  }

  private static func fittedImage(_ source: CGImage, size: PixelSize) throws -> CGImage {
    guard let context = opaqueContext(size: size) else {
      throw SmartFillError.renderingFailed
    }
    let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(rect)
    context.interpolationQuality = .high
    context.draw(source, in: rect)
    guard let image = context.makeImage() else {
      throw SmartFillError.renderingFailed
    }
    return image
  }

  private static func drawProtectedCenter(
    _ image: CGImage,
    in target: CGRect,
    on context: CGContext
  ) {
    let sourceWidth = CGFloat(image.width)
    let sourceHeight = CGFloat(image.height)
    let horizontalExtra = max(0, target.width - sourceWidth)
    let verticalExtra = max(0, target.height - sourceHeight)
    context.interpolationQuality = .high

    if verticalExtra >= horizontalExtra, verticalExtra > 0.5 {
      let band = max(1, (sourceHeight * 0.19).rounded())
      let middle = max(1, sourceHeight - band * 2)
      let lowerOutput = band + floor(verticalExtra / 2)
      let upperOutput = band + ceil(verticalExtra / 2)
      let x = target.midX - sourceWidth / 2

      context.saveGState()
      context.clip(to: CGRect(x: x, y: target.minY, width: sourceWidth, height: lowerOutput))
      let lowerScale = lowerOutput / band
      context.draw(
        image,
        in: CGRect(x: x, y: target.minY, width: sourceWidth, height: sourceHeight * lowerScale)
      )
      context.restoreGState()

      context.saveGState()
      context.clip(
        to: CGRect(x: x, y: target.minY + lowerOutput, width: sourceWidth, height: middle)
      )
      context.draw(
        image,
        in: CGRect(x: x, y: target.minY + lowerOutput - band, width: sourceWidth, height: sourceHeight)
      )
      context.restoreGState()

      context.saveGState()
      let upperStart = target.maxY - upperOutput
      context.clip(to: CGRect(x: x, y: upperStart, width: sourceWidth, height: upperOutput))
      let upperScale = upperOutput / band
      context.draw(
        image,
        in: CGRect(
          x: x,
          y: target.maxY - sourceHeight * upperScale,
          width: sourceWidth,
          height: sourceHeight * upperScale
        )
      )
      context.restoreGState()
      return
    }

    if horizontalExtra > 0.5 {
      let band = max(1, (sourceWidth * 0.19).rounded())
      let middle = max(1, sourceWidth - band * 2)
      let leftOutput = band + floor(horizontalExtra / 2)
      let rightOutput = band + ceil(horizontalExtra / 2)
      let y = target.midY - sourceHeight / 2

      context.saveGState()
      context.clip(to: CGRect(x: target.minX, y: y, width: leftOutput, height: sourceHeight))
      let leftScale = leftOutput / band
      context.draw(
        image,
        in: CGRect(x: target.minX, y: y, width: sourceWidth * leftScale, height: sourceHeight)
      )
      context.restoreGState()

      context.saveGState()
      context.clip(
        to: CGRect(x: target.minX + leftOutput, y: y, width: middle, height: sourceHeight)
      )
      context.draw(
        image,
        in: CGRect(x: target.minX + leftOutput - band, y: y, width: sourceWidth, height: sourceHeight)
      )
      context.restoreGState()

      context.saveGState()
      let rightStart = target.maxX - rightOutput
      context.clip(to: CGRect(x: rightStart, y: y, width: rightOutput, height: sourceHeight))
      let rightScale = rightOutput / band
      context.draw(
        image,
        in: CGRect(
          x: target.maxX - sourceWidth * rightScale,
          y: y,
          width: sourceWidth * rightScale,
          height: sourceHeight
        )
      )
      context.restoreGState()
      return
    }

    context.draw(
      image,
      in: CGRect(
        x: target.midX - sourceWidth / 2,
        y: target.midY - sourceHeight / 2,
        width: sourceWidth,
        height: sourceHeight
      )
    )
  }

  private static func drawSoftBackground(
    _ image: CGImage,
    in target: CGRect,
    on context: CGContext
  ) throws {
    let reduction: CGFloat = 18
    let previewSize = PixelSize(
      width: max(24, Int((target.width / reduction).rounded())),
      height: max(24, Int((target.height / reduction).rounded()))
    )
    guard let previewContext = opaqueContext(size: previewSize) else {
      throw SmartFillError.renderingFailed
    }
    let previewRect = CGRect(x: 0, y: 0, width: previewSize.width, height: previewSize.height)
    previewContext.setFillColor(CGColor(gray: 1, alpha: 1))
    previewContext.fill(previewRect)
    previewContext.interpolationQuality = .high
    previewContext.draw(
      image,
      in: aspectRect(
        source: CGSize(width: image.width, height: image.height),
        target: previewRect,
        fill: true
      )
    )
    guard let preview = previewContext.makeImage() else {
      throw SmartFillError.renderingFailed
    }
    context.interpolationQuality = .high
    context.draw(preview, in: target)
  }

  private static func drawMirroredEdges(
    _ image: CGImage,
    fitted: CGRect,
    target: CGRect,
    on context: CGContext
  ) {
    context.interpolationQuality = .high

    if fitted.minY > target.minY + 0.5 {
      context.saveGState()
      context.clip(
        to: CGRect(
          x: target.minX,
          y: target.minY,
          width: target.width,
          height: fitted.minY - target.minY
        )
      )
      context.translateBy(x: 0, y: fitted.minY * 2)
      context.scaleBy(x: 1, y: -1)
      context.draw(image, in: fitted)
      context.restoreGState()
    }

    if fitted.maxY < target.maxY - 0.5 {
      context.saveGState()
      context.clip(
        to: CGRect(
          x: target.minX,
          y: fitted.maxY,
          width: target.width,
          height: target.maxY - fitted.maxY
        )
      )
      context.translateBy(x: 0, y: fitted.maxY * 2)
      context.scaleBy(x: 1, y: -1)
      context.draw(image, in: fitted)
      context.restoreGState()
    }

    if fitted.minX > target.minX + 0.5 {
      context.saveGState()
      context.clip(
        to: CGRect(
          x: target.minX,
          y: target.minY,
          width: fitted.minX - target.minX,
          height: target.height
        )
      )
      context.translateBy(x: fitted.minX * 2, y: 0)
      context.scaleBy(x: -1, y: 1)
      context.draw(image, in: fitted)
      context.restoreGState()
    }

    if fitted.maxX < target.maxX - 0.5 {
      context.saveGState()
      context.clip(
        to: CGRect(
          x: fitted.maxX,
          y: target.minY,
          width: target.maxX - fitted.maxX,
          height: target.height
        )
      )
      context.translateBy(x: fitted.maxX * 2, y: 0)
      context.scaleBy(x: -1, y: 1)
      context.draw(image, in: fitted)
      context.restoreGState()
    }
  }

  private static func aspectRect(source: CGSize, target: CGRect, fill: Bool) -> CGRect {
    guard source.width > 0, source.height > 0 else { return target }
    let widthScale = target.width / source.width
    let heightScale = target.height / source.height
    let scale = fill ? max(widthScale, heightScale) : min(widthScale, heightScale)
    let size = CGSize(width: source.width * scale, height: source.height * scale)
    return CGRect(
      x: target.midX - size.width / 2,
      y: target.midY - size.height / 2,
      width: size.width,
      height: size.height
    )
  }
}

public enum ImageScanner {
  public static let supportedExtensions: Set<String> = ["png", "jpg", "jpeg"]

  public static func supports(_ url: URL) -> Bool {
    supportedExtensions.contains(url.pathExtension.lowercased())
  }

  public static func files(in directory: URL, includeSubfolders: Bool) throws -> [URL] {
    let manager = FileManager.default
    let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isHiddenKey]
    let urls: [URL]

    if includeSubfolders {
      guard
        let enumerator = manager.enumerator(
          at: directory,
          includingPropertiesForKeys: keys,
          options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
      else { return [] }
      urls = enumerator.compactMap { $0 as? URL }
    } else {
      urls = try manager.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: keys,
        options: [.skipsHiddenFiles]
      )
    }

    return
      urls
      .filter(supports)
      .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
      .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
  }
}

public struct ConversionRequest: Sendable {
  public let inputURL: URL
  public let outputURL: URL
  public let inputMetadata: ImageMetadata
  public let profile: ConversionProfile
  public let outputLayout: OutputLayout
  public let outputFormat: OutputFormat

  public init(
    inputURL: URL,
    outputURL: URL,
    inputMetadata: ImageMetadata,
    profile: ConversionProfile,
    outputLayout: OutputLayout = .original,
    outputFormat: OutputFormat = .webP
  ) {
    self.inputURL = inputURL
    self.outputURL = outputURL
    self.inputMetadata = inputMetadata
    self.profile = profile
    self.outputLayout = outputLayout
    self.outputFormat = outputFormat
  }
}

public enum ConversionStatus: Sendable, Equatable {
  case converted
  case skippedExisting
}

public struct ConversionOutcome: Sendable, Equatable {
  public let status: ConversionStatus
  public let outputSize: Int64

  public init(status: ConversionStatus, outputSize: Int64) {
    self.status = status
    self.outputSize = outputSize
  }
}

public enum WebPConversionError: LocalizedError {
  case encoderNotFound
  case encoderFailed(String)
  case invalidOutput(String)
  case alphaLost

  public var errorDescription: String? {
    switch self {
    case .encoderNotFound:
      "找不到 cwebp。请先安装 WebP 工具。"
    case .encoderFailed(let message):
      message.isEmpty ? "cwebp 转换失败。" : "cwebp 转换失败：\(message)"
    case .invalidOutput(let message):
      "输出校验失败：\(message)"
    case .alphaLost:
      "输出校验失败：透明通道未保留。"
    }
  }
}

public enum WebPConverter {
  public static func locateEncoder() -> URL? {
    [
      "/opt/homebrew/bin/cwebp",
      "/usr/local/bin/cwebp",
      "/usr/bin/cwebp",
    ]
    .map(URL.init(fileURLWithPath:))
    .first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }

  public static func arguments(
    profile: ConversionProfile,
    hasAlpha: Bool,
    inputPath: String,
    outputPath: String,
    targetBytes: Int64? = nil
  ) -> [String] {
    let options: [String]

    switch (profile, hasAlpha) {
    case (.fidelity, true):
      options = ["-lossless", "-z", "6", "-exact", "-quiet"]
    default:
      let quality = profile.qualityValue

      var lossyOptions = ["-preset", "picture"]
      if let targetBytes {
        lossyOptions += [
          "-size", String(targetBytes), "-pass", "10", "-qrange", "40", String(quality),
        ]
      } else {
        lossyOptions += ["-q", String(quality)]
      }
      lossyOptions += ["-m", "6", "-mt", "-sharp_yuv"]
      if hasAlpha {
        lossyOptions += ["-alpha_q", "100"]
      }
      lossyOptions += ["-quiet"]
      options = lossyOptions
    }

    return options + [inputPath, "-o", outputPath]
  }

  public static func outputURL(
    for input: URL,
    relativeTo base: URL,
    inside destination: URL,
    format: OutputFormat = .webP
  ) -> URL
  {
    let basePath = base.standardizedFileURL.path
    let inputPath = input.standardizedFileURL.path
    let relativePath: String

    if inputPath.hasPrefix(basePath + "/") {
      relativePath = String(inputPath.dropFirst(basePath.count + 1))
    } else {
      relativePath = input.lastPathComponent
    }

    let outputPath =
      (relativePath as NSString).deletingPathExtension + "." + format.fileExtension
    return destination.appendingPathComponent(outputPath, isDirectory: false)
  }

  public static func spaceSavingPercent(inputBytes: Int64, outputBytes: Int64) -> Int? {
    guard inputBytes > 0, outputBytes >= 0 else { return nil }
    return Int(((Double(inputBytes - outputBytes) / Double(inputBytes)) * 100).rounded())
  }

  public static func convert(_ request: ConversionRequest, using encoderURL: URL) throws
    -> ConversionOutcome
  {
    guard request.outputFormat == .webP else {
      throw WebPConversionError.invalidOutput("cwebp 只能生成 WebP。")
    }
    let manager = FileManager.default

    if manager.fileExists(atPath: request.outputURL.path) {
      let size =
        try request.outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init) ?? 0
      return ConversionOutcome(status: .skippedExisting, outputSize: size)
    }

    let parent = request.outputURL.deletingLastPathComponent()
    try manager.createDirectory(at: parent, withIntermediateDirectories: true)

    let temporaryURL = parent.appendingPathComponent(
      ".\(request.outputURL.deletingPathExtension().lastPathComponent).\(UUID().uuidString).part.webp"
    )
    let preparedInputURL = parent.appendingPathComponent(
      ".\(request.outputURL.deletingPathExtension().lastPathComponent).\(UUID().uuidString).smart-fill.png"
    )

    defer {
      if manager.fileExists(atPath: temporaryURL.path) {
        try? manager.removeItem(at: temporaryURL)
      }
      if manager.fileExists(atPath: preparedInputURL.path) {
        try? manager.removeItem(at: preparedInputURL)
      }
    }

    let encoderInputURL: URL
    let encoderInputMetadata: ImageMetadata
    if let targetSize = request.outputLayout.targetSize {
      encoderInputMetadata = try SmartFillRenderer.render(
        inputURL: request.inputURL,
        outputURL: preparedInputURL,
        targetSize: targetSize
      )
      encoderInputURL = preparedInputURL
    } else {
      encoderInputMetadata = request.inputMetadata
      encoderInputURL = request.inputURL
    }

    try runEncoder(
      encoderURL: encoderURL,
      arguments: arguments(
        profile: request.profile,
        hasAlpha: encoderInputMetadata.hasAlpha,
        inputPath: encoderInputURL.path,
        outputPath: temporaryURL.path
      )
    )

    var outputMetadata = try ImageInspector.inspect(temporaryURL)
    if let targetBytes = request.profile.targetFileSize,
      outputMetadata.fileSize > targetBytes
    {
      try manager.removeItem(at: temporaryURL)
      try runEncoder(
        encoderURL: encoderURL,
        arguments: arguments(
          profile: request.profile,
          hasAlpha: encoderInputMetadata.hasAlpha,
          inputPath: encoderInputURL.path,
          outputPath: temporaryURL.path,
          targetBytes: targetBytes
        )
      )
      outputMetadata = try ImageInspector.inspect(temporaryURL)
    }

    let expectedSize = request.outputLayout.targetSize
      ?? PixelSize(width: request.inputMetadata.width, height: request.inputMetadata.height)
    guard outputMetadata.width == expectedSize.width,
      outputMetadata.height == expectedSize.height
    else {
      throw WebPConversionError.invalidOutput(
        "图片尺寸不是 \(expectedSize.width) × \(expectedSize.height)。"
      )
    }
    if request.outputLayout == .original && request.inputMetadata.hasAlpha && !outputMetadata.hasAlpha {
      throw WebPConversionError.alphaLost
    }
    if request.outputLayout == .miniProgramPanorama && outputMetadata.hasAlpha {
      throw WebPConversionError.invalidOutput("小程序三屏全景必须是不透明图片。")
    }
    guard outputMetadata.fileSize > 0 else {
      throw WebPConversionError.invalidOutput("文件为空。")
    }
    if let maximumBytes = request.profile.maximumFileSize,
      outputMetadata.fileSize > maximumBytes
    {
      throw WebPConversionError.invalidOutput(
        "无法在保留当前尺寸和透明通道的同时压缩到 500 KB 以下。"
      )
    }

    try manager.moveItem(at: temporaryURL, to: request.outputURL)
    return ConversionOutcome(status: .converted, outputSize: outputMetadata.fileSize)
  }

  private static func runEncoder(encoderURL: URL, arguments: [String]) throws {
    let process = Process()
    let errorPipe = Pipe()
    process.executableURL = encoderURL
    process.arguments = arguments
    process.standardError = errorPipe
    process.standardOutput = FileHandle.nullDevice

    try process.run()
    process.waitUntilExit()

    let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
    let errorText =
      String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
      ?? ""
    guard process.terminationStatus == 0 else {
      throw WebPConversionError.encoderFailed(errorText)
    }
  }
}

public enum ImageConversionError: LocalizedError {
  case webPEncoderMissing
  case unsupportedFormat
  case imageReadFailed
  case imageWriteFailed(String)
  case invalidOutput(String)

  public var errorDescription: String? {
    switch self {
    case .webPEncoderMissing:
      "找不到 cwebp。请先安装 WebP 工具。"
    case .unsupportedFormat:
      "不支持所选的输出格式。"
    case .imageReadFailed:
      "无法读取图片像素。"
    case .imageWriteFailed(let format):
      "无法写入 \(format) 图片。"
    case .invalidOutput(let message):
      "输出校验失败：\(message)"
    }
  }
}

public enum ImageConverter {
  public static func outputURL(
    for input: URL,
    relativeTo base: URL,
    inside destination: URL,
    format: OutputFormat
  ) -> URL {
    WebPConverter.outputURL(
      for: input,
      relativeTo: base,
      inside: destination,
      format: format
    )
  }

  public static func convert(
    _ request: ConversionRequest,
    webPEncoderURL: URL?
  ) throws -> ConversionOutcome {
    switch request.outputFormat {
    case .webP:
      guard let webPEncoderURL else { throw ImageConversionError.webPEncoderMissing }
      return try WebPConverter.convert(request, using: webPEncoderURL)
    case .jpeg, .png:
      return try RasterImageConverter.convert(request)
    }
  }
}

public enum RasterImageConverter {
  public static func convert(_ request: ConversionRequest) throws -> ConversionOutcome {
    guard request.outputFormat == .jpeg || request.outputFormat == .png else {
      throw ImageConversionError.unsupportedFormat
    }

    let manager = FileManager.default
    if manager.fileExists(atPath: request.outputURL.path) {
      let size =
        try request.outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init) ?? 0
      return ConversionOutcome(status: .skippedExisting, outputSize: size)
    }

    let parent = request.outputURL.deletingLastPathComponent()
    try manager.createDirectory(at: parent, withIntermediateDirectories: true)
    let basename = request.outputURL.deletingPathExtension().lastPathComponent
    let temporaryURL = parent.appendingPathComponent(
      ".\(basename).\(UUID().uuidString).part.\(request.outputFormat.fileExtension)"
    )
    let preparedInputURL = parent.appendingPathComponent(
      ".\(basename).\(UUID().uuidString).smart-fill.png"
    )

    defer {
      if manager.fileExists(atPath: temporaryURL.path) {
        try? manager.removeItem(at: temporaryURL)
      }
      if manager.fileExists(atPath: preparedInputURL.path) {
        try? manager.removeItem(at: preparedInputURL)
      }
    }

    let sourceURL: URL
    let sourceMetadata: ImageMetadata
    if let targetSize = request.outputLayout.targetSize {
      sourceMetadata = try SmartFillRenderer.render(
        inputURL: request.inputURL,
        outputURL: preparedInputURL,
        targetSize: targetSize
      )
      sourceURL = preparedInputURL
    } else {
      sourceURL = request.inputURL
      sourceMetadata = request.inputMetadata
    }

    guard
      let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else {
      throw ImageConversionError.imageReadFailed
    }

    let image: CGImage
    if request.outputFormat == .jpeg, sourceMetadata.hasAlpha {
      image = try opaqueImage(decoded)
    } else {
      image = decoded
    }

    let qualities: [Int]
    if request.outputFormat == .jpeg, request.profile.targetFileSize != nil {
      qualities = stride(from: request.profile.qualityValue, through: 40, by: -6).map { $0 }
    } else {
      qualities = [request.profile.qualityValue]
    }

    var outputMetadata: ImageMetadata?
    for quality in qualities {
      if manager.fileExists(atPath: temporaryURL.path) {
        try manager.removeItem(at: temporaryURL)
      }
      try encode(
        image,
        to: temporaryURL,
        format: request.outputFormat,
        quality: quality
      )
      let metadata = try ImageInspector.inspect(temporaryURL)
      outputMetadata = metadata
      guard let targetBytes = request.profile.targetFileSize else { break }
      if metadata.fileSize <= targetBytes { break }
    }

    guard let outputMetadata else {
      throw ImageConversionError.imageWriteFailed(request.outputFormat.title)
    }
    let expectedSize = request.outputLayout.targetSize
      ?? PixelSize(width: request.inputMetadata.width, height: request.inputMetadata.height)
    guard outputMetadata.width == expectedSize.width,
      outputMetadata.height == expectedSize.height
    else {
      throw ImageConversionError.invalidOutput(
        "图片尺寸不是 \(expectedSize.width) × \(expectedSize.height)。"
      )
    }
    if request.outputFormat == .png,
      request.outputLayout == .original,
      request.inputMetadata.hasAlpha,
      !outputMetadata.hasAlpha
    {
      throw ImageConversionError.invalidOutput("PNG 透明通道未保留。")
    }
    if request.outputFormat == .jpeg, outputMetadata.hasAlpha {
      throw ImageConversionError.invalidOutput("JPEG 不应包含透明通道。")
    }
    if request.outputLayout == .miniProgramPanorama, outputMetadata.hasAlpha {
      throw ImageConversionError.invalidOutput("小程序三屏全景必须是不透明图片。")
    }
    guard outputMetadata.fileSize > 0 else {
      throw ImageConversionError.invalidOutput("文件为空。")
    }
    if request.outputFormat == .jpeg,
      let maximumBytes = request.profile.maximumFileSize,
      outputMetadata.fileSize > maximumBytes
    {
      throw ImageConversionError.invalidOutput("无法在当前尺寸下压缩到 500 KB 以下。")
    }

    try manager.moveItem(at: temporaryURL, to: request.outputURL)
    return ConversionOutcome(status: .converted, outputSize: outputMetadata.fileSize)
  }

  private static func encode(
    _ image: CGImage,
    to url: URL,
    format: OutputFormat,
    quality: Int
  ) throws {
    let type: UTType
    switch format {
    case .jpeg: type = .jpeg
    case .png: type = .png
    case .webP: throw ImageConversionError.unsupportedFormat
    }
    guard
      let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        type.identifier as CFString,
        1,
        nil
      )
    else {
      throw ImageConversionError.imageWriteFailed(format.title)
    }

    let properties: CFDictionary?
    if format == .jpeg {
      properties = [
        kCGImageDestinationLossyCompressionQuality: Double(quality) / 100.0
      ] as CFDictionary
    } else {
      properties = nil
    }
    CGImageDestinationAddImage(destination, image, properties)
    guard CGImageDestinationFinalize(destination) else {
      throw ImageConversionError.imageWriteFailed(format.title)
    }
  }

  private static func opaqueImage(_ source: CGImage) throws -> CGImage {
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.union(
      CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
    )
    guard
      let context = CGContext(
        data: nil,
        width: source.width,
        height: source.height,
        bitsPerComponent: 8,
        bytesPerRow: source.width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: bitmapInfo.rawValue
      )
    else {
      throw ImageConversionError.imageWriteFailed("JPEG")
    }
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: source.width, height: source.height))
    context.interpolationQuality = .high
    context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
    guard let image = context.makeImage() else {
      throw ImageConversionError.imageWriteFailed("JPEG")
    }
    return image
  }
}
