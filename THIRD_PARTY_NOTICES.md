# ClothLite 的第三方来源与许可

本文记录 `v0.2.1` 的实际分发内容和 `v0.1.0` 的历史移植。`v0.2.1` 与 `v0.2.0` 使用相同的运行时和演示。仓库尚未为自身代码指定开源许可证。下列第三方许可各自适用于相应的作品。

## 当前版本

| 项目 | 用途 | 仓库包含的内容 |
| --- | --- | --- |
| ClothLite | 计算布片的惯性、风、结构与剪切约束和球体接触 | Godot 工程、运行时源码、着色器、部署和验证工具、文档与实录预览 |
| [Godot Engine](https://godotengine.org/license/) | 在 Godot 4.8 的 Forward+ 和 Vulkan 环境中运行。引擎使用 MIT 许可 | 提供工程文件，未附带引擎二进制文件、导出模板或游戏安装包 |
| [Ni-zav 的 Blender NeDO 插件](https://github.com/Ni-zav/nedo-blender#license) | 单独使用的 Blender 工具。插件声明为 GPL-3.0-or-later | 未打包该插件、原生模块或权重。ClothLite 运行时不调用 Blender |
| [wrong-nebula 的 tinyNeDO](https://github.com/wrong-nebula/tinyNeDO) | 历史移植使用的神经布料求解器 | 当前版本未包含该移植、上游计算内核或权重。技能沿用 `godot-tinynedo` 名称以兼容已有调用 |
| 演示素材 | 网格和装饰纹样由程序生成，界面按名称查询系统字体 | 预览来自演示工程，未打包字体文件、外部角色模型或贴图包 |

实现参考了 Godot 的[计算着色器教程](https://docs.godotengine.org/en/stable/tutorials/shaders/compute_shaders.html)、[MultiMesh](https://docs.godotengine.org/en/stable/classes/class_multimesh.html)、[RenderingDevice](https://docs.godotengine.org/en/stable/classes/class_renderingdevice.html) 和 [RenderingServer](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html) 文档。当前部署和离线检查脚本只导入 Python 标准库。

## 历史移植与署名

`v0.1.0` 的 Godot 移植使用 [tinyNeDO 固定版本](https://github.com/wrong-nebula/tinyNeDO/blob/4add69b0a58375a8cace0a77036ca5d99e071dfa/README.md)。其中 13 个 Vulkan 计算着色器、1 个 FP32 权重文件、`LICENSE` 和 `NOTICE` 与上游提交 `4add69b0a58375a8cace0a77036ca5d99e071dfa` 逐字节一致。

- **tinyNeDO** · Copyright 2026 wrong-nebula。上游提供 [Apache-2.0 许可全文](https://github.com/wrong-nebula/tinyNeDO/blob/4add69b0a58375a8cace0a77036ca5d99e071dfa/LICENSE) 和 [NOTICE 原文](https://github.com/wrong-nebula/tinyNeDO/blob/4add69b0a58375a8cace0a77036ca5d99e071dfa/NOTICE)。
- **Neural Deformable Optimizer** · 上游致谢 Jingyu Zhou 等人的 [NeDO 研究](https://zhoujingyu.com/nedo/)和[源码](https://github.com/zhojyu/nedo)。
- **Newton** · Copyright (c) 2025-2026 The Newton Developers。上游 NOTICE 说明其 WebGPU 碰撞处理经 NeDO 引用了 [Newton](https://github.com/newton-physics/newton) 的工作。

在本仓库切换到 `v0.1.0` 标签后，打开 `skills/godot-tinynedo/assets/demo/addons/tinynedo/` 可查看随包保留的 `LICENSE`、`NOTICE`、移植说明 `PORT.md` 和带有重写说明的 `tiny_nedo_cloth.gd`。再分发该部分时，请按 [Apache-2.0 第 4 条](https://www.apache.org/licenses/LICENSE-2.0)随附许可副本、保留适用的版权和署名声明，并在修改过的上游文件中显著标明改动。

## 导出游戏时

1. 随包分发 Godot 引擎时，向用户提供对应版本的引擎版权声明和 MIT 许可全文。依据 [Godot 官方分发指南](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html)核对引擎内的第三方组件，可随包提供同版本的 `COPYRIGHT.txt`。
2. 核对最终安装包中的插件、原生库、字体、模型、贴图、音频和权重。记录具体来源与版本，按各自的许可附上必要文件和署名。项目的部署脚本不会自动生成游戏的许可清单。
3. 若另行引入或分发 Blender 插件的源码、原生库或权重，应分别检查 [GPL-3.0-or-later](https://spdx.org/licenses/GPL-3.0-or-later.html) 和各组件的许可。单独运行工具不会自动让所有输出都受 GPL 约束，输出中包含的受许可内容仍需核对。
