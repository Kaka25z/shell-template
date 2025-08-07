#!/bin/bash

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 配置变量
NGINX_VERSION="1.28.0"
NGINX_USER="nginx"
NGINX_GROUP="nginx"
NGINX_PREFIX="/usr/local/nginx"
NGINX_SBIN="/usr/sbin/nginx"
NGINX_LOG_DIR="/usr/local/nginx/logs"
NGINX_VAR_DIR="/usr/local/nginx/cache"
PACKAGE_MANAGER="yum"

# 脚本目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"

# 日志函数
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 检查是否为root用户
check_root() {
    if [ "$EUID" -ne 0 ]; then
        log_error "请使用root用户运行此脚本"
        exit 1
    fi
}

# 安装依赖包
install_dependencies() {
    log_info "安装依赖包..."
    $PACKAGE_MANAGER groupinstall "Development Tools" -y
    $PACKAGE_MANAGER install -y gcc gcc-c++ make pcre-devel zlib-devel openssl-devel wget tar epel-release geoip-devel
    [ $? -eq 0 ] && log_success "依赖包安装完成" || { log_error "依赖包安装失败"; exit 1; }
}

# 创建nginx用户
create_nginx_user() {
    log_info "创建nginx用户..."
    if id "$NGINX_USER" &>/dev/null; then
        log_warning "用户 $NGINX_USER 已存在"
    else
        groupadd nginx 2>/dev/null || true
        useradd -r -g nginx -s /sbin/nologin -d /usr/local/nginx/cache -c "nginx user" $NGINX_USER
        [ $? -eq 0 ] && log_success "nginx用户创建成功" || { log_error "nginx用户创建失败"; exit 1; }
    fi
}

# 下载并编译nginx
download_and_compile_nginx() {
    log_info "下载nginx源码..."
    cd /tmp
    
    if [ ! -f "nginx-${NGINX_VERSION}.tar.gz" ]; then
        wget "http://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz"
        [ $? -ne 0 ] && { log_error "nginx源码下载失败"; exit 1; }
    fi
    
    if [ ! -d "nginx-${NGINX_VERSION}" ]; then
        tar -zxf "nginx-${NGINX_VERSION}.tar.gz"
        [ $? -ne 0 ] && { log_error "nginx源码解压失败"; exit 1; }
    fi
    
    log_info "编译nginx..."
    cd "nginx-${NGINX_VERSION}"
    
    ./configure \
        --prefix=$NGINX_PREFIX \
        --sbin-path=$NGINX_SBIN \
        --user=$NGINX_USER \
        --group=$NGINX_GROUP \
        --with-http_ssl_module \
        --with-http_v2_module \
        --with-http_realip_module \
        --with-http_geoip_module \
        --with-http_flv_module \
        --with-http_mp4_module \
        --with-http_gunzip_module  \
        --with-http_gzip_static_module \
        --with-http_stub_status_module \
        --with-stream \
        --with-pcre
    
    [ $? -ne 0 ] && { log_error "nginx配置失败"; }
    
    make -j$(nproc) && make install
    [ $? -eq 0 ] && log_success "nginx编译安装成功" || { log_error "nginx安装失败"; exit 1; }
}

# 创建目录结构
create_directories() {
    log_info "创建nginx目录结构..."
    mkdir -p $NGINX_LOG_DIR
    mkdir -p $NGINX_VAR_DIR/{client_temp,proxy_temp,fastcgi_temp}
    mkdir -p $NGINX_PREFIX/conf.d
    mkdir -p $NGINX_PREFIX/html
    
    # 创建默认首页
    cat > "$NGINX_PREFIX/html/index.html" << 'EOF'
<!DOCTYPE html>
<html>
<head>
    <title>Welcome to nginx!</title>
    <style>
        body {
            width: 35em;
            margin: 0 auto;
            font-family: Tahoma, Verdana, Arial, sans-serif;
            text-align: center;
            padding-top: 100px;
        }
        h1 { color: #2c3e50; }
        p { color: #7f8c8d; }
    </style>
</head>
<body>
    <h1>Welcome to nginx!</h1>
    <p>If you see this page, the nginx web server is successfully installed and working.</p>
    <p><em>Thank you for using nginx.</em></p>
</body>
</html>
EOF
    
    chown -R $NGINX_USER:$NGINX_GROUP $NGINX_LOG_DIR $NGINX_VAR_DIR $NGINX_PREFIX/html
    log_success "nginx目录结构创建完成"
}

# 创建systemd服务文件
create_systemd_service() {
    log_info "创建nginx systemd服务文件..."
    
    cat > "/etc/systemd/system/nginx.service" << EOF
[Unit]
Description=nginx - high performance web server
Documentation=http://nginx.org/en/docs/
After=network-online.target remote-fs.target nss-lookup.target
Wants=network-online.target

[Service]
Type=forking
PIDFile=/usr/local/nginx/logs/nginx.pid
ExecStart=$NGINX_SBIN
ExecReload=/bin/kill -s HUP \$MAINPID
ExecStop=/bin/kill -s TERM \$MAINPID

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable nginx
    log_success "nginx systemd服务文件创建完成"
}

# 配置nginx主配置文件
configure_nginx_conf() {
    log_info "配置nginx主配置文件..."
    
    # 备份原始配置文件
    [ -f "$NGINX_PREFIX/conf/nginx.conf" ] && cp "$NGINX_PREFIX/conf/nginx.conf" "$NGINX_PREFIX/conf/nginx.conf.bak"
    
    # 使用脚本目录下的nginx.conf作为默认配置
    if [ -f "$PARENT_DIR/nginx.conf" ]; then
        cp "$PARENT_DIR/nginx.conf" "$NGINX_PREFIX/conf/nginx.conf"
        log_success "使用$PARENT_DIR/nginx.conf作为默认配置"
    else
        log_error "$PARENT_DIR/nginx.conf不存在，请确保配置文件存在"
        exit 1
    fi
    
    # 确保虚拟主机配置目录包含在配置中
    if ! grep -q "include.*conf\.d/\*\.conf" "$NGINX_PREFIX/conf/nginx.conf"; then
        sed -i '/http {/a\    include /usr/local/nginx/conf.d/*.conf;' "$NGINX_PREFIX/conf/nginx.conf"
    fi
    
    log_success "nginx主配置文件配置完成"
}

# nginx服务管理
is_nginx_running() { ps aux | grep -v grep | grep "$NGINX_SBIN" > /dev/null; }

start_nginx() {
    is_nginx_running && { log_warning "nginx已经在运行中"; return 0; }
    $NGINX_SBIN && log_success "nginx启动成功" || { log_error "nginx启动失败"; return 1; }
}

stop_nginx() {
    ! is_nginx_running && { log_warning "nginx未运行"; return 0; }
    $NGINX_SBIN -s quit && log_success "nginx停止成功" || { log_error "nginx停止失败"; return 1; }
}

restart_nginx() {
    log_info "重启nginx服务..."
    stop_nginx
    sleep 2
    start_nginx
}

reload_nginx() {
    ! is_nginx_running && { log_error "nginx未运行，无法重载配置"; return 1; }
    $NGINX_SBIN -s reload && log_success "nginx配置重载成功" || { log_error "nginx配置重载失败"; return 1; }
}

test_nginx() {
    $NGINX_SBIN -t && log_success "nginx配置语法正确" || { log_error "nginx配置语法错误"; return 1; }
}

check_nginx_status() {
    if is_nginx_running; then
        local pid=$(ps aux | grep -v grep | grep "$NGINX_SBIN" | awk '{print $2}' | head -1)
        log_success "nginx正在运行，PID: $pid"
        echo "监听端口:"
        netstat -tlnp 2>/dev/null | grep nginx || ss -tlnp | grep nginx
    else
        log_warning "nginx未运行"
        return 1
    fi
}

# 安装nginx
install_nginx() {
    log_info "开始安装nginx..."
    
    if [ -f "$NGINX_SBIN" ]; then
        log_warning "nginx已安装"
        $NGINX_SBIN -v
        read -p "是否重新安装? (y/N): " reinstall
        [[ ! $reinstall =~ ^[Yy]$ ]] && { log_info "取消安装"; return 0; }
        stop_nginx
    fi
    
    check_root
    install_dependencies
    create_nginx_user
    download_and_compile_nginx
    create_directories
    create_systemd_service
    configure_nginx_conf
    start_nginx
    
    log_success "nginx安装完成!"
    log_info "nginx版本: $($NGINX_SBIN -v 2>&1)"
    log_info "配置文件: $NGINX_PREFIX/conf/nginx.conf"
    log_info "虚拟主机配置目录: $NGINX_PREFIX/conf.d/"
    log_info "默认网站目录: $NGINX_PREFIX/html/"
    log_info "日志目录: $NGINX_LOG_DIR"
    log_info "服务管理: systemctl start|stop|restart|reload nginx"
    check_nginx_status
}

# 替换模板变量
replace_template_vars() {
    local template_file="$1"
    local output_file="$2"
    shift 2
    
    cp "$template_file" "$output_file"
    
    while [ $# -gt 1 ]; do
        local var="$1"
        local value="$2"
        sed -i "s|{{$var}}|$value|g" "$output_file"
        shift 2
    done
}

# 创建默认页面
create_default_page() {
    local web_root="$1"
    local title="$2"
    
    mkdir -p "$web_root"
    replace_template_vars "$SCRIPT_DIR/default_index.html" "$web_root/index.html" \
        "TITLE" "$title" \
        "WEB_ROOT" "$web_root"
    chown -R $NGINX_USER:$NGINX_GROUP "$web_root"
}

# 基于端口的虚拟主机设置
setup_port_vhost() {
    log_info "基于端口的虚拟主机设置"
    
    [ ! -f "$NGINX_SBIN" ] && { log_error "nginx未安装，请先安装nginx"; return 1; }
    
    while true; do
        read -p "请输入要配置的端口号 (1-65535): " port
        [[ "$port" =~ ^[0-9]+$ ]] && [ "$port" -ge 1 ] && [ "$port" -le 65535 ] && break
        log_error "无效的端口号"
    done
    
    # 检查端口占用
    if netstat -tlnp 2>/dev/null | grep ":$port " >/dev/null; then
        log_warning "端口 $port 已被占用"
        read -p "是否继续? (y/N): " continue_port
        [[ ! $continue_port =~ ^[Yy]$ ]] && return 1
    fi
    
    # 选择网站根目录
    echo "选择网站根目录："
    echo "1. /var/www/port_$port"
    echo "2. /web/port_$port"
    echo "3. 自定义目录"
    
    while true; do
        read -p "请选择 [1-3]: " dir_choice
        case $dir_choice in
            1) web_root="/var/www/port_$port"; break ;;
            2) web_root="/web/port_$port"; break ;;
            3) read -p "请输入自定义目录路径: " web_root; break ;;
            *) log_error "无效选择" ;;
        esac
    done
    
    # 创建虚拟主机配置
    vhost_conf="$NGINX_PREFIX/conf.d/port_${port}.conf"
    replace_template_vars "$SCRIPT_DIR/port_vhost.conf" "$vhost_conf" \
        "PORT" "$port" \
        "WEB_ROOT" "$web_root" \
        "LOG_DIR" "$NGINX_LOG_DIR"
    
    # 创建网站目录和默认页面
    create_default_page "$web_root" "Port $port Virtual Host"
    
    # 测试并重载配置
    if test_nginx && reload_nginx; then
        log_success "端口虚拟主机设置完成!"
        log_info "访问地址: http://localhost:$port"
        log_info "网站根目录: $web_root"
        log_info "配置文件: $vhost_conf"
    else
        rm -f "$vhost_conf"
        log_error "配置失败"
    fi
}

# 基于域名的虚拟主机设置
setup_domain_vhost() {
    log_info "基于域名的虚拟主机设置"
    
    [ ! -f "$NGINX_SBIN" ] && { log_error "nginx未安装，请先安装nginx"; return 1; }
    
    while true; do
        read -p "请输入域名 (例如: example.com): " domain
        [[ "$domain" =~ ^[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?)*$ ]] && break
        log_error "无效的域名格式"
    done
    
    # 选择监听端口
    echo "选择监听端口："
    echo "1. 80 (HTTP)"
    echo "2. 443 (HTTPS)"
    echo "3. 自定义端口"
    
    while true; do
        read -p "请选择 [1-3]: " port_choice
        case $port_choice in
            1) listen_port="80"; break ;;
            2) listen_port="443 ssl"; log_warning "注意：HTTPS需要SSL证书配置"; break ;;
            3) read -p "请输入端口号: " custom_port
               [[ "$custom_port" =~ ^[0-9]+$ ]] && listen_port="$custom_port" && break
               log_error "无效的端口号" ;;
            *) log_error "无效选择" ;;
        esac
    done
    
    # 选择网站根目录
    echo "选择网站根目录："
    echo "1. /var/www/$domain"
    echo "2. /web/$domain"
    echo "3. 自定义目录"
    
    while true; do
        read -p "请选择 [1-3]: " dir_choice
        case $dir_choice in
            1) web_root="/var/www/$domain"; break ;;
            2) web_root="/web/$domain"; break ;;
            3) read -p "请输入自定义目录路径: " web_root; break ;;
            *) log_error "无效选择" ;;
        esac
    done
    
    # 创建虚拟主机配置
    safe_domain=$(echo "$domain" | sed 's/[^a-zA-Z0-9]/_/g')
    vhost_conf="$NGINX_PREFIX/conf.d/domain_${safe_domain}.conf"
    replace_template_vars "$SCRIPT_DIR/domain_vhost.conf" "$vhost_conf" \
        "DOMAIN" "$domain" \
        "LISTEN_PORT" "$listen_port" \
        "WEB_ROOT" "$web_root" \
        "LOG_DIR" "$NGINX_LOG_DIR"
    
    # 创建网站目录和默认页面
    create_default_page "$web_root" "$domain"
    
    # 测试并重载配置
    if test_nginx && reload_nginx; then
        log_success "域名虚拟主机设置完成!"
        log_info "访问地址: http://$domain"
        log_info "网站根目录: $web_root"
        log_info "配置文件: $vhost_conf"
    else
        rm -f "$vhost_conf"
        log_error "配置失败"
    fi
}

# 查看虚拟主机列表
list_vhosts() {
    log_info "当前虚拟主机列表："
    echo
    
    [ ! -d "$NGINX_PREFIX/conf.d" ] && { log_warning "配置目录不存在"; return 1; }
    
    local configs=$(find "$NGINX_PREFIX/conf.d" -name "*.conf" 2>/dev/null)
    [ -z "$configs" ] && { log_warning "未找到虚拟主机配置"; return 0; }
    
    echo "类型    标识                    端口  根目录                    配置文件"
    echo "------------------------------------------------------------------------"
    
    for config in $configs; do
        if [ -f "$config" ]; then
            local type port root_dir
            if [[ "$(basename "$config")" =~ ^port_ ]]; then
                type="端口"
                port=$(basename "$config" .conf | sed 's/port_//')
            else
                type="域名"
                port=$(grep "listen " "$config" | head -1 | awk '{print $2}' | sed 's/;//')
            fi
            root_dir=$(grep "root " "$config" | head -1 | awk '{print $2}' | sed 's/;//')
            
            printf "%-6s  %-22s  %-4s  %-24s  %s\n" "$type" "$(basename "$config" .conf)" "$port" "$root_dir" "$config"
        fi
    done
    echo
}

# 删除虚拟主机
remove_vhost() {
    log_info "删除虚拟主机"
    list_vhosts
    
    read -p "请输入要删除的配置文件名（不含.conf后缀）: " config_name
    config_file="$NGINX_PREFIX/conf.d/${config_name}.conf"
    
    [ ! -f "$config_file" ] && { log_error "配置文件不存在"; return 1; }
    
    log_warning "即将删除: $config_file"
    read -p "确认删除? (y/N): " confirm
    [[ ! $confirm =~ ^[Yy]$ ]] && { log_info "取消删除"; return 0; }
    
    rm -f "$config_file"
    reload_nginx && log_success "虚拟主机删除完成" || log_error "nginx重载失败"
}

# 设置nginx下载服务器
setup_download_server() {
    log_info "设置nginx下载服务器"
    
    [ ! -f "$NGINX_SBIN" ] && { log_error "nginx未安装，请先安装nginx"; return 1; }
    
    # 输入下载目录
    while true; do
        read -p "请输入下载文件目录的绝对路径: " download_dir
        
        # 验证目录路径
        if [[ ! "$download_dir" =~ ^/.* ]]; then
            log_error "请输入绝对路径（以/开头）"
            continue
        fi
        
        # 检查目录是否存在
        if [ ! -d "$download_dir" ]; then
            log_warning "目录 $download_dir 不存在"
            read -p "是否创建此目录? (y/N): " create_dir
            if [[ $create_dir =~ ^[Yy]$ ]]; then
                mkdir -p "$download_dir"
                if [ $? -eq 0 ]; then
                    log_success "目录创建成功"
                    break
                else
                    log_error "目录创建失败"
                    continue
                fi
            else
                continue
            fi
        else
            break
        fi
    done
    
    # 检查目录权限
    if [ ! -r "$download_dir" ]; then
        log_warning "nginx用户可能无法读取目录: $download_dir"
        read -p "是否设置目录权限? (Y/n): " set_perm
        if [[ ! $set_perm =~ ^[Nn]$ ]]; then
            chmod 755 "$download_dir"
            chown -R $NGINX_USER:$NGINX_GROUP "$download_dir"
            log_success "目录权限设置完成"
        fi
    fi
    
    # 输入域名
    while true; do
        read -p "请输入下载服务器域名 (例如: download.example.com): " domain
        
        # 验证域名格式
        if [[ ! "$domain" =~ ^[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?)*$ ]]; then
            log_error "无效的域名格式"
            continue
        fi
        
        # 检查域名配置是否已存在
        local existing_config=$(find "$NGINX_PREFIX/conf.d" -name "*.conf" -exec grep -l "server_name[[:space:]]\+$domain[[:space:]]*;" {} \; 2>/dev/null | head -1)
        if [ -n "$existing_config" ]; then
            log_warning "域名 $domain 已经配置过虚拟主机: $existing_config"
            read -p "是否继续配置此域名? (y/N): " continue_domain
            if [[ ! $continue_domain =~ ^[Yy]$ ]]; then
                continue
            fi
        fi
        
        break
    done
    
    # 创建下载服务器配置文件
    safe_domain=$(echo "$domain" | sed 's/[^a-zA-Z0-9]/_/g')
    download_conf="$NGINX_PREFIX/conf.d/download_${safe_domain}.conf"
    
    log_info "创建域名 $domain 的下载服务器配置..."
    
    cat > "$download_conf" << EOF
# Nginx下载服务器 - $domain
server {
    listen 80;
    
    server_name $domain;
    root $download_dir;
    
    # 字符集
    charset utf-8;
    
    # 目录浏览
    location / {
        autoindex on;
        autoindex_exact_size off;
        autoindex_localtime on;
        autoindex_format html;
        
        # 文件下载优化
        sendfile on;
        tcp_nopush on;
        tcp_nodelay on;
        
        # 大文件下载超时设置
        client_max_body_size 0;
        client_body_timeout 120s;
        send_timeout 120s;
        
        # 支持断点续传
        add_header Accept-Ranges bytes;
    }
    
    # 下载文件MIME类型
    location ~* \.(zip|rar|7z|tar|gz|bz2|xz)$ {
        add_header Content-Disposition "attachment";
    }
    
    location ~* \.(exe|msi|dmg|pkg|deb|rpm)$ {
        add_header Content-Disposition "attachment";
    }
    
    location ~* \.(iso|img|bin)$ {
        add_header Content-Disposition "attachment";
    }
    
    # 安全配置
    location ~ /\. {
        deny all;
    }
    
    # 防止访问敏感文件
    location ~* \.(conf|ini|log|bak|old|tmp)$ {
        deny all;
    }
    
    # 错误页面
    error_page 404 /404.html;
    location = /404.html {
        return 404 'File not found';
        add_header Content-Type text/plain;
    }
}
EOF
    
    # 测试并重载配置
    if test_nginx && reload_nginx; then
        log_success "nginx下载服务器设置完成！"
        log_info "访问地址: http://$domain"
        log_info "下载目录: $download_dir"
        log_info "配置文件: $download_conf"
    else
        rm -f "$download_conf"
        log_error "配置失败"
    fi
}

setup_nginx_status() {
    log_info "开启nginx状态模块"
    
    [ ! -f "$NGINX_SBIN" ] && { log_error "nginx未安装，请先安装nginx"; return 1; }
    
    # 输入状态页面访问路径
    while true; do
        read -p "请输入状态页面访问路径 (默认: /nginx_status): " status_path
        [ -z "$status_path" ] && status_path="/nginx_status"
        
        # 验证路径格式
        if [[ ! "$status_path" =~ ^/.* ]]; then
            log_error "路径必须以 / 开头"
            continue
        fi
        
        break
    done
    
    # 检查主配置文件
    main_conf="$NGINX_PREFIX/conf/nginx.conf"
    
    log_info "在nginx主配置中添加状态模块..."
    
    # 检查主配置文件中是否已有状态配置
    if grep -q "location $status_path" "$main_conf"; then
        log_warning "状态模块配置已存在"
        read -p "是否替换现有配置? (y/N): " replace_config
        [[ ! $replace_config =~ ^[Yy]$ ]] && { log_info "取消配置"; return 0; }
        
        # 删除已有的状态配置块
        sed -i "/location $status_path/,/^[[:space:]]*}/d" "$main_conf"
        log_info "已删除旧的状态配置"
    fi
    
    # 在http块中的第一个server块添加状态模块location
    if grep -q "server {" "$main_conf"; then
    
        sed -i '/server {/,/^[[:space:]]*}/{
            /^[[:space:]]*}$/{
                i\
    # Nginx状态模块配置\
    location '"$status_path"' {\
        stub_status on;\
        access_log off;\
        \
        # 限制访问来源（仅本地和内网）\
        allow 127.0.0.1;\
        allow ::1;\
        allow 192.168.0.0/24;\
        allow 10.0.0.0/24;\
        allow 172.16.0.0/12;\
        deny all;\
    }\

            }
        }' "$main_conf"
        
        # 测试并重载配置
        if test_nginx && reload_nginx; then
            log_success "nginx状态模块设置完成！"
            echo ""
            log_info "状态页面访问信息："
            log_info "访问地址: http://localhost$status_path"
            log_info "配置文件: $main_conf"
            echo ""
            log_info "状态页面说明："
            log_info "- Active connections: 当前活跃连接数"
            log_info "- server accepts handled requests: 服务器接受、处理、请求总数"
            log_info "- Reading: 正在读取请求头的连接数"
            log_info "- Writing: 正在发送响应的连接数"
            log_info "- Waiting: 等待请求的空闲连接数"
            echo ""
            log_info "访问限制: 仅允许本地和内网访问"
        else
            log_error "配置失败，请检查nginx配置文件语法"
        fi
    else
        log_error "未找到server配置块，请检查nginx配置文件"
        return 1
    fi
}

# Nginx管理菜单
show_nginx_menu() {
    clear
    echo -e "${BLUE}==============================${NC}"
    echo -e "${BLUE}       Nginx 管理菜单         ${NC}"
    echo -e "${BLUE}==============================${NC}"
    echo "1. 安装nginx (1.28)"
    echo "2. 基于端口的虚拟主机"
    echo "3. 基于域名的虚拟主机"
    echo "4. 设置下载服务器"
    echo "5. 查看虚拟主机列表"
    echo "6. 删除虚拟主机"
    echo "7. 开启nginx状态模块"
    echo "0. 返回主菜单"
    echo -e "${BLUE}==============================${NC}"
}

# Nginx管理主程序
nginx_main() {
    while true; do
        show_nginx_menu
        read -p "请选择操作 [0-10]: " choice
        
        case $choice in
            1) install_nginx ;;
            2) setup_port_vhost ;;
            3) setup_domain_vhost ;;
            4) setup_download_server ;;
            5) list_vhosts ;;
            6) remove_vhost ;;
            7) setup_nginx_status ;;
            0) return ;;
            *) log_error "无效选择" ;;
        esac
        echo
        read -p "按任意键继续..." -n 1
    done
}

# 如果直接运行此脚本，则启动nginx管理
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    nginx_main "$@"
fi
