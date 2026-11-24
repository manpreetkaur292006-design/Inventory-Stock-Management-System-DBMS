USE inventory_db;

DROP TRIGGER IF EXISTS trg_txn_validate;
DROP TRIGGER IF EXISTS trg_price_no_overlap_ins;
DROP TRIGGER IF EXISTS trg_price_no_overlap_upd;
DROP PROCEDURE IF EXISTS sp_create_invoice;
DROP PROCEDURE IF EXISTS sp_monthly_closing;
DROP FUNCTION IF EXISTS fn_calc_gst;
DROP FUNCTION IF EXISTS fn_current_stock;
DROP VIEW IF EXISTS v_current_stock;

DELIMITER $$

-- ---------- FUNCTION 1: GST on an amount ----------
CREATE FUNCTION fn_calc_gst(p_amount DECIMAL(12,2), p_gst_percent DECIMAL(5,2))
RETURNS DECIMAL(12,2)
DETERMINISTIC
BEGIN
    RETURN ROUND(p_amount * p_gst_percent / 100, 2);
END$$

-- ---------- FUNCTION 2: current stock of a product (IN - OUT) ----------
CREATE FUNCTION fn_current_stock(p_product_id INT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_stock INT;
    SELECT COALESCE(SUM(CASE WHEN txn_type = 'IN' THEN quantity ELSE -quantity END), 0)
      INTO v_stock
      FROM stock_transaction
     WHERE product_id = p_product_id;
    RETURN v_stock;
END$$

DELIMITER ;

-- ---------- VIEW: current stock with LOW / OK status ----------
CREATE VIEW v_current_stock AS
SELECT p.product_id, p.sku, p.name, c.name AS category, p.reorder_level,
       COALESCE(SUM(CASE WHEN t.txn_type = 'IN' THEN t.quantity
                         WHEN t.txn_type = 'OUT' THEN -t.quantity END), 0) AS current_stock,
       CASE WHEN COALESCE(SUM(CASE WHEN t.txn_type = 'IN' THEN t.quantity
                                   WHEN t.txn_type = 'OUT' THEN -t.quantity END), 0) < p.reorder_level
            THEN 'LOW' ELSE 'OK' END AS status
FROM product p
JOIN category c ON c.category_id = p.category_id
LEFT JOIN stock_transaction t ON t.product_id = p.product_id
GROUP BY p.product_id, p.sku, p.name, c.name, p.reorder_level;

DELIMITER $$

-- ---------- TRIGGER 1 + 2: validate every stock entry ----------
-- blocks quantity <= 0 and OUT larger than available stock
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

-- ---------- TRIGGER 3: no overlapping price periods (INSERT) ----------
CREATE TRIGGER trg_price_no_overlap_ins
BEFORE INSERT ON product_price
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM product_price pp
                WHERE pp.product_id = NEW.product_id
                  AND pp.valid_from <= COALESCE(NEW.valid_to, '9999-12-31')
                  AND COALESCE(pp.valid_to, '9999-12-31') >= NEW.valid_from) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Price period overlaps an existing price for this product';
    END IF;
END$$

-- same rule when a price row is edited
CREATE TRIGGER trg_price_no_overlap_upd
BEFORE UPDATE ON product_price
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM product_price pp
                WHERE pp.product_id = NEW.product_id
                  AND pp.price_id <> NEW.price_id
                  AND pp.valid_from <= COALESCE(NEW.valid_to, '9999-12-31')
                  AND COALESCE(pp.valid_to, '9999-12-31') >= NEW.valid_from) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Price period overlaps an existing price for this product';
    END IF;
END$$

-- ---------- PROCEDURE 1: create an invoice (the "sale") ----------
-- p_items example: '[{"product_id":1,"quantity":2},{"product_id":4,"quantity":5}]'
CREATE PROCEDURE sp_create_invoice(IN p_customer VARCHAR(100), IN p_user_id INT, IN p_items JSON)
BEGIN
    DECLARE v_invoice_id INT;
    DECLARE v_expected   INT;
    DECLARE v_inserted   INT;

    -- any error: undo everything, then pass the error on
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    INSERT INTO invoice (customer_name, invoice_date, created_by)
    VALUES (p_customer, CURDATE(), p_user_id);
    SET v_invoice_id = LAST_INSERT_ID();

    -- one line per product, using today's valid selling price
    INSERT INTO invoice_item (invoice_id, product_id, quantity, unit_price, gst_amount)
    SELECT v_invoice_id, j.product_id, j.quantity, pp.sell_price,
           fn_calc_gst(j.quantity * pp.sell_price, p.gst_percent)
      FROM JSON_TABLE(p_items, '$[*]' COLUMNS (
               product_id INT PATH '$.product_id',
               quantity   INT PATH '$.quantity')) j
      JOIN product p        ON p.product_id = j.product_id
      JOIN product_price pp ON pp.product_id = j.product_id
                           AND CURDATE() BETWEEN pp.valid_from AND COALESCE(pp.valid_to, '9999-12-31');

    SET v_inserted = ROW_COUNT();
    SET v_expected = JSON_LENGTH(p_items);
    IF v_inserted = 0 OR v_inserted <> v_expected THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid product or no current price for an item';
    END IF;

    -- stock OUT entries (trigger checks stock availability)
    INSERT INTO stock_transaction (product_id, txn_type, quantity, txn_date, done_by, invoice_id)
    SELECT product_id, 'OUT', quantity, NOW(), p_user_id, invoice_id
      FROM invoice_item
     WHERE invoice_id = v_invoice_id;

    -- totals
    UPDATE invoice
       SET subtotal    = (SELECT SUM(quantity * unit_price) FROM invoice_item WHERE invoice_id = v_invoice_id),
           gst_total   = (SELECT SUM(gst_amount)            FROM invoice_item WHERE invoice_id = v_invoice_id),
           grand_total = (SELECT SUM(quantity * unit_price + gst_amount) FROM invoice_item WHERE invoice_id = v_invoice_id)
     WHERE invoice_id = v_invoice_id;

    COMMIT;
    SELECT v_invoice_id AS invoice_id;
END$$

-- ---------- PROCEDURE 2: monthly closing (the "payroll run") ----------
-- opening + in - out = closing, value = closing qty x cost price
CREATE PROCEDURE sp_monthly_closing(IN p_month INT, IN p_year INT)
BEGIN
    DECLARE v_start DATE;
    DECLARE v_end   DATE;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_month < 1 OR p_month > 12 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Month must be between 1 and 12';
    END IF;

    SET v_start = STR_TO_DATE(CONCAT(p_year, '-', p_month, '-01'), '%Y-%m-%d');
    SET v_end   = DATE_ADD(v_start, INTERVAL 1 MONTH);

    START TRANSACTION;

    INSERT INTO monthly_closing
        (product_id, month, year, opening_qty, total_in, total_out, closing_qty, closing_value)
    SELECT x.product_id, p_month, p_year, x.opening, x.tin, x.tout,
           x.opening + x.tin - x.tout,
           (x.opening + x.tin - x.tout) * COALESCE(
               (SELECT pp.cost_price FROM product_price pp
                 WHERE pp.product_id = x.product_id AND pp.valid_from < v_end
                 ORDER BY pp.valid_from DESC LIMIT 1), 0)
      FROM (
            SELECT p.product_id,
                   COALESCE(SUM(CASE WHEN t.txn_date < v_start
                                     THEN IF(t.txn_type = 'IN', t.quantity, -t.quantity) END), 0) AS opening,
                   COALESCE(SUM(CASE WHEN t.txn_date >= v_start AND t.txn_type = 'IN'
                                     THEN t.quantity END), 0) AS tin,
                   COALESCE(SUM(CASE WHEN t.txn_date >= v_start AND t.txn_type = 'OUT'
                                     THEN t.quantity END), 0) AS tout
              FROM product p
              LEFT JOIN stock_transaction t
                     ON t.product_id = p.product_id AND t.txn_date < v_end
             GROUP BY p.product_id
           ) x
    ON DUPLICATE KEY UPDATE
        opening_qty   = VALUES(opening_qty),
        total_in      = VALUES(total_in),
        total_out     = VALUES(total_out),
        closing_qty   = VALUES(closing_qty),
        closing_value = VALUES(closing_value);

    COMMIT;
    SELECT * FROM monthly_closing WHERE month = p_month AND year = p_year ORDER BY product_id;
END$$

DELIMITER ;

-- =====================================================
-- QUICK TESTS (run one by one, screenshot each result)
-- =====================================================

-- 1) GST function: 1000 at 18% -> 180.00
-- SELECT fn_calc_gst(1000, 18) AS gst;

-- 2) Current stock view
-- SELECT * FROM v_current_stock;

-- 3) Create an invoice (valid)
-- CALL sp_create_invoice('Test Customer', 1, '[{"product_id":1,"quantity":2},{"product_id":4,"quantity":5}]');

-- 4) Selling more than stock (should FAIL: Insufficient stock, and nothing is saved)
-- CALL sp_create_invoice('Test Customer', 1, '[{"product_id":3,"quantity":500}]');

-- 5) Zero quantity (should FAIL)
-- INSERT INTO stock_transaction (product_id, txn_type, quantity, done_by) VALUES (1, 'IN', 0, 1);

-- 6) Overlapping price period (should FAIL)
-- INSERT INTO product_price (product_id, cost_price, sell_price, valid_from, valid_to)
-- VALUES (1, 90, 140, '2026-09-15', '2026-11-30');

-- 7) Monthly closing for the 3 months
-- CALL sp_monthly_closing(8, 2026);
-- CALL sp_monthly_closing(9, 2026);
-- CALL sp_monthly_closing(10, 2026);