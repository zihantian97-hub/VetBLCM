# Changelog

## 2.0.0

Statistical-model release. The three 1.0.0 JAGS models are retained (with the changes below) and four single-sided dependence models are added. Details, rationale and verification are in `docs/CHANGES_2.0.0.md`.

- **Fix (numerical):** `dependent_signed.jags` now builds the signed covariance as the convex combination `Cov = (1-u)*L + u*U` instead of `L + u*(U-L)`. In IEEE-754 arithmetic the old form could exceed `U` by about 1e-17 at `u = 1` (about 17.7% of random margin pairs in a check), producing tiny negative cell probabilities. The new form stays inside `[L, U]`.
- **New:** optional positive Youden-index label constraint (`label_constraint = "youden_t1" | "youden_t2" | "youden_both"`; `Se + Sp > 1`), implemented in every JAGS model with `dinterval`. The joint prior is conditioned on the constraint, so prior overlays and induced-covariance summaries match the fitted model. It is weaker than the box truncation `Se > 0.5` and `Sp > 0.5` and does not exclude screening tests with `Sp < 0.5`.
- **New:** single-sided dependence models `positive_D`, `positive_H`, `signed_D`, `signed_H` (dependence in the infected class only or the non-infected class only; the other class is conditionally independent). The two-test model remains structurally non-identifiable.
- **New:** induced covariance prior summaries (`induced_covariance_priors()`: mean, median, interval, `Pr(Cov > 0)`, position of `Cov = 0`, implied correlation) in the diagnostics, Excel, HTML report and the Shiny model/prior pages. A review flag is raised when a signed model's prior is strongly asymmetric around independence (`u = 0.5` is not `Cov = 0`) and when unrestricted symmetric accuracy priors leave the D/H label-switching symmetry in place.
- **Changed:** model comparison, the review checklist, the STARD-BLCM mapping and the Shiny "run independent and dependent" action now work with any of the seven models instead of only `positive`.
- **Added:** `scaled_covariance()`, `blcm_models()`, `blcm_model_spec()`, `label_constraint_cutoffs()`, `validate_label_constraint()`; `run_blcm(label_constraint = )`; `fit_blcm_dependent(scope = )`; `Label_Constraint` in the analysis summary; tests in `tests/testthat/test-v2-models.R`.
- Fits saved by 1.0.0 remain readable; a missing `label_constraint` is treated as `"none"`.

## 1.0.0

- Public archival release based on the supplied 0.1.10 annotated source.
- Set release metadata to 1.0.0 and add the author list, citation metadata and reproducibility instructions.
- Preserve the R, Shiny and JAGS model source files byte for byte.
- Include simulated examples and tests; exclude generated reports, saved fits, runtime logs and private working notes.
- Replace developer packaging helpers with a source/example archive builder for this distribution.

Historical maintenance changes are recorded in `docs/CHANGES_0.1.*.md`. Dated validation documents report their original scope; they do not substitute for the current release checks.
