# 正式基线锁定

| 样本 | 指定版本 | 初始状态 |
|---|---|---|
| A · LumenTrace | 0.4.6 | PENDING。编写时本地发行目录与 GitHub 已发布版本只核到 0.4.5 |
| B · iterationRP | 0.8.31 | [已登记参考包摘要](ACCEPTANCE.md)。每个测试点需独立核验 |
| D · 上一个稳定版本 | 随候选更新 | 仅诊断差异，不能代替 A |

### 首次取得 A

1. 只读检查 [项目发行页](https://github.com/furinasdog/LumenTrace/releases) 与本地缓存。若已有 GitHub CLI，可查询下方命令。确认是正式 v0.4.6 标签且资产名称和来源正确。记录 tag 对应的实际提交，带注释标签须解析到 commit。不能把 main 或开发 ZIP 冒充发行包。
2. 已获下载授权时，把 ZIP 和发布者的 SHA-256 校验文件保存在 Git 忽略的独立夹具目录。先比发布摘要，再核 ZIP 内 VERSION、选项和公告。摘要来源无法验证时保留 BLOCKED。不得修改标签、发布资产或用户现用的实例。
3. 使用下方检查器，强制传入从发行说明或校验文件独立取得的摘要。将输出归档，确认 0.4.6 的实际三档与新增选项。若与 0.4.5 不同，更新 [设置检查](COMPATIBILITY.md) 的正式实测表，保留迁移对照。
4. 用同一客户端重跑 A 两次测波动，锁定三档设置、资源/模组顺序、场景和原片。由维护者记录来源 URL、提交、哈希与归档清单，替换 [G0](ACCEPTANCE.md) 的 PENDING 及本页状态。后续所有版本复用本基准，不随最新版本自动漂移。若环境改变，同时重测 A、B、C。

```sh
gh release view v0.4.6 --repo furinasdog/LumenTrace --json tagName,isDraft,isPrerelease,assets,url
python skills/lt-verify-pack/scripts/audit_pack.py build/qa/fixtures/LumenTrace-0.4.6.zip --baseline --sha256 PUBLISHER_SHA256
```

用实际 64 位十六进制摘要替换 PUBLISHER_SHA256。不存在样本或参数错误时脚本应失败。可以继续执行候选的构建、单测、兼容性预排与旧版本迁移验证，正式 G2/G3 对照必须保持阻塞。
