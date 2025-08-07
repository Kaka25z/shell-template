# MySQL 5.7 备份恢复脚本 - CentOS 7

本项目提供了适用于CentOS 7和MySQL 5.7的完整备份恢复解决方案，基于Percona XtraBackup实现企业级数据保护。

## 🚀 功能特性

### 备份功能
- **全量备份**: 基于XtraBackup的在线热备份，不锁表
- **增量备份**: 基于LSN的增量备份，节省存储空间
- **二进制日志备份**: 支持精确的时点恢复
- **压缩备份**: 支持gzip/lz4/lzma压缩算法
- **并行处理**: 多线程并行备份，提高效率
- **完整性验证**: MD5校验和验证备份文件完整性

### 恢复功能
- **全量恢复**: 完整的数据库实例恢复
- **增量恢复**: 基于全量+增量的组合恢复
- **时点恢复**: 精确到秒的Point-in-Time恢复
- **回滚功能**: 恢复失败时可回滚到原始状态
- **验证测试**: 恢复后自动验证数据库状态

### 系统特性
- **自动化调度**: 支持cron定时任务
- **监控告警**: 邮件告警和日志记录
- **权限管理**: 最小化权限原则
- **日志轮转**: 自动日志归档和清理
- **兼容性检查**: 系统环境自动检测

## 📋 系统要求

### 操作系统
- CentOS 7.x (x86_64)
- RHEL 7.x (兼容)

### 软件要求
- MySQL 5.7.x
- Percona XtraBackup 2.4.x
- Python 2.7+ (系统自带)
- Bash 4.0+

### 硬件要求
- 内存: 建议4GB以上
- 磁盘: 备份目录需要数据库大小3-5倍的空间
- CPU: 建议4核以上(影响并行备份性能)

## 🛠️ 安装部署

### 快速安装
```bash
# 1. 下载安装脚本
git clone <repository-url>
cd mysql-backup

# 2. 赋予执行权限
chmod +x setup_centos7.sh

# 3. 执行完整安装（需要root权限）
./setup_centos7.sh --install-all
```

### 手动安装
```bash
# 1. 安装MySQL 5.7
./setup_centos7.sh --install-mysql

# 2. 安装XtraBackup
./setup_centos7.sh --install-xtrabackup

# 3. 配置系统参数
./setup_centos7.sh --configure

# 4. 测试功能
./setup_centos7.sh --test
```

### 安装验证
```bash
# 检查MySQL服务状态
systemctl status mysqld

# 检查XtraBackup版本
xtrabackup --version

# 验证备份脚本
/usr/local/bin/mysql_backup.sh --help
```

## 📖 使用指南

### 基本命令

#### 备份操作
```bash
# 查看备份状态
mysql_backup.sh --status

# 执行全量备份
mysql_backup.sh --full

# 执行增量备份
mysql_backup.sh --incremental

# 备份二进制日志
mysql_backup.sh --binlog

# 自动备份（根据星期判断全量/增量）
mysql_backup.sh --auto

# 清理过期备份
mysql_backup.sh --cleanup

# 验证备份文件
mysql_backup.sh --verify /path/to/backup.xbstream
```

#### 恢复操作
```bash
# 列出可用备份
mysql_restore.sh --list

# 全量恢复
mysql_restore.sh --full 20250124_020000_full

# 增量恢复
mysql_restore.sh --incremental 20250124_020000_full 20250125_030000_incr

# 时点恢复
mysql_restore.sh --point-in-time 20250124_020000_full "2025-01-26 14:30:00" 20250125_030000_incr

# 验证恢复状态
mysql_restore.sh --verify

# 回滚恢复操作
mysql_restore.sh --rollback

# 清理临时文件
mysql_restore.sh --cleanup
```

### 配置文件

主配置文件位置: `/etc/mysql-backup/mysql_backup.conf`

```bash
# 编辑配置文件
vim /etc/mysql-backup/mysql_backup.conf

# 主要配置项：
MYSQL_USER="backup_user"              # 备份用户
MYSQL_PASSWORD="your_password"        # 备份密码
BACKUP_BASE_DIR="/data/backup"        # 备份根目录
FULL_BACKUP_RETENTION=4               # 全量备份保留数量
INCR_BACKUP_RETENTION=7               # 增量备份保留天数
XTRABACKUP_PARALLEL=4                 # 并行线程数
```

### 定时任务

自动创建的cron任务（`/etc/cron.d/mysql-backup`）：
```bash
# 全量备份: 每周日凌晨2点
0 2 * * 0 root /usr/local/bin/mysql_backup.sh --auto

# 增量备份: 周一到周六凌晨3点
0 3 * * 1-6 root /usr/local/bin/mysql_backup.sh --auto

# Binlog备份: 每小时整点
0 * * * * root /usr/local/bin/mysql_backup.sh --binlog

# 清理任务: 每天凌晨4点
0 4 * * * root /usr/local/bin/mysql_backup.sh --cleanup
```

## 📂 目录结构

```
/data/backup/                    # 备份根目录
├── full/                        # 全量备份目录
│   ├── 20250124_020000_full.xbstream
│   ├── 20250124_020000_full.meta
│   └── 20250124_020000_full.log
├── incremental/                 # 增量备份目录
│   ├── 20250125_030000_incr.xbstream
│   ├── 20250125_030000_incr.meta
│   └── 20250125_030000_incr.log
└── binlog/                      # 二进制日志备份
    └── 20250125/
        ├── mysql-bin.000001
        └── mysql-bin.index

/var/log/mysql-backup/           # 备份日志目录
├── backup.log                   # 备份日志
└── restore.log                  # 恢复日志

/usr/local/bin/                  # 脚本目录
├── mysql_backup.sh              # 备份脚本
└── mysql_restore.sh             # 恢复脚本

/etc/mysql-backup/               # 配置目录
└── mysql_backup.conf            # 主配置文件
```

## 📊 监控和日志

### 日志文件
- 备份日志: `/var/log/mysql-backup/backup.log`
- 恢复日志: `/var/log/mysql-backup/restore.log`
- MySQL错误日志: `/var/log/mysqld.log`
- 系统安装日志: `/var/log/mysql_setup.log`

### 监控检查
```bash
# 检查最近的备份
tail -f /var/log/mysql-backup/backup.log

# 检查磁盘空间
df -h /data/backup

# 检查MySQL状态
mysql -u backup_user -p -e "SHOW ENGINE INNODB STATUS\G"

# 检查备份文件完整性
mysql_backup.sh --verify /data/backup/full/latest_backup.xbstream
```

### 告警配置
邮件告警需要配置本地邮件服务：
```bash
# 安装邮件服务
yum install -y mailx

# 配置SMTP（可选）
vim /etc/mail.rc
```

## 🔧 故障排除

### 常见问题

#### 1. 备份失败
```bash
# 检查磁盘空间
df -h /data/backup

# 检查MySQL连接
mysql -u backup_user -p -e "SELECT 1"

# 检查XtraBackup版本兼容性
xtrabackup --version
mysql --version
```

#### 2. 恢复失败
```bash
# 检查备份文件完整性
mysql_restore.sh --verify

# 检查MySQL服务状态  
systemctl status mysqld

# 查看详细错误日志
tail -100 /var/log/mysql-backup/restore.log
```

#### 3. 权限问题
```bash
# 检查文件权限
ls -la /data/backup/

# 修复权限
chown -R mysql:mysql /data/backup/
chmod -R 750 /data/backup/
```

#### 4. 空间不足
```bash
# 清理过期备份
mysql_backup.sh --cleanup

# 检查备份保留策略
grep RETENTION /etc/mysql-backup/mysql_backup.conf
```

### 诊断脚本
```bash
# 系统诊断
cat > /tmp/mysql_backup_check.sh << 'EOF'
#!/bin/bash
echo "=== MySQL备份系统诊断 ==="
echo "系统时间: $(date)"
echo "操作系统: $(cat /etc/redhat-release)"
echo "MySQL版本: $(mysql --version)"
echo "XtraBackup版本: $(xtrabackup --version 2>&1 | head -1)"
echo "MySQL服务状态: $(systemctl is-active mysqld)"
echo "磁盘空间:"
df -h /data/backup
echo "最近备份:"
ls -la /data/backup/full/ | tail -5
echo "备份进程:"
ps aux | grep -E "(mysql|xtrabackup)" | grep -v grep
EOF

chmod +x /tmp/mysql_backup_check.sh
/tmp/mysql_backup_check.sh
```

## 🔒 安全考虑

### 用户权限
- 备份用户使用最小权限原则
- 备份文件设置适当的文件权限
- 定期轮换备份用户密码

### 数据加密
```bash
# 启用备份加密（可选）
vim /etc/mysql-backup/mysql_backup.conf
# 设置: ENABLE_ENCRYPTION=true
```

### 网络传输
- 使用SSH密钥进行远程传输
- 启用网络传输加密
- 限制网络访问权限

## 📈 性能优化

### 备份性能
```bash
# 调整并行线程数
XTRABACKUP_PARALLEL=8

# 启用压缩
XTRABACKUP_COMPRESS="lz4"

# 设置I/O限制
XTRABACKUP_THROTTLE=200
```

### 系统优化
```bash
# 内核参数优化
echo 'vm.swappiness = 1' >> /etc/sysctl.conf
echo 'fs.aio-max-nr = 1048576' >> /etc/sysctl.conf
sysctl -p

# 文件描述符限制
ulimit -n 65536
```

## 🧪 测试验证

### 备份测试
```bash
# 创建测试数据
mysql -u root -p << EOF
CREATE DATABASE backup_test;
USE backup_test;
CREATE TABLE test_data (id INT PRIMARY KEY, data VARCHAR(100));
INSERT INTO test_data VALUES (1, 'test');
EOF

# 执行备份
mysql_backup.sh --full

# 验证备份
mysql_backup.sh --verify /data/backup/full/latest_backup.xbstream
```

### 恢复测试
```bash
# 在测试环境恢复
mysql_restore.sh --full backup_name

# 验证数据完整性
mysql -u root -p -e "SELECT * FROM backup_test.test_data"
```

## 📋 最佳实践

### 备份策略
1. **3-2-1规则**: 3份副本，2种介质，1份异地
2. **定期测试**: 每月进行恢复演练
3. **监控告警**: 及时发现备份异常
4. **文档记录**: 维护备份恢复手册

### 运维建议
1. 定期检查备份日志
2. 监控磁盘空间使用率
3. 验证备份文件完整性
4. 测试恢复流程
5. 更新维护文档

## 🆘 技术支持

### 获取帮助
```bash
# 查看脚本帮助
mysql_backup.sh --help
mysql_restore.sh --help

# 查看配置说明
cat /etc/mysql-backup/mysql_backup.conf
```

### 问题反馈
如遇到问题，请提供以下信息：
1. 操作系统版本
2. MySQL版本
3. XtraBackup版本
4. 错误日志内容
5. 系统资源使用情况

### 参考文档
- [MySQL 5.7官方文档](https://dev.mysql.com/doc/refman/5.7/en/)
- [Percona XtraBackup文档](https://docs.percona.com/percona-xtrabackup/2.4/)
- [CentOS 7系统管理指南](https://docs.centos.org/)

---

## 📄 许可证

本项目基于MIT许可证开源，详见LICENSE文件。

## 🤝 贡献

欢迎提交Issue和Pull Request来改进本项目。

---

**注意**: 在生产环境使用前，请务必在测试环境中充分验证所有功能。