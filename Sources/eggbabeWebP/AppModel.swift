import AppKit
import Foundation
import UniformTypeIdentifiers
import WebPCore

enum JobState: Equatable, Sendable {
  case ready
  case converting
  case converted(outputBytes: Int64)
  case skipped
  case failed(String)
}

struct ImageJob: Identifiable, Sendable {
  let id: UUID
  let inputURL: URL
  let baseURL: URL
  let metadata: ImageMetadata
  var state: JobState

  init(inputURL: URL, baseURL: URL, metadata: ImageMetadata) {
    id = UUID()
    self.inputURL = inputURL
    self.baseURL = baseURL
    self.metadata = metadata
    state = .ready
  }
}

@MainActor
final class AppModel: ObservableObject {
  @Published var jobs: [ImageJob] = []
  @Published var profile: ConversionProfile {
    didSet { UserDefaults.standard.set(profile.rawValue, forKey: Self.profileKey) }
  }
  @Published var outputFormat: OutputFormat {
    didSet { UserDefaults.standard.set(outputFormat.rawValue, forKey: Self.outputFormatKey) }
  }
  @Published var outputLayout: OutputLayout = .original {
    didSet {
      if outputLayout == .miniProgramPanorama, profile != .balanced {
        profile = .balanced
      }
    }
  }
  @Published var includeSubfolders = true
  @Published var outputDirectory: URL?
  @Published var isScanning = false
  @Published var isConverting = false
  @Published var completedCount = 0
  @Published var statusMessage = ""
  @Published var stopRequested = false

  private static let profileKey = "lastConversionProfile"
  private static let outputFormatKey = "lastOutputFormat"

  init() {
    let stored = UserDefaults.standard.string(forKey: Self.profileKey)
    profile = ConversionProfile(rawValue: stored ?? "") ?? .defaultProfile
    let storedFormat = UserDefaults.standard.string(forKey: Self.outputFormatKey)
    outputFormat = OutputFormat(rawValue: storedFormat ?? "") ?? .webP
  }

  var profileDetail: String { outputFormat.profileDetail(profile) }

  var totalInputBytes: Int64 {
    jobs.reduce(0) { $0 + $1.metadata.fileSize }
  }

  var convertedInputBytes: Int64 {
    jobs.reduce(0) { partial, job in
      if case .converted = job.state { return partial + job.metadata.fileSize }
      return partial
    }
  }

  var convertedOutputBytes: Int64 {
    jobs.reduce(0) { partial, job in
      if case .converted(let outputBytes) = job.state { return partial + outputBytes }
      return partial
    }
  }

  var actualSavingPercent: Int? {
    WebPConverter.spaceSavingPercent(
      inputBytes: convertedInputBytes, outputBytes: convertedOutputBytes)
  }

  var progress: Double {
    jobs.isEmpty ? 0 : Double(completedCount) / Double(jobs.count)
  }

  func chooseImages() {
    let panel = NSOpenPanel()
    panel.title = "选择 PNG 或 JPEG 图片"
    panel.allowedContentTypes = [.png, .jpeg]
    panel.allowsMultipleSelection = true
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    guard panel.runModal() == .OK else { return }
    Task { await importFiles(panel.urls) }
  }

  func chooseFolder() {
    let panel = NSOpenPanel()
    panel.title = "选择包含图片的文件夹"
    panel.allowsMultipleSelection = false
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    guard panel.runModal() == .OK, let directory = panel.url else { return }
    Task { await importFolder(directory) }
  }

  func chooseOutputDirectory() {
    let panel = NSOpenPanel()
    panel.title = "选择压缩图片输出文件夹"
    panel.allowsMultipleSelection = false
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    guard panel.runModal() == .OK else { return }
    outputDirectory = panel.url
  }

  func handleDrop(_ providers: [NSItemProvider]) -> Bool {
    let group = DispatchGroup()
    let collector = URLCollector()

    for provider in providers
    where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
      group.enter()
      provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
        defer { group.leave() }
        let url: URL?
        if let data = item as? Data {
          url = URL(dataRepresentation: data, relativeTo: nil)
        } else {
          url = item as? URL
        }
        if let url {
          collector.append(url)
        }
      }
    }

    group.notify(queue: .main) { [weak self] in
      let urls = collector.snapshot()
      guard let self, !urls.isEmpty else { return }
      Task { await self.importDroppedURLs(urls) }
    }
    return true
  }

  func startConversion() {
    guard !jobs.isEmpty, outputDirectory != nil, !isConverting else { return }
    UserDefaults.standard.set(profile.rawValue, forKey: Self.profileKey)
    Task { await convertAll() }
  }

  func requestStop() {
    stopRequested = true
    statusMessage = "将在当前图片完成后停止。"
  }

  func revealOutput() {
    guard let outputDirectory else { return }
    NSWorkspace.shared.activateFileViewerSelecting([outputDirectory])
  }

  func clear() {
    guard !isConverting else { return }
    jobs = []
    outputDirectory = nil
    completedCount = 0
    statusMessage = ""
  }

  private func importDroppedURLs(_ urls: [URL]) async {
    if urls.count == 1, isDirectory(urls[0]) {
      await importFolder(urls[0])
      return
    }

    var files: [URL] = []
    for url in urls {
      if isDirectory(url) {
        if let discovered = try? ImageScanner.files(in: url, includeSubfolders: includeSubfolders) {
          files.append(contentsOf: discovered)
        }
      } else if ImageScanner.supports(url) {
        files.append(url)
      }
    }
    await importFiles(files)
  }

  private func importFolder(_ directory: URL) async {
    let recursive = includeSubfolders
    await scan(defaultOutput: directory.appendingPathComponent("压缩图片_输出", isDirectory: true)) {
      let urls = try ImageScanner.files(in: directory, includeSubfolders: recursive)
      return urls.compactMap { url in
        guard let metadata = try? ImageInspector.inspect(url) else { return nil }
        return ImageJob(inputURL: url, baseURL: directory, metadata: metadata)
      }
    }
  }

  private func importFiles(_ urls: [URL]) async {
    let imageURLs = Array(Set(urls.filter(ImageScanner.supports)))
      .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    guard !imageURLs.isEmpty else {
      statusMessage = "没有找到 PNG 或 JPEG 图片。"
      return
    }
    let parent = imageURLs[0].deletingLastPathComponent()
    await scan(defaultOutput: parent.appendingPathComponent("压缩图片_输出", isDirectory: true)) {
      imageURLs.compactMap { url in
        guard let metadata = try? ImageInspector.inspect(url) else { return nil }
        return ImageJob(inputURL: url, baseURL: url.deletingLastPathComponent(), metadata: metadata)
      }
    }
  }

  private func scan(
    defaultOutput: URL,
    work: @escaping @Sendable () throws -> [ImageJob]
  ) async {
    guard !isConverting else { return }
    isScanning = true
    statusMessage = "正在读取图片…"
    let result = await Task.detached { Result { try work() } }.value
    isScanning = false

    switch result {
    case .success(let imported):
      guard !imported.isEmpty else {
        statusMessage = "没有找到 PNG 或 JPEG 图片。"
        return
      }

      let existingPaths = Set(jobs.map { $0.inputURL.standardizedFileURL.path })
      let additions = imported.filter {
        !existingPaths.contains($0.inputURL.standardizedFileURL.path)
      }
      guard !additions.isEmpty else {
        statusMessage = "这些图片已经在当前批次中。"
        return
      }

      for index in jobs.indices {
        jobs[index].state = .ready
      }
      jobs.append(contentsOf: additions)
      if outputDirectory == nil {
        outputDirectory = defaultOutput
      }
      completedCount = 0
      statusMessage = jobs.count == additions.count
        ? "已读取 \(jobs.count) 张图片。"
        : "已添加 \(additions.count) 张，共 \(jobs.count) 张。"
    case .failure(let error):
      statusMessage = "读取失败：\(error.localizedDescription)"
    }
  }

  private func convertAll() async {
    guard let destination = outputDirectory else { return }
    let encoder = outputFormat == .webP ? WebPConverter.locateEncoder() : nil
    if outputFormat == .webP, encoder == nil {
      statusMessage = WebPConversionError.encoderNotFound.localizedDescription
      return
    }

    isConverting = true
    stopRequested = false
    completedCount = 0
    statusMessage = "正在转换…"
    for index in jobs.indices {
      if stopRequested { break }
      jobs[index].state = .converting
      let job = jobs[index]
      let outputURL = ImageConverter.outputURL(
        for: job.inputURL,
        relativeTo: job.baseURL,
        inside: destination,
        format: outputFormat
      )
      let request = ConversionRequest(
        inputURL: job.inputURL,
        outputURL: outputURL,
        inputMetadata: job.metadata,
        profile: profile,
        outputLayout: outputLayout,
        outputFormat: outputFormat
      )

      let result = await Task.detached {
        Result { try ImageConverter.convert(request, webPEncoderURL: encoder) }
      }.value

      switch result {
      case .success(let outcome):
        switch outcome.status {
        case .converted:
          jobs[index].state = .converted(outputBytes: outcome.outputSize)
        case .skippedExisting:
          jobs[index].state = .skipped
        }
      case .failure(let error):
        jobs[index].state = .failed(error.localizedDescription)
      }
      completedCount += 1
    }

    isConverting = false
    if stopRequested {
      statusMessage = "已停止；已完成的图片均已保留。"
    } else {
      let failures = jobs.filter { if case .failed = $0.state { true } else { false } }.count
      statusMessage = failures == 0 ? "转换完成。" : "转换完成，\(failures) 张失败。"
    }
  }

  private func isDirectory(_ url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
  }
}

private final class URLCollector: @unchecked Sendable {
  private let lock = NSLock()
  private var urls: [URL] = []

  func append(_ url: URL) {
    lock.lock()
    urls.append(url)
    lock.unlock()
  }

  func snapshot() -> [URL] {
    lock.lock()
    defer { lock.unlock() }
    return urls
  }
}
