# =============================================================================
# app.R — PharmaCare Drug Inventory & Supply Chain Management System
# Entry point: installs packages, loads modules, launches Shiny app
# =============================================================================

# ---- Auto-install missing packages ----
required_pkgs <- c("shiny", "shinyjs", "dplyr", "lubridate", "DT", "digest", "plotly")
new_pkgs <- required_pkgs[!sapply(required_pkgs, requireNamespace, quietly = TRUE)]
if (length(new_pkgs) > 0) {
  message("Installing missing packages: ", paste(new_pkgs, collapse = ", "))
  install.packages(new_pkgs, repos = "https://cloud.r-project.org")
}

# ---- Load libraries ----
library(shiny)
library(shinyjs)
library(dplyr)
library(lubridate)
library(DT)
library(digest)
library(plotly)

# ---- Set working directory to the app root ----
# Works from RStudio, Rscript, and shiny::runApp()
app_dir <- tryCatch(
  normalizePath(dirname(rstudioapi::getSourceEditorContext()$path)),
  error = function(e) {
    args     <- commandArgs(trailingOnly = FALSE)
    file_arg <- grep("--file=", args, value = TRUE)
    if (length(file_arg) > 0)
      normalizePath(dirname(sub("--file=", "", file_arg)))
    else
      getwd()
  }
)
setwd(app_dir)

# ---- Source modules (single authoritative source — server.R does NOT re-source) ----
source("modules/utils.R")       # shared type-safety helpers — must load first
source("modules/dashboard.R")
source("modules/inventory.R")
source("modules/suppliers.R")
source("modules/transactions.R")
source("modules/alerts.R")
source("modules/analytics.R")

# ---- Source UI and Server ----
source("ui.R")
source("server.R")

# ---- Launch ----
shinyApp(ui = ui, server = server)
