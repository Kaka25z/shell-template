-- 主从复制状态监控视图和查询
-- 文件: 08_replication_monitoring.sql
-- 描述: 创建用于监控主从复制状态的视图和查询语句

-- =============================================
-- 主从复制状态监控视图
-- =============================================

-- 创建主服务器状态视图
CREATE OR REPLACE VIEW `v_master_status` AS
SELECT 
    @@hostname as '主机名',
    @@server_id as '服务器ID',
    @@port as '端口',
    CASE WHEN @@log_bin = 1 THEN '已启用' ELSE '未启用' END as '二进制日志',
    @@binlog_format as '日志格式',
    @@sync_binlog as '同步写入',
    @@innodb_flush_log_at_trx_commit as 'InnoDB日志提交',
    NOW() as '检查时间';

-- 创建复制延迟监控视图
CREATE OR REPLACE VIEW `v_replication_delay` AS
SELECT 
    t.id,
    t.test_uuid,
    t.master_timestamp,
    t.slave_timestamp,
    CASE 
        WHEN t.slave_timestamp IS NOT NULL THEN
            ROUND((UNIX_TIMESTAMP(t.slave_timestamp) - UNIX_TIMESTAMP(t.master_timestamp)) * 1000, 3)
        ELSE NULL
    END as '延迟毫秒',
    t.status as '状态',
    CASE 
        WHEN t.status = 'synced' AND t.slave_timestamp IS NOT NULL THEN '正常'
        WHEN t.status = 'pending' THEN '等待同步'
        WHEN t.status = 'timeout' THEN '超时'
        ELSE '未知'
    END as '状态说明'
FROM repl_latency_test t
ORDER BY t.id DESC;

-- 创建数据一致性检查视图
CREATE OR REPLACE VIEW `v_consistency_report` AS
SELECT 
    ct.test_name as '测试项目',
    ct.master_value as '主库值',
    ct.slave_value as '从库值',
    CASE 
        WHEN ct.is_consistent = 1 THEN '✓ 一致'
        WHEN ct.is_consistent = 0 THEN '✗ 不一致'
        ELSE '未检查'
    END as '一致性状态',
    ct.check_time as '检查时间',
    ct.remarks as '备注'
FROM repl_consistency_test ct
ORDER BY ct.check_time DESC;

-- 创建复制性能统计视图
CREATE OR REPLACE VIEW `v_replication_performance` AS
SELECT 
    test_type as '操作类型',
    COUNT(*) as '测试次数',
    AVG(execution_time) as '平均执行时间',
    MIN(execution_time) as '最小执行时间',
    MAX(execution_time) as '最大执行时间',
    COUNT(DISTINCT batch_id) as '批次数量',
    MIN(created_at) as '开始时间',
    MAX(created_at) as '结束时间'
FROM repl_performance_test
WHERE execution_time IS NOT NULL
GROUP BY test_type
ORDER BY test_type;

-- 创建监控日志汇总视图
CREATE OR REPLACE VIEW `v_monitor_summary` AS
SELECT 
    server_role as '服务器角色',
    server_id as '服务器ID',
    COUNT(*) as '监控记录数',
    MAX(check_time) as '最后检查时间',
    CASE 
        WHEN server_role = 'slave' THEN
            CASE 
                WHEN slave_io_running = 'Yes' AND slave_sql_running = 'Yes' THEN '正常运行'
                WHEN slave_io_running = 'No' OR slave_sql_running = 'No' THEN '复制停止'
                WHEN slave_io_running = 'Connecting' THEN '连接中'
                ELSE '状态未知'
            END
        ELSE '主服务器'
    END as '复制状态',
    AVG(seconds_behind_master) as '平均延迟秒数'
FROM repl_monitor_log
GROUP BY server_role, server_id
ORDER BY server_role, server_id;

-- =============================================
-- 主从复制检查查询语句
-- =============================================

-- 检查主服务器配置
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS `sp_check_master_config`()
BEGIN
    SELECT '=== 主服务器配置检查 ===' as '检查项目';
    
    -- 基本配置检查
    SELECT 
        '服务器基本信息' as '检查类型',
        @@hostname as '主机名',
        @@server_id as '服务器ID',
        @@port as '端口',
        @@version as '版本'
    UNION ALL
    SELECT 
        '二进制日志配置',
        CASE WHEN @@log_bin = 1 THEN '已启用' ELSE '未启用' END,
        @@binlog_format,
        @@sync_binlog,
        ''
    UNION ALL
    SELECT 
        'InnoDB配置',
        @@innodb_flush_log_at_trx_commit,
        @@innodb_support_xa,
        '',
        '';
    
    -- 检查复制用户
    SELECT '=== 复制用户检查 ===' as '检查项目';
    SELECT 
        User as '用户名',
        Host as '允许主机',
        plugin as '认证方式',
        account_locked as '账户状态'
    FROM mysql.user 
    WHERE User = 'repl_user';
    
    -- 检查当前二进制日志状态
    SELECT '=== 二进制日志状态 ===' as '检查项目';
    SHOW MASTER STATUS;
END //
DELIMITER ;

-- 检查从服务器状态
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS `sp_check_slave_status`()
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE slave_status TEXT;
    
    SELECT '=== 从服务器状态检查 ===' as '检查项目';
    
    -- 显示从服务器状态
    SHOW SLAVE STATUS\G
    
    -- 记录监控日志
    INSERT INTO repl_monitor_log (
        server_role, 
        server_id, 
        slave_io_running, 
        slave_sql_running,
        seconds_behind_master
    ) 
    SELECT 
        'slave',
        @@server_id,
        'Yes',  -- 这里需要根据实际SHOW SLAVE STATUS结果调整
        'Yes',
        0;
END //
DELIMITER ;

-- 测试主从复制延迟
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS `sp_test_replication_delay`()
BEGIN
    DECLARE test_uuid_var VARCHAR(36);
    DECLARE start_time TIMESTAMP(6);
    
    -- 生成测试UUID和时间戳
    SET test_uuid_var = UUID();
    SET start_time = NOW(6);
    
    -- 在主库插入测试记录
    INSERT INTO repl_latency_test (test_uuid, master_timestamp, status)
    VALUES (test_uuid_var, start_time, 'pending');
    
    SELECT 
        '延迟测试已启动' as '状态',
        test_uuid_var as '测试UUID',
        start_time as '主库时间戳',
        '请在从库运行更新语句检查延迟' as '说明';
        
    -- 显示测试SQL（需要在从库执行）
    SELECT CONCAT(
        'UPDATE repl_latency_test SET slave_timestamp = NOW(6), status = ''synced'', ',
        'latency_ms = ROUND((UNIX_TIMESTAMP(NOW(6)) - UNIX_TIMESTAMP(master_timestamp)) * 1000, 3) ',
        'WHERE test_uuid = ''', test_uuid_var, ''';'
    ) as '从库执行SQL';
END //
DELIMITER ;

-- 数据一致性检查
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS `sp_check_data_consistency`()
BEGIN
    DECLARE user_count INT;
    DECLARE product_count INT;
    DECLARE order_count INT;
    
    SELECT '=== 数据一致性检查 ===' as '检查项目';
    
    -- 检查各表数据量
    SELECT COUNT(*) INTO user_count FROM users;
    SELECT COUNT(*) INTO product_count FROM products;
    SELECT COUNT(*) INTO order_count FROM orders;
    
    -- 更新一致性测试记录
    UPDATE repl_consistency_test 
    SET master_value = CONCAT('用户总数: ', user_count),
        check_time = NOW()
    WHERE test_name = '用户数据一致性检查';
    
    UPDATE repl_consistency_test 
    SET master_value = CONCAT('产品总数: ', product_count),
        check_time = NOW()
    WHERE test_name = '产品数据一致性检查';
    
    UPDATE repl_consistency_test 
    SET master_value = CONCAT('订单总数: ', order_count),
        check_time = NOW()
    WHERE test_name = '订单数据一致性检查';
    
    -- 显示检查结果
    SELECT 
        '用户表' as '表名',
        user_count as '记录数',
        '请在从库检查此数量是否一致' as '说明'
    UNION ALL
    SELECT '产品表', product_count, '请在从库检查此数量是否一致'
    UNION ALL  
    SELECT '订单表', order_count, '请在从库检查此数量是否一致';
END //
DELIMITER ;

-- =============================================
-- 显示创建的监控对象
-- =============================================

-- 显示创建的视图
SELECT '=== 已创建的监控视图 ===' as '信息';
SHOW FULL TABLES WHERE Table_type = 'VIEW' AND Tables_in_database LIKE 'v_%';

-- 显示创建的存储过程
SELECT '=== 已创建的监控存储过程 ===' as '信息';
SHOW PROCEDURE STATUS WHERE Name LIKE 'sp_check_%' OR Name LIKE 'sp_test_%';

-- 示例：查看主服务器状态
SELECT '=== 主服务器状态示例 ===' as '信息';
SELECT * FROM v_master_status;