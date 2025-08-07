#!/bin/bash

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 全局变量
MYSQL_VERSION="5.7.44"
MYSQL_DOWNLOAD_URL="https://downloads.mysql.com/archives/get/p/23/file/mysql-${MYSQL_VERSION}.tar.gz"
MYSQL_PREFIX="/usr/local/mysql"
MYSQL_DATADIR="/data/mysql"
MYSQL_USER="mysql"
MYSQL_GROUP="mysql"
MYSQL_PASSWORD="Aa123456="
LOG_FILE="/tmp/mysql_install_$(date +%Y%m%d_%H%M%S).log"

# 函数：打印带颜色的消息
print_message() {
    local color=$1
    local message=$2
    echo -e "${color}[$(date +'%Y-%m-%d %H:%M:%S')] ${message}${NC}"
}

# 函数：打印信息
info() {
    print_message "$BLUE" "$1"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] INFO: $1" >> "$LOG_FILE"
}

# 函数：打印成功消息
success() {
    print_message "$GREEN" "$1"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] SUCCESS: $1" >> "$LOG_FILE"
}

# 函数：打印警告消息
warning() {
    print_message "$YELLOW" "$1"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] WARNING: $1" >> "$LOG_FILE"
}

# 函数：打印错误消息
error() {
    print_message "$RED" "$1"
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] ERROR: $1" >> "$LOG_FILE"
}

# 函数：检查命令执行结果
check_result() {
    if [ $? -eq 0 ]; then
        success "$1 成功"
    else
        error "$1 失败"
        exit 1
    fi
}

# 函数：检查系统环境
check_system() {
    info "开始检查系统环境..."
    
    # 检查是否为root用户
    if [ "$EUID" -ne 0 ]; then
        error "请使用root用户运行此脚本"
        exit 1
    fi
    
    # 检查操作系统
    if [ ! -f /etc/redhat-release ]; then
        error "此脚本仅支持CentOS/RHEL系统"
        exit 1
    fi
    
    # 检查CentOS版本
    local os_version=$(cat /etc/redhat-release | grep -oE '[0-9]+' | head -1)
    if [ "$os_version" != "7" ]; then
        warning "此脚本针对CentOS 7优化，当前版本为: $os_version"
    fi
    
    # 检查是否已安装MySQL
    if command -v mysql &> /dev/null || [ -d "$MYSQL_PREFIX" ]; then
        warning "检测到系统中可能已安装MySQL"
        read -p "是否继续安装？这可能会覆盖现有安装 (y/n): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            info "安装已取消"
            exit 0
        fi
    fi
    
    success "系统环境检查完成"
}

# 函数：安装依赖包
install_dependencies() {
    info "开始安装编译依赖包..."
    
    # 更新yum缓存
    yum makecache fast
    
    # 一次性安装所有编译工具和依赖库
    info "安装所有依赖包..."
    yum install -y \
        gcc \
        gcc-c++ \
        cmake \
        make \
        autoconf \
        automake \
        bison \
        libtool \
        ncurses-devel \
        openssl-devel \
        libaio-devel \
        perl \
        perl-Data-Dumper \
        perl-JSON \
        numactl-devel \
        wget \
        tar \
        gzip \
        bzip2
    
    check_result "安装依赖包"
    
    success "依赖包安装完成"
}

# 函数：创建MySQL用户和组
create_mysql_user() {
    info "创建MySQL用户和组..."
    
    # 创建组
    if ! getent group "$MYSQL_GROUP" > /dev/null; then
        groupadd "$MYSQL_GROUP"
        check_result "创建MySQL组"
    else
        info "MySQL组已存在"
    fi
    
    # 创建用户
    if ! getent passwd "$MYSQL_USER" > /dev/null; then
        useradd -r -g "$MYSQL_GROUP" -s /sbin/nologin "$MYSQL_USER"
        check_result "创建MySQL用户"
    else
        info "MySQL用户已存在"
    fi
    
    success "MySQL用户和组创建完成"
}

# 函数：创建必要的目录
create_directories() {
    info "创建必要的目录..."
    
    # 创建数据目录
    mkdir -p "$MYSQL_DATADIR"
    check_result "创建数据目录 $MYSQL_DATADIR"
    
    # 创建日志目录
    mkdir -p /var/log/mysql
    check_result "创建日志目录"
    
    # 创建PID文件目录
    mkdir -p /var/run/mysqld
    check_result "创建PID文件目录"
    
    # 创建临时目录
    mkdir -p /tmp/mysql_install
    
    # 设置权限
    chown -R "$MYSQL_USER:$MYSQL_GROUP" "$MYSQL_DATADIR"
    chown -R "$MYSQL_USER:$MYSQL_GROUP" /var/log/mysql
    chown -R "$MYSQL_USER:$MYSQL_GROUP" /var/run/mysqld
    
    success "目录创建完成"
}

# 函数：下载并解压MySQL源码
download_mysql() {
    info "下载MySQL源码..."
    
    cd /tmp/mysql_install
    
    if [ ! -f "mysql-${MYSQL_VERSION}.tar.gz" ]; then
        wget "$MYSQL_DOWNLOAD_URL" -O "mysql-${MYSQL_VERSION}.tar.gz"
        check_result "下载MySQL源码"
    else
        info "MySQL源码已下载，跳过下载"
    fi
    
    info "解压MySQL源码..."
    tar -zxf "mysql-${MYSQL_VERSION}.tar.gz"
    check_result "解压MySQL源码"
    
    success "MySQL源码准备完成"
}

# 函数：编译安装MySQL
compile_mysql() {
    info "开始编译MySQL，这可能需要较长时间..."
    
    cd "/tmp/mysql_install/mysql-${MYSQL_VERSION}"
    
    # 清理之前的编译文件
    if [ -f "CMakeCache.txt" ]; then
        rm -f CMakeCache.txt
    fi
    
    # 配置编译选项
    info "配置编译选项..."
    info "显示cmake配置过程..."
    cmake . \
        -DCMAKE_INSTALL_PREFIX="$MYSQL_PREFIX" \
        -DMYSQL_DATADIR="$MYSQL_DATADIR" \
        -DSYSCONFDIR=/etc \
        -DDOWNLOAD_BOOST=1 \
        -DWITH_BOOST=/tmp/mysql_install \
        -DWITH_SSL=system \
        -DWITH_INNOBASE_STORAGE_ENGINE=1 \
        -DWITH_PARTITION_STORAGE_ENGINE=1 \
        -DWITH_FEDERATED_STORAGE_ENGINE=1 \
        -DWITH_BLACKHOLE_STORAGE_ENGINE=1 \
        -DWITH_MYISAM_STORAGE_ENGINE=1 \
        -DENABLED_LOCAL_INFILE=1 \
        -DENABLE_DTRACE=0 \
        -DDEFAULT_CHARSET=utf8mb4 \
        -DDEFAULT_COLLATION=utf8mb4_general_ci \
        -DWITH_EMBEDDED_SERVER=1
    
    check_result "配置编译选项"
    
    # 获取CPU核心数
    local cpu_cores=$(nproc)
    info "使用 $cpu_cores 个CPU核心进行编译..."
    
    # 编译
    info "开始编译，显示编译过程..."
    make -j"$cpu_cores"
    check_result "编译MySQL"
    
    # 安装
    info "安装MySQL..."
    make install
    check_result "安装MySQL"
    
    success "MySQL编译安装完成"
}

# 函数：配置环境变量
configure_environment() {
    info "配置环境变量..."
    
    # 添加MySQL到PATH
    if ! grep -q "$MYSQL_PREFIX/bin" /etc/profile; then
        echo "export PATH=$MYSQL_PREFIX/bin:\$PATH" >> /etc/profile
    fi
    
    # 添加库文件路径
    echo "$MYSQL_PREFIX/lib" > /etc/ld.so.conf.d/mysql.conf
    ldconfig
    
    # 创建软链接
    ln -sf "$MYSQL_PREFIX/bin/mysql" /usr/bin/mysql
    ln -sf "$MYSQL_PREFIX/bin/mysqldump" /usr/bin/mysqldump
    ln -sf "$MYSQL_PREFIX/bin/mysqladmin" /usr/bin/mysqladmin
    
    success "环境变量配置完成"
}

# 函数：生成配置文件
generate_config() {
    info "生成MySQL配置文件..."
    
    # 获取系统内存（单位：MB）
    local total_mem=$(free -m | awk '/^Mem:/{print $2}')
    local innodb_buffer_pool_size=$((total_mem * 60 / 100))M
    
    cat > /etc/my.cnf << EOF
[client]
port = 3306
socket = /tmp/mysql.sock
default-character-set = utf8mb4

[mysql]
prompt="MySQL [\\d]> "
no-auto-rehash

[mysqld]
# 基本设置
user = mysql
basedir = $MYSQL_PREFIX
datadir = $MYSQL_DATADIR
port = 3306
socket = /tmp/mysql.sock
pid-file = /var/run/mysqld/mysqld.pid
character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
init_connect = 'SET NAMES utf8mb4'
skip-character-set-client-handshake
skip-name-resolve

# 日志设置
log-error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2
log_queries_not_using_indexes = 1

# 二进制日志
server-id = 1
log-bin = mysql-bin
binlog_format = ROW
expire_logs_days = 7
max_binlog_size = 512M
binlog_cache_size = 4M
sync_binlog = 1

# 其他设置
explicit_defaults_for_timestamp = 1
sql_mode = ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION

[mysqldump]
quick
max_allowed_packet = 128M

[mysqld_safe]
log-error = /var/log/mysql/error.log
nice = 0
EOF

    chown "$MYSQL_USER:$MYSQL_GROUP" /etc/my.cnf
    chmod 644 /etc/my.cnf
    
    success "配置文件生成完成"
}

# 函数：创建systemd服务文件
create_systemd_service() {
    info "创建systemd服务文件..."
    
    cat > /etc/systemd/system/mysqld.service << 'EOF'
[Unit]
Description=MySQL Server
Documentation=man:mysqld(8)
Documentation=http://dev.mysql.com/doc/refman/en/using-systemd.html
After=network.target
After=syslog.target

[Install]
WantedBy=multi-user.target

[Service]
User=mysql
Group=mysql
Type=simple
TimeoutStartSec=300
TimeoutStopSec=300
PermissionsStartOnly=true

# 启动前的准备
ExecStartPre=/bin/mkdir -p /var/run/mysqld
ExecStartPre=/bin/chown mysql:mysql /var/run/mysqld
ExecStartPre=/bin/chmod 755 /var/run/mysqld

# 启动命令 - 直接使用完整路径
ExecStart=/usr/local/mysql/bin/mysqld --defaults-file=/etc/my.cnf

# 停止命令
ExecStop=/usr/local/mysql/bin/mysqladmin shutdown

# 重启策略
Restart=on-failure
RestartPreventExitStatus=1

# 资源限制
LimitNOFILE=65535
LimitNPROC=65535

# 安全设置
PrivateTmp=false
EOF

    # 重载systemd配置
    systemctl daemon-reload
    
    # 设置开机自启
    systemctl enable mysqld.service
    
    success "systemd服务创建完成"
}

# 函数：初始化数据库
initialize_database() {
    info "初始化MySQL数据库..."
    
    # 清空数据目录
    if [ -d "$MYSQL_DATADIR" ] && [ "$(ls -A $MYSQL_DATADIR)" ]; then
        warning "数据目录不为空，清理中..."
        rm -rf "$MYSQL_DATADIR"/*
    fi
    
    # 初始化数据库
    "$MYSQL_PREFIX/bin/mysqld" --defaults-file=/etc/my.cnf --initialize-insecure --user=mysql >> "$LOG_FILE" 2>&1
    check_result "初始化数据库"
    
    # 启动MySQL服务
    info "启动MySQL服务..."
    systemctl start mysqld
    check_result "启动MySQL服务"
    
    # 等待MySQL启动完成
    info "等待MySQL服务启动..."
    local count=0
    while [ $count -lt 30 ]; do
        if "$MYSQL_PREFIX/bin/mysqladmin" -uroot ping &>/dev/null; then
            break
        fi
        sleep 1
        count=$((count + 1))
    done
    
    if [ $count -eq 30 ]; then
        error "MySQL服务启动超时"
        exit 1
    fi
    
    success "MySQL服务启动成功"
}

# 函数：设置root密码和安全配置
secure_installation() {
    info "设置root密码和安全配置..."
    
    # 设置root密码
    "$MYSQL_PREFIX/bin/mysql" -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$MYSQL_PASSWORD';
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
EOF
    
    check_result "设置root密码和安全配置"
    
    # 创建密码文件
    cat > /root/.my.cnf << EOF
[client]
user=root
password=$MYSQL_PASSWORD
EOF
    chmod 600 /root/.my.cnf
    
    success "安全配置完成"
}

# 函数：配置防火墙
configure_firewall() {
    info "配置防火墙..."
    
    # 检查firewalld是否运行
    if systemctl is-active --quiet firewalld; then
        firewall-cmd --permanent --add-service=mysql
        firewall-cmd --permanent --add-port=3306/tcp
        firewall-cmd --reload
        success "防火墙配置完成"
    else
        warning "firewalld未运行，跳过防火墙配置"
    fi
}

# 函数：显示安装信息
show_info() {
    echo
    echo "========================================"
    echo -e "${GREEN}MySQL 5.7 安装完成！${NC}"
    echo "========================================"
    echo "安装路径: $MYSQL_PREFIX"
    echo "数据目录: $MYSQL_DATADIR"
    echo "配置文件: /etc/my.cnf"
    echo "服务名称: mysqld"
    echo "root密码: $MYSQL_PASSWORD"
    echo "日志文件: $LOG_FILE"
    echo "========================================"
    echo "常用命令:"
    echo "  启动MySQL: systemctl start mysqld"
    echo "  停止MySQL: systemctl stop mysqld"
    echo "  重启MySQL: systemctl restart mysqld"
    echo "  查看状态: systemctl status mysqld"
    echo "  连接MySQL: mysql -uroot -p"
    echo "========================================"
}

# 函数：清理临时文件
cleanup() {
    info "清理临时文件..."
    rm -rf /tmp/mysql_install
    success "清理完成"
}

# 主函数
main() {
    echo "========================================"
    echo "MySQL 5.7 编译安装脚本"
    echo "========================================"
    echo
    
    # 创建日志文件
    touch "$LOG_FILE"
    info "安装日志: $LOG_FILE"
    
    # 执行安装步骤
    check_system
    install_dependencies
    create_mysql_user
    create_directories
    download_mysql
    compile_mysql
    configure_environment
    generate_config
    create_systemd_service
    initialize_database
    secure_installation
    configure_firewall
    cleanup
    
    # 显示安装信息
    show_info
    
    success "MySQL安装脚本执行完成！"
}

# 捕获错误
trap 'error "脚本执行出错，请查看日志文件: $LOG_FILE"' ERR

# 执行主函数
main
