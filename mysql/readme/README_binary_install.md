# MySQL 5.7 二进制包一键安装脚本

## 简介

这是一个用于CentOS 7系统的MySQL 5.7二进制包自动安装脚本。脚本会自动下载官方二进制包，配置systemd服务，并完成数据库初始化。

## 特点

- 一键安装，操作简单
- 使用官方预编译二进制包，无需编译
- 自动配置systemd服务
- 使用--initialize-insecure初始化，启动后设置密码
- 基础配置优化

## 系统要求

- CentOS 7
- root权限
- 网络连接（用于下载MySQL二进制包）

## 使用方法

### 1. 下载脚本
```bash
wget https://raw.githubusercontent.com/your-repo/mysql57_binary_install.sh
# 或者直接创建脚本文件
```

### 2. 添加执行权限
```bash
chmod +x mysql57_binary_install.sh
```

### 3. 执行安装
```bash
./mysql57_binary_install.sh
```

## 安装内容

脚本会自动完成以下操作：

1. **环境检查** - 检查系统版本和已安装的MySQL
2. **安装依赖** - 安装libaio和numactl-libs
3. **创建用户** - 创建mysql用户和组
4. **下载二进制包** - 从官方下载MySQL 5.7.44
5. **解压安装** - 解压到/usr/local/mysql
6. **生成配置** - 创建优化的my.cnf
7. **初始化数据库** - 使用--initialize-insecure初始化（无初始密码）
8. **配置systemd** - 创建并启动服务
9. **设置密码** - 服务启动后自动设置默认密码

## 默认配置

- **安装路径**: `/usr/local/mysql`
- **数据目录**: `/data/mysql`
- **配置文件**: `/etc/my.cnf`
- **端口**: `3306`
- **字符集**: `utf8mb4`
- **服务名**: `mysqld`

## 安装后操作

### 1. 查看默认密码
```bash
cat /root/mysql_password.txt
# 默认密码：Mysql@123456
```

### 2. 登录MySQL
```bash
mysql -u root -p
# 输入密码：Mysql@123456
```

### 3. 修改密码（强烈建议）
```sql
ALTER USER 'root'@'localhost' IDENTIFIED BY '你的新密码';
```

### 4. 创建远程访问用户（可选）
```sql
CREATE USER 'root'@'%' IDENTIFIED BY '你的密码';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
```

## 服务管理

```bash
# 启动服务
systemctl start mysqld

# 停止服务
systemctl stop mysqld

# 重启服务
systemctl restart mysqld

# 查看状态
systemctl status mysqld

# 查看日志
tail -f /var/log/mysql/error.log
```

## 配置优化

脚本会根据系统内存自动优化以下参数：

- **innodb_buffer_pool_size** - 设置为系统内存的50%
- **max_connections** - 默认500
- **innodb_log_file_size** - 256M
- **slow_query_log** - 启用慢查询日志

## 故障排除

### 1. 下载失败
- 检查网络连接
- 手动下载二进制包到/tmp目录

### 2. 服务启动失败
- 检查错误日志：`/var/log/mysql/error.log`
- 检查端口占用：`netstat -tlnp | grep 3306`
- 检查数据目录权限

### 3. 密码设置失败
- 检查MySQL服务是否正常启动
- 查看错误日志了解详细信息
- 尝试手动设置密码

## 注意事项

1. 脚本会检测已安装的MySQL，避免重复安装
2. 默认密码保存在`/root/mysql_password.txt`
3. 默认密码为`Mysql@123456`，建议立即修改
4. 建议安装后进行安全加固

## 版本信息

- 脚本版本：1.0
- MySQL版本：5.7.44
- 适用系统：CentOS 7

## 作者

Cline

## 许可证

MIT License
