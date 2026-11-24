USE inventory_db;

-- ---------- 1. Clean start (safe to re-run) ----------
DROP USER IF EXISTS 'inv_admin'@'localhost';
DROP USER IF EXISTS 'staff1'@'localhost';
DROP ROLE IF EXISTS admin_role;
DROP ROLE IF EXISTS staff_role;
DROP VIEW IF EXISTS v_product_catalog;
DROP VIEW IF EXISTS v_my_transactions;
DROP PROCEDURE IF EXISTS sp_change_price;

-- ---------- 2. Staff views (what staff are allowed to see) ----------
-- product list WITHOUT cost price
CREATE VIEW v_product_catalog AS
SELECT p.product_id, p.sku, p.name, c.name AS category, p.unit,
       p.gst_percent, pp.sell_price
FROM product p
JOIN category c ON c.category_id = p.category_id
LEFT JOIN product_price pp
       ON pp.product_id = p.product_id
      AND CURDATE() BETWEEN pp.valid_from AND COALESCE(pp.valid_to, '9999-12-31');

-- only the stock entries recorded by the logged-in MySQL user
-- (MySQL account name must equal users.username, e.g. staff1)
CREATE VIEW v_my_transactions AS
SELECT t.txn_id, p.sku, p.name AS product, t.txn_type, t.quantity, t.txn_date
FROM stock_transaction t
JOIN product p ON p.product_id = t.product_id
JOIN users u   ON u.user_id    = t.done_by
WHERE u.username = SUBSTRING_INDEX(USER(), '@', 1);

-- ---------- 3. Transaction-safe price change ----------
-- closes the current price and inserts the new one: both happen, or neither
DELIMITER $$
CREATE PROCEDURE sp_change_price(IN p_product_id INT, IN p_cost DECIMAL(10,2),
                                 IN p_sell DECIMAL(10,2), IN p_effective DATE)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    IF p_cost < 0 OR p_sell < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Price cannot be negative';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM product WHERE product_id = p_product_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Product not found';
    END IF;

    -- close the currently open price the day before the new one starts
    UPDATE product_price
       SET valid_to = DATE_SUB(p_effective, INTERVAL 1 DAY)
     WHERE product_id = p_product_id
       AND valid_to IS NULL
       AND valid_from < p_effective;

    -- open the new price (overlap trigger checks it)
    INSERT INTO product_price (product_id, cost_price, sell_price, valid_from, valid_to)
    VALUES (p_product_id, p_cost, p_sell, p_effective, NULL);

    COMMIT;
    SELECT * FROM product_price WHERE product_id = p_product_id ORDER BY valid_from;
END$$
DELIMITER ;

-- ---------- 4. Roles ----------
CREATE ROLE admin_role;
CREATE ROLE staff_role;

-- admin: full access to the whole database
GRANT ALL PRIVILEGES ON inventory_db.* TO admin_role;

-- staff: read-only, only through views / one report procedure
GRANT SELECT  ON inventory_db.v_current_stock   TO staff_role;
GRANT SELECT  ON inventory_db.v_low_stock       TO staff_role;
GRANT SELECT  ON inventory_db.v_product_catalog TO staff_role;
GRANT SELECT  ON inventory_db.v_my_transactions TO staff_role;
GRANT EXECUTE ON PROCEDURE inventory_db.sp_monthly_movement TO staff_role;

-- ---------- 5. MySQL accounts ----------
CREATE USER 'inv_admin'@'localhost' IDENTIFIED BY 'Admin@123';
CREATE USER 'staff1'@'localhost'    IDENTIFIED BY 'Staff@123';

GRANT admin_role TO 'inv_admin'@'localhost';
GRANT staff_role TO 'staff1'@'localhost';
SET DEFAULT ROLE admin_role TO 'inv_admin'@'localhost';
SET DEFAULT ROLE staff_role TO 'staff1'@'localhost';

-- ---------- 6. A few entries recorded by staff1 (user_id 2), dated November ----------
-- (inserted only once; Aug-Oct closings are not affected)
INSERT INTO stock_transaction (product_id, txn_type, quantity, txn_date, done_by)
SELECT x.product_id, x.txn_type, x.quantity, x.txn_date, x.done_by
FROM (
    SELECT 7  AS product_id, 'IN' AS txn_type, 20 AS quantity, '2026-11-05 10:00:00' AS txn_date, 2 AS done_by
    UNION ALL SELECT 5,  'IN', 25, '2026-11-05 10:30:00', 2
    UNION ALL SELECT 12, 'IN', 15, '2026-11-05 11:00:00', 2
) x
WHERE NOT EXISTS (SELECT 1 FROM stock_transaction WHERE done_by = 2);

-- ---------- 7. Show what was granted (screenshot these) ----------
SHOW GRANTS FOR 'inv_admin'@'localhost' USING admin_role;
SHOW GRANTS FOR 'staff1'@'localhost'    USING staff_role;