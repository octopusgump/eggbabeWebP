import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import WebPCore

struct ContentView: View {
  @ObservedObject var model: AppModel
  @State private var isDropTargeted = false
  @State private var previewedJob: ImageJob?

  private let canvas = Color(nsColor: .windowBackgroundColor)
  private let ink = Color.primary
  private let actionBlue = Color.accentColor
  private let hairline = Color(nsColor: .separatorColor).opacity(0.65)

  var body: some View {
    ZStack {
      canvas.ignoresSafeArea()
      ScrollView {
        VStack(spacing: 17) {
          header
          topWorkspace
          compressionCard
          layoutCard
          if !model.jobs.isEmpty {
            outputCard
          }
          actionBar
        }
        .padding(32)
      }
    }
    .foregroundStyle(ink)
    .sheet(item: $previewedJob) { job in
      ImagePreviewSheet(
        job: job,
        outputLayout: model.outputLayout,
        outputFormat: model.outputFormat
      )
    }
  }

  private var header: some View {
    HStack(spacing: 14) {
      ZStack {
        Circle().fill(actionBlue)
        Image(systemName: "photo.stack.fill")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(.white)
      }
      .frame(width: 44, height: 44)

      VStack(alignment: .leading, spacing: 3) {
        Text("eggbabeWebP")
          .font(.system(size: 28, weight: .semibold))
          .tracking(-0.28)
        Text("压缩 PNG、JPEG，或转换为更轻的 WebP")
          .font(.system(size: 14))
          .foregroundStyle(.secondary)
      }
      Spacer()
      if !model.jobs.isEmpty {
        Button("清空", action: model.clear)
          .buttonStyle(.plain)
          .foregroundStyle(actionBlue)
          .disabled(model.isConverting)
      }
    }
  }

  private var topWorkspace: some View {
    GeometryReader { proxy in
      let controlsWidth = max(190, floor((proxy.size.width - 12) * 0.25))
      HStack(spacing: 12) {
        importPanel
          .frame(width: controlsWidth)
        Group {
          if model.jobs.isEmpty {
            dropSurface
          } else {
            previewCard
          }
        }
        .frame(maxWidth: .infinity)
      }
      .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted, perform: model.handleDrop)
    }
    .frame(height: model.jobs.isEmpty ? 245 : 310)
  }

  private var importPanel: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label("添加图片", systemImage: "plus.rectangle.on.folder")
        .font(.system(size: 17, weight: .semibold))

      Text("PNG · JPG · JPEG")
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .foregroundStyle(.secondary)

      Spacer(minLength: 4)

      Button(action: model.chooseImages) {
        Label("选择图片", systemImage: "photo.on.rectangle")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(SecondaryPillStyle(color: actionBlue))

      Button(action: model.chooseFolder) {
        Label("选择文件夹", systemImage: "folder")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(SecondaryPillStyle(color: actionBlue))

      Divider()

      HStack(alignment: .top, spacing: 5) {
        Toggle("同时查找子文件夹", isOn: $model.includeSubfolders)
          .toggleStyle(.checkbox)
          .fixedSize(horizontal: false, vertical: true)
        Image(systemName: "info.circle")
          .foregroundStyle(.secondary)
          .help("打开后，会继续查找所选文件夹里面每一层文件夹中的 PNG、JPG 和 JPEG；关闭后，只处理当前这一层。")
      }
      .font(.system(size: 12))
    }
    .padding(17)
    .frame(maxHeight: .infinity)
    .background(Color(nsColor: .controlBackgroundColor))
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(hairline, lineWidth: 1)
    }
  }

  private var dropSurface: some View {
    VStack(spacing: 14) {
      Image(systemName: isDropTargeted ? "arrow.down.circle.fill" : "photo.on.rectangle.angled")
        .font(.system(size: 38, weight: .regular))
        .foregroundStyle(actionBlue)
      VStack(spacing: 5) {
        Text("把 PNG、JPG 或文件夹拖到这里")
          .font(.system(size: 21, weight: .semibold))
        Text(model.isScanning ? "正在读取图片…" : "原始图片不会被移动或删除")
          .font(.system(size: 14))
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(maxHeight: .infinity)
    .background(Color(nsColor: .controlBackgroundColor))
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(isDropTargeted ? actionBlue : hairline, lineWidth: isDropTargeted ? 2 : 1)
    }
  }

  private var compressionCard: some View {
    VStack(spacing: 17) {
      formatSection
      Divider()
      profileSection
    }
    .cardStyle(hairline: hairline)
  }

  private var formatSection: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Text("输出格式")
          .font(.system(size: 17, weight: .semibold))
        Spacer()
        Text("自动记住选择")
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
      }

      HStack(spacing: 10) {
        ForEach(OutputFormat.allCases) { format in
          Button {
            model.outputFormat = format
          } label: {
            HStack(spacing: 10) {
              Image(systemName: format.systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(model.outputFormat == format ? actionBlue : Color.secondary)
              VStack(alignment: .leading, spacing: 3) {
                Text(format.title)
                  .font(.system(size: 14, weight: .semibold))
                Text(format.summary)
                  .font(.system(size: 11))
                  .foregroundStyle(.secondary)
              }
              Spacer(minLength: 4)
              Image(systemName: model.outputFormat == format ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(model.outputFormat == format ? actionBlue : Color.secondary)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 62)
          }
          .buttonStyle(LayoutOptionStyle(isSelected: model.outputFormat == format))
          .disabled(model.isConverting)
          .accessibilityAddTraits(model.outputFormat == format ? .isSelected : [])
        }
      }
    }
  }

  private var profileSection: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Text("压缩质量")
          .font(.system(size: 17, weight: .semibold))
        Spacer()
        Text("自动记住选择")
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
      }

      if model.outputFormat == .png {
        HStack(spacing: 10) {
          Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(actionBlue)
          VStack(alignment: .leading, spacing: 3) {
            Text("无损压缩")
              .font(.system(size: 14, weight: .semibold))
            Text("保留像素与透明通道")
              .font(.system(size: 11))
              .foregroundStyle(.secondary)
          }
          Spacer()
          Text("PNG")
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(actionBlue)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(actionBlue.opacity(0.08), in: Capsule())
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(actionBlue.opacity(0.055))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 13, style: .continuous)
            .stroke(actionBlue.opacity(0.35), lineWidth: 1)
        }
      } else {
        HStack(spacing: 4) {
          ForEach(ConversionProfile.selectorOrder) { profile in
            Button {
              model.profile = profile
            } label: {
              VStack(spacing: 3) {
                Text(profile.title)
                  .font(.system(size: 13, weight: .semibold))
                Text(profile.qualityLabel)
                  .font(.system(size: 11, weight: .medium, design: .rounded))
                  .foregroundStyle(model.profile == profile ? actionBlue : Color.secondary)
              }
              .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(ProfileOptionStyle(isSelected: model.profile == profile))
            .disabled(model.isConverting || model.outputLayout == .miniProgramPanorama)
            .help(model.outputFormat.profileDetail(profile))
            .accessibilityAddTraits(model.profile == profile ? .isSelected : [])
          }
        }
        .padding(4)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      }

      Text(model.profileDetail)
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var layoutCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Text("输出尺寸")
          .font(.system(size: 17, weight: .semibold))
        Spacer()
        if model.outputLayout == .miniProgramPanorama {
          Label("本机处理", systemImage: "lock.shield")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
      }

      HStack(spacing: 10) {
        ForEach(OutputLayout.allCases) { layout in
          Button {
            model.outputLayout = layout
          } label: {
            HStack(spacing: 10) {
              Image(systemName: layout == .original ? "photo" : "rectangle.expand.vertical")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(model.outputLayout == layout ? actionBlue : Color.secondary)
              VStack(alignment: .leading, spacing: 3) {
                Text(layout.title)
                  .font(.system(size: 14, weight: .semibold))
                Text(layout.shortLabel)
                  .font(.system(size: 11, weight: .medium, design: .rounded))
                  .foregroundStyle(.secondary)
              }
              Spacer(minLength: 4)
              Image(systemName: model.outputLayout == layout ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(model.outputLayout == layout ? actionBlue : Color.secondary)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 62)
          }
          .buttonStyle(LayoutOptionStyle(isSelected: model.outputLayout == layout))
          .disabled(model.isConverting)
          .help(layout.detail)
          .accessibilityAddTraits(model.outputLayout == layout ? .isSelected : [])
        }
      }

      HStack(alignment: .top, spacing: 8) {
        Image(systemName: model.outputLayout == .miniProgramPanorama ? "sparkles" : "info.circle")
          .foregroundStyle(model.outputLayout == .miniProgramPanorama ? actionBlue : Color.secondary)
        Text("\(model.outputLayout.detail) 输出格式：\(model.outputFormat.title)。")
          .font(.system(size: 13))
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      if model.outputLayout == .miniProgramPanorama {
        Text(
          model.outputFormat.supportsQualitySelection
            ? "接近 16:9 的图片会完整保留，并自动补充约 42 px 的上下画面；此预设固定使用 Q82。"
            : "接近 16:9 的图片会完整保留，并自动补充约 42 px 的上下画面；PNG 使用无损压缩。"
        )
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
          .padding(.horizontal, 12)
          .padding(.vertical, 9)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(actionBlue.opacity(0.07))
          .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
      }
    }
    .cardStyle(hairline: hairline)
  }

  private var previewCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        Text("图片预览")
          .font(.system(size: 17, weight: .semibold))
        Text(
          "\(model.jobs.count) 张 · \(ByteCountFormatter.string(fromByteCount: model.totalInputBytes, countStyle: .file))"
        )
          .font(.system(size: 14))
          .foregroundStyle(.secondary)
        Spacer()
        if model.isConverting {
          Text("\(model.completedCount) / \(model.jobs.count)")
            .font(.system(size: 14, design: .rounded))
            .foregroundStyle(.secondary)
        }
      }

      Divider()
      ScrollView {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 132, maximum: 180), spacing: 12)],
          alignment: .leading,
          spacing: 14
        ) {
          ForEach(model.jobs) { job in
            PreviewTile(
              job: job,
              outputLayout: model.outputLayout,
              outputFormat: model.outputFormat,
              actionBlue: actionBlue
            ) {
              previewedJob = job
            }
          }
        }
        .padding(.vertical, 2)
      }
      .frame(minHeight: 150, maxHeight: 330)
    }
    .cardStyle(hairline: hairline)
  }

  private var outputCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("输出位置")
        .font(.system(size: 17, weight: .semibold))
      HStack(spacing: 12) {
        Image(systemName: "folder")
          .foregroundStyle(actionBlue)
        Text(model.outputDirectory?.path ?? "尚未选择")
          .font(.system(size: 14))
          .lineLimit(1)
          .truncationMode(.middle)
        Spacer()
        Button("更改", action: model.chooseOutputDirectory)
          .buttonStyle(.plain)
          .foregroundStyle(actionBlue)
          .disabled(model.isConverting)
      }
    }
    .cardStyle(hairline: hairline)
  }

  private var actionBar: some View {
    VStack(spacing: 12) {
      if model.isConverting {
        ProgressView(value: model.progress)
          .tint(actionBlue)
      }
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 5) {
            if let saving = model.actualSavingPercent, !model.isConverting {
              Text("实际节省 \(saving)%")
                .font(.system(size: 17, weight: .semibold))
            } else {
              Text(model.statusMessage.isEmpty ? "准备就绪" : model.statusMessage)
                .font(.system(size: 14))
            }
            Image(systemName: "info.circle")
              .foregroundStyle(.secondary)
              .help(savingHelpText)
          }
          if !model.statusMessage.isEmpty, model.actualSavingPercent != nil {
            Text(model.statusMessage)
              .font(.system(size: 12))
              .foregroundStyle(.secondary)
          }
        }
        Spacer()

        if model.isConverting {
          Button("完成当前图片后停止", action: model.requestStop)
            .buttonStyle(SecondaryPillStyle(color: actionBlue))
            .disabled(model.stopRequested)
        } else {
          if model.completedCount > 0 {
            Button("在 Finder 中显示", action: model.revealOutput)
              .buttonStyle(SecondaryPillStyle(color: actionBlue))
          }
          Button("开始转换", action: model.startConversion)
            .buttonStyle(PrimaryPillStyle(color: actionBlue))
            .disabled(model.jobs.isEmpty || model.outputDirectory == nil)
        }
      }
    }
    .padding(17)
    .background(Color(nsColor: .controlBackgroundColor))
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(hairline, lineWidth: 1)
    }
  }

  private var savingHelpText: String {
    switch model.outputFormat {
    case .webP:
      "WebP 相比 PNG 通常可明显节省空间；实际结果取决于图片内容与透明度。"
    case .jpeg:
      "JPEG 对照片通常压缩效果较好；数值越高表示输出文件越小。"
    case .png:
      "PNG 为无损重新编码；复杂图片可能只节省少量空间，JPEG 转 PNG 也可能变大。"
    }
  }
}

private struct ProfileOptionStyle: ButtonStyle {
  let isSelected: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(Color.primary)
      .background(
        isSelected ? Color(nsColor: .controlBackgroundColor) : Color.clear
      )
      .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
      .shadow(
        color: isSelected ? Color.black.opacity(0.13) : .clear,
        radius: 2,
        y: 1
      )
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
  }
}

private struct LayoutOptionStyle: ButtonStyle {
  let isSelected: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(Color.primary)
      .background(
        isSelected ? Color.accentColor.opacity(0.075) : Color(nsColor: .windowBackgroundColor)
      )
      .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
          .stroke(
            isSelected ? Color.accentColor.opacity(0.45) : Color(nsColor: .separatorColor).opacity(0.55),
            lineWidth: 1
          )
      }
      .scaleEffect(configuration.isPressed ? 0.985 : 1)
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
  }
}

private struct PreviewTile: View {
  let job: ImageJob
  let outputLayout: OutputLayout
  let outputFormat: OutputFormat
  let actionBlue: Color
  let onPreview: () -> Void

  var body: some View {
    Button(action: onPreview) {
      VStack(alignment: .leading, spacing: 7) {
        ZStack {
          PreviewBackdrop(
            hasTransparency: outputFormat != .jpeg && outputLayout == .original
              && job.metadata.hasAlpha
          )
          if outputLayout == .miniProgramPanorama {
            SmartFillThumbnail(url: job.inputURL, maxPixelSize: 480)
          } else {
            ThumbnailImage(url: job.inputURL, maxPixelSize: 360)
              .padding(8)
          }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(
          outputLayout == .miniProgramPanorama ? 2823 / 1672 : 4 / 3,
          contentMode: .fit
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        }
        .overlay(alignment: .topTrailing) {
          statusBadge.padding(7)
        }

        Text(job.inputURL.lastPathComponent)
          .font(.system(size: 12, weight: .medium))
          .lineLimit(1)

        HStack(spacing: 4) {
          if outputLayout == .miniProgramPanorama {
            Text("\(job.metadata.width)×\(job.metadata.height) → 2823×1672")
          } else {
            Text("\(job.metadata.width) × \(job.metadata.height)")
          }
          Spacer(minLength: 4)
          Text(ByteCountFormatter.string(fromByteCount: job.metadata.fileSize, countStyle: .file))
        }
        .font(.system(size: 10, design: .rounded))
        .foregroundStyle(.secondary)
      }
    }
    .buttonStyle(.plain)
    .help(
      "\(job.inputURL.lastPathComponent)\n\(job.metadata.width) × \(job.metadata.height) · \(job.metadata.hasAlpha ? "透明" : "不透明")\n\(outputLayout == .miniProgramPanorama ? "将智能补边为 2823 × 1672 不透明 \(outputFormat.title)" : "保持原尺寸并输出 \(outputFormat.title)")\n点击放大预览"
    )
    .accessibilityLabel("预览 \(job.inputURL.lastPathComponent)")
    .accessibilityHint("打开大图预览")
  }

  @ViewBuilder
  private var statusBadge: some View {
    switch job.state {
    case .ready:
      EmptyView()
    case .converting:
      ProgressView()
        .controlSize(.small)
        .padding(5)
        .background(.regularMaterial, in: Circle())
    case .converted:
      Image(systemName: "checkmark.circle.fill")
        .font(.system(size: 16))
        .foregroundStyle(actionBlue)
        .background(.regularMaterial, in: Circle())
    case .skipped:
      Image(systemName: "minus.circle.fill")
        .font(.system(size: 16))
        .foregroundStyle(.secondary)
        .background(.regularMaterial, in: Circle())
    case .failed(let message):
      Image(systemName: "exclamationmark.circle.fill")
        .font(.system(size: 16))
        .foregroundStyle(.red)
        .background(.regularMaterial, in: Circle())
        .help(message)
    }
  }
}

private struct ImagePreviewSheet: View {
  let job: ImageJob
  let outputLayout: OutputLayout
  let outputFormat: OutputFormat
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 18) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 3) {
          Text(job.inputURL.lastPathComponent)
            .font(.system(size: 17, weight: .semibold))
            .lineLimit(1)
          Text(
            outputLayout == .miniProgramPanorama
              ? panoramaDescription
              : "\(job.metadata.width) × \(job.metadata.height) · \(job.metadata.hasAlpha ? "透明" : "不透明") · 输出 \(outputFormat.title) · \(ByteCountFormatter.string(fromByteCount: job.metadata.fileSize, countStyle: .file))"
          )
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
        }
        Spacer()
        Button("完成") { dismiss() }
          .keyboardShortcut(.defaultAction)
      }

      ZStack {
        PreviewBackdrop(
          hasTransparency: outputFormat != .jpeg && outputLayout == .original
            && job.metadata.hasAlpha
        )
        if outputLayout == .miniProgramPanorama {
          SmartFillThumbnail(url: job.inputURL, maxPixelSize: 2_000)
        } else {
          ThumbnailImage(url: job.inputURL, maxPixelSize: 1_600)
            .padding(24)
        }
      }
      .aspectRatio(outputLayout == .miniProgramPanorama ? 2823 / 1672 : nil, contentMode: .fit)
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
      }
    }
    .padding(24)
    .frame(minWidth: 700, minHeight: 520)
  }

  private var panoramaDescription: String {
    let quality = outputFormat.supportsQualitySelection ? " · Q82" : " · 无损"
    return "智能补边预览 · 2823 × 1672 · 不透明 \(outputFormat.title)\(quality)"
  }
}

private struct ThumbnailImage: View {
  let url: URL
  let maxPixelSize: Int
  @State private var thumbnail: CGImage?

  var body: some View {
    Group {
      if let thumbnail {
        Image(decorative: thumbnail, scale: 1)
          .resizable()
          .scaledToFit()
      } else {
        ProgressView()
          .controlSize(.small)
      }
    }
    .task(id: "\(url.path)#\(maxPixelSize)") {
      thumbnail = await ThumbnailCache.shared.thumbnail(for: url, maxPixelSize: maxPixelSize)
    }
  }
}

private struct SmartFillThumbnail: View {
  let url: URL
  let maxPixelSize: Int
  @State private var thumbnail: CGImage?

  var body: some View {
    ZStack {
      Color.white
      if let thumbnail {
        Image(decorative: thumbnail, scale: 1)
          .resizable()
          .scaledToFit()
      } else {
        ProgressView()
          .controlSize(.small)
      }
    }
    .task(id: "smart-fill#\(url.path)#\(maxPixelSize)") {
      thumbnail = await SmartFillPreviewCache.shared.preview(
        for: url,
        maxPixelWidth: maxPixelSize
      )
    }
  }
}

private struct PreviewBackdrop: View {
  let hasTransparency: Bool

  var body: some View {
    if hasTransparency {
      Canvas { context, size in
        let square: CGFloat = 10
        context.fill(
          Path(CGRect(origin: .zero, size: size)),
          with: .color(Color(nsColor: .textBackgroundColor))
        )
        var row = 0
        var y: CGFloat = 0
        while y < size.height {
          var column = 0
          var x: CGFloat = 0
          while x < size.width {
            if (row + column).isMultiple(of: 2) {
              context.fill(
                Path(CGRect(x: x, y: y, width: square, height: square)),
                with: .color(Color(nsColor: .separatorColor).opacity(0.22))
              )
            }
            column += 1
            x += square
          }
          row += 1
          y += square
        }
      }
    } else {
      Color(nsColor: .underPageBackgroundColor)
    }
  }
}

private final class ThumbnailBox: @unchecked Sendable {
  let image: CGImage

  init(_ image: CGImage) {
    self.image = image
  }
}

private actor ThumbnailCache {
  static let shared = ThumbnailCache()
  private let cache = NSCache<NSString, ThumbnailBox>()

  func thumbnail(for url: URL, maxPixelSize: Int) -> CGImage? {
    let key = "\(url.path)#\(maxPixelSize)" as NSString
    if let cached = cache.object(forKey: key) {
      return cached.image
    }

    guard
      let source = CGImageSourceCreateWithURL(
        url as CFURL,
        [kCGImageSourceShouldCache: false] as CFDictionary
      )
    else {
      return nil
    }

    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else {
      return nil
    }

    cache.setObject(ThumbnailBox(thumbnail), forKey: key)
    return thumbnail
  }
}

private actor SmartFillPreviewCache {
  static let shared = SmartFillPreviewCache()
  private let cache = NSCache<NSString, ThumbnailBox>()

  func preview(for url: URL, maxPixelWidth: Int) -> CGImage? {
    let key = "smart-fill#\(url.path)#\(maxPixelWidth)" as NSString
    if let cached = cache.object(forKey: key) {
      return cached.image
    }

    let width = max(64, maxPixelWidth)
    let height = max(1, Int((Double(width) * 1672 / 2823).rounded()))
    guard
      let preview = try? SmartFillRenderer.renderedImage(
        inputURL: url,
        targetSize: PixelSize(width: width, height: height)
      )
    else {
      return nil
    }
    cache.setObject(ThumbnailBox(preview), forKey: key)
    return preview
  }
}

private struct PrimaryPillStyle: ButtonStyle {
  let color: Color
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 15))
      .foregroundStyle(.white)
      .padding(.horizontal, 22)
      .frame(minHeight: 44)
      .background(color.opacity(configuration.isPressed ? 0.82 : 1))
      .clipShape(Capsule())
      .scaleEffect(configuration.isPressed ? 0.95 : 1)
      .opacity(isEnabled ? 1 : 0.45)
  }
}

private struct SecondaryPillStyle: ButtonStyle {
  let color: Color
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 14))
      .foregroundStyle(color)
      .padding(.horizontal, 18)
      .frame(minHeight: 40)
      .background(Color(nsColor: .controlBackgroundColor))
      .overlay(Capsule().stroke(color.opacity(0.55), lineWidth: 1))
      .clipShape(Capsule())
      .scaleEffect(configuration.isPressed ? 0.95 : 1)
      .opacity(isEnabled ? 1 : 0.45)
  }
}

extension View {
  fileprivate func cardStyle(hairline: Color) -> some View {
    padding(17)
      .background(Color(nsColor: .controlBackgroundColor))
      .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(hairline, lineWidth: 1)
      }
  }
}
