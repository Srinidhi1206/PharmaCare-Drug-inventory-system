# =============================================================================
# modules/dashboard.R
# Purpose: Dashboard module — summary cards, alert tables, recent activity
# =============================================================================

dashboardUI <- function(id) {
  ns <- NS(id)
  tagList(
    div(class = "page-header",
      div(class = "page-header-icon", icon("chart-line")),
      div(
        h2("Dashboard Overview", class = "page-title"),
        p("Real-time inventory summary and alerts", class = "page-subtitle")
      )
    ),

    # --- Summary Cards ---
    div(class = "cards-grid",
      div(class = "stat-card card-blue",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("pills")),
          div(class = "stat-info",
            span("Total Medicines", class = "stat-label"),
            uiOutput(ns("total_medicines"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Total unique medicines in stock")
      ),
      div(class = "stat-card card-green",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("truck")),
          div(class = "stat-info",
            span("Suppliers", class = "stat-label"),
            uiOutput(ns("total_suppliers"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Active supplier partners")
      ),
      div(class = "stat-card card-orange",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("triangle-exclamation")),
          div(class = "stat-info",
            span("Low Stock", class = "stat-label"),
            uiOutput(ns("low_stock"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Below reorder level")
      ),
      div(class = "stat-card card-red",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("calendar-xmark")),
          div(class = "stat-info",
            span("Expiring in 30d", class = "stat-label"),
            uiOutput(ns("expiring_soon"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Medicines expiring within 30 days")
      ),
      div(class = "stat-card card-purple",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("arrow-right-arrow-left")),
          div(class = "stat-info",
            span("Transactions", class = "stat-label"),
            uiOutput(ns("total_transactions"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Total stock movements")
      ),
      div(class = "stat-card card-teal",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("indian-rupee-sign")),
          div(class = "stat-info",
            span("Stock Value", class = "stat-label"),
            uiOutput(ns("stock_value"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Total inventory valuation")
      )
    ),

    # --- Two-column row ---
    div(class = "dashboard-row",
      div(class = "dashboard-panel",
        div(class = "panel-header",
          div(class = "panel-header-left",
            icon("circle-exclamation", class = "panel-icon orange-icon"),
            h4("Low Stock Alert", class = "panel-title")
          ),
          uiOutput(ns("low_stock_badge"))
        ),
        div(class = "panel-body",
          DT::dataTableOutput(ns("low_stock_table"))
        )
      ),
      div(class = "dashboard-panel",
        div(class = "panel-header",
          div(class = "panel-header-left",
            icon("clock", class = "panel-icon red-icon"),
            h4("Expiring Soon (30 Days)", class = "panel-title")
          ),
          uiOutput(ns("expiring_badge"))
        ),
        div(class = "panel-body",
          DT::dataTableOutput(ns("expiring_table"))
        )
      )
    ),

    # --- Recent Transactions ---
    div(class = "full-panel",
      div(class = "panel-header",
        div(class = "panel-header-left",
          icon("clock-rotate-left", class = "panel-icon blue-icon"),
          h4("Recent Transactions", class = "panel-title")
        )
      ),
      div(class = "panel-body",
        DT::dataTableOutput(ns("recent_tx_table"))
      )
    ),

    # --- Quick Actions ---
    div(class = "full-panel",
      style = "margin-top: 20px; background: #f8fafc; border: 1px dashed #cbd5e1;",
      div(class = "panel-header",
        div(class = "panel-header-left",
          icon("bolt", class = "panel-icon yellow-icon"),
          h4("Quick Actions", class = "panel-title")
        )
      ),
      div(class = "panel-body",
        style = "display: flex; gap: 15px; flex-wrap: wrap; padding: 20px;",
        actionButton(ns("qa_add_med"),   "Add Medicine",    icon = icon("plus"),        class = "btn-primary-custom"),
        actionButton(ns("qa_add_supp"),  "Add Supplier",    icon = icon("truck-fast"),  class = "btn-success-custom"),
        actionButton(ns("qa_record_tx"), "New Transaction", icon = icon("right-left"),  class = "btn-secondary-custom"),
        actionButton(ns("qa_import_csv"),"Bulk CSV Import", icon = icon("file-import"), class = "btn-ghost")
      )
    )
  )
}

dashboardServer <- function(id, user_session, medicines, suppliers, transactions, active_tab) {
  moduleServer(id, function(input, output, session) {

    # medicines()/suppliers()/transactions() are guaranteed clean & correctly
    # typed by the clean_*_df() helpers (see modules/utils.R) — no per-reactive
    # column-existence checks or type coercion needed here.
    user_meds <- reactive({
      req(user_session$logged_in)
      medicines() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    user_supps <- reactive({
      req(user_session$logged_in)
      suppliers() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    user_tx <- reactive({
      req(user_session$logged_in)
      transactions() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    metrics <- reactive({
      meds        <- user_meds()
      today       <- Sys.Date()
      low_stock   <- sum(meds$quantity <= meds$reorder_level, na.rm = TRUE)
      exp_dates   <- as.Date(meds$expiry_date)
      exp_soon    <- sum(!is.na(exp_dates) & exp_dates >= today & exp_dates <= today + 30, na.rm = TRUE)
      stock_val   <- sum(meds$quantity * meds$unit_price, na.rm = TRUE)

      list(
        total_medicines    = nrow(meds),
        total_suppliers    = nrow(user_supps()),
        total_transactions = nrow(user_tx()),
        low_stock          = low_stock,
        expiring_soon      = exp_soon,
        total_stock_value  = stock_val
      )
    })

    low_stock_data <- reactive({
      meds  <- user_meds()
      low   <- meds %>% filter(quantity <= reorder_level)
      if (nrow(low) == 0) return(low)

      supps <- user_supps()
      if (nrow(supps) > 0) {
        low <- left_join(low, supps %>% select(id, supplier_name = name),
                         by = c("supplier_id" = "id"))
      } else {
        low$supplier_name <- "Unknown"
      }
      low$supplier_name[is.na(low$supplier_name)] <- "Unknown"
      low
    })

    expiring_data <- reactive({
      meds  <- user_meds()
      if (nrow(meds) == 0) return(meds)
      today <- Sys.Date()
      exp   <- meds %>%
        mutate(exp_date  = as.Date(expiry_date),
               days_left = as.numeric(exp_date - today)) %>%
        filter(!is.na(exp_date), days_left >= 0, days_left <= 30)
      if (nrow(exp) == 0) return(exp)

      supps <- user_supps()
      if (nrow(supps) > 0) {
        exp <- left_join(exp, supps %>% select(id, supplier_name = name),
                         by = c("supplier_id" = "id"))
      } else {
        exp$supplier_name <- "Unknown"
      }
      exp$supplier_name[is.na(exp$supplier_name)] <- "Unknown"
      exp
    })

    recent_tx <- reactive({
      tx <- user_tx()
      if (nrow(tx) == 0) return(tx)
      if ("date" %in% names(tx) && !"transaction_date" %in% names(tx))
        tx <- tx %>% rename(transaction_date = date)
      tx <- tx %>% arrange(desc(as.Date(substr(transaction_date, 1, 10))))

      meds <- user_meds()
      if (nrow(meds) > 0) {
        tx <- left_join(tx, meds %>% select(id, medicine_name = name),
                        by = c("medicine_id" = "id"))
      } else {
        tx$medicine_name <- paste("Med ID:", tx$medicine_id)
      }
      tx$medicine_name[is.na(tx$medicine_name)] <- "Unknown"
      tx$reference_no[is.na(tx$reference_no) | tx$reference_no == ""] <- "-"
      tx$notes[is.na(tx$notes) | tx$notes == ""]                       <- "-"
      head(tx, 10)
    })

    # Quick Actions
    observeEvent(input$qa_add_med,   { active_tab("inventory");    user_session$trigger_form <- TRUE })
    observeEvent(input$qa_add_supp,  { active_tab("suppliers");    user_session$trigger_form <- TRUE })
    observeEvent(input$qa_record_tx, { active_tab("transactions"); user_session$trigger_form <- TRUE })
    observeEvent(input$qa_import_csv, {
      active_tab("inventory")
      showNotification(
        "Use the 'Import CSV' button on the Inventory, Suppliers, or Transactions page to bulk import.",
        type = "message", duration = 6
      )
    })

    # Stat cards
    output$total_medicines    <- renderUI(strong(metrics()$total_medicines))
    output$total_suppliers    <- renderUI(strong(metrics()$total_suppliers))
    output$low_stock          <- renderUI(strong(metrics()$low_stock))
    output$expiring_soon      <- renderUI(strong(metrics()$expiring_soon))
    output$total_transactions <- renderUI(strong(metrics()$total_transactions))
    output$stock_value        <- renderUI(
      strong(paste0("Rs. ", format(round(metrics()$total_stock_value, 0), big.mark = ",")))
    )

    output$low_stock_badge <- renderUI({
      n <- nrow(low_stock_data())
      if (n > 0) span(class = "badge badge-orange", n, "items") else
                 span(class = "badge badge-green",  "All OK")
    })

    output$expiring_badge <- renderUI({
      n <- nrow(expiring_data())
      if (n > 0) span(class = "badge badge-red",   n, "items") else
                 span(class = "badge badge-green",  "All OK")
    })

    output$low_stock_table <- DT::renderDataTable({
      df <- low_stock_data()
      if (nrow(df) == 0)
        return(DT::datatable(data.frame(Status = "All medicines are adequately stocked."),
                             options = list(dom = "t"), rownames = FALSE))
      df %>%
        select(Name = name, Category = category,
               Qty = quantity, `Reorder Lvl` = reorder_level,
               Supplier = supplier_name) %>%
        DT::datatable(options = list(pageLength = 5, dom = "t", scrollX = TRUE),
                      rownames = FALSE, class = "compact stripe") %>%
        DT::formatStyle("Qty",
          color = "white",
          backgroundColor = DT::styleInterval(0, c("#ef4444", "#f97316")))
    })

    output$expiring_table <- DT::renderDataTable({
      df <- expiring_data()
      if (nrow(df) == 0)
        return(DT::datatable(data.frame(Status = "No medicines expiring in the next 30 days."),
                             options = list(dom = "t"), rownames = FALSE))
      df %>%
        mutate(days_left = round(days_left)) %>%
        select(Name = name, Qty = quantity, Expiry = expiry_date,
               `Days Left` = days_left, Supplier = supplier_name) %>%
        DT::datatable(options = list(pageLength = 5, dom = "t", scrollX = TRUE),
                      rownames = FALSE, class = "compact stripe") %>%
        DT::formatStyle("Days Left",
          color = "white",
          backgroundColor = DT::styleInterval(c(7, 15), c("#ef4444", "#f97316", "#eab308")))
    })

    output$recent_tx_table <- DT::renderDataTable({
      df <- recent_tx()
      if (is.null(df) || nrow(df) == 0)
        return(DT::datatable(data.frame(Status = "No transactions recorded yet."),
                             options = list(dom = "t"), rownames = FALSE))
      df %>%
        select(Date = transaction_date, Medicine = medicine_name,
               Type = type, Qty = quantity,
               Reference = reference_no, Notes = notes) %>%
        DT::datatable(options = list(pageLength = 8, dom = "tp", scrollX = TRUE),
                      rownames = FALSE, class = "compact stripe") %>%
        DT::formatStyle("Type",
          color = "white",
          backgroundColor = DT::styleEqual(c("IN", "OUT"), c("#22c55e", "#ef4444")))
    })
  })
}
