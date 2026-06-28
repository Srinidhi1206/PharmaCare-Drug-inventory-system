# =============================================================================
# modules/suppliers.R
# Purpose: Supplier management — Add, Edit, Delete supplier records
# =============================================================================

suppliersUI <- function(id) {
  ns <- NS(id)
  tagList(
    div(class = "page-header",
      div(class = "page-header-icon", icon("truck")),
      div(
        h2("Supplier Management", class = "page-title"),
        p("Manage vendor and supplier information", class = "page-subtitle")
      )
    ),

    div(class = "toolbar",
      div(class = "toolbar-left",
        div(class = "search-box",
          icon("magnifying-glass"),
          textInput(ns("search"), NULL, placeholder = "Search suppliers...", width = "280px")
        )
      ),
      div(class = "toolbar-right",
        actionButton(ns("btn_add"), "Add Supplier", icon = icon("plus"), class = "btn-primary-custom"),
        div(style = "display: inline-block; vertical-align: top;",
          fileInput(ns("import_csv"), NULL, accept = ".csv",
                    buttonLabel = "Import CSV", placeholder = "Upload supplier list", width = "250px")
        ),
        downloadButton(ns("download_csv"), "Export CSV", class = "btn-secondary-custom")
      )
    ),

    uiOutput(ns("form_panel")),

    div(class = "table-panel",
      DT::dataTableOutput(ns("suppliers_table"))
    )
  )
}

suppliersServer <- function(id, user_session, suppliers, active_tab) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns

    editing_id <- reactiveVal(NULL)   # numeric ID or NULL
    show_form  <- reactiveVal(FALSE)

    # Trigger form from Dashboard quick actions
    observe({
      req(user_session$logged_in)
      if (isTRUE(user_session$trigger_form) && active_tab() == "suppliers") {
        show_form(TRUE)
        editing_id(NULL)
        user_session$trigger_form <- FALSE
      }
    })

    # suppliers() is guaranteed clean & correctly typed by clean_suppliers_df()
    # (see modules/utils.R) — no per-reactive type coercion needed here.
    suppliers_data <- reactive({
      req(user_session$logged_in)
      suppliers() %>% filter(user_id == as.numeric(user_session$user_id))
    })

    filtered_data <- reactive({
      df <- suppliers_data()
      if (is.null(df) || nrow(df) == 0) return(df)
      if (!is.null(input$search) && nchar(trimws(input$search)) > 0)
        df <- df[grepl(tolower(input$search), tolower(df$name), fixed = TRUE), ]
      df
    })

    observeEvent(input$btn_add, {
      editing_id(NULL)
      show_form(TRUE)
    })

    observeEvent(input$btn_cancel, {
      show_form(FALSE)
      editing_id(NULL)
    })
    observeEvent(input$btn_cancel_footer, {
      show_form(FALSE)
      editing_id(NULL)
    })

    output$form_panel <- renderUI({
      if (!show_form()) return(NULL)

      edit_data <- if (!is.null(editing_id())) {
        suppliers_data() %>% filter(id == editing_id())
      } else NULL

      val <- function(field, default = "") {
        if (!is.null(edit_data) && nrow(edit_data) > 0 && field %in% names(edit_data) &&
            !is.na(edit_data[[field]][1]))
          edit_data[[field]][1]
        else default
      }

      div(class = "form-panel slide-in",
        div(class = "form-panel-header",
          h4(if (is.null(editing_id())) "Add New Supplier" else "Edit Supplier",
             class = "form-title"),
          actionButton(ns("btn_cancel"), "", icon = icon("xmark"), class = "btn-close-form")
        ),
        div(class = "form-body",
          div(class = "form-grid form-grid-3",
            div(class = "form-group",
              tags$label("Company / Supplier Name *"),
              textInput(ns("f_name"), NULL, value = val("name"),
                        placeholder = "e.g. PharmaVista Ltd.")
            ),
            div(class = "form-group",
              tags$label("Contact Person"),
              textInput(ns("f_contact"), NULL, value = val("contact"),
                        placeholder = "e.g. Rajesh Kumar")
            ),
            div(class = "form-group",
              tags$label("Phone"),
              textInput(ns("f_phone"), NULL, value = val("phone"),
                        placeholder = "+91 98765 43210")
            ),
            div(class = "form-group",
              tags$label("Email"),
              textInput(ns("f_email"), NULL, value = val("email"),
                        placeholder = "supplier@example.com")
            ),
            div(class = "form-group form-group-span2",
              tags$label("Address"),
              textInput(ns("f_address"), NULL, value = val("address"),
                        placeholder = "Full address...")
            )
          ),
          div(class = "form-actions",
            actionButton(ns("btn_save"),
              if (is.null(editing_id())) "Add Supplier" else "Update Supplier",
              icon = icon("floppy-disk"), class = "btn-primary-custom"),
            actionButton(ns("btn_cancel_footer"), "Cancel", class = "btn-ghost")
          )
        )
      )
    })

    observeEvent(input$btn_save, {
      name <- trimws(input$f_name)
      if (nchar(name) == 0) {
        showNotification("Supplier name is required.", type = "error"); return()
      }
      email <- trimws(input$f_email)
      if (nchar(email) > 0 && !grepl("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email)) {
        showNotification("Please enter a valid email address.", type = "error"); return()
      }

      df <- suppliers()  # already clean/typed

      if (is.null(editing_id())) {
        new_id  <- if (nrow(df) > 0) max(df$id, na.rm = TRUE) + 1 else 1
        new_row <- data.frame(
          id         = new_id,
          name       = name,
          contact    = trimws(input$f_contact),
          phone      = trimws(input$f_phone),
          email      = email,
          address    = trimws(input$f_address),
          user_id    = as.numeric(user_session$user_id),
          created_at = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
          stringsAsFactors = FALSE
        )
        updated_df <- bind_and_clean(df, new_row, clean_suppliers_df)
        showNotification(paste0("Supplier '", name, "' added!"), type = "message")
      } else {
        idx <- which(df$id == editing_id())
        if (length(idx) == 0) {
          showNotification("That supplier no longer exists (it may have been deleted).", type = "error")
          return()
        }
        df$name[idx]    <- name
        df$contact[idx] <- trimws(input$f_contact)
        df$phone[idx]   <- trimws(input$f_phone)
        df$email[idx]   <- email
        df$address[idx] <- trimws(input$f_address)
        updated_df <- clean_suppliers_df(df)
        showNotification(paste0("Supplier '", name, "' updated!"), type = "message")
      }

      suppliers(updated_df)
      write.csv(updated_df, "data/suppliers.csv", row.names = FALSE)
      show_form(FALSE)
      editing_id(NULL)
      active_tab("suppliers")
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
        name    = c("supplier.name", "vendor", "supplier", "vendor.name"),
        contact = c("contact.person", "person", "representative"),
        phone   = c("phone.number", "mobile", "contact.no"),
        email   = c("email.address", "mail"),
        address = c("location", "addr")
      )
      for (tgt in names(alias_map)) {
        found <- intersect(alias_map[[tgt]], names(new_data))
        if (length(found) > 0 && !(tgt %in% names(new_data)))
          new_data[[tgt]] <- new_data[[found[1]]]
      }

      if (!"name" %in% names(new_data)) {
        showNotification("CSV must contain a 'name' column.", type = "error"); return()
      }
      for (col in c("contact", "phone", "email", "address")) {
        if (!col %in% names(new_data)) new_data[[col]] <- NA_character_
      }

      df     <- suppliers()
      max_id <- if (nrow(df) > 0) max(df$id, na.rm = TRUE) else 0

      new_rows <- new_data %>%
        mutate(
          id         = max_id + row_number(),
          user_id    = as.numeric(user_session$user_id),
          created_at = format(Sys.Date(), "%Y-%m-%d")
        ) %>%
        select(id, name, contact, phone, email, address, user_id, created_at)

      updated_df <- bind_and_clean(df, new_rows, clean_suppliers_df)
      suppliers(updated_df)
      write.csv(updated_df, "data/suppliers.csv", row.names = FALSE)
      showNotification(
        paste0("Successfully imported ", nrow(new_rows), " suppliers!"), type = "message")
      active_tab("suppliers")
    })

    observeEvent(input$edit_supplier, {
      editing_id(as.numeric(input$edit_supplier))
      show_form(TRUE)
    })

    observeEvent(input$delete_supplier, {
      del_id   <- as.numeric(input$delete_supplier)
      df       <- suppliers()
      sup_name <- df$name[df$id == del_id]
      sup_name <- if (length(sup_name) > 0) sup_name[1] else "Unknown"

      updated_df <- df %>% filter(id != del_id)
      suppliers(updated_df)
      write.csv(updated_df, "data/suppliers.csv", row.names = FALSE)
      showNotification(paste0("Supplier '", sup_name, "' removed."), type = "warning")
    })

    output$suppliers_table <- DT::renderDataTable({
      df <- filtered_data()
      if (is.null(df) || nrow(df) == 0)
        return(DT::datatable(
          data.frame(Message = "No suppliers yet. Add one using the button above."),
          options = list(dom = "t"), rownames = FALSE))

      display_df <- df %>%
        mutate(
          Actions = paste0(
            '<div class="action-btns">',
            '<button class="btn-edit" onclick="Shiny.setInputValue(\'',
              ns("edit_supplier"), '\',\'', id, '\',{priority:\'event\'})">',
            '<i class="fa fa-pencil"></i></button>',
            '<button class="btn-delete" onclick="Shiny.setInputValue(\'',
              ns("delete_supplier"), '\',\'', id, '\',{priority:\'event\'})">',
            '<i class="fa fa-trash"></i></button>',
            '</div>'
          )
        ) %>%
        select(ID = id, `Supplier Name` = name, `Contact Person` = contact,
               Phone = phone, Email = email, Address = address,
               `Added On` = created_at, Actions)

      DT::datatable(
        display_df,
        # Only the Actions column should render raw HTML — escaping every
        # other column prevents stored data (name, address, etc.) from being
        # interpreted as HTML/script.
        escape   = 1:(ncol(display_df) - 1),
        rownames = FALSE,
        options  = list(
          pageLength = 12, scrollX = TRUE,
          columnDefs = list(list(targets = 0, visible = FALSE)),
          dom        = "ltp"
        )
      )
    })

    output$download_csv <- downloadHandler(
      filename = function() paste0("suppliers_", format(Sys.Date(), "%Y%m%d"), ".csv"),
      content  = function(file) write.csv(suppliers_data(), file, row.names = FALSE)
    )
  })
}
