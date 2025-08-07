-- 主从复制测试数据
-- 文件: 07_replication_test_data.sql
-- 描述: 插入用于主从复制测试的基础数据

-- =============================================
-- 性能测试数据
-- =============================================

-- 插入性能测试数据
INSERT INTO `repl_performance_test` (`test_type`, `batch_id`, `data_size`, `test_data`, `server_id`) VALUES
('INSERT', 1, 'small', '小数据量测试 - 主从复制性能测试数据1', @@server_id),
('INSERT', 1, 'medium', '中等数据量测试 - 这是一段较长的测试数据，用于验证主从复制在处理中等长度文本时的性能表现', @@server_id),
('INSERT', 1, 'large', '大数据量测试 - ' || REPEAT('这是用于测试大数据量主从复制性能的长文本内容。', 50), @@server_id),
('UPDATE', 2, 'small', '更新操作测试数据', @@server_id),
('DELETE', 3, 'small', '删除操作测试数据', @@server_id);

-- 插入更多批次数据用于测试
INSERT INTO `repl_performance_test` (`test_type`, `batch_id`, `data_size`, `test_data`, `server_id`)
SELECT 
    'INSERT' as test_type,
    2 as batch_id,
    'medium' as data_size,
    CONCAT('批量测试数据 - 序号: ', n.num, ' - 时间: ', NOW()) as test_data,
    @@server_id as server_id
FROM (
    SELECT 1 as num UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5
    UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10
) n;

-- =============================================
-- 一致性测试数据
-- =============================================

-- 插入数据一致性测试记录
INSERT INTO `repl_consistency_test` (`test_name`, `master_value`, `is_consistent`, `remarks`) VALUES
('用户数据一致性检查', '预期值：用户总数应为5', NULL, '检查主从库用户表数据是否一致'),
('产品数据一致性检查', '预期值：产品总数应为10', NULL, '检查主从库产品表数据是否一致'),
('订单数据一致性检查', '预期值：订单总数应为5', NULL, '检查主从库订单表数据是否一致'),
('库存数据一致性检查', '预期值：所有产品库存总和', NULL, '检查主从库库存数据是否一致');

-- =============================================
-- 延迟测试数据
-- =============================================

-- 插入延迟测试数据
INSERT INTO `repl_latency_test` (`test_uuid`, `master_timestamp`, `status`) VALUES
(UUID(), NOW(6), 'pending'),
(UUID(), NOW(6), 'pending'),
(UUID(), NOW(6), 'pending');

-- =============================================
-- 事务完整性测试数据
-- =============================================

-- 插入事务测试数据
INSERT INTO `repl_transaction_test` (`transaction_id`, `step_number`, `operation_type`, `table_name`, `record_id`, `after_value`, `execution_order`) VALUES
('TXN001', 1, 'INSERT', 'users', 100, '{"username": "test_user_100", "email": "test100@example.com"}', 1),
('TXN001', 2, 'INSERT', 'orders', 100, '{"order_no": "ORD202401100", "user_id": 100, "total_amount": 999.00}', 2),
('TXN001', 3, 'UPDATE', 'users', 100, '{"last_login": "2024-01-01 10:00:00"}', 3),
('TXN002', 1, 'UPDATE', 'products', 1, '{"stock": 45}', 1),
('TXN002', 2, 'INSERT', 'operation_logs', 200, '{"operation": "stock_update", "product_id": 1}', 2);

-- =============================================
-- 大数据量测试数据
-- =============================================

-- 生成大数据量测试数据
INSERT INTO `repl_bulk_data_test` (`batch_number`, `record_number`, `random_string`, `random_number`, `random_date`, `json_data`)
SELECT 
    1 as batch_number,
    n.num as record_number,
    CONCAT('测试数据_', n.num, '_', MD5(RAND())) as random_string,
    ROUND(RAND() * 10000, 2) as random_number,
    DATE_ADD('2024-01-01', INTERVAL FLOOR(RAND() * 365) DAY) as random_date,
    JSON_OBJECT(
        'id', n.num,
        'type', 'bulk_test',
        'created_by', 'replication_test',
        'random_value', RAND()
    ) as json_data
FROM (
    SELECT 1 as num UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5
    UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10
    UNION SELECT 11 UNION SELECT 12 UNION SELECT 13 UNION SELECT 14 UNION SELECT 15
    UNION SELECT 16 UNION SELECT 17 UNION SELECT 18 UNION SELECT 19 UNION SELECT 20
) n;

-- 插入第二批大数据量测试数据
INSERT INTO `repl_bulk_data_test` (`batch_number`, `record_number`, `random_string`, `random_number`, `random_date`, `json_data`)
SELECT 
    2 as batch_number,
    n.num as record_number,
    CONCAT('大批量数据_', n.num, '_', SUBSTRING(MD5(RAND()), 1, 10)) as random_string,
    ROUND(RAND() * 50000, 2) as random_number,
    DATE_ADD('2024-06-01', INTERVAL FLOOR(RAND() * 180) DAY) as random_date,
    JSON_OBJECT(
        'batch', 2,
        'sequence', n.num,
        'test_type', 'performance',
        'data_size', 'large',
        'timestamp', UNIX_TIMESTAMP()
    ) as json_data
FROM (
    SELECT 1 as num UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5
    UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10
    UNION SELECT 11 UNION SELECT 12 UNION SELECT 13 UNION SELECT 14 UNION SELECT 15
) n;

-- =============================================
-- 监控日志初始数据
-- =============================================

-- 插入主服务器监控记录
INSERT INTO `repl_monitor_log` (`server_role`, `server_id`, `master_log_file`, `master_log_pos`, `slave_io_running`, `slave_sql_running`) VALUES
('master', @@server_id, 'mysql-bin.000001', 154, NULL, NULL);

-- =============================================
-- 为现有业务表添加测试数据
-- =============================================

-- 为用户表添加更多测试用户
INSERT INTO `users` (`username`, `email`, `password`) VALUES
('repl_test_user1', 'repl1@test.com', MD5('test123')),
('repl_test_user2', 'repl2@test.com', MD5('test123')),
('repl_test_user3', 'repl3@test.com', MD5('test123'));

-- 为产品表添加更多测试产品
INSERT INTO `products` (`name`, `description`, `price`, `stock`, `category`, `status`) VALUES
('复制测试商品1', '用于测试主从复制功能的商品', 199.99, 100, '测试分类', 'active'),
('复制测试商品2', '高并发写入测试商品', 299.99, 200, '测试分类', 'active'),
('复制测试商品3', '数据一致性测试商品', 399.99, 150, '测试分类', 'active');

-- 添加一些新订单用于测试
INSERT INTO `orders` (`order_no`, `user_id`, `total_amount`, `status`) VALUES
('REPL202401001', 6, 199.99, 'pending'),
('REPL202401002', 7, 599.98, 'paid'),
('REPL202401003', 8, 399.99, 'completed');

-- 添加对应的订单详情
INSERT INTO `order_items` (`order_id`, `product_id`, `quantity`, `price`) 
SELECT 
    o.id as order_id,
    11 as product_id,  -- 复制测试商品1
    1 as quantity,
    199.99 as price
FROM `orders` o 
WHERE o.order_no = 'REPL202401001';

-- =============================================
-- 显示插入的数据统计
-- =============================================

-- 统计复制测试相关表的数据量
SELECT 'repl_performance_test' as table_name, COUNT(*) as record_count FROM repl_performance_test
UNION ALL
SELECT 'repl_consistency_test', COUNT(*) FROM repl_consistency_test
UNION ALL
SELECT 'repl_latency_test', COUNT(*) FROM repl_latency_test
UNION ALL
SELECT 'repl_transaction_test', COUNT(*) FROM repl_transaction_test
UNION ALL
SELECT 'repl_bulk_data_test', COUNT(*) FROM repl_bulk_data_test
UNION ALL
SELECT 'repl_monitor_log', COUNT(*) FROM repl_monitor_log
ORDER BY table_name;

-- 显示一些样本数据
SELECT '=== 性能测试数据样本 ===' as info;
SELECT test_type, batch_id, data_size, LEFT(test_data, 50) as sample_data, created_at 
FROM repl_performance_test 
LIMIT 5;

SELECT '=== 大数据量测试样本 ===' as info;
SELECT batch_number, record_number, LEFT(random_string, 30) as sample_string, random_number, random_date 
FROM repl_bulk_data_test 
LIMIT 5;