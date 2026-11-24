DROP DATABASE IF EXISTS inventory_db;
CREATE DATABASE inventory_db;
USE inventory_db;

-- 1. USERS: people who can log in (admin = full access, staff = view only)
CREATE TABLE users (
    user_id        INT AUTO_INCREMENT PRIMARY KEY,
    username       VARCHAR(50)  NOT NULL UNIQUE,
    password_hash  VARCHAR(255) NOT NULL,
    role           ENUM('admin','staff') NOT NULL DEFAULT 'staff'
);

-- 2. CATEGORY: product groups
CREATE TABLE category (
    category_id  INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(50) NOT NULL UNIQUE
);

-- 3. SUPPLIER: who supplies the products
CREATE TABLE supplier (
    supplier_id  INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(100) NOT NULL,
    phone        VARCHAR(15),
    email        VARCHAR(100),
    address      VARCHAR(200)
);

-- 4. PRODUCT: one item we stock and sell
CREATE TABLE product (
    product_id     INT AUTO_INCREMENT PRIMARY KEY,
    sku            VARCHAR(20)  NOT NULL UNIQUE,
    name           VARCHAR(100) NOT NULL,
    unit           VARCHAR(10)  NOT NULL DEFAULT 'pcs',
    gst_percent    DECIMAL(5,2) NOT NULL CHECK (gst_percent BETWEEN 0 AND 28),
    reorder_level  INT          NOT NULL DEFAULT 10 CHECK (reorder_level >= 0),
    category_id    INT NOT NULL,
    supplier_id    INT NOT NULL,
    CONSTRAINT fk_product_category FOREIGN KEY (category_id) REFERENCES category(category_id),
    CONSTRAINT fk_product_supplier FOREIGN KEY (supplier_id) REFERENCES supplier(supplier_id)
);

-- 5. PRODUCT_PRICE: price history (valid_to NULL = still current)
CREATE TABLE product_price (
    price_id     INT AUTO_INCREMENT PRIMARY KEY,
    product_id   INT NOT NULL,
    cost_price   DECIMAL(10,2) NOT NULL CHECK (cost_price >= 0),
    sell_price   DECIMAL(10,2) NOT NULL CHECK (sell_price >= 0),
    valid_from   DATE NOT NULL,
    valid_to     DATE NULL,
    CONSTRAINT chk_price_dates CHECK (valid_to IS NULL OR valid_to >= valid_from),
    CONSTRAINT fk_price_product FOREIGN KEY (product_id) REFERENCES product(product_id)
);

-- 6. INVOICE: bill header
CREATE TABLE invoice (
    invoice_id     INT AUTO_INCREMENT PRIMARY KEY,
    customer_name  VARCHAR(100) NOT NULL,
    invoice_date   DATE NOT NULL,
    subtotal       DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
    gst_total      DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (gst_total >= 0),
    grand_total    DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (grand_total >= 0),
    created_by     INT NOT NULL,
    CONSTRAINT fk_invoice_user FOREIGN KEY (created_by) REFERENCES users(user_id)
);

-- 7. INVOICE_ITEM: lines on a bill (resolves Invoice <-> Product M:N)
CREATE TABLE invoice_item (
    item_id     INT AUTO_INCREMENT PRIMARY KEY,
    invoice_id  INT NOT NULL,
    product_id  INT NOT NULL,
    quantity    INT NOT NULL CHECK (quantity > 0),
    unit_price  DECIMAL(10,2) NOT NULL CHECK (unit_price >= 0),
    gst_amount  DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (gst_amount >= 0),
    CONSTRAINT fk_item_invoice FOREIGN KEY (invoice_id) REFERENCES invoice(invoice_id),
    CONSTRAINT fk_item_product FOREIGN KEY (product_id) REFERENCES product(product_id)
);

-- 8. STOCK_TRANSACTION: every IN / OUT movement
CREATE TABLE stock_transaction (
    txn_id      INT AUTO_INCREMENT PRIMARY KEY,
    product_id  INT NOT NULL,
    txn_type    ENUM('IN','OUT') NOT NULL,
    quantity    INT NOT NULL CHECK (quantity > 0),
    txn_date    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    done_by     INT NOT NULL,
    invoice_id  INT NULL,
    CONSTRAINT fk_txn_product FOREIGN KEY (product_id) REFERENCES product(product_id),
    CONSTRAINT fk_txn_user    FOREIGN KEY (done_by)    REFERENCES users(user_id),
    CONSTRAINT fk_txn_invoice FOREIGN KEY (invoice_id) REFERENCES invoice(invoice_id)
);

-- 9. MONTHLY_CLOSING: month-end summary per product
CREATE TABLE monthly_closing (
    closing_id     INT AUTO_INCREMENT PRIMARY KEY,
    product_id     INT NOT NULL,
    month          TINYINT  NOT NULL CHECK (month BETWEEN 1 AND 12),
    year           SMALLINT NOT NULL CHECK (year >= 2000),
    opening_qty    INT NOT NULL DEFAULT 0,
    total_in       INT NOT NULL DEFAULT 0,
    total_out      INT NOT NULL DEFAULT 0,
    closing_qty    INT NOT NULL DEFAULT 0 CHECK (closing_qty >= 0),
    closing_value  DECIMAL(14,2) NOT NULL DEFAULT 0,
    CONSTRAINT uq_closing UNIQUE (product_id, month, year),
    CONSTRAINT fk_closing_product FOREIGN KEY (product_id) REFERENCES product(product_id)
);

-- Check: should list 9 tables
SHOW TABLES;