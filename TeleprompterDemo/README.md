# TeleprompterDemo (iPhone)

一个可直接落地的 SwiftUI 提词器骨架，包含：
- 稿件管理（新增、编辑、删除、本地存储）
- 自动滚动（速度可调）
- 镜像显示（前置提词常用）
- 字号调节
- 相机预览叠加（AVFoundation）

## 1. 在 Xcode 创建工程

1. 打开 Xcode -> `File` -> `New` -> `Project...`
2. 选择 `iOS` -> `App`
3. Product Name 填 `TeleprompterDemo`
4. Interface 选 `SwiftUI`，Language 选 `Swift`
5. 保存到任意目录

## 2. 替换源码

把本目录下这些文件复制到你新建的工程里（保持目录结构）：
- `TeleprompterDemoApp.swift`
- `ContentView.swift`
- `Models/ScriptItem.swift`
- `Stores/ScriptStore.swift`
- `Views/ScriptListView.swift`
- `Views/ScriptEditorView.swift`
- `Views/PrompterView.swift`
- `Camera/CameraManager.swift`
- `Camera/CameraPreviewView.swift`

## 3. 配置相机权限

在目标 Target 的 `Info` 中新增：
- `Privacy - Camera Usage Description` = `用于在提词时显示相机预览`

## 4. 运行

选择 iPhone 真机或模拟器运行即可。

备注：模拟器上相机预览可能不可用，建议真机测试。
