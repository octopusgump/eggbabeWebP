import Foundation
import ImageIO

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

public enum PNGScanner {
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
      .filter { $0.pathExtension.lowercased() == "png" }
      .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
      .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
  }
}

public struct ConversionRequest: Sendable {
  public let inputURL: URL
  public let outputURL: URL
  public let inputMetadata: ImageMetadata
  public let profile: ConversionProfile

  public init(
    inputURL: URL, outputURL: URL, inputMetadata: ImageMetadata, profile: ConversionProfile
  ) {
    self.inputURL = inputURL
    self.outputURL = outputURL
    self.inputMetadata = inputMetadata
    self.profile = profile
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
      let quality: Int
      switch profile {
      case .balanced: quality = 82
      case .compact: quality = 75
      case .quality88: quality = 88
      case .fidelity: quality = 92
      }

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

  public static func outputURL(for input: URL, relativeTo base: URL, inside destination: URL) -> URL
  {
    let basePath = base.standardizedFileURL.path
    let inputPath = input.standardizedFileURL.path
    let relativePath: String

    if inputPath.hasPrefix(basePath + "/") {
      relativePath = String(inputPath.dropFirst(basePath.count + 1))
    } else {
      relativePath = input.lastPathComponent
    }

    let webpPath = (relativePath as NSString).deletingPathExtension + ".webp"
    return destination.appendingPathComponent(webpPath, isDirectory: false)
  }

  public static func spaceSavingPercent(inputBytes: Int64, outputBytes: Int64) -> Int? {
    guard inputBytes > 0, outputBytes >= 0 else { return nil }
    return Int(((Double(inputBytes - outputBytes) / Double(inputBytes)) * 100).rounded())
  }

  public static func convert(_ request: ConversionRequest, using encoderURL: URL) throws
    -> ConversionOutcome
  {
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

    defer {
      if manager.fileExists(atPath: temporaryURL.path) {
        try? manager.removeItem(at: temporaryURL)
      }
    }

    try runEncoder(
      encoderURL: encoderURL,
      arguments: arguments(
        profile: request.profile,
        hasAlpha: request.inputMetadata.hasAlpha,
        inputPath: request.inputURL.path,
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
          hasAlpha: request.inputMetadata.hasAlpha,
          inputPath: request.inputURL.path,
          outputPath: temporaryURL.path,
          targetBytes: targetBytes
        )
      )
      outputMetadata = try ImageInspector.inspect(temporaryURL)
    }

    guard outputMetadata.width == request.inputMetadata.width,
      outputMetadata.height == request.inputMetadata.height
    else {
      throw WebPConversionError.invalidOutput("图片尺寸发生变化。")
    }
    if request.inputMetadata.hasAlpha && !outputMetadata.hasAlpha {
      throw WebPConversionError.alphaLost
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
