#!/bin/bash
#
# CentOS 7 MySQL 5.7 备份环境安装配置脚本
# 功能：自动安装和配置MySQL 5.7、Percona XtraBackup及相关组件
# 适用：CentOS 7.x
# 作者: MySQL备份管理系统
# 版本: 1.0
# 日期: 2025-01-24
#

# 脚本配置
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="$(basename "$0")"
LOG_FILE="/var/log/mysql_setup.log"

# MySQL配置
MYSQL_VERSION="5.7"
MYSQL_ROOT_PASSWORD="MySQL_5.7_Root_$(date +%s)"
MYSQL_BACKUP_USER="backup_user"
MYSQL_BACKUP_PASSWORD="Backup_User_$(date +%s)"

# 目录配置
BACKUP_BASE_DIR="/data/backup"
MYSQL_DATA_DIR="/var/lib/mysql"
LOG_DIR="/var/log/mysql-backup"

# 颜色代码
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 函数：日志记录
log() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case $level in
        "INFO")
            echo -e "${GREEN}[INFO]${NC} $timestamp - $message" | tee -a "$LOG_FILE"
            ;;
        "WARN")
            echo -e "${YELLOW}[WARN]${NC} $timestamp - $message" | tee -a "$LOG_FILE"
            ;;
        "ERROR")
            echo -e "${RED}[ERROR]${NC} $timestamp - $message" | tee -a "$LOG_FILE"
            ;;
        "DEBUG")
            echo -e "${BLUE}[DEBUG]${NC} $timestamp - $message" | tee -a "$LOG_FILE"
            ;;
    esac
}

# 函数：检查操作系统
check_os() {
    log "INFO" "检查操作系统兼容性..."
    
    if [ ! -f /etc/redhat-release ]; then
        log "ERROR" "此脚本仅支持CentOS/RHEL系统"
        exit 1
    fi
    
    local os_version=$(cat /etc/redhat-release)
    log "INFO" "操作系统: $os_version"
    
    # 检查CentOS版本
    if ! echo "$os_version" | grep -q "CentOS.*release 7"; then
        log "WARN" "此脚本专为CentOS 7设计，其他版本可能存在兼容性问题"
    fi
    
    # 检查系统架构
    local arch=$(uname -m)
    if [ "$arch" != "x86_64" ]; then
        log "ERROR" "不支持的系统架构: $arch"
        exit 1
    fi
    
    log "INFO" "系统架构: $arch"
}

# 函数：检查用户权限
check_privileges() {
    if [ "$(id -u)" -ne 0 ]; then
        log "ERROR" "此脚本需要root权限运行"
        exit 1
    fi
    
    log "INFO" "权限检查通过"
}

# 函数：检查网络连接
check_network() {
    log "INFO" "检查网络连接..."
    
    if ! ping -c 1 8.8.8.8 >/dev/null 2>&1; then
        log "ERROR" "网络连接失败，无法继续安装"
        exit 1
    fi
    
    log "INFO" "网络连接正常"
}

# 函数：配置YUM源
configure_yum_repos() {
    log "INFO" "配置YUM源..."
    
    # 备份原有源
    if [ -d /etc/yum.repos.d ]; then
        cp -r /etc/yum.repos.d /etc/yum.repos.d.backup.$(date +%Y%m%d_%H%M%S)
    fi
    
    # 添加MySQL官方源
    log "INFO" "添加MySQL官方YUM源..."
    yum install -y https://dev.mysql.com/get/mysql57-community-release-el7-11.noarch.rpm
    
    if [ $? -eq 0 ]; then
        log "INFO" "MySQL YUM源添加成功"
    else
        log "ERROR" "MySQL YUM源添加失败"
        return 1
    fi
    
    # 添加Percona源
    log "INFO" "添加Percona YUM源..."
    yum install -y https://repo.percona.com/yum/percona-release-latest.noarch.rpm
    
    if [ $? -eq 0 ]; then
        log "INFO" "Percona YUM源添加成功"
    else
        log "ERROR" "Percona YUM源添加失败"
        return 1
    fi
    
    # 添加EPEL源
    log "INFO" "添加EPEL源..."
    yum install -y epel-release
    
    # 更新源缓存
    yum clean all
    yum makecache fast
    
    log "INFO" "YUM源配置完成"
}

# 函数：安装系统依赖
install_system_deps() {
    log "INFO" "安装系统依赖包..."
    
    local deps=(
        "wget"
        "curl" 
        "vim"
        "net-tools"
        "lsof"
        "which"
        "bc"
        "mailx"
        "cronie"
        "logrotate"
        "rsync"
        "tar"
        "gzip"
        "xz"
        "qpress"
        "socat"
        "openssl"
        "openssl-devel"
        "libaio"
        "libaio-devel"
        "numactl"
        "numactl-libs"
    )
    
    for dep in "${deps[@]}"; do
        log "INFO" "安装 $dep..."
        yum install -y "$dep"
        
        if [ $? -eq 0 ]; then
            log "INFO" "$dep 安装成功"
        else
            log "WARN" "$dep 安装失败，可能影响后续功能"
        fi
    done
    
    log "INFO" "系统依赖包安装完成"
}

# 函数：配置系统参数
configure_system() {
    log "INFO" "配置系统参数..."
    
    # 配置内核参数
    log "INFO" "配置内核参数..."
    cat >> /etc/sysctl.conf << EOF

# MySQL优化参数
vm.swappiness = 1
fs.file-max = 65536
fs.aio-max-nr = 1048576
net.core.somaxconn = 32768
net.ipv4.tcp_max_syn_backlog = 32768
net.core.netdev_max_backlog = 32768

# InnoDB优化
kernel.shmmax = 4294967296
kernel.shmall = 1048576
EOF
    
    # 应用内核参数
    sysctl -p
    
    # 配置文件描述符限制
    log "INFO" "配置文件描述符限制..."
    cat >> /etc/security/limits.conf << EOF

# MySQL用户限制  
mysql soft nofile 65536
mysql hard nofile 65536
mysql soft nproc 32768
mysql hard nproc 32768

# 备份进程限制
root soft nofile 65536
root hard nofile 65536
EOF
    
    # 配置systemd限制
    mkdir -p /etc/systemd/system/mysqld.service.d
    cat > /etc/systemd/system/mysqld.service.d/limits.conf << EOF
[Service]
LimitNOFILE=65536
LimitNPROC=32768
EOF
    
    systemctl daemon-reload
    
    log "INFO" "系统参数配置完成"
}

# 函数：配置防火墙
configure_firewall() {
    log "INFO" "配置防火墙..."
    
    if systemctl is-active --quiet firewalld; then
        log "INFO" "配置firewalld规则..."
        
        # 添加MySQL端口
        firewall-cmd --permanent --add-port=3306/tcp
        firewall-cmd --permanent --add-service=mysql
        
        # 如果需要远程备份，添加SSH端口（通常已开放）
        firewall-cmd --permanent --add-service=ssh
        
        # 重新加载防火墙规则
        firewall-cmd --reload
        
        log "INFO" "防火墙配置完成"
    else
        log "INFO" "防火墙未启用，跳过配置"
    fi
}

# 函数：配置SELinux
configure_selinux() {
    log "INFO" "配置SELinux..."
    
    local selinux_status=$(getenforce)
    log "INFO" "当前SELinux状态: $selinux_status"
    
    if [ "$selinux_status" = "Enforcing" ]; then
        log "INFO" "配置SELinux策略..."
        
        # 设置MySQL相关的SELinux上下文
        setsebool -P mysql_connect_any 1
        setsebool -P mysql_connect_http 1
        
        # 为备份目录设置正确的SELinux上下文
        if [ -d "$BACKUP_BASE_DIR" ]; then
            semanage fcontext -a -t admin_home_t "$BACKUP_BASE_DIR(/.*)?"
            restorecon -R "$BACKUP_BASE_DIR"
        fi
        
        log "INFO" "SELinux配置完成"
    else
        log "INFO" "SELinux未启用或为Permissive模式，跳过配置"
    fi
}

# 函数：安装MySQL 5.7
install_mysql() {
    log "INFO" "安装MySQL 5.7..."
    
    # 检查是否已安装MySQL
    if rpm -qa | grep -q mysql-community-server; then
        log "WARN" "MySQL已安装，跳过安装步骤"
        return 0
    fi
    
    # 安装MySQL服务器
    yum install -y mysql-community-server mysql-community-client mysql-community-common mysql-community-libs
    
    if [ $? -eq 0 ]; then
        log "INFO" "MySQL 5.7安装成功"
    else
        log "ERROR" "MySQL 5.7安装失败"
        return 1
    fi
    
    # 启动MySQL服务
    systemctl enable mysqld
    systemctl start mysqld
    
    # 等待MySQL启动
    sleep 10
    
    # 获取临时root密码
    local temp_password=$(grep 'temporary password' /var/log/mysqld.log | tail -1 | awk '{print $NF}')
    
    if [ -n "$temp_password" ]; then
        log "INFO" "获取到临时root密码"
        
        # 修改root密码
        mysql -u root -p"${temp_password}" --connect-expired-password << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD}';
FLUSH PRIVILEGES;
EOF
        
        if [ $? -eq 0 ]; then
            log "INFO" "root密码修改成功"
            echo "MySQL root密码: ${MYSQL_ROOT_PASSWORD}" >> /root/mysql_passwords.txt
        else
            log "ERROR" "root密码修改失败"
            return 1
        fi
    else
        log "ERROR" "未找到临时root密码"
        return 1
    fi
    
    log "INFO" "MySQL 5.7安装配置完成"
}

# 函数：配置MySQL
configure_mysql() {
    log "INFO" "配置MySQL 5.7..."
    
    # 备份原配置文件
    if [ -f /etc/my.cnf ]; then
        cp /etc/my.cnf /etc/my.cnf.backup.$(date +%Y%m%d_%H%M%S)
    fi
    
    # 生成MySQL配置文件
    cat > /etc/my.cnf << EOF
[mysql]
default-character-set = utf8mb4

[mysqld]
# 基本配置
port = 3306
socket = /tmp/mysql.sock
pid-file = /var/run/mysqld/mysqld.pid
datadir = /var/lib/mysql
basedir = /usr
tmpdir = /tmp
user = mysql

# 字符集配置
character-set-server = utf8mb4
collation-server = utf8mb4_unicode_ci
init_connect = 'SET NAMES utf8mb4'

# 连接配置
max_connections = 1000
max_connect_errors = 1000
max_allowed_packet = 64M
interactive_timeout = 3600
wait_timeout = 3600

# 缓冲区配置
sort_buffer_size = 2M
join_buffer_size = 2M
read_buffer_size = 1M
read_rnd_buffer_size = 1M
bulk_insert_buffer_size = 8M

# InnoDB配置
default-storage-engine = InnoDB
innodb_buffer_pool_size = 1G
innodb_buffer_pool_instances = 4
innodb_log_file_size = 256M
innodb_log_buffer_size = 64M
innodb_flush_log_at_trx_commit = 1
innodb_lock_wait_timeout = 50
innodb_file_per_table = 1
innodb_open_files = 8192

# 二进制日志配置（备份必需）
log-bin = mysql-bin
binlog_format = ROW
binlog_row_image = FULL
max_binlog_size = 1G
expire_logs_days = 7
sync_binlog = 1

# 错误日志
log-error = /var/log/mysqld.log

# 慢查询日志
slow_query_log = 1
slow_query_log_file = /var/log/mysql-slow.log
long_query_time = 2
log_queries_not_using_indexes = 1

# GTID配置
gtid_mode = ON
enforce_gtid_consistency = ON

# 服务器ID（用于复制）
server-id = 1

# 安全配置
sql_mode = STRICT_TRANS_TABLES,NO_ZERO_DATE,NO_ZERO_IN_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION

[mysqldump]
quick
max_allowed_packet = 64M

[mysql]
no-auto-rehash

[myisamchk]
key_buffer_size = 256M
sort_buffer_size = 256M
read_buffer = 2M
write_buffer = 2M

[client]
port = 3306
socket = /tmp/mysql.sock
default-character-set = utf8mb4
EOF
    
    # 重启MySQL服务以应用配置
    systemctl restart mysqld
    
    # 等待MySQL重启
    sleep 10
    
    log "INFO" "MySQL配置完成"
}

# 函数：创建备份用户
create_backup_user() {
    log "INFO" "创建MySQL备份用户..."
    
    mysql -u root -p"${MYSQL_ROOT_PASSWORD}" << EOF
-- 创建备份用户
CREATE USER '${MYSQL_BACKUP_USER}'@'localhost' IDENTIFIED BY '${MYSQL_BACKUP_PASSWORD}';

-- 授予备份所需权限
GRANT SELECT, RELOAD, LOCK TABLES, REPLICATION CLIENT, SHOW DATABASES, SHOW VIEW, PROCESS, SUPER ON *.* TO '${MYSQL_BACKUP_USER}'@'localhost';

-- 刷新权限
FLUSH PRIVILEGES;

-- 显示用户权限
SHOW GRANTS FOR '${MYSQL_BACKUP_USER}'@'localhost';
EOF
    
    if [ $? -eq 0 ]; then
        log "INFO" "备份用户创建成功"
        echo "MySQL备份用户: ${MYSQL_BACKUP_USER}" >> /root/mysql_passwords.txt
        echo "MySQL备份密码: ${MYSQL_BACKUP_PASSWORD}" >> /root/mysql_passwords.txt
    else
        log "ERROR" "备份用户创建失败"
        return 1
    fi
}

# 函数：安装Percona XtraBackup
install_xtrabackup() {
    log "INFO" "安装Percona XtraBackup 2.4..."
    
    # 启用percona-release工具
    percona-release enable-only tools release
    
    # 安装XtraBackup 2.4 (适用于MySQL 5.7)
    yum install -y percona-xtrabackup-24
    
    if [ $? -eq 0 ]; then
        log "INFO" "Percona XtraBackup安装成功"
        
        # 验证安装
        local xtrabackup_version=$(xtrabackup --version 2>&1 | head -1)
        log "INFO" "XtraBackup版本: $xtrabackup_version"
    else
        log "ERROR" "Percona XtraBackup安装失败"
        return 1
    fi
}

# 函数：创建备份目录
create_backup_dirs() {
    log "INFO" "创建备份目录结构..."
    
    local dirs=(
        "$BACKUP_BASE_DIR"
        "$BACKUP_BASE_DIR/full"
        "$BACKUP_BASE_DIR/incremental" 
        "$BACKUP_BASE_DIR/binlog"
        "$LOG_DIR"
        "/var/log/mysql-restore"
    )
    
    for dir in "${dirs[@]}"; do
        if [ ! -d "$dir" ]; then
            mkdir -p "$dir"
            chown mysql:mysql "$dir"
            chmod 750 "$dir"
            log "INFO" "创建目录: $dir"
        else
            log "INFO" "目录已存在: $dir"
        fi
    done
    
    log "INFO" "备份目录创建完成"
}

# 函数：安装备份脚本
install_backup_scripts() {
    log "INFO" "安装备份脚本..."
    
    local script_dir="/usr/local/bin"
    local config_dir="/etc/mysql-backup"
    
    # 创建配置目录
    mkdir -p "$config_dir"
    
    # 复制脚本文件
    if [ -f "${SCRIPT_DIR}/mysql_backup.sh" ]; then
        cp "${SCRIPT_DIR}/mysql_backup.sh" "${script_dir}/"
        chmod +x "${script_dir}/mysql_backup.sh"
        log "INFO" "备份脚本安装完成"
    else
        log "WARN" "备份脚本文件不存在: ${SCRIPT_DIR}/mysql_backup.sh"
    fi
    
    if [ -f "${SCRIPT_DIR}/mysql_restore.sh" ]; then
        cp "${SCRIPT_DIR}/mysql_restore.sh" "${script_dir}/"
        chmod +x "${script_dir}/mysql_restore.sh"
        log "INFO" "恢复脚本安装完成"
    else
        log "WARN" "恢复脚本文件不存在: ${SCRIPT_DIR}/mysql_restore.sh"
    fi
    
    # 复制配置文件
    if [ -f "${SCRIPT_DIR}/mysql_backup.conf" ]; then
        cp "${SCRIPT_DIR}/mysql_backup.conf" "${config_dir}/"
        
        # 更新配置文件中的密码
        sed -i "s/MYSQL_PASSWORD=\"backup_password\"/MYSQL_PASSWORD=\"${MYSQL_BACKUP_PASSWORD}\"/" "${config_dir}/mysql_backup.conf"
        sed -i "s/MYSQL_USER=\"backup_user\"/MYSQL_USER=\"${MYSQL_BACKUP_USER}\"/" "${config_dir}/mysql_backup.conf"
        
        log "INFO" "配置文件安装完成"
    else
        log "WARN" "配置文件不存在: ${SCRIPT_DIR}/mysql_backup.conf"
    fi
}

# 函数：配置定时任务
configure_cron_jobs() {
    log "INFO" "配置定时备份任务..."
    
    # 启动crond服务
    systemctl enable crond
    systemctl start crond
    
    # 添加定时任务
    cat > /etc/cron.d/mysql-backup << EOF
# MySQL自动备份任务
# 每周日凌晨2点执行全量备份
0 2 * * 0 root /usr/local/bin/mysql_backup.sh --auto >/dev/null 2>&1

# 周一到周六凌晨3点执行增量备份  
0 3 * * 1-6 root /usr/local/bin/mysql_backup.sh --auto >/dev/null 2>&1

# 每小时备份binlog
0 * * * * root /usr/local/bin/mysql_backup.sh --binlog >/dev/null 2>&1

# 每天凌晨4点清理过期备份
0 4 * * * root /usr/local/bin/mysql_backup.sh --cleanup >/dev/null 2>&1
EOF
    
    # 设置权限
    chmod 644 /etc/cron.d/mysql-backup
    
    log "INFO" "定时备份任务配置完成"
}

# 函数：配置日志轮转
configure_logrotate() {
    log "INFO" "配置日志轮转..."
    
    cat > /etc/logrotate.d/mysql-backup << EOF
/var/log/mysql-backup/*.log {
    daily
    missingok
    rotate 30
    compress
    delaycompress
    notifempty
    copytruncate
    create 640 mysql mysql
}

/var/log/mysql-restore/*.log {
    daily
    missingok
    rotate 30
    compress
    delaycompress
    notifempty
    copytruncate
    create 640 mysql mysql
}
EOF
    
    log "INFO" "日志轮转配置完成"
}

# 函数：测试备份功能
test_backup_functionality() {
    log "INFO" "测试备份功能..."
    
    # 创建测试数据库
    mysql -u root -p"${MYSQL_ROOT_PASSWORD}" << EOF
CREATE DATABASE IF NOT EXISTS backup_test;
USE backup_test;
CREATE TABLE test_table (
    id INT PRIMARY KEY AUTO_INCREMENT,
    data VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO test_table (data) VALUES ('test data 1'), ('test data 2'), ('test data 3');
EOF
    
    if [ $? -eq 0 ]; then
        log "INFO" "测试数据创建成功"
    else
        log "ERROR" "测试数据创建失败"
        return 1
    fi
    
    # 执行测试备份
    log "INFO" "执行测试备份..."
    if [ -x /usr/local/bin/mysql_backup.sh ]; then
        /usr/local/bin/mysql_backup.sh --full
        
        if [ $? -eq 0 ]; then
            log "INFO" "测试备份执行成功"
        else
            log "ERROR" "测试备份执行失败"
            return 1
        fi
    else
        log "ERROR" "备份脚本不存在或无执行权限"
        return 1
    fi
    
    log "INFO" "备份功能测试完成"
}

# 函数：生成安装报告
generate_install_report() {
    log "INFO" "生成安装报告..."
    
    local report_file="/root/mysql_backup_install_report.txt"
    
    cat > "$report_file" << EOF
MySQL 5.7 备份环境安装报告
==========================

安装时间: $(date)
操作系统: $(cat /etc/redhat-release)
系统架构: $(uname -m)

软件版本信息:
=============
MySQL版本: $(mysql --version)
XtraBackup版本: $(xtrabackup --version 2>&1 | head -1)

服务状态:
=========
MySQL服务: $(systemctl is-active mysqld)
Cron服务: $(systemctl is-active crond)

数据库配置:
===========
数据目录: $MYSQL_DATA_DIR
配置文件: /etc/my.cnf
错误日志: /var/log/mysqld.log
慢查询日志: /var/log/mysql-slow.log

备份配置:
=========
备份目录: $BACKUP_BASE_DIR
日志目录: $LOG_DIR
备份脚本: /usr/local/bin/mysql_backup.sh
恢复脚本: /usr/local/bin/mysql_restore.sh
配置文件: /etc/mysql-backup/mysql_backup.conf

用户账号:
=========
MySQL Root用户: root
MySQL备份用户: $MYSQL_BACKUP_USER

重要文件:
=========
- 密码文件: /root/mysql_passwords.txt
- 安装日志: $LOG_FILE
- 备份配置: /etc/mysql-backup/mysql_backup.conf
- 定时任务: /etc/cron.d/mysql-backup

定时备份计划:
=============
- 全量备份: 每周日凌晨2点
- 增量备份: 周一到周六凌晨3点
- Binlog备份: 每小时整点
- 清理任务: 每天凌晨4点

使用说明:
=========
1. 查看备份状态: /usr/local/bin/mysql_backup.sh --status
2. 手动全量备份: /usr/local/bin/mysql_backup.sh --full
3. 手动增量备份: /usr/local/bin/mysql_backup.sh --incremental
4. 列出可用备份: /usr/local/bin/mysql_restore.sh --list
5. 恢复指定备份: /usr/local/bin/mysql_restore.sh --full BACKUP_NAME

注意事项:
=========
1. 请妥善保管/root/mysql_passwords.txt中的密码信息
2. 建议定期检查备份文件的完整性
3. 根据实际需求调整备份策略和保留期限
4. 在生产环境使用前，请先在测试环境验证
5. 定期测试恢复功能以确保备份可用性

技术支持:
=========
如需技术支持，请查看以下日志文件：
- 安装日志: $LOG_FILE
- MySQL错误日志: /var/log/mysqld.log
- 备份日志: $LOG_DIR/backup.log
EOF
    
    log "INFO" "安装报告生成完成: $report_file"
}

# 函数：显示帮助信息
show_help() {
    cat << EOF
CentOS 7 MySQL 5.7 备份环境安装脚本

用法: $0 [选项]

选项:
  --install-all     完整安装（推荐）
  --install-mysql   仅安装MySQL 5.7
  --install-xtrabackup  仅安装XtraBackup
  --configure       仅配置系统参数
  --test           测试备份功能
  --help           显示帮助信息

示例:
  $0 --install-all     # 完整安装所有组件
  $0 --test           # 测试备份功能
  
注意:
  - 脚本需要root权限运行
  - 需要网络连接以下载软件包
  - 安装过程中会自动生成密码，请注意保存
EOF
}

# 主函数
main() {
    # 检查参数
    if [ $# -eq 0 ]; then
        show_help
        exit 1
    fi
    
    # 创建日志目录
    mkdir -p "$(dirname "$LOG_FILE")"
    
    log "INFO" "开始MySQL备份环境安装 - $(date)"
    
    # 基础检查
    check_privileges
    check_os
    check_network
    
    # 解析命令行参数
    case $1 in
        --install-all)
            log "INFO" "执行完整安装..."
            configure_yum_repos || exit 1
            install_system_deps || exit 1
            configure_system || exit 1
            configure_firewall || exit 1
            configure_selinux || exit 1
            install_mysql || exit 1
            configure_mysql || exit 1
            create_backup_user || exit 1
            install_xtrabackup || exit 1
            create_backup_dirs || exit 1
            install_backup_scripts || exit 1
            configure_cron_jobs || exit 1
            configure_logrotate || exit 1
            test_backup_functionality || exit 1
            generate_install_report || exit 1
            ;;
        --install-mysql)
            configure_yum_repos || exit 1
            install_mysql || exit 1
            configure_mysql || exit 1
            create_backup_user || exit 1
            ;;
        --install-xtrabackup)
            configure_yum_repos || exit 1
            install_xtrabackup || exit 1
            ;;
        --configure)
            configure_system || exit 1
            configure_firewall || exit 1
            configure_selinux || exit 1
            ;;
        --test)
            test_backup_functionality || exit 1
            ;;
        --help)
            show_help
            exit 0
            ;;
        *)
            log "ERROR" "无效参数: $1"
            show_help
            exit 1
            ;;
    esac
    
    log "INFO" "安装完成 - $(date)"
    
    # 显示重要信息
    echo
    echo "=============================================="
    echo "MySQL 5.7 备份环境安装完成！"
    echo "=============================================="
    echo "重要文件位置:"
    echo "- 密码文件: /root/mysql_passwords.txt"
    echo "- 安装报告: /root/mysql_backup_install_report.txt"
    echo "- 安装日志: $LOG_FILE"
    echo
    echo "MySQL服务状态: $(systemctl is-active mysqld)"
    echo "备份脚本位置: /usr/local/bin/mysql_backup.sh"
    echo "恢复脚本位置: /usr/local/bin/mysql_restore.sh"
    echo
    echo "请妥善保管密码文件中的认证信息！"
    echo "=============================================="
}

# 脚本入口
main "$@"