# PinNote（闪贴便签）

一款专为 macOS 设计的**零日常剪贴板监听、高颜值毛玻璃快捷便签工具**（原生 Apple Silicon Swift + SwiftUI）。

## 核心特性
- **零日常复制监听**：平时使用 `⌘C` 不会往软件里记录任何垃圾内容，零干扰、零隐私负担。
- **专属快捷键静默抓取（默认 `⌥⇧C`）**：
  - 采用 macOS 系统级 Carbon `RegisterEventHotKey` 拦截，**绝不会透传或误触浏览器开发者控制台**。
  - 划选任意文本按下快捷键，自动抓取存入便签并在屏幕顶部弹出灵动胶囊提示，同时完整还原你原本的系统剪贴板。
- **毛玻璃面板极速搜索上屏（默认 `⌥⇧V`）**：
  - 唤起瞬间焦点即在搜索框，**中英文/拼音直接敲键盘实时过滤**（完美兼容中文输入法候选框）。
  - 支持给任意字符串添加**备注标题**和**自定义多彩色分类标签**（支持自由新建 10 色标签、右键重命名/换色/排序/删除，一条便签可绑定多个标签；搜索备注或标签即可定位复杂字符串，粘贴时只输出干净的正文内容）。
  - 按 `↩`（回车）、双击或按 `⌘1` ~ `⌘9` 即可一键自动粘贴回原窗口。
- **可视化快捷键录制**：点击面板右上角快捷键胶囊，直接按下任意组合键即可更换快捷键。

## 下载安装（DMG 安装包）
1. 前往 [GitHub Releases](https://github.com/songxiaopeng529/PinNote/releases/latest) 下载最新的 `PinNote-v1.1.0-macOS-arm64.dmg`（支持 Apple Silicon M1/M2/M3/M4，macOS 14.0+）。
2. 双击打开 DMG，将 `PinNote.app` 拖入右侧 `Applications` 文件夹。
3. 由于开源软件未购买付费 Apple 开发者公证，其他电脑首次从浏览器下载打开若提示“无法验证开发者/已损坏”，可在终端执行一行命令解除隔离属性后再打开：
   ```bash
   xattr -cr /Applications/PinNote.app
   ```
4. 首次启动后，在 `系统设置 -> 隐私与安全性 -> 辅助功能` 中开启 `PinNote` 即可正常使用全局划选存入与自动粘贴。
   - 💡 **版本升级提示**：覆盖升级新版本后，若遇到开关虽为开启状态但仍弹出权限提示（macOS 自签名哈希校验机制），只需在「辅助功能」列表中选中 `PinNote` 点击左下角 **`-`（移除）**，再点击 **`+`（重新添加）** 并重启 `PinNote` 即可。

## 本地数据存储位置
- 便签数据：`~/Library/Application Support/PinNote/notes.json`
- 自定义标签：`~/Library/Application Support/PinNote/tags.json`
（均为纯 JSON 明文结构，方便备份或软链到云盘同步）

### 数据恢复
- 从 v1.0.0 迁移时，PinNote 会先在同一目录保留一份 `notes.pre-migration-*.json` 原始备份，再写入新格式。
- 如果现有数据读不出来或备份失败，PinNote 会暂停写入并显示提示。先备份整个数据目录，恢复文件后再重新打开应用。

## 存储回归测试
在 macOS 上运行 `bash scripts/test_storage.sh`。测试只使用临时目录和合成数据，不安装或启动 PinNote。

## 源码编译与打包 DMG
```bash
zsh build_app.sh
zsh package_dmg.sh 1.1.0
```
