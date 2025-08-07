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
MYSQL_DOWNLOAD_URL="https://downloads.mysql.com/archives/get/p/23/file/mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz"
MYSQL_BASE="/usr/local"
MYSQL_HOME="${MYSQL_BASE}/mysql"
MYSQL_DATADIR="/data/mysql"
MYSQL_USER="mysql"
MYSQL_GROUP="mysql"

# 打印带颜色的消息
print_info() {
    echo -e "${BLUE}[INFO] $1${NC}"
}

print_success() {
    echo -e "${GREEN}[SUCCESS] $1${NC}"
}

print_error() {
    echo -e "${RED}[ERROR] $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}[WARNING] $1${NC}"
}

# 检查是否为root用户
check_root() {
    if [ "$EUID" -ne 0 ]; then
        print_error "请使用root用户运行此脚本"
        exit 1
    fi
}

# 检查系统环境
check_system() {
    print_info "检查系统环境..."
    
    # 检查是否为CentOS 7
    if [ ! -f /etc/redhat-release ]; then
        print_error "此脚本仅支持CentOS/RHEL系统"
        exit 1
    fi
    
    # 检查是否已安装MySQL
    if [ -d "$MYSQL_HOME" ] || systemctl is-active --quiet mysqld 2>/dev/null; then
        print_warning "检测到系统中可能已安装MySQL"
        read -p "是否继续安装？(y/n): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            print_info "安装已取消"
            exit 0
        fi
    fi
    
    print_success "系统环境检查完成"
}

# 安装依赖
install_dependencies() {
    print_info "安装必要的依赖包..."
    yum install -y libaio numactl-libs wget
    print_success "依赖包安装完成"
}

# 创建用户和组
create_user() {
    print_info "创建MySQL用户和组..."
    
    # 创建组
    if ! getent group "$MYSQL_GROUP" >/dev/null; then
        groupadd "$MYSQL_GROUP"
    fi
    
    # 创建用户
    if ! getent passwd "$MYSQL_USER" >/dev/null; then
        useradd -r -g "$MYSQL_GROUP" -s /sbin/nologin "$MYSQL_USER"
    fi
    
    print_success "MySQL用户和组创建完成"
}

# 创建目录
create_directories() {
    print_info "创建必要的目录..."
    
    # 创建数据目录
    mkdir -p "$MYSQL_DATADIR"
    chown -R "$MYSQL_USER:$MYSQL_GROUP" "$MYSQL_DATADIR"
    
    # 创建日志目录
    mkdir -p /var/log/mysql
    chown -R "$MYSQL_USER:$MYSQL_GROUP" /var/log/mysql
    
    # 创建PID目录
    mkdir -p /var/run/mysqld
    chown -R "$MYSQL_USER:$MYSQL_GROUP" /var/run/mysqld
    
    print_success "目录创建完成"
}

# 下载并解压MySQL
download_and_extract() {
    print_info "下载MySQL二进制包..."
    
    cd /tmp
    
    # 如果文件不存在则下载
    if [ ! -f "mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz" ]; then
        wget "$MYSQL_DOWNLOAD_URL" -O "mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz"
        if [ $? -ne 0 ]; then
            print_error "下载MySQL二进制包失败"
            exit 1
        fi
    else
        print_info "使用已存在的MySQL二进制包"
    fi
    
    print_info "解压MySQL二进制包..."
    
    # 解压到/usr/local
    cd "$MYSQL_BASE"
    tar -zxf "/tmp/mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64.tar.gz"
    
    # 创建软链接
    if [ -L mysql ] || [ -e mysql ]; then
        rm -rf mysql
    fi
    ln -s "mysql-${MYSQL_VERSION}-linux-glibc2.12-x86_64" mysql
    
    # 设置权限
    chown -R "$MYSQL_USER:$MYSQL_GROUP" "$MYSQL_HOME"
    
    print_success "MySQL二进制包安装完成"
}

# 配置环境变量
configure_environment() {
    print_info "配置环境变量..."
    
    # 添加到PATH
    if ! grep -q "$MYSQL_HOME/bin" /etc/profile; then
        echo "export PATH=$MYSQL_HOME/bin:\$PATH" >> /etc/profile
    fi
    
    # 立即生效
    export PATH=$MYSQL_HOME/bin:$PATH
    
    print_success "环境变量配置完成"
}

# 生成配置文件
generate_config() {
    print_info "生成MySQL配置文件..."
    
    # 获取系统内存（MB）
    total_mem=$(free -m | awk '/^Mem:/{print $2}')
    # InnoDB缓冲池大小设为总内存的50%
    innodb_buffer_pool_size=$((total_mem * 50 / 100))M
    
    cat > /etc/my.cnf << EOF
[client]
port = 3306
socket = /tmp/mysql.sock

[mysqld]
user = mysql
basedir = $MYSQL_HOME
datadir = $MYSQL_DATADIR
port = 3306
socket = /tmp/mysql.sock
pid-file = /var/run/mysqld/mysqld.pid

character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
init_connect = 'SET NAMES utf8mb4'
skip-character-set-client-handshake

log-error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2

innodb_buffer_pool_size = $innodb_buffer_pool_size
innodb_log_file_size = 256M
innodb_flush_log_at_trx_commit = 1
innodb_file_per_table = 1

explicit_defaults_for_timestamp = 1
skip-name-resolve
EOF

    chmod 644 /etc/my.cnf
    print_success "配置文件生成完成"
}

# 初始化数据库
initialize_database() {
    print_info "初始化MySQL数据库..."
    
    # 使用 --initialize-insecure 初始化，不生成密码
    "$MYSQL_HOME/bin/mysqld" --initialize-insecure --user=mysql --basedir="$MYSQL_HOME" --datadir="$MYSQL_DATADIR"
    
    if [ $? -ne 0 ]; then
        print_error "数据库初始化失败"
        exit 1
    fi
    
    print_success "数据库初始化完成（无密码）"
}

# 创建systemd服务
create_systemd_service() {
    print_info "创建systemd服务..."
    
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
Type=forking
PIDFile=/var/run/mysqld/mysqld.pid
TimeoutSec=0
PermissionsStartOnly=true

# 启动前准备
ExecStartPre=/bin/mkdir -p /var/run/mysqld
ExecStartPre=/bin/chown mysql:mysql /var/run/mysqld

# 启动命令
ExecStart=/usr/local/mysql/bin/mysqld --daemonize --pid-file=/var/run/mysqld/mysqld.pid
LimitNOFILE=65535
Restart=on-failure
RestartPreventExitStatus=1
PrivateTmp=false
EOF

    # 重载systemd
    systemctl daemon-reload
    
    # 设置开机自启
    systemctl enable mysqld
    
    print_success "systemd服务创建完成"
}

# 启动服务
start_service() {
    print_info "启动MySQL服务..."
    
    systemctl start mysqld
    
    # 等待服务启动
    print_info "等待MySQL服务完全启动..."
    local count=0
    while [ $count -lt 30 ]; do
        if "$MYSQL_HOME/bin/mysqladmin" -uroot ping &>/dev/null; then
            break
        fi
        sleep 1
        count=$((count + 1))
    done
    
    if [ $count -eq 30 ]; then
        print_error "MySQL服务启动超时"
        systemctl status mysqld
        exit 1
    fi
    
    print_success "MySQL服务启动成功"
}

# 设置root密码
set_root_password() {
    print_info "设置root密码..."
    
    # 生成默认密码
    local default_password="Mysql@123456"
    
    # 设置密码
    "$MYSQL_HOME/bin/mysql" -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$default_password';
FLUSH PRIVILEGES;
EOF
    
    if [ $? -eq 0 ]; then
        # 保存密码到文件
        echo "MySQL root密码: $default_password" > /root/mysql_password.txt
        chmod 600 /root/mysql_password.txt
        print_success "root密码设置成功"
    else
        print_error "设置root密码失败"
        exit 1
    fi
}

# 显示安装信息
show_info() {
    echo
    echo "========================================"
    echo -e "${GREEN}MySQL 5.7 二进制包安装完成！${NC}"
    echo "========================================"
    echo "安装路径: $MYSQL_HOME"
    echo "数据目录: $MYSQL_DATADIR"
    echo "配置文件: /etc/my.cnf"
    echo "服务名称: mysqld"
    echo
    echo "root密码保存在: /root/mysql_password.txt"
    echo -e "${YELLOW}查看密码:${NC}"
    echo "cat /root/mysql_password.txt"
    echo
    echo -e "${YELLOW}登录MySQL:${NC}"
    echo "mysql -u root -p"
    echo
    echo -e "${YELLOW}建议立即修改默认密码:${NC}"
    echo "ALTER USER 'root'@'localhost' IDENTIFIED BY '新密码';"
    echo
    echo "常用命令:"
    echo "  systemctl start mysqld    # 启动MySQL"
    echo "  systemctl stop mysqld     # 停止MySQL"
    echo "  systemctl restart mysqld  # 重启MySQL"
    echo "  systemctl status mysqld   # 查看状态"
    echo "========================================"
}

# 主函数
main() {
    echo "========================================"
    echo "MySQL 5.7 二进制安装脚本"
    echo "========================================"
    
    check_root
    check_system
    install_dependencies
    create_user
    create_directories
    download_and_extract
    configure_environment
    generate_config
    initialize_database
    create_systemd_service
    start_service
    set_root_password
    show_info
    
    print_success "MySQL安装脚本执行完成！"
}

# 执行主函数
main "$@"
