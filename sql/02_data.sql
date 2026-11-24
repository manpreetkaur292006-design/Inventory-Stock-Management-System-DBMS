USE inventory_db;

-- USERS (passwords: admin123 / staff123, stored as SHA-256 hash)
INSERT INTO users (user_id, username, password_hash, role) VALUES
(1, 'admin',  SHA2('admin123', 256), 'admin'),
(2, 'staff1', SHA2('staff123', 256), 'staff');

-- CATEGORIES
INSERT INTO category (category_id, name) VALUES
(1, 'Electronics'), (2, 'Grocery'), (3, 'Stationery'), (4, 'Household');

-- SUPPLIERS
INSERT INTO supplier (supplier_id, name, phone, email, address) VALUES
(1, 'TechWorld Distributors', '9810011111', 'sales@techworld.in',  'Nehru Place, Delhi'),
(2, 'Fresh Mart Wholesale',   '9810022222', 'orders@freshmart.in', 'Azadpur Mandi, Delhi'),
(3, 'Daily Needs Supplies',   '9810033333', 'info@dailyneeds.in',  'Karol Bagh, Delhi');

-- PRODUCTS (sku, name, unit, gst%, reorder_level, category, supplier)
INSERT INTO product (product_id, sku, name, unit, gst_percent, reorder_level, category_id, supplier_id) VALUES
(1,  'ELC-001', 'USB Cable',            'pcs', 18, 20, 1, 1),
(2,  'ELC-002', 'Wireless Mouse',       'pcs', 18, 15, 1, 1),
(3,  'ELC-003', 'Power Bank',           'pcs', 18, 30, 1, 1),
(4,  'GRO-001', 'Basmati Rice',         'kg',   5, 50, 2, 2),
(5,  'GRO-002', 'Sugar',                'kg',   5, 40, 2, 2),
(6,  'GRO-003', 'Tea Powder',           'box',  5, 30, 2, 2),
(7,  'STA-001', 'Notebook',             'pcs', 12, 50, 3, 3),
(8,  'STA-002', 'Ball Pen (Pack of 10)','box', 12, 50, 3, 3),
(9,  'STA-003', 'A4 Paper Ream',        'pcs', 12, 20, 3, 3),
(10, 'HOU-001', 'Detergent Powder',     'pcs', 18, 25, 4, 3),
(11, 'HOU-002', 'Bath Soap (Box)',      'box', 18, 30, 4, 3),
(12, 'HOU-003', 'LED Bulb',             'pcs', 12, 20, 4, 1);

-- PRODUCT PRICES (USB Cable has price history: two non-overlapping periods)
INSERT INTO product_price (product_id, cost_price, sell_price, valid_from, valid_to) VALUES
(1,  80,  120, '2026-08-01', '2026-09-30'),
(1,  85,  130, '2026-10-01', NULL),
(2,  250, 350, '2026-08-01', NULL),
(3,  700, 999, '2026-08-01', NULL),
(4,  90,  110, '2026-08-01', NULL),
(5,  38,  45,  '2026-08-01', NULL),
(6,  180, 230, '2026-08-01', NULL),
(7,  25,  40,  '2026-08-01', NULL),
(8,  50,  80,  '2026-08-01', NULL),
(9,  220, 280, '2026-08-01', NULL),
(10, 90,  120, '2026-08-01', NULL),
(11, 130, 170, '2026-08-01', NULL),
(12, 60,  99,  '2026-08-01', NULL);

-- STOCK IN: opening stock (Aug), restock (Sep), restock (Oct)
INSERT INTO stock_transaction (product_id, txn_type, quantity, txn_date, done_by) VALUES
(1,'IN',100,'2026-08-01 09:00:00',1), (2,'IN',50,'2026-08-01 09:00:00',1),
(3,'IN',30,'2026-08-01 09:00:00',1),  (4,'IN',300,'2026-08-01 09:00:00',1),
(5,'IN',200,'2026-08-01 09:00:00',1), (6,'IN',80,'2026-08-01 09:00:00',1),
(7,'IN',150,'2026-08-01 09:00:00',1), (8,'IN',60,'2026-08-01 09:00:00',1),
(9,'IN',40,'2026-08-01 09:00:00',1),  (10,'IN',50,'2026-08-01 09:00:00',1),
(11,'IN',60,'2026-08-01 09:00:00',1), (12,'IN',50,'2026-08-01 09:00:00',1),
-- September restock
(1,'IN',50,'2026-09-10 10:00:00',1),  (4,'IN',100,'2026-09-10 10:00:00',1),
(7,'IN',100,'2026-09-10 10:00:00',1), (10,'IN',30,'2026-09-10 10:00:00',1),
-- October restock
(1,'IN',40,'2026-10-10 10:00:00',1),  (2,'IN',30,'2026-10-10 10:00:00',1),
(5,'IN',100,'2026-10-10 10:00:00',1), (6,'IN',40,'2026-10-10 10:00:00',1),
(9,'IN',30,'2026-10-10 10:00:00',1),  (12,'IN',40,'2026-10-10 10:00:00',1);

-- INVOICES (totals are filled in below)
INSERT INTO invoice (invoice_id, customer_name, invoice_date, created_by) VALUES
(1,  'Ravi Sharma',   '2026-08-05', 1),
(2,  'Anita Verma',   '2026-08-12', 1),
(3,  'Mehta Traders', '2026-08-20', 1),
(4,  'Sunita Rao',    '2026-08-28', 1),
(5,  'Karan Singh',   '2026-09-03', 1),
(6,  'Gupta Stores',  '2026-09-14', 1),
(7,  'Priya Nair',    '2026-09-25', 1),
(8,  'Rahul Jain',    '2026-10-04', 1),
(9,  'Mehta Traders', '2026-10-15', 1),
(10, 'Neha Kapoor',   '2026-10-27', 1);

-- INVOICE ITEMS (invoice_id, product_id, quantity, unit_price)
INSERT INTO invoice_item (invoice_id, product_id, quantity, unit_price) VALUES
(1, 1, 5, 120), (1, 4, 10, 110), (1, 7, 10, 40),
(2, 2, 2, 350), (2, 8, 5, 80),
(3, 4, 40, 110), (3, 5, 30, 45), (3, 6, 10, 230),
(4, 10, 4, 120), (4, 11, 3, 170),
(5, 3, 2, 999), (5, 1, 10, 120),
(6, 7, 30, 40), (6, 9, 8, 280), (6, 8, 10, 80),
(7, 12, 6, 99), (7, 10, 5, 120),
(8, 1, 15, 130), (8, 2, 3, 350), (8, 3, 1, 999),
(9, 4, 50, 110), (9, 5, 40, 45), (9, 6, 12, 230),
(10, 9, 5, 280), (10, 11, 6, 170), (10, 12, 10, 99);

-- Calculate GST per line, then invoice totals
UPDATE invoice_item ii
JOIN product p ON p.product_id = ii.product_id
SET ii.gst_amount = ROUND(ii.quantity * ii.unit_price * p.gst_percent / 100, 2);

UPDATE invoice i SET
  subtotal    = (SELECT SUM(quantity * unit_price) FROM invoice_item WHERE invoice_id = i.invoice_id),
  gst_total   = (SELECT SUM(gst_amount)            FROM invoice_item WHERE invoice_id = i.invoice_id),
  grand_total = (SELECT SUM(quantity * unit_price + gst_amount) FROM invoice_item WHERE invoice_id = i.invoice_id)
WHERE i.invoice_id > 0;

-- STOCK OUT: one OUT entry per invoice line
INSERT INTO stock_transaction (product_id, txn_type, quantity, txn_date, done_by, invoice_id)
SELECT ii.product_id, 'OUT', ii.quantity, CONCAT(i.invoice_date, ' 12:00:00'), i.created_by, i.invoice_id
FROM invoice_item ii JOIN invoice i ON i.invoice_id = ii.invoice_id;

-- ---------- CHECKS ----------
SELECT COUNT(*) AS total_transactions FROM stock_transaction;

SELECT p.sku, p.name, p.reorder_level,
       SUM(CASE WHEN t.txn_type='IN' THEN t.quantity ELSE -t.quantity END) AS current_stock
FROM product p JOIN stock_transaction t ON t.product_id = p.product_id
GROUP BY p.product_id
ORDER BY p.product_id;

SELECT invoice_id, customer_name, subtotal, gst_total, grand_total FROM invoice;
