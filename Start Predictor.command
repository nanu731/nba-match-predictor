#!/bin/zsh
cd "$(dirname "$0")" || exit 1
Rscript -e 'if (!requireNamespace("shiny", quietly=TRUE) || !requireNamespace("RSQLite", quietly=TRUE)) stop("Shiny and RSQLite need the approved setup first."); shiny::runApp(".", host="127.0.0.1", launch.browser=TRUE)'
