#!/bin/bash

set -euo pipefail

# 配置变量
MYSQL_VERSION="5.7.44"
MYSQL_URL="https://downloads.mysql.com/archives/get/p/23/file/mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz"
MYSQL_HOME="/usr/local/mysql"
DATADIR="/data/mysql"
PASSWORD="Mysql@123456"

# 统一日志函数
log() {
    echo -e "\033[0;34m[$(date +'%Y-%m-%d %H:%M:%S')] $*\033[0m"
}

# 环境检查
check_env() {
    [[ $EUID -ne 0 ]] && { log "请使用root用户运行"; exit 1; }
    [[ ! -f /etc/redhat-release ]] && { log "仅支持CentOS/RHEL系统"; exit 1; }
    
    if [[ -d "$MYSQL_HOME" ]] || systemctl is-active --quiet mysqld 2>/dev/null; then
        read -p "检测到已安装MySQL，是否继续？(y/n): " -n 1 -r
        echo
        [[ ! $REPLY =~ ^[Yy]$ ]] && exit 0
    fi
}

# 准备环境
prepare_env() {
    log "准备安装环境..."
    
    # 安装依赖
    yum install -y libaio numactl-libs wget
    
    # 创建用户
    id mysql &>/dev/null || useradd -r -s /sbin/nologin mysql
    
    # 创建目录
    for dir in "$DATADIR" /var/log/mysql /var/run/mysqld; do
        mkdir -p "$dir" && chown mysql:mysql "$dir"
    done
}

# 安装MySQL
install_mysql() {
    log "下载并安装MySQL..."
    
    cd /tmp
    [[ ! -f "mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz" ]] && \
        wget "$MYSQL_URL" -O "mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz"
    
    cd /usr/local
    tar -zxf "/tmp/mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz"
    [[ -L mysql ]] && rm -f mysql
    ln -s "mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64" mysql
    chown -R mysql:mysql "$MYSQL_HOME"
    
    # 环境变量
    grep -q "$MYSQL_HOME/bin" /etc/profile || echo "export PATH=$MYSQL_HOME/bin:\$PATH" >> /etc/profile
    export PATH=$MYSQL_HOME/bin:$PATH
}

# 配置MySQL
configure_mysql() {
    log "配置MySQL..."
    
    # 计算内存
    local mem_mb=$(free -m | awk '/^Mem:/{print $2}')
    local buffer_size=$((mem_mb * 50 / 100))M
    
    # 生成配置文件
    cat > /etc/my.cnf << EOF
[client]
socket = /tmp/mysql.sock

[mysqld]
user = mysql
basedir = $MYSQL_HOME
datadir = $DATADIR
socket = /tmp/mysql.sock
port = 3306
pid-file = /var/run/mysqld/mysqld.pid

character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
skip-name-resolve

max_connections = 500
log-error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2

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
Type=forking
User=mysql
Group=mysql
ExecStartPre=/bin/mkdir -p /var/run/mysqld
ExecStartPre=/bin/chown mysql:mysql /var/run/mysqld
ExecStart=/usr/local/mysql/bin/mysqld --daemonize --pid-file=/var/run/mysqld/mysqld.pid
LimitNOFILE=65535
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable mysqld
}

# 初始化数据库
init_database() {
    log "初始化数据库..."
    
    "$MYSQL_HOME/bin/mysqld" --initialize-insecure --user=mysql
    systemctl start mysqld
    
    # 等待启动
    for i in {1..30}; do
        "$MYSQL_HOME/bin/mysqladmin" -uroot ping &>/dev/null && break
        sleep 1
    done
    
    # 设置密码
    "$MYSQL_HOME/bin/mysql" -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$PASSWORD';
FLUSH PRIVILEGES;
EOF
    
    # 保存密码
    echo "MySQL root密码: $PASSWORD" > /root/mysql_password.txt
    chmod 600 /root/mysql_password.txt
}

# 主函数
main() {
    log "开始安装MySQL 5.7二进制包..."
    
    check_env
    prepare_env
    install_mysql
    configure_mysql
    create_service
    init_database
    
    cat << EOF

========================================
MySQL 5.7 安装完成！
========================================
安装路径: $MYSQL_HOME
数据目录: $DATADIR
配置文件: /etc/my.cnf
密码文件: /root/mysql_password.txt
========================================
常用命令:
  systemctl start/stop/restart/status mysqld
  mysql -uroot -p$PASSWORD
========================================
EOF
    
    log "安装完成！"
}

# 执行安装
main "$@"