import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import WebPCore

@Suite("WebP conversion rules")
struct WebPCoreTests {
  @Test("Quality selector is ordered from Q75 through Q92")
  func qualitySelectorOrder() {
    #expect(
      ConversionProfile.selectorOrder == [.compact, .balanced, .quality88, .fidelity]
    )
    #expect(ConversionProfile.selectorOrder.map(\.qualityLabel) == ["Q75", "Q82", "Q88", "Q92"])
  }

  @Test("Mini-program profile uses Q82 lossy color and preserves alpha quality")
  func miniProgramProfileUsesQ82LossyColorAndPreservesAlphaQuality() throws {
    let arguments = WebPConverter.arguments(
      profile: .balanced,
      hasAlpha: true,
      inputPath: "/input.png",
      outputPath: "/output.webp"
    )

    let qualityIndex = try #require(arguments.firstIndex(of: "-q"))
    let alphaQualityIndex = try #require(arguments.firstIndex(of: "-alpha_q"))
    #expect(arguments[qualityIndex + 1] == "82")
    #expect(arguments[alphaQualityIndex + 1] == "100")
    #expect(!arguments.contains("-lossless"))
  }

  @Test("Compact opaque profile uses Q75")
  func compactOpaqueProfileUsesQ75() throws {
    let arguments = WebPConverter.arguments(
      profile: .compact,
      hasAlpha: false,
      inputPath: "/input.png",
      outputPath: "/output.webp"
    )

    let qualityIndex = try #require(arguments.firstIndex(of: "-q"))
    #expect(arguments[qualityIndex + 1] == "75")
  }

  @Test("Balanced quality profile uses Q88 lossy compression")
  func balancedQualityProfileUsesQ88LossyCompression() throws {
    let arguments = WebPConverter.arguments(
      profile: .quality88,
      hasAlpha: true,
      inputPath: "/input.png",
      outputPath: "/output.webp"
    )

    let qualityIndex = try #require(arguments.firstIndex(of: "-q"))
    let alphaQualityIndex = try #require(arguments.firstIndex(of: "-alpha_q"))
    #expect(arguments[qualityIndex + 1] == "88")
    #expect(arguments[alphaQualityIndex + 1] == "100")
    #expect(!arguments.contains("-lossless"))
  }

  @Test("Mini-program retry targets 450 KB with ten passes")
  func miniProgramRetryTargets450KBWithTenPasses() throws {
    let targetBytes = try #require(ConversionProfile.balanced.targetFileSize)
    let arguments = WebPConverter.arguments(
      profile: .balanced,
      hasAlpha: false,
      inputPath: "/input.png",
      outputPath: "/output.webp",
      targetBytes: targetBytes
    )

    let sizeIndex = try #require(arguments.firstIndex(of: "-size"))
    let passIndex = try #require(arguments.firstIndex(of: "-pass"))
    #expect(arguments[sizeIndex + 1] == "450000")
    #expect(arguments[passIndex + 1] == "10")
  }

  @Test("High fidelity keeps transparent images lossless")
  func highFidelityKeepsTransparentImagesLossless() {
    let arguments = WebPConverter.arguments(
      profile: .fidelity,
      hasAlpha: true,
      inputPath: "/input.png",
      outputPath: "/output.webp"
    )

    #expect(arguments.contains("-lossless"))
    #expect(arguments.contains("-exact"))
    #expect(!arguments.contains("-q"))
  }

  @Test("Output path preserves subfolders")
  func outputPathPreservesSubfolders() {
    let output = WebPConverter.outputURL(
      for: URL(fileURLWithPath: "/source/characters/rabbit.png"),
      relativeTo: URL(fileURLWithPath: "/source"),
      inside: URL(fileURLWithPath: "/destination")
    )

    #expect(output.path == "/destination/characters/rabbit.webp")
  }

  @Test("Output path uses the selected image format")
  func outputPathUsesSelectedFormat() {
    let input = URL(fileURLWithPath: "/source/characters/rabbit.png")
    let base = URL(fileURLWithPath: "/source")
    let destination = URL(fileURLWithPath: "/destination")

    #expect(
      ImageConverter.outputURL(
        for: input, relativeTo: base, inside: destination, format: .jpeg
      ).path == "/destination/characters/rabbit.jpg"
    )
    #expect(
      ImageConverter.outputURL(
        for: input, relativeTo: base, inside: destination, format: .png
      ).path == "/destination/characters/rabbit.png"
    )
  }

  @Test("Image scanner finds PNG and JPEG files")
  func imageScannerFindsSupportedFormats() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-scanner-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    for name in ["one.png", "two.jpg", "three.jpeg", "ignored.txt"] {
      #expect(FileManager.default.createFile(atPath: directory.appendingPathComponent(name).path, contents: Data()))
    }

    let files = try ImageScanner.files(in: directory, includeSubfolders: false)
    #expect(files.map(\.lastPathComponent) == ["one.png", "three.jpeg", "two.jpg"])
  }

  @Test("Space saving calculation")
  func spaceSavingCalculation() {
    #expect(WebPConverter.spaceSavingPercent(inputBytes: 1_000, outputBytes: 180) == 82)
    #expect(WebPConverter.spaceSavingPercent(inputBytes: 0, outputBytes: 0) == nil)
  }

  @Test("Smart fill keeps the full 16:9 image and adds vertical canvas")
  func smartFillGeometryAddsVerticalCanvas() {
    let plan = SmartFillGeometry.plan(
      inputSize: PixelSize(width: 2816, height: 1584),
      targetSize: .miniProgramPanorama
    )

    #expect(plan.fittedWidth == 2823)
    #expect(plan.fittedHeight == 1588)
    #expect(plan.horizontalPadding == 0)
    #expect(plan.verticalPadding == 84)
  }

  @Test("Smart fill renderer creates an opaque target-sized PNG")
  func smartFillRendererCreatesOpaqueTarget() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-smart-fill-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let input = directory.appendingPathComponent("wide-transparent.png")
    let output = directory.appendingPathComponent("filled.png")
    try writePNG(to: input, hasAlpha: true, alphaValue: 160, width: 160, height: 90)
    let metadata = try SmartFillRenderer.render(
      inputURL: input,
      outputURL: output,
      targetSize: PixelSize(width: 160, height: 100)
    )

    #expect(metadata.width == 160)
    #expect(metadata.height == 100)
    #expect(!metadata.hasAlpha)
  }

  @Test("Real encoder preserves dimensions and alpha")
  func realEncoderPreservesDimensionsAndAlpha() throws {
    let encoder = try #require(WebPConverter.locateEncoder())
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-webp-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let input = directory.appendingPathComponent("transparent.png")
    let output = directory.appendingPathComponent("transparent.webp")
    try writePNG(to: input, hasAlpha: true)
    let inputMetadata = try ImageInspector.inspect(input)
    let outcome = try WebPConverter.convert(
      ConversionRequest(
        inputURL: input,
        outputURL: output,
        inputMetadata: inputMetadata,
        profile: .balanced
      ),
      using: encoder
    )
    let outputMetadata = try ImageInspector.inspect(output)

    #expect(outcome.status == .converted)
    #expect(outputMetadata.width == 2)
    #expect(outputMetadata.height == 2)
    #expect(outputMetadata.hasAlpha)
    #expect(outputMetadata.fileSize > 0)
  }

  @Test("Panorama conversion outputs an opaque 2823 by 1672 WebP")
  func panoramaConversionProducesRuntimeAsset() throws {
    let encoder = try #require(WebPConverter.locateEncoder())
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-panorama-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let input = directory.appendingPathComponent("source.png")
    let output = directory.appendingPathComponent("panorama.webp")
    try writePNG(to: input, hasAlpha: true, alphaValue: 190, width: 160, height: 90)
    let inputMetadata = try ImageInspector.inspect(input)
    let outcome = try WebPConverter.convert(
      ConversionRequest(
        inputURL: input,
        outputURL: output,
        inputMetadata: inputMetadata,
        profile: .balanced,
        outputLayout: .miniProgramPanorama
      ),
      using: encoder
    )
    let outputMetadata = try ImageInspector.inspect(output)

    #expect(outcome.status == .converted)
    #expect(outputMetadata.width == 2823)
    #expect(outputMetadata.height == 1672)
    #expect(!outputMetadata.hasAlpha)
    #expect(outputMetadata.fileSize <= 500_000)
  }

  @Test("Raster conversion creates transparent PNG and opaque JPEG")
  func rasterConversionSupportsPNGAndJPEG() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-raster-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let input = directory.appendingPathComponent("source.png")
    let pngOutput = directory.appendingPathComponent("compressed.png")
    let jpegOutput = directory.appendingPathComponent("compressed.jpg")
    try writePNG(to: input, hasAlpha: true, alphaValue: 160, width: 64, height: 40)
    let inputMetadata = try ImageInspector.inspect(input)

    let pngOutcome = try ImageConverter.convert(
      ConversionRequest(
        inputURL: input,
        outputURL: pngOutput,
        inputMetadata: inputMetadata,
        profile: .quality88,
        outputFormat: .png
      ),
      webPEncoderURL: nil
    )
    let jpegOutcome = try ImageConverter.convert(
      ConversionRequest(
        inputURL: input,
        outputURL: jpegOutput,
        inputMetadata: inputMetadata,
        profile: .quality88,
        outputFormat: .jpeg
      ),
      webPEncoderURL: nil
    )

    let pngMetadata = try ImageInspector.inspect(pngOutput)
    let jpegMetadata = try ImageInspector.inspect(jpegOutput)
    #expect(pngOutcome.status == .converted)
    #expect(jpegOutcome.status == .converted)
    #expect(pngMetadata.width == 64 && pngMetadata.height == 40)
    #expect(pngMetadata.hasAlpha)
    #expect(jpegMetadata.width == 64 && jpegMetadata.height == 40)
    #expect(!jpegMetadata.hasAlpha)
  }

  @Test("Smart fill supports opaque JPEG and PNG panorama outputs")
  func smartFillSupportsRasterFormats() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-raster-panorama-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let input = directory.appendingPathComponent("source.png")
    try writePNG(to: input, hasAlpha: true, alphaValue: 180, width: 160, height: 90)
    let inputMetadata = try ImageInspector.inspect(input)

    for format in [OutputFormat.jpeg, .png] {
      let output = directory.appendingPathComponent("panorama.\(format.fileExtension)")
      _ = try ImageConverter.convert(
        ConversionRequest(
          inputURL: input,
          outputURL: output,
          inputMetadata: inputMetadata,
          profile: .balanced,
          outputLayout: .miniProgramPanorama,
          outputFormat: format
        ),
        webPEncoderURL: nil
      )
      let metadata = try ImageInspector.inspect(output)
      #expect(metadata.width == 2823)
      #expect(metadata.height == 1672)
      #expect(!metadata.hasAlpha)
    }
  }

  @Test("Opaque pixels in an RGBA PNG are not treated as transparency")
  func opaqueRGBAIsNotTreatedAsTransparency() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("eggbabe-webp-alpha-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let input = directory.appendingPathComponent("opaque-rgba.png")
    try writePNG(to: input, hasAlpha: true, alphaValue: 255)
    let metadata = try ImageInspector.inspect(input)

    #expect(metadata.hasAlphaChannel)
    #expect(!metadata.hasAlpha)
  }

  private func writePNG(
    to url: URL,
    hasAlpha: Bool,
    alphaValue: UInt8 = 128,
    width: Int = 2,
    height: Int = 2
  ) throws {
    let alpha = hasAlpha ? alphaValue : 255
    let pixel: [UInt8] = [208, 128, 80, alpha]
    let pixels: [UInt8] = Array(repeating: pixel, count: width * height).flatMap { $0 }
    let alphaInfo: CGImageAlphaInfo = hasAlpha ? .last : .noneSkipLast
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: alphaInfo.rawValue))
    let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
    let image = try #require(
      CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: bitmapInfo,
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
      ))
    let destination = try #require(
      CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
      ))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
  }
}
