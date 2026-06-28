# =============================================================================
# modules/alerts.R
# Purpose: Expiry and low-stock alerts with visual highlights
# =============================================================================

alertsUI <- function(id) {
  ns <- NS(id)
  tagList(
    div(class = "page-header",
      div(class = "page-header-icon", icon("bell")),
      div(
        h2("Alerts & Notifications", class = "page-title"),
        p("Monitor expiry dates and low stock levels", class = "page-subtitle")
      )
    ),

    # Summary cards
    div(class = "cards-grid cards-grid-3",
      div(class = "stat-card card-red",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("skull-crossbones")),
          div(class = "stat-info",
            span("Expired Medicines", class = "stat-label"),
            uiOutput(ns("count_expired"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Already past expiry — remove from stock immediately")
      ),
      div(class = "stat-card card-orange",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("calendar-xmark")),
          div(class = "stat-info",
            span("Expiring Soon", class = "stat-label"),
            uiOutput(ns("count_expiring"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Plan to replenish or utilize soon")
      ),
      div(class = "stat-card card-orange",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("triangle-exclamation")),
          div(class = "stat-info",
            span("Low Stock Items", class = "stat-label"),
            uiOutput(ns("count_low_stock"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Below configured reorder level")
      )
    ),

    # Threshold slider + download
    div(class = "alert-controls",
      div(class = "slider-box",
        tags$label(icon("sliders"), " Expiry Warning Threshold (days):"),
        sliderInput(ns("expiry_days"), NULL, min = 7, max = 90, value = 30, step = 7,
                    width = "320px")
      ),
      downloadButton(ns("download_alerts"), "Download Alert Report",
                     class = "btn-secondary-custom")
    ),

    # Expired
    div(class = "alert-section",
      div(class = "alert-section-header expired-header",
        icon("circle-xmark"),
        h4("Expired Medicines", class = "alert-section-title"),
        span("Remove from stock immediately", class = "alert-section-sub")
      ),
      DT::dataTableOutput(ns("expired_table"))
    ),

    # Expiring soon
    div(class = "alert-section",
      div(class = "alert-section-header expiring-header",
        icon("clock"),
        h4(uiOutput(ns("expiring_title")), class = "alert-section-title"),
        span("Plan procurement / usage", class = "alert-section-sub")
      ),
      DT::dataTableOutput(ns("expiring_table"))
    ),

    # Low stock
    div(class = "alert-section",
      div(class = "alert-section-header low-stock-header",
        icon("circle-exclamation"),
        h4("Low Stock Medicines", class = "alert-section-title"),
        span("Reorder as soon as possible", class = "alert-section-sub")
      ),
      DT::dataTableOutput(ns("low_stock_table"))
    )
  )
}

alertsServer <- function(id, user_session, medicines, suppliers) {
  moduleServer(id, function(input, output, session) {

    # medicines()/suppliers() are guaranteed clean & correctly typed by
    # clean_medicines_df()/clean_suppliers_df() (see modules/utils.R) — no
    # per-reactive column-existence checks or type coercion needed here.
    base_meds <- reactive({
      req(user_session$logged_in)
      df <- medicines() %>% filter(user_id == as.numeric(user_session$user_id))
      if (nrow(df) == 0) return(df)

      supps <- suppliers() %>% filter(user_id == as.numeric(user_session$user_id))
      if (nrow(supps) > 0) {
        df <- left_join(df, supps %>% select(id, supplier_name = name),
                        by = c("supplier_id" = "id"))
      } else {
        df$supplier_name <- "Unknown"
      }
      df$supplier_name[is.na(df$supplier_name)] <- "Unknown"
      df
    })

    expired_data <- reactive({
      df <- base_meds()
      if (nrow(df) == 0) return(df)
      dates <- suppressWarnings(as.Date(df$expiry_date))
      df[!is.na(dates) & dates < Sys.Date(), ]
    })

    expiring_data <- reactive({
      req(input$expiry_days)
      df <- base_meds()
      if (nrow(df) == 0) return(df)
      dates <- suppressWarnings(as.Date(df$expiry_date))
      today <- Sys.Date()
      rows  <- !is.na(dates) & dates >= today & dates <= today + input$expiry_days
      exp   <- df[rows, ]
      if (nrow(exp) > 0)
        exp$days_left <- as.numeric(as.Date(exp$expiry_date) - today)
      exp
    })

    low_stock_data <- reactive({
      df <- base_meds()
      if (nrow(df) == 0) return(df)
      df %>% filter(quantity <= reorder_level)
    })

    # Counts
    output$count_expired   <- renderUI(strong(nrow(expired_data())))
    output$count_expiring  <- renderUI(strong(nrow(expiring_data())))
    output$count_low_stock <- renderUI(strong(nrow(low_stock_data())))

    output$expiring_title <- renderUI({
      paste("Expiring Within", input$expiry_days, "Days")
    })

    # Expired table
    output$expired_table <- DT::renderDataTable({
      df <- expired_data()
      if (nrow(df) == 0)
        return(DT::datatable(
          data.frame(Status = "No expired medicines found."),
          options = list(dom = "t"), rownames = FALSE))
      df %>%
        select(Name = name, Category = category, Qty = quantity, Unit = unit,
               `Expiry Date` = expiry_date, Batch = batch_no,
               Supplier = supplier_name, Location = location) %>%
        DT::datatable(
          rownames = FALSE,
          options  = list(pageLength = 10, scrollX = TRUE, dom = "ltp")
        ) %>%
        DT::formatStyle(columns = seq_len(8),
          backgroundColor = "#fff1f2", color = "#7f1d1d") %>%
        DT::formatStyle("Expiry Date", fontWeight = "bold", color = "#dc2626")
    })

    # Expiring soon table
    output$expiring_table <- DT::renderDataTable({
      df <- expiring_data()
      if (nrow(df) == 0)
        return(DT::datatable(
          data.frame(Status = paste("No medicines expiring within",
                                    input$expiry_days, "days.")),
          options = list(dom = "t"), rownames = FALSE))
      df %>%
        mutate(`Days Left` = round(days_left)) %>%
        select(Name = name, Category = category, Qty = quantity,
               `Expiry Date` = expiry_date, `Days Left`,
               Supplier = supplier_name, Location = location) %>%
        DT::datatable(
          rownames = FALSE,
          options  = list(pageLength = 10, scrollX = TRUE, dom = "ltp")
        ) %>%
        DT::formatStyle("Days Left",
          color           = "white",
          fontWeight      = "bold",
          backgroundColor = DT::styleInterval(c(7, 15), c("#dc2626", "#ea580c", "#ca8a04")))
    })

    # Low stock table
    output$low_stock_table <- DT::renderDataTable({
      df <- low_stock_data()
      if (nrow(df) == 0)
        return(DT::datatable(
          data.frame(Status = "All medicines are adequately stocked."),
          options = list(dom = "t"), rownames = FALSE))
      df %>%
        mutate(Deficit = reorder_level - quantity) %>%
        select(Name = name, Category = category,
               `Current Qty` = quantity, Unit = unit,
               `Reorder Level` = reorder_level, Deficit,
               Supplier = supplier_name, Location = location) %>%
        DT::datatable(
          rownames = FALSE,
          options  = list(pageLength = 10, scrollX = TRUE, dom = "ltp")
        ) %>%
        DT::formatStyle("Current Qty",
          color           = "white",
          fontWeight      = "bold",
          backgroundColor = "#f97316") %>%
        DT::formatStyle("Deficit", color = "#7c2d12", fontWeight = "bold")
    })

    # Download combined alert report
    output$download_alerts <- downloadHandler(
      filename = function() paste0("alert_report_", format(Sys.Date(), "%Y%m%d"), ".csv"),
      content  = function(file) {
        expired  <- expired_data()
        expiring <- expiring_data()
        lowstock <- low_stock_data()

        if (nrow(expired)  > 0) expired$alert_type  <- "EXPIRED"
        if (nrow(expiring) > 0) expiring$alert_type <- "EXPIRING SOON"
        if (nrow(lowstock) > 0) lowstock$alert_type <- "LOW STOCK"

        all_alerts <- bind_rows(expired, expiring, lowstock)
        write.csv(all_alerts, file, row.names = FALSE)
      }
    )
  })
}
