---
name: lt-capture-client
description: 在 LumenTrace 需要 headless 式启动 Minecraft 客户端、进入世界、复拍视角、抓取帧缓冲和正常退出时使用。依赖可用的客户端自动化驱动。
---

# 隐藏窗口客户端采集

目标是无人值守的真实渲染客户端。必须有能创建 OpenGL 上下文的图形会话、已授权的本地游戏、隔离 gameDir、可控测试世界和兼容的测试驱动。服务端 nogui 或 JVM 的 java.awt.headless=true 均不能代替该客户端。参考 [GLFW 隐藏窗口说明](https://www.glfw.org/docs/latest/context_guide.html)。

## 先确认驱动

独立光影仓库不内置 Minecraft 或自动启动器。检查本地是否已有可信的 Fabric 测试驱动或外部 benchmark 工程。历史外部工程可能包含 tools/benchmark/run_benchmark.py、BenchmarkWindow、ClientFrames 和 Benchmark。先读该版本的路径常量、构建输入、帮助、准备操作、联网与退出逻辑，确认它可以明确加载指定 ZIP，并验证哈希。禁止假定历史工具会测试当前工作树。仅当外部驱动确实存在且通过上述检查时，在它自己的根目录核对下列入口。

```sh
python -B tools/benchmark/run_benchmark.py --help
python -B tools/benchmark/run_benchmark.py run --smoke
```

smoke 只验证驱动。驱动若会构建其他光影、覆盖存档、自动拉取未核实依赖或不能记录当前包身份，停止该路线。没有驱动时写明缺少下列哪一环，保留静态验证，不能编造结果。此技能是协议和操作指南。

## 驱动必须满足的状态机

1. **Prepare**。独立目录下放入已验证 ZIP、最少依赖、固定设置与测试世界副本。只读母本，避免同步锁文件、真实账号、多人列表和语音模组。不改安全软件、系统音量或个人实例。仅启动本轮进程，记录 PID 与时间。不得在日志中写令牌。
2. **Context**。在创建 GLFW 窗口前设置 GLFW_VISIBLE 为 false，并保证初始化后不被再次显示。隐藏窗口下渲染到有效 FBO，后台不暂停、不自动降低帧率。核实 GL_VENDOR、GL_RENDERER、GL_VERSION、真实分辨率和 Iris 实际加载包。软件渲染、空白 FBO 或 shader 回退均判失败。Windows 启动后台辅助进程时使用隐藏窗口。
3. **WorldReady**。等待本地玩家、维度、区块与必要 LOD 可见，关闭暂停和遮挡界面。用驱动在授权的测试副本里锁定天气、时间和相机。记录实际眼位、角度、FOV 及渲染统计。建议位置误差 ≤0.02 格、角度误差 ≤0.1°。用 [场景卡](../../docs/qa/SCENES.md) 重放。
4. **Warm → Measure**。预热至少 30 秒且后台加载趋稳，清零统计，使用单调时钟记录每帧区间至少 60 秒。无读回、压缩或外部录屏。输出列 frame,frame_ms，连续帧编号。记录隐藏窗口的指标口径，并在可见窗口复测后台限帧风险。
5. **Capture**。回放同轨迹，分别在最终色调映射完成、HUD 绘制前后读取正确帧缓冲。按驱动坐标约定检查上下方向、行对齐、色彩空间、透明通道和尺寸。等异步读回与 PNG 写盘完成。检查非全黑/白、非菜单、非上一场景，保存首尾帧、时戳、实际世界及镜头。原生 HDR 需专用读回与真实显示链，普通 PNG 仅作 SDR 证据。
6. **Exit**。等待截图队列完成，调用客户端正常断开单人世界、写盘并退出。确认原进程退出、无崩溃报告且输出可读。建议启动 180 秒、就绪 180 秒、退出 30 秒超时，首次 LOD 生成单独计划。超时先请求本轮驱动正常关闭，保存日志并标记失败。进程归属不明时禁止终止，禁止批量结束 Java。仅在明确获准后清理本轮隔离目录。

产物及通过条件见 [G1 和 G3](../../docs/qa/ACCEPTANCE.md)。无显卡的 CI 可以运行静态检查，不能签署图像、HDR 或性能结论。
