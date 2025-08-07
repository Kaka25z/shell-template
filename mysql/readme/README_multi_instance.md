# MySQL 5.7 多实例配置部署脚本

## 简介

这是一个用于在单台CentOS 7服务器上部署和管理多个MySQL 5.7实例的自动化脚本。该脚本基于已安装的MySQL 5.7，可以快速创建多个独立运行的MySQL实例，每个实例拥有独立的端口、数据目录、配置文件和systemd服务。

## 功能特性

- ✅ 自动创建多个MySQL实例
- ✅ 智能内存分配（根据系统内存和实例数量）
- ✅ 每个实例独立的配置文件
- ✅ 独立的systemd服务管理
- ✅ 端口冲突自动检测
- ✅ 实例的启动、停止、重启、状态查看
- ✅ 批量管理所有实例
- ✅ 安全的实例删除功能
- ✅ 详细的操作日志记录

## 系统要求

- CentOS 7 x86_64
- 已通过 `mysql57_centos7_install.sh` 安装MySQL 5.7
- root权限
- 足够的磁盘空间（每个实例建议至少5GB）
- 足够的内存（建议每个实例至少1GB）

## 安装前准备

### 1. 确保MySQL 5.7已安装

```bash
# 检查MySQL是否已安装
ls -la /usr/local/mysql/bin/mysqld

# 如果未安装，请先运行
./mysql57_centos7_install.sh
```

### 2. 设置脚本执行权限

```bash
chmod +x mysql_multi_instance_deploy.sh
```

## 使用方法

### 1. 部署多个MySQL实例

#### 部署默认3个实例（端口3306、3307、3308）
```bash
./mysql_multi_instance_deploy.sh
```

#### 部署5个实例
```bash
./mysql_multi_instance_deploy.sh -n 5
```

#### 部署3个实例，从端口3310开始
```bash
./mysql_multi_instance_deploy.sh -n 3 -p 3310
```

### 2. 管理MySQL实例

脚本支持两种管理方式：通过实例ID或通过端口号。

#### 使用实例ID管理

```bash
# 启动实例1
./mysql_multi_instance_deploy.sh -a start -i 1

# 停止实例2
./mysql_multi_instance_deploy.sh -a stop -i 2

# 重启实例3
./mysql_multi_instance_deploy.sh -a restart -i 3

# 查看实例1的状态
./mysql_multi_instance_deploy.sh -a status -i 1
```

#### 使用端口号管理（推荐）

```bash
# 启动端口3306的实例
./mysql_multi_instance_deploy.sh -a start -P 3306

# 停止端口3307的实例
./mysql_multi_instance_deploy.sh -a stop -P 3307

# 重启端口3308的实例
./mysql_multi_instance_deploy.sh -a restart -P 3308

# 查看端口3306的实例状态
./mysql_multi_instance_deploy.sh -a status -P 3306
```

#### 批量管理所有实例

```bash
# 启动所有实例
./mysql_multi_instance_deploy.sh -a start -i all

# 停止所有实例
./mysql_multi_instance_deploy.sh -a stop -i all

# 查看所有实例状态
./mysql_multi_instance_deploy.sh -a status -i all
```

### 3. 列出所有实例

```bash
# 列出所有MySQL实例及其状态
./mysql_multi_instance_deploy.sh -a list
```

### 4. 删除实例

删除实例只能通过端口号进行，这样更准确和安全。

```bash
# 删除指定端口的实例（需要输入YES确认）
./mysql_multi_instance_deploy.sh -a remove -P 3307

# 删除端口3308的实例
./mysql_multi_instance_deploy.sh -a remove -P 3308

# 删除所有实例（需要输入YES确认）
./mysql_multi_instance_deploy.sh -a remove -i all
```

## 实例配置详情

### 目录结构

每个MySQL实例使用独立的目录结构：

```
/data/mysql/
├── instance1/          # 实例1数据目录
├── instance2/          # 实例2数据目录
└── instance3/          # 实例3数据目录

/var/log/mysql/
├── instance1/          # 实例1日志目录
│   ├── error.log      # 错误日志
│   ├── slow.log       # 慢查询日志
│   └── mysql-bin.*    # 二进制日志
├── instance2/
└── instance3/

/etc/mysql/
├── my3306.cnf         # 实例1配置文件
├── my3307.cnf         # 实例2配置文件
└── my3308.cnf         # 实例3配置文件
```

### 端口分配

- 实例1: 3306
- 实例2: 3307
- 实例3: 3308
- ...依次递增

### 内存分配策略

脚本会自动根据系统内存和实例数量分配内存：

1. 系统总内存的80%用于MySQL实例
2. 每个实例平均分配可用内存
3. InnoDB Buffer Pool占实例内存的60%

例如：系统16GB内存，部署3个实例
- 可用内存: 16GB × 80% = 12.8GB
- 每个实例: 12.8GB ÷ 3 = 4.26GB
- Buffer Pool: 4.26GB × 60% = 2.56GB

### 默认配置

- 字符集: utf8mb4
- 存储引擎: InnoDB
- 二进制日志: 启用
- 慢查询日志: 启用（阈值2秒）
- root密码: Aa123456=

## 连接MySQL实例

### 使用mysql命令行客户端

```bash
# 连接实例1（端口3306）
mysql -h127.0.0.1 -P3306 -uroot -p

# 连接实例2（端口3307）
mysql -h127.0.0.1 -P3307 -uroot -p

# 连接实例3（端口3308）
mysql -h127.0.0.1 -P3308 -uroot -p
```

默认root密码: `Aa123456=`

### 使用Socket文件连接

```bash
# 连接实例1
mysql -S /tmp/mysql3306.sock -uroot -p

# 连接实例2
mysql -S /tmp/mysql3307.sock -uroot -p
```

## systemd服务管理

每个实例都有独立的systemd服务：

```bash
# 服务名格式: mysqld<端口号>

# 启动服务
systemctl start mysqld3306
systemctl start mysqld3307

# 停止服务
systemctl stop mysqld3306

# 重启服务
systemctl restart mysqld3306

# 查看服务状态
systemctl status mysqld3306

# 设置开机自启
systemctl enable mysqld3306

# 禁用开机自启
systemctl disable mysqld3306
```

## 主从复制配置（可选）

如需配置主从复制，可参考以下步骤：

### 1. 主库配置（实例1，端口3306）

```sql
-- 连接到主库
mysql -h127.0.0.1 -P3306 -uroot -p

-- 创建复制用户
CREATE USER 'repl'@'%' IDENTIFIED BY 'repl_password';
GRANT REPLICATION SLAVE ON *.* TO 'repl'@'%';
FLUSH PRIVILEGES;

-- 查看主库状态
SHOW MASTER STATUS;
```

### 2. 从库配置（实例2，端口3307）

```sql
-- 连接到从库
mysql -h127.0.0.1 -P3307 -uroot -p

-- 配置主库信息
CHANGE MASTER TO
  MASTER_HOST='127.0.0.1',
  MASTER_PORT=3306,
  MASTER_USER='repl',
  MASTER_PASSWORD='repl_password',
  MASTER_LOG_FILE='mysql-bin.000001',
  MASTER_LOG_POS=154;

-- 启动复制
START SLAVE;

-- 查看复制状态
SHOW SLAVE STATUS\G
```

## 故障排除

### 1. 查看部署日志

```bash
# 查看最新的部署日志
ls -la /tmp/mysql_multi_instance_*.log
tail -f /tmp/mysql_multi_instance_*.log
```

### 2. 查看实例错误日志

```bash
# 查看实例1的错误日志
tail -f /var/log/mysql/instance1/error.log

# 查看实例2的错误日志
tail -f /var/log/mysql/instance2/error.log
```

### 3. 常见问题

#### 端口被占用
- 错误信息：`端口3306已被占用`
- 解决方法：使用 `-p` 参数指定其他起始端口

#### 内存不足
- 错误信息：`Cannot allocate memory`
- 解决方法：减少实例数量或增加系统内存

#### 无法连接到实例
- 检查实例是否正在运行：`systemctl status mysqld<port>`
- 检查端口是否监听：`netstat -tlnp | grep <port>`
- 检查防火墙设置：`firewall-cmd --list-all`

### 4. 性能优化建议

1. **磁盘I/O优化**
   - 将不同实例的数据目录分布到不同的磁盘
   - 使用SSD提升性能

2. **内存优化**
   - 根据实际负载调整Buffer Pool大小
   - 避免过度分配导致系统内存不足

3. **CPU优化**
   - 设置不同实例的CPU亲和性
   - 避免所有实例同时进行高负载操作

## 安全建议

1. **修改默认密码**
   ```sql
   ALTER USER 'root'@'localhost' IDENTIFIED BY '新的强密码';
   ```

2. **限制root访问**
   ```sql
   DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost');
   FLUSH PRIVILEGES;
   ```

3. **创建应用专用用户**
   ```sql
   CREATE USER 'app_user'@'%' IDENTIFIED BY '密码';
   GRANT SELECT, INSERT, UPDATE, DELETE ON mydb.* TO 'app_user'@'%';
   ```

4. **定期备份**
   ```bash
   # 备份单个实例
   mysqldump -h127.0.0.1 -P3306 -uroot -p --all-databases > backup_3306.sql
   
   # 备份脚本示例
   for port in 3306 3307 3308; do
     mysqldump -h127.0.0.1 -P$port -uroot -p --all-databases > backup_$port_$(date +%Y%m%d).sql
   done
   ```

## 监控建议

1. **使用Prometheus + Grafana**
   - 安装MySQL Exporter for each instance
   - 配置不同的端口用于metrics采集

2. **使用Zabbix**
   - 为每个实例配置独立的监控项
   - 设置告警规则

3. **自定义监控脚本**
   ```bash
   # 检查所有实例状态
   for port in 3306 3307 3308; do
     echo "Checking instance on port $port"
     mysqladmin -h127.0.0.1 -P$port -uroot -p ping
   done
   ```

## 注意事项

1. 部署前确保系统有足够的资源（CPU、内存、磁盘）
2. 实例数量不宜过多，建议单机不超过5个实例
3. 定期检查各实例的性能和资源使用情况
4. 做好数据备份和灾难恢复计划
5. 生产环境使用前充分测试

## 更新日志

- v1.2 (2024-01-21)
  - 简化删除操作，只支持通过端口号删除单个实例
  - 保留 -i all 选项用于删除所有实例
  - 提高脚本的易用性和安全性

- v1.1 (2024-01-21)
  - 新增通过端口号管理实例功能
  - 新增 list 命令列出所有实例
  - 修复实例管理时端口识别错误的问题
  - 优化删除实例的用户体验

- v1.0 (2024-01-21)
  - 初始版本发布
  - 支持多实例自动部署
  - 支持实例管理功能
  - 智能内存分配

## 许可证

本脚本采用MIT许可证开源。

## 作者

Created by Cline AI Assistant
