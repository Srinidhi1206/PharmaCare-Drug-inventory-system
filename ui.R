# =============================================================================
# ui.R — Drug Inventory & Supply Chain Management System
# Defines the complete UI with sidebar navigation and module integration
# =============================================================================

library(shinyjs)


ui <- function(request) {
  fluidPage(
    useShinyjs(),
    # --- Head: Fonts, Icons, CSS ---
    tags$head(
      tags$link(rel = "stylesheet", href = "styles.css"),
      tags$link(rel = "stylesheet",
        href = "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.0/css/all.min.css"),
      tags$title("PharmaCare — Drug Inventory System"),
      tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
      tags$style(HTML("body { background: #f0f4f8; }")),
      # Login/register forms are rendered dynamically via renderUI, so we bind
      # the Enter key with event delegation on document (works for elements
      # that don't exist yet at page load).
      tags$script(HTML("
        $(document).on('keydown', '#login_user, #login_pass', function(e) {
          if (e.which === 13) { e.preventDefault(); $('#btn_login').trigger('click'); }
        });
        $(document).on('keydown', '#reg_hospital, #reg_location, #reg_user, #reg_pass', function(e) {
          if (e.which === 13) { e.preventDefault(); $('#btn_register').trigger('click'); }
        });
      "))
    ),

    uiOutput("app_body")
  )
}
