-- 主从复制测试存储过程
-- 文件: 09_replication_test_procedures.sql
-- 描述: 创建用于自动化测试主从复制功能的存储过程

DELIMITER $$

-- =============================================
-- 批量数据插入测试存储过程
-- =============================================

-- 批量插入测试数据
CREATE PROCEDURE `sp_batch_insert_test`(
    IN p_batch_size INT DEFAULT 100,
    IN p_batch_id INT DEFAULT 1
)
BEGIN
    DECLARE i INT DEFAULT 1;
    DECLARE start_time TIMESTAMP(6);
    DECLARE end_time TIMESTAMP(6);
    DECLARE execution_time DECIMAL(10,6);
    
    SET start_time = NOW(6);
    
    -- 开始批量插入
    WHILE i <= p_batch_size DO
        INSERT INTO repl_performance_test (
            test_type, 
            batch_id, 
            data_size, 
            test_data, 
            execution_time,
            server_id
        ) VALUES (
            'INSERT',
            p_batch_id,
            'medium',
            CONCAT('批量测试数据 - 批次:', p_batch_id, ' 序号:', i, ' 时间:', NOW()),
            NULL,
            @@server_id
        );
        
        SET i = i + 1;
    END WHILE;
    
    SET end_time = NOW(6);
    SET execution_time = TIMESTAMPDIFF(MICROSECOND, start_time, end_time) / 1000000;
    
    -- 更新执行时间
    UPDATE repl_performance_test 
    SET execution_time = execution_time / p_batch_size
    WHERE batch_id = p_batch_id AND test_type = 'INSERT' AND execution_time IS NULL;
    
    -- 返回测试结果
    SELECT 
        '批量插入测试完成' as '状态',
        p_batch_size as '插入记录数',
        p_batch_id as '批次ID',
        execution_time as '总执行时间(秒)',
        ROUND(execution_time / p_batch_size, 6) as '平均每条记录时间(秒)',
        @@server_id as '执行服务器ID';
END$$

-- =============================================
-- 高频更新测试存储过程
-- =============================================

-- 高频更新测试
CREATE PROCEDURE `sp_high_frequency_update_test`(
    IN p_update_count INT DEFAULT 50,
    IN p_target_table VARCHAR(50) DEFAULT 'products'
)
BEGIN
    DECLARE i INT DEFAULT 1;
    DECLARE target_id INT;
    DECLARE start_time TIMESTAMP(6);
    DECLARE end_time TIMESTAMP(6);
    DECLARE execution_time DECIMAL(10,6);
    
    SET start_time = NOW(6);
    
    -- 记录测试开始
    INSERT INTO repl_performance_test (
        test_type, batch_id, data_size, test_data, server_id
    ) VALUES (
        'UPDATE', 999, 'high_frequency', 
        CONCAT('高频更新测试开始 - 目标表:', p_target_table, ' 更新次数:', p_update_count),
        @@server_id
    );
    
    -- 执行高频更新
    WHILE i <= p_update_count DO
        -- 随机选择一个产品进行更新
        SELECT id INTO target_id FROM products ORDER BY RAND() LIMIT 1;
        
        -- 更新产品信息
        UPDATE products 
        SET 
            stock = stock + FLOOR(RAND() * 10) - 5,  -- 随机增减库存
            updated_at = NOW()
        WHERE id = target_id;
        
        -- 记录操作日志
        INSERT INTO operation_logs (
            user_id, operation, table_name, record_id, 
            details, ip_address
        ) VALUES (
            1, 'UPDATE', 'products', target_id,
            JSON_OBJECT('test_type', 'high_frequency', 'iteration', i),
            '127.0.0.1'
        );
        
        SET i = i + 1;
    END WHILE;
    
    SET end_time = NOW(6);
    SET execution_time = TIMESTAMPDIFF(MICROSECOND, start_time, end_time) / 1000000;
    
    -- 更新测试记录
    UPDATE repl_performance_test 
    SET execution_time = execution_time
    WHERE batch_id = 999 AND test_type = 'UPDATE' AND execution_time IS NULL
    ORDER BY created_at DESC LIMIT 1;
    
    -- 返回测试结果
    SELECT 
        '高频更新测试完成' as '状态',
        p_update_count as '更新次数',
        execution_time as '总执行时间(秒)',
        ROUND(execution_time / p_update_count, 6) as '平均每次更新时间(秒)';
END$$

-- =============================================  
-- 事务完整性测试存储过程
-- =============================================

-- 复杂事务测试
CREATE PROCEDURE `sp_transaction_integrity_test`(
    IN p_test_count INT DEFAULT 10
)
BEGIN
    DECLARE i INT DEFAULT 1;
    DECLARE transaction_id VARCHAR(50);
    DECLARE new_user_id INT;
    DECLARE new_order_id INT;
    DECLARE test_start_time TIMESTAMP;
    
    SET test_start_time = NOW();
    
    WHILE i <= p_test_count DO
        SET transaction_id = CONCAT('TXN_TEST_', UNIX_TIMESTAMP(), '_', i);
        
        -- 开始事务
        START TRANSACTION;
        
        -- 步骤1：创建新用户
        INSERT INTO users (username, email, password) VALUES (
            CONCAT('txn_user_', i, '_', UNIX_TIMESTAMP()),
            CONCAT('txn_test_', i, '@example.com'),
            MD5('test123')
        );
        SET new_user_id = LAST_INSERT_ID();
        
        -- 记录事务步骤
        INSERT INTO repl_transaction_test (
            transaction_id, step_number, operation_type, table_name, 
            record_id, after_value, execution_order
        ) VALUES (
            transaction_id, 1, 'INSERT', 'users', new_user_id,
            JSON_OBJECT('user_id', new_user_id, 'step', 'create_user'),
            1
        );
        
        -- 步骤2：创建订单
        INSERT INTO orders (order_no, user_id, total_amount, status) VALUES (
            CONCAT('TXN_ORD_', i, '_', UNIX_TIMESTAMP()),
            new_user_id,
            ROUND(RAND() * 1000, 2),
            'pending'
        );
        SET new_order_id = LAST_INSERT_ID();
        
        -- 记录事务步骤
        INSERT INTO repl_transaction_test (
            transaction_id, step_number, operation_type, table_name,
            record_id, after_value, execution_order
        ) VALUES (
            transaction_id, 2, 'INSERT', 'orders', new_order_id,
            JSON_OBJECT('order_id', new_order_id, 'user_id', new_user_id, 'step', 'create_order'),
            2
        );
        
        -- 步骤3：添加订单详情
        INSERT INTO order_items (order_id, product_id, quantity, price) VALUES (
            new_order_id, 
            (SELECT id FROM products ORDER BY RAND() LIMIT 1),
            FLOOR(RAND() * 5) + 1,
            ROUND(RAND() * 500, 2)
        );
        
        -- 记录事务步骤
        INSERT INTO repl_transaction_test (
            transaction_id, step_number, operation_type, table_name,
            record_id, after_value, execution_order
        ) VALUES (
            transaction_id, 3, 'INSERT', 'order_items', LAST_INSERT_ID(),
            JSON_OBJECT('order_item_id', LAST_INSERT_ID(), 'order_id', new_order_id, 'step', 'create_order_item'),
            3
        );
        
        -- 步骤4：更新订单状态
        UPDATE orders SET status = 'paid' WHERE id = new_order_id;
        
        -- 记录事务步骤
        INSERT INTO repl_transaction_test (
            transaction_id, step_number, operation_type, table_name,
            record_id, before_value, after_value, execution_order
        ) VALUES (
            transaction_id, 4, 'UPDATE', 'orders', new_order_id,
            JSON_OBJECT('status', 'pending'),
            JSON_OBJECT('status', 'paid', 'step', 'update_order_status'),
            4
        );
        
        -- 随机回滚部分事务（测试回滚）
        IF RAND() < 0.1 THEN  -- 10%概率回滚
            ROLLBACK;
            INSERT INTO repl_transaction_test (
                transaction_id, step_number, operation_type, table_name,
                record_id, after_value, execution_order
            ) VALUES (
                transaction_id, 5, 'ROLLBACK', 'transaction', 0,
                JSON_OBJECT('action', 'rollback', 'reason', 'random_test'),
                5
            );
        ELSE
            COMMIT;
            INSERT INTO repl_transaction_test (
                transaction_id, step_number, operation_type, table_name,
                record_id, after_value, execution_order
            ) VALUES (
                transaction_id, 5, 'COMMIT', 'transaction', 0,
                JSON_OBJECT('action', 'commit', 'success', true),
                5
            );
        END IF;
        
        SET i = i + 1;
    END WHILE;
    
    -- 返回测试结果
    SELECT 
        '事务完整性测试完成' as '状态',
        p_test_count as '测试事务数',
        (SELECT COUNT(DISTINCT transaction_id) FROM repl_transaction_test 
         WHERE transaction_id LIKE 'TXN_TEST_%' AND created_at >= test_start_time) as '成功事务数',
        TIMESTAMPDIFF(SECOND, test_start_time, NOW()) as '执行时间(秒)';
END$$

-- =============================================
-- 主从延迟压力测试存储过程
-- =============================================

-- 延迟压力测试
CREATE PROCEDURE `sp_replication_delay_stress_test`(
    IN p_duration_seconds INT DEFAULT 60,
    IN p_interval_ms INT DEFAULT 100
)
BEGIN
    DECLARE test_start TIMESTAMP;
    DECLARE test_end TIMESTAMP;
    DECLARE current_time TIMESTAMP;
    DECLARE test_uuid VARCHAR(36);
    DECLARE insert_count INT DEFAULT 0;
    
    SET test_start = NOW();
    SET test_end = DATE_ADD(test_start, INTERVAL p_duration_seconds SECOND);
    
    -- 开始压力测试
    test_loop: LOOP
        SET current_time = NOW();
        
        -- 检查是否到达测试结束时间
        IF current_time >= test_end THEN
            LEAVE test_loop;
        END IF;
        
        -- 插入延迟测试记录
        SET test_uuid = UUID();
        INSERT INTO repl_latency_test (test_uuid, master_timestamp, status)
        VALUES (test_uuid, NOW(6), 'pending');
        
        SET insert_count = insert_count + 1;
        
        -- 等待指定间隔（模拟）
        IF p_interval_ms > 0 THEN
            SELECT SLEEP(p_interval_ms / 1000);
        END IF;
    END LOOP;
    
    -- 返回测试结果
    SELECT 
        '延迟压力测试完成' as '状态',
        p_duration_seconds as '测试持续时间(秒)',
        insert_count as '插入记录数',
        ROUND(insert_count / p_duration_seconds, 2) as '平均TPS',
        '请检查从库同步情况' as '说明';
END$$

-- =============================================
-- 清理测试数据存储过程
-- =============================================

-- 清理测试数据
CREATE PROCEDURE `sp_cleanup_test_data`(
    IN p_keep_days INT DEFAULT 7
)
BEGIN
    DECLARE cleanup_date DATETIME;
    DECLARE deleted_count INT DEFAULT 0;
    
    SET cleanup_date = DATE_SUB(NOW(), INTERVAL p_keep_days DAY);
    
    -- 清理性能测试数据
    DELETE FROM repl_performance_test WHERE created_at < cleanup_date;
    SET deleted_count = deleted_count + ROW_COUNT();
    
    -- 清理延迟测试数据
    DELETE FROM repl_latency_test WHERE master_timestamp < cleanup_date;
    SET deleted_count = deleted_count + ROW_COUNT();
    
    -- 清理事务测试数据
    DELETE FROM repl_transaction_test WHERE created_at < cleanup_date;
    SET deleted_count = deleted_count + ROW_COUNT();
    
    -- 清理大数据量测试数据
    DELETE FROM repl_bulk_data_test WHERE created_at < cleanup_date;
    SET deleted_count = deleted_count + ROW_COUNT();
    
    -- 清理监控日志（保留更长时间）
    DELETE FROM repl_monitor_log WHERE check_time < DATE_SUB(NOW(), INTERVAL (p_keep_days * 2) DAY);
    SET deleted_count = deleted_count + ROW_COUNT();
    
    -- 返回清理结果
    SELECT 
        '测试数据清理完成' as '状态',
        cleanup_date as '清理日期前的数据',
        deleted_count as '删除记录总数',
        p_keep_days as '保留天数';
END$$

DELIMITER ;

-- =============================================
-- 显示创建的存储过程
-- =============================================

SELECT '=== 已创建的测试存储过程 ===' as '信息';
SHOW PROCEDURE STATUS WHERE Name LIKE 'sp_%test%' OR Name LIKE 'sp_batch%' OR Name LIKE 'sp_cleanup%';

-- 使用示例
SELECT '=== 存储过程使用示例 ===' as '信息';
SELECT 
    'sp_batch_insert_test(100, 1)' as '存储过程调用',
    '批量插入100条测试数据到批次1' as '功能说明'
UNION ALL
SELECT 'sp_high_frequency_update_test(50)', '执行50次高频更新测试'
UNION ALL
SELECT 'sp_transaction_integrity_test(10)', '执行10个复杂事务完整性测试'
UNION ALL
SELECT 'sp_replication_delay_stress_test(60, 100)', '执行60秒延迟压力测试，间隔100ms'
UNION ALL
SELECT 'sp_cleanup_test_data(7)', '清理7天前的测试数据';