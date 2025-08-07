#!/bin/bash

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

MYSQL_VERSION="8.0.40"
MYSQL_PORT="3306"
MYSQL_BASE_DIR="/usr/local/mysql"
MYSQL_DATA_DIR="/data/mysql"
MYSQL_USER="mysql"
MYSQL_GROUP="mysql"
MYSQL_ROOT_PASSWORD="Aa123456="

log() {
    echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        error "此脚本必须以 root 权限运行"
        exit 1
    fi
}

check_system() {
    if [[ ! -f /etc/redhat-release ]]; then
        error "此脚本仅支持 CentOS 7 系统"
        exit 1
    fi
    
    if ! grep -q "CentOS Linux release 7" /etc/redhat-release; then
        error "此脚本专为 CentOS 7 设计"
        exit 1
    fi
}

install_dependencies() {
    log "正在安装依赖包..."
    
    # 安装 EPEL 仓库
    curl -o /etc/yum.repos.d/epel.repo https://mirrors.aliyun.com/repo/epel-7.repo
    
    # 安装 SCL 仓库以获取 devtoolset
    yum install -y centos-release-scl

    sed -i 's/^mirrorlist=http:\/\/mirrorlist.centos.org/#mirrorlist=http:\/\/mirrorlist.centos.org/g' /etc/yum.repos.d/CentOS-SCLo-scl*.repo
    
    sed -i 's/^#\s*baseurl=http:\/\/mirror.centos.org/baseurl=https:\/\/mirrors.aliyun.com/g' /etc/yum.repos.d/CentOS-SCLo-scl*.repo
    
    yum clean all
    yum makecache
    
    yum install -y devtoolset-11-gcc devtoolset-11-gcc-c++ devtoolset-11-binutils

    yum groupinstall -y "Development Tools"
    
    yum install -y cmake3 ncurses-devel openssl-devel libaio-devel \
        numactl-devel libcurl-devel cyrus-sasl-devel \
        libtirpc-devel rpcgen wget bison
    
    # 为 cmake3 创建符号链接
    ln -sf /usr/bin/cmake3 /usr/bin/cmake
}

create_mysql_user() {
    log "正在创建 MySQL 用户和组..."
    
    # 创建 mysql 组
    groupadd -r ${MYSQL_GROUP} 2>/dev/null || true
    
    # 创建 mysql 用户
    useradd -r -g ${MYSQL_GROUP} -s /sbin/nologin ${MYSQL_USER} 2>/dev/null || true
}

download_mysql() {
    log "正在下载 MySQL ${MYSQL_VERSION} 源代码..."
    
    cd /usr/local/src
    
    # 下载带 boost 的 MySQL 源代码
    if [[ ! -f mysql-${MYSQL_VERSION}.tar.gz ]]; then
        wget https://downloads.mysql.com/archives/get/p/23/file/mysql-boost-8.0.40.tar.gz \
            -O mysql-${MYSQL_VERSION}.tar.gz
    fi
    
    # 解压源代码
    log "正在解压 MySQL 源代码..."
    tar -zxf mysql-${MYSQL_VERSION}.tar.gz
    cd mysql-${MYSQL_VERSION}
}

compile_mysql() {
    log "正在编译 MySQL ${MYSQL_VERSION}... 这可能需要 30-60 分钟"
    
    cd /usr/local/src/mysql-${MYSQL_VERSION}
    
    # 创建编译目录
    mkdir -p build
    cd build
    
    # 启用 devtoolset-11 环境
    source /opt/rh/devtoolset-11/enable
    
    # 配置 MySQL 编译选项
    cmake .. \
        -DCMAKE_INSTALL_PREFIX=${MYSQL_BASE_DIR} \
        -DMYSQL_DATADIR=${MYSQL_DATA_DIR} \
        -DSYSCONFDIR=/etc \
        -DWITH_BOOST=../boost \
        -DWITH_INNOBASE_STORAGE_ENGINE=1 \
        -DWITH_PARTITION_STORAGE_ENGINE=1 \
        -DWITH_FEDERATED_STORAGE_ENGINE=1 \
        -DWITH_BLACKHOLE_STORAGE_ENGINE=1 \
        -DWITH_MYISAM_STORAGE_ENGINE=1 \
        -DENABLED_LOCAL_INFILE=1 \
        -DWITH_SSL=system \
        -DWITH_ZLIB=bundled \
        -DDEFAULT_CHARSET=utf8mb4 \
        -DDEFAULT_COLLATION=utf8mb4_general_ci \
        -DWITH_UNIT_TESTS=OFF
    
    # 使用多核编译
    make -j$(nproc)
    
    # 安装 MySQL
    make install
    
    log "MySQL ${MYSQL_VERSION} 编译安装成功"
}

configure_mysql() {
    log "正在配置 MySQL..."
    
    # 创建数据目录
    mkdir -p ${MYSQL_DATA_DIR}
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} ${MYSQL_DATA_DIR}
    
    # 创建日志目录
    mkdir -p /var/log/mysql
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} /var/log/mysql
    
    # 创建 PID 目录
    mkdir -p /var/run/mysqld
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} /var/run/mysqld
    
    # 创建 MySQL 配置文件
    cat > /etc/my.cnf << EOF
[client]
port = ${MYSQL_PORT}
socket = /var/run/mysqld/mysqld.sock

[mysqld]
user = ${MYSQL_USER}
basedir = ${MYSQL_BASE_DIR}
datadir = ${MYSQL_DATA_DIR}
port = ${MYSQL_PORT}
socket = /var/run/mysqld/mysqld.sock
pid-file = /var/run/mysqld/mysqld.pid

# 字符集
character-set-server = utf8mb4
collation-server = utf8mb4_general_ci

log_error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2

# 二进制日志
log_bin = /var/log/mysql/mysql-bin
binlog_format = ROW
expire_logs_days = 7
max_binlog_size = 1G

# 安全设置
skip-name-resolve
local_infile = 0

EOF
    
    # 设置权限
    chmod 644 /etc/my.cnf
}

initialize_mysql() {
    log "正在初始化 MySQL 数据库..."
    
    # 初始化 MySQL 数据目录
    cd ${MYSQL_BASE_DIR}
    
    # 初始化数据库
    bin/mysqld --initialize --user=${MYSQL_USER} --basedir=${MYSQL_BASE_DIR} --datadir=${MYSQL_DATA_DIR}
    
    # 从日志中获取临时密码
    TEMP_PASSWORD=$(grep 'temporary password' /var/log/mysql/error.log | tail -1 | awk '{print $NF}')
    echo "生成的临时 root 密码: ${TEMP_PASSWORD}" > /root/mysql_temp_password.txt
    chmod 600 /root/mysql_temp_password.txt
}

create_systemd_service() {
    log "正在创建 MySQL 的 systemd 服务..."
    
    cat > /etc/systemd/system/mysqld.service << EOF
[Unit]
Description=MySQL Server
After=network.target
After=syslog.target

[Service]
Type=notify
User=${MYSQL_USER}
Group=${MYSQL_GROUP}
ExecStart=${MYSQL_BASE_DIR}/bin/mysqld --defaults-file=/etc/my.cnf
TimeoutSec=300
Restart=always
RestartSec=10s
RuntimeDirectory=mysqld
RuntimeDirectoryMode=755

[Install]
WantedBy=multi-user.target
EOF
    
    # 重新加载 systemd
    systemctl daemon-reload
    
    # 启用 MySQL 服务
    systemctl enable mysqld
    
    # 启动 MySQL 服务
    systemctl start mysqld
    
    log "MySQL 服务创建并启动成功"
}

configure_root_access() {
    log "正在配置 root 远程访问..."
    
    # 等待 MySQL 就绪
    sleep 5
    
    # 获取临时密码
    TEMP_PASSWORD=$(cat /root/mysql_temp_password.txt | grep "Generated temporary root password:" | awk '{print $NF}')
    
    # 修改 root 密码并启用远程访问
    ${MYSQL_BASE_DIR}/bin/mysql --connect-expired-password -u root -p"${TEMP_PASSWORD}" << EOF 2>/dev/null || true
ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD}';
CREATE USER 'root'@'%' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD}';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
EOF
    
    # 保存密码信息
    echo "MySQL root 密码: ${MYSQL_ROOT_PASSWORD}" > /root/mysql_root_password.txt
    chmod 600 /root/mysql_root_password.txt
    
    log "Root 密码已修改为: ${MYSQL_ROOT_PASSWORD}"
    log "已为 root 用户启用远程访问"
}

configure_firewall() {
    log "正在配置防火墙允许 MySQL 流量..."
    
    # 检查 firewalld 是否安装并运行
    if systemctl is-active --quiet firewalld; then
        # 将 MySQL 端口添加到防火墙
        firewall-cmd --permanent --add-port=${MYSQL_PORT}/tcp
        firewall-cmd --reload
        log "防火墙已配置: 端口 ${MYSQL_PORT} 已开放"
    else
        # 检查是否使用 iptables
        if command -v iptables &> /dev/null; then
            # 为 MySQL 端口添加 iptables 规则
            iptables -I INPUT -p tcp --dport ${MYSQL_PORT} -j ACCEPT
            # 保存 iptables 规则
            if command -v iptables-save &> /dev/null; then
                iptables-save > /etc/sysconfig/iptables
            fi
            log "iptables 已配置: 端口 ${MYSQL_PORT} 已开放"
        else
            warning "未检测到防火墙。如有需要，请手动配置防火墙。"
        fi
    fi
}

add_mysql_to_path() {
    log "正在将 MySQL 添加到系统 PATH..."
    
    # 将 MySQL bin 添加到 PATH
    echo "export PATH=${MYSQL_BASE_DIR}/bin:\$PATH" > /etc/profile.d/mysql.sh
    chmod +x /etc/profile.d/mysql.sh
    
    # 创建符号链接
    ln -sf ${MYSQL_BASE_DIR}/bin/mysql /usr/bin/mysql
    ln -sf ${MYSQL_BASE_DIR}/bin/mysqldump /usr/bin/mysqldump
    ln -sf ${MYSQL_BASE_DIR}/bin/mysqladmin /usr/bin/mysqladmin
}

print_info() {
    echo ""
    echo "=================================="
    echo "MySQL 8.0 安装完成！"
    echo "=================================="
    echo ""
    echo "MySQL 版本: ${MYSQL_VERSION}"
    echo "安装目录: ${MYSQL_BASE_DIR}"
    echo "数据目录: ${MYSQL_DATA_DIR}"
    echo "配置文件: /etc/my.cnf"
    echo "端口: ${MYSQL_PORT}"
    echo ""
    echo "服务管理:"
    echo "  启动:   systemctl start mysqld"
    echo "  停止:   systemctl stop mysqld"
    echo "  状态:   systemctl status mysqld"
    echo "  重启:   systemctl restart mysqld"
    echo ""
    echo "Root 密码: ${MYSQL_ROOT_PASSWORD}"
    echo "远程访问: 已为 root 用户启用"
    echo ""
    echo "本地连接:"
    echo "  mysql -u root -p"
    echo ""
    echo "远程连接:"
    echo "  mysql -h 您的服务器IP -u root -p"
    echo ""
    echo "服务状态:"
    systemctl status mysqld --no-pager | grep Active
    echo ""
    echo "防火墙状态:"
    if systemctl is-active --quiet firewalld; then
        firewall-cmd --list-ports | grep ${MYSQL_PORT}
    else
        echo "Firewalld 未启动"
    fi
    echo "=================================="
}

main() {
    check_root
    check_system
    
    log "开始 MySQL 8.0 源码安装..."
    
    install_dependencies
    create_mysql_user
    download_mysql
    compile_mysql
    configure_mysql
    initialize_mysql
    create_systemd_service
    configure_root_access
    configure_firewall
    add_mysql_to_path
    
    print_info
    
    log "MySQL 8.0 安装成功完成！"
}

main "$@"