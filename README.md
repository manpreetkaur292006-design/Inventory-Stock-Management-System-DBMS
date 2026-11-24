# 📦 Inventory Stock Management System

A **DBMS project** that keeps track of stock coming in and going out of a shop or warehouse. The main idea is that **the rules live inside the database**, not in the web page. MySQL checks stock, GST, prices, and permissions on its own, while a small React application sits on top of it.

## 🌟 What It Does

- 📥 Records every stock IN and OUT movement.
- 🧾 Creates bills (invoices) with GST calculated automatically.
- 🚫 Rejects invalid entries (selling more than available stock, quantity 0, overlapping price periods).
- 💰 Maintains price history with valid-from and valid-to dates.
- 📊 Calculates current stock and identifies low-stock items.
- 📅 Performs monthly closing (opening, IN, OUT, closing quantity and value) and generates monthly reports.
- 👥 Supports two roles:
  - **Admin:** Full access to all features.
  - **Staff:** Read-only access and visibility of their own entries.
- 📝 Maintains an audit log and stores bill copies in MongoDB.

## 🛠️ Tech Stack

| Component | Technology |
|---|---|
| 🗄️ Main Database | MySQL 8.0 |
| 🍃 Logs | MongoDB |
| ⚙️ Backend | Node.js (plain `http`, no Express) |
| 🎨 Frontend | React + Vite |

## 🗂️ ER Diagram

![ER Diagram](docs/ER_diagram.png)

The database consists of **9 tables**:

`users`, `category`, `supplier`, `product`, `product_price`, `invoice`, `invoice_item`, `stock_transaction`, `monthly_closing`.

- ✅ Database design follows **Third Normal Form (3NF)**.
- 🔄 Current stock is not stored separately. It is calculated as total IN minus total OUT, ensuring that stock figures do not become inconsistent.

## 🏗️ System Architecture

![Architecture](docs/architecture.png)

A browser cannot (and should not) communicate directly with a database. Therefore, a small Node.js server acts as the middle layer.

- 🔐 Handles user login.
- 👤 Selects the appropriate MySQL account according to the user's role.
- 🔗 Calls MySQL stored procedures and views.
- 🛡️ All important validations and business rules are enforced inside MySQL.

## 📁 Project Structure

```text
inventory-project/
├── README.md
├── sql/                     run these in order (01 to 07)
│   ├── 01_Schema.sql        tables, keys, constraints
│   ├── 02_data.sql          sample data (Aug to Oct 2026)
│   ├── 03_routines.sql      functions, views, procedures, triggers
│   ├── 04_reports.sql       movement report, invoice slip, low-stock view
│   ├── 05_performance.sql   bulk test data, EXPLAIN before/after, indexes
│   ├── 06_security.sql      roles, accounts, staff views, sp_change_price
│   └── 07_app_support.sql   login, stock-in, add-product, login account
├── backend/                 Node server (server.js, package.json, .env.example)
├── frontend/                React + Vite app
├── screenshots/             proof of the tests and the web app
└── docs/                    project report, ER diagram, architecture diagram
```

## 🚀 How to Run the Project

### 1️⃣ Database Setup 🗄️

1. Open **MySQL Workbench**.
2. Navigate to the `sql/` folder.
3. Execute the SQL files in order, from `01` to `07`.
4. Run each file as a **whole file** (select all, then Query → Execute), in its own tab.

⚠️ **Important:** One error in the middle of a script may prevent the remaining statements from executing. Check and resolve errors before proceeding to the next file.

> 💡 `05_performance.sql` adds approximately 50,000 temporary rows to demonstrate the impact of indexes and then deletes them.

### 2️⃣ Backend Setup ⚙️

Open a terminal inside the `backend` folder and execute:

```bash
cp .env.example .env
```

Add your MySQL passwords and other required configuration to `.env`.

Then run:

```bash
npm install
npm start
```

✅ Expected output:

```text
Backend running on http://localhost:5000
```

### 3️⃣ Frontend Setup 🎨

Open a **second terminal** inside the `frontend` folder and execute:

```bash
npm install
npm run dev
```

🌐 Open the application in your browser:

[http://localhost:5173](http://localhost:5173)

### 4️⃣ MongoDB Setup 🍃 (Optional)

Keep MongoDB running at:

```text
mongodb://localhost:27017
```

If MongoDB is not running, the application will continue to work, but audit logging will be skipped.

## 🔑 Login Credentials (For Testing)

### 🌐 Web Application

| Username | Password | Role |
|---|---|---|
| `admin` | `admin123` | 👑 Admin – Full Access |
| `staff1` | `staff123` | 👤 Staff – Read-Only, Own Entries |

### 🗄️ MySQL Accounts

| Username | Password | Role / Permission |
|---|---|---|
| `inv_admin` | `Admin@123` | Admin Role |
| `staff1` | `Staff@123` | Staff Role |
| `inv_login` | `Login@123` | Can execute `sp_login` only |

⚠️ **Note:** These are demo credentials intended for a college project only. Do not use them in a production environment.

## 👥 Role-Based Access Control

| Role | ✅ Can Do | ❌ Cannot Do |
|---|---|---|
| 👑 Admin | Manage products, stock IN, price changes, invoices, reports, and audit logs | Nothing is blocked |
| 👤 Staff | View stock, low-stock items, product list (without cost price), monthly reports, and own entries | Insert, update, or delete records; view users or prices; create invoices |

🔒 **Database-Level Security:** If staff attempts an unauthorized write operation, MySQL itself rejects it with error `1142`, regardless of what the frontend displays.

## 📈 Quick Results & Performance

- 🛑 **Stock Validation:** Attempting to sell 500 Power Banks when only 27 are available is rejected, and the partially created bill is rolled back.
- ⚡ **Query Optimization:** Adding an index to the date column reduced the rows examined by the monthly report from **50,370 to 4,354**.
- 📅 **Monthly Closing:** Generating closing records for 3 months produces **39 rows (13 products × 3 months)**. Re-running the process does not create duplicate records.

📸 More evidence and test results are available in the `screenshots/` folder.

📄 The complete project explanation is available in:

`docs/Inventory_Project_Report.pdf`

## ⚠️ Limitations

- 🔐 Passwords currently use plain SHA-256 hashing. This is suitable only for a demonstration project; bcrypt or Argon2 would be better for real-world applications.
- 💻 Login sessions are stored in the Node.js server's memory.
- 👤 Each staff member requires a MySQL account with the same username as their application login.

## 👩‍💻 Author

**Manpreet Kaur**

🎓 B.Tech CSE  
🏫 K.R. Mangalam University (SOET)

---

⭐ **If you find this project interesting, feel free to explore the repository and its implementation!**