# MySQL主从复制测试数据文档

## 项目概述

本项目为MySQL主从复制功能提供了完整的测试数据和脚本集合。基于现有的业务数据库结构（用户、产品、订单系统），扩展了专门用于测试主从复制的表结构、数据和测试脚本。

## 文件结构

### 原有文件
- `01_create_tables.sql` - 基础业务表结构（用户、产品、订单等）
- `02_insert_data.sql` - 基础业务测试数据  
- `03_create_views.sql` - 业务统计视图
- `04_create_procedures.sql` - 业务存储过程

### 新增的主从复制测试文件

#### 1. `05_master_slave_config.sql` - 主从复制配置
**功能：** 主从复制的基础配置和初始化
**内容：**
- 创建复制用户（repl_user）
- 主服务器配置检查
- 从服务器配置模板
- 复制状态检查查询
- 基础同步测试表（replication_test）

#### 2. `06_replication_test_tables.sql` - 专用测试表结构
**功能：** 创建用于主从复制测试的专用表
**包含表：**
- `repl_performance_test` - 性能测试表
- `repl_consistency_test` - 数据一致性测试表
- `repl_latency_test` - 延迟测试表
- `repl_transaction_test` - 事务完整性测试表
- `repl_bulk_data_test` - 大数据量测试表
- `repl_monitor_log` - 状态监控日志表

#### 3. `07_replication_test_data.sql` - 测试数据
**功能：** 插入用于主从复制测试的基础数据
**内容：**
- 性能测试数据（小、中、大数据量）
- 一致性检查基准数据
- 延迟测试初始记录
- 事务完整性测试数据
- 大批量测试数据
- 扩展的业务测试数据

#### 4. `08_replication_monitoring.sql` - 监控视图和查询
**功能：** 创建监控主从复制状态的视图和查询
**包含视图：**
- `v_master_status` - 主服务器状态视图
- `v_replication_delay` - 复制延迟监控视图
- `v_consistency_report` - 数据一致性报告视图
- `v_replication_performance` - 复制性能统计视图
- `v_monitor_summary` - 监控日志汇总视图

**包含存储过程：**
- `sp_check_master_config()` - 检查主服务器配置
- `sp_check_slave_status()` - 检查从服务器状态
- `sp_test_replication_delay()` - 测试复制延迟
- `sp_check_data_consistency()` - 检查数据一致性

#### 5. `09_replication_test_procedures.sql` - 测试存储过程
**功能：** 提供自动化测试主从复制功能的存储过程
**包含存储过程：**
- `sp_batch_insert_test(batch_size, batch_id)` - 批量插入测试
- `sp_high_frequency_update_test(update_count, target_table)` - 高频更新测试
- `sp_transaction_integrity_test(test_count)` - 事务完整性测试
- `sp_replication_delay_stress_test(duration_seconds, interval_ms)` - 延迟压力测试
- `sp_cleanup_test_data(keep_days)` - 清理测试数据

#### 6. `10_replication_test_script.sql` - 完整测试脚本
**功能：** 提供完整的主从复制测试流程
**测试内容：**
- 环境检查
- 基础功能测试
- 批量数据测试
- 高频更新测试
- 事务完整性测试
- 延迟测试
- 数据一致性检查
- 大数据量测试
- 性能统计报告

## 使用方法

### 1. 初始化设置

**在主服务器上执行：**
```sql
-- 1. 按顺序执行原有文件
source 01_create_tables.sql;
source 02_insert_data.sql;
source 03_create_views.sql;
source 04_create_procedures.sql;

-- 2. 执行主从复制配置
source 05_master_slave_config.sql;

-- 3. 创建测试表结构
source 06_replication_test_tables.sql;

-- 4. 插入测试数据
source 07_replication_test_data.sql;

-- 5. 创建监控视图和查询
source 08_replication_monitoring.sql;

-- 6. 创建测试存储过程
source 09_replication_test_procedures.sql;
```

### 2. 配置主从复制

**在主服务器上：**
```sql
-- 创建复制用户（已在05_master_slave_config.sql中）
CREATE USER 'repl_user'@'%' IDENTIFIED BY 'repl_password123';
GRANT REPLICATION SLAVE ON *.* TO 'repl_user'@'%';
FLUSH PRIVILEGES;

-- 查看主服务器状态
SHOW MASTER STATUS;
```

**在从服务器上：**
```sql
-- 先执行基础表结构和监控脚本
source 01_create_tables.sql;
source 06_replication_test_tables.sql;
source 08_replication_monitoring.sql;

-- 配置主从复制（根据实际情况修改参数）
CHANGE MASTER TO
  MASTER_HOST='主服务器IP',
  MASTER_USER='repl_user',
  MASTER_PASSWORD='repl_password123',
  MASTER_PORT=3306,
  MASTER_LOG_FILE='mysql-bin.000001',
  MASTER_LOG_POS=154;

-- 启动复制
START SLAVE;

-- 检查状态
SHOW SLAVE STATUS\G
```

### 3. 执行测试

**在主服务器上执行完整测试：**
```sql
source 10_replication_test_script.sql;
```

**或者单独执行特定测试：**
```sql
-- 批量插入测试
CALL sp_batch_insert_test(100, 1);

-- 高频更新测试
CALL sp_high_frequency_update_test(50, 'products');

-- 事务完整性测试
CALL sp_transaction_integrity_test(10);

-- 延迟测试
CALL sp_test_replication_delay();
```

### 4. 验证同步

**在从服务器上验证数据同步：**
```sql
-- 检查基础数据同步
SELECT 'users' as table_name, COUNT(*) as count FROM users
UNION ALL
SELECT 'products', COUNT(*) FROM products  
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'replication_test', COUNT(*) FROM replication_test;

-- 检查测试数据同步
SELECT 'repl_performance_test' as table_name, COUNT(*) as count FROM repl_performance_test
UNION ALL
SELECT 'repl_bulk_data_test', COUNT(*) FROM repl_bulk_data_test;

-- 更新延迟测试记录
UPDATE repl_latency_test 
SET slave_timestamp = NOW(6), 
    status = 'synced',
    latency_ms = ROUND((UNIX_TIMESTAMP(NOW(6)) - UNIX_TIMESTAMP(master_timestamp)) * 1000, 3)
WHERE status = 'pending';
```

## 监控和维护

### 查看复制状态
```sql
-- 查看主服务器状态
SELECT * FROM v_master_status;

-- 查看复制延迟
SELECT * FROM v_replication_delay ORDER BY id DESC LIMIT 10;

-- 查看一致性报告
SELECT * FROM v_consistency_report;

-- 查看性能统计
SELECT * FROM v_replication_performance;
```

### 定期维护
```sql
-- 清理7天前的测试数据
CALL sp_cleanup_test_data(7);

-- 检查数据一致性
CALL sp_check_data_consistency();
```

## 测试场景说明

### 1. 基础功能测试
- 验证主从复制基本功能
- 检查简单INSERT、UPDATE、DELETE操作的同步

### 2. 性能测试
- 批量数据插入测试
- 高频更新操作测试
- 大数据量传输测试

### 3. 一致性测试
- 数据完整性验证
- 事务完整性测试
- 跨表关联数据一致性检查

### 4. 延迟测试
- 复制延迟监控
- 延迟压力测试
- 网络波动影响测试

### 5. 故障恢复测试
- 主从切换测试
- 复制中断恢复测试
- 数据修复验证

## 注意事项

1. **安全配置**
   - 修改默认的复制用户密码
   - 根据实际网络环境配置防火墙规则
   - 启用SSL连接（生产环境）

2. **性能优化**
   - 根据硬件配置调整测试数据量
   - 监控磁盘空间使用情况
   - 定期清理测试数据

3. **生产环境使用**
   - 在非生产环境充分测试后再部署
   - 根据业务需要调整测试频率
   - 设置合适的监控告警阈值

## 故障排除

### 常见问题

1. **复制用户权限问题**
   ```sql
   -- 重新授权
   GRANT REPLICATION SLAVE ON *.* TO 'repl_user'@'%';
   FLUSH PRIVILEGES;
   ```

2. **二进制日志位置错误**
   ```sql
   -- 重新获取正确的日志位置
   SHOW MASTER STATUS;
   ```

3. **从服务器延迟过大**
   ```sql
   -- 检查从服务器负载和配置
   SHOW SLAVE STATUS\G
   ```

## 扩展建议

1. 添加更多业务场景的测试用例
2. 集成自动化测试框架
3. 添加图形化监控界面
4. 实现自动故障切换测试
5. 添加多主复制测试支持

---

**创建时间：** 2024-01-24  
**版本：** 1.0  
**维护者：** 数据库团队