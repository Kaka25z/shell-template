# MySQL 多版本多实例管理工具

本工具支持在单台服务器上同时运行 MySQL 5.6 和 5.7 多个版本，每个版本可以部署多个独立的实例。

## 功能特性

1. **多版本支持**
   - 支持 MySQL 5.6 和 5.7 同时安装
   - 每个版本独立安装在不同目录
   - 版本间完全隔离，互不影响

2. **多实例部署**
   - 每个版本可部署多个实例
   - 端口自动分配（5.6: 3306-3315, 5.7: 3316-3325）
   - 每个实例独立的配置、数据、日志目录

3. **版本特定命令**
   - `mysql5.6` - MySQL 5.6 客户端
   - `mysql5.7` - MySQL 5.7 客户端
   - `mysqldump5.6` - MySQL 5.6 备份工具
   - `mysqldump5.7` - MySQL 5.7 备份工具
   - 其他工具类似（mysqladmin, mysqlbinlog等）

4. **交互式管理**
   - 友好的菜单界面
   - 按需安装和部署
   - 统一的实例管理

## 系统要求

- 操作系统：CentOS 7 / RHEL 7
- 内存：建议 4GB 以上
- 磁盘空间：建议 20GB 以上
- 用户权限：root

## 安装使用

### 1. 下载脚本

```bash
wget https://raw.githubusercontent.com/your-repo/mysql_multi_version_instance.sh
chmod +x mysql_multi_version_instance.sh
```

### 2. 运行脚本

```bash
sudo ./mysql_multi_version_instance.sh
```

### 3. 首次使用流程

#### 步骤1：安装MySQL版本

```
MySQL多版本多实例管理工具
======================================
1. 安装MySQL版本
2. 部署新实例
3. 管理现有实例
4. 列出所有实例
5. 删除实例
6. 退出
======================================
请输入选项 [1-6]: 1

安装MySQL版本
======================================
1. MySQL 5.6
2. MySQL 5.7
3. 返回主菜单
======================================
请选择 [1-3]: 1
```

#### 步骤2：部署实例

```
请输入选项 [1-6]: 2

部署新实例
======================================
请选择MySQL版本:
1. MySQL 5.6
2. MySQL 5.7
3. 返回主菜单
请选择 [1-3]: 1

当前MySQL 5.6已有实例:
  (无)

请输入要部署的新实例端口 [3306-3315] (建议: 3306): 3306
```

部署过程中会要求设置root密码：
```
现在设置root密码...
请输入新的root密码: ********
确认密码: ********
```

#### 步骤3：连接实例

使用版本特定的命令连接：
```bash
# 连接 MySQL 5.6 实例
mysql5.6 -h127.0.0.1 -P3306 -uroot -p

# 连接 MySQL 5.7 实例
mysql5.7 -h127.0.0.1 -P3316 -uroot -p
```

## 目录结构

```
/usr/local/
├── mysql-5.6/          # MySQL 5.6 安装目录
└── mysql-5.7/          # MySQL 5.7 安装目录

/data/mysql/
├── 5.6/
│   ├── instance1/      # 端口: 3306
│   ├── instance2/      # 端口: 3307
│   └── instance3/      # 端口: 3308
└── 5.7/
    ├── instance1/      # 端口: 3316
    ├── instance2/      # 端口: 3317
    └── instance3/      # 端口: 3318

/etc/mysql/
├── 5.6/
│   ├── my3306.cnf
│   ├── my3307.cnf
│   └── my3308.cnf
└── 5.7/
    ├── my3316.cnf
    ├── my3317.cnf
    └── my3318.cnf

/var/log/mysql/
├── 5.6/
│   ├── error-3306.log
│   ├── slow-3306.log
│   └── ...
└── 5.7/
    ├── error-3316.log
    ├── slow-3316.log
    └── ...
```

## 端口分配

- **MySQL 5.6**: 3306-3315 (最多10个实例)
- **MySQL 5.7**: 3316-3325 (最多10个实例)

## 服务管理

每个实例都有独立的 systemd 服务：

```bash
# MySQL 5.6 实例
systemctl start mysqld-5.6-3306
systemctl stop mysqld-5.6-3306
systemctl restart mysqld-5.6-3306
systemctl status mysqld-5.6-3306

# MySQL 5.7 实例
systemctl start mysqld-5.7-3316
systemctl stop mysqld-5.7-3316
systemctl restart mysqld-5.7-3316
systemctl status mysqld-5.7-3316
```

## 配置文件

每个实例都有独立的配置文件，位于 `/etc/mysql/{version}/my{port}.cnf`

主要配置项：
- `innodb_buffer_pool_size = 512M` (默认值，可根据需要调整)
- `max_connections = 500`
- `character-set-server = utf8mb4`
- `slow_query_log = 1`
- `long_query_time = 2`

## 密码管理

- 初始化时无密码，启动后立即要求设置密码
- 密码保存在 `/root/.mysql_passwords` (权限600)
- 支持通过菜单修改密码

## 常用操作示例

### 1. 部署多个实例

```bash
# 运行脚本
sudo ./mysql_multi_version_instance.sh

# 选择 2 (部署新实例)
# 选择版本 (1 for 5.6, 2 for 5.7)
# 输入端口号
# 设置密码
```

### 2. 管理实例

```bash
# 运行脚本
sudo ./mysql_multi_version_instance.sh

# 选择 3 (管理现有实例)
# 选择操作 (启动/停止/重启/状态/改密码)
# 选择版本和端口
```

### 3. 查看所有实例

```bash
# 运行脚本
sudo ./mysql_multi_version_instance.sh

# 选择 4 (列出所有实例)
```

### 4. 删除实例

```bash
# 运行脚本
sudo ./mysql_multi_version_instance.sh

# 选择 5 (删除实例)
# 选择版本
# 输入端口号
# 输入 YES 确认
```

## 数据备份

使用版本特定的 mysqldump 命令：

```bash
# 备份 MySQL 5.6 实例
mysqldump5.6 -h127.0.0.1 -P3306 -uroot -p dbname > backup_5.6.sql

# 备份 MySQL 5.7 实例
mysqldump5.7 -h127.0.0.1 -P3316 -uroot -p dbname > backup_5.7.sql
```

## 故障排除

### 1. 端口被占用

检查端口使用情况：
```bash
netstat -tlnp | grep 3306
```

### 2. 服务启动失败

查看错误日志：
```bash
# MySQL 5.6
tail -f /var/log/mysql/5.6/error-3306.log

# MySQL 5.7
tail -f /var/log/mysql/5.7/error-3316.log
```

### 3. 连接失败

检查服务状态：
```bash
systemctl status mysqld-5.6-3306
systemctl status mysqld-5.7-3316
```

### 4. 密码忘记

密码保存在：
```bash
cat /root/.mysql_passwords
```

## 注意事项

1. **资源使用**
   - 每个实例默认分配 512MB InnoDB Buffer Pool
   - 建议根据实际内存调整配置

2. **安全建议**
   - 定期修改密码
   - 限制 root 用户远程访问
   - 为应用创建专用用户

3. **备份策略**
   - 定期备份重要数据
   - 测试备份恢复流程
   - 考虑主从复制方案

4. **监控建议**
   - 监控各实例的资源使用
   - 设置慢查询告警
   - 定期检查错误日志

## 卸载清理

如需完全卸载：

```bash
# 1. 停止所有实例
systemctl stop mysqld-5.6-*
systemctl stop mysqld-5.7-*

# 2. 删除服务文件
rm -f /etc/systemd/system/mysqld-*

# 3. 删除数据和配置
rm -rf /data/mysql
rm -rf /etc/mysql
rm -rf /var/log/mysql

# 4. 删除安装目录
rm -rf /usr/local/mysql-5.6
rm -rf /usr/local/mysql-5.7

# 5. 删除命令链接
rm -f /usr/bin/mysql5.6
rm -f /usr/bin/mysql5.7
# ... 其他命令类似
```

## 更新日志

### v1.0 (2024-01)
- 初始版本
- 支持 MySQL 5.6 和 5.7
- 交互式菜单
- 多实例管理
- 版本特定命令

## 联系支持

如有问题或建议，请提交 Issue 或 Pull Request。
