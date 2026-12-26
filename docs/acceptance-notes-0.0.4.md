# 0.0.4 验收映射说明（Acceptance Notes）

本文件对应独立模拟验收的“有条件通过”收尾项，用于把冻结申报书（0.0.3 / HEAD `ebfc801`）与当前 0.0.4 仓库状态逐项对齐。它不修改申报书正文，也不改变任何判定逻辑、阈值、类型或公开签名。

## 1. 版本演进与核心铁律

- 申报书冻结版本：`0.0.3` / HEAD `ebfc801`。
- 当前版本：`0.0.4`（`moon.mod:3`），已发布 mooncakes v0.0.4 与 GitHub Release；分支基线见 `git log`（0.0.4 升版 PR #21）。
- 核心铁律**未改变**：
  - 终态只有 `Proven(Proof)` 与 `NotVerifiable(JudgmentAdvice)`；`NotVerifiable` 永不携带证书（`src/verification/judgment.mbt:135-138`）。
  - `Proof` 只有候选级 `RefutationCertificate` 与 `EnclosureCertificate` 两型（`judgment.mbt:84-87`）。
  - 拒绝唯一来源是候选级区间残差下界 `RefutationCertificate`（`credibility.mbt:1287-1313`）。
  - 接受唯一来源是 `EnclosureCertificate`，证书签发与重放固定 naive Krawczyk，仿射与 naive 不一致时以 naive 为准。
  - κ 下界拒绝侧零改动，只进入 `JudgmentAdvice`，类型上不可达 `Rejected`。

## 2. 三条承重性质与 137 行快照锚点

数据来源：`audit/snapshots/snapshot-2026-12-15.txt`（137 行，末尾 `Total tests: 1, passed: 1, failed: 0.`）。以下使用章节/板块名称与指标名锚定，不依赖易漂移的行号：

| 性质 | 指标与快照锚点（章节/板块） | 对应证据 |
| --- | --- | --- |
| 判决即证明 | 板块 3「核心不变量（铁律）」快照行 50-53：`unproven_terminal = 0/480`、`misaligned_paths = 0/480`、恶意供盒 240 例误杀 0、调用方对抗 240 例 `false_kills=0` | `docs/audit-report.md` §3 板块 3；`judgment_test.mbt:249-260`、`audit_master_test.mbt:833-836` |
| 包围有效性 | 板块 5「仿射后端与数值稳健性」快照行 54、56、60、61、65：product `10000000/0`、power `100000/0`、`fallback_active=1779`、B5 `outside=false` | `docs/audit-report.md` §3 板块 5；`affine_adversarial_test.mbt:187-203`、`rejection_regression_test.mbt:788-846` |
| 残差显式余量 | 板块 5 快照行 62、64：B6 `undercounts=0`、`margin_violations=0`、`explicit_margin_cases=145`、`unrounded_undercounts=513`、`explicit=true`、`checked=145`、`independent_checked=1000`；区间核边界 `checked=23`、`violations=0` | `docs/audit-report.md` §3 板块 5；`rejection_regression_test.mbt:977` B6、`interval_test.mbt` |

第 45 行固定锚点：`仿射带证对账（hull_safe）`——签发 27/27、附证 27/27、缺失 0、重放 27/27、naive 一致 27/27、收紧 27/27、拒绝 0、负对照 9/9 拒（`audit/snapshots/snapshot-2026-12-15.txt:45`）。

## 3. 申报书第五节与第六节逐项对照

### 3.1 第五节：三封驳回闭环

1. **驳回一（仿射不健全 / 漏报）**：旧交集内缩 clip 已禁用，退化为 naive sound hull（只放宽不裁真）；B5 冻结夹具永久保留且 `outside=false`；共享符号、`Aᵏ` 连乘与随机结构语料合计 `10,500,000` 样本 0 命中，`fallback_active=1779`（`docs/claim-closure.md` 驳回一；快照板块 5）；默认后端为 `Affine`，但 `hull_safe` 门控与 naive 重放权威不变（`credibility.mbt:892-967,1326-1337`）。
2. **驳回二（残差没有显式余量）**：残差吸收链显式乘 `(1+ε)`，`ε` 由 `γ_n` 向上舍入推导；B6 `checked=145`、`undercounts=0`、`margin_violations=0`、`explicit=true`；WP-3 独立语料 `checked=1000`、`unrounded_undercounts=513`（`docs/claim-closure.md` 驳回二；快照行 62；`rejection_regression_test.mbt:977`、`affine_residual_margin_test.mbt`）。
3. **驳回三（无证终态）**：`Judgment` 类型层只允许 `Proven(Proof)` / `NotVerifiable`；`Proof` 只允许候选级 `RefutationCertificate` / `EnclosureCertificate`；480 例固定语料 `unproven_terminal=0`、`misaligned_paths=0`（`docs/claim-closure.md` 驳回三；快照行 50-51；`judgment.mbt:84-87,135-138,157-200`）。

### 3.2 第六节：下月计划承诺项

- **κ 下界独立链证书（接受侧闭合）**：已实现 `src/verification/kappa_lower.mbt` 的 `KappaLowerCertificate` 与 `verify_kappa_lower_certificate`，接受侧以 `AcceptanceCertificate.kappa_lower` 字段附证并逐位重放（`certificate.mbt:84,840-846`；`credibility.mbt:1011-1016`）；固定构造 30 例接受证书 `kappa_lower` 30/30、重放一致 30/30、缺失 0（快照行 44）；拒绝侧零改动，终态 0/30、advice 30/30、`certificate=None` 30/30（快照行 42）。**语义收敛声明**：由于 κ 下界是相对误差下界而非单侧绝对误差界，字面“下界超限即拒”不用于构造 `Rejected`，而收敛为“`d_lower > threshold` 时拒绝签发附证（返回 `None`）、不触发 `Rejected`”（`kappa_lower.mbt:84-128`；`kappa_lower_test.mbt:81-93`；`kappa_boundary_test.mbt:149-155,159-176` 的 `kappa-lower-misuse` 4/4 赋值级负对照）。
- **仿射后端进入证明链（后端侧闭合）**：按 `docs/affine-tcb-assessment.md` 采用形态 B，而非形态 A 全量仿射重放。`AcceptanceCertificate.affine_image : IntervalVector?` 为可选字段（`certificate.mbt:85`）；复核器只做 O(n) `hull_safe(value, image)` 对账，校验失败即证书验签失败关闭（`certificate.mbt:848-855`）；签发侧仅在 `CertificateBackend::Affine` 且 `hull_safe` 通过时附证，失败为 `None` 不翻转 verdict（`credibility.mbt:1019-1046`）。固定构造 27 例：签发/附证/重放各 27/27、naive 一致 27/27、收紧 27/27、拒绝 0；9 类反例级负对照 `checked=9, accepted=0`；480 例回归不变量未变（`affine_certificate_backend_test.mbt:129-207,210-395,399-408`；快照行 45）。明确不是形态 A（不将 1059 行仿射算术并入最小复核器）。
- **模型到实现桥（形式化延伸）**：`.mbtp` 逻辑体不支持 `Float`（`[4207] unsupported primitive operator in logic body`，见 `docs/formal-verification-probe.md:14-22,80-85,156-236`），因此以 `Int32` 位模式建模：`next_up_bridge` 7 条 lemma（`proofs/affine/src/next_up_bridge/next_up_bridge.mbtp`）+ `float_hull_bridge` 4 条 lemma（`proofs/affine/src/float_hull_bridge/float_hull_bridge.mbtp`），两包已加入 Linux CI `formal-verify` 白名单（`.github/workflows/ci.yml:145`）。zero / `-0.0` 位模式已对齐生产 `src/verification/interval.mbt:37-72` 特判（`next_up_bits(-2147483648)=1`、`next_up_bits(0)=1`、`next_down_bits(0)=-2147483647`）；`next_up_bridge` 负半区 lemma 前置条件已从负 NaN 区 `-8388608 < bits < 0` 修正为有限负值/负零区 `-2147483648 <= bits < -8388608`。明确不建模 IEEE-754 指数/尾数分解、次正规数舍入、NaN 传播与 32 位溢出；不是生产 `Float` 实现证明。
- **申报重交冻结**：`audit/snapshots/snapshot-2026-12-15.txt` 为 137 行；与 135 行旧快照 `snapshot-2026-12-12.txt` 仅 4 处差异（第 32 行日期、第 42 行标题、第 44 行新增 κ 下界附证行、第 45 行新增仿射带证对账行）；`claim_anchor_test.ps1` 静态含 17 个 audit anchors，预期 `CLAIM-ANCHOR PASS scope=All audit_rows=17`；`audit_master_test.mbt` 以双跑逐行断言验证幂等（运行时以测试/CI 为准）。

## 4. 运行时证据清单

| 命令（仓库根目录） | 预期关键字/结果 |
| --- | --- |
| `moon test src/verification/audit_master_test.mbt --no-parallelize --filter 'audit master emits*'` | `AUDIT-TABLE idempotent_rows=102`；审计表含 `unproven_terminal`、`misaligned_paths`、第 45 行仿射对账等 |
| `moon test src/verification/affine_certificate_backend_test.mbt --no-parallelize` | `acb|affine-evidence|issued=27|with_affine_evidence=27|evidence_missing=0|verified=27`；`acb|consistency|affine_naive_consistent=27|affine_naive_mismatch=0`；`acb|tightening|affine_strictly_narrower=27|with_affine_evidence=27`；`acb|reject|rejected=0`；`acb|negative|checked=9|accepted=0`；`acb|regression|judgment_cases=480|unproven_terminal=0|misaligned_paths=0|malicious_box_false_kills=0` |
| `moon test src/verification/kappa_lower_test.mbt --no-parallelize` | 签发/重放、退化括号拒绝签发、六类篡改拒绝、非有限/形状错误输入拒绝 |
| `moon test src/verification/kappa_lower_advisory_test.mbt --no-parallelize` | `WP-H verdict=NotVerifiableFromResidual ... cert=false`，advice 含 `拒绝侧不签发 κ 下界证书` 与 `KappaLowerCertificate 附证` |
| `moon test src/verification/kappa_boundary_test.mbt --no-parallelize --filter 'WP-I kappa negative*'` | `NC-KAPPA counterexample-level replayable=4/4` |
| `moon test src/verification/judgment_test.mbt --no-parallelize --filter "judge terminal*"` | `cases=480`、`unproven_terminal=0`、`misaligned_paths=0`、`malicious_box_false_kills=0` |
| `moon test src/verification/failure_mode_test.mbt --no-parallelize` | obvious 70/70、near 0/70 误杀、middle 50/50 台账与 0 违例 |
| `moon test`（全量） | `Total tests: 125, passed: 122, failed: 0, skipped: 3.` |
| `moon check --target all`、`moon fmt --check` | 零错误/格式干净 |
| `powershell -NoProfile -File src/verification/claim_anchor_test.ps1` | `CLAIM-ANCHOR PASS scope=All audit_rows=17` |
| Linux CI `formal-verify`（`.github/workflows/ci.yml`） | 白名单 11 包（含 `next_up_bridge`、`float_hull_bridge`）`moon prove --why3-config why3.ci.conf`；artifact `formal-verify-proof-reports` 归档 `proofs/affine/_build/verif/**/*.proof.json`；不伪造本地 `moon prove` 输出 |

## 5. 历史文档处理声明

- `docs/adr/0010-judgment-is-proof.md` 是 0.0.3 / `ebfc801` 的冻结 ADR，其“κ 下界仍 advisory-only / 仿射仅 advisory / 不进生产 CI”等旧段落保留为历史记录；文末已标注 `Superseded in part by ADR-0011`。当前口径见 `docs/adr/0011-post-0.0.4-evolution.md`。
- `docs/verification-contract.md` 的旧段落已按 0.0.4 现状同步：κ 下界区分拒绝侧/接受侧；仿射默认 `Affine` + `hull_safe` 门控、重放固定 naive、`affine_image` 对账；复核器信任边界含 `verify_kappa_bound_certificate` 与 `hull_safe`；覆盖矩阵已拆分拒绝侧/接受侧 κ 证据。
- `docs/kappa-lower-bound-tcb.md` 保留 0.0.3 开工前评估历史，并追加「实现落地（2026-12-15）」节；`docs/formal-verification-probe.md` 保留历史追加节并修正过期“只跑 radius/尚未在 CI 运行”表述，补充 zero/负半区修正记录；`proofs/affine/README.md` 已同步 CI 与 Proved goals 表；`docs/audit-report.md` §6 已补新测试命令并删除过期截断注释。
- 本说明与 ADR-0011 不构成对申报书正文的修改；申报书仍为冻结基准，验收以“最终能力不少于承诺、核心铁律不变、旧文本有明确历史声明或新文档映射”为准。
