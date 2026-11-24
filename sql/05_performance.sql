USE inventory_db;
SET SQL_SAFE_UPDATES = 0;
SET @start_id = (SELECT COALESCE(MAX(txn_id), 0) FROM stock_transaction);

-- ---------- 1. Index list BEFORE (only the automatic foreign-key indexes) ----------
SHOW INDEX FROM stock_transaction;

-- ---------- 2. Bulk load 50,000 transactions ----------
-- The stock-check trigger is removed ONLY while loading (it would make 50k inserts very slow)
DROP TRIGGER IF EXISTS trg_txn_validate;

SET SESSION cte_max_recursion_depth = 60000;

INSERT INTO stock_transaction (product_id, txn_type, quantity, txn_date, done_by)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 50000
)
SELECT 1 + MOD(n, 12),
       IF(MOD(n, 5) = 0, 'IN', 'OUT'),
       IF(MOD(n, 5) = 0, 20 + MOD(n, 10), 1 + MOD(n, 5)),
       DATE_ADD('2026-01-01 08:00:00', INTERVAL MOD(n * 7919, 430000) MINUTE),
       2
FROM seq;

-- put the trigger back immediately
DELIMITER $$
CREATE TRIGGER trg_txn_validate
BEFORE INSERT ON stock_transaction
FOR EACH ROW
BEGIN
    IF NEW.quantity <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be greater than 0';
    END IF;
    IF NEW.txn_type = 'OUT' AND fn_current_stock(NEW.product_id) < NEW.quantity THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock: OUT quantity exceeds available stock';
    END IF;
END$$
DELIMITER ;

SELECT COUNT(*) AS total_rows_now FROM stock_transaction;

-- ---------- 3. BEFORE the index ----------
-- Look at: type = ALL (full table scan), key = NULL, rows = about 50,000
EXPLAIN
SELECT product_id,
       SUM(CASE WHEN txn_type = 'IN'  THEN quantity ELSE 0 END) AS total_in,
       SUM(CASE WHEN txn_type = 'OUT' THEN quantity ELSE 0 END) AS total_out
FROM stock_transaction
WHERE txn_date >= '2026-10-01' AND txn_date < '2026-11-01'
GROUP BY product_id;

-- the real query (note its duration in the Output panel)
SELECT product_id,
       SUM(CASE WHEN txn_type = 'IN'  THEN quantity ELSE 0 END) AS total_in,
       SUM(CASE WHEN txn_type = 'OUT' THEN quantity ELSE 0 END) AS total_out
FROM stock_transaction
WHERE txn_date >= '2026-10-01' AND txn_date < '2026-11-01'
GROUP BY product_id;

-- ---------- 4. Create the indexes ----------
-- covering index: date range first, then the columns the report needs
CREATE INDEX idx_txn_date ON stock_transaction (txn_date, product_id, txn_type, quantity);
-- helps invoice reports by date
CREATE INDEX idx_invoice_date ON invoice (invoice_date);

-- ---------- 5. AFTER the index ----------
-- Look at: type = range, key = idx_txn_date, rows much smaller, Extra = Using index
EXPLAIN
SELECT product_id,
       SUM(CASE WHEN txn_type = 'IN'  THEN quantity ELSE 0 END) AS total_in,
       SUM(CASE WHEN txn_type = 'OUT' THEN quantity ELSE 0 END) AS total_out
FROM stock_transaction
WHERE txn_date >= '2026-10-01' AND txn_date < '2026-11-01'
GROUP BY product_id;

-- the same real query again (compare its duration with the one before)
SELECT product_id,
       SUM(CASE WHEN txn_type = 'IN'  THEN quantity ELSE 0 END) AS total_in,
       SUM(CASE WHEN txn_type = 'OUT' THEN quantity ELSE 0 END) AS total_out
FROM stock_transaction
WHERE txn_date >= '2026-10-01' AND txn_date < '2026-11-01'
GROUP BY product_id;

SHOW INDEX FROM stock_transaction;

-- ---------- 6. Clean up: remove the bulk rows, keep the indexes ----------
DELETE FROM stock_transaction WHERE txn_id > @start_id;
SELECT COUNT(*) AS total_rows_after_cleanup FROM stock_transaction;   -- back to your real row count
SET SQL_SAFE_UPDATES = 1;