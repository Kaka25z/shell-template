# LNMP + Discuz! X3.5 部署脚本架构设计

## 脚本整体架构

### 1. 主安装脚本 (install.sh)
**功能**: 协调整个安装流程，提供用户交互界面
**接口设计**:
```bash
./install.sh [OPTIONS]
  -h, --help              显示帮助信息
  -y, --yes               自动确认所有提示
  -d, --domain DOMAIN     设置域名（默认使用IP）
  -p, --port PORT         设置HTTP端口（默认80）
  --skip-nginx            跳过Nginx安装
  --skip-php              跳过PHP安装
  --clean                 清理安装文件
```

### 2. 通用函数库 (utils/common.sh)
**功能**: 提供通用工具函数
```bash
# 颜色输出函数
print_info()    # 蓝色信息
print_success() # 绿色成功
print_error()   # 红色错误
print_warning() # 黄色警告

# 系统检查函数
check_os()          # 检查操作系统
check_root()        # 检查root权限
check_selinux()     # 检查SELinux状态
check_firewall()    # 检查防火墙状态

# 工具函数
download_file()     # 下载文件并验证
backup_file()       # 备份文件
create_user()       # 创建系统用户
set_permissions()   # 设置文件权限
```

### 3. 日志记录模块 (utils/logger.sh)
**功能**: 统一的日志记录
```bash
# 日志级别
LOG_LEVEL_DEBUG=0
LOG_LEVEL_INFO=1
LOG_LEVEL_WARNING=2
LOG_LEVEL_ERROR=3

# 日志函数
log_debug()     # 调试信息
log_info()      # 一般信息
log_warning()   # 警告信息
log_error()     # 错误信息
log_separator() # 分隔线

# 日志文件：/var/log/lnmp-discuz-install.log
```

### 4. Nginx安装脚本 (scripts/install_nginx.sh)
**功能**: 编译安装Nginx 1.28.0
**主要步骤**:
1. 安装编译依赖
2. 下载Nginx源码
3. 配置编译参数
4. 编译安装
5. 创建systemd服务
6. 初始化配置

**编译参数**:
```bash
./configure \
  --prefix=/etc/nginx \
  --sbin-path=/usr/sbin/nginx \
  --modules-path=/usr/lib64/nginx/modules \
  --conf-path=/etc/nginx/nginx.conf \
  --error-log-path=/var/log/nginx/error.log \
  --http-log-path=/var/log/nginx/access.log \
  --pid-path=/var/run/nginx.pid \
  --lock-path=/var/run/nginx.lock \
  --http-client-body-temp-path=/var/cache/nginx/client_temp \
  --http-proxy-temp-path=/var/cache/nginx/proxy_temp \
  --http-fastcgi-temp-path=/var/cache/nginx/fastcgi_temp \
  --user=nginx \
  --group=nginx \
  --with-http_ssl_module \
  --with-http_realip_module \
  --with-http_addition_module \
  --with-http_sub_module \
  --with-http_dav_module \
  --with-http_flv_module \
  --with-http_mp4_module \
  --with-http_gunzip_module \
  --with-http_gzip_static_module \
  --with-http_random_index_module \
  --with-http_secure_link_module \
  --with-http_stub_status_module \
  --with-http_auth_request_module \
  --with-threads \
  --with-stream \
  --with-stream_ssl_module \
  --with-http_slice_module \
  --with-file-aio \
  --with-http_v2_module
```

### 5. PHP安装脚本 (scripts/install_php.sh)
**功能**: 安装PHP 8.0及必需扩展
**主要步骤**:
1. 添加EPEL和Remi仓库
2. 安装PHP 8.0核心包
3. 安装必需扩展
4. 配置PHP-FPM
5. 处理systemd超时问题

**必需扩展列表**:
- php80-php-fpm
- php80-php-cli
- php80-php-common
- php80-php-mysqlnd
- php80-php-pdo
- php80-php-gd
- php80-php-mbstring
- php80-php-xml
- php80-php-json
- php80-php-zip
- php80-php-curl
- php80-php-opcache
- php80-php-fileinfo

### 6. Discuz部署脚本 (scripts/install_discuz.sh)
**功能**: 下载并部署Discuz! X3.5
**主要步骤**:
1. 创建网站目录
2. 下载Discuz源码
3. 解压并整理文件
4. 设置目录权限
5. 配置rewrite规则

**权限设置策略**:
```bash
# 基础权限
find /opt/www/discuz -type f -exec chmod 644 {} \;
find /opt/www/discuz -type d -exec chmod 755 {} \;

# 可写目录
chmod -R 777 /opt/www/discuz/data
chmod -R 777 /opt/www/discuz/uc_client/data/cache
chmod -R 777 /opt/www/discuz/uc_server/data
chmod -R 777 /opt/www/discuz/config
chmod 777 /opt/www/discuz/uc_server/data/config.inc.php
```

### 7. 服务配置脚本 (scripts/configure_services.sh)
**功能**: 配置所有服务的整合
**主要任务**:
1. 配置Nginx站点
2. 配置PHP-FPM池
3. 设置日志轮转
4. 配置防火墙规则
5. 启动并启用服务

### 8. 配置文件模板

#### Nginx主配置 (configs/nginx.conf)
```nginx
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log;
pid /run/nginx.pid;

events {
    worker_connections 1024;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;
    
    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" "$http_x_forwarded_for"';
    
    access_log /var/log/nginx/access.log main;
    
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    keepalive_timeout 65;
    types_hash_max_size 2048;
    
    gzip on;
    gzip_vary on;
    gzip_comp_level 6;
    gzip_types text/plain text/css text/xml text/javascript 
               application/json application/javascript application/xml+rss;
    
    include /etc/nginx/conf.d/*.conf;
}
```

#### Discuz站点配置 (configs/discuz.conf)
```nginx
server {
    listen 80;
    server_name _;
    root /opt/www/discuz;
    index index.php index.html index.htm;
    
    # 访问日志
    access_log /var/log/nginx/discuz_access.log;
    error_log /var/log/nginx/discuz_error.log;
    
    # PHP解析配置
    location ~ \.php$ {
        fastcgi_pass   127.0.0.1:9000;
        fastcgi_index  index.php;
        fastcgi_param  SCRIPT_FILENAME $document_root$fastcgi_script_name;
        include        fastcgi_params;
        
        # PHP超时设置
        fastcgi_connect_timeout 300;
        fastcgi_send_timeout 300;
        fastcgi_read_timeout 300;
    }
    
    # Discuz伪静态规则
    location / {
        rewrite ^([^\.]*)/topic-(.+)\.html$ $1/portal.php?mod=topic&topic=$2 last;
        rewrite ^([^\.]*)/article-([0-9]+)-([0-9]+)\.html$ $1/portal.php?mod=view&aid=$2&page=$3 last;
        rewrite ^([^\.]*)/forum-(\w+)-([0-9]+)\.html$ $1/forum.php?mod=forumdisplay&fid=$2&page=$3 last;
        rewrite ^([^\.]*)/thread-([0-9]+)-([0-9]+)-([0-9]+)\.html$ $1/forum.php?mod=viewthread&tid=$2&extra=page%3D$4&page=$3 last;
        rewrite ^([^\.]*)/group-([0-9]+)-([0-9]+)\.html$ $1/forum.php?mod=group&fid=$2&page=$3 last;
        rewrite ^([^\.]*)/space-(username|uid)-(.+)\.html$ $1/home.php?mod=space&$2=$3 last;
        rewrite ^([^\.]*)/blog-([0-9]+)-([0-9]+)\.html$ $1/home.php?mod=space&uid=$2&do=blog&id=$3 last;
        rewrite ^([^\.]*)/(fid|tid)-([0-9]+)\.html$ $1/archiver/index.php?action=$2&value=$3 last;
        rewrite ^([^\.]*)/([a-z]+[a-z0-9_]*)-([a-z0-9_\-]+)\.html$ $1/plugin.php?id=$2:$3 last;
        if (!-e $request_filename) {
            return 404;
        }
    }
    
    # 静态资源缓存
    location ~ .*\.(gif|jpg|jpeg|png|bmp|swf)$ {
        expires 30d;
    }
    
    location ~ .*\.(js|css)?$ {
        expires 12h;
    }
    
    # 禁止访问的文件
    location ~ /\.(ht|svn|git) {
        deny all;
    }
}
```

#### PHP-FPM配置 (configs/www.conf)
```ini
[www]
user = nginx
group = nginx
listen = 127.0.0.1:9000
listen.allowed_clients = 127.0.0.1

pm = dynamic
pm.max_children = 50
pm.start_servers = 5
pm.min_spare_servers = 5
pm.max_spare_servers = 35
pm.max_requests = 500

; PHP配置覆盖
php_admin_value[memory_limit] = 128M
php_admin_value[upload_max_filesize] = 20M
php_admin_value[post_max_size] = 20M
php_admin_value[max_execution_time] = 300
php_admin_value[max_input_time] = 300
php_admin_value[session.gc_maxlifetime] = 1440

; 错误日志
php_admin_flag[log_errors] = on
php_admin_value[error_log] = /var/log/php-fpm/www-error.log

; 安全设置
php_admin_value[disable_functions] = exec,passthru,shell_exec,system,proc_open,popen,parse_ini_file,show_source
```

### 9. 错误处理机制
每个脚本都应包含：
1. set -e（遇错即停）
2. trap清理函数
3. 详细的错误日志
4. 回滚机制

### 10. 验证清单
部署完成后需要验证：
- [ ] Nginx服务状态
- [ ] PHP-FPM服务状态
- [ ] 端口监听状态
- [ ] 目录权限正确性
- [ ] PHP信息页面访问
- [ ] Discuz安装页面访问
- [ ] 日志文件创建
- [ ] SELinux上下文（如果启用）