#!/bin/bash
# Nginx 1.28.0 编译安装脚本

# 设置错误处理
set -e
trap 'echo "错误发生在第 $LINENO 行"; exit 1' ERR

# 加载公共函数
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/common.sh"
source "$SCRIPT_DIR/../utils/logger.sh"

# 定义变量
NGINX_VERSION="1.28.0"
NGINX_URL="http://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz"
NGINX_USER="nginx"
NGINX_GROUP="nginx"
TEMP_DIR="/tmp/nginx-install"
NGINX_PREFIX="/etc/nginx"
NGINX_SBIN="/usr/sbin/nginx"
NGINX_LOG_DIR="/var/log/nginx"
NGINX_CACHE_DIR="/var/cache/nginx"
NGINX_PID="/var/run/nginx.pid"

# 函数：安装编译依赖
install_dependencies() {
    log_step 1 "安装Nginx编译依赖"
    
    local packages=(
        "gcc"
        "gcc-c++"
        "make"
        "pcre-devel"
        "zlib-devel"
        "openssl-devel"
        "wget"
        "tar"
    )
    
    for package in "${packages[@]}"; do
        if ! check_package "$package"; then
            log_info "安装包: $package"
            yum install -y "$package" || log_error_exit "安装 $package 失败"
        else
            log_info "包已安装: $package"
        fi
    done
    
    log_success "依赖安装完成"
}

# 函数：创建Nginx用户
create_nginx_user() {
    log_step 2 "创建Nginx用户"
    create_user "$NGINX_USER"
}

# 函数：下载Nginx源码
download_nginx() {
    log_step 3 "下载Nginx源码"
    
    mkdir -p "$TEMP_DIR"
    cd "$TEMP_DIR"
    
    if [[ -f "nginx-${NGINX_VERSION}.tar.gz" ]]; then
        log_info "源码包已存在，跳过下载"
    else
        download_file "$NGINX_URL" "nginx-${NGINX_VERSION}.tar.gz"
    fi
    
    log_info "解压源码包"
    tar -zxf "nginx-${NGINX_VERSION}.tar.gz"
    cd "nginx-${NGINX_VERSION}"
}

# 函数：配置编译参数
configure_nginx() {
    log_step 4 "配置Nginx编译参数"
    
    ./configure \
        --prefix=$NGINX_PREFIX \
        --sbin-path=$NGINX_SBIN \
        --modules-path=/usr/lib64/nginx/modules \
        --conf-path=$NGINX_PREFIX/nginx.conf \
        --error-log-path=$NGINX_LOG_DIR/error.log \
        --http-log-path=$NGINX_LOG_DIR/access.log \
        --pid-path=$NGINX_PID \
        --lock-path=/var/run/nginx.lock \
        --http-client-body-temp-path=$NGINX_CACHE_DIR/client_temp \
        --http-proxy-temp-path=$NGINX_CACHE_DIR/proxy_temp \
        --http-fastcgi-temp-path=$NGINX_CACHE_DIR/fastcgi_temp \
        --http-uwsgi-temp-path=$NGINX_CACHE_DIR/uwsgi_temp \
        --http-scgi-temp-path=$NGINX_CACHE_DIR/scgi_temp \
        --user=$NGINX_USER \
        --group=$NGINX_GROUP \
        --with-compat \
        --with-file-aio \
        --with-threads \
        --with-http_addition_module \
        --with-http_auth_request_module \
        --with-http_dav_module \
        --with-http_flv_module \
        --with-http_gunzip_module \
        --with-http_gzip_static_module \
        --with-http_mp4_module \
        --with-http_random_index_module \
        --with-http_realip_module \
        --with-http_secure_link_module \
        --with-http_slice_module \
        --with-http_ssl_module \
        --with-http_stub_status_module \
        --with-http_sub_module \
        --with-http_v2_module \
        --with-mail \
        --with-mail_ssl_module \
        --with-stream \
        --with-stream_realip_module \
        --with-stream_ssl_module \
        --with-stream_ssl_preread_module \
        2>&1 | tee -a "$LOG_FILE"
    
    if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
        log_error_exit "Nginx配置失败"
    fi
    
    log_success "Nginx配置完成"
}

# 函数：编译安装Nginx
compile_nginx() {
    log_step 5 "编译安装Nginx"
    
    # 获取CPU核心数
    local cpu_cores=$(nproc)
    log_info "使用 $cpu_cores 个CPU核心进行编译"
    
    # 编译
    log_info "开始编译..."
    make -j"$cpu_cores" 2>&1 | tee -a "$LOG_FILE"
    if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
        log_error_exit "Nginx编译失败"
    fi
    
    # 安装
    log_info "开始安装..."
    make install 2>&1 | tee -a "$LOG_FILE"
    if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
        log_error_exit "Nginx安装失败"
    fi
    
    log_success "Nginx编译安装完成"
}

# 函数：创建必要的目录
create_directories() {
    log_step 6 "创建必要的目录"
    
    # 创建日志目录
    mkdir -p "$NGINX_LOG_DIR"
    chown -R $NGINX_USER:$NGINX_GROUP "$NGINX_LOG_DIR"
    
    # 创建缓存目录
    mkdir -p "$NGINX_CACHE_DIR"/{client_temp,proxy_temp,fastcgi_temp,uwsgi_temp,scgi_temp}
    chown -R $NGINX_USER:$NGINX_GROUP "$NGINX_CACHE_DIR"
    
    # 创建配置目录
    mkdir -p "$NGINX_PREFIX/conf.d"
    
    # 创建FastCGI缓存目录
    mkdir -p /var/cache/nginx/fastcgi_cache
    chown -R $NGINX_USER:$NGINX_GROUP /var/cache/nginx/fastcgi_cache
    
    log_success "目录创建完成"
}

# 函数：创建systemd服务文件
create_systemd_service() {
    log_step 7 "创建systemd服务文件"
    
    cat > /etc/systemd/system/nginx.service << 'EOF'
[Unit]
Description=The nginx HTTP and reverse proxy server
After=network.target remote-fs.target nss-lookup.target

[Service]
Type=forking
PIDFile=/var/run/nginx.pid
ExecStartPre=/usr/sbin/nginx -t
ExecStart=/usr/sbin/nginx
ExecReload=/bin/kill -s HUP $MAINPID
ExecStop=/bin/kill -s QUIT $MAINPID
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF

    # 重新加载systemd
    systemctl daemon-reload
    
    log_success "systemd服务文件创建完成"
}

# 函数：配置Nginx
configure_nginx_files() {
    log_step 8 "配置Nginx"
    
    # 备份原始配置
    backup_file "$NGINX_PREFIX/nginx.conf"
    
    # 复制配置文件
    cp "$SCRIPT_DIR/../configs/nginx.conf" "$NGINX_PREFIX/nginx.conf"
    
    # 创建FastCGI参数文件
    cat > "$NGINX_PREFIX/fastcgi_params" << 'EOF'
fastcgi_param  QUERY_STRING       $query_string;
fastcgi_param  REQUEST_METHOD     $request_method;
fastcgi_param  CONTENT_TYPE       $content_type;
fastcgi_param  CONTENT_LENGTH     $content_length;

fastcgi_param  SCRIPT_NAME        $fastcgi_script_name;
fastcgi_param  REQUEST_URI        $request_uri;
fastcgi_param  DOCUMENT_URI       $document_uri;
fastcgi_param  DOCUMENT_ROOT      $document_root;
fastcgi_param  SERVER_PROTOCOL    $server_protocol;
fastcgi_param  REQUEST_SCHEME     $scheme;
fastcgi_param  HTTPS              $https if_not_empty;

fastcgi_param  GATEWAY_INTERFACE  CGI/1.1;
fastcgi_param  SERVER_SOFTWARE    nginx/$nginx_version;

fastcgi_param  REMOTE_ADDR        $remote_addr;
fastcgi_param  REMOTE_PORT        $remote_port;
fastcgi_param  SERVER_ADDR        $server_addr;
fastcgi_param  SERVER_PORT        $server_port;
fastcgi_param  SERVER_NAME        $server_name;

# PHP only, required if PHP was built with --enable-force-cgi-redirect
fastcgi_param  REDIRECT_STATUS    200;
EOF

    log_success "Nginx配置完成"
}

# 函数：测试Nginx配置
test_nginx() {
    log_step 9 "测试Nginx配置"
    
    if $NGINX_SBIN -t; then
        log_success "Nginx配置测试通过"
    else
        log_error_exit "Nginx配置测试失败"
    fi
}

# 函数：配置防火墙
configure_firewall() {
    log_step 10 "配置防火墙"
    
    if systemctl is-active --quiet firewalld; then
        configure_firewall_port 80 tcp
        configure_firewall_port 443 tcp
    fi
}

# 函数：清理临时文件
cleanup() {
    log_info "清理临时文件"
    cleanup_temp_files "$TEMP_DIR"
}

# 主函数
main() {
    log_script_start "Nginx安装脚本"
    
    # 检查系统
    check_root || exit 1
    check_os || exit 1
    
    # 显示系统信息
    get_system_info
    
    # 执行安装步骤
    install_dependencies
    create_nginx_user
    download_nginx
    configure_nginx
    compile_nginx
    create_directories
    create_systemd_service
    configure_nginx_files
    test_nginx
    configure_firewall
    
    # 清理
    cleanup
    
    # 完成
    log_separator
    log_success "Nginx ${NGINX_VERSION} 安装完成！"
    log_info "Nginx配置文件: $NGINX_PREFIX/nginx.conf"
    log_info "Nginx可执行文件: $NGINX_SBIN"
    log_info "启动Nginx: systemctl start nginx"
    log_info "设置开机自启: systemctl enable nginx"
    log_separator
    
    log_script_end "Nginx安装脚本" 0
}

# 执行主函数
main "$@"