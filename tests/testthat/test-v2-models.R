testthat::skip_if_not_installed("rjags")

v2_data <- function(seed=11,n=1000,p=c(.06,.30,.70),Se1=.9,Sp1=.97,Se2=.84,Sp2=.95,CovD=.04,CovH=.015)
  simulate_blcm(rep(n,3),p,Se1,Sp1,Se2,Sp2,CovD,CovH,seed=seed,populations=c("A","B","C"))
v2_meta <- list(grouping_independent=TRUE,procedures_comparable="yes",independent_sampling=TRUE)
v2_pop <- data.frame(Population=c("A","B","C"),Definition="d",Rationale="r",Prior_source="s",stringsAsFactors=FALSE)
v2_settings <- function(iterations=1000) mcmc_settings("preview",adapt=300,burnin=500,iterations=iterations)
v2_fit <- function(d,pri,model,label_constraint="none",iterations=1000)
  run_blcm(d,pri,"aggregated",model,settings=v2_settings(iterations),metadata=v2_meta,populations=v2_pop,label_constraint=label_constraint)

testthat::test_that("Model registry describes all seven models consistently", {
  testthat::expect_equal(blcm_models(),c("independent","positive","positive_D","positive_H","signed","signed_D","signed_H"))
  for(m in blcm_models()) testthat::expect_true(file.exists(file.path(getOption("vetblcm.root"),"models",blcm_model_spec(m)$file)))
  testthat::expect_equal(blcm_model_spec("positive_D")$u_params,"uD");testthat::expect_equal(blcm_model_spec("signed_H")$u_params,"uH")
  testthat::expect_equal(blcm_model_spec("signed")$cov_params,c("CovD","CovH"));testthat::expect_false(blcm_model_spec("independent")$dependent)
  testthat::expect_true(blcm_model_spec("signed_D")$signed);testthat::expect_false(blcm_model_spec("positive")$signed)
  testthat::expect_error(blcm_model_spec("nope"));testthat::expect_error(label_constraint_cutoffs("nope"))
  testthat::expect_equal(unlist(label_constraint_cutoffs("youden_t2")),c(youden1_cutoff=-1,youden2_cutoff=1))
  p<-prior_template(c("A","B"))
  testthat::expect_equal(resolve_priors(p,c("A","B"),"positive_D")$table$Parameter[7],"uD")
  testthat::expect_equal(resolve_priors(p,c("A","B"),"positive_H")$table$Parameter[7],"uH")
  testthat::expect_equal(nrow(resolve_priors(p,c("A","B"),"signed")$table),8L)
})

testthat::test_that("Convex signed covariance never leaves the feasible Bernoulli set (IEEE-754)", {
  with_seed(5,function() {
    p<-c(runif(50000),0,0,1,1,.1,.9);q<-c(runif(50000),0,1,0,1,.2,.8)
    for(u in c(0,1,1-.Machine$double.eps/2,1e-16,.5)) {
      cv<-scaled_covariance(p,q,u,signed=TRUE);b<-covariance_bounds(p,q)
      testthat::expect_true(all(cv>=b[,1])&&all(cv<=b[,2]))
      cells<-cbind(p*q+cv,p*(1-q)-cv,(1-p)*q-cv,(1-p)*(1-q)+cv)
      testthat::expect_true(all(cells>=0))
    }
    pos<-scaled_covariance(p,q,1,signed=FALSE);testthat::expect_true(all(pos<=covariance_bounds(p,q)[,2]))
  })
  testthat::expect_error(scaled_covariance(.5,.5,1.1));testthat::expect_error(scaled_covariance(.5,.5,NA_real_))
})

testthat::test_that("Induced covariance prior exposes the asymmetry of symmetric signed u priors", {
  p<-prior_template(c("A","B","C"));p$Alpha[1:4]<-c(90,970,84,950);p$Beta[1:4]<-c(10,30,16,50)
  pr<-resolve_priors(p,c("A","B","C"),"signed")
  z<-induced_covariance_priors(pr,"signed",n=20000)
  testthat::expect_equal(z$Parameter,c("CovD","CovH"))
  h<-z[z$Parameter=="CovH",];d<-z[z$Parameter=="CovD",]
  testthat::expect_gt(h$Pr_positive,.90);testthat::expect_lt(h$Pr_positive,.99);testthat::expect_gt(h$Median_u_at_zero,.02);testthat::expect_lt(h$Median_u_at_zero,.08)
  testthat::expect_gt(d$Pr_positive,.75);testthat::expect_equal(d$Median_u_at_zero,.16,tolerance=.05)
  zp<-induced_covariance_priors(resolve_priors(p,c("A","B","C"),"positive_D"),"positive_D",n=5000)
  testthat::expect_equal(zp$Parameter,"CovD");testthat::expect_equal(zp$Pr_positive,1);testthat::expect_equal(zp$Median_u_at_zero,0)
  testthat::expect_equal(nrow(induced_covariance_priors(resolve_priors(p,c("A","B","C"),"independent"),"independent")),0L)
})

testthat::test_that("Youden label constraint conditions the joint prior and validates truncation bounds", {
  pr<-resolve_priors(prior_template(c("A","B")),c("A","B"),"independent")
  s<-sample_priors(pr,n=20000,label_constraint="youden_t1")
  testthat::expect_true(all(s[,"Se1"]+s[,"Sp1"]>1));testthat::expect_equal(mean(s[,"Se1"]),2/3,tolerance=.02);testthat::expect_equal(mean(s[,"Se2"]),.5,tolerance=.02)
  b<-sample_priors(pr,n=5000,label_constraint="youden_both");testthat::expect_true(all(b[,"Se1"]+b[,"Sp1"]>1)&&all(b[,"Se2"]+b[,"Sp2"]>1))
  testthat::expect_identical(sample_priors(pr,n=100),sample_priors(pr,n=100,label_constraint="none"))
  bad<-prior_template(c("A","B"));bad$Upper[1:2]<-.4
  testthat::expect_error(sample_priors(resolve_priors(bad,c("A","B"),"independent"),n=50,label_constraint="youden_t1"),"incompatible")
  testthat::expect_error(validate_label_constraint(pr,"bogus"))
})

testthat::test_that("All four single-sided models fit in JAGS and flow through diagnostics and exports", {
  d<-v2_data();pri<-prior_template(d$Population);pri$Lower[1:2]<-.5
  for(m in c("positive_D","positive_H","signed_D","signed_H")) {
    f<-v2_fit(d,pri,m);spec<-blcm_model_spec(m)
    testthat::expect_equal(parameter_names(f),c("Se1","Sp1","Se2","Sp2","Prev[1]","Prev[2]","Prev[3]",spec$u_params,spec$cov_params))
    testthat::expect_true(all(parameter_names(f) %in% f$summary$Parameter));testthat::expect_equal(f$label_constraint,"none");testthat::expect_equal(f$provenance$VetBLCM,"2.0.0")
    mm<-as.matrix(f$draws);testthat::expect_true(all(mm[,grep("^prob",colnames(mm))]>=0))
    inactive<-setdiff(c("CovD","CovH"),spec$cov_params);testthat::expect_false(any(inactive %in% colnames(mm)))
    testthat::expect_s3_class(plot_blcm(f,"prior",spec$cov_params[1]),"ggplot")
    testthat::expect_equal(nrow(f$ppc$table),12L);testthat::expect_equal(nrow(f$diagnostics$induced_covariance_priors),1L)
    a<-stard_blcm_reporting_audit(f);testthat::expect_identical(a$Status[a$Section=="Dependence"],"Complete")
    x<-tempfile(fileext=".xlsx");h<-tempfile(fileext=".html");write_results_excel(f,x);export_blcm_report(f,h,figures=FALSE)
    testthat::expect_true("Induced_Cov_Priors" %in% readxl::excel_sheets(x))
    testthat::expect_match(paste(readLines(h,encoding="UTF-8",warn=FALSE),collapse="\n"),"Induced covariance prior",fixed=TRUE)
    testthat::expect_equal(nrow(analysis_publication_summary(f)),1L);testthat::expect_equal(analysis_publication_summary(f)$Label_Constraint,"none")
    unlink(c(x,h))
  }
})

testthat::test_that("Signed model stays valid at the support boundary and flags asymmetric u priors", {
  d<-v2_data(seed=21,CovD=-.005,CovH=-.001);pri<-prior_template(d$Population);pri$Lower[1:2]<-.5
  pri$Alpha[3:4]<-c(.84,.95)*400;pri$Beta[3:4]<-(1-c(.84,.95))*400
  i<-match("uD",pri$Parameter);pri$Alpha[i]<-50;pri$Beta[i]<-.5
  f<-v2_fit(d,pri,"signed")
  mm<-as.matrix(f$draws);testthat::expect_true(all(mm[,grep("^prob",colnames(mm))]>=0))
  b<-covariance_bounds(mm[,"Se1"],mm[,"Se2"]);testthat::expect_true(all(mm[,"CovD"]>=b[,1]-1e-12&mm[,"CovD"]<=b[,2]+1e-12))
  p2<-prior_template(d$Population);p2$Lower[1:2]<-.5;p2$Alpha[1:4]<-c(90,970,84,950);p2$Beta[1:4]<-c(10,30,16,50)
  g<-v2_fit(d,p2,"signed")
  testthat::expect_true(any(grepl("strongly asymmetric",g$diagnostics$flags)))
  testthat::expect_true(any(grepl("u=0.5 is NOT conditional independence",g$design$warnings,fixed=TRUE)))
})

testthat::test_that("Positive Youden constraint recovers a screening test with specificity below 0.5", {
  d<-simulate_blcm(rep(2000,3),c(.10,.40,.80),.95,.40,.80,.90,seed=31,populations=c("A","B","C"))
  pri<-prior_template(d$Population)
  f<-v2_fit(d,pri,"independent","youden_t1",iterations=2000)
  mm<-as.matrix(f$draws);testthat::expect_equal(f$label_constraint,"youden_t1")
  testthat::expect_true(min(mm[,"Se1"]+mm[,"Sp1"])>1)
  s<-f$summary;testthat::expect_gt(s$Median[s$Parameter=="Se1"],.80);testthat::expect_lt(s$Median[s$Parameter=="Sp1"],.50)
  testthat::expect_false(any(grepl("label-switching",f$diagnostics$flags)))
  tab<-methods_text(f,"en");testthat::expect_match(tab,"Youden",fixed=TRUE)
  sens<-run_prior_sensitivity(f,list(Weak=weak_prior_scenario(f)))
  testthat::expect_equal(nrow(sens$failures),0L);testthat::expect_equal(sens$fits$Weak$label_constraint,"youden_t1")
  testthat::expect_true(min(as.matrix(sens$fits$Weak$draws)[,"Se1"]+as.matrix(sens$fits$Weak$draws)[,"Sp1"])>1)
  u<-v2_fit(d,pri,"independent","none")
  testthat::expect_true(any(grepl("label-switching",u$diagnostics$flags)))
})

testthat::test_that("fit_blcm_dependent maps scope and signed to the intended model", {
  d<-v2_data();pri<-prior_template(d$Population);pri$Lower[1:2]<-.5
  f<-fit_blcm_dependent(d,pri,"aggregated",signed=TRUE,scope="noninfected_only",settings=v2_settings(),metadata=v2_meta,populations=v2_pop)
  testthat::expect_equal(f$model,"signed_H")
})
