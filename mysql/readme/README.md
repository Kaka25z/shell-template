# MySQL 自动化安装脚本集合

本仓库包含了多个用于自动化安装和部署MySQL的Shell脚本，适用于CentOS 7系统。

## 脚本列表

### 1. mysql57_centos7_install.sh - 编译安装脚本
MySQL 5.7源码编译安装脚本，适合需要定制化编译选项的场景。

**特点：**
- 从源码编译，可自定义编译选项
- 自动安装编译依赖
- 配置优化
- 安装时间：30-60分钟

**快速使用：**
```bash
chmod +x mysql57_centos7_install.sh
./mysql57_centos7_install.sh
```

### 2. mysql57_binary_install.sh - 二进制安装脚本
MySQL 5.7二进制包快速安装脚本，适合快速部署场景。

**特点：**
- 使用官方预编译二进制包
- 安装速度快（5-10分钟）
- 无需编译环境
- 一键安装

**快速使用：**
```bash
chmod +x mysql57_binary_install.sh
./mysql57_binary_install.sh
```

详细文档：[MySQL二进制安装指南](README_binary_install.md)

### 3. mysql_multi_instance_deploy.sh - 多实例部署脚本
在单台服务器上部署多个MySQL实例的管理脚本。

**特点：**
- 支持部署多个独立MySQL实例
- 智能内存分配
- 统一管理接口
- 支持通过端口号管理

**快速使用：**
```bash
# 部署3个实例
./mysql_multi_instance_deploy.sh -n 3

# 查看所有实例
./mysql_multi_instance_deploy.sh -a list
```

详细文档：[MySQL多实例部署指南](README_multi_instance.md)

## 选择建议

| 场景 | 推荐脚本 | 原因 |
|------|---------|------|
| 快速部署 | mysql57_binary_install.sh | 5-10分钟完成安装 |
| 定制化需求 | mysql57_centos7_install.sh | 可自定义编译选项 |
| 开发测试环境 | mysql_multi_instance_deploy.sh | 单机多实例，资源利用率高 |
| 生产环境 | mysql57_binary_install.sh | 官方编译，稳定可靠 |

## 系统要求

- CentOS 7 x86_64
- root权限
- 网络连接
- 最低配置：
  - 内存：2GB（编译安装需要更多）
  - 磁盘：20GB可用空间

## 默认配置

所有脚本的默认配置：
- 安装路径：`/usr/local/mysql`
- 数据目录：`/data/mysql`
- 端口：3306（多实例从3306开始递增）
- 字符集：utf8mb4
- 默认密码：
  - 编译安装：`Aa123456=`
  - 二进制安装：`Mysql@123456`（保存在`/root/mysql_password.txt`）

## 安装后操作

### 1. 修改默认密码
```sql
ALTER USER 'root'@'localhost' IDENTIFIED BY '新密码';
```

### 2. 创建远程访问用户
```sql
CREATE USER 'root'@'%' IDENTIFIED BY '密码';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
```

### 3. 服务管理
```bash
systemctl start mysqld    # 启动
systemctl stop mysqld     # 停止
systemctl restart mysqld  # 重启
systemctl status mysqld   # 状态
```

## 故障排除

### 查看日志
```bash
# 错误日志
tail -f /var/log/mysql/error.log

# 慢查询日志
tail -f /var/log/mysql/slow.log

# 安装日志（编译安装）
cat /tmp/mysql_install_*.log
```

### 常见问题

1. **端口被占用**
   ```bash
   netstat -tlnp | grep 3306
   ```

2. **权限问题**
   ```bash
   chown -R mysql:mysql /data/mysql
   ```

3. **服务无法启动**
   - 检查配置文件：`/etc/my.cnf`
   - 查看错误日志
   - 确认数据目录权限

## 卸载方法

```bash
# 停止服务
systemctl stop mysqld
systemctl disable mysqld

# 删除文件
rm -rf /usr/local/mysql
rm -rf /data/mysql
rm -rf /var/log/mysql
rm -f /etc/my.cnf
rm -f /etc/systemd/system/mysqld.service

# 删除用户
userdel -r mysql

# 重载配置
systemctl daemon-reload
```

## 相关文档

- [MySQL二进制安装指南](README_binary_install.md)
- [MySQL多实例部署指南](README_multi_instance.md)
- [项目总结](项目总结.md)

## 更新日志

### v1.2 (2025-07-21)
- 新增MySQL 5.7二进制包安装脚本
- 优化多实例管理功能
- 更新文档结构

### v1.1 (2025-01-21)
- 多实例脚本支持端口号管理
- 新增list命令
- 修复bug

### v1.0 (2025-01-21)
- 初始版本发布
- 支持MySQL 5.7编译安装
- 支持多实例部署

## 贡献

欢迎提交Issue和Pull Request。

## 许可证

MIT License

## 作者

Created by Cline AI Assistant
