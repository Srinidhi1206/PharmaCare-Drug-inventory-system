# =============================================================================
# modules/utils.R
# Purpose: Shared data-cleaning / type-safety helpers used by every module.
#
# WHY THIS FILE EXISTS (bug context):
# The app previously loaded medicines/suppliers/transactions as 100% character
# data frames (to make bind_rows() safe when importing CSVs), but nothing ever
# converted columns back to numeric afterwards. That left numeric columns
# (quantity, reorder_level, unit_price) as TEXT for the rest of the session,
# which silently breaks comparisons like `quantity <= reorder_level` because
# "9" <= "10" is FALSE under string comparison. That bug caused real failures:
#   - alerts.R's low-stock detector under/over-reported low stock items.
#   - transactions.R's "insufficient stock" guard let OUT transactions push
#     stock negative (e.g. stock "9", requesting OUT "10" was NOT blocked).
# The fix: every read from CSV and every write back to the reactiveVal goes
# through one of the clean_*_df() functions below, which guarantees correct
# column types everywhere, every time. No module needs to re-cast manually.
# =============================================================================

#' Coerce to numeric, replacing NA/failed parses with a default value
safe_numeric <- function(x, default = 0) {
  out <- suppressWarnings(as.numeric(x))
  out[is.na(out)] <- default
  out
}

#' Coerce to character, replacing NA / literal "NA" with a default
safe_character <- function(x, default = NA_character_) {
  out <- as.character(x)
  out[is.na(out) | out == "NA"] <- default
  out
}

#' Guarantee correct column types + sane defaults for the medicines table
clean_medicines_df <- function(df) {
  empty <- data.frame(
    id = numeric(0), name = character(0), quantity = numeric(0),
    expiry_date = character(0), supplier_id = numeric(0), user_id = numeric(0),
    category = character(0), unit = character(0), unit_price = numeric(0),
    reorder_level = numeric(0), batch_no = character(0), location = character(0),
    stringsAsFactors = FALSE
  )
  if (is.null(df) || nrow(df) == 0) return(empty)

  df$id            <- safe_numeric(df$id)
  df$name          <- safe_character(df$name, "Unnamed")
  df$quantity      <- safe_numeric(df$quantity, 0)
  df$expiry_date   <- safe_character(df$expiry_date, NA_character_)
  df$supplier_id   <- safe_numeric(df$supplier_id, NA)
  df$user_id       <- safe_numeric(df$user_id, NA)
  df$category      <- safe_character(df$category, "Other")
  df$category[df$category == ""]      <- "Other"
  df$unit          <- safe_character(df$unit, "tablets")
  df$unit[df$unit == ""]              <- "tablets"
  df$unit_price    <- safe_numeric(df$unit_price, 0)
  df$reorder_level <- safe_numeric(df$reorder_level, 10)
  df$batch_no      <- safe_character(df$batch_no, NA_character_)
  df$location      <- safe_character(df$location, NA_character_)
  df
}

#' Guarantee correct column types for the suppliers table
clean_suppliers_df <- function(df) {
  empty <- data.frame(
    id = numeric(0), name = character(0), contact = character(0),
    user_id = numeric(0), phone = character(0), email = character(0),
    address = character(0), created_at = character(0),
    stringsAsFactors = FALSE
  )
  if (is.null(df) || nrow(df) == 0) return(empty)

  df$id         <- safe_numeric(df$id)
  df$name       <- safe_character(df$name, "Unnamed Supplier")
  df$contact    <- safe_character(df$contact, NA_character_)
  df$user_id    <- safe_numeric(df$user_id, NA)
  df$phone      <- safe_character(df$phone, NA_character_)
  df$email      <- safe_character(df$email, NA_character_)
  df$address    <- safe_character(df$address, NA_character_)
  df$created_at <- safe_character(df$created_at, NA_character_)
  df
}

#' Guarantee correct column types for the transactions ledger
clean_transactions_df <- function(df) {
  empty <- data.frame(
    id = numeric(0), medicine_id = numeric(0), type = character(0),
    quantity = numeric(0), date = character(0), user_id = numeric(0),
    reference_no = character(0), notes = character(0),
    stringsAsFactors = FALSE
  )
  if (is.null(df) || nrow(df) == 0) return(empty)

  df$id           <- safe_numeric(df$id)
  df$medicine_id  <- safe_numeric(df$medicine_id)
  df$type         <- toupper(safe_character(df$type, "IN"))
  df$type[!df$type %in% c("IN", "OUT")] <- "IN"
  df$quantity     <- safe_numeric(df$quantity, 0)
  df$date         <- safe_character(df$date, format(Sys.time(), "%Y-%m-%d %H:%M:%S"))
  df$user_id      <- safe_numeric(df$user_id, NA)
  if (!"reference_no" %in% names(df)) df$reference_no <- "-"
  if (!"notes"        %in% names(df)) df$notes        <- "-"
  df$reference_no <- safe_character(df$reference_no, "-")
  df$notes        <- safe_character(df$notes, "-")
  df
}

#' Guarantee correct column types for the users table
clean_users_df <- function(df) {
  if (is.null(df) || nrow(df) == 0) return(df)
  df$id            <- safe_numeric(df$id)
  df$hospital_name <- safe_character(df$hospital_name, "")
  df$location      <- safe_character(df$location, "")
  df$username      <- safe_character(df$username, "")
  df$password      <- safe_character(df$password, "")
  df$role          <- safe_character(df$role, "pharmacy")
  df
}

#' Hash a password with SHA-256 (one-way; used so plaintext is never stored)
hash_password <- function(pw) {
  digest::digest(pw, algo = "sha256")
}

#' TRUE if a string already looks like a sha256 hash (64 hex chars)
is_hashed <- function(pw) {
  !is.na(pw) & grepl("^[a-f0-9]{64}$", pw)
}

#' Bind a single new row (or imported rows) onto an existing data frame
#' safely, regardless of column-class mismatches, then re-clean the result.
#' This keeps the "cast to character before bind_rows" safety trick (needed
#' because dplyr errors on column type mismatches) while guaranteeing the
#' final reactiveVal is always properly typed.
bind_and_clean <- function(existing_df, new_rows_df, cleaner) {
  existing_char <- existing_df %>% mutate(across(everything(), as.character))
  new_char      <- new_rows_df %>% mutate(across(everything(), as.character))
  combined      <- dplyr::bind_rows(existing_char, new_char)
  cleaner(combined)
}
