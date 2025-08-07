-- 创建存储过程和函数
-- 文件: 04_create_procedures.sql
-- 描述: 创建常用的存储过程和函数

DELIMITER $$

-- 存储过程：获取用户订单统计
CREATE PROCEDURE `sp_get_user_statistics`(
    IN p_user_id INT
)
BEGIN
    -- 用户基本信息
    SELECT 
        id,
        username,
        email,
        created_at
    FROM users 
    WHERE id = p_user_id;
    
    -- 用户订单统计
    SELECT 
        COUNT(*) AS total_orders,
        SUM(total_amount) AS total_spent,
        AVG(total_amount) AS avg_order_amount,
        MAX(created_at) AS last_order_date
    FROM orders 
    WHERE user_id = p_user_id;
    
    -- 最近的订单
    SELECT 
        order_no,
        total_amount,
        status,
        created_at
    FROM orders 
    WHERE user_id = p_user_id
    ORDER BY created_at DESC
    LIMIT 5;
END$$

-- 存储过程：更新产品库存
CREATE PROCEDURE `sp_update_stock`(
    IN p_product_id INT,
    IN p_quantity INT,
    IN p_operation VARCHAR(10) -- 'add' 或 'subtract'
)
BEGIN
    DECLARE v_current_stock INT;
    DECLARE v_new_stock INT;
    
    -- 获取当前库存
    SELECT stock INTO v_current_stock
    FROM products
    WHERE id = p_product_id
    FOR UPDATE;
    
    -- 计算新库存
    IF p_operation = 'add' THEN
        SET v_new_stock = v_current_stock + p_quantity;
    ELSEIF p_operation = 'subtract' THEN
        SET v_new_stock = v_current_stock - p_quantity;
    ELSE
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = '无效的操作类型';
    END IF;
    
    -- 检查库存是否足够
    IF v_new_stock < 0 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = '库存不足';
    END IF;
    
    -- 更新库存
    UPDATE products 
    SET stock = v_new_stock,
        updated_at = CURRENT_TIMESTAMP
    WHERE id = p_product_id;
    
    -- 返回更新后的库存信息
    SELECT 
        id,
        name,
        stock AS new_stock,
        updated_at
    FROM products
    WHERE id = p_product_id;
END$$

-- 函数：计算订单折扣
CREATE FUNCTION `fn_calculate_discount`(
    p_order_amount DECIMAL(10,2),
    p_user_level VARCHAR(20)
) RETURNS DECIMAL(10,2)
DETERMINISTIC
BEGIN
    DECLARE v_discount DECIMAL(10,2) DEFAULT 0;
    
    -- 根据用户等级计算折扣
    CASE p_user_level
        WHEN 'VIP' THEN
            SET v_discount = p_order_amount * 0.20; -- VIP享受20%折扣
        WHEN 'GOLD' THEN
            SET v_discount = p_order_amount * 0.15; -- 金牌会员15%折扣
        WHEN 'SILVER' THEN
            SET v_discount = p_order_amount * 0.10; -- 银牌会员10%折扣
        ELSE
            -- 根据订单金额计算折扣
            IF p_order_amount >= 1000 THEN
                SET v_discount = p_order_amount * 0.05; -- 满1000元5%折扣
            END IF;
    END CASE;
    
    RETURN v_discount;
END$$

-- 存储过程：生成销售报表
CREATE PROCEDURE `sp_generate_sales_report`(
    IN p_start_date DATE,
    IN p_end_date DATE
)
BEGIN
    -- 销售总览
    SELECT 
        COUNT(DISTINCT o.id) AS total_orders,
        COUNT(DISTINCT o.user_id) AS unique_customers,
        SUM(o.total_amount) AS total_revenue,
        AVG(o.total_amount) AS avg_order_value
    FROM orders o
    WHERE o.created_at BETWEEN p_start_date AND p_end_date
        AND o.status IN ('paid', 'shipped', 'completed');
    
    -- 按产品分类统计
    SELECT 
        p.category,
        COUNT(DISTINCT oi.order_id) AS order_count,
        SUM(oi.quantity) AS units_sold,
        SUM(oi.quantity * oi.price) AS revenue
    FROM order_items oi
    INNER JOIN orders o ON oi.order_id = o.id
    INNER JOIN products p ON oi.product_id = p.id
    WHERE o.created_at BETWEEN p_start_date AND p_end_date
        AND o.status IN ('paid', 'shipped', 'completed')
    GROUP BY p.category
    ORDER BY revenue DESC;
    
    -- 热销产品TOP 10
    SELECT 
        p.id,
        p.name,
        p.category,
        SUM(oi.quantity) AS units_sold,
        SUM(oi.quantity * oi.price) AS revenue
    FROM order_items oi
    INNER JOIN orders o ON oi.order_id = o.id
    INNER JOIN products p ON oi.product_id = p.id
    WHERE o.created_at BETWEEN p_start_date AND p_end_date
        AND o.status IN ('paid', 'shipped', 'completed')
    GROUP BY p.id, p.name, p.category
    ORDER BY units_sold DESC
    LIMIT 10;
END$$

DELIMITER ;

-- 显示创建的存储过程和函数
SHOW PROCEDURE STATUS WHERE Db = DATABASE();
SHOW FUNCTION STATUS WHERE Db = DATABASE();