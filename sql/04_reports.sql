USE inventory_db;

DROP VIEW IF EXISTS v_low_stock;
DROP PROCEDURE IF EXISTS sp_monthly_movement;
DROP PROCEDURE IF EXISTS sp_invoice_slip;

-- ---------- REPORT 3: low-stock (reorder) report ----------
CREATE VIEW v_low_stock AS
SELECT product_id, sku, name, category, current_stock, reorder_level,
       (reorder_level - current_stock) AS shortage
FROM v_current_stock
WHERE status = 'LOW';

DELIMITER $$

-- ---------- REPORT 1: monthly stock movement ----------
CREATE PROCEDURE sp_monthly_movement(IN p_month INT, IN p_year INT)
BEGIN
    DECLARE v_start DATE;
    DECLARE v_end   DATE;

    IF p_month < 1 OR p_month > 12 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Month must be between 1 and 12';
    END IF;

    SET v_start = STR_TO_DATE(CONCAT(p_year, '-', p_month, '-01'), '%Y-%m-%d');
    SET v_end   = DATE_ADD(v_start, INTERVAL 1 MONTH);

    SELECT p.sku, p.name,
           COALESCE(SUM(CASE WHEN t.txn_type = 'IN'  THEN t.quantity END), 0) AS total_in,
           COALESCE(SUM(CASE WHEN t.txn_type = 'OUT' THEN t.quantity END), 0) AS total_out,
           COALESCE(SUM(CASE WHEN t.txn_type = 'IN'  THEN t.quantity
                             WHEN t.txn_type = 'OUT' THEN -t.quantity END), 0) AS net_change
      FROM product p
      LEFT JOIN stock_transaction t
             ON t.product_id = p.product_id
            AND t.txn_date >= v_start AND t.txn_date < v_end
     GROUP BY p.product_id, p.sku, p.name
     ORDER BY p.sku;
END$$

-- ---------- REPORT 2: invoice slip ----------
CREATE PROCEDURE sp_invoice_slip(IN p_invoice_id INT)
BEGIN
    SELECT i.invoice_id, i.invoice_date, i.customer_name,
           p.sku, p.name AS product, ii.quantity, ii.unit_price,
           (ii.quantity * ii.unit_price)                  AS line_amount,
           p.gst_percent, ii.gst_amount,
           (ii.quantity * ii.unit_price + ii.gst_amount)  AS line_total,
           i.subtotal, i.gst_total, i.grand_total
      FROM invoice i
      JOIN invoice_item ii ON ii.invoice_id = i.invoice_id
      JOIN product p       ON p.product_id  = ii.product_id
     WHERE i.invoice_id = p_invoice_id
     ORDER BY ii.item_id;
END$$

DELIMITER ;

-- ---------- RUN THE REPORTS ----------
CALL sp_monthly_movement(10, 2026);   -- Result tab 1: October movement
CALL sp_invoice_slip(1);              -- Result tab 2: invoice 1
SELECT * FROM v_low_stock;            -- Result tab 3: Power Bank and Ball Pen