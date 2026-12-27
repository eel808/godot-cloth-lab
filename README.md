# Godot Cloth Lab

Real-time cloth for Godot 4.8 · Forward+ · Vulkan

这个仓库提供两套独立的实时布料实现。ClothLite 适合同时出现在画面里的多片悬挂布料。tinyNeDO 使用神经求解器，适合试验带固定点的单层三角网格。它们都可以直接在 Godot 中使用，也可以通过附带的 Codex 技能管理。

![同镜头对比。左侧是蓝色波形动画，右侧是青色 ClothLite 布料。](docs/clothlite.gif)

左侧蓝布使用波形顶点动画。右侧青布使用实时约束、重力、风、移动上沿和球体接触。动图来自固定步长录制，不能用于判断设备帧率。

## 运行 ClothLite

在仓库根目录运行以下命令。Python 3.11 或更高版本即可生成演示，目标目录需要尚未创建。

```sh
python -I -B skills/godot-tinynedo/scripts/clothlite.py --demo ../ClothLite-demo
```

用 Godot 4.8 导入新目录里的 `project.godot`，通过 F5 运行。也可以直接复制 [ClothLite 工程模板](skills/godot-tinynedo/assets/clothlite) 到独立目录。请保留模板原件，避免编辑器缓存混入源码。

| 操作 | 效果 |
| --- | --- |
| 1 | 波形动画和实时布料并排对比 |
| 2、3、4、5 | 切换 12、24、48、96 片 |
| 空格、P、R | 阵风、暂停、重置 |
| S、Q | 切换实时投影、约束迭代次数 |
| B | 在 1920 × 1080 独立窗口测量 8 组场景，结果写到 Godot 用户目录 |

## 选择实现

| 方案 | 适用范围 | 使用说明 |
| --- | --- | --- |
| ClothLite | 每片 144 个物理点、529 个显示顶点。一个批次共享一次 GPU 派发，保留独立运动 | [运行时接入和测量](skills/godot-tinynedo/references/clothlite.md) |
| tinyNeDO | 单层三角网格、移动固定点、球体接触。附带 v2 FP32 权重和 Vulkan 内核 | [节点和验证](skills/godot-tinynedo/references/integration.md) |
| tinyNeDO 多实例实验 | 对照逐片读回、批量读回、GPU 直接显示 | [测试设计](skills/godot-tinynedo/references/scale.md) |

生成 tinyNeDO 单片演示或多实例实验，任选一条命令。离线模式使用已核验的本地资产。

```sh
python -I -B skills/godot-tinynedo/scripts/ensure.py --offline --demo ../TinyNeDO-demo
python -I -B skills/godot-tinynedo/scripts/scale.py ../ScaleLab-demo
```

两套运行时可分别放入已有项目。先读各自的接入说明，避免覆盖游戏主场景。ClothLite 仅处理上沿固定的矩形布片。当前演示没有整个人体碰撞、布料自碰或多人衣片互撞。布片数量无法直接换算为角色数量。

## 维护和验证

- [Codex 技能](skills/godot-tinynedo/SKILL.md) 可单独使用。安装时保留整个 `godot-tinynedo` 目录。
- [变更记录](CHANGELOG.md) 记录可复现的版本变化和已知限制。
- 修改实现后先在副本验证画面和运行日志，再更新对应的资源清单。运行 `python -I -B tools/check.py` 检查两套运行时和三种演示的离线完整性。该检查不会启动 Godot。
- 报告性能时请标明引擎版本、渲染器、分辨率、测试设备、实际可见布片数、投影设置和整帧 P95。录制与计时应分开进行。

## 来源与许可

本仓库的 Godot 移植基于 [wrong-nebula/tinyNeDO 的固定版本](https://github.com/wrong-nebula/tinyNeDO/tree/4add69b0a58375a8cace0a77036ca5d99e071dfa)。相关文件保留 [Apache-2.0 许可文本](skills/godot-tinynedo/assets/demo/addons/tinynedo/LICENSE)、[上游署名](skills/godot-tinynedo/assets/demo/addons/tinynedo/NOTICE) 和 [移植改动说明](skills/godot-tinynedo/assets/demo/addons/tinynedo/PORT.md)。上游技术来源包括 [Neural Deformable Optimizer](https://zhoujingyu.com/nedo/)。

ClothLite 独立实现不依赖 tinyNeDO 权重。此版本未为仓库其余独立作品另行指定许可证。
