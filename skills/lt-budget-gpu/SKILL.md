---
name: lt-budget-gpu
description: 用于 LumenTrace 的 2 GB 与 6 GB 显存限制、30 FPS 达标、1% Low、重复测试和同条件性能比较。仅有大卡占用数据时不能签署硬限额通过。
---

# 显存限额与帧时间测试

先读 [G3–G4](../../docs/qa/ACCEPTANCE.md)。优先使用现成 2 GB 与 6 GB 真实独显测试机，或有明确本地显存上限且能创建所需 OpenGL 上下文的预配置硬分区。无权限时不修改驱动、固件、虚拟化和全局 GPU 设置。

1. 记录显卡型号、PCI/适配器标识、驱动、可见专用容量、限制来源和渲染进程。把 GL_RENDERER 与被测设备交叉验证。分别记录本地驻留、非本地/共享占用、预算和逐秒峰值。可用现有系统或厂商工具，先确认指标是进程还是整卡。无法读进程值时标明观测限制。
2. 2 GiB 跑 FAST，6 GiB 跑 BALANCED，6 GiB 另跑 QUALITY。以锁定的 0.4.6 对应预设为准，记录所有实际开关。相同输出分辨率、视距、LOD 和资产，禁用动态降档。分别跑冷启动、三轮正式稳态和 15 分钟压力。真实设备不足时交付待测组合和环境要求，绝不靠填满其他进程显存模拟。
3. 将每个计时区间导出 UTF-8 CSV，必需列 frame,frame_ms。每行一帧，连续整数帧号和正的有限毫秒数。保留原始文件，禁止删除卡顿帧。静态和运动分开。完整记录采样时钟、掉帧与读回影响。

```sh
python -B skills/lt-budget-gpu/scripts/frame_stats.py build/qa/run/frametimes.csv
python -B skills/lt-budget-gpu/scripts/frame_stats.py build/qa/stress/frametimes.csv --seconds 900
```

[frame_stats.py](scripts/frame_stats.py) 输出逐帧统计、最慢从帧边界开始的完整一秒与 60 秒滑窗，完整时间窗的帧数按完成时刻计。返回 0 仅表示所给时间序列的平均及 60 秒窗口 ≥30 FPS，1 表示低于目标，2 表示输入不合格。不能验证设备限制、画质、稳定性和真实场景。若有共享显存回迁或帧时间尖峰，将曲线与同秒日志对齐分析。

4. 各组合分别列三轮与中位数，保留慢帧和最坏窗口。不混合机型、CPU 受限场景、后端、隐藏渲染和真实呈现。记录 G3 对 B 速度比及对 A 帧时间变化。验收表每档分别写 PASS、FAIL 或 BLOCKED。
