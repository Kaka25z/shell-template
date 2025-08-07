-- MySQL主从复制配置文件
-- 文件: 05_master_slave_config.sql
-- 描述: 主从复制的基础配置和初始化脚本

-- =============================================
-- 主服务器(Master)配置
-- =============================================

-- 1. 创建复制用户
CREATE USER IF NOT EXISTS 'repl_user'@'%' IDENTIFIED BY 'repl_password123';
GRANT REPLICATION SLAVE ON *.* TO 'repl_user'@'%';
FLUSH PRIVILEGES;

-- 2. 显示主服务器状态
SHOW MASTER STATUS;

-- 3. 查看当前二进制日志配置
SHOW VARIABLES LIKE 'log_bin%';
SHOW VARIABLES LIKE 'server_id';
SHOW VARIABLES LIKE 'binlog_format';

-- =============================================
-- 从服务器(Slave)配置脚本
-- =============================================

-- 注意: 以下命令需要在从服务器上执行
-- 请根据主服务器的实际信息修改相应参数

/*
-- 1. 停止从服务器复制
STOP SLAVE;

-- 2. 配置主服务器信息
-- 请将以下参数替换为实际的主服务器信息
CHANGE MASTER TO
  MASTER_HOST='192.168.1.100',           -- 主服务器IP
  MASTER_USER='repl_user',               -- 复制用户名
  MASTER_PASSWORD='repl_password123',     -- 复制密码
  MASTER_PORT=3306,                      -- 主服务器端口
  MASTER_LOG_FILE='mysql-bin.000001',    -- 主服务器日志文件名
  MASTER_LOG_POS=154;                    -- 主服务器日志位置

-- 3. 启动从服务器复制
START SLAVE;

-- 4. 查看从服务器状态
SHOW SLAVE STATUS\G
*/

-- =============================================
-- 复制状态检查查询
-- =============================================

-- 检查主服务器二进制日志
SELECT 
    LOG_NAME as '日志文件名',
    FILE_SIZE as '文件大小(字节)'
FROM INFORMATION_SCHEMA.BINARY_LOG_FILES
ORDER BY LOG_NAME;

-- 检查复制用户
SELECT 
    User as '用户名',
    Host as '主机',
    plugin as '认证插件'
FROM mysql.user 
WHERE User = 'repl_user';

-- 查看当前服务器配置
SELECT 
    '主服务器配置检查' as '检查项目',
    CASE 
        WHEN @@log_bin = 1 THEN '已启用'
        ELSE '未启用'
    END as '二进制日志',
    @@server_id as '服务器ID',
    @@binlog_format as '日志格式';

-- =============================================
-- 主从同步测试表
-- =============================================

-- 创建专门用于测试主从同步的表
CREATE TABLE IF NOT EXISTS `replication_test` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `test_data` VARCHAR(255) NOT NULL,
    `sync_time` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `server_info` VARCHAR(100) DEFAULT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_sync_time` (`sync_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='主从复制测试表';

-- 插入初始测试数据
INSERT INTO `replication_test` (`test_data`, `server_info`) VALUES
('初始化数据 - 测试主从同步', CONCAT('Server ID: ', @@server_id)),
('主从复制测试数据 1', CONCAT('Host: ', @@hostname)),
('主从复制测试数据 2', CONCAT('Version: ', @@version)),
('主从复制测试数据 3', CONCAT('Time: ', NOW()));

-- 显示测试表数据
SELECT 
    id,
    test_data,
    sync_time,
    server_info
FROM replication_test
ORDER BY id;

-- =============================================
-- 有用的复制管理命令
-- =============================================

-- 重置主服务器二进制日志
-- RESET MASTER;

-- 重置从服务器复制信息
-- RESET SLAVE ALL;

-- 查看二进制日志事件
-- SHOW BINLOG EVENTS IN 'mysql-bin.000001' LIMIT 10;

-- 查看复制延迟
-- SELECT UNIX_TIMESTAMP() - UNIX_TIMESTAMP(ts) AS delay_seconds FROM replication_test ORDER BY id DESC LIMIT 1;

SHOW TABLES LIKE '%replication%';