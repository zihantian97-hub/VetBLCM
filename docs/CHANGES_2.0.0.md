# 2.0.0：统计模型升级与数值稳健性修复 / Statistical model upgrade and numerical fixes

发布日期 / Date: 2026-12-01

## 升级摘要 / Summary

VetBLCM 2.0.0 在保留 1.0.0 全部数据质控、先验溯源、MCMC 诊断与可追溯导出能力的基础上，针对模型数学表达、数值边界稳定性和生物医学建模需求完成四项核心升级：

1. **修复 `dependent_signed.jags` 浮点边界上溢（数值修复）**
   - 原式 `Cov <- L + u * (U - L)` 在 IEEE-754 双精度下当 `u = 1` 时，由于舍入误差可在约 17.7% 的随机边际组合中产生 `Cov > U`（约 `1e-17` 量级），导致 `q[2]` 或 `q[3]` 出现极小负值并触发 JAGS `dmulti` 父节点非法错误或 `05_diagnostics.R` 非负断言失败。
   - 2.0.0 统一改用数学等价的凸组合 `Cov <- (1 - u) * L + u * U`（以及 R 端 `scaled_covariance()`），因为 $L \le 0 \le U$ 且 $u \in [0, 1]$，IEEE-754 单调性保证协方差严格落在 $[L, U]$ 内。

2. **新增单侧条件依赖模型（共 7 个 JAGS 模型）**
   - 在 `independent`、`positive`、`signed` 基础上新增：
     - `positive_D` (`models/dependent_positive_D.jags`)：仅感染类允许非负协方差（`CovD >= 0`, `CovH = 0`）；
     - `positive_H` (`models/dependent_positive_H.jags`)：仅非感染类允许非负协方差（`CovD = 0`, `CovH >= 0`）；
     - `signed_D` (`models/dependent_signed_D.jags`)：仅感染类允许完整区间有符号协方差（`CovD in [LD, UD]`, `CovH = 0`）；
     - `signed_H` (`models/dependent_signed_H.jags`)：仅非感染类允许完整区间有符号协方差（`CovD = 0`, `CovH in [LH, UH]`）。
   - 注意：单侧模型将自由协方差维度由 2 降至 1，但两项检测、两个潜类仍存在 1 维连续不可识别脊，模型仍保留结构不可识别警告。
   - 模型比较、审阅清单、STARD-BLCM 审计、Shiny 双模型运行按钮与报告导出已全面支持这 7 个模型。

3. **新增可选正 Youden 指数潜类标签约束（`label_constraint`）**
   - 支持 `"none"`、`"youden_t1"`（$Se_1 + Sp_1 > 1$）、`"youden_t2"`（$Se_2 + Sp_2 > 1$）、`"youden_both"`。
   - 所有 7 个 `.jags` 模型均通过 JAGS 原生 `dinterval(Se + Sp, youden_cutoff)` 实施（`cutoff = 1` 启用约束，`cutoff = -1` 不施加约束），确保无需拆建两倍数量模型文件即可精确条件化联合先验。
   - 相较于逐参数箱式截断 `Se > 0.5` 且 `Sp > 0.5`，正 Youden 约束用于确定 $D \leftrightarrow H$ 潜类标签的方向，并允许 $Sp < 0.5$ 的高敏感性筛查检测满足该约束。
   - `sample_priors()` 与 `induced_covariance_priors()` 在非 `"none"` 时同步执行条件拒绝抽样，保证界面与报告中的先验叠图、诱导协方差统计量与实际 JAGS 联合先验一致；`run_prior_sensitivity()` 也会自动继承主拟合的 `label_constraint`。

4. **新增诱导协方差先验诊断与不对称/标签翻转预警**
   - 新增 `induced_covariance_priors()`，通过联合抽样计算各活跃协方差参数的 `Mean`、`Median`、`SD`、`Q025`、`Q975`、`Pr_positive`（`Pr(Cov > 0)`）、`Pr_negative`、`Median_u_at_zero`（$u_0 = -L/(U-L)$）、`Mean_rho`、`Median_rho`。
   - 明确提示 `signed` 模型中 $u = 0.5$ 不等于条件独立；高准确度下默认 `Beta(1,1)` 等对称 $u$ 先验会将绝大多数质量放在正相关一侧（如 $Sp_1=0.97, Sp_2=0.95$ 时 `Pr(CovH > 0)` 约 95%，$u_0 \approx 0.05$）。
   - `diagnose_blcm()` 在 `Pr(Cov > 0) > 0.70` 或 `< 0.30` 时自动触发有符号先验强不对称复核警告；在无 Youden 约束且四个准确度先验均为无截断 `Beta(1,1)` 时触发标签翻转对称性复核警告。

5. **版本与发布元数据同步**
   - 同步 GitHub v1.0.0 的作者信息（Zihan Tian, Aizhen Guo, Yingyu Chen）与发布元数据文件（`DESCRIPTION`、`CHANGELOG.md`、`CITATION.cff`、`.zenodo.json`、`REPRODUCIBILITY.md`）并统一升至 `2.0.0`。
   - 对 1.0.0/0.1.10 旧版 `.rds` 拟合对象保持向后兼容（缺省 `label_constraint` 按 `"none"` 处理）。

## 验证结果 / Verification summary

本地验证环境：Windows、R 4.4.1、JAGS 4.3.1（运行前清除 `LC_ALL`）。

- **`tests/testthat` 完整单元测试（11 个测试文件，包含新增的 `tests/testthat/test-v2-models.R`）**：全部通过（0 失败、0 错误、0 跳过；保留 1 条来自第三方 `bayesplot` 使用 `ggplot2` 已弃用 `size` 美学参数的警告）。
  - `test-v2-models.R`（122 个断言）覆盖：7 个模型注册表与 `.jags` 文件校验、50,000 点 IEEE-754 凸组合边界零负概率验证、诱导协方差先验偏斜定量验证、Youden 联合先验解析均值与截断冲突验证、4 个单侧模型真实 JAGS 拟合与 Excel/HTML 报告导出、边界有符号先验 `Beta(50, 0.5)` 稳定性、低特异性筛查检测（`Se1=0.95, Sp1=0.40`）正 Youden 恢复及 `fit_blcm_dependent(scope=...)` 映射验证。
- **服务端与工作流回归脚本（`scripts/test_*.R`，共 10 个）**：以下 **9 个通过（退出码 0）**：
  - `test_prior_editor_sync.R`、`test_launch_scope.R`、`test_project_downloads.R`、`test_local_export.R`、`test_publication_outputs.R`、`test_workflow_gating.R`、`test_sensitivity_upload_gate.R`、`test_reporting_integrity_server.R`、`test_workflow.R`。工作流模拟拟合的诊断指标见 `validation/workflow_runs_20261201.csv`，脚本核验结果见 [发布核验记录](RELEASE_CHECKS_2.0.0.md)。
  - 历史模拟会话脚本 `scripts/test_app.R` 仍以退出码 1 失败于 `identical(input$project_name, "SIMULATED EXAMPLE ONLY")`（与 `1.0.0` 版本 `docs/RELEASE_CHECKS_1.0.0.md` 所记录的已知历史 `shiny::testServer` 更新行为一致）。
- **`VetBLCM-1.0.0` 备份完整性**：保持原样未修改。
- 尚未对 2.0.0 重新运行全量 7×20 试点重复模拟，也未进行真实浏览器桌面端 UI 视觉验收。
