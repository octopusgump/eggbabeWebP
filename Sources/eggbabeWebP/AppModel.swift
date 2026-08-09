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

  init() {
    let stored = UserDefaults.standard.string(forKey: Self.profileKey)
    profile = ConversionProfile(rawValue: stored ?? "") ?? .defaultProfile
  }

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
    panel.title = "选择 PNG 图片"
    panel.allowedContentTypes = [.png]
    panel.allowsMultipleSelection = true
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    guard panel.runModal() == .OK else { return }
    Task { await importFiles(panel.urls) }
  }

  func chooseFolder() {
    let panel = NSOpenPanel()
    panel.title = "选择包含 PNG 的文件夹"
    panel.allowsMultipleSelection = false
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    guard panel.runModal() == .OK, let directory = panel.url else { return }
    Task { await importFolder(directory) }
  }

  func chooseOutputDirectory() {
    let panel = NSOpenPanel()
    panel.title = "选择 WebP 输出文件夹"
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
        if let discovered = try? PNGScanner.files(in: url, includeSubfolders: includeSubfolders) {
          files.append(contentsOf: discovered)
        }
      } else if url.pathExtension.lowercased() == "png" {
        files.append(url)
      }
    }
    await importFiles(files)
  }

  private func importFolder(_ directory: URL) async {
    let recursive = includeSubfolders
    await scan(defaultOutput: directory.appendingPathComponent("WebP_输出", isDirectory: true)) {
      let urls = try PNGScanner.files(in: directory, includeSubfolders: recursive)
      return urls.compactMap { url in
        guard let metadata = try? ImageInspector.inspect(url) else { return nil }
        return ImageJob(inputURL: url, baseURL: directory, metadata: metadata)
      }
    }
  }

  private func importFiles(_ urls: [URL]) async {
    let pngURLs = Array(Set(urls.filter { $0.pathExtension.lowercased() == "png" }))
      .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    guard !pngURLs.isEmpty else {
      statusMessage = "没有找到 PNG 图片。"
      return
    }
    let parent = pngURLs[0].deletingLastPathComponent()
    await scan(defaultOutput: parent.appendingPathComponent("WebP_输出", isDirectory: true)) {
      pngURLs.compactMap { url in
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
      jobs = imported
      outputDirectory = defaultOutput
      completedCount = 0
      statusMessage = imported.isEmpty ? "没有找到 PNG 图片。" : "已读取 \(imported.count) 张 PNG。"
    case .failure(let error):
      jobs = []
      statusMessage = "读取失败：\(error.localizedDescription)"
    }
  }

  private func convertAll() async {
    guard let destination = outputDirectory else { return }
    guard let encoder = WebPConverter.locateEncoder() else {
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
      let outputURL = WebPConverter.outputURL(
        for: job.inputURL,
        relativeTo: job.baseURL,
        inside: destination
      )
      let request = ConversionRequest(
        inputURL: job.inputURL,
        outputURL: outputURL,
        inputMetadata: job.metadata,
        profile: profile,
        outputLayout: outputLayout
      )

      let result = await Task.detached {
        Result { try WebPConverter.convert(request, using: encoder) }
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
      statusMessage = "已停止；已完成的 WebP 均已保留。"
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
