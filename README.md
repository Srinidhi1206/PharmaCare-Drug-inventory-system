<div align="center">

# 💊 PharmaCare

### Drug Inventory & Supply Chain Analytics

**An R Shiny web application for managing pharmaceutical inventory, supplier records, stock transactions, and inventory analytics.**

[![R](https://img.shields.io/badge/R-4.1%2B-276DC3?style=flat-square&logo=r&logoColor=white)](https://www.r-project.org/)
[![Shiny](https://img.shields.io/badge/Shiny-1.13-4C9BE8?style=flat-square)](https://shiny.posit.co/)
[![Plotly](https://img.shields.io/badge/Plotly-4.12-3F4F75?style=flat-square)](https://plotly.com/r/)
[![License: MIT](https://img.shields.io/badge/License-MIT-22c55e?style=flat-square)](LICENSE)

</div>

---

## 📋 Table of Contents

- [Overview](#-overview)
- [Features](#-features)
- [Analytics Module](#-analytics-module)
- [Tech Stack](#-tech-stack)
- [Architecture](#-project-architecture)
- [Installation](#-installation)
- [Usage](#-usage-guide)
- [Screenshots](#-screenshots)
- [Data Schema](#-data-schema)
- [Security](#-security)
- [Future Enhancements](#-future-enhancements)
- [Learning Outcomes](#-learning-outcomes)
- [Resume Highlights](#-resume-highlights)
- [Author](#-author)
- [License](#-license)

---

## 🔍 Overview

PharmaCare is an R Shiny portfolio application for pharmaceutical inventory management. It provides a browser-based interface for tracking medicine stock, managing supplier information, recording stock movements, and monitoring expiry and reorder alerts — backed by CSV file storage and a custom Shiny module architecture.

The project was built to demonstrate full-stack R Shiny development skills including reactive application design, multi-module architecture, data analytics with Plotly, and applied security practices (password hashing, XSS prevention, input validation).

### Problem Context

Common inventory management challenges the application addresses:

- Identifying medicines that are below their reorder level before a stockout occurs
- Tracking medicines approaching or past their expiry date
- Maintaining a record of stock IN (purchases) and stock OUT (dispensing) movements
- Preventing stock from going negative when recording OUT transactions
- Providing a per-user view of inventory, supplier, and transaction data

### Who It Is For

| Audience | Purpose |
|---|---|
| 🏥 **Pharmacists / Pharmacy Staff** | Track stock, record transactions, monitor alerts |
| 📦 **Inventory Managers** | Review stock value, reorder candidates, supplier links |
| 📊 **Data Science Students** | Reference implementation of a multi-module Shiny analytics app |
| 💻 **R / Shiny Developers** | Study module pattern, reactive data flow, CSV persistence |

> **Deployment note:** This application runs locally using R and RStudio. It uses CSV file storage and is designed for single-user or small-team use within a single R session. It is not configured for multi-user concurrent access or cloud deployment out of the box.

---

## ✨ Features

### 🔐 User Authentication

- Registration and login with **SHA-256 password hashing** via the `digest` package
- **On-login password upgrade** — accounts seeded with plaintext passwords are transparently migrated to hashed passwords on first successful login; no manual intervention required
- **Per-user data isolation** — every user's medicines, suppliers, and transactions are filtered by `user_id`; users cannot see each other's records
- Session logout clears all session state

### 📊 Dashboard

- **Six KPI cards** — Total Medicines, Active Suppliers, Low Stock Count, Expiring Within 30 Days, Total Transactions, Total Stock Value (Rs.)
- **Low Stock table** — lists every medicine at or below its configured reorder level
- **Expiring Soon table** — color-coded by days remaining (red ≤ 7, orange ≤ 15, yellow ≤ 30)
- **Recent Transactions panel** — the 10 most recent stock movements with medicine name, type, and reference number
- **Quick Action buttons** — navigate directly to Add Medicine, Add Supplier, New Transaction, or Bulk Import from the dashboard
- The sidebar Alerts badge recalculates reactively as stock changes, without re-rendering the full layout

### 📦 Inventory Management

- Full **CRUD** for medicine records: Create, Read, Update, Delete
- Medicine fields: Name, Category, Quantity, Unit, Unit Price (Rs.), Reorder Level, Expiry Date, Supplier, Batch Number, Storage Location
- **Inline status column** per row: `OK` / `Low Stock` / `Expiring Soon` / `Expired`, calculated live from current data
- **Category filter**: Analgesic, Antibiotic, Antiviral, Antifungal, Vitamins, Cardiac, Diabetic, Respiratory, Other
- **Case-insensitive name search** using literal (ReDoS-safe) string matching
- **Bulk CSV import** with column-alias mapping — accepts common alternate headers (`qty`, `price`, `drug_name`, `expiry`, etc.)
- **CSV export** of the current user's inventory
- **Cascade delete** — removing a medicine also removes its associated transaction records
- **XSS protection** — all user-supplied content is HTML-escaped in the data table; only the Actions column renders raw HTML

### 🚚 Supplier Management

- Full **CRUD** for supplier records: Company Name, Contact Person, Phone, Email, Address
- **Email format validation** on save (regex-checked server-side)
- Supplier names are joined and displayed in Inventory, Alerts, and Analytics tables
- Bulk CSV import and export
- Case-insensitive name search

### 💸 Transaction Ledger

- Record **Stock IN** (purchases, restocking) and **Stock OUT** (dispensing, usage)
- **Overdraw prevention** — OUT transactions are rejected if the requested quantity exceeds current stock; error message shows available units
- Inventory quantity is updated immediately after each transaction is saved
- Transaction fields: Medicine, Type, Quantity, Reference Number (invoice/PO/prescription number), Notes
- **Live stock preview** in the form — shows current quantity, reorder level, expiry date, and a low-stock color indicator before submission
- Filters: date range picker, transaction type (IN / OUT / All), medicine name search — all applied simultaneously
- **Reset button** clears form fields without closing the panel
- CSV import supporting medicine lookup by ID or by name
- CSV export of the full transaction ledger

### 🔔 Alerts & Notifications

- **Expired Medicines** — medicines past their expiry date
- **Expiring Soon** — configurable via a slider (7 – 90 days); updates the table and title reactively
- **Low Stock Medicines** — medicines at or below reorder level, with a Deficit column showing units short
- **Download Alert Report** — exports a single CSV combining all three alert categories, each row tagged with an `alert_type` column

### 📥 Import / Export

- Medicines, Suppliers, and Transactions each have independent bulk CSV import and export
- The importer maps common alternative column names to the expected schema
- Missing optional columns are filled with safe defaults; only required columns are enforced
- The transaction importer resolves medicines by ID or name and skips invalid rows, reporting a count of rows skipped

### 🔎 Search & Filters

- Case-insensitive, literal-match search on all three list pages
- Category filter on Inventory
- Type filter (IN / OUT / All) on Transactions
- Date range filter on Transactions
- All active filters compose — they apply together, not independently

---

## 📉 Analytics Module

The Analytics page summarises inventory and transaction data across four components.

### KPI Cards

| Metric | Calculation |
|---|---|
| **Total Stock Value** | `SUM(quantity × unit_price)` across the user's medicines |
| **Avg Daily IN** | Total IN quantity over the past 30 days ÷ 30 |
| **Avg Daily OUT** | Total OUT quantity over the past 30 days ÷ 30 |
| **Reorder Candidates** | Count of medicines where `quantity ≤ reorder_level` |

### Interactive Charts (Plotly)

**Monthly Transaction Volume** — grouped bar chart of total IN and OUT units per calendar month, based on recorded transaction dates.

**Stock by Category** — donut chart showing the proportion of total stock value (`quantity × unit_price`) by therapeutic category.

**Top 10 Medicines by Stock Value** — horizontal bar chart of the 10 medicines with the highest `quantity × unit_price`, sorted descending.

### Data Tables

**Supplier Performance** — one row per supplier showing: medicines linked, total units in stock, total stock value, and count of low-stock items. The low-stock count column is color-coded.

**Reorder Forecast** — medicines at or within 125% of their reorder level, sorted by urgency:

| Urgency | Condition |
|---|---|
| 🔴 **CRITICAL** | `quantity == 0` |
| 🟠 **HIGH** | `quantity > 0` and `quantity ≤ reorder_level` |
| 🟡 **MEDIUM** | `quantity > reorder_level` and `quantity ≤ reorder_level × 1.25` |

---

## 🛠 Tech Stack

| Category | Package | Version | Role |
|---|---|---|---|
| Web framework | [shiny](https://shiny.posit.co/) | 1.13.0 | Reactive UI and server |
| JS utilities | [shinyjs](https://deanattali.com/shinyjs/) | 2.1.1 | Client-side interactions from R |
| Data wrangling | [dplyr](https://dplyr.tidyverse.org/) | 1.2.0 | Filtering, joining, summarising |
| Date handling | [lubridate](https://lubridate.tidyverse.org/) | 1.9.5 | Date arithmetic for expiry logic |
| Tables | [DT](https://rstudio.github.io/DT/) | 0.34.0 | Interactive DataTables with conditional formatting |
| Charts | [plotly](https://plotly.com/r/) | 4.12.0 | Interactive bar and donut charts |
| Password hashing | [digest](https://eddelbuettel.github.io/digest/) | 0.6.39 | SHA-256 hashing |
| Styling | Custom CSS | — | Application layout and design (no shinydashboard) |
| Storage | CSV files | — | Flat-file persistence in `data/` |

---

## 🏗 Project Architecture

```
drug-inventory-system/
│
├── app.R                   # Entry point: installs packages, sources modules, launches app
├── ui.R                    # Top-level UI shell (fluidPage + useShinyjs)
├── server.R                # Central server: authentication, navigation, module wiring
│
├── modules/
│   ├── utils.R             # Sourced first — type-safety helpers and password utilities
│   ├── dashboard.R         # Dashboard KPIs, alert tables, recent transactions, quick actions
│   ├── inventory.R         # Medicine CRUD, search, filter, CSV import/export
│   ├── suppliers.R         # Supplier CRUD, search, CSV import/export
│   ├── transactions.R      # Stock IN/OUT, overdraw guard, filters, CSV import/export
│   ├── alerts.R            # Expiry and low-stock monitoring, report download
│   └── analytics.R         # Plotly charts, supplier performance table, reorder forecast
│
├── data/                   # Seed data — replace with your own records
│   ├── medicines.csv       # ~1,500 sample medicine records across 54 demo accounts
│   ├── suppliers.csv       # ~200 sample supplier records
│   ├── transactions.csv    # 500 sample transactions (254 IN, 246 OUT)
│   └── users.csv           # 54 demo user accounts
│
└── www/
    └── styles.css          # Custom CSS: layout, sidebar, cards, tables, badges
```

> **Note on seed data:** The `data/` directory contains sample records for demonstration. The medicine records, suppliers, transactions, and user accounts are pre-seeded for testing. The application works with any size dataset — the seed files can be replaced or cleared.

### Key Design Decisions

**Shiny Module Pattern** — Each page is implemented as a `fooUI(id)` / `fooServer(id, ...)` pair using `NS()` namespacing. All inputs, outputs, and reactive state within a module are scoped to its namespace, preventing ID collisions across modules.

**Type-Safety Invariant (`modules/utils.R`)** — Every dataset entering a `reactiveVal` is passed through a `clean_*_df()` function that enforces correct R column types. Without this, `bind_rows()` can silently coerce numeric columns to character, causing comparisons like `quantity <= reorder_level` to use string comparison (`"9" <= "10"` is `FALSE`). This would break overdraw prevention and low-stock detection without raising an error.

**Reactive Data Flow** — The four datasets (`medicines`, `suppliers`, `transactions`, `users`) are `reactiveVal` objects defined in `server.R` and passed as arguments into each module server. When a module saves a change, it updates both the CSV file and the shared `reactiveVal`, so all other modules reflecting that data (dashboard KPIs, alert tables, analytics) update within the same session.

**`bind_and_clean()` Pattern** — Adding rows uses `bind_rows()` after casting both operands to character (required to avoid type-mismatch errors when one side has `NA` in a numeric column), then immediately re-applies the cleaner function. This prevents the `reactiveVal` from being left in a mistyped state between the bind and the next read.

---

## 🚀 Installation

### Prerequisites

| Requirement | Minimum Version | Download |
|---|---|---|
| R | 4.1.0 | [r-project.org](https://www.r-project.org/) |
| RStudio | 2022.07 | [posit.co](https://posit.co/products/open-source/rstudio/) |

### Setup

**1. Clone the repository**

```bash
git clone https://github.com/your-username/drug-inventory-system.git
cd drug-inventory-system
```

**2. Open in RStudio**

Open `app.R` directly, or use `File → Open Project` and select the project folder.

**3. Install R packages**

Packages are installed automatically the first time `app.R` runs:

```r
# Installed automatically if missing:
# shiny, shinyjs, dplyr, lubridate, DT, digest, plotly
```

To install manually:

```r
install.packages(c("shiny", "shinyjs", "dplyr", "lubridate", "DT", "digest", "plotly"))
```

**4. Run the application**

```r
# From the R console:
shiny::runApp(".")

# Or open app.R in RStudio and click "Run App"
```

The application opens in your browser at `http://127.0.0.1:<port>`.

> No database, no environment variables, and no configuration files are required.

---

## 📖 Usage Guide

### 1. Login

Use one of the demo accounts below, or click **New user? Create an account** to register.

| Username | Password | Role |
|---|---|---|
| `user1` | `pass1` | Hospital |
| `omnihos` | `omni@123` | Hospital |
| `adminuser` | `admin123` | Admin |

> Demo accounts use plaintext passwords in the seed CSV. On first login, each account's password is automatically hashed and the CSV is updated. Subsequent logins use the hashed credential.

### 2. Dashboard

The Dashboard shows KPIs and alert previews scoped to the logged-in user. Use the **Quick Action** buttons at the bottom to navigate directly to common tasks.

### 3. Inventory

1. Go to **Inventory** in the sidebar.
2. Click **Add Medicine** to open the form, fill in the fields, and save.
3. Edit or delete records using the inline buttons in the Actions column.
4. Use **Import CSV** to bulk-upload medicines. The importer accepts common alternate column names.
5. Use **Export CSV** to download the current user's inventory.

### 4. Suppliers

Go to **Suppliers** to create, edit, or remove supplier records. Supplier names are joined and displayed in the Inventory, Alerts, and Analytics tables once a medicine is linked to a supplier via the `supplier_id` field.

### 5. Transactions

1. Go to **Transactions** and click **New Transaction**.
2. Select a medicine — a preview box shows current stock, reorder level, and expiry.
3. Select **Stock IN** or **Stock OUT** and enter the quantity.
4. OUT transactions are blocked if the quantity exceeds available stock.
5. Add an optional Reference Number and Notes, then submit.
6. The inventory quantity updates immediately.

### 6. Alerts

The **Alerts** page shows three tables: Expired, Expiring Soon (adjust the threshold with the slider), and Low Stock. Use **Download Alert Report** to export all three as a single CSV.

### 7. Analytics

The **Analytics** page shows KPI cards, interactive Plotly charts, and the Reorder Forecast table. Charts support hover tooltips, zoom, and pan. The Reorder Forecast table sorts by urgency — CRITICAL (zero stock) first.

---

## 📸 Screenshots

> Screenshots below are placeholders. To add them: take screenshots of the running application, save them to a `screenshots/` folder in the project root, and the images will render here.

**Dashboard**
```
screenshots/dashboard.png
```

**Inventory Management**
```
screenshots/inventory.png
```

**Transaction Ledger**
```
screenshots/transactions.png
```

**Alerts & Notifications**
```
screenshots/alerts.png
```

**Analytics Dashboard**
```
screenshots/analytics.png
```

---

## 🗄 Data Schema

### `medicines.csv`

| Column | Type | Description |
|---|---|---|
| `id` | numeric | Primary key |
| `name` | character | Medicine name |
| `quantity` | numeric | Current stock level (units) |
| `expiry_date` | character | Expiry date in `YYYY-MM-DD` format |
| `supplier_id` | numeric | References `suppliers.id` |
| `user_id` | numeric | References `users.id` |
| `category` | character | Therapeutic category |
| `unit` | character | Unit of measure (tablets, ml, vials, etc.) |
| `unit_price` | numeric | Price per unit in Rs. |
| `reorder_level` | numeric | Stock level that triggers a low-stock alert |
| `batch_no` | character | Batch or lot number |
| `location` | character | Storage location (shelf, rack, etc.) |

### `transactions.csv`

| Column | Type | Description |
|---|---|---|
| `id` | numeric | Primary key |
| `medicine_id` | numeric | References `medicines.id` |
| `type` | character | `IN` (stock received) or `OUT` (stock dispensed) |
| `quantity` | numeric | Number of units moved |
| `date` | character | Timestamp in `YYYY-MM-DD HH:MM:SS` format |
| `user_id` | numeric | References `users.id` |
| `reference_no` | character | Invoice, PO, or prescription number |
| `notes` | character | Optional remarks |

### `suppliers.csv`

| Column | Type | Description |
|---|---|---|
| `id` | numeric | Primary key |
| `name` | character | Supplier or company name |
| `contact` | character | Contact person name |
| `phone` | character | Phone number |
| `email` | character | Email address |
| `address` | character | Physical address |
| `user_id` | numeric | References `users.id` |
| `created_at` | character | Record creation timestamp |

---

## 🔒 Security

| Area | Implementation |
|---|---|
| **Password hashing** | Passwords are hashed with SHA-256 via `digest::digest(pwd, algo = "sha256")` before being written to the CSV. Plaintext passwords in the seed data are replaced on first login. |
| **XSS prevention** | DT renders all data table columns with HTML escaping (`escape = 1:(ncol - 1)`). Only the Actions column, which contains known-safe inline button HTML, is rendered unescaped. |
| **ReDoS prevention** | All search operations use `grepl(tolower(term), tolower(field), fixed = TRUE)`. The `fixed = TRUE` argument forces literal string matching, which eliminates the risk of catastrophic backtracking from user-supplied patterns. |
| **Data isolation** | Every data query filters by `user_id == as.numeric(user_session$user_id)`. A logged-in user cannot read or modify another user's records. |
| **Input validation** | Quantity, unit price, reorder level, and expiry date are validated server-side before any write. Negative values and malformed dates are rejected with a notification. |
| **Overdraw prevention** | OUT transactions compare quantities numerically (not as strings) and are rejected with an informative error if the requested quantity exceeds current stock. |

---

## 🔮 Future Enhancements

### Persistence

- [ ] **SQLite or PostgreSQL backend** — replace CSV storage with a relational database to support concurrent users and provide transactional integrity
- [ ] **Audit trail** — log every create, update, and delete with the responsible user and a timestamp

### Analytics & Forecasting

- [ ] **Demand forecasting** — apply time-series methods (e.g., ARIMA or exponential smoothing) to OUT transaction history to project future stock needs
- [ ] **Expiry risk score** — rank medicines by estimated consumption rate relative to days to expiry
- [ ] **Reorder quantity suggestion** — recommend order quantities based on historical average consumption and a configurable lead time

### Operations

- [ ] **Barcode scanning** — populate the transaction form by scanning a medicine barcode
- [ ] **Email notifications** — scheduled daily digest of expiry and low-stock alerts
- [ ] **Role-based access control** — separate permission levels for Admin, Pharmacist, and Viewer roles
- [ ] **Purchase order tracking** — create and receive purchase orders against supplier records

### Deployment

- [ ] **ShinyApps.io or Posit Connect** — cloud hosting with a persistent database backend
- [ ] **Docker image** — containerised environment for reproducible deployment

---

## 🎓 Learning Outcomes

**Reactive Application Design**
- Shiny's reactive graph — `reactiveVal`, `reactive`, `observe`, `observeEvent`, `req`
- Structuring a multi-page app with Shiny's `NS()` module pattern
- Passing shared reactive state across module boundaries

**Software Engineering**
- Type-safety enforcement through centralized data-cleaning functions
- Cascade delete and referential integrity in a flat-file data model
- Defensive input validation at the UI and server layers
- XSS and injection prevention in a browser-rendered data table

**Data Science & Analytics**
- Aggregating time-series transaction data for trend visualisation
- Computing inventory KPIs (stock value, turnover rate, reorder urgency)
- Supplier performance analysis using grouped joins and summaries
- Building interactive charts with Plotly in a reactive Shiny context

**Security Engineering**
- One-way password hashing with SHA-256
- Transparent credential migration for legacy accounts
- Session-scoped multi-user data isolation
- ReDoS-safe string matching in a user-facing search interface

---

## 📄 Resume Highlights

- Designed and built a **7-module R Shiny application** using the `NS()` namespacing pattern, with shared reactive datasets flowing from a central server into each module
- Implemented **SHA-256 password hashing** with transparent on-login migration from plaintext credentials, and per-user data isolation across all data queries
- Built an **interactive analytics module** using Plotly — monthly transaction volume trend (bar chart), category stock distribution (donut chart), top-10 medicines by value (horizontal bar chart), supplier performance table, and a 3-tier reorder forecast
- Engineered a **type-safety invariant** via `clean_*_df()` helper functions that enforce correct numeric column types on every read and write, eliminating a class of silent string-comparison bugs that affected overdraw prevention and low-stock detection
- Developed **bulk CSV import pipelines** with column-alias mapping, row-level validation, and safe `bind_rows()` semantics across medicines, suppliers, and transactions
- Applied **XSS prevention** (HTML-escaping all user-supplied table content) and **ReDoS prevention** (literal `fixed = TRUE` string matching) in a user-facing data application
- Implemented **cascade delete**, expiry-date alerting with a configurable threshold, and a downloadable combined alert report
- The application includes a **~1,500-record seeded dataset** across medicines, suppliers, and transactions (demo data) and launches with a single `shiny::runApp(".")` command after cloning

---

## 👤 Author

**[Your Name]**

- GitHub: [@your-username](https://github.com/your-username)
- LinkedIn: [linkedin.com/in/your-profile](https://linkedin.com/in/your-profile)
- Email: your.email@example.com

---

## 📜 License

This project is licensed under the **MIT License**.

To add a license file:

```bash
# Create LICENSE file with MIT License text
# Replace [year] and [your name] with the correct values
```

---

<div align="center">

*Built with R · Shiny · Plotly · dplyr*

</div>
