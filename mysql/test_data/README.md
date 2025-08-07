# MySQL管理工具测试数据

本目录包含用于测试MySQL管理工具的示例SQL文件和测试脚本。

## 目录结构

```
test_data/
├── README.md              # 本文件
├── test_mysql_tool.sh     # 自动化测试脚本
└── sql_files/            # SQL文件目录
    ├── 01_create_tables.sql    # 创建表结构
    ├── 02_insert_data.sql      # 插入测试数据
    ├── 03_create_views.sql     # 创建视图
    └── 04_create_procedures.sql # 创建存储过程
```

## SQL文件说明

### 01_create_tables.sql
创建一个简单的电商系统表结构：
- `users` - 用户表
- `products` - 产品表
- `orders` - 订单表
- `order_items` - 订单详情表
- `operation_logs` - 操作日志表

### 02_insert_data.sql
插入示例数据：
- 5个测试用户
- 10个产品
- 5个订单及其详情
- 5条操作日志

### 03_create_views.sql
创建实用视图：
- `v_user_order_summary` - 用户订单汇总
- `v_product_sales` - 产品销售统计
- `v_order_details` - 订单详情视图
- `v_low_stock_products` - 库存预警视图

### 04_create_procedures.sql
创建存储过程和函数：
- `sp_get_user_statistics` - 获取用户统计信息
- `sp_update_stock` - 更新产品库存
- `fn_calculate_discount` - 计算订单折扣
- `sp_generate_sales_report` - 生成销售报表

## 使用方法

### 方式1：使用自动化测试脚本

```bash
# 进入测试目录
cd test_data

# 添加执行权限
chmod +x test_mysql_tool.sh

# 运行测试脚本
./test_mysql_tool.sh
```

测试脚本会自动执行以下操作：
1. 创建测试数据库
2. 创建测试用户
3. 授予权限
4. 导入所有SQL文件
5. 演示批量导入功能
6. 创建只读用户

### 方式2：手动测试

#### 单个文件导入
```bash
# 创建数据库
../mysql_manage_tool.sh -a create-db -d testdb

# 导入表结构
../mysql_manage_tool.sh -a import -f sql_files/01_create_tables.sql -d testdb

# 导入数据
../mysql_manage_tool.sh -a import -f sql_files/02_insert_data.sql -d testdb
```

#### 批量导入
```bash
# 批量导入所有文件到新数据库
../mysql_manage_tool.sh -a batch-import -D sql_files -d newdb --create-db
```

## 测试场景

### 场景1：基础功能测试
测试用户创建、权限授予和单文件导入。

### 场景2：批量导入测试
测试从目录批量导入多个SQL文件。

### 场景3：权限管理测试
创建不同权限级别的用户（完全权限、只读权限等）。

### 场景4：数据验证
导入后可以执行以下SQL验证数据：

```sql
-- 查看所有表
SHOW TABLES;

-- 查看数据统计
SELECT table_name, table_rows 
FROM information_schema.tables 
WHERE table_schema = 'testdb';

-- 查看用户订单汇总
SELECT * FROM v_user_order_summary;

-- 查看库存预警
SELECT * FROM v_low_stock_products;

-- 调用存储过程
CALL sp_get_user_statistics(2);
```

## 清理测试数据

测试完成后，可以使用以下命令清理：

```bash
# 删除测试用户
../mysql_manage_tool.sh -a delete-user -u shop_admin -h localhost
../mysql_manage_tool.sh -a delete-user -u shop_admin_readonly -h localhost

# 删除测试数据库（需要root权限）
mysql -uroot -p -e "DROP DATABASE IF EXISTS test_shop, test_shop_batch;"
```

## 注意事项

1. 测试前确保MySQL服务正在运行
2. 需要知道MySQL root密码
3. 测试脚本会创建新的数据库和用户，不会影响现有数据
4. 建议在测试环境中运行，避免在生产环境直接测试

## 故障排除

如果遇到问题：
1. 检查MySQL服务状态：`systemctl status mysqld`
2. 验证root密码是否正确
3. 查看工具生成的日志文件：`/tmp/mysql_manage_*.log`
4. 确保SQL文件编码为UTF-8