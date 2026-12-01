# Reproducibility / 复现说明

## Environment

Use R 4.4.1 for the recorded environment and install JAGS 4.3.1 separately. The R package `rjags` does not install JAGS. Exact R package versions are in `renv.lock`. Run commands from the extracted project root, where `app.R` is located.

```r
source("scripts/setup.R")  # restore R packages; internet access required
shiny::runApp(".", host = "127.0.0.1")
```

On Windows, `launch_app.bat` or `launch_app.ps1` can also launch the app. Python is needed only to build a release ZIP, not to run analyses.

## Tests

```text
Rscript --vanilla scripts/run_tests.R
```

The test runner generates missing simulated fitted-object fixtures under `validation/` and `reports/example_analysis/`. The initial run includes MCMC and report generation. `tests/testthat/test-v2-models.R` also fits the new 2.0.0 models with JAGS. On Windows, clear an inherited `LC_ALL=C.UTF-8` before launching R.

See [2.0.0 release checks](docs/RELEASE_CHECKS_2.0.0.md) for test results and the verification scope.

## Seven models and the label constraint

`run_blcm(model = )` accepts `independent`, `positive`, `positive_D`, `positive_H`, `signed`, `signed_D`, `signed_H`. `run_blcm(label_constraint = )` accepts `none`, `youden_t1`, `youden_t2`, `youden_both`. Both choices are recorded in `analysis_settings.json`, `analysis_summary.csv/json` and the frozen fit. `model_used.jags` always holds the exact model text that ran.

## Complete simulated example

```text
Rscript --vanilla scripts/run_example.R
```

This fits independent and positive-dependence models and performs prior sensitivity analyses. It writes the example report and analysis bundle to `reports/example_analysis/` and an additional RDS to `validation/example_full.rds`. MCMC settings and chain seeds are recorded by the analysis code; the default seed in `mcmc_settings()` is 20260914. The example remains a simulated demonstration and is not the thesis dataset.

## Reproducing an empirical analysis

论文数值复现还需提供：用于该分析的逐样品数据或分群体四格表、检测编码和纳入排除规则、群体定义、先验参数及来源、所选依赖结构与标签约束、MCMC设置和随机种子、敏感性分析配置，以及原始结果对应的软件版本。输出中的 `analysis_settings.json`、`model_used.jags`、`sessionInfo.txt` 和 `analysis.rds` 用于核对实际运行。

本公开包包含软件和模拟示例，不包含论文实测数据。若仅发布本包，论文应表述为“分析软件源代码及运行说明已公开”，不能仅凭该存档声称论文全部数值结果均可复现。2.0.0 与 1.0.0 的后验结果不应逐位比较：有符号依赖模型的协方差参数化已改为凸组合，且 JAGS 模型文本增加了 Youden 约束节点。

## Distribution contents

Generated reports, saved posterior draws, runtime logs and private working notes are omitted from the public package. Historical structured validation summaries remain for provenance. See `release_manifest.json` for the file list and SHA-256 hashes of a built release.
