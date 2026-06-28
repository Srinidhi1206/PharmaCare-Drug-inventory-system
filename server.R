# =============================================================================
# server.R — Drug Inventory & Supply Chain Management System
# Central server logic: authentication, routing, module wiring
# =============================================================================
# NOTE: Modules (including modules/utils.R) are sourced in app.R — do NOT
# source them again here.

library(shinyjs)
library(dplyr)
library(digest)

server <- function(input, output, session) {

  # ============================================================
  # REACTIVE STATE & DATA
  # ============================================================
  user_session <- reactiveValues(
    logged_in    = FALSE,
    user_id      = NULL,   # numeric
    username     = NULL,
    role         = NULL,
    trigger_form = NULL
  )

  # All four datasets are passed through the clean_*_df() helpers (see
  # modules/utils.R) immediately on load. This guarantees numeric columns
  # (quantity, reorder_level, unit_price, ids) are ALWAYS numeric and text
  # columns are ALWAYS character — for the entire lifetime of the session,
  # not just at startup. Every module relies on this invariant instead of
  # re-casting types itself, which removes a large amount of duplicate
  # defensive code and fixes several string-vs-number comparison bugs.
  users        <- reactiveVal(clean_users_df(read.csv("data/users.csv", stringsAsFactors = FALSE)))
  medicines    <- reactiveVal(clean_medicines_df(read.csv("data/medicines.csv", stringsAsFactors = FALSE)))
  suppliers    <- reactiveVal(clean_suppliers_df(read.csv("data/suppliers.csv", stringsAsFactors = FALSE)))
  transactions <- reactiveVal(clean_transactions_df(read.csv("data/transactions.csv", stringsAsFactors = FALSE)))

  active_tab <- reactiveVal("dashboard")

  # ============================================================
  # AUTHENTICATION (CSV-BASED, SHA-256 PASSWORD HASHING)
  # ============================================================
  # Legacy demo accounts were seeded with plaintext passwords. Rather than
  # breaking those logins, we migrate each account to a hash the first time
  # it successfully logs in (transparent upgrade-on-login).

  observeEvent(input$btn_login, {
    req(input$login_user, input$login_pass)
    u_df  <- users()
    uname <- trimws(input$login_user)
    pwd   <- input$login_pass

    match_row <- u_df %>% filter(username == uname)
    valid <- FALSE

    if (nrow(match_row) == 1) {
      stored_pw <- match_row$password[1]
      if (is_hashed(stored_pw)) {
        valid <- identical(stored_pw, hash_password(pwd))
      } else if (identical(stored_pw, pwd)) {
        valid <- TRUE
        # Upgrade legacy plaintext password to a hash, transparently.
        idx <- which(u_df$id == match_row$id[1])
        u_df$password[idx] <- hash_password(pwd)
        users(u_df)
        write.csv(u_df, "data/users.csv", row.names = FALSE)
      }
    }

    if (valid) {
      user_session$logged_in <- TRUE
      user_session$user_id   <- match_row$id[1]
      user_session$username  <- match_row$username[1]
      user_session$role      <- match_row$role[1]
      output$login_error <- renderUI(NULL)

      showNotification(
        paste0("Welcome, ", user_session$username, "!",
               if (!is.null(user_session$role) && nchar(user_session$role) > 0)
                 paste0(" [", toupper(user_session$role), "]") else ""),
        type = "message", duration = 4
      )
    } else {
      output$login_error <- renderUI({
        div(class = "login-error",
          icon("circle-xmark"), " Invalid username or password. Please try again."
        )
      })
    }
  })

  observeEvent(input$btn_show_register, {
    output$reg_error <- renderUI(NULL)
    output$auth_ui   <- renderUI({ register_ui })
  })

  observeEvent(input$btn_show_login, {
    output$login_error <- renderUI(NULL)
    output$auth_ui     <- renderUI({ login_ui })
  })

  observeEvent(input$btn_register, {
    req(input$reg_user, input$reg_pass, input$reg_hospital)
    u_df     <- users()
    hospital <- trimws(input$reg_hospital)
    uname    <- trimws(input$reg_user)
    pwd      <- input$reg_pass

    if (nchar(hospital) == 0 || nchar(uname) < 3 || nchar(pwd) < 4) {
      output$reg_error <- renderUI({
        div(class = "login-error", icon("circle-xmark"),
          " Hospital name is required. Username must be 3+ characters and password 4+ characters.")
      })
      return()
    }

    if (uname %in% u_df$username) {
      output$reg_error <- renderUI({
        div(class = "login-error", icon("circle-xmark"), " Username already exists.")
      })
      return()
    }

    new_id   <- if (nrow(u_df) > 0) max(u_df$id, na.rm = TRUE) + 1 else 1
    new_user <- data.frame(
      id            = new_id,
      hospital_name = hospital,
      location      = trimws(input$reg_location),
      username      = uname,
      password      = hash_password(pwd),
      role          = input$reg_role,
      stringsAsFactors = FALSE
    )
    updated_users <- clean_users_df(bind_rows(u_df, new_user))
    users(updated_users)
    write.csv(updated_users, "data/users.csv", row.names = FALSE)

    showNotification("Registration successful! Please log in.", type = "message")
    output$reg_error <- renderUI(NULL)
    output$auth_ui    <- renderUI({ login_ui })
  })

  observeEvent(input$btn_logout, {
    user_session$logged_in <- FALSE
    user_session$user_id   <- NULL
    user_session$username  <- NULL
    user_session$role      <- NULL
    active_tab("dashboard")
    showNotification("You have been signed out.", type = "warning", duration = 3)
  })

  # ============================================================
  # NAVIGATION
  # ============================================================
  observeEvent(input$nav_dashboard,    active_tab("dashboard"))
  observeEvent(input$nav_inventory,    active_tab("inventory"))
  observeEvent(input$nav_suppliers,    active_tab("suppliers"))
  observeEvent(input$nav_transactions, active_tab("transactions"))
  observeEvent(input$nav_alerts,       active_tab("alerts"))
  observeEvent(input$nav_analytics,   active_tab("analytics"))

  # ============================================================
  # LOGIN / REGISTER UI FRAGMENTS
  # ============================================================
  login_ui <- div(class = "login-form",
    div(class = "form-group",
      tags$label("Username"),
      textInput("login_user", NULL, placeholder = "Enter your username")
    ),
    div(class = "form-group",
      tags$label("Password"),
      passwordInput("login_pass", NULL, placeholder = "Enter your password")
    ),
    uiOutput("login_error"),
    actionButton("btn_login", "Sign In", icon = icon("right-to-bracket"),
      class = "btn-primary-custom login-btn"),
    div(style = "margin-top: 15px; text-align: center;",
      actionLink("btn_show_register", "New user? Create an account")
    ),
    div(class = "login-demo",
      tags$p("Demo credentials"),
      tags$code("Username: user1  |  Password: pass1"),
      tags$br(),
      tags$code("Username: omnihos  |  Password: omni@123")
    )
  )

  register_ui <- div(class = "login-form",
    div(class = "form-group",
      tags$label("Hospital / Pharmacy Name *"),
      textInput("reg_hospital", NULL, placeholder = "e.g. City General Hospital")
    ),
    div(class = "form-group",
      tags$label("Location"),
      textInput("reg_location", NULL, placeholder = "City / State (optional)")
    ),
    div(class = "form-group",
      tags$label("Role"),
      selectInput("reg_role", NULL, choices = c("hospital", "pharmacy"))
    ),
    div(class = "form-group",
      tags$label("Username *"),
      textInput("reg_user", NULL, placeholder = "Choose a username (3+ characters)")
    ),
    div(class = "form-group",
      tags$label("Password *"),
      passwordInput("reg_pass", NULL, placeholder = "Choose a password (4+ characters)")
    ),
    uiOutput("reg_error"),
    actionButton("btn_register", "Register", icon = icon("user-plus"),
      class = "btn-primary-custom login-btn"),
    div(style = "margin-top: 15px; text-align: center;",
      actionLink("btn_show_login", "Already have an account? Sign in")
    )
  )

  output$auth_ui <- renderUI({ login_ui })

  # ============================================================
  # MAIN APP BODY — Dynamic UI
  # ============================================================
  # NOTE: this no longer depends on alert_counts(), so adding/editing/
  # deleting a medicine does not force the entire sidebar + layout to
  # re-render — only the small alert badge (output$alerts_nav_badge)
  # re-renders. This is a meaningful reactivity/performance improvement
  # since app_body was previously one of the most expensive outputs and
  # used to recompute on every single inventory change.
  output$app_body <- renderUI({
    if (!user_session$logged_in) {
      div(class = "login-wrapper",
        div(class = "login-bg-pattern"),
        div(class = "login-card",
          div(class = "login-logo",
            div(class = "login-logo-icon", icon("pills")),
            h1("PharmaCare", class = "login-title"),
            p("Drug Inventory & Supply Chain System", class = "login-subtitle")
          ),
          uiOutput("auth_ui")
        )
      )
    } else {
      div(class = "app-wrapper",
        tags$aside(class = "sidebar",
          div(class = "sidebar-logo",
            div(class = "sidebar-logo-icon", icon("pills")),
            div(class = "sidebar-logo-title", "PharmaCare"),
            div(class = "sidebar-logo-sub", "Supply Chain System")
          ),
          tags$nav(class = "sidebar-nav",
            div(class = "nav-section-label", "Main Menu"),
            div(class = "nav-item",
              actionButton("nav_dashboard",
                class = paste("nav-link", if (active_tab() == "dashboard") "active" else ""),
                tagList(span(class = "nav-icon", icon("chart-line")), span("Dashboard")))
            ),
            div(class = "nav-item",
              actionButton("nav_inventory",
                class = paste("nav-link", if (active_tab() == "inventory") "active" else ""),
                tagList(span(class = "nav-icon", icon("boxes-stacked")), span("Inventory")))
            ),
            div(class = "nav-item",
              actionButton("nav_suppliers",
                class = paste("nav-link", if (active_tab() == "suppliers") "active" else ""),
                tagList(span(class = "nav-icon", icon("truck")), span("Suppliers")))
            ),
            div(class = "nav-item",
              actionButton("nav_transactions",
                class = paste("nav-link", if (active_tab() == "transactions") "active" else ""),
                tagList(span(class = "nav-icon", icon("arrow-right-arrow-left")), span("Transactions")))
            ),
            div(class = "nav-section-label", "Monitoring"),
            div(class = "nav-item",
              actionButton("nav_alerts",
                class = paste("nav-link", if (active_tab() == "alerts") "active" else ""),
                tagList(
                  span(class = "nav-icon", icon("bell")),
                  span("Alerts"),
                  uiOutput("alerts_nav_badge", container = tags$span, inline = TRUE)
                ))
            ),
            div(class = "nav-item",
              actionButton("nav_analytics",
                class = paste("nav-link", if (active_tab() == "analytics") "active" else ""),
                tagList(span(class = "nav-icon", icon("chart-bar")), span("Analytics")))
            )
          ),
          div(class = "sidebar-footer",
            div(class = "sidebar-user",
              div(class = "sidebar-avatar",
                toupper(substr(user_session$username, 1, 1))
              ),
              div(
                div(class = "sidebar-username", user_session$username),
                div(class = "sidebar-role",
                    if (!is.null(user_session$role)) toupper(user_session$role) else "")
              )
            ),
            actionButton("btn_logout", "Sign Out", icon = icon("right-from-bracket"),
              class = "btn-ghost", style = "width:100%; font-size:12px;")
          )
        ),

        div(class = "main-content",
          div(class = "topbar",
            div(class = "topbar-title", uiOutput("topbar_title")),
            div(class = "topbar-right",
              span(class = "topbar-time", uiOutput("current_time")),
              span(class = "topbar-badge", icon("hospital"), " PharmaCare v1.0")
            )
          ),
          div(class = "page-content",
            uiOutput("page_content")
          )
        )
      )
    }
  })

  # ============================================================
  # TOPBAR TITLE
  # ============================================================
  output$topbar_title <- renderUI({
    titles <- list(
      dashboard    = tagList(icon("chart-line"),             " Dashboard Overview"),
      inventory    = tagList(icon("boxes-stacked"),          " Inventory Management"),
      suppliers    = tagList(icon("truck"),                  " Supplier Management"),
      transactions = tagList(icon("arrow-right-arrow-left"), " Transaction Ledger"),
      alerts       = tagList(icon("bell"),                   " Alerts & Notifications"),
      analytics    = tagList(icon("chart-bar"),              " Analytics & Insights")
    )
    titles[[active_tab()]]
  })

  output$current_time <- renderUI({
    invalidateLater(1000, session)
    format(Sys.time(), "%d %b %Y  %H:%M:%S")
  })

  # ============================================================
  # ALERT COUNTS (drives only the small sidebar badge — see app_body note)
  # ============================================================
  alert_counts <- reactive({
    req(user_session$logged_in)
    meds <- medicines() %>% filter(user_id == as.numeric(user_session$user_id))

    low_stock_count     <- sum(meds$quantity <= meds$reorder_level, na.rm = TRUE)
    dates               <- as.Date(meds$expiry_date)
    today               <- Sys.Date()
    expired_count       <- sum(!is.na(dates) & dates < today, na.rm = TRUE)
    expiring_soon_count <- sum(!is.na(dates) & dates >= today & dates <= today + 30, na.rm = TRUE)

    list(low_stock = low_stock_count,
         expiring_soon = expiring_soon_count,
         expired = expired_count)
  })

  output$alerts_nav_badge <- renderUI({
    ac    <- alert_counts()
    total <- ac$low_stock + ac$expiring_soon + ac$expired
    if (total > 0) span(class = "nav-badge", total) else NULL
  })

  # ============================================================
  # MODULE SERVERS
  # ============================================================
  dashboardServer("dashboard",       user_session, medicines, suppliers, transactions, active_tab)
  inventoryServer("inventory",       user_session, medicines, suppliers, transactions, active_tab)
  suppliersServer("suppliers",       user_session, suppliers, active_tab)
  transactionsServer("transactions", user_session, transactions, medicines, active_tab)
  alertsServer("alerts",             user_session, medicines, suppliers)
  analyticsServer("analytics",       user_session, medicines, suppliers, transactions)

  # ============================================================
  # PAGE CONTENT ROUTING
  # ============================================================
  output$page_content <- renderUI({
    req(user_session$logged_in)
    switch(active_tab(),
      "dashboard"    = dashboardUI("dashboard"),
      "inventory"    = inventoryUI("inventory"),
      "suppliers"    = suppliersUI("suppliers"),
      "transactions" = transactionsUI("transactions"),
      "alerts"       = alertsUI("alerts"),
      "analytics"    = analyticsUI("analytics")
    )
  })
}
