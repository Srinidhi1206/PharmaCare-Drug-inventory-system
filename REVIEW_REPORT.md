# PharmaCare Code Review & Production-Readiness Report

Full review of the R Shiny Drug Inventory & Supply Chain Management System. Every file was read in full, and `app.R`, `server.R`, `ui.R`, all five `modules/*.R` files, plus repo hygiene files were reviewed and updated. A new `modules/utils.R` was added as a shared type-safety layer used by every other module.

## 1. Bugs Found

1. **Critical — string comparison on numeric columns.** Every dataset was loaded and frequently re-cast to 100% character (`mutate(across(everything(), as.character))`) and never reliably converted back. This broke `<`/`<=` comparisons, since R compares character vectors lexicographically (e.g. `"9" <= "10"` is `FALSE`). Two concrete failures traced to this root cause:
   - `alerts.R`'s low-stock detector (`quantity <= reorder_level`) misclassified items whenever the comparison fell on character data.
   - `transactions.R`'s insufficient-stock guard (`current_qty < qty`) failed to block OUT transactions that exceeded available stock, allowing inventory to go negative.
2. **Critical — permanent type corruption after every transaction.** `transactions.R`'s submit and CSV-import handlers cast the entire `medicines` data frame to character before writing it back to the `reactiveVal`, permanently leaving `quantity`/`reorder_level` as text for the rest of the session (until app restart) — compounding bug #1 on every subsequent transaction.
3. **Security — unescaped HTML in data tables.** `inventory.R` and `suppliers.R` rendered their `DT::datatable()` with `escape = FALSE`, which renders *every* column as raw HTML, not just the intentional "Actions" button column. Any medicine name, address, or batch number containing `<`/`>` characters could inject arbitrary HTML/script into the table.
4. **Security — plaintext password storage.** `data/users.csv` stored every password (including seeded demo accounts) in plaintext, and login compared plaintext directly.
5. **Half-implemented feature — Enter key on login/register forms.** `server.R` had a dead `observeEvent(input$login_enter, ...)` handler with nothing in the UI ever wired to trigger it; pressing Enter in the login form did nothing.
6. **Stale error messages.** Switching between the login and register panels did not clear the other panel's previous error message, so a user who failed to register and then switched to login (or vice versa) would briefly see a leftover error.
7. **CSV import — silent no-op on empty file.** Several modules' CSV import handlers returned silently if the uploaded file parsed to 0 rows, giving the user no feedback that nothing happened.
8. **CSV import loop hardening.** `for (i in 1:nrow(new_data))` is unsafe for a 0-row data frame (`1:0` iterates over `c(1, 0)`); switched to `seq_len()` everywhere.
9. **Missing input validation.** `inventory.R`'s save handler did not validate unit price or reorder level (only quantity and expiry date format were checked). `suppliers.R` had no email format validation.
10. **Reactivity inefficiency.** `output$app_body` depended directly on `alert_counts()`, meaning the *entire* sidebar + main layout re-rendered on every single inventory/transaction change, not just the small alert badge.
11. **Duplicate/redundant defensive code.** Nearly every reactive in `inventory.R`, `suppliers.R`, `transactions.R`, `alerts.R`, and `dashboard.R` re-implemented its own "does this column exist, cast it to numeric" boilerplate on every call, because there was no single source of truth for column types.
12. **Repo hygiene.** No `.gitignore` (would have committed `.Rproj.user/`, `.Rhistory`, `.RData`), no `README.md`, a hardcoded personal Windows path (`c:/Users/akken/...`) in `RUN_APP.bat`'s fallback message, and a leftover one-off dev migration script (`fix.R`) sitting in the project root with no explanation.
13. **Unused dead file.** `db/database.sqlite` exists in the project but is never referenced by any R code — apparent leftover from an earlier approach that was abandoned in favor of CSV storage.

## 2. Bugs Fixed

- Added `modules/utils.R` with `clean_medicines_df()`, `clean_suppliers_df()`, `clean_transactions_df()`, `clean_users_df()` — every dataset is passed through the matching function immediately after every CSV read and every write-back, permanently guaranteeing numeric columns stay numeric and text columns stay character. This is the single fix that resolves bugs #1 and #2 for all four datasets at once, rather than patching each comparison site individually.
- Added `bind_and_clean()` helper: still casts both sides to character before `bind_rows()` (needed because `dplyr` errors on column type mismatches when importing arbitrary CSVs), but immediately re-applies the relevant `clean_*_df()` to the combined result — so the reactiveVal is never left mistyped afterward, unlike the old code.
- `transactions.R` rewritten: stock-sufficiency check and all quantity math now operate on native numeric types from end to end; CSV import does the same.
- `inventory.R` and `suppliers.R`: `escape = FALSE` changed to `escape = 1:(ncol(display_df) - 1)` — only the Actions column renders raw HTML.
- Added the `digest` package; `server.R` login now hashes with SHA-256 and transparently migrates any legacy plaintext password to a hash on first successful login (no demo accounts are broken).
- `ui.R`: added jQuery event-delegation script so Enter submits the login/register forms (works even though those forms are rendered dynamically via `renderUI`), and removed the now-redundant dead server-side handler.
- `server.R`: switching between login/register panels now clears the other panel's error message first.
- All CSV import handlers now show an explicit "CSV is empty" warning instead of silently doing nothing, and report a count of skipped/invalid rows.
- All `for (i in 1:nrow(...))` import loops changed to `seq_len(nrow(...))`.
- `inventory.R`: added validation for unit price (≥ 0) and reorder level (≥ 0). `suppliers.R`: added email format validation.
- `server.R`: the sidebar alert badge is now its own `uiOutput("alerts_nav_badge")`, decoupled from `output$app_body` — editing/adding/deleting a medicine no longer re-renders the entire sidebar and layout.
- Removed the duplicated column-existence/type-coercion boilerplate from every module's data reactives (`medicines_data()`, `suppliers_data()`, `base_meds()`, `user_meds()`, etc.) — they now rely on the type invariant from `modules/utils.R`.
- Added a `.gitignore`, a `README.md`, genericized the hardcoded path in `RUN_APP.bat`, and replaced `fix.R`'s contents with a deprecation note explaining it's historical and not part of the running app.

## 3. Incomplete Features Completed

- **Enter-to-submit on login/register** — previously orphaned server-side handler with no UI trigger; now fully wired via client-side JS.
- **Reset button on the transaction form** — the `observeEvent(input$btn_reset, ...)` pattern is now backed by a real "Reset" button in `transactionsUI`, clearing the form fields without closing the panel.

## 4. Improvements Made

### Performance
- Alert badge decoupled from the main app-body render (see bug #10/fix above) — the single biggest reactivity win, since `app_body` was previously one of the most expensive outputs and recomputed on every inventory/transaction change.
- Removed duplicate per-call type coercion across five modules in favor of one centralized invariant.

### UI/UX
- Meaningful, specific error/warning notifications for empty CSVs, invalid emails, invalid prices/reorder levels, and insufficient stock (with the actual available quantity shown).
- Stale error messages no longer persist across the login/register switch.
- Enter key now works on auth forms, matching normal user expectations.

### Code Quality
- One shared type-safety layer (`modules/utils.R`) instead of five copies of similar-but-subtly-different defensive code.
- `bind_and_clean()` removes duplicated "cast to character, bind, hope it's fine" patterns previously repeated in every add/import handler.
- Consistent `as.numeric(user_session$user_id)` filtering style across all modules (previously a mix of `as.character(...)` and `!!as.integer(...)`).

### Security
- Passwords hashed (SHA-256) with transparent legacy migration.
- DT tables no longer render arbitrary user input as HTML.

## 5. Remaining Recommendations

1. **Run and click through the app locally before pushing to GitHub.** I was unable to execute `Rscript` in this session (sandbox VM was unavailable), so all fixes were verified by careful manual code reading, not by actually running the app. Please do a full click-through (login, add/edit/delete in each module, a transaction that would overdraw stock, a CSV import) before treating this as final.
2. **Re-save `data/users.csv` after testing logins**, or run a small one-time script to hash every password up front — right now the file on disk stays plaintext for any account until that account's first post-fix login.
3. **Delete `db/database.sqlite`** — it isn't referenced anywhere in the code and appears to be leftover from an earlier, abandoned approach. It's listed in the new `.gitignore` under `db/` so it won't be committed, but consider removing it from the folder entirely.
4. **Consider moving to bcrypt/scrypt** for password hashing in a real (non-portfolio) deployment — SHA-256 is a major improvement over plaintext but isn't a dedicated password-hashing algorithm (no built-in salt/work-factor).
5. **Consider an `renv` lockfile** if you want this to be fully reproducible for anyone who clones the repo.
6. **Multi-user concurrency**: all writes go straight to CSV with no locking. Fine for a portfolio demo; would need a real database (SQLite/Postgres) for concurrent multi-user production use.
7. Seeded demo data (`data/users.csv`, etc.) is all fictional placeholder data — safe to keep public on GitHub.

## Files Changed

- `modules/utils.R` — new
- `app.R`, `ui.R`, `server.R`
- `modules/inventory.R`, `modules/suppliers.R`, `modules/transactions.R`, `modules/alerts.R`, `modules/dashboard.R`
- `RUN_APP.bat`, `fix.R`
- `.gitignore`, `README.md` — new
