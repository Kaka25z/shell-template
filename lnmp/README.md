# LNMP + Discuz! X3.5 一键部署脚本

这是一个用于在 CentOS 7 系统上自动部署 LNMP (Linux + Nginx + MySQL + PHP) 环境和 Discuz! X3.5 论坛的脚本。

## 特性

- 🚀 一键自动部署，无需手动配置
- 📦 Nginx 1.28.0 编译安装（最新稳定版）
- 🐘 PHP 8.0 及所有必需扩展
- 💬 Discuz! X3.5 最新版本
- 🔧 自动配置优化和安全设置
- 📝 详细的日志记录
- 🔍 部署后自动验证
- 🗑️ 提供卸载脚本

## 系统要求

- 操作系统：CentOS 7 (64位)
- 内存：建议 2GB 以上
- 磁盘空间：至少 10GB 可用空间
- 网络：能够访问互联网下载软件包
- 权限：需要 root 权限执行

## 快速开始

### 1. 下载脚本

```bash
# 克隆或下载脚本包
git clone <repository-url> lnmp-discuz
cd lnmp-discuz
```

### 2. 添加执行权限

```bash
chmod +x install.sh
chmod +x scripts/*.sh
```

### 3. 运行安装脚本

```bash
# 标准安装
./install.sh

# 自动确认所有提示
./install.sh -y

# 查看帮助
./install.sh -h
```

### 4. 安装选项

```bash
选项:
    -h, --help              显示帮助信息
    -y, --yes               自动确认所有提示
    -d, --domain DOMAIN     设置域名（默认使用IP地址）
    -p, --port PORT         设置HTTP端口（默认80）
    --skip-nginx            跳过Nginx安装
    --skip-php              跳过PHP安装
    --skip-discuz           跳过Discuz部署
    --clean                 安装完成后清理临时文件
```

## 目录结构

```
lnmp-discuz/
├── install.sh              # 主安装脚本
├── scripts/               
│   ├── install_nginx.sh    # Nginx安装脚本
│   ├── install_php.sh      # PHP安装脚本
│   ├── install_discuz.sh   # Discuz部署脚本
│   ├── configure_services.sh # 服务配置脚本
│   └── verify_installation.sh # 验证脚本
├── configs/                # 配置文件模板
│   ├── nginx.conf          # Nginx主配置
│   ├── discuz.conf         # Discuz站点配置
│   └── www.conf            # PHP-FPM配置
├── utils/                  # 工具函数
│   ├── common.sh           # 通用函数库
│   └── logger.sh           # 日志函数库
└── README.md               # 本文档
```

## 安装后配置

### 1. 访问安装向导

安装完成后，通过浏览器访问：
- 安装向导：`http://您的服务器IP/install/`
- 安装引导：`http://您的服务器IP/install_guide.html`

### 2. 数据库配置

脚本不安装数据库，您需要准备：
- 数据库服务器地址
- 数据库名称
- 数据库用户名
- 数据库密码

### 3. 安全设置

安装完成后，请执行以下安全操作：
1. 删除 install 目录：`rm -rf /opt/www/discuz/install`
2. 修改 config 目录权限：`chmod 755 /opt/www/discuz/config`
3. 删除测试文件：`rm -f /opt/www/default/phpinfo.php`

## 常用命令

### 服务管理

```bash
# Nginx
systemctl start nginx       # 启动
systemctl stop nginx        # 停止
systemctl restart nginx     # 重启
systemctl status nginx      # 状态

# PHP-FPM
systemctl start php80-php-fpm
systemctl stop php80-php-fpm
systemctl restart php80-php-fpm
systemctl status php80-php-fpm
```

### 日志查看

```bash
# Nginx日志
tail -f /var/log/nginx/access.log
tail -f /var/log/nginx/error.log

# PHP日志
tail -f /var/log/php-fpm/www-error.log

# 安装日志
cat /var/log/lnmp-discuz-install*.log
```

### 监控和维护

```bash
# 检查服务状态
/opt/lnmp/monitor/check_services.sh

# 重启所有服务
/opt/lnmp/monitor/restart_services.sh

# 备份网站
/opt/lnmp/backup/backup_discuz.sh

# 验证安装
./scripts/verify_installation.sh
```

## 卸载

如需卸载整个环境：

```bash
/opt/lnmp/uninstall.sh
```

⚠️ **警告**：卸载会删除所有相关文件，但会备份网站数据。

## 故障排除

### 1. 端口被占用

```bash
# 查看80端口占用
ss -tlnp | grep :80

# 修改默认端口
./install.sh -p 8080
```

### 2. PHP-FPM启动失败

检查日志：
```bash
journalctl -u php80-php-fpm -n 50
```

### 3. Nginx配置错误

```bash
# 测试配置
nginx -t

# 查看错误日志
tail -f /var/log/nginx/error.log
```

### 4. 权限问题

```bash
# 重置权限
chown -R nginx:nginx /opt/www/discuz
chmod -R 755 /opt/www/discuz
chmod -R 777 /opt/www/discuz/data
```

## 性能优化建议

1. **启用OPcache**：已默认启用并优化
2. **配置FastCGI缓存**：已在Nginx中配置
3. **调整PHP-FPM进程数**：编辑 `/etc/opt/remi/php80/php-fpm.d/www.conf`
4. **启用Gzip压缩**：已默认启用

## 安全建议

1. 定期更新系统和软件包
2. 配置防火墙规则
3. 使用HTTPS（需要额外配置SSL证书）
4. 定期备份数据库和文件
5. 限制后台访问IP
6. 修改默认管理员路径

## 技术支持

- Nginx官网：https://nginx.org/
- PHP官网：https://www.php.net/
- Discuz!官网：https://www.discuz.net/

## 版本信息

- Nginx: 1.28.0
- PHP: 8.0
- Discuz: X3.5

## 许可证

本脚本采用 MIT 许可证发布。

## 贡献

欢迎提交问题和改进建议！

---

最后更新：2025年1月