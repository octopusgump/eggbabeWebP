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

  @Test("Space saving calculation")
  func spaceSavingCalculation() {
    #expect(WebPConverter.spaceSavingPercent(inputBytes: 1_000, outputBytes: 180) == 82)
    #expect(WebPConverter.spaceSavingPercent(inputBytes: 0, outputBytes: 0) == nil)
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

  private func writePNG(to url: URL, hasAlpha: Bool, alphaValue: UInt8 = 128) throws {
    let alpha = hasAlpha ? alphaValue : 255
    let pixels: [UInt8] =
      hasAlpha
      ? [alpha, 0, 0, alpha, 0, alpha, 0, alpha, 0, 0, alpha, alpha, alpha, alpha, alpha, alpha]
      : [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]
    let alphaInfo: CGImageAlphaInfo = hasAlpha ? .premultipliedLast : .noneSkipLast
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: alphaInfo.rawValue))
    let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
    let image = try #require(
      CGImage(
        width: 2,
        height: 2,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: 8,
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
