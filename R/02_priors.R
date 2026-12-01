# 中文注释版 / Annotated source — VetBLCM 2.0.0
# 先验参数转换、截断分布及证据字段整理。
# 2.0.0：见 CHANGELOG.md 与 docs/CHANGES_2.0.0.md（有符号协方差凸组合、单侧依赖模型、可选正Youden标签约束、诱导协方差先验诊断）。

# 将 alpha/beta 或 mean/ESS 转为 Beta 先验，计算截断后的实际均值、标准差及分位数。ESS 在这里采用 alpha+beta 的浓度约定。
make_beta_prior <- function(alpha=NULL,beta=NULL,mean=NULL,ess=NULL,lower=0,upper=1) {
  if(!is.null(mean)||!is.null(ess)) {
    assert(is.null(alpha)&&is.null(beta),"Specify shapes OR mean/ESS, not both / 两种输入方式不可混用")
    check_number(mean,"mean",0,1);assert(mean>0&&mean<1,"Prior mean must be strictly between 0 and 1")
    check_number(ess,"ESS",.Machine$double.eps);alpha<-mean*ess;beta<-(1-mean)*ess
  }
  check_number(alpha,"alpha",.Machine$double.eps);check_number(beta,"beta",.Machine$double.eps)
  check_number(lower,"lower",0,1);check_number(upper,"upper",0,1);assert(lower<upper,"lower must be below upper")
  # 截断分布需除以保留区间的概率质量；输入 mean 是未截断 Beta 的均值，截断后的实际均值由 em 单独计算。
  mass<-pbeta(upper,alpha,beta)-pbeta(lower,alpha,beta);assert(mass>1e-12,"Truncation leaves negligible prior mass / 截断区间先验质量过小")
  q<-function(p) qbeta(pbeta(lower,alpha,beta)+p*mass,alpha,beta)
  em<-alpha/(alpha+beta)*(pbeta(upper,alpha+1,beta)-pbeta(lower,alpha+1,beta))/mass
  e2<-alpha*(alpha+1)/((alpha+beta)*(alpha+beta+1))*(pbeta(upper,alpha+2,beta)-pbeta(lower,alpha+2,beta))/mass
  list(alpha=alpha,beta=beta,ess=alpha+beta,lower=lower,upper=upper,mean=em,median=q(.5),sd=sqrt(max(0,e2-em^2)),q025=q(.025),q975=q(.975),mass=mass)
}
# 生成各检测 Se/Sp、各群体 Prev 及依赖位置参数 uD/uH 的先验模板；空证据字段需研究者填写。
prior_template <- function(populations) {
  data.frame(Parameter=c("Se1","Sp1","Se2","Sp2",paste0("Prev[",seq_along(populations),"]"),"uD","uH"),Population=c(rep("",4),populations,"",""),Assay=c("T1","T1","T2","T2",rep("",length(populations)+2)),Prior_type="alpha_beta",Mean=NA_real_,ESS=NA_real_,Alpha=1,Beta=1,Lower=0,Upper=1,Source_type="weak/reference",Source="",Rationale="",Source_population="",Specimen="",Estimate="",Uncertainty="",Applicability="",Discount="",Notes="",stringsAsFactors=FALSE)
}
# 依模型筛选并排序参数，验证 Prev 与群体名称一一对应；返回 JAGS 所需的形状、上下界及可审计先验表。
resolve_priors <- function(priors,populations,model="independent") {
  need<-c("Se1","Sp1","Se2","Sp2",paste0("Prev[",seq_along(populations),"]"),blcm_model_spec(model)$u_params)
  assert(is.data.frame(priors)&&all(c("Parameter","Prior_type") %in% names(priors)),"Invalid prior table / 先验表格式错误")
  assert(!anyDuplicated(priors$Parameter),"Duplicate prior parameters / 先验参数重复")
  assert(all(need %in% priors$Parameter),paste("Missing priors:",paste(setdiff(need,priors$Parameter),collapse=",")))
  p<-priors[match(need,priors$Parameter),,drop=FALSE]
  for(v in c("Alpha","Beta","Mean","ESS","Lower","Upper")) if(!v %in% names(p)) p[[v]]<-if(v=="Lower") 0 else if(v=="Upper") 1 else NA_real_
  for(v in c("Population","Assay","Source_type","Source","Rationale","Source_population","Specimen","Estimate","Uncertainty","Applicability","Discount","Notes")) {
    if(!v %in% names(p)) p[[v]]<-""
    p[[v]]<-as.character(p[[v]]);p[[v]][is.na(p[[v]])]<-""
  }
  ix<-5:(4+length(populations));assert(all(!is.na(p$Population[ix])&p$Population[ix]==populations),"Prevalence prior population names/order mismatch / 患病率先验与群体未正确匹配")
  summaries<-lapply(seq_len(nrow(p)),function(i) {
    type<-p$Prior_type[i];assert(type %in% c("alpha_beta","mean_ess"),"Unknown prior input type")
    z<-if(type=="mean_ess") make_beta_prior(mean=p$Mean[i],ess=p$ESS[i],lower=p$Lower[i],upper=p$Upper[i]) else make_beta_prior(alpha=p$Alpha[i],beta=p$Beta[i],lower=p$Lower[i],upper=p$Upper[i])
    as.data.frame(z)
  })
  s<-do.call(rbind,summaries);p$Alpha<-s$alpha;p$Beta<-s$beta
  unsupported_source<-p$Source_type %in% c("literature","external data") & !nzchar(trimws(p$Source))
  p$Source_type[unsupported_source]<-"subjective/expert"
  list(table=p,summary=cbind(Parameter=p$Parameter,Population=p$Population,s),alpha=s$alpha,beta=s$beta,lower=s$lower,upper=s$upper)
}
# 在截断范围对应的累积概率区间均匀抽样，再使用逆 CDF 得到截断 Beta 抽样。
sample_beta_prior <- function(prior,n) {
  qbeta(runif(n,pbeta(prior$lower,prior$alpha,prior$beta),pbeta(prior$upper,prior$alpha,prior$beta)),prior$alpha,prior$beta)
}
# VetBLCM 2.0.0：校验正 Youden 标签约束是否与准确度先验截断上界相容（Se+Sp>1 需要 upper 之和大于 1）。
validate_label_constraint <- function(prior,label_constraint="none") {
  assert(is.character(label_constraint)&&length(label_constraint)==1L&&label_constraint %in% blcm_label_constraints(),paste("Unknown label constraint / 未知标签约束:",paste(label_constraint,collapse=",")))
  if(label_constraint %in% c("youden_t1","youden_both")) assert(prior$upper[1]+prior$upper[2]>1+1e-12,"Youden constraint Se1+Sp1>1 is incompatible with accuracy upper bounds / 正Youden约束 Se1+Sp1>1 与先验截断上界冲突")
  if(label_constraint %in% c("youden_t2","youden_both")) assert(prior$upper[3]+prior$upper[4]>1+1e-12,"Youden constraint Se2+Sp2>1 is incompatible with accuracy upper bounds / 正Youden约束 Se2+Sp2>1 与先验截断上界冲突")
  invisible(label_constraint)
}
# 在 Se+Sp>1 的条件下对一对独立截断 Beta 先验做批量拒绝抽样，得到与 JAGS dinterval 约束一致的联合先验抽样。
sample_youden_pair <- function(pa,pb,n) {
  got<-matrix(numeric(),0,2);batch<-max(10000L,4L*n)
  for(b in seq_len(200L)) {
    cand<-cbind(sample_beta_prior(pa,batch),sample_beta_prior(pb,batch));got<-rbind(got,cand[cand[,1]+cand[,2]>1,,drop=FALSE])
    if(nrow(got)>=n) return(got[seq_len(n),,drop=FALSE])
  }
  stop("Youden label constraint leaves negligible joint prior mass / 正Youden约束下联合先验质量过小",call.=FALSE)
}
# 按固定种子生成先验抽样，仅用于显示和检查；不会把这些值作为观测数据。label_constraint 非 none 时返回满足 Se+Sp>1 的联合先验抽样。
sample_priors <- function(priors,n=4000,seed=817,label_constraint="none") {
  validate_label_constraint(priors,label_constraint)
  with_seed(seed,function() {
    p<-priors$summary;out<-sapply(seq_len(nrow(p)),function(i) sample_beta_prior(as.list(p[i,]),n));colnames(out)<-p$Parameter
    if(label_constraint=="none") return(out)
    pairs<-c(if(label_constraint %in% c("youden_t1","youden_both")) list(c(1,2)),if(label_constraint %in% c("youden_t2","youden_both")) list(c(3,4)))
    for(pr in pairs) out[,pr]<-sample_youden_pair(as.list(p[pr[1],]),as.list(p[pr[2],]),n)
    out
  })
}
# VetBLCM 2.0.0：由先验联合抽样（含 Youden 约束）诱导出 CovD/CovH 的先验分布；u0 为条件独立 (Cov=0) 对应的位置参数。
# 注意 u 的对称先验并不意味着 Cov 对称：高 Se/Sp 时 signed 模型的先验质量会强烈偏向正相关。
induced_covariance_priors <- function(priors,model="positive",label_constraint="none",n=20000,seed=817) {
  spec<-blcm_model_spec(model)
  empty<-data.frame(Parameter=character(),Support=character(),Mean=numeric(),Median=numeric(),SD=numeric(),Q025=numeric(),Q975=numeric(),Pr_positive=numeric(),Pr_negative=numeric(),Median_u_at_zero=numeric(),Mean_rho=numeric(),Median_rho=numeric(),stringsAsFactors=FALSE)
  if(!spec$dependent) return(empty)
  pr<-sample_priors(priors,n=n,seed=seed,label_constraint=label_constraint)
  one<-function(name,p1,p2,u,mode) {
    b<-covariance_bounds(p1,p2);cv<-scaled_covariance(p1,p2,u,signed=identical(mode,"signed"))
    width<-b[,2]-b[,1];u0<-if(identical(mode,"signed")) ifelse(width>0,-b[,1]/width,NA_real_) else rep(0,length(u))
    den<-sqrt(p1*(1-p1)*p2*(1-p2));rho<-ifelse(den>0,cv/den,NA_real_)
    data.frame(Parameter=name,Support=if(identical(mode,"signed")) "signed [L,U]" else "positive [0,U]",Mean=mean(cv),Median=stats::median(cv),SD=stats::sd(cv),Q025=unname(stats::quantile(cv,.025)),Q975=unname(stats::quantile(cv,.975)),Pr_positive=mean(cv>0),Pr_negative=mean(cv<0),Median_u_at_zero=stats::median(u0,na.rm=TRUE),Mean_rho=mean(rho,na.rm=TRUE),Median_rho=stats::median(rho,na.rm=TRUE),stringsAsFactors=FALSE)
  }
  out<-list()
  if(spec$covD!="none") out$CovD<-one("CovD",pr[,"Se1"],pr[,"Se2"],pr[,"uD"],spec$covD)
  if(spec$covH!="none") out$CovH<-one("CovH",1-pr[,"Sp1"],1-pr[,"Sp2"],pr[,"uH"],spec$covH)
  res<-do.call(rbind,out);rownames(res)<-NULL;res
}
