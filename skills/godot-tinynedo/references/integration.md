# 集成与验证

## 使用范围

原项目 Godot 目录有初始化代码，当前快照另写逐步求解、网格更新和节点生命周期。来源、改动和打包注意事项见 [PORT.md](../assets/demo/addons/tinynedo/PORT.md)。分发保留 LICENSE、NOTICE 和改动说明。Godot 导出时将 *.comp、*.bin 与许可文件纳入非资源导出，并在目标平台实测。

1. 打开新建项目的 project.godot，F6 运行选中的场景或 F5 运行主场景。空格暂停，R 重置，G 显示布面网格，C 切换正斜、侧面和背面。命令行用 `Godot --path 工程目录 --rendering-method forward_plus --rendering-driver vulkan`，轻量档追加 `-- fast`。标准档每步 2 子步、每子步 8 次迭代，轻量档 1 子步、6 次迭代。物理频率为 60 Hz。固定帧率采样不代表实时 FPS。
2. 接入已有项目时用独立的非蒙皮代理网格。导入后新增 TinyNedoCloth 节点，或用 preload("res://addons/tinynedo/tiny_nedo_cloth.gd").new()，先赋值再 add_child。它靠 class_name 注册，不需要在插件面板启用。渲染器需支持 RenderingDevice，不支持 Compatibility。
3. 设置 target_mesh_instance，输入须为一个有索引的三角面表面，使用米制坐标、连续拓扑、有效缩放，无形态键和骨骼权重。pin_indices 优先，留空时按顶点色红通道大于 0.5 固定。检查全白色是否意外全固定。pin_driver 可指向一个 BoneAttachment3D，所有固定点随这一个节点移动。sphere_driver 为球心节点，sphere_radius 用世界米值。未配置球体时仅有地面。不要让初始服装和碰撞体相交。stop() 还原原始网格。
4. 该实现不保留切线，不适合直接覆盖带法线贴图的角色模型。面密度、弯曲、拉伸、阻尼和摩擦是解算参数，材质另做。没有人体整网格、自碰、布层间互撞与高速连续碰撞保证。近景先试局部衣片，远景保持蒙皮或预烘焙，量测 GPU 同步和逐帧重建网格的代价。

## 验证

- measure.py 对新演示依次跑 node_test.gd（移动固定点和还原）、verify.gd（相同初态跳过神经更新作对照）、标准和轻量两档。检查 NODE_PASS、TINY_TEST_PASS、CLOTH_RESULT。默认一档 300 步，前 30 步剔除，统计 solver.step 到更新 ArrayMesh 完成的墙钟耗时。没有计入整帧渲染与截图。记录同机运行条件，不能直接用中位数推算游戏帧率。
- 使用 --camera-check 输出侧面和背面检查。若要采集完整布面，可运行 `Godot --path 工程目录 --rendering-method forward_plus --rendering-driver vulkan --fixed-fps 60 --quit-after 330 -- frames=300 trace "out=新目录绝对路径"`。用空目录，防止盖掉旧帧。输出每两个物理步一张 PNG，mesh.bin 记录每步顶点和球心。
- 用具备 NumPy 的 Python 执行 `scripts/check_contact.py 新目录/mesh.bin`。仅用于随附 45 × 37 演示网格和半径 0.367 米的球。它按每个采样时刻的三角面到球心最近点核对间距，无法排除子步之间的穿插和布料自交。另看镜头遮挡、固定点、折叠和回落。
- 当上游或项目改变时复核模型布局、缓冲区绑定、推送常量大小、障碍同步、固定点偏移和清理顺序。按上游 Git 树核对原始文件，确认新权重 SHA-256 和浮点格式，再更新本地清单。不要把工作区测试缓存、上游未知脚本或整个工程放入全局技能。
