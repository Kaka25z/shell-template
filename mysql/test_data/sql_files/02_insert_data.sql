-- 插入测试数据
-- 文件: 02_insert_data.sql
-- 描述: 插入初始测试数据

-- 插入用户数据
INSERT INTO `users` (`username`, `email`, `password`) VALUES
('admin', 'admin@example.com', MD5('admin123')),
('john_doe', 'john@example.com', MD5('password123')),
('jane_smith', 'jane@example.com', MD5('password123')),
('test_user', 'test@example.com', MD5('test123')),
('demo_user', 'demo@example.com', MD5('demo123'));

-- 插入产品数据
INSERT INTO `products` (`name`, `description`, `price`, `stock`, `category`, `status`) VALUES
('笔记本电脑', '高性能商务笔记本，Intel i7处理器，16GB内存', 5999.00, 50, '电子产品', 'active'),
('无线鼠标', '2.4G无线鼠标，人体工学设计', 89.00, 200, '电脑配件', 'active'),
('机械键盘', 'Cherry轴机械键盘，RGB背光', 399.00, 100, '电脑配件', 'active'),
('显示器', '27寸4K显示器，IPS屏幕', 2499.00, 30, '电子产品', 'active'),
('USB集线器', 'USB 3.0集线器，4口扩展', 59.00, 500, '电脑配件', 'active'),
('移动硬盘', '1TB移动硬盘，USB3.0接口', 299.00, 150, '存储设备', 'active'),
('网线', '六类网线，1米', 9.90, 1000, '网络设备', 'active'),
('路由器', '千兆无线路由器，双频WiFi', 199.00, 80, '网络设备', 'active'),
('耳机', '头戴式耳机，主动降噪', 799.00, 60, '音频设备', 'active'),
('摄像头', '1080P高清摄像头，自动对焦', 199.00, 120, '电脑配件', 'active');

-- 插入订单数据
INSERT INTO `orders` (`order_no`, `user_id`, `total_amount`, `status`) VALUES
('ORD202401001', 2, 6088.00, 'completed'),
('ORD202401002', 3, 488.00, 'shipped'),
('ORD202401003', 4, 2558.00, 'paid'),
('ORD202401004', 5, 299.00, 'pending'),
('ORD202401005', 2, 998.00, 'completed');

-- 插入订单详情数据
INSERT INTO `order_items` (`order_id`, `product_id`, `quantity`, `price`) VALUES
(1, 1, 1, 5999.00),
(1, 2, 1, 89.00),
(2, 3, 1, 399.00),
(2, 2, 1, 89.00),
(3, 4, 1, 2499.00),
(3, 5, 1, 59.00),
(4, 6, 1, 299.00),
(5, 9, 1, 799.00),
(5, 10, 1, 199.00);

-- 插入操作日志数据
INSERT INTO `operation_logs` (`user_id`, `operation`, `table_name`, `record_id`, `details`, `ip_address`) VALUES
(1, 'CREATE', 'users', 2, '{"action": "create_user", "username": "john_doe"}', '192.168.1.100'),
(1, 'CREATE', 'products', 1, '{"action": "add_product", "name": "笔记本电脑"}', '192.168.1.100'),
(2, 'CREATE', 'orders', 1, '{"action": "place_order", "amount": 6088.00}', '192.168.1.101'),
(1, 'UPDATE', 'orders', 1, '{"action": "update_status", "from": "pending", "to": "completed"}', '192.168.1.100'),
(3, 'CREATE', 'orders', 2, '{"action": "place_order", "amount": 488.00}', '192.168.1.102');

-- 显示插入的数据统计
SELECT 'users' as table_name, COUNT(*) as count FROM users
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'operation_logs', COUNT(*) FROM operation_logs;