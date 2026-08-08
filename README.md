# eggbabeWebP

一款轻量的 macOS PNG 批量转 WebP 工具，采用 SwiftUI 编写。支持图片预览、四种转换方案、子文件夹处理和批量转换结果统计。

## 当前状态

当前版本供本地使用与内部测试：

- 支持 macOS 13 及以上版本
- 当前构建目标为 Apple Silicon
- 依赖本机安装的 `cwebp`
- 本地构建使用临时签名，尚未进行 Developer ID 签名与 Apple 公证

## 本地构建

准备 Swift 6 开发环境与 WebP 工具，然后运行：

```bash
./build-local-app.sh
```

脚本会先执行测试，再生成：

```text
dist/eggbabeWebP.app
```

生成的 App 可以拖入 macOS 的“应用程序”文件夹使用。

## 分发计划

正式发布前计划完成：内置 `cwebp`、通用架构构建、Developer ID 签名、Apple 公证及 DMG 打包。发布包将通过 GitHub Releases 提供，不把构建产物直接提交到源码仓库。

## 隐私

转换在本机完成。应用只处理用户主动选择的图片和文件夹，不会上传图片。
