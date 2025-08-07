#!/bin/bash

set -e

# 颜色和日志函数
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 配置变量
MYSQL_HOST="10.0.0.20"  # MySQL服务器IP地址 - 请根据实际情况修改
MYSQL_ROOT_PASSWORD="Aa123456="
MAVEN_VERSION="3.9.11"
NGINX_VERSION="1.28.0"
PROJECT_DIR="/root/RuoYi-Vue"
JAVA_HOME="/usr/local/java"
MAVEN_HOME="/usr/local/maven"
NGINX_PREFIX="/usr/local/nginx"
NGINX_SBIN="/usr/local/nginx/sbin/nginx"
NGINX_USER="nginx"
NGINX_GROUP="nginx"

# 通用重试安装函数
install_with_retry() {
    local package="$1" repo_option="$2" max_retries=3 retry_count=0
    
    while [ $retry_count -lt $max_retries ]; do
        retry_count=$((retry_count + 1))
        log_info "尝试安装 $package (第 $retry_count 次尝试)..."
        
        if yum install -y $repo_option "$package"; then
            log_info "$package 安装成功"
            return 0
        elif [ $retry_count -lt $max_retries ]; then
            log_warn "$package 安装失败，等待5秒后重试..."
            sleep 5
        else
            log_error "$package 安装失败，已达到最大重试次数"
            return 1
        fi
    done
}

# 检查并启动服务
check_and_start_service() {
    local service="$1"
    if ! systemctl is-active "$service" &>/dev/null; then
        systemctl start "$service" && systemctl enable "$service"
        log_info "$service 服务已启动并设为开机自启"
    fi
}

# 检查软件是否已安装
is_installed() {
    command -v "$1" &>/dev/null
}

# 检查端口是否被占用
is_port_open() {
    ss -tlnp | grep ":$1 " >/dev/null 2>&1
}

# 检查是否为root用户
check_root() {
    [[ $EUID -eq 0 ]] || { log_error "此脚本需要root权限运行"; exit 1; }
}

# 关闭防火墙和SELinux
disable_firewall_selinux() {
    log_info "正在关闭防火墙和SELinux..."
    
    # 关闭防火墙
    if systemctl is-active firewalld &>/dev/null; then
        systemctl stop firewalld && systemctl disable firewalld
        log_info "防火墙已关闭"
    fi
    
    # 关闭SELinux
    if command -v setenforce &>/dev/null; then
        setenforce 0 2>/dev/null
        if [[ -f /etc/selinux/config ]]; then
            sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config
            log_info "SELinux已关闭"
        fi
    fi
}

# 配置yum源
configure_repos() {
    log_info "正在配置yum源..."
    
    # rm -rf /etc/yum.repos.d/*.repo

    # # 配置CentOS基础源
    # curl -o /etc/yum.repos.d/CentOS-Base.repo https://mirrors.aliyun.com/repo/Centos-7.repo
    
    # yum clean all && yum makecache

    # # 安装和配置EPEL源
    # install_with_retry "epel-release" || exit 1
    # curl -o /etc/yum.repos.d/epel.repo https://mirrors.aliyun.com/repo/epel-7.repo
    
    # 清理并重建缓存
    yum clean all && yum makecache
    log_info "yum源配置完成"
}

# 安装基础软件
install_basics() {
    log_info "正在安装基础工具..."
    local packages=("wget" "curl" "vim" "unzip" "net-tools" "fontconfig" "git")
    
    for package in "${packages[@]}"; do
        if ! is_installed "$package"; then
            install_with_retry "$package" || exit 1
        else
            log_warn "$package 已安装"
        fi
    done
    log_info "基础工具安装完成"
}

# 安装编译工具
install_build_tools() {
    log_info "正在安装编译工具..."
    yum groupinstall "Development Tools" -y
    local packages=("gcc" "gcc-c++" "make" "pcre-devel" "zlib-devel" "openssl-devel" "wget" "tar")
    
    for package in "${packages[@]}"; do
        if ! rpm -qa | grep -q "^$package"; then
            install_with_retry "$package" || exit 1
        else
            log_warn "$package 已安装"
        fi
    done
    log_info "编译工具安装完成"
}

# 安装JDK 17
install_jdk17() {
    log_info "正在安装JDK 17..."
    
    if is_installed java && java -version 2>&1 | grep -q "17\."; then
        log_warn "JDK 17已安装"; return 0
    fi
    
    cd /tmp
    wget -O jdk-17.tar.gz https://mirrors.huaweicloud.com/openjdk/17.0.2/openjdk-17.0.2_linux-x64_bin.tar.gz || {
        log_error "JDK下载失败"; exit 1
    }
    
    mkdir -p "$JAVA_HOME"
    tar -xzf jdk-17.tar.gz -C "$JAVA_HOME" --strip-components=1
    
    # 设置环境变量
    cat >> /etc/profile << EOF
export JAVA_HOME=$JAVA_HOME
export PATH=\$JAVA_HOME/bin:\$PATH
EOF
    
    source /etc/profile
    alternatives --install /usr/bin/java java "$JAVA_HOME/bin/java" 300
    alternatives --install /usr/bin/javac javac "$JAVA_HOME/bin/javac" 300
    
    log_info "JDK 17安装成功：$("$JAVA_HOME/bin/java" -version 2>&1 | head -n1)"
    rm -f /tmp/jdk-17.tar.gz
}

# 安装Maven
install_maven() {
    log_info "正在安装Maven..."
    
    if is_installed mvn; then
        log_warn "Maven已安装：$(mvn --version | head -n1)"; return 0
    fi
    
    cd /tmp
    wget "https://mirrors.aliyun.com/apache/maven/maven-3/$MAVEN_VERSION/binaries/apache-maven-$MAVEN_VERSION-bin.tar.gz" || {
        log_error "Maven下载失败"; exit 1
    }
    
    tar -xzf "apache-maven-$MAVEN_VERSION-bin.tar.gz" -C /usr/local
    mv "/usr/local/apache-maven-$MAVEN_VERSION" "$MAVEN_HOME"
    
    cat >> /etc/profile << EOF
export MAVEN_HOME=$MAVEN_HOME
export PATH=\$MAVEN_HOME/bin:\$JAVA_HOME/bin:\$PATH
EOF
    
    source /etc/profile
    ln -sf "$MAVEN_HOME/bin/mvn" /usr/bin/mvn
    
    log_info "Maven安装成功：$(mvn --version | head -n1)"
    rm -f "/tmp/apache-maven-$MAVEN_VERSION-bin.tar.gz"
}

# 克隆RuoYi项目
clone_ruoyi_project() {
    log_info "正在克隆项目..."
    
    if [[ -d "$PROJECT_DIR" ]]; then
        log_warn "RuoYi-Vue项目已存在，跳过克隆"; return 0
    fi
    
    cd /root
    git clone https://gitee.com/y_project/RuoYi-Vue.git || {
        log_error "项目克隆失败"; exit 1
    }
    log_info "项目克隆成功"
}

# 安装Redis
install_redis() {
    log_info "正在安装Redis..."
    
    if is_installed redis-server; then
        log_warn "Redis已安装：$(redis-server --version)"
        check_and_start_service redis
        return 0
    fi
    
    # 安装Remi仓库并配置阿里云镜像
    install_with_retry "https://rpms.remirepo.net/enterprise/remi-release-7.rpm" || exit 1
    
    # 配置Remi镜像源
    for repo_file in /etc/yum.repos.d/remi*.repo; do
        if [[ -f "$repo_file" ]]; then
            # 注释掉未注释的mirrorlist
            sed -i 's/^mirrorlist/#mirrorlist/g' "$repo_file"
            # 取消注释baseurl
            sed -i 's/^#baseurl/baseurl/g' "$repo_file"
            # 替换baseurl中的官方源为阿里云镜像
            sed -i 's|http://rpms.remirepo.net|https://mirrors.aliyun.com/remi|g' "$repo_file"
            log_info "已配置Remi镜像源: $(basename "$repo_file")"
        fi
    done
    
    install_with_retry "redis" "--enablerepo=remi" || exit 1
    
    # 配置Redis
    sed -i -e 's/^bind 127.0.0.1 -::1$/bind 0.0.0.0/' \
           -e 's/^protected-mode yes$/protected-mode no/' \
           -e 's/^daemonize no$/daemonize yes/' /etc/redis.conf
    
    check_and_start_service redis
    redis-cli ping && log_info "Redis安装并启动成功"
}

# 安装Nginx (源码编译)
install_nginx() {
    log_info "正在安装Nginx $NGINX_VERSION (源码编译)..."
    
    if [[ -f "$NGINX_SBIN" ]]; then
        log_warn "Nginx已安装：$($NGINX_SBIN -v 2>&1)"; return 0
    fi
    
    # 创建nginx用户和组
    if ! getent group "$NGINX_GROUP" >/dev/null; then
        groupadd "$NGINX_GROUP"
        log_info "创建nginx组"
    fi
    
    if ! getent passwd "$NGINX_USER" >/dev/null; then
        useradd -r -g "$NGINX_GROUP" -s /sbin/nologin -d "$NGINX_PREFIX/cache" -c "nginx user" "$NGINX_USER"
        log_info "创建nginx用户"
    fi
    
    cd /tmp
    
    # 下载nginx源码
    if [[ ! -f "nginx-$NGINX_VERSION.tar.gz" ]]; then
        wget "http://nginx.org/download/nginx-$NGINX_VERSION.tar.gz" || {
            log_error "Nginx源码下载失败"; exit 1
        }
    fi
    
    # 解压并进入目录
    tar -xzf "nginx-$NGINX_VERSION.tar.gz"
    cd "nginx-$NGINX_VERSION"
    
    # 配置编译选项
    ./configure \
        --prefix="$NGINX_PREFIX" \
        --sbin-path="$NGINX_SBIN" \
        --user="$NGINX_USER" \
        --group="$NGINX_GROUP" \
        --with-http_ssl_module \
        --with-http_v2_module \
        --with-http_realip_module \
        --with-http_geoip_module \
        --with-http_flv_module \
        --with-http_mp4_module \
        --with-http_gunzip_module \
        --with-http_gzip_static_module \
        --with-http_stub_status_module \
        --with-stream \
        --with-pcre || {
        log_error "Nginx配置失败"; exit 1
    }
    
    # 编译和安装
    make && make install || {
        log_error "Nginx编译安装失败"; exit 1
    }
    
    # 创建systemd服务文件
    cat > "/etc/systemd/system/nginx.service" << EOF
[Unit]
Description=nginx - high performance web server
Documentation=http://nginx.org/en/docs/
After=network-online.target remote-fs.target nss-lookup.target
Wants=network-online.target

[Service]
Type=forking
PIDFile=$NGINX_PREFIX/logs/nginx.pid
ExecStart=$NGINX_SBIN
ExecReload=/bin/kill -s HUP \$MAINPID
ExecStop=/bin/kill -s TERM \$MAINPID

[Install]
WantedBy=multi-user.target
EOF
    
    # 创建nginx配置目录
    mkdir -p "$NGINX_PREFIX/conf.d"
    
    # 配置nginx.conf
    cat > "$NGINX_PREFIX/conf/nginx.conf" << 'EOF'
user nginx;
worker_processes auto;

worker_rlimit_nofile 204800;

events {
    use epoll;
    worker_connections 204800;
    multi_accept on;
}

http {
    include mime.types;
    default_type application/octet-stream;
    server_names_hash_bucket_size 128;
    client_header_buffer_size 32k;
    large_client_header_buffers 4 32k;
    client_max_body_size 1024m;
    sendfile on;
    tcp_nopush on;
    keepalive_timeout 60;
    server_tokens off;
    tcp_nodelay on;
    
    fastcgi_connect_timeout 60;
    fastcgi_send_timeout 60;
    fastcgi_read_timeout 60;
    fastcgi_buffer_size 256k;
    fastcgi_buffers 8 128k;
    fastcgi_busy_buffers_size 256k;
    fastcgi_temp_file_write_size 256k;

    #Gzip Compression
    gzip on;
    gzip_buffers 16 8k;
    gzip_comp_level 6;
    gzip_http_version 1.1;
    gzip_min_length 256;
    gzip_proxied any;
    gzip_vary on;
    gzip_types
        text/xml application/xml application/atom+xml application/rss+xml application/xhtml+xml image/svg+xml
        text/javascript application/javascript application/x-javascript
        text/x-json application/json application/x-web-app-manifest+json
        text/css text/plain text/x-component
        font/opentype application/x-font-ttf application/vnd.ms-fontobject
        image/x-icon;
    gzip_disable "MSIE [1-6]\.(?!.*SV1)";

    #If you have a lot of static files to serve through Nginx then caching of the files' metadata (not the actual files' contents) can save some latency.
    open_file_cache max=1000 inactive=20s;
    open_file_cache_valid 30s;
    open_file_cache_min_uses 2;
    open_file_cache_errors on;

    log_format weblog '[$time_local] "$http_x_forwarded_for" "$http_user_agent"'
                      '--$remote_addr $remote_user'
                      '"$request" $status $body_bytes_sent "$http_referer" ';

    server {
        listen 80;
        server_name _;
        charset utf-8;
        
        location / {
            root $NGINX_PREFIX/html;
            try_files $uri $uri/ /index.html;
            index index.html index.htm;
        }
        
        location /prod-api/ {
            proxy_set_header Host $http_host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header REMOTE-HOST $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_pass http://localhost:8080/;
        }
        
        error_page 500 502 503 504 /50x.html;
        location = /50x.html { 
            root $NGINX_PREFIX/html; 
        }
    }

    include $NGINX_PREFIX/conf.d/*.conf;
}
EOF
    
    # 启用并启动nginx
    systemctl daemon-reload
    systemctl enable nginx
    
    log_info "Nginx $NGINX_VERSION 源码编译安装成功：$($NGINX_SBIN -v 2>&1)"
    
    # 清理临时文件
    cd /tmp
    rm -rf "nginx-$NGINX_VERSION" "nginx-$NGINX_VERSION.tar.gz"
}

# 配置MySQL连接
configure_mysql_connection() {
    log_info "正在配置MySQL连接..."
    
    local config_file="$PROJECT_DIR/ruoyi-admin/src/main/resources/application-druid.yml"
    if [[ -f "$config_file" ]]; then
        # 修改MySQL连接地址
        sed -i "s/url: jdbc:mysql:\/\/localhost:3306/url: jdbc:mysql:\/\/$MYSQL_HOST:3306/g" "$config_file"
        sed -i "s/password: password/password: $MYSQL_ROOT_PASSWORD/g" "$config_file"
        log_info "MySQL连接已配置为：$MYSQL_HOST:3306"
    else
        log_error "未找到数据库配置文件：$config_file"
        exit 1
    fi
}

# 编译和启动后端
setup_backend() {
    log_info "正在设置后端..."
    
    cd "$PROJECT_DIR"
    
    # 编译项目
    mvn clean install -Dmaven.test.skip=true || { log_error "项目编译失败"; exit 1; }
    
    # 打包admin模块
    cd "$PROJECT_DIR/ruoyi-admin"
    mvn package -Dmaven.test.skip=true || { log_error "项目打包失败"; exit 1; }
    
    # 复制jar包并启动
    local jar_file="$PROJECT_DIR/ruoyi-admin/target/ruoyi-admin.jar"
    [[ -f "$jar_file" ]] && cp "$jar_file" /root/ || { log_error "jar包未找到"; exit 1; }
    
    # 检查是否已在运行
    if ps aux | grep -v grep | grep "ruoyi-admin.jar" >/dev/null; then
        log_warn "后端项目已在运行"; return 0
    fi
    
    cd /root
    nohup java -jar ruoyi-admin.jar >ruoyi.log 2>&1 &
    
    # 等待启动
    for i in {1..30}; do
        if is_port_open 8080; then
            log_info "✓ 后端启动成功，端口：8080"
            return 0
        fi
        log_info "等待后端启动... ($i/30)"
        sleep 2
    done
    
    log_error "后端启动失败或超时"
    [[ -f /root/ruoyi.log ]] && tail -n 20 /root/ruoyi.log
    exit 1
}

# 安装Node.js和前端工具
install_frontend_tools() {
    log_info "正在安装前端工具..."
    
    # 安装Node.js和npm
    if ! is_installed node || ! is_installed npm; then
        yum clean all && yum makecache
        install_with_retry "nodejs" || exit 1
        install_with_retry "npm" || exit 1
        log_info "Node.js: $(node --version), npm: $(npm --version)"
    else
        log_warn "Node.js和npm已安装"
    fi
}

# 构建和部署前端
setup_frontend() {
    log_info "正在设置前端..."
    
    local frontend_dir="$PROJECT_DIR/ruoyi-ui"
    [[ ! -d "$frontend_dir" ]] && { log_error "未找到前端目录"; exit 1; }
    
    cd "$frontend_dir"
    
    # 配置npm并安装依赖
    npm cache clean --force
    npm config set registry https://registry.npmmirror.com
    log_info "npm镜像源：$(npm config get registry)"
    
    npm install || { log_error "前端依赖安装失败"; exit 1; }
    
    # 打包前端
    npm run build:prod || { log_error "前端打包失败"; exit 1; }
    [[ ! -d "dist" ]] && { log_error "未找到打包输出目录"; exit 1; }
    
    # 部署到Nginx
    local nginx_dir="$NGINX_PREFIX/html"
    rm -rf "$nginx_dir"/*
    cp -r dist/* "$nginx_dir"/
    chown -R "$NGINX_USER:$NGINX_GROUP" "$nginx_dir"
    chmod -R 755 "$nginx_dir"
    
    # 启动nginx
    check_and_start_service nginx
    
    # 验证部署
    if is_port_open 80 && [[ -f "$nginx_dir/index.html" ]]; then
        log_info "✓ 前端部署成功，端口：80"
    else
        log_error "前端部署验证失败"
        exit 1
    fi
}

# 显示安装结果
show_result() {
    log_info "=================================="
    log_info "项目部署完成！已安装的软件："
    log_info "=================================="
    
    local components=("git:Git" "java:Java" "mvn:Maven" "redis-server:Redis" "node:Node.js" "npm:npm")
    
    for component in "${components[@]}"; do
        local cmd="${component%:*}" name="${component#*:}"
        if is_installed "$cmd"; then
            case "$cmd" in
                git) echo "✓ $name: $(git --version)" ;;
                java) echo "✓ $name: $(java -version 2>&1 | head -n1)" ;;
                mvn) echo "✓ $name: $(mvn --version | head -n1)" ;;
                redis-server) echo "✓ $name: $(redis-server --version | head -n1)" ;;
                node) echo "✓ $name: $(node --version)" ;;
                npm) echo "✓ $name: $(npm --version)" ;;
            esac
        fi
    done
    
    # 检查nginx
    if [[ -f "$NGINX_SBIN" ]]; then
        echo "✓ Nginx: $($NGINX_SBIN -v 2>&1)"
    fi
    
    # 检查服务状态
    redis-cli ping &>/dev/null && echo "✓ Redis服务运行正常"
    is_port_open 8080 && echo "✓ RuoYi后端正在运行，端口：8080"
    is_port_open 80 && echo "✓ Nginx和前端正在运行，端口：80"
    
    log_info "MySQL连接地址：$MYSQL_HOST:3306"
    log_info "脚本执行完成！"
}

# 主函数
main() {
    log_info "开始集群部署..."
    
    check_root
    disable_firewall_selinux
    configure_repos
    install_basics
    install_build_tools
    install_jdk17
    install_maven
    clone_ruoyi_project
    configure_mysql_connection
    install_redis
    install_nginx
    setup_backend
    install_frontend_tools
    setup_frontend
    show_result
}

# 执行主函数
main "$@"