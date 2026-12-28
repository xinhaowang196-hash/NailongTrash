# 奶龙废纸篓 · NailongTrash

把文件拖到 Mac 程序坞里的奶龙嘴边，它会一口吞下文件，捧着肚子笑上 3 秒。

**[下载 Mac 通用版 ZIP](https://github.com/xinhaowang196-hash/NailongTrash/releases/latest/download/NailongTrash-macOS-Universal.zip)**　·　[查看发布页](https://github.com/xinhaowang196-hash/NailongTrash/releases/latest)　·　[从源码构建](#从源码构建)

适用于 macOS 13 及以上版本。Apple 芯片和 Intel Mac 使用同一个安装包。

![文件拖向程序坞，奶龙张嘴，吞下文件图标后捧腹大笑](docs/drag.gif)

动图没有声音。想听笑声，可以下载 4K 有声演示 [跟随特写](https://github.com/xinhaowang196-hash/NailongTrash/releases/download/v1.0.0/NailongTrash-Demo-4K.mp4) · [桌面全景](https://github.com/xinhaowang196-hash/NailongTrash/releases/download/v1.0.0/NailongTrash-Desktop-4K.mp4)。视频中的桌面已做隐私模糊处理。

## 安装与首次启动

### 1. 下载并放入「应用程序」

点击上方 **下载 Mac 通用版 ZIP**，在「下载」文件夹里双击 `NailongTrash-macOS-Universal.zip`。把解压得到的 **奶龙废纸篓.app** 拖到访达左侧的 **应用程序**，然后从那里双击打开。

如果你在 GitHub 发布页手动选择文件，请在 **Assets** 下找这个 ZIP。`Source code` 是给开发者的源码包。

<details>
<summary>首次打开时，Mac 提示无法验证开发者怎么办？</summary>

发布包使用本地签名，未经 Apple 公证。请先确认下载来源可信。你可以将下载文件的 SHA-256 与同一版本发布页的 `SHA256SUMS.txt` 核对，也可以直接从源码构建。

如果只是未公证提示，且你确认信任这个版本，尝试打开一次后，进入 **系统设置 → 隐私与安全性**，向下找到该应用，点 **仍要打开**，再确认 **打开**。如果系统报告恶意软件、文件损坏或校验值不符，请停止安装。[Apple 的详细说明](https://support.apple.com/zh-cn/102445)

</details>

### 2. 允许奶龙定位废纸篓

1. 看见「让奶龙跟着废纸篓移动」时，点 **继续**。
2. 打开 **系统设置 → 隐私与安全性 → 辅助功能**，打开 **奶龙废纸篓** 旁的开关。若列表中没有它，点 **＋**，从「应用程序」里选中刚安装的应用。
3. 回到桌面，移出全屏并唤出程序坞。原来废纸篓的位置应该会出现奶龙。

「辅助功能」权限范围较广，请只授权你信任的应用。本项目用它查询程序坞项目的类型和位置尺寸。可查看 [定位代码](Sources/Placement.swift) 和 [Apple 的权限说明](https://support.apple.com/zh-cn/guide/mac-help/mh43185/mac)。

### 3. 确认启动成功

应用没有主窗口。点击**屏幕顶部菜单栏里带圆圈的废纸篓图标**。看到「已跟随系统废纸篓」后，点 **试播吞文件** 即可看动画、听原声。试播只使用示例图标，不需要选任何文件。

> **默认拖入会真的把文件移入系统废纸篓。** 想保留文件时请用菜单试播。即使勾选「只演示，不移动文件」，也要看到「松开试播 · 文件保留」才松手，普通废纸篓仍会正常回收文件。

## 常见问题

| 遇到的情况 | 怎么处理 |
| --- | --- |
| 选过「稍后」，找不到授权入口 | 点击顶部菜单栏图标，选「连接系统废纸篓…」。 |
| 已授权，奶龙仍未出现 | 保持程序坞可见，选「重新定位废纸篓」。更新后请确认授权的是当前安装的应用。 |
| 想静音 | 取消勾选「播放原声」。 |
| 程序坞里的应用数量变了 | 奶龙会跟随系统废纸篓。位置变化期间会暂时隐藏，定位稳定后再出现。 |
| 用快捷键删除时没有动画 | 动画只在奶龙接到拖放或菜单试播时触发。 |

奶龙是跟随系统废纸篓的图层，退出应用后原图标会重新露出。应用不修改系统文件，不截图、不联网、不读取拖入文件的正文。回收由 [macOS 的文件回收接口](Sources/FileDrop.swift) 完成，应用没有永久删除或清空废纸篓的功能。

## 从源码构建

已经下载通用版的用户可以跳过本节。开发者需要一台 Mac 和带 Swift 的 Xcode 或命令行工具。第一次安装开发工具可在「终端」运行 `xcode-select --install`，安装完成后再执行下面的命令。

```bash
git clone https://github.com/xinhaowang196-hash/NailongTrash.git
cd NailongTrash
bash build.sh
open dist
```

访达会打开 `dist` 文件夹。把里面的 **奶龙废纸篓.app** 放进「应用程序」再启动。动画和笑声已随源码提供，正常编译无需安装 Python 或 FFmpeg。

- [Sources](Sources) 包含 Swift 源码。菜单与状态在 [DragonApp.swift](Sources/DragonApp.swift)，动画在 [Scene.swift](Sources/Scene.swift)。
- [Assets](Assets) 包含透明帧、动作时间表和 3 秒音频。[开发说明](docs/development.md) 介绍测试、通用版打包和素材处理。

本项目为非官方作品，与角色权利方及 Apple 无关联。奶龙形象、动画和声音的相关权利归各自权利人所有。
