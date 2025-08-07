#!/bin/bash

set -euo pipefail

# 配置变量
MYSQL_VERSION="5.7.44"
MYSQL_URL="https://downloads.mysql.com/archives/get/p/23/file/mysql-${MYSQL_VERSION}.tar.gz"
PREFIX="/usr/local/mysql"
DATADIR="/data/mysql"
PASSWORD="Aa123456="
WORK_DIR="/tmp/mysql_install"

# 统一日志函数
log() {
    echo -e "\033[0;34m[$(date +'%Y-%m-%d %H:%M:%S')] $*\033[0m"
}

# 环境检查
check_env() {
    [[ $EUID -ne 0 ]] && { log "请使用root用户运行"; exit 1; }
    [[ ! -f /etc/redhat-release ]] && { log "仅支持CentOS/RHEL系统"; exit 1; }
    
    if command -v mysql &>/dev/null || [[ -d "$PREFIX" ]]; then
        read -p "检测到已安装MySQL，是否继续？(y/n): " -n 1 -r
        echo
        [[ ! $REPLY =~ ^[Yy]$ ]] && exit 0
    fi
}

# 安装依赖
install_deps() {
    log "安装依赖包..."
    yum install -y gcc gcc-c++ cmake make bison ncurses-devel openssl-devel \
        libaio-devel perl perl-Data-Dumper numactl-devel wget tar
}

# 准备环境
prepare_env() {
    log "创建用户和目录..."
    
    # 创建用户
    id mysql &>/dev/null || useradd -r -s /sbin/nologin mysql
    
    # 创建目录
    for dir in "$DATADIR" /var/log/mysql /var/run/mysqld "$WORK_DIR"; do
        mkdir -p "$dir"
        chown mysql:mysql "$dir"
    done
}

# 下载编译
build_mysql() {
    log "下载MySQL源码..."
    cd "$WORK_DIR"
    
    [[ ! -f "mysql-${MYSQL_VERSION}.tar.gz" ]] && \
        wget "$MYSQL_URL" -O "mysql-${MYSQL_VERSION}.tar.gz"
    
    log "解压并编译..."
    tar -zxf "mysql-${MYSQL_VERSION}.tar.gz"
    cd "mysql-${MYSQL_VERSION}"
    
    cmake . \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DMYSQL_DATADIR="$DATADIR" \
        -DDOWNLOAD_BOOST=1 \
        -DWITH_BOOST="$WORK_DIR" \
        -DWITH_SSL=system \
        -DDEFAULT_CHARSET=utf8mb4 \
        -DDEFAULT_COLLATION=utf8mb4_general_ci \
        -DENABLED_LOCAL_INFILE=1
    
    make -j$(nproc) && make install
}

# 配置MySQL
configure_mysql() {
    log "配置MySQL..."
    
    # 环境变量
    grep -q "$PREFIX/bin" /etc/profile || echo "export PATH=$PREFIX/bin:\$PATH" >> /etc/profile
    echo "$PREFIX/lib" > /etc/ld.so.conf.d/mysql.conf && ldconfig
    
    # 配置文件
    local mem_mb=$(free -m | awk '/^Mem:/{print $2}')
    local buffer_size=$((mem_mb * 60 / 100))M
    
    cat > /etc/my.cnf << EOF
[client]
socket = /tmp/mysql.sock

[mysqld]
user = mysql
basedir = $PREFIX
datadir = $DATADIR
socket = /tmp/mysql.sock
port = 3306
pid-file = /var/run/mysqld/mysqld.pid

character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
skip-name-resolve

max_connections = 1000
max_allowed_packet = 128M

log-error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2

server-id = 1
log-bin = mysql-bin
binlog_format = ROW
expire_logs_days = 7

innodb_buffer_pool_size = $buffer_size
innodb_log_file_size = 256M
innodb_flush_log_at_trx_commit = 1
innodb_file_per_table = 1
EOF
    
    chmod 644 /etc/my.cnf
}

# 创建服务
create_service() {
    log "创建systemd服务..."
    
    cat > /etc/systemd/system/mysqld.service << 'EOF'
[Unit]
Description=MySQL Server
After=network.target

[Service]
Type=simple
User=mysql
Group=mysql
ExecStartPre=/bin/mkdir -p /var/run/mysqld
ExecStartPre=/bin/chown mysql:mysql /var/run/mysqld
ExecStart=/usr/local/mysql/bin/mysqld --defaults-file=/etc/my.cnf
Restart=on-failure
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable mysqld
}

# 初始化数据库
init_database() {
    log "初始化数据库..."
    
    rm -rf "$DATADIR"/*
    "$PREFIX/bin/mysqld" --defaults-file=/etc/my.cnf --initialize-insecure --user=mysql
    
    systemctl start mysqld
    
    # 等待启动
    for i in {1..30}; do
        "$PREFIX/bin/mysqladmin" -uroot ping &>/dev/null && break
        sleep 1
    done
    
    # 设置密码
    "$PREFIX/bin/mysql" -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$PASSWORD';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
EOF
    
    # 保存密码
    cat > /root/.my.cnf << EOF
[client]
user=root
password=$PASSWORD
EOF
    chmod 600 /root/.my.cnf
}

# 主函数
main() {
    log "开始安装MySQL 5.7..."
    
    check_env
    install_deps
    prepare_env
    build_mysql
    configure_mysql
    create_service
    init_database
    
    # 清理
    rm -rf "$WORK_DIR"
    
    # 显示信息
    cat << EOF

========================================
MySQL 5.7 安装完成！
========================================
安装路径: $PREFIX
数据目录: $DATADIR
配置文件: /etc/my.cnf
root密码: $PASSWORD
========================================
常用命令:
  systemctl start/stop/restart/status mysqld
  mysql -uroot -p
========================================
EOF
    
    log "安装完成！"
}

# 执行安装
main "$@"