-- 创建视图
-- 文件: 03_create_views.sql
-- 描述: 创建常用的数据视图

-- 创建用户订单汇总视图
CREATE OR REPLACE VIEW `v_user_order_summary` AS
SELECT 
    u.id AS user_id,
    u.username,
    u.email,
    COUNT(DISTINCT o.id) AS order_count,
    SUM(o.total_amount) AS total_spent,
    MAX(o.created_at) AS last_order_date
FROM users u
LEFT JOIN orders o ON u.id = o.user_id
GROUP BY u.id, u.username, u.email;

-- 创建产品销售统计视图
CREATE OR REPLACE VIEW `v_product_sales` AS
SELECT 
    p.id AS product_id,
    p.name AS product_name,
    p.category,
    p.price AS current_price,
    COUNT(DISTINCT oi.order_id) AS order_count,
    SUM(oi.quantity) AS total_quantity_sold,
    SUM(oi.quantity * oi.price) AS total_revenue
FROM products p
LEFT JOIN order_items oi ON p.id = oi.product_id
GROUP BY p.id, p.name, p.category, p.price;

-- 创建订单详情视图
CREATE OR REPLACE VIEW `v_order_details` AS
SELECT 
    o.id AS order_id,
    o.order_no,
    o.status AS order_status,
    o.created_at AS order_date,
    u.username,
    u.email,
    p.name AS product_name,
    oi.quantity,
    oi.price,
    (oi.quantity * oi.price) AS subtotal
FROM orders o
INNER JOIN users u ON o.user_id = u.id
INNER JOIN order_items oi ON o.id = oi.order_id
INNER JOIN products p ON oi.product_id = p.id;

-- 创建库存预警视图
CREATE OR REPLACE VIEW `v_low_stock_products` AS
SELECT 
    id,
    name,
    stock,
    category,
    CASE 
        WHEN stock = 0 THEN '缺货'
        WHEN stock < 10 THEN '库存极低'
        WHEN stock < 50 THEN '库存偏低'
        ELSE '库存正常'
    END AS stock_status
FROM products
WHERE status = 'active' AND stock < 50
ORDER BY stock ASC;

-- 显示创建的视图
SHOW FULL TABLES WHERE Table_type = 'VIEW';