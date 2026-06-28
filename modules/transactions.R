# =============================================================================
# modules/transactions.R
# Purpose: Stock IN / OUT transactions with automatic inventory update
# =============================================================================

transactionsUI <- function(id) {
  ns <- NS(id)
  tagList(
    div(class = "page-header",
      div(class = "page-header-icon", icon("arrow-right-arrow-left")),
      div(
        h2("Transaction Ledger", class = "page-title"),
        p("Record stock IN (purchases) and stock OUT (dispensing / usage)", class = "page-subtitle")
      )
    ),

    div(class = "toolbar",
      div(class = "toolbar-left",
        div(class = "search-box",
          icon("magnifying-glass"),
          textInput(ns("search"), NULL, placeholder = "Search medicine...", width = "220px")
        ),
        selectInput(ns("filter_type"), NULL,
          choices = c("All Types" = "all", "Stock IN" = "IN", "Stock OUT" = "OUT"),
          width = "160px"
        ),
        dateRangeInput(ns("date_range"), NULL,
          start = Sys.Date() - 30, end = Sys.Date(), width = "280px")
      ),
      div(class = "toolbar-right",
        actionButton(ns("btn_add"), "New Transaction", icon = icon("plus"),
                     class = "btn-primary-custom"),
        div(style = "display: inline-block; vertical-align: top;",
          fileInput(ns("import_csv"), NULL, accept = ".csv",
                    buttonLabel = "Import CSV", placeholder = "Upload transaction list",
                    width = "250px")
        ),
        downloadButton(ns("download_csv"), "Export CSV", class = "btn-secondary-custom")
      )
    ),

    uiOutput(ns("form_panel")),

    div(class = "table-panel",
      DT::dataTableOutput(ns("tx_table"))
    )
  )
}

transactionsServer <- function(id, user_session, transactions, medicines, active_tab) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns

    show_form <- reactiveVal(FALSE)

    # Trigger form from Dashboard quick actions
    observe({
      req(user_session$logged_in)
      if (isTRUE(user_session$trigger_form) && active_tab() == "transactions") {
        show_form(TRUE)
        user_session$trigger_form <- FALSE
      }
    })

    observeEvent(input$btn_add,    show_form(TRUE))
    observeEvent(input$btn_cancel, show_form(FALSE))

    # medicines() is guaranteed clean & correctly typed by clean_medicines_df()
    # (see modules/utils.R) — quantity/reorder_level are always numeric, so no
    # per-reactive coercion or column-existence checks are needed here anymore.
    medicines_data <- reactive({
      req(user_session$logged_in)
      medicines() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    # Populate medicine dropdown
    observe({
      meds    <- medicines_data()
      choices <- if (nrow(meds) > 0)
        setNames(meds$id,
                 paste0(meds$name, " (Stock: ", meds$quantity, " ", meds$unit, ")"))
      else c("No medicines available" = "")
      updateSelectInput(session, "tx_medicine", choices = c("Select medicine..." = "", choices))
    })

    output$form_panel <- renderUI({
      if (!show_form()) return(NULL)

      div(class = "form-panel slide-in",
        div(class = "form-panel-header",
          h4("Record New Transaction", class = "form-title"),
          actionButton(ns("btn_cancel"), "", icon = icon("xmark"), class = "btn-close-form")
        ),
        div(class = "form-body",
          div(class = "form-grid form-grid-3",
            div(class = "form-group",
              tags$label("Medicine *"),
              selectInput(ns("tx_medicine"), NULL, choices = c("Select medicine..." = ""))
            ),
            div(class = "form-group",
              tags$label("Transaction Type *"),
              div(class = "type-toggle",
                radioButtons(ns("tx_type"), NULL,
                  choices = c("Stock IN (Purchase)" = "IN", "Stock OUT (Dispense)" = "OUT"),
                  inline  = TRUE)
              )
            ),
            div(class = "form-group",
              tags$label("Quantity *"),
              numericInput(ns("tx_qty"), NULL, value = 1, min = 1, step = 1)
            ),
            div(class = "form-group",
              tags$label("Reference No."),
              textInput(ns("tx_ref"), NULL, placeholder = "Invoice / PO / Prescription No.")
            ),
            div(class = "form-group form-group-span2",
              tags$label("Notes"),
              textInput(ns("tx_notes"), NULL, placeholder = "Optional remarks...")
            )
          ),
          div(class = "tx-stock-preview",
            uiOutput(ns("current_stock_preview"))
          ),
          div(class = "form-actions",
            actionButton(ns("btn_submit_tx"), "Record Transaction",
              icon = icon("circle-check"), class = "btn-primary-custom btn-large"),
            actionButton(ns("btn_reset"), "Reset", icon = icon("rotate-left"), class = "btn-ghost"),
            actionButton(ns("btn_cancel"), "Cancel", class = "btn-ghost")
          )
        )
      )
    })

    # Current stock preview box
    output$current_stock_preview <- renderUI({
      req(input$tx_medicine, input$tx_medicine != "")
      meds <- medicines_data()
      med  <- meds %>% filter(id == as.numeric(input$tx_medicine))
      if (nrow(med) == 0) return(NULL)

      # quantity / reorder_level are numeric (clean_medicines_df invariant), so
      # this comparison is a real numeric comparison, not a string comparison.
      qty_class <- if (med$quantity[1] <= med$reorder_level[1]) "stock-low" else "stock-ok"
      expiry_display <- if (!is.na(med$expiry_date[1]) && nchar(med$expiry_date[1]) > 0)
        med$expiry_date[1] else "N/A"

      div(class = "stock-preview-box",
        div(class = "stock-preview-item",
          span("Medicine:",      class = "sp-label"),
          strong(med$name[1],   class = "sp-value")
        ),
        div(class = "stock-preview-item",
          span("Current Stock:", class = "sp-label"),
          strong(class = qty_class, paste(med$quantity[1], med$unit[1]))
        ),
        div(class = "stock-preview-item",
          span("Reorder Level:", class = "sp-label"),
          span(med$reorder_level[1], class = "sp-value")
        ),
        div(class = "stock-preview-item",
          span("Expiry:",        class = "sp-label"),
          span(expiry_display,  class = "sp-value")
        )
      )
    })

    # Submit transaction
    observeEvent(input$btn_submit_tx, {
      if (is.null(input$tx_medicine) || input$tx_medicine == "") {
        showNotification("Please select a medicine.", type = "error"); return()
      }
      qty <- input$tx_qty
      if (is.null(qty) || is.na(qty) || qty <= 0) {
        showNotification("Quantity must be at least 1.", type = "error"); return()
      }

      med_id  <- as.numeric(input$tx_medicine)
      tx_type <- input$tx_type

      meds_df <- medicines()   # already clean & numeric-typed — no re-casting needed
      idx     <- which(meds_df$id == med_id)
      if (length(idx) == 0) {
        showNotification("Selected medicine not found. Please refresh.", type = "error"); return()
      }

      current_qty <- meds_df$quantity[idx]   # numeric, guaranteed by clean_medicines_df()

      # This is now a genuine numeric comparison. Previously, the whole data
      # frame was cast to character before this check, so e.g. "9" < "10"
      # evaluated to FALSE as a string comparison — letting OUT transactions
      # silently push stock negative. That bug is fixed by keeping native
      # numeric types throughout.
      if (tx_type == "OUT" && current_qty < qty) {
        showNotification(
          sprintf("Insufficient stock. Available: %g units.", current_qty),
          type = "error", duration = 6)
        return()
      }

      new_qty <- if (tx_type == "IN") current_qty + qty else current_qty - qty
      meds_df$quantity[idx] <- new_qty

      tx_df  <- transactions()
      new_id <- if (nrow(tx_df) > 0) max(tx_df$id, na.rm = TRUE) + 1 else 1

      new_row <- data.frame(
        id           = new_id,
        medicine_id  = med_id,
        type         = tx_type,
        quantity     = qty,
        date         = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
        user_id      = as.numeric(user_session$user_id),
        reference_no = if (nchar(trimws(input$tx_ref)) > 0) trimws(input$tx_ref) else "-",
        notes        = if (nchar(trimws(input$tx_notes)) > 0) trimws(input$tx_notes) else "-",
        stringsAsFactors = FALSE
      )

      # bind_and_clean() casts both sides to character just to bind safely,
      # then re-applies clean_transactions_df() immediately — so the
      # reactiveVal never stays mistyped the way the old code left it.
      updated_tx_df <- bind_and_clean(tx_df, new_row, clean_transactions_df)

      transactions(updated_tx_df)
      write.csv(updated_tx_df, "data/transactions.csv", row.names = FALSE)
      medicines(meds_df)
      write.csv(meds_df, "data/medicines.csv", row.names = FALSE)

      showNotification(
        sprintf("Transaction recorded. Stock %s by %d unit(s). New total: %g.",
                if (tx_type == "IN") "increased" else "decreased",
                qty, new_qty),
        type = "message", duration = 5
      )

      updateSelectInput(session,  "tx_medicine", selected = "")
      updateNumericInput(session, "tx_qty",      value    = 1)
      updateTextInput(session,    "tx_ref",      value    = "")
      updateTextInput(session,    "tx_notes",    value    = "")

      active_tab("dashboard")
    })

    # Reset button — clears the form fields without closing the panel
    observeEvent(input$btn_reset, {
      updateSelectInput(session,  "tx_medicine", selected = "")
      updateNumericInput(session, "tx_qty",      value    = 1)
      updateTextInput(session,    "tx_ref",      value    = "")
      updateTextInput(session,    "tx_notes",    value    = "")
    })

    # Full transaction reactive (with joined medicine name)
    tx_data <- reactive({
      req(user_session$logged_in)
      df <- transactions() %>% filter(user_id == as.numeric(user_session$user_id))
      if (nrow(df) == 0) return(df)

      if ("date" %in% names(df) && !"transaction_date" %in% names(df))
        df <- df %>% rename(transaction_date = date)

      meds <- medicines_data()
      if (nrow(meds) > 0) {
        df <- left_join(df, meds %>% select(id, medicine_name = name, unit),
                        by = c("medicine_id" = "id"))
      } else {
        df$medicine_name <- NA_character_
        df$unit          <- NA_character_
      }
      df$medicine_name[is.na(df$medicine_name)] <- "Unknown"
      df$unit[is.na(df$unit)]                   <- "-"
      df$reference_no[is.na(df$reference_no) | df$reference_no == ""] <- "-"
      df$notes[is.na(df$notes) | df$notes == ""]                       <- "-"
      df
    })

    # Filtered view
    filtered_tx <- reactive({
      df <- tx_data()
      if (is.null(df) || nrow(df) == 0) return(df)

      if (!is.null(input$search) && nchar(trimws(input$search)) > 0)
        df <- df[grepl(tolower(input$search), tolower(df$medicine_name), fixed = TRUE), ]

      if (!is.null(input$filter_type) && input$filter_type != "all")
        df <- df[df$type == input$filter_type, ]

      if (!is.null(input$date_range)) {
        tx_dates <- as.Date(substr(df$transaction_date, 1, 10))
        df <- df[!is.na(tx_dates) &
                   tx_dates >= input$date_range[1] &
                   tx_dates <= input$date_range[2], ]
      }

      df %>% arrange(desc(as.Date(substr(transaction_date, 1, 10))))
    })

    output$tx_table <- DT::renderDataTable({
      df <- filtered_tx()
      if (is.null(df) || nrow(df) == 0)
        return(DT::datatable(data.frame(Message = "No transactions found."),
                             options = list(dom = "t"), rownames = FALSE))

      display_df <- df %>%
        select(Date = transaction_date, Medicine = medicine_name,
               Type = type, Qty = quantity, Unit = unit,
               Reference = reference_no, Notes = notes)

      DT::datatable(
          display_df,
          rownames = FALSE,
          options  = list(pageLength = 15, scrollX = TRUE, dom = "ltp")
        ) %>%
        DT::formatStyle("Type",
          color           = "white",
          fontWeight      = "bold",
          backgroundColor = DT::styleEqual(c("IN", "OUT"), c("#22c55e", "#ef4444"))
        ) %>%
        DT::formatStyle("Qty", fontWeight = "bold")
    })

    # --- CSV Import ---
    observeEvent(input$import_csv, {
      req(input$import_csv)
      if (tools::file_ext(input$import_csv$datapath) != "csv") {
        showNotification("Please upload a CSV file.", type = "error"); return()
      }

      new_data <- tryCatch(
        read.csv(input$import_csv$datapath, stringsAsFactors = FALSE),
        error = function(e) {
          showNotification("Error reading CSV file. Please check the file format.", type = "error"); NULL
        }
      )
      if (is.null(new_data) || nrow(new_data) == 0) {
        showNotification("The uploaded CSV is empty.", type = "warning"); return()
      }

      names(new_data) <- tolower(names(new_data))

      alias_map <- list(
        type          = c("transaction.type", "action"),
        quantity      = c("qty", "amount", "count"),
        medicine_id   = c("med_id", "drug_id", "item_id"),
        medicine_name = c("medicine", "drug", "item", "name"),
        reference_no  = c("ref", "ref_no", "invoice", "bill"),
        notes         = c("remarks", "comment", "description")
      )
      for (tgt in names(alias_map)) {
        found <- intersect(alias_map[[tgt]], names(new_data))
        if (length(found) > 0 && !(tgt %in% names(new_data)))
          new_data[[tgt]] <- new_data[[found[1]]]
      }

      if (!all(c("type", "quantity") %in% names(new_data))) {
        showNotification(
          "CSV must contain at least 'type' and 'quantity' columns.", type = "error")
        return()
      }
      if (!"medicine_id" %in% names(new_data) && !"medicine_name" %in% names(new_data)) {
        showNotification(
          "CSV must identify the medicine via a 'medicine_id' or 'medicine_name' column.",
          type = "error")
        return()
      }

      tx_df   <- transactions()
      meds_df <- medicines()
      max_id  <- if (nrow(tx_df) > 0) max(tx_df$id, na.rm = TRUE) else 0

      success_count <- 0
      skipped_count <- 0
      new_tx_rows   <- list()

      # seq_len(), not 1:nrow() — keeps the loop from running on a 0-row data
      # frame (1:0 would erroneously iterate twice, over indices 1 and 0).
      for (i in seq_len(nrow(new_data))) {
        row <- new_data[i, ]

        # Resolve medicine ID (numeric throughout — no character round-trips)
        m_id <- NA_real_
        if ("medicine_id" %in% names(row) && !is.na(row$medicine_id) && row$medicine_id != "") {
          cand <- suppressWarnings(as.numeric(row$medicine_id))
          if (!is.na(cand) && cand %in% meds_df$id) m_id <- cand
        }
        if (is.na(m_id) && "medicine_name" %in% names(row) && !is.na(row$medicine_name)) {
          hit <- meds_df %>%
            filter(tolower(name) == tolower(row$medicine_name),
                   user_id == as.numeric(user_session$user_id)) %>%
            head(1)
          if (nrow(hit) > 0) m_id <- hit$id[1]
        }
        if (is.na(m_id)) { skipped_count <- skipped_count + 1; next }

        qty <- suppressWarnings(as.integer(row$quantity))
        if (is.na(qty) || qty <= 0) { skipped_count <- skipped_count + 1; next }
        tx_type <- if (toupper(row$type) %in% c("IN", "OUT")) toupper(row$type) else "IN"

        idx         <- which(meds_df$id == m_id)
        current_qty <- meds_df$quantity[idx]

        if (tx_type == "OUT" && current_qty < qty) {
          skipped_count <- skipped_count + 1; next
        }

        new_qty <- if (tx_type == "IN") current_qty + qty else current_qty - qty
        meds_df$quantity[idx] <- new_qty

        new_tx_rows[[length(new_tx_rows) + 1]] <- data.frame(
          id           = max_id + length(new_tx_rows) + 1,
          medicine_id  = m_id,
          type         = tx_type,
          quantity     = qty,
          date         = if ("date" %in% names(row) && !is.na(row$date))
                           as.character(row$date)
                         else format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
          user_id      = as.numeric(user_session$user_id),
          reference_no = if ("reference_no" %in% names(row) && !is.na(row$reference_no)) as.character(row$reference_no) else "CSV-IMPORT",
          notes        = if ("notes" %in% names(row) && !is.na(row$notes)) as.character(row$notes) else "Imported from CSV",
          stringsAsFactors = FALSE
        )
        success_count <- success_count + 1
      }

      if (success_count > 0) {
        medicines(meds_df)
        write.csv(meds_df, "data/medicines.csv", row.names = FALSE)

        new_tx_df     <- bind_rows(new_tx_rows)
        updated_tx_df <- bind_and_clean(tx_df, new_tx_df, clean_transactions_df)
        transactions(updated_tx_df)
        write.csv(updated_tx_df, "data/transactions.csv", row.names = FALSE)

        msg <- paste0("Imported ", success_count, " transaction(s) and updated stock.")
        if (skipped_count > 0) msg <- paste0(msg, " Skipped ", skipped_count, " invalid row(s).")
        showNotification(msg, type = "message", duration = 6)
        active_tab("dashboard")
      } else {
        showNotification(
          "No valid transactions found. Ensure medicine names/IDs match existing records and stock is sufficient for OUT entries.",
          type = "warning")
      }
    })

    output$download_csv <- downloadHandler(
      filename = function() paste0("transactions_", format(Sys.Date(), "%Y%m%d"), ".csv"),
      content  = function(file) write.csv(tx_data(), file, row.names = FALSE)
    )
  })
}
