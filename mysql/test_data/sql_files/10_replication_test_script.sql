-- 主从复制功能测试脚本
-- 文件: 10_replication_test_script.sql
-- 描述: 提供完整的主从复制测试流程和验证脚本

-- =============================================
-- 主从复制测试执行脚本
-- =============================================

-- 测试前环境检查
SELECT '=========================================' as '';
SELECT '          主从复制测试开始             ' as '';
SELECT '=========================================' as '';

-- 1. 环境检查
SELECT '=== 1. 环境检查 ===' as '测试步骤';

-- 检查服务器配置
SELECT 
    '服务器配置检查' as '检查项',
    @@hostname as '主机名',
    @@server_id as '服务器ID',
    @@port as '端口',
    CASE WHEN @@log_bin = 1 THEN '✓ 已启用' ELSE '✗ 未启用' END as '二进制日志状态';

-- 检查复制用户
SELECT '复制用户检查' as '检查项';
SELECT 
    CASE WHEN COUNT(*) > 0 THEN '✓ 复制用户存在' ELSE '✗ 复制用户不存在' END as '状态'
FROM mysql.user 
WHERE User = 'repl_user' AND Host = '%';

-- 2. 基础功能测试
SELECT '=== 2. 基础功能测试 ===' as '测试步骤';

-- 插入测试数据到replication_test表
INSERT INTO replication_test (test_data, server_info) VALUES 
('测试数据 - ' || NOW(), CONCAT('Server: ', @@server_id, ' Host: ', @@hostname));

-- 显示最新插入的数据
SELECT 
    '最新测试数据' as '类型',
    id, test_data, sync_time, server_info
FROM replication_test 
ORDER BY id DESC 
LIMIT 3;

-- 3. 批量数据测试
SELECT '=== 3. 批量数据测试 ===' as '测试步骤';

-- 调用批量插入测试
CALL sp_batch_insert_test(20, 100);

-- 检查批量数据插入结果
SELECT 
    '批量测试结果' as '类型',
    test_type as '测试类型',
    batch_id as '批次ID',
    COUNT(*) as '记录数',
    AVG(execution_time) as '平均执行时间',
    MIN(created_at) as '开始时间',
    MAX(created_at) as '结束时间'
FROM repl_performance_test 
WHERE batch_id = 100
GROUP BY test_type, batch_id;

-- 4. 高频更新测试
SELECT '=== 4. 高频更新测试 ===' as '测试步骤';

-- 执行高频更新测试
CALL sp_high_frequency_update_test(10, 'products');

-- 检查更新测试结果
SELECT 
    '更新测试结果' as '类型',
    COUNT(*) as '操作记录数',
    MAX(created_at) as '最后操作时间'
FROM operation_logs 
WHERE operation = 'UPDATE' 
AND table_name = 'products'
AND created_at >= DATE_SUB(NOW(), INTERVAL 5 MINUTE);

-- 5. 事务完整性测试
SELECT '=== 5. 事务完整性测试 ===' as '测试步骤';

-- 执行事务测试
CALL sp_transaction_integrity_test(5);

-- 检查事务测试结果
SELECT 
    '事务测试结果' as '类型',
    COUNT(DISTINCT transaction_id) as '事务总数',
    SUM(CASE WHEN operation_type = 'COMMIT' THEN 1 ELSE 0 END) as '提交事务数',
    SUM(CASE WHEN operation_type = 'ROLLBACK' THEN 1 ELSE 0 END) as '回滚事务数'
FROM repl_transaction_test 
WHERE created_at >= DATE_SUB(NOW(), INTERVAL 10 MINUTE);

-- 6. 延迟测试
SELECT '=== 6. 延迟测试 ===' as '测试步骤';

-- 执行延迟测试
CALL sp_test_replication_delay();

-- 显示最近的延迟测试记录
SELECT 
    '延迟测试记录' as '类型',
    test_uuid as '测试UUID',
    master_timestamp as '主库时间',
    status as '状态',
    '需要在从库执行更新语句' as '说明'
FROM repl_latency_test 
WHERE status = 'pending'
ORDER BY master_timestamp DESC 
LIMIT 3;

-- 7. 数据一致性检查
SELECT '=== 7. 数据一致性检查 ===' as '测试步骤';

-- 执行一致性检查
CALL sp_check_data_consistency();

-- 显示一致性检查结果
SELECT * FROM v_consistency_report ORDER BY check_time DESC LIMIT 5;

-- 8. 大数据量测试
SELECT '=== 8. 大数据量测试 ===' as '测试步骤';

-- 插入大批量测试数据
INSERT INTO repl_bulk_data_test (batch_number, record_number, random_string, random_number, random_date, json_data)
SELECT 
    999 as batch_number,
    n.num as record_number,
    CONCAT('压力测试_', n.num, '_', SUBSTRING(MD5(RAND()), 1, 8)) as random_string,
    ROUND(RAND() * 100000, 2) as random_number,
    DATE_ADD('2024-01-01', INTERVAL FLOOR(RAND() * 365) DAY) as random_date,
    JSON_OBJECT(
        'test_type', 'bulk_stress',
        'batch', 999,
        'sequence', n.num,
        'timestamp', UNIX_TIMESTAMP(),
        'random_data', RAND()
    ) as json_data
FROM (
    SELECT 1 as num UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5
    UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10
    UNION SELECT 11 UNION SELECT 12 UNION SELECT 13 UNION SELECT 14 UNION SELECT 15
    UNION SELECT 16 UNION SELECT 17 UNION SELECT 18 UNION SELECT 19 UNION SELECT 20
    UNION SELECT 21 UNION SELECT 22 UNION SELECT 23 UNION SELECT 24 UNION SELECT 25
) n;

-- 检查大数据量插入结果
SELECT 
    '大数据量测试结果' as '类型',
    batch_number as '批次号',
    COUNT(*) as '记录数',
    MIN(created_at) as '开始时间',
    MAX(created_at) as '结束时间',
    TIMESTAMPDIFF(SECOND, MIN(created_at), MAX(created_at)) as '插入耗时(秒)'
FROM repl_bulk_data_test 
WHERE batch_number = 999
GROUP BY batch_number;

-- =============================================
-- 主从状态检查脚本
-- =============================================

SELECT '=== 9. 主从状态检查 ===' as '测试步骤';

-- 检查主服务器状态（需要在主服务器执行）
SELECT '--- 主服务器状态检查 ---' as '';
SHOW MASTER STATUS;

-- 显示二进制日志文件
SELECT 
    '二进制日志文件' as '类型',
    LOG_NAME as '日志文件',
    FILE_SIZE as '文件大小(字节)'
FROM INFORMATION_SCHEMA.BINARY_LOG_FILES 
ORDER BY LOG_NAME DESC 
LIMIT 5;

-- 显示最近的二进制日志事件（示例，实际需要根据日志文件名调整）
-- SHOW BINLOG EVENTS LIMIT 10;

-- =============================================
-- 从服务器验证脚本（需要在从服务器执行）
-- =============================================

SELECT '=== 10. 从服务器验证指南 ===' as '测试步骤';

SELECT '请在从服务器执行以下命令验证同步状态：' as '说明';

SELECT 'SHOW SLAVE STATUS\\G' as '命令1_检查从服务器状态';

SELECT 'SELECT COUNT(*) FROM replication_test;' as '命令2_检查基础测试数据同步';

SELECT 'SELECT COUNT(*) FROM repl_performance_test WHERE batch_id = 100;' as '命令3_检查批量测试数据同步';

SELECT 'SELECT COUNT(*) FROM repl_bulk_data_test WHERE batch_number = 999;' as '命令4_检查大数据量同步';

SELECT 'SELECT COUNT(DISTINCT transaction_id) FROM repl_transaction_test WHERE created_at >= DATE_SUB(NOW(), INTERVAL 1 HOUR);' as '命令5_检查事务数据同步';

-- =============================================
-- 性能统计报告
-- =============================================

SELECT '=== 11. 性能统计报告 ===' as '测试步骤';

-- 显示性能测试统计
SELECT * FROM v_replication_performance;

-- 显示监控汇总
SELECT * FROM v_monitor_summary;

-- 显示表数据统计
SELECT 
    '数据统计' as '类型',
    'users' as '表名', 
    COUNT(*) as '记录数',
    MAX(created_at) as '最新记录时间'
FROM users
UNION ALL
SELECT '数据统计', 'products', COUNT(*), MAX(created_at) FROM products
UNION ALL
SELECT '数据统计', 'orders', COUNT(*), MAX(created_at) FROM orders
UNION ALL
SELECT '数据统计', 'replication_test', COUNT(*), MAX(sync_time) FROM replication_test
UNION ALL
SELECT '数据统计', 'repl_performance_test', COUNT(*), MAX(created_at) FROM repl_performance_test
UNION ALL
SELECT '数据统计', 'repl_bulk_data_test', COUNT(*), MAX(created_at) FROM repl_bulk_data_test;

-- =============================================
-- 测试完成总结
-- =============================================

SELECT '=========================================' as '';
SELECT '          主从复制测试完成             ' as '';
SELECT '=========================================' as '';

SELECT 
    '测试总结' as '项目',
    '已完成所有测试项目' as '状态',
    NOW() as '完成时间',
    '请检查从服务器数据同步情况' as '下一步操作';

-- 显示需要在从服务器执行的验证SQL
SELECT '--- 从服务器验证SQL汇总 ---' as '';

SELECT 
    '-- 1. 检查主要表数据同步情况' as '验证SQL',
    '' as '',
    '' as '',
    '' as ''
UNION ALL
SELECT 'SELECT ''users'' as table_name, COUNT(*) as count FROM users', 'UNION ALL', '', ''
UNION ALL
SELECT 'SELECT ''products'', COUNT(*) FROM products', 'UNION ALL', '', ''
UNION ALL  
SELECT 'SELECT ''orders'', COUNT(*) FROM orders', 'UNION ALL', '', ''
UNION ALL
SELECT 'SELECT ''replication_test'', COUNT(*) FROM replication_test;', '', '', ''
UNION ALL
SELECT '', '', '', ''
UNION ALL
SELECT '-- 2. 检查测试表数据同步情况', '', '', ''
UNION ALL
SELECT 'SELECT ''repl_performance_test'' as table_name, COUNT(*) as count FROM repl_performance_test', 'UNION ALL', '', ''
UNION ALL
SELECT 'SELECT ''repl_bulk_data_test'', COUNT(*) FROM repl_bulk_data_test', 'UNION ALL', '', ''
UNION ALL
SELECT 'SELECT ''repl_transaction_test'', COUNT(*) FROM repl_transaction_test;', '', '', ''
UNION ALL
SELECT '', '', '', ''
UNION ALL
SELECT '-- 3. 更新延迟测试记录（替换UUID为实际值）', '', '', ''
UNION ALL
SELECT 'UPDATE repl_latency_test', '', '', ''
UNION ALL
SELECT 'SET slave_timestamp = NOW(6), status = ''synced'',', '', '', ''  
UNION ALL
SELECT 'latency_ms = ROUND((UNIX_TIMESTAMP(NOW(6)) - UNIX_TIMESTAMP(master_timestamp)) * 1000, 3)', '', '', ''
UNION ALL
SELECT 'WHERE status = ''pending'';', '', '', '';