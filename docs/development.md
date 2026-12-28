# 开发与验证

先按 [README](../README.md#从源码构建) 完成本机编译。以下命令均从仓库根目录执行。

## 本机构建

`bash build.sh` 使用本机架构构建，目标系统为 macOS 13，产物在 `dist/奶龙废纸篓.app`。脚本只写构建目录和临时目录，不会安装应用、请求辅助功能权限或添加登录项。构建缓存位于 `.build`。

## 运行测试

登录 Mac 的图形桌面后，在终端执行以下命令。测试会短暂显示用于模拟拖放的窗口。

```bash
bash Tests/run.sh
```

输出末尾应出现 `PASS`。默认测试会创建测试文件，以静音演示模式检查跟随和隐藏、拖放接收、文件保持原位、原声时长和动画归位。它使用模拟的程序坞位置，不会更改你的辅助功能权限。

如需另外验证系统回收，可运行 `bash Tests/run.sh --test-recycle`。这个选项会把本次测试新建的临时文本文件实际移到系统废纸篓，不会清倒废纸篓。

## 打包通用版

使用同时支持 arm64 和 x86_64 的 macOS SDK。

```bash
bash build.sh --universal
cd dist
shasum -a 256 -c SHA256SUMS.txt
```

脚本合并两个架构，执行本地签名，生成 `NailongTrash-macOS-Universal.zip`，再解压校验应用签名和架构。SHA-256 对应本次构建的文件。分发前请注意本地签名不包含 Developer ID 或 Apple 公证。

## 动画与文件操作

- [Placement.swift](../Sources/Placement.swift) 通过辅助功能识别 `AXTrashDockItem`。程序连续两次读到稳定位置才显示图层。拖入和松手时会再次核对位置。
- [Views.swift](../Sources/Views.swift) 将显示动画的窗口与接收文件的窗口分开。默认模式下，静止时的点击由系统程序坞处理。
- [FileDrop.swift](../Sources/FileDrop.swift) 只接收本地文件 URL，过滤受保护的位置、重复路径和选中目录的子项。使用 `NSWorkspace.recycle` 回收。批量移动遇到部分失败时，按弹窗提示去访达核对实际位置。
- [Scene.swift](../Sources/Scene.swift) 将图标送到当前帧的嘴部中心。一次拖入多项时，全部回收成功后只播放一次动画，使用第一项的图标。

## 可选的素材工具

[Assets](../Assets) 已包含 90 张去重后的透明 PNG、114 条采样记录和 3 秒的 `Laugh.wav`。动画帧和相对嘴部坐标由 `Timing.json` 关联。目录内不包含原始录屏。

完成构建后，安装 FFmpeg 的开发者可运行 `bash Tools/preview.sh`，输出 `dist/奶龙废纸篓-效果预览.mp4`。该命令离线渲染示例文件夹动画，无需访问桌面。

[prepare.py](../Tools/prepare.py) 记录了原素材的裁剪、抠像、嘴部追踪及音频处理方式，需要 Python 3、NumPy、OpenCV 和 FFmpeg。时间点和裁剪框针对原始竖屏片段设定。若要处理其他获授权的片段，请先修改这些参数并在独立目录验证结果。
