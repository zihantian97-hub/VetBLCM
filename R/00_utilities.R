# 中文注释版 / Annotated source — VetBLCM 2.0.0
# 通用检查、随机状态管理和来源哈希。
# 2.0.0：见 CHANGELOG.md 与 docs/CHANGES_2.0.0.md（有符号协方差凸组合、单侧依赖模型、可选正Youden标签约束、诱导协方差先验诊断）。

`%||%` <- function(x,y) if(is.null(x)) y else x
# 条件必须明确为 TRUE；失败时抛出可直接展示给用户的错误，避免继续产生无效结果。
assert <- function(ok,message) if(!isTRUE(ok)) stop(message,call.=FALSE)
# 只检查依赖是否存在，不在分析过程中自动联网安装软件包。
need_packages <- function(packages) {
  missing <- packages[!vapply(packages,requireNamespace,logical(1),quietly=TRUE)]
  assert(!length(missing),paste("Missing R packages / 缺少R包:",paste(missing,collapse=", ")))
}
# 验证单个数值的有限性、上下界和整数要求；用于 MCMC 参数等输入。
check_number <- function(x,name,low=-Inf,high=Inf,integer=FALSE) {
  assert(is.numeric(x)&&length(x)==1L&&is.finite(x)&&x>=low&&x<=high&&(!integer||x==floor(x)),paste("Invalid / 无效:",name))
  invisible(x)
}
# 临时设置随机种子，结束后恢复调用前的随机数状态；使重复检查可复现且不污染其他随机过程。
with_seed <- function(seed,fun) {
  old <- if(exists(".Random.seed",.GlobalEnv,inherits=FALSE)) get(".Random.seed",.GlobalEnv) else NULL
  on.exit(if(is.null(old)) { if(exists(".Random.seed",.GlobalEnv,inherits=FALSE)) rm(".Random.seed",envir=.GlobalEnv) } else assign(".Random.seed",old,.GlobalEnv))
  set.seed(seed); fun()
}
# 为输入对象或文本生成 SHA256 摘要，用于来源追溯；serialize=FALSE 适合原始模型文本。
sha256 <- function(x,serialize=TRUE) { need_packages("digest"); digest::digest(x,algo="sha256",serialize=serialize) }
# 建立统一的空消息表，便于把错误或警告与非空结果使用同一导出接口。
empty_df <- function() data.frame(Message=character(),stringsAsFactors=FALSE)
# 生成运行标识，供项目保存与敏感性分析绑定使用；标识本身不是科学结果。
analysis_id <- function() paste0(format(Sys.time(),"%Y%m%dT%H%M%OS3"),"_",substr(sha256(list(Sys.time(),Sys.getpid(),tempfile())),1,10))


# ---- VetBLCM 2.0.0: 模型与标签约束的统一元数据 / canonical model and label-constraint metadata ----
# 全部 7 个模型名；independent=条件独立，positive/signed=双侧依赖，*_D=仅感染类依赖，*_H=仅非感染类依赖。
blcm_models <- function() c("independent","positive","positive_D","positive_H","signed","signed_D","signed_H")
# 潜类标签识别约束：none=无；youden_t1/t2=Se+Sp>1（仅对应检测）；youden_both=两项检测均施加。
blcm_label_constraints <- function() c("none","youden_t1","youden_t2","youden_both")
# 返回模型对应的 JAGS 文件、协方差类型、依赖参数（u）与监控的协方差参数；是模型→参数的唯一事实来源。
blcm_model_spec <- function(model) {
  assert(is.character(model)&&length(model)==1L&&model %in% blcm_models(),paste("Unknown model / 未知模型:",paste(model,collapse=",")))
  file <- switch(model,independent="hw_independent.jags",positive="dependent_positive.jags",positive_D="dependent_positive_D.jags",positive_H="dependent_positive_H.jags",signed="dependent_signed.jags",signed_D="dependent_signed_D.jags",signed_H="dependent_signed_H.jags")
  covD <- switch(model,positive=,positive_D="positive",signed=,signed_D="signed","none")
  covH <- switch(model,positive=,positive_H="positive",signed=,signed_H="signed","none")
  u_params <- c(if(covD!="none") "uD",if(covH!="none") "uH")
  cov_params <- c(if(covD!="none") "CovD",if(covH!="none") "CovH")
  list(model=model,file=file,covD=covD,covH=covH,u_params=u_params,cov_params=cov_params,dependent=length(u_params)>0L,signed=covD=="signed"||covH=="signed")
}
# 将标签约束转换为 JAGS 的 dinterval 截断点：1 强制 Se+Sp>1；-1 不施加约束（Se+Sp 恒大于 -1）。
label_constraint_cutoffs <- function(label_constraint) {
  assert(is.character(label_constraint)&&length(label_constraint)==1L&&label_constraint %in% blcm_label_constraints(),paste("Unknown label constraint / 未知标签约束:",paste(label_constraint,collapse=",")))
  list(youden1_cutoff=if(label_constraint %in% c("youden_t1","youden_both")) 1 else -1,youden2_cutoff=if(label_constraint %in% c("youden_t2","youden_both")) 1 else -1)
}
