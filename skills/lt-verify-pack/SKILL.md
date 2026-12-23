---
name: lt-verify-pack
description: 用于 LumenTrace 的源码构建、GLSL 矩阵检查、发行 ZIP 身份验证和 Iris 设置清点。只做静态验证，实机观感另测。
---

# 光影包构建与选项检查

在仓库根目录读取 [贡献指南](../../CONTRIBUTING.md)、[基线锁定](../../docs/qa/BASELINE.md) 和 [U01–U04](../../docs/qa/COMPATIBILITY.md)。确认当前 VERSION、分支、已有工作区差异与构建输出路径。禁止为测试切换正在开发的工作树。先找 Python 3.10+ 与 glslangValidator，缺少的工具单独记录。

```sh
python -B -m unittest discover -s tests -v
python -B scripts/validate.py --matrix
python -B build.py
python -B skills/lt-verify-pack/scripts/audit_pack.py dist/LumenTrace-VERSION.zip
```

用 VERSION 文件内容替换文件名中的 VERSION。构建会写 dist，已有同名且非本轮生成的工件先保护。可在隔离构建目录执行。分开保存退出码和日志，失败不得沿用旧 ZIP。复构建比 SHA-256，检查 ZIP 内版本、三维度入口、许可证和 PROVENANCE.md。

[audit_pack.py](scripts/audit_pack.py) 从 ZIP 中读取 LumenTrace 当前单行菜单和 lib/config.glsl，输出 JSON 选项、可达页、取值、翻译、预设及待实机验证项。用 --baseline --sha256 后跟独立取得的发行摘要核验 A。输出用于生成 U02 的逐项记录。新语法、条件分支、独立宏文件、自定义滑块或别名需同步更新检查器，不能删除合法功能迁就脚本。检查脚本无权判定 Iris 实际链接和选项效果。

比较 A、候选和上版清单。逐一解释被删键、改名、分档变化和默认值变化。用 [设置检查表](../../docs/qa/COMPATIBILITY.md) 实测侧车、控件、重启和依赖行为。报告至少列版本、SHA、页数、选项数、失败列表及缺少的证据。
