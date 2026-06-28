# =============================================================================
# modules/inventory.R
# Purpose: Inventory management — Add, Edit, Delete, View medicines
# =============================================================================

inventoryUI <- function(id) {
  ns <- NS(id)
  tagList(
    div(class = "page-header",
      div(class = "page-header-icon", icon("boxes-stacked")),
      div(
        h2("Inventory Management", class = "page-title"),
        p("Add, edit, and manage your medicine stock", class = "page-subtitle")
      )
    ),

    div(class = "toolbar",
      div(class = "toolbar-left",
        div(class = "search-box",
          icon("magnifying-glass"),
          textInput(ns("search"), NULL, placeholder = "Search medicine name...", width = "280px")
        ),
        selectInput(ns("filter_category"), NULL,
          choices = c("All Categories" = "all",
                      "Analgesic", "Antibiotic", "Antiviral", "Antifungal",
                      "Vitamins", "Cardiac", "Diabetic", "Respiratory", "Other"),
          width = "200px"
        )
      ),
      div(class = "toolbar-right",
        actionButton(ns("btn_add"), "Add Medicine", icon = icon("plus"), class = "btn-primary-custom"),
        div(style = "display: inline-block; vertical-align: top;",
          fileInput(ns("import_csv"), NULL, accept = ".csv",
                    buttonLabel = "Import CSV", placeholder = "Upload medicine list", width = "250px")
        ),
        downloadButton(ns("download_csv"), "Export CSV", class = "btn-secondary-custom")
      )
    ),

    uiOutput(ns("form_panel")),

    div(class = "table-panel",
      DT::dataTableOutput(ns("medicines_table"))
    )
  )
}

inventoryServer <- function(id, user_session, medicines, suppliers, transactions, active_tab) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns

    editing_id <- reactiveVal(NULL)   # numeric ID or NULL
    show_form  <- reactiveVal(FALSE)

    # medicines()/suppliers() are guaranteed clean & correctly typed by
    # clean_medicines_df()/clean_suppliers_df() (see modules/utils.R), so we
    # only need to filter by the current user here — no per-reactive type
    # coercion or "ensure column exists" boilerplate required any more.
    medicines_data <- reactive({
      req(user_session$logged_in)
      medicines() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    suppliers_data <- reactive({
      req(user_session$logged_in)
      suppliers() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    filtered_data <- reactive({
      df <- medicines_data()
      if (is.null(df) || nrow(df) == 0) return(df)

      supps <- suppliers_data()
      if (nrow(supps) > 0) {
        df <- left_join(df, supps %>% select(id, supplier_name = name),
                        by = c("supplier_id" = "id"))
      } else {
        df$supplier_name <- NA_character_
      }
      df$supplier_name[is.na(df$supplier_name)] <- "Unknown"

      if (!is.null(input$search) && nchar(trimws(input$search)) > 0)
        df <- df[grepl(tolower(input$search), tolower(df$name), fixed = TRUE), ]

      if (!is.null(input$filter_category) && input$filter_category != "all")
        df <- df[df$category == input$filter_category, ]

      df
    })

    # Trigger form from Dashboard quick actions
    observe({
      req(user_session$logged_in)
      if (isTRUE(user_session$trigger_form) && active_tab() == "inventory") {
        show_form(TRUE)
        editing_id(NULL)
        user_session$trigger_form <- FALSE
      }
    })

    observeEvent(input$btn_add, {
      editing_id(NULL)
      show_form(TRUE)
    })

    # Both cancel buttons share this observer
    observeEvent(input$btn_cancel_form, {
      show_form(FALSE)
      editing_id(NULL)
    })
    observeEvent(input$btn_cancel_form_footer, {
      show_form(FALSE)
      editing_id(NULL)
    })

    output$form_panel <- renderUI({
      if (!show_form()) return(NULL)

      supps      <- suppliers_data()
      sup_choices <- if (nrow(supps) > 0) setNames(supps$id, supps$name) else c("No suppliers" = "")

      edit_data <- if (!is.null(editing_id())) {
        medicines_data() %>% filter(id == editing_id())
      } else NULL

      val <- function(field, default = "") {
        if (!is.null(edit_data) && nrow(edit_data) > 0 && field %in% names(edit_data) &&
            !is.na(edit_data[[field]][1]))
          edit_data[[field]][1]
        else default
      }

      div(class = "form-panel slide-in",
        div(class = "form-panel-header",
          h4(if (is.null(editing_id())) "Add New Medicine" else "Edit Medicine",
             class = "form-title"),
          actionButton(ns("btn_cancel_form"), "", icon = icon("xmark"), class = "btn-close-form")
        ),
        div(class = "form-body",
          div(class = "form-grid",
            div(class = "form-group",
              tags$label("Medicine Name *"),
              textInput(ns("f_name"), NULL, value = val("name"), placeholder = "e.g. Paracetamol 500mg")
            ),
            div(class = "form-group",
              tags$label("Category"),
              selectInput(ns("f_category"), NULL,
                choices  = c("Analgesic","Antibiotic","Antiviral","Antifungal",
                             "Vitamins","Cardiac","Diabetic","Respiratory","Other"),
                selected = val("category", "Analgesic"))
            ),
            div(class = "form-group",
              tags$label("Quantity *"),
              numericInput(ns("f_quantity"), NULL,
                           value = as.integer(val("quantity", 0)), min = 0, step = 1)
            ),
            div(class = "form-group",
              tags$label("Unit"),
              selectInput(ns("f_unit"), NULL,
                choices  = c("tablets","capsules","ml","mg","vials","strips","bottles","packs"),
                selected = val("unit", "tablets"))
            ),
            div(class = "form-group",
              tags$label("Unit Price (Rs.)"),
              numericInput(ns("f_price"), NULL,
                           value = as.numeric(val("unit_price", 0)), min = 0, step = 0.5)
            ),
            div(class = "form-group",
              tags$label("Reorder Level"),
              numericInput(ns("f_reorder"), NULL,
                           value = as.integer(val("reorder_level", 10)), min = 0)
            ),
            div(class = "form-group",
              tags$label("Expiry Date"),
              textInput(ns("f_expiry"), NULL, value = val("expiry_date"),
                        placeholder = "YYYY-MM-DD")
            ),
            div(class = "form-group",
              tags$label("Supplier"),
              selectInput(ns("f_supplier"), NULL,
                choices  = c("Select Supplier" = "", sup_choices),
                selected = val("supplier_id", ""))
            ),
            div(class = "form-group",
              tags$label("Batch Number"),
              textInput(ns("f_batch"), NULL, value = val("batch_no"),
                        placeholder = "e.g. B2024-001")
            ),
            div(class = "form-group",
              tags$label("Storage Location"),
              textInput(ns("f_location"), NULL, value = val("location"),
                        placeholder = "e.g. Shelf A-3")
            )
          ),
          div(class = "form-actions",
            actionButton(ns("btn_save"),
              if (is.null(editing_id())) "Add Medicine" else "Update Medicine",
              icon = icon("floppy-disk"), class = "btn-primary-custom"),
            actionButton(ns("btn_cancel_form_footer"), "Cancel", class = "btn-ghost")
          )
        )
      )
    })

    # --- Save medicine ---
    observeEvent(input$btn_save, {
      name <- trimws(input$f_name)
      if (nchar(name) == 0) {
        showNotification("Medicine name is required.", type = "error"); return()
      }
      qty <- input$f_quantity
      if (is.null(qty) || is.na(qty) || qty < 0) {
        showNotification("Please enter a valid quantity (0 or more).", type = "error"); return()
      }
      price <- input$f_price
      if (is.null(price) || is.na(price) || price < 0) {
        showNotification("Please enter a valid unit price (0 or more).", type = "error"); return()
      }
      reorder <- input$f_reorder
      if (is.null(reorder) || is.na(reorder) || reorder < 0) {
        showNotification("Please enter a valid reorder level (0 or more).", type = "error"); return()
      }
      expiry_val <- trimws(input$f_expiry)
      if (nchar(expiry_val) > 0 && is.na(as.Date(expiry_val, format = "%Y-%m-%d"))) {
        showNotification("Expiry date must be in YYYY-MM-DD format.", type = "error"); return()
      }

      supplier_id <- if (is.null(input$f_supplier) || input$f_supplier == "")
        NA_real_ else as.numeric(input$f_supplier)

      df <- medicines()  # already clean/typed (see modules/utils.R)

      if (is.null(editing_id())) {
        new_id  <- if (nrow(df) > 0) max(df$id, na.rm = TRUE) + 1 else 1
        new_row <- data.frame(
          id            = new_id,
          name          = name,
          quantity      = qty,
          expiry_date   = if (nchar(expiry_val) > 0) expiry_val else NA_character_,
          supplier_id   = supplier_id,
          user_id       = as.numeric(user_session$user_id),
          category      = input$f_category,
          unit          = input$f_unit,
          unit_price    = price,
          reorder_level = reorder,
          batch_no      = trimws(input$f_batch),
          location      = trimws(input$f_location),
          stringsAsFactors = FALSE
        )
        updated_df <- bind_and_clean(df, new_row, clean_medicines_df)
        showNotification(paste0("Medicine '", name, "' added successfully!"), type = "message")
      } else {
        idx <- which(df$id == editing_id())
        if (length(idx) == 0) {
          showNotification("That medicine no longer exists (it may have been deleted).", type = "error")
          return()
        }
        df$name[idx]          <- name
        df$category[idx]      <- input$f_category
        df$quantity[idx]      <- qty
        df$unit[idx]          <- input$f_unit
        df$unit_price[idx]    <- price
        df$reorder_level[idx] <- reorder
        df$expiry_date[idx]   <- if (nchar(expiry_val) > 0) expiry_val else NA_character_
        df$supplier_id[idx]   <- supplier_id
        df$batch_no[idx]      <- trimws(input$f_batch)
        df$location[idx]      <- trimws(input$f_location)
        updated_df <- clean_medicines_df(df)
        showNotification(paste0("Medicine '", name, "' updated successfully!"), type = "message")
      }

      medicines(updated_df)
      write.csv(updated_df, "data/medicines.csv", row.names = FALSE)
      show_form(FALSE)
      editing_id(NULL)
      # Stay on inventory page so user sees the result immediately
      active_tab("inventory")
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

      # Alias mapping
      alias_map <- list(
        name          = c("medicine.name", "drug.name", "medicine", "drug"),
        category      = c("type", "med.category", "cat"),
        quantity      = c("stock", "qty", "amount"),
        unit          = c("measure", "packaging"),
        unit_price    = c("price", "cost", "unit.price", "rate"),
        reorder_level = c("min.stock", "reorder", "alert.level"),
        batch_no      = c("batch", "batch.id", "lot"),
        location      = c("shelf", "rack", "store"),
        expiry_date   = c("expiry", "expiry.date", "exp")
      )
      for (tgt in names(alias_map)) {
        found <- intersect(alias_map[[tgt]], names(new_data))
        if (length(found) > 0 && !(tgt %in% names(new_data)))
          new_data[[tgt]] <- new_data[[found[1]]]
      }

      # Require at minimum name and quantity
      if (!all(c("name", "quantity") %in% names(new_data))) {
        showNotification(
          "CSV must contain at least 'name' and 'quantity' columns.", type = "error")
        return()
      }

      df     <- medicines()
      max_id <- if (nrow(df) > 0) max(df$id, na.rm = TRUE) else 0

      new_rows <- new_data %>%
        mutate(
          id      = max_id + row_number(),
          user_id = as.numeric(user_session$user_id)
        )

      updated_df <- bind_and_clean(df, new_rows, clean_medicines_df)
      medicines(updated_df)
      write.csv(updated_df, "data/medicines.csv", row.names = FALSE)
      showNotification(
        paste0("Successfully imported ", nrow(new_rows), " medicines!"), type = "message")
      active_tab("inventory")
    })

    # --- Edit button (from table) ---
    observeEvent(input$edit_row, {
      editing_id(as.numeric(input$edit_row))
      show_form(TRUE)
    })

    # --- Delete button (from table) ---
    observeEvent(input$delete_row, {
      del_id <- as.numeric(input$delete_row)
      df     <- medicines()
      med_name <- df$name[df$id == del_id]
      med_name <- if (length(med_name) > 0) med_name[1] else "Unknown"

      # Remove related transactions (cascade delete)
      tx_df <- transactions()
      if (nrow(tx_df) > 0) {
        tx_df <- tx_df %>% filter(medicine_id != del_id)
        transactions(tx_df)
        write.csv(tx_df, "data/transactions.csv", row.names = FALSE)
      }

      updated_df <- df %>% filter(id != del_id)
      medicines(updated_df)
      write.csv(updated_df, "data/medicines.csv", row.names = FALSE)
      showNotification(paste0("Medicine '", med_name, "' deleted."), type = "warning")
    })

    # --- Main table ---
    output$medicines_table <- DT::renderDataTable({
      df <- filtered_data()
      if (is.null(df) || nrow(df) == 0)
        return(DT::datatable(
          data.frame(Message = "No medicines found. Add one using the button above."),
          options = list(dom = "t"), rownames = FALSE))

      display_df <- df %>%
        mutate(
          Status = case_when(
            quantity <= reorder_level                                              ~ "Low Stock",
            !is.na(expiry_date) & as.Date(expiry_date) < Sys.Date()                ~ "Expired",
            !is.na(expiry_date) & as.Date(expiry_date) <= Sys.Date() + 30          ~ "Expiring Soon",
            TRUE                                                                   ~ "OK"
          ),
          Actions = paste0(
            '<div class="action-btns">',
            '<button class="btn-edit" onclick="Shiny.setInputValue(\'',
              ns("edit_row"), '\',\'', id, '\',{priority:\'event\'})">',
            '<i class="fa fa-pencil"></i></button>',
            '<button class="btn-delete" onclick="Shiny.setInputValue(\'',
              ns("delete_row"), '\',\'', id, '\',{priority:\'event\'})">',
            '<i class="fa fa-trash"></i></button>',
            '</div>'
          )
        ) %>%
        select(ID = id, Name = name, Category = category,
               Qty = quantity, Unit = unit,
               `Price (Rs.)` = unit_price, Reorder = reorder_level,
               Expiry = expiry_date, Batch = batch_no,
               Supplier = supplier_name, Location = location,
               Status, Actions)

      DT::datatable(
        display_df,
        # Escape every column EXCEPT "Actions" (last column) — only the
        # Actions column intentionally contains raw HTML for the inline
        # edit/delete buttons. Previously the whole table used
        # escape = FALSE, which would have rendered any HTML/script
        # characters typed into a medicine name, batch number, etc.
        escape   = 1:(ncol(display_df) - 1),
        rownames = FALSE,
        options  = list(
          pageLength  = 12, scrollX = TRUE,
          columnDefs  = list(list(targets = 0, visible = FALSE)),
          dom         = "ltp"
        )
      ) %>%
        DT::formatStyle("Status",
          color           = "white",
          fontWeight      = "bold",
          backgroundColor = DT::styleEqual(
            c("OK", "Low Stock", "Expiring Soon", "Expired"),
            c("#22c55e", "#f97316", "#eab308", "#ef4444")
          )
        ) %>%
        DT::formatStyle("Qty", fontWeight = "bold")
    })

    # --- Export ---
    output$download_csv <- downloadHandler(
      filename = function() paste0("inventory_", format(Sys.Date(), "%Y%m%d"), ".csv"),
      content  = function(file) write.csv(medicines_data(), file, row.names = FALSE)
    )
  })
}
