USE inventory_db;

DROP PROCEDURE IF EXISTS sp_login;
DROP PROCEDURE IF EXISTS sp_stock_in;
DROP PROCEDURE IF EXISTS sp_add_product;

DELIMITER $$

-- ---------- LOGIN: checks username + password, returns id and role ----------
CREATE PROCEDURE sp_login(IN p_username VARCHAR(50), IN p_password VARCHAR(100))
BEGIN
    SELECT user_id, username, role
      FROM users
     WHERE username = p_username
       AND password_hash = SHA2(p_password, 256);
END$$

-- ---------- STOCK IN: goods received (trigger checks quantity > 0) ----------
CREATE PROCEDURE sp_stock_in(IN p_product_id INT, IN p_quantity INT, IN p_user_id INT)
BEGIN
    INSERT INTO stock_transaction (product_id, txn_type, quantity, txn_date, done_by)
    VALUES (p_product_id, 'IN', p_quantity, NOW(), p_user_id);
    SELECT LAST_INSERT_ID() AS txn_id;
END$$

-- ---------- ADD PRODUCT: product + its first price, all or nothing ----------
CREATE PROCEDURE sp_add_product(IN p_sku VARCHAR(20), IN p_name VARCHAR(100), IN p_unit VARCHAR(10),
                                IN p_gst DECIMAL(5,2), IN p_reorder INT,
                                IN p_category_id INT, IN p_supplier_id INT,
                                IN p_cost DECIMAL(10,2), IN p_sell DECIMAL(10,2))
BEGIN
    DECLARE v_id INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    INSERT INTO product (sku, name, unit, gst_percent, reorder_level, category_id, supplier_id)
    VALUES (p_sku, p_name, p_unit, p_gst, p_reorder, p_category_id, p_supplier_id);
    SET v_id = LAST_INSERT_ID();

    INSERT INTO product_price (product_id, cost_price, sell_price, valid_from, valid_to)
    VALUES (v_id, p_cost, p_sell, CURDATE(), NULL);

    COMMIT;
    SELECT v_id AS product_id;
END$$

DELIMITER ;

-- ---------- Login-only MySQL account (can run sp_login and nothing else) ----------
DROP USER IF EXISTS 'inv_login'@'localhost';
CREATE USER 'inv_login'@'localhost' IDENTIFIED BY 'Login@123';
GRANT EXECUTE ON PROCEDURE inventory_db.sp_login TO 'inv_login'@'localhost';

-- ---------- Quick check ----------
CALL sp_login('admin', 'admin123');   -- returns 1 row: admin
CALL sp_login('admin', 'wrong');      -- returns 0 rows