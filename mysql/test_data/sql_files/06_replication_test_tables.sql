-- 主从复制测试专用表结构
-- 文件: 06_replication_test_tables.sql
-- 描述: 创建用于测试主从复制的专用表结构

-- =============================================
-- 主从复制性能测试表
-- =============================================

-- 创建高频写入测试表
CREATE TABLE IF NOT EXISTS `repl_performance_test` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `test_type` VARCHAR(50) NOT NULL COMMENT '测试类型：INSERT, UPDATE, DELETE',
    `batch_id` INT NOT NULL COMMENT '批次ID',
    `data_size` ENUM('small','medium','large') DEFAULT 'medium' COMMENT '数据大小',
    `test_data` TEXT COMMENT '测试数据内容',
    `execution_time` DECIMAL(10,6) DEFAULT NULL COMMENT '执行时间(秒)',
    `server_id` INT DEFAULT NULL COMMENT '执行服务器ID',
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_test_type` (`test_type`),
    KEY `idx_batch_id` (`batch_id`),
    KEY `idx_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='主从复制性能测试表';

-- 创建数据一致性测试表
CREATE TABLE IF NOT EXISTS `repl_consistency_test` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `test_name` VARCHAR(100) NOT NULL COMMENT '测试名称',
    `master_value` VARCHAR(255) DEFAULT NULL COMMENT '主库值',
    `slave_value` VARCHAR(255) DEFAULT NULL COMMENT '从库值',
    `is_consistent` TINYINT(1) DEFAULT NULL COMMENT '是否一致: 1-一致, 0-不一致',
    `check_time` TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT '检查时间',
    `remarks` TEXT COMMENT '备注信息',
    PRIMARY KEY (`id`),
    KEY `idx_test_name` (`test_name`),
    KEY `idx_is_consistent` (`is_consistent`),
    KEY `idx_check_time` (`check_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='数据一致性测试表';

-- 创建延迟测试表
CREATE TABLE IF NOT EXISTS `repl_latency_test` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `test_uuid` VARCHAR(36) NOT NULL COMMENT '测试唯一标识',
    `master_timestamp` TIMESTAMP(6) DEFAULT CURRENT_TIMESTAMP(6) COMMENT '主库时间戳',
    `slave_timestamp` TIMESTAMP(6) NULL DEFAULT NULL COMMENT '从库时间戳',
    `latency_ms` DECIMAL(10,3) DEFAULT NULL COMMENT '延迟毫秒数',
    `status` ENUM('pending','synced','timeout') DEFAULT 'pending' COMMENT '同步状态',
    PRIMARY KEY (`id`),
    UNIQUE KEY `uk_test_uuid` (`test_uuid`),
    KEY `idx_master_timestamp` (`master_timestamp`),
    KEY `idx_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='主从复制延迟测试表';

-- 创建事务完整性测试表
CREATE TABLE IF NOT EXISTS `repl_transaction_test` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `transaction_id` VARCHAR(50) NOT NULL COMMENT '事务ID',
    `step_number` INT NOT NULL COMMENT '步骤编号',
    `operation_type` ENUM('INSERT','UPDATE','DELETE') NOT NULL COMMENT '操作类型',
    `table_name` VARCHAR(64) NOT NULL COMMENT '操作表名',
    `record_id` INT DEFAULT NULL COMMENT '记录ID',
    `before_value` JSON DEFAULT NULL COMMENT '操作前的值',
    `after_value` JSON DEFAULT NULL COMMENT '操作后的值',
    `execution_order` INT NOT NULL COMMENT '执行顺序',
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_transaction_id` (`transaction_id`),
    KEY `idx_execution_order` (`execution_order`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='事务完整性测试表';

-- 创建大数据量测试表
CREATE TABLE IF NOT EXISTS `repl_bulk_data_test` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `batch_number` INT NOT NULL COMMENT '批次号',
    `record_number` INT NOT NULL COMMENT '记录号',
    `random_string` VARCHAR(500) NOT NULL COMMENT '随机字符串',
    `random_number` DECIMAL(15,2) NOT NULL COMMENT '随机数字',
    `random_date` DATE NOT NULL COMMENT '随机日期',
    `json_data` JSON DEFAULT NULL COMMENT 'JSON测试数据',
    `blob_data` BLOB DEFAULT NULL COMMENT '二进制测试数据',
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_batch_number` (`batch_number`),
    KEY `idx_random_date` (`random_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='大数据量复制测试表';

-- 创建主从状态监控表
CREATE TABLE IF NOT EXISTS `repl_monitor_log` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `server_role` ENUM('master','slave') NOT NULL COMMENT '服务器角色',
    `server_id` INT NOT NULL COMMENT '服务器ID',
    `check_time` TIMESTAMP DEFAULT CURRENT_TIMESTAMP COMMENT '检查时间',
    `master_log_file` VARCHAR(255) DEFAULT NULL COMMENT '主库日志文件',
    `master_log_pos` BIGINT DEFAULT NULL COMMENT '主库日志位置',
    `slave_io_running` ENUM('Yes','No','Connecting') DEFAULT NULL COMMENT 'IO线程状态',
    `slave_sql_running` ENUM('Yes','No') DEFAULT NULL COMMENT 'SQL线程状态',
    `seconds_behind_master` INT DEFAULT NULL COMMENT '从库延迟秒数',
    `last_error` TEXT DEFAULT NULL COMMENT '最后错误信息',
    PRIMARY KEY (`id`),
    KEY `idx_server_role` (`server_role`),
    KEY `idx_check_time` (`check_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='主从复制状态监控日志表';

-- =============================================
-- 添加一些测试索引和约束
-- =============================================

-- 为性能测试表添加复合索引
ALTER TABLE `repl_performance_test` 
ADD INDEX `idx_test_batch` (`test_type`, `batch_id`, `created_at`);

-- 为一致性测试表添加复合索引
ALTER TABLE `repl_consistency_test` 
ADD INDEX `idx_test_check` (`test_name`, `check_time`);

-- =============================================
-- 显示创建的表信息
-- =============================================

-- 显示所有复制测试相关的表
SHOW TABLES LIKE 'repl_%';

-- 显示表结构信息
SELECT 
    TABLE_NAME as '表名',
    TABLE_COMMENT as '表说明',
    TABLE_ROWS as '估计行数',
    DATA_LENGTH as '数据长度',
    INDEX_LENGTH as '索引长度'
FROM INFORMATION_SCHEMA.TABLES 
WHERE TABLE_SCHEMA = DATABASE() 
AND TABLE_NAME LIKE 'repl_%'
ORDER BY TABLE_NAME;