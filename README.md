# Godot Cloth Lab · ClothLite

ClothLite 用一个 GPU 批次模拟多片悬挂布料，适合旗帜、矩形披风片和场景装饰。每片有 144 个物理点、529 个显示顶点，独立响应风、惯性、移动上沿和一个局部碰撞球。示例工程在 Godot 4.8、Windows、Forward+ 和 Vulkan 下验证。

![ClothLite 单片近景、24 片同屏与 48 片实时投影](docs/clothlite.gif)

动图依次展示单片近景、24 片同屏和 48 片实时投影。画面来自固定步长录制，实际帧率需在目标设备测量。

## 快速运行

从仓库根目录执行以下命令。需要 Python 3.11 或更新版本，目标目录应尚未创建。

```sh
python -I -B skills/godot-tinynedo/scripts/clothlite.py --demo ../ClothLite-demo
```

用 Godot 导入新目录中的 `project.godot`，按 **F5** 运行，默认显示 24 片。也可以直接将 [ClothLite 工程模板](skills/godot-tinynedo/assets/clothlite) 复制到独立目录运行。

| 按键 | 操作 |
| --- | --- |
| 1 | 查看单片的收褶、惯性和回弹 |
| 2、3、4、5 | 分别显示 12、24、48、96 片 |
| 空格、P、R | 阵风、暂停、复位 |
| S、Q | 切换实时投影、约束迭代次数 |
| B | 在 1920 × 1080 独立窗口测量 8 组场景，结果写到 Godot 用户目录 |

## 接入游戏

把下面的 `../MyGame` 换成包含 `project.godot` 的工程根目录。先检查，再按需添加运行时。脚本会保留已有文件和项目设置。

```sh
python -I -B skills/godot-tinynedo/scripts/clothlite.py --check ../MyGame
python -I -B skills/godot-tinynedo/scripts/clothlite.py --addon ../MyGame
```

运行时位于 `addons/cloth_lite`，无需启用编辑器插件。导出时记得把 `*.comp` 加入非资源文件过滤器。见[节点用法、驱动参数和验收方法](skills/godot-tinynedo/references/clothlite.md)。

当前实现仅处理上沿固定的单层矩形布片，支持逐片移动固定点。没有全身碰撞、布片互撞或自碰。布片数不能直接换算成角色数。评估性能时建议在实际场景中分别测量关闭布料、静止布片和实时解算，并单独记录投影设置与整帧 P95。

## 来源与许可

ClothLite 直接使用 Godot 的计算和渲染接口。当前版本不依赖 Blender NeDO 插件或 tinyNeDO 权重。旧版移植的来源、署名和许可证保留在 `v0.1.0` 标签中。

[第三方来源与许可](THIRD_PARTY_NOTICES.md) 列出了插件、技术参考和导出游戏时应核对的声明。本仓库尚未为自身代码指定开源许可证。

## 维护

- 复制整个 [Codex 技能目录](skills/godot-tinynedo) 即可安装。为兼容已有调用，目录名与调用名保持不变。
- 运行 `python -I -B tools/check.py` 离线核验模板、生成演示并测试已有工程的修改保护。此检查无需启动 Godot。
- [变更记录](CHANGELOG.md) 列出各版本的更新。
