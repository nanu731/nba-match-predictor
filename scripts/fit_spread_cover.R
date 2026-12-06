# Fit home cover conditional on a decision. Zero disagreement implies an even game against the line.
games <- read.csv(file("stdin"))
x <- as.matrix(games[c("team_gap", "moneyline_gap")])
loss <- function(weights) {
  z <- drop(x %*% weights)
  sum(pmax(z, 0) + log1p(exp(-abs(z))) - games$covered * z) + sum(weights^2) / 2
}
gradient <- function(weights) {
  drop(crossprod(x, plogis(drop(x %*% weights)) - games$covered)) + weights
}
fit <- optim(c(0, 0), loss, gradient, method = "L-BFGS-B", lower = c(0, 0))
stopifnot(fit$convergence == 0, all(is.finite(fit$par)))
cat(sprintf("%.15g", fit$par), sep = "\n")
