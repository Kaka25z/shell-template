#!/bin/bash

# 设置错误处理
set -e
set -o pipefail

# 脚本目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 日志文件
LOG_FILE="/var/log/php7_install.log"
exec > >(tee -a "$LOG_FILE") 2>&1

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 日志函数
log_info() {
    echo -e "${GREEN}[INFO]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# 清理函数
cleanup() {
    log_info "清理临时文件..."
    rm -rf /tmp/php-7.4.33.tar.gz /tmp/php-7.4.33 /tmp/redis-6.0.0.tgz /tmp/redis-6.0.0 2>/dev/null || true
}

# 注册清理函数
trap cleanup EXIT

# 检查是否为root用户
if [[ $EUID -ne 0 ]]; then
   log_error "此脚本必须以root用户运行"
   exit 1
fi

log_info "开始安装PHP 7.4.33..."

# 安装依赖包
log_info "安装开发工具和依赖包..."
yum groupinstall "Development Tools" -y || {
    log_error "安装开发工具失败"
    exit 1
}

yum install ImageMagick-devel -y || {
    log_warn "ImageMagick-devel安装失败，继续安装其他依赖"
}

yum install -y \
    libxml2-devel \
    sqlite-devel \
    openssl-devel \
    curl-devel \
    libpng-devel \
    libjpeg-devel \
    freetype-devel \
    oniguruma-devel \
    libicu-devel \
    bzip2-devel \
    libzip-devel \
    gcc-c++ \
    cyrus-sasl-devel \
    autoconf \
    freetype-devel \
    libmcrypt-devel \
    make \
    wget \
    unzip || {
    log_error "依赖包安装失败"
    exit 1
}

# 下载并编译PHP 7.4
log_info "下载PHP 7.4.33源码..."
cd /tmp

if [[ ! -f php-7.4.33.tar.gz ]]; then
    wget https://www.php.net/distributions/php-7.4.33.tar.gz || {
        log_error "PHP源码下载失败"
        exit 1
    }
fi

log_info "解压PHP源码..."
tar -zxvf php-7.4.33.tar.gz || {
    log_error "PHP源码解压失败"
    exit 1
}

cd php-7.4.33

log_info "配置PHP编译选项..."
./configure \
        --prefix=/usr/local/php \
        --with-config-file-path=/usr/local/php/etc \
        --with-config-file-scan-dir=/usr/local/php/etc/php.d \
        --disable-ipv6 \
        --enable-bcmath \
        --enable-calendar \
        --enable-exif \
        --enable-fpm \
        --with-fpm-user=www \
        --with-fpm-group=www \
        --enable-ftp \
        --enable-gd-jis-conv \
        --enable-gd-native-ttf \
        --enable-inline-optimization \
        --enable-mbregex \
        --enable-mbstring \
        --enable-mysqlnd \
        --enable-opcache \
        --enable-pcntl \
        --enable-shmop \
        --enable-soap \
        --enable-sockets \
        --enable-static \
        --enable-sysvsem \
        --enable-wddx \
        --enable-xml \
        --with-curl \
        --with-gd \
        --with-jpeg-dir \
        --with-freetype-dir \
        --with-xpm-dir \
        --with-png-dir \
        --with-gettext \
        --with-iconv \
        --with-libxml-dir \
        --with-mcrypt \
        --with-mhash \
        --with-mysqli \
        --with-pdo-mysql \
        --with-pear \
        --with-openssl \
        --with-xmlrpc \
        --with-zlib \
        --disable-debug \
        --disable-phpdbg || {
    log_error "PHP配置失败"
    exit 1
}

log_info "编译PHP (使用 $(nproc) 个CPU核心)..."
make -j $(nproc) || {
    log_error "PHP编译失败"
    exit 1
}

log_info "安装PHP..."
make install || {
    log_error "PHP安装失败"
    exit 1
}

# 复制配置文件
log_info "配置PHP..."
mkdir -p /usr/local/php/etc/php.d

if [[ -f "$SCRIPT_DIR/php.ini" ]]; then
    cp "$SCRIPT_DIR/php.ini" /usr/local/php/etc/php.ini
    log_info "使用 $SCRIPT_DIR/php.ini 作为配置文件"
else
    log_warn "未找到 $SCRIPT_DIR/php.ini，使用默认配置"
    cp php.ini-production /usr/local/php/etc/php.ini
fi

if [[ -f "$SCRIPT_DIR/php-fpm.conf" ]]; then
    cp "$SCRIPT_DIR/php-fpm.conf" /usr/local/php/etc/php-fpm.conf
    log_info "使用 $SCRIPT_DIR/php-fpm.conf 作为配置文件"
else
    log_warn "未找到 $SCRIPT_DIR/php-fpm.conf，使用默认配置"
    cp /usr/local/php/etc/php-fpm.conf.default /usr/local/php/etc/php-fpm.conf
fi

# 创建systemd服务文件
log_info "创建PHP-FPM systemd服务..."
cat > /etc/systemd/system/php-fpm.service << EOF
[Unit]
Description=PHP FastCGI Process Manager
After=syslog.target network.target

[Service]
Type=simple
PIDFile=/run/php-fpm.pid
ExecStart=/usr/local/php/sbin/php-fpm --nodaemonize --fpm-config /usr/local/php/etc/php-fpm.conf
ExecReload=/bin/kill -USR2 \$MAINPID

[Install]
WantedBy=multi-user.target
EOF

# 创建用户和目录
log_info "创建www用户和相关目录..."
if ! id -u www > /dev/null 2>&1; then
    useradd -r -s /sbin/nologin -M www
fi
mkdir -p /home/wwwlogs

# 启动服务
log_info "启动PHP-FPM服务..."
systemctl daemon-reload
systemctl enable php-fpm
systemctl start php-fpm || {
    log_error "PHP-FPM启动失败"
    exit 1
}

# 设置环境变量
log_info "设置环境变量..."
echo 'export PATH=/usr/local/php/bin:/usr/local/php/sbin:$PATH' | tee /etc/profile.d/php.sh
source /etc/profile.d/php.sh

# 安装Redis扩展
log_info "安装Redis扩展..."
cd /tmp

if [[ ! -f redis-6.0.0.tgz ]]; then
    wget https://pecl.php.net/get/redis-6.0.0.tgz || {
        log_error "Redis扩展下载失败"
        exit 1
    }
fi

tar -zxvf redis-6.0.0.tgz || {
    log_error "Redis扩展解压失败"
    exit 1
}

cd redis-6.0.0

/usr/local/php/bin/phpize || {
    log_error "phpize执行失败"
    exit 1
}

./configure --with-php-config=/usr/local/php/bin/php-config || {
    log_error "Redis扩展配置失败"
    exit 1
}

make -j $(nproc) && make install || {
    log_error "Redis扩展编译安装失败"
    exit 1
}

# 添加Redis扩展到php.ini
log_info "配置Redis扩展..."
if ! grep -q "extension=redis.so" /usr/local/php/etc/php.ini; then
    echo "extension=redis.so" >> /usr/local/php/etc/php.ini
fi

# 重启PHP-FPM
log_info "重启PHP-FPM服务..."
systemctl restart php-fpm || {
    log_error "PHP-FPM重启失败"
    exit 1
}

# 验证安装
log_info "验证PHP安装..."
PHP_VERSION=$(/usr/local/php/bin/php -v | head -n 1)
log_info "PHP版本: $PHP_VERSION"

if /usr/local/php/bin/php -m | grep -q redis; then
    log_info "Redis扩展安装成功"
else
    log_warn "Redis扩展可能未正确安装"
fi

# 显示服务状态
log_info "PHP-FPM服务状态:"
systemctl status php-fpm --no-pager

log_info "PHP 7.4.33 安装完成！"
log_info "配置文件位置: /usr/local/php/etc/"
log_info "日志文件位置: $LOG_FILE"