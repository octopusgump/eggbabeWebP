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
          dropZone
          profileCard
          if !model.jobs.isEmpty {
            previewCard
            outputCard
          }
          actionBar
        }
        .padding(32)
      }
    }
    .foregroundStyle(ink)
    .sheet(item: $previewedJob) { job in
      ImagePreviewSheet(job: job)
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
        Text("把 PNG 安全地转换成更轻的 WebP")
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

  private var dropZone: some View {
    VStack(spacing: 16) {
      Image(systemName: isDropTargeted ? "arrow.down.circle.fill" : "photo.on.rectangle.angled")
        .font(.system(size: 38, weight: .regular))
        .foregroundStyle(actionBlue)
      VStack(spacing: 5) {
        Text("把 PNG 或文件夹拖到这里")
          .font(.system(size: 21, weight: .semibold))
        Text(model.isScanning ? "正在读取图片…" : "原始 PNG 不会被移动或删除")
          .font(.system(size: 14))
          .foregroundStyle(.secondary)
      }
      HStack(spacing: 12) {
        Button("选择图片", action: model.chooseImages)
          .buttonStyle(SecondaryPillStyle(color: actionBlue))
        Button("选择文件夹", action: model.chooseFolder)
          .buttonStyle(SecondaryPillStyle(color: actionBlue))
      }
      HStack(spacing: 6) {
        Toggle("同时查找里面的子文件夹", isOn: $model.includeSubfolders)
          .toggleStyle(.checkbox)
        Image(systemName: "info.circle")
          .foregroundStyle(.secondary)
          .help("打开后，会继续查找所选文件夹里面每一层文件夹中的 PNG；关闭后，只处理当前这一层。")
      }
      .font(.system(size: 14))
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 28)
    .background(Color(nsColor: .controlBackgroundColor))
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(isDropTargeted ? actionBlue : hairline, lineWidth: isDropTargeted ? 2 : 1)
    }
    .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted, perform: model.handleDrop)
  }

  private var profileCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Text("转换方案")
          .font(.system(size: 17, weight: .semibold))
        Spacer()
        Text("自动记住选择")
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
      }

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
          .disabled(model.isConverting)
          .help(profile.detail)
          .accessibilityAddTraits(model.profile == profile ? .isSelected : [])
        }
      }
      .padding(4)
      .background(Color(nsColor: .windowBackgroundColor))
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

      Text(model.profile.detail)
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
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
            PreviewTile(job: job, actionBlue: actionBlue) {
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
              .help("WebP 相比 PNG 通常为您节省 80–92% 的空间。")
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

private struct PreviewTile: View {
  let job: ImageJob
  let actionBlue: Color
  let onPreview: () -> Void

  var body: some View {
    Button(action: onPreview) {
      VStack(alignment: .leading, spacing: 7) {
        ZStack {
          PreviewBackdrop(hasTransparency: job.metadata.hasAlpha)
          ThumbnailImage(url: job.inputURL, maxPixelSize: 360)
            .padding(8)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(4 / 3, contentMode: .fit)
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
          Text("\(job.metadata.width) × \(job.metadata.height)")
          Spacer(minLength: 4)
          Text(ByteCountFormatter.string(fromByteCount: job.metadata.fileSize, countStyle: .file))
        }
        .font(.system(size: 10, design: .rounded))
        .foregroundStyle(.secondary)
      }
    }
    .buttonStyle(.plain)
    .help(
      "\(job.inputURL.lastPathComponent)\n\(job.metadata.width) × \(job.metadata.height) · \(job.metadata.hasAlpha ? "透明" : "不透明")\n点击放大预览"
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
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 18) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 3) {
          Text(job.inputURL.lastPathComponent)
            .font(.system(size: 17, weight: .semibold))
            .lineLimit(1)
          Text(
            "\(job.metadata.width) × \(job.metadata.height) · \(job.metadata.hasAlpha ? "透明" : "不透明") · \(ByteCountFormatter.string(fromByteCount: job.metadata.fileSize, countStyle: .file))"
          )
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
        }
        Spacer()
        Button("完成") { dismiss() }
          .keyboardShortcut(.defaultAction)
      }

      ZStack {
        PreviewBackdrop(hasTransparency: job.metadata.hasAlpha)
        ThumbnailImage(url: job.inputURL, maxPixelSize: 1_600)
          .padding(24)
      }
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
      }
    }
    .padding(24)
    .frame(minWidth: 700, minHeight: 520)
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
