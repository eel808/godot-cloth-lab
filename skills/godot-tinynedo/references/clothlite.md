# ClothLite 轻量多实例布料

适合固定上沿的矩形单层衣片、披风片、旗帜和装饰布。局部坐标中 +X 向右，+Y 向上，+Z 朝观察者。每片展开约 1.40 × 1.35 米，上沿收褶。每片独立求解重力、惯性、风、牵引、结构与剪切约束和一个局部球体。显示端另加小幅细褶。没有自动绑骨、任意蒙皮服装重建、整个人体碰撞、布片互撞、自碰或连续碰撞。紧身袜、鞋子和闭合裙子要先评估蒙皮、骨骼或分区代理。

## 选择起点

- 要求多实例并为光影和其他物理留出大幅余量时，先保留下摆惯性、轮廓、回弹，再降低细褶和投影成本。现有演示提供固定分组，未自动按视距切档。
- 可从 1080p、60 帧、24 片、每子步 6 次迭代、布片投影关闭起步。把同镜头开关布料引起的整帧增量约 1 毫秒作为目标，整帧 16.67 毫秒。根据真实游戏余量调整。优先整批停算不可见区域、减少近处阴影覆盖，再考虑 4 次迭代。每次改档复查碰撞和拉伸。
- 报告测试时注明设备、负载、分辨率、版本及覆盖范围。布片数不能换算成角色数。请在目标硬件的真实场景里复核，避免将性能目标当成已测结果。

## 本地校验与安全复制

从技能根目录用 Python 3.11 以上运行 [clothlite.py](../scripts/clothlite.py)，按需选一条。每条命令自动核对[本地清单](clothlite-lock.json)，全程离线。只有需要更新本地快照时才用确认过的源码替换，重新生成清单并复验。

```powershell
python -I -B -X utf8 scripts/clothlite.py
python -I -B -X utf8 scripts/clothlite.py --demo "全新的演示目录"
python -I -B -X utf8 scripts/clothlite.py --check "已有工程根目录"
python -I -B -X utf8 scripts/clothlite.py --addon "已有工程根目录"
```

无参数只核验。只看演示时用 --demo。接入前检查目标渲染器与 --check 结果。absent 只表示未找到运行时，windows_driver_setting 来自配置文件。显式 D3D12 或未指定驱动时，提示当前只验证了 Windows Vulkan，实际驱动以启动日志为准。保留目标工程的渲染设置。

--addon 仅在目录缺失时添加 addons/cloth_lite。already-installed 表示已有相同文件，keep-local 或 hold 时检查差异，保留本地修改。不要把演示的主场景和设置复制进已有游戏。无需启用编辑器插件。导出游戏时将 *.comp 加入非资源文件导出过滤器，另行实测导出包。

## 接入

[运行时节点](../assets/clothlite/addons/cloth_lite/cloth_batch.gd) 按可见区域分批。每个工作组只处理一片，单批共享一次计算派发、位置及法线纹理和 MultiMesh。物理网格 12 × 12，显示 23 × 23，60 Hz 固定步长，每步两个 1/120 秒子步。上沿按弧长布点。正常运行无需每帧读回顶点。

```gdscript
const Panels = preload("res://addons/cloth_lite/cloth_batch.gd")
var cloth := Panels.new()

func _ready() -> void:
    cloth.capacity = 24
    cloth.demo_motion = false
    cloth.trim_enabled = false
    add_child(cloth)
    await cloth.online
    if not cloth.ready_for_use:
        push_error(cloth.device.issue)
        return
    cloth.set_count(1)
    cloth.place(0, Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)))
    cloth.drive(0, Vector3.ZERO, Vector3.ZERO, Vector4(0, -0.1, -0.35, 0.24))
    cloth.restart()
```

- 加入场景前指定 capacity、shadow_casting、cloth_map。用 set_count(n) 启用前 n 片，0 停算。默认 auto_step 开启。隐藏整个节点可暂停自动步进。传送后 reset_sheet(i)。
- place 设置批次内的安装变换。跟随移动角色时，按帧通过 drive 传入局部上沿位移、惯性加速度和球心与半径。单纯移动安装变换不产生惯性。位移长度上限 0.5 米，加速度逐轴限幅 24 米每二次方秒，半径 0 到 0.55 米，零关闭接触。检查返回值。输入变化后合批上传，参看 [逐片驱动和测试](../assets/clothlite/trials.gd)。

## 演示与验收

对新生成的副本检查资源引用、导入和 GDScript 编译，运行 headless 的 res://checks.gd 检查显示着色器。计算着色器和实际运动需要真实 GPU。Godot 4.8 以 Forward+ 和 Vulkan 在独立窗口运行。F5 默认 24 片，1 为单片近景，2 至 5 为 12、24、48、96 片，空格阵风，S 切换实时投影和接影墙，Q 切换迭代，P 暂停，R 复位。用户要看画面时交付实际片段或关键帧。

按 B 在 1920 × 1080 测试并显示结果，文件保存在 user:// 下的新 Results 目录。也可按任务使用命令行，每个模式给出独立、尚不存在的输出目录。以下示范计时模式。只在需要跑分时运行。

```powershell
& $godot --path $project --resolution 1920x1080 --rendering-method forward_plus --rendering-driver vulkan --disable-vsync --audio-driver Dummy --log-file $log -- test "out=$newAbsoluteDir"
```

- test 检查退出码、日志无错误、LAB_END true、timing.json 的 complete、8 组、各组 240 帧及 timestamps_ok。缺测项如实标记。重复时可在 test 后加 reverse。对比关闭、只绘制、动态、再次关闭。整帧中位差取 live.frame50 减去 before.frame50 和 after.frame50 的平均，另报 live.frame95、misses、kernel95、submit95 和 viewport95。viewport_delta 是视口 GPU 中位差。测量区间可能重叠，不相加。24* 含逐片外部输入。正式计时关闭录屏。
- verify 检查 sanity.json 的 pass_all、自由点响应、相邻布片偏差、固定点误差和 96 片抽样。trajectory.bin 每条为小端 uint32 步号，随后 96 × 144 个点，每点 8 个 float32，前四个是上一子步的 xyzw，后四个是当前位置。抽样点通过不保证显示网格全程无穿插。
- preview 或 record 在 -- 前加 --fixed-fps 60，替换 test 参数。前者输出 PNG 关键帧，后者输出 frame_0001.jpg 到 frame_0840.jpg。按 60 帧每秒编码并核对 14 秒时长，固定步长录制不证明实时帧率。

## 发布与署名

- 更新仓库时，检查根目录的 `THIRD_PARTY_NOTICES.md`。分别记录随包分发的代码和素材、单独使用的工具与历史版本的依赖。新增或替换外部组件时，核对来源、版本、许可原文和改动说明。
- 发布游戏时，对照最终安装包检查插件、原生库、模型、字体、音频、贴图和权重。若随包分发 Godot 引擎，按[官方指南](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html)附上引擎版权声明、MIT 许可文本及适用的第三方声明。部署脚本只复制源码，不生成成品的许可清单。
- 若重新引入历史移植，核对上游许可和署名，按许可要求保留声明并标明改动。来源或授权范围未确认的项目要单独列出。
