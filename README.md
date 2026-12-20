# 剪映专业版 Touch Bar / Jianying Pro Touch Bar

**语言 / Language：** [中文](#中文) · [English](#english)

---

## 中文

给 **macOS 剪映专业版**（`VideoFusion-macOS.app`）加上类似 Final Cut Pro / 库乐队的 Touch Bar：

- 打开草稿：多轨色条时间线总览，可拖拽定位
- 右侧：复制、粘贴、上一帧、下一帧
- `⋯`：系统标准弹出条，展开更多剪辑动作
- 未打开草稿：恢复系统默认 Control Strip

本项目是非官方增强，与字节跳动 / 剪映无关。

### 为什么不改剪映.app

官网版带官方签名。改包或重签会导致 Gatekeeper / 联网异常。  
一键安装只做两件事：

1. 编译 `JYTouchBarInject.dylib`
2. 用用户级 LaunchAgent，在你从程序坞打开剪映后带上该库（不改签名）

### 环境

- macOS 11+，带 Touch Bar 的 Mac
- Xcode Command Line Tools：`xcode-select --install`
- 已安装官网版剪映专业版到 `/Applications/VideoFusion-macOS.app`

### 一键安装

双击 `Install.command`，或：

```bash
zsh install.sh
```

然后完全退出剪映，再从程序坞打开。首次可能闪一下，属于监听补注入。

卸载：

```bash
zsh uninstall.sh
```

### 源代码目录

```
src/JYTouchBarInject.mm    Touch Bar 注入源码
scripts/watch.sh           启动监听（程序坞打开后补注入）
build.sh                   编译
install.sh / Install.command
uninstall.sh
```

### 从源码构建

```bash
zsh build.sh
```

### 系统设置

系统设置 → 键盘 → Touch Bar：建议「应用程序控制」，需要亮度音量时保留 Control Strip 亦可。首页会走系统默认条。

### 开源与风险

- 仅在你自己的电脑上、对自己安装的剪映使用
- 剪映更新后若 Touch Bar 消失，再运行一次 `zsh install.sh`
- 请遵守剪映用户协议；本仓库不包含剪映本身

### License

MIT

---

## English

Unofficial Touch Bar support for **Jianying Pro / CapCut desktop on macOS** (`VideoFusion-macOS.app`), in a Final Cut Pro / GarageBand style:

- Draft open: multi-lane color timeline overview, drag to seek
- Right side: copy, paste, previous frame, next frame
- `⋯`: standard popover bar with more edit actions
- No draft open: system Control Strip

This project is unofficial and is not affiliated with ByteDance or Jianying/CapCut.

### Why the app bundle is left untouched

The official build is signed. Repacking or re-signing can break Gatekeeper checks and networking.  
The one-click install only:

1. Builds `JYTouchBarInject.dylib`
2. Registers a user LaunchAgent that loads the library after you open Jianying from the Dock (signature unchanged)

### Requirements

- macOS 11+ on a Mac with a Touch Bar
- Xcode Command Line Tools: `xcode-select --install`
- Official Jianying Pro installed at `/Applications/VideoFusion-macOS.app`

### One-click install

Double-click `Install.command`, or run:

```bash
zsh install.sh
```

Then quit Jianying completely and open it again from the Dock. The first launch may flicker once while the watcher reloads it with the Touch Bar library.

Uninstall:

```bash
zsh uninstall.sh
```

### Source layout

```
src/JYTouchBarInject.mm    Touch Bar inject source
scripts/watch.sh           Launch watcher (inject after Dock open)
build.sh                   Build
install.sh / Install.command
uninstall.sh
```

### Build from source

```bash
zsh build.sh
```

### System Settings

System Settings → Keyboard → Touch Bar: **App Controls** is recommended. Keeping the Control Strip is also fine if you still want brightness and volume. The home screen uses the system bar.

### Notes

- Use only on your own Mac, with a copy of Jianying you installed yourself
- After a Jianying update, run `zsh install.sh` again if the Touch Bar disappears
- Follow Jianying’s terms of use; this repository does not include Jianying itself

### License

MIT
