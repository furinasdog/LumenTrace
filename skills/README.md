# LumenTrace 项目内测试技能

项目入口见 [TODO](../TODO.md)。这些文件随源码分发，无需安装，也无需修改 AI 的全局设置或自动执行任何命令。在仓库根目录工作，按任务直接打开下列 SKILL.md。其他代理只需能读取 Markdown 和运行适用工具。每份技能都可独立阅读。

| 使用时机 | 技能与交付 |
|---|---|
| 先检查包和预设 | [lt-verify-pack](lt-verify-pack/SKILL.md) · 构建、哈希、选项清单 |
| 查找发布页、取得模组和资源夹具 | [lt-fetch-fixtures](lt-fetch-fixtures/SKILL.md) · 来源、许可、版本与依赖锁定 |
| 无人值守启动、截图并退出 | [lt-capture-client](lt-capture-client/SKILL.md) · 状态机、驱动要求与异常处置 |
| 截图和动态画面对照 | [lt-compare-render](lt-compare-render/SKILL.md) · 同机位双基线与盲评证据 |
| 限制显存并测帧时间 | [lt-budget-gpu](lt-budget-gpu/SKILL.md) · M2/M6 分组和原始数据统计 |
| 复现模组与显示冲突 | [lt-compat-matrix](lt-compat-matrix/SKILL.md) · 最小复现与组合判定 |

首轮先做 G0 和 C00，确认所需硬件、世界和外部测试驱动，再扩展矩阵。填写 [版测记录](../docs/qa/REPORT.md) 与 [逐项清单](../docs/qa/checklist.csv)。当前指定基准为 LumenTrace 0.4.6 和 iterationRP 0.8.31。无基准、驱动或设备时先报告具体缺项，只做已授权且独立可验证的部分。

技能使用仓库现有入口，新增 Python 工具只需标准库。测试代码与手册遵循仓库 [许可证](../LICENSE)。仅包含独立编写的流程和工具，不携带游戏、第三方光影、账号、存档、驱动或受限资源。没有自动安装、自动运行客户端、上传或推送步骤。
