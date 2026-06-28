# =============================================================================
# modules/analytics.R
# Purpose: Data Science & Analytics — inventory trends, category breakdown,
#          monthly transaction volumes, supplier performance, reorder forecast
# Requires: plotly (installed by app.R), dplyr, lubridate
# =============================================================================

analyticsUI <- function(id) {
  ns <- NS(id)
  tagList(
    div(class = "page-header",
      div(class = "page-header-icon", icon("chart-bar")),
      div(
        h2("Analytics & Insights", class = "page-title"),
        p("Data-driven inventory trends, category analysis, and supplier performance", class = "page-subtitle")
      )
    ),

    # ── Row 1: KPI summary ─────────────────────────────────────────────────
    div(class = "cards-grid",
      div(class = "stat-card card-blue",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("indian-rupee-sign")),
          div(class = "stat-info",
            span("Total Stock Value", class = "stat-label"),
            uiOutput(ns("kpi_stock_value"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Current inventory valuation")
      ),
      div(class = "stat-card card-green",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("arrow-trend-up")),
          div(class = "stat-info",
            span("Avg Daily IN", class = "stat-label"),
            uiOutput(ns("kpi_avg_daily_in"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Units received per day (last 30 days)")
      ),
      div(class = "stat-card card-orange",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("arrow-trend-down")),
          div(class = "stat-info",
            span("Avg Daily OUT", class = "stat-label"),
            uiOutput(ns("kpi_avg_daily_out"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Units dispensed per day (last 30 days)")
      ),
      div(class = "stat-card card-purple",
        div(class = "stat-card-body",
          div(class = "stat-icon", icon("triangle-exclamation")),
          div(class = "stat-info",
            span("Reorder Candidates", class = "stat-label"),
            uiOutput(ns("kpi_reorder"), class = "stat-value")
          )
        ),
        div(class = "stat-footer", "Medicines needing restocking")
      )
    ),

    # ── Row 2: Monthly trend chart + category pie ──────────────────────────
    div(class = "dashboard-row",
      div(class = "dashboard-panel",
        div(class = "panel-header",
          div(class = "panel-header-left",
            icon("chart-line", class = "panel-icon blue-icon"),
            h4("Monthly Transaction Volume", class = "panel-title")
          )
        ),
        div(class = "panel-body",
          plotly::plotlyOutput(ns("chart_monthly_trend"), height = "320px")
        )
      ),
      div(class = "dashboard-panel",
        div(class = "panel-header",
          div(class = "panel-header-left",
            icon("chart-pie", class = "panel-icon purple-icon"),
            h4("Stock by Category", class = "panel-title")
          )
        ),
        div(class = "panel-body",
          plotly::plotlyOutput(ns("chart_category_pie"), height = "320px")
        )
      )
    ),

    # ── Row 3: Stock movement sparkline + supplier table ──────────────────
    div(class = "dashboard-row",
      div(class = "dashboard-panel",
        div(class = "panel-header",
          div(class = "panel-header-left",
            icon("boxes-stacked", class = "panel-icon green-icon"),
            h4("Top 10 Medicines by Stock Value", class = "panel-title")
          )
        ),
        div(class = "panel-body",
          plotly::plotlyOutput(ns("chart_top_medicines"), height = "320px")
        )
      ),
      div(class = "dashboard-panel",
        div(class = "panel-header",
          div(class = "panel-header-left",
            icon("truck", class = "panel-icon orange-icon"),
            h4("Supplier Performance", class = "panel-title")
          )
        ),
        div(class = "panel-body",
          DT::dataTableOutput(ns("table_supplier_perf"))
        )
      )
    ),

    # ── Row 4: Reorder forecast ───────────────────────────────────────────
    div(class = "full-panel",
      div(class = "panel-header",
        div(class = "panel-header-left",
          icon("clipboard-list", class = "panel-icon red-icon"),
          h4("Reorder Forecast — Medicines Below or Near Reorder Level", class = "panel-title")
        )
      ),
      div(class = "panel-body",
        DT::dataTableOutput(ns("table_reorder"))
      )
    )
  )
}

analyticsServer <- function(id, user_session, medicines, suppliers, transactions) {
  moduleServer(id, function(input, output, session) {

    # ── Filtered reactives (current user only) ─────────────────────────────
    user_meds <- reactive({
      req(user_session$logged_in)
      medicines() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    user_tx <- reactive({
      req(user_session$logged_in)
      tx <- transactions() %>% filter(user_id == as.numeric(user_session$user_id))
      # Ensure transaction_date column exists
      if ("date" %in% names(tx) && !"transaction_date" %in% names(tx))
        tx <- tx %>% rename(transaction_date = date)
      tx
    })

    user_supps <- reactive({
      req(user_session$logged_in)
      suppliers() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    # ── KPI computations ───────────────────────────────────────────────────
    output$kpi_stock_value <- renderUI({
      meds <- user_meds()
      val  <- sum(meds$quantity * meds$unit_price, na.rm = TRUE)
      strong(paste0("Rs. ", format(round(val), big.mark = ",")))
    })

    output$kpi_avg_daily_in <- renderUI({
      tx    <- user_tx()
      cutoff <- Sys.Date() - 30
      daily <- tx %>%
        filter(type == "IN") %>%
        filter(as.Date(substr(transaction_date, 1, 10)) >= cutoff) %>%
        summarise(total = sum(quantity, na.rm = TRUE)) %>%
        pull(total)
      avg <- round(daily / 30, 1)
      strong(format(avg, nsmall = 1))
    })

    output$kpi_avg_daily_out <- renderUI({
      tx     <- user_tx()
      cutoff <- Sys.Date() - 30
      daily  <- tx %>%
        filter(type == "OUT") %>%
        filter(as.Date(substr(transaction_date, 1, 10)) >= cutoff) %>%
        summarise(total = sum(quantity, na.rm = TRUE)) %>%
        pull(total)
      avg <- round(daily / 30, 1)
      strong(format(avg, nsmall = 1))
    })

    output$kpi_reorder <- renderUI({
      meds <- user_meds()
      n    <- sum(meds$quantity <= meds$reorder_level, na.rm = TRUE)
      strong(n)
    })

    # ── Monthly transaction volume (grouped bar: IN vs OUT) ─────────────
    output$chart_monthly_trend <- plotly::renderPlotly({
      tx <- user_tx()
      if (nrow(tx) == 0) {
        plotly::plot_ly() %>%
          plotly::layout(title = "No transaction data yet",
                         paper_bgcolor = "rgba(0,0,0,0)",
                         plot_bgcolor  = "rgba(0,0,0,0)")
      } else {
        monthly <- tx %>%
          mutate(month = format(as.Date(substr(transaction_date, 1, 10)), "%Y-%m")) %>%
          filter(!is.na(month)) %>%
          group_by(month, type) %>%
          summarise(total_qty = sum(quantity, na.rm = TRUE), .groups = "drop") %>%
          arrange(month)

        in_data  <- monthly %>% filter(type == "IN")
        out_data <- monthly %>% filter(type == "OUT")

        plotly::plot_ly() %>%
          plotly::add_bars(data = in_data,  x = ~month, y = ~total_qty,
                           name = "Stock IN",  marker = list(color = "#22c55e")) %>%
          plotly::add_bars(data = out_data, x = ~month, y = ~total_qty,
                           name = "Stock OUT", marker = list(color = "#ef4444")) %>%
          plotly::layout(
            barmode      = "group",
            xaxis        = list(title = "Month", tickangle = -45),
            yaxis        = list(title = "Units"),
            legend       = list(orientation = "h", y = -0.2),
            paper_bgcolor = "rgba(0,0,0,0)",
            plot_bgcolor  = "rgba(0,0,0,0)",
            margin        = list(b = 80)
          )
      }
    })

    # ── Category distribution pie chart ──────────────────────────────────
    output$chart_category_pie <- plotly::renderPlotly({
      meds <- user_meds()
      if (nrow(meds) == 0) {
        plotly::plot_ly() %>%
          plotly::layout(title = "No inventory data yet",
                         paper_bgcolor = "rgba(0,0,0,0)",
                         plot_bgcolor  = "rgba(0,0,0,0)")
      } else {
        cat_data <- meds %>%
          mutate(category = ifelse(is.na(category) | category == "", "Other", category)) %>%
          group_by(category) %>%
          summarise(total_value = sum(quantity * unit_price, na.rm = TRUE),
                    item_count  = n(), .groups = "drop") %>%
          arrange(desc(total_value))

        plotly::plot_ly(
          data   = cat_data,
          labels = ~category,
          values = ~total_value,
          type   = "pie",
          hovertemplate = "%{label}<br>Value: Rs. %{value:,.0f}<br>Items: %{customdata}<extra></extra>",
          customdata = ~item_count,
          textinfo   = "label+percent",
          hole       = 0.4
        ) %>%
          plotly::layout(
            showlegend    = TRUE,
            paper_bgcolor = "rgba(0,0,0,0)",
            plot_bgcolor  = "rgba(0,0,0,0)"
          )
      }
    })

    # ── Top 10 medicines by stock value (horizontal bar) ────────────────
    output$chart_top_medicines <- plotly::renderPlotly({
      meds <- user_meds()
      if (nrow(meds) == 0) {
        plotly::plot_ly() %>%
          plotly::layout(title = "No inventory data yet",
                         paper_bgcolor = "rgba(0,0,0,0)",
                         plot_bgcolor  = "rgba(0,0,0,0)")
      } else {
        top10 <- meds %>%
          mutate(stock_value = quantity * unit_price) %>%
          arrange(desc(stock_value)) %>%
          head(10)

        plotly::plot_ly(
          data        = top10,
          x           = ~stock_value,
          y           = ~reorder(name, stock_value),
          type        = "bar",
          orientation = "h",
          marker      = list(color = "#3b82f6",
                             line  = list(color = "#1d4ed8", width = 1)),
          hovertemplate = "<b>%{y}</b><br>Value: Rs. %{x:,.0f}<extra></extra>"
        ) %>%
          plotly::layout(
            xaxis         = list(title = "Stock Value (Rs.)"),
            yaxis         = list(title = ""),
            paper_bgcolor = "rgba(0,0,0,0)",
            plot_bgcolor  = "rgba(0,0,0,0)",
            margin        = list(l = 150)
          )
      }
    })

    # ── Supplier performance table ────────────────────────────────────────
    output$table_supplier_perf <- DT::renderDataTable({
      meds  <- user_meds()
      supps <- user_supps()

      if (nrow(supps) == 0) {
        return(DT::datatable(data.frame(Status = "No suppliers found."),
                             options = list(dom = "t"), rownames = FALSE))
      }

      perf <- supps %>%
        left_join(
          meds %>%
            filter(!is.na(supplier_id)) %>%
            group_by(supplier_id) %>%
            summarise(
              medicines_supplied = n(),
              total_stock        = sum(quantity, na.rm = TRUE),
              stock_value        = sum(quantity * unit_price, na.rm = TRUE),
              low_stock_items    = sum(quantity <= reorder_level, na.rm = TRUE),
              .groups = "drop"
            ),
          by = c("id" = "supplier_id")
        ) %>%
        mutate(
          medicines_supplied = ifelse(is.na(medicines_supplied), 0L, medicines_supplied),
          total_stock        = ifelse(is.na(total_stock),        0,  total_stock),
          stock_value        = ifelse(is.na(stock_value),        0,  stock_value),
          low_stock_items    = ifelse(is.na(low_stock_items),    0L, low_stock_items),
          stock_value_fmt    = paste0("Rs. ", format(round(stock_value), big.mark = ","))
        ) %>%
        select(
          Supplier           = name,
          Contact            = contact,
          `Medicines`        = medicines_supplied,
          `Total Stock`      = total_stock,
          `Stock Value`      = stock_value_fmt,
          `Low Stock Items`  = low_stock_items
        )

      DT::datatable(perf,
        rownames = FALSE,
        class    = "compact stripe",
        options  = list(pageLength = 8, scrollX = TRUE, dom = "tp")
      ) %>%
        DT::formatStyle("Low Stock Items",
          color           = "white",
          backgroundColor = DT::styleInterval(c(0, 3), c("#22c55e", "#f97316", "#ef4444")))
    })

    # ── Reorder forecast table ────────────────────────────────────────────
    output$table_reorder <- DT::renderDataTable({
      meds  <- user_meds()
      supps <- user_supps()

      candidates <- meds %>%
        filter(quantity <= reorder_level * 1.25) %>%  # within 25% of reorder level
        arrange(quantity / pmax(reorder_level, 1))    # lowest ratio first

      if (nrow(candidates) == 0) {
        return(DT::datatable(
          data.frame(Status = "All medicines are adequately stocked — no immediate reorders needed."),
          options = list(dom = "t"), rownames = FALSE
        ))
      }

      if (nrow(supps) > 0)
        candidates <- left_join(candidates,
                                supps %>% select(id, supplier_name = name),
                                by = c("supplier_id" = "id"))
      else
        candidates$supplier_name <- "Unknown"

      candidates$supplier_name[is.na(candidates$supplier_name)] <- "Unknown"

      candidates %>%
        mutate(
          shortage     = pmax(0, reorder_level - quantity),
          urgency      = case_when(
            quantity == 0            ~ "CRITICAL",
            quantity <= reorder_level ~ "HIGH",
            TRUE                      ~ "MEDIUM"
          ),
          unit_price_fmt = paste0("Rs. ", format(round(unit_price, 2), nsmall = 2))
        ) %>%
        select(
          Medicine     = name,
          Category     = category,
          `Current Qty`= quantity,
          `Reorder Lvl`= reorder_level,
          Shortage     = shortage,
          Urgency      = urgency,
          `Unit Price` = unit_price_fmt,
          Supplier     = supplier_name
        ) %>%
        DT::datatable(
          rownames = FALSE,
          class    = "compact stripe",
          options  = list(pageLength = 10, scrollX = TRUE, dom = "ftp")
        ) %>%
        DT::formatStyle("Urgency",
          color           = "white",
          fontWeight      = "bold",
          backgroundColor = DT::styleEqual(
            c("CRITICAL", "HIGH", "MEDIUM"),
            c("#ef4444",  "#f97316", "#eab308")
          ))
    })
  })
}
