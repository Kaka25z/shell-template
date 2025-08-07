# MySQL管理工具使用文档

## 概述

MySQL管理工具是一个简化MySQL用户管理和数据导入的自动化脚本。它提供了友好的命令行接口，支持用户创建、权限管理和SQL文件导入等常用功能。

## 功能特点

- **用户管理**
  - 创建/删除MySQL用户
  - 授予数据库级别权限
  - 查看用户列表和权限
  - 支持自定义访问主机限制

- **数据导入**
  - 单个SQL文件导入
  - 批量导入目录下的所有SQL文件
  - 自动创建数据库选项
  - 导入进度显示和错误处理

- **其他特性**
  - 支持本地和远程MySQL连接
  - 彩色输出提升可读性
  - 详细的操作日志记录
  - 安全的密码输入方式

## 系统要求

- Linux/Unix系统（推荐CentOS 7+）
- MySQL 5.7或更高版本
- Bash shell
- MySQL客户端工具

## 安装

1. 下载脚本：
```bash
wget https://your-domain.com/mysql_manage_tool.sh
# 或者直接复制脚本到服务器
```

2. 添加执行权限：
```bash
chmod +x mysql_manage_tool.sh
```

## 使用方法

### 基本语法

```bash
./mysql_manage_tool.sh [选项]
```

### 常用选项

| 选项 | 说明 | 默认值 |
|------|------|--------|
| `-a, --action ACTION` | 操作类型 | 无 |
| `-H, --host HOST` | MySQL服务器地址 | localhost |
| `-P, --port PORT` | MySQL服务器端口 | 3306 |
| `-u, --user USER` | 目标用户名 | 无 |
| `-p, --password PASSWORD` | 目标用户密码 | 无 |
| `--root-password PASSWORD` | MySQL root密码 | 无 |
| `-h, --from-host HOST` | 用户访问主机 | % |
| `-d, --database DATABASE` | 目标数据库 | 无 |
| `--privileges PRIVS` | 权限列表 | ALL PRIVILEGES |
| `-f, --file FILE` | SQL文件路径 | 无 |
| `-D, --directory DIR` | SQL文件目录 | 无 |
| `--create-db` | 导入前创建数据库 | false |
| `--help` | 显示帮助信息 | - |

### 操作类型

**用户管理操作：**
- `create-user` - 创建新用户
- `delete-user` - 删除用户
- `grant` - 授予权限
- `list-users` - 列出所有用户

**数据导入操作：**
- `import` - 导入单个SQL文件
- `batch-import` - 批量导入SQL文件
- `create-db` - 创建数据库

## 使用示例

### 1. 用户管理

#### 创建用户
```bash
# 基本创建（交互式输入密码）
./mysql_manage_tool.sh -a create-user -u testuser

# 指定密码和访问主机
./mysql_manage_tool.sh -a create-user -u testuser -p mypassword123 -h localhost

# 允许从任何主机访问
./mysql_manage_tool.sh -a create-user -u testuser -p mypassword123 -h %
```

#### 授予权限
```bash
# 授予所有权限
./mysql_manage_tool.sh -a grant -u testuser -d testdb

# 授予特定权限
./mysql_manage_tool.sh -a grant -u testuser -d testdb --privileges "SELECT,INSERT,UPDATE"

# 授予只读权限
./mysql_manage_tool.sh -a grant -u testuser -d testdb --privileges "SELECT"
```

#### 查看用户
```bash
# 列出所有用户和权限
./mysql_manage_tool.sh -a list-users
```

#### 删除用户
```bash
# 删除用户（需要确认）
./mysql_manage_tool.sh -a delete-user -u testuser -h localhost
```

### 2. 数据导入

#### 导入单个SQL文件
```bash
# 导入到现有数据库
./mysql_manage_tool.sh -a import -f /path/to/data.sql -d mydb

# 导入前自动创建数据库
./mysql_manage_tool.sh -a import -f /path/to/data.sql -d newdb --create-db
```

#### 批量导入
```bash
# 导入目录下所有SQL文件
./mysql_manage_tool.sh -a batch-import -D /path/to/sql/directory -d mydb

# 批量导入并创建数据库
./mysql_manage_tool.sh -a batch-import -D /path/to/sql/directory -d newdb --create-db
```

#### 创建数据库
```bash
# 仅创建数据库
./mysql_manage_tool.sh -a create-db -d newdatabase
```

### 3. 远程操作

```bash
# 连接远程MySQL服务器
./mysql_manage_tool.sh -H 192.168.1.100 -P 3306 --root-password mypass -a list-users

# 在远程服务器创建用户
./mysql_manage_tool.sh -H db.example.com --root-password mypass -a create-user -u appuser -p apppass123
```

## 权限说明

### 常用权限组合

| 权限 | 说明 | 适用场景 |
|------|------|----------|
| `ALL PRIVILEGES` | 所有权限 | 开发环境 |
| `SELECT,INSERT,UPDATE,DELETE` | 基本CRUD权限 | 应用程序用户 |
| `SELECT` | 只读权限 | 报表用户 |
| `SELECT,INSERT` | 读写权限（无更新删除） | 日志记录用户 |

### 完整权限列表

- `SELECT` - 查询数据
- `INSERT` - 插入数据
- `UPDATE` - 更新数据
- `DELETE` - 删除数据
- `CREATE` - 创建数据库/表
- `DROP` - 删除数据库/表
- `ALTER` - 修改表结构
- `INDEX` - 创建/删除索引
- `EXECUTE` - 执行存储过程
- `CREATE VIEW` - 创建视图
- `SHOW VIEW` - 查看视图
- `CREATE ROUTINE` - 创建存储过程/函数
- `ALTER ROUTINE` - 修改存储过程/函数
- `TRIGGER` - 创建/删除触发器

## 最佳实践

### 1. 安全建议

- **密码管理**
  - 避免在命令行直接输入密码
  - 使用交互式密码输入模式
  - 定期更新密码

- **权限控制**
  - 遵循最小权限原则
  - 限制用户访问主机
  - 为不同应用创建专用用户

- **日志审计**
  - 定期检查操作日志
  - 保留日志备份

### 2. 使用建议

- **批量导入**
  - 将SQL文件按逻辑分组放在不同目录
  - 文件名使用数字前缀控制导入顺序（如：01_tables.sql, 02_data.sql）
  - 大文件考虑分割成多个小文件

- **用户管理**
  - 使用描述性的用户名（如：app_readonly, report_user）
  - 记录用户用途和权限说明
  - 定期审查用户权限

### 3. 故障排除

**常见问题：**

1. **连接失败**
   ```
   ERROR: 无法连接到MySQL服务器
   ```
   解决方法：
   - 检查MySQL服务是否运行
   - 验证主机地址和端口
   - 确认root密码正确
   - 检查防火墙设置

2. **权限不足**
   ```
   ERROR: Access denied for user
   ```
   解决方法：
   - 确认使用root用户执行
   - 检查root用户权限
   - 验证密码是否正确

3. **导入失败**
   ```
   ERROR: SQL文件导入失败
   ```
   解决方法：
   - 检查SQL文件语法
   - 确认目标数据库存在
   - 验证文件编码（推荐UTF-8）
   - 检查磁盘空间

## 日志文件

所有操作都会记录在日志文件中：
```
/tmp/mysql_manage_YYYYMMDD_HHMMSS.log
```

日志包含：
- 操作时间戳
- 执行的命令
- 操作结果
- 错误信息

## 示例场景

### 场景1：初始化开发环境

```bash
# 1. 创建开发数据库
./mysql_manage_tool.sh -a create-db -d dev_db

# 2. 创建开发用户
./mysql_manage_tool.sh -a create-user -u dev_user -p DevPass123

# 3. 授予全部权限
./mysql_manage_tool.sh -a grant -u dev_user -d dev_db

# 4. 导入初始数据
./mysql_manage_tool.sh -a import -f /path/to/schema.sql -d dev_db
```

### 场景2：部署生产环境

```bash
# 1. 创建应用数据库
./mysql_manage_tool.sh -a create-db -d prod_db

# 2. 创建应用用户（限制访问主机）
./mysql_manage_tool.sh -a create-user -u app_user -p ProdPass456 -h 192.168.1.%

# 3. 授予必要权限
./mysql_manage_tool.sh -a grant -u app_user -d prod_db --privileges "SELECT,INSERT,UPDATE,DELETE"

# 4. 创建只读用户
./mysql_manage_tool.sh -a create-user -u readonly_user -p ReadOnly789 -h 192.168.1.%
./mysql_manage_tool.sh -a grant -u readonly_user -d prod_db --privileges "SELECT"

# 5. 批量导入数据
./mysql_manage_tool.sh -a batch-import -D /path/to/sql/prod -d prod_db
```

### 场景3：数据迁移

```bash
# 在目标服务器上执行
# 1. 创建数据库
./mysql_manage_tool.sh -a create-db -d migrate_db

# 2. 批量导入导出的SQL文件
./mysql_manage_tool.sh -a batch-import -D /backup/sql/files -d migrate_db

# 3. 创建原有用户
./mysql_manage_tool.sh -a create-user -u app_user -p AppPass123
./mysql_manage_tool.sh -a grant -u app_user -d migrate_db
```

## 注意事项

1. **备份重要数据**：在执行删除或批量导入操作前，请先备份重要数据
2. **测试环境验证**：新功能先在测试环境验证后再用于生产环境
3. **权限最小化**：生产环境遵循最小权限原则
4. **定期审计**：定期检查用户权限和访问日志

## 技术支持

如遇到问题，请检查：
1. 脚本是否有执行权限
2. MySQL服务是否正常运行
3. 网络连接是否正常
4. 日志文件中的错误信息

## 版本历史

- v1.0 (2024-01) - 初始版本
  - 基本用户管理功能
  - SQL文件导入功能
  - 批量操作支持

## 许可证

本工具遵循MIT许可证，可自由使用和修改。