#!/bin/bash

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 全局变量
MYSQL_BASE="/usr/local"
DATA_BASE="/data/mysql"
CONFIG_BASE="/etc/mysql"
LOG_BASE="/var/log/mysql"
RUN_BASE="/var/run/mysqld"
MYSQL_USER="mysql"
MYSQL_GROUP="mysql"

# MySQL版本下载地址
MYSQL_5_6_VERSION="5.6.51"
MYSQL_5_7_VERSION="5.7.44"
MYSQL_5_6_URL="https://downloads.mysql.com/archives/get/p/23/file/mysql-${MYSQL_5_6_VERSION}-linux-glibc2.12-x86_64.tar.gz"
MYSQL_5_7_URL="https://downloads.mysql.com/archives/get/p/23/file/mysql-${MYSQL_5_7_VERSION}-linux-glibc2.12-x86_64.tar.gz"

# 端口范围
PORT_RANGE_5_6_START=3306
PORT_RANGE_5_6_END=3315
PORT_RANGE_5_7_START=3316
PORT_RANGE_5_7_END=3325

# 函数：打印带颜色的消息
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

# 函数：检查是否为root用户
check_root() {
    if [ "$EUID" -ne 0 ]; then
        print_error "请使用root用户运行此脚本"
        exit 1
    fi
}

# 函数：检查系统环境
check_system() {
    print_info "检查系统环境..."
    
    # 检查是否为CentOS/RHEL系统
    if [ ! -f /etc/redhat-release ]; then
        print_error "此脚本仅支持CentOS/RHEL系统"
        exit 1
    fi
    
    print_success "系统环境检查完成"
}

# 函数：安装依赖
install_dependencies() {
    print_info "检查并安装必要的依赖包..."
    
    local packages="libaio numactl-libs wget"
    local missing_packages=""
    
    for pkg in $packages; do
        if ! rpm -q "$pkg" &>/dev/null; then
            missing_packages="$missing_packages $pkg"
        fi
    done
    
    if [ -n "$missing_packages" ]; then
        print_info "安装缺失的依赖包:$missing_packages"
        yum install -y $missing_packages
    fi
    
    print_success "依赖包检查完成"
}

# 函数：创建MySQL用户和组
create_mysql_user() {
    if ! getent group "$MYSQL_GROUP" >/dev/null; then
        print_info "创建MySQL组..."
        groupadd "$MYSQL_GROUP"
    fi
    
    if ! getent passwd "$MYSQL_USER" >/dev/null; then
        print_info "创建MySQL用户..."
        useradd -r -g "$MYSQL_GROUP" -s /sbin/nologin "$MYSQL_USER"
    fi
}

# 函数：创建必要的目录
create_directories() {
    local version=$1
    
    # 创建版本特定的目录
    mkdir -p "${DATA_BASE}/${version}"
    mkdir -p "${CONFIG_BASE}/${version}"
    mkdir -p "${LOG_BASE}/${version}"
    mkdir -p "${RUN_BASE}"
    
    # 设置权限
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "${DATA_BASE}/${version}"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "${LOG_BASE}/${version}"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "${RUN_BASE}"
}

# 函数：显示主菜单
show_main_menu() {
    clear
    echo "======================================"
    echo "MySQL多版本多实例管理工具"
    echo "======================================"
    echo "1. 安装MySQL版本"
    echo "2. 部署新实例"
    echo "3. 管理现有实例"
    echo "4. 列出所有实例"
    echo "5. 删除实例"
    echo "6. 退出"
    echo "======================================"
}

# 函数：检查版本是否已安装
check_version_installed() {
    local version=$1
    local mysql_dir="${MYSQL_BASE}/mysql-${version}"
    
    if [ -d "$mysql_dir" ] && [ -f "$mysql_dir/bin/mysqld" ]; then
        return 0
    else
        return 1
    fi
}

# 函数：下载MySQL二进制包
download_mysql() {
    local version=$1
    local url=$2
    local filename=$(basename "$url")
    
    print_info "下载MySQL ${version}..."
    
    cd /tmp
    
    if [ -f "$filename" ]; then
        print_info "使用已存在的安装包: $filename"
    else
        wget "$url" -O "$filename"
        if [ $? -ne 0 ]; then
            print_error "下载MySQL ${version}失败"
            return 1
        fi
    fi
    
    print_success "下载完成"
    return 0
}

# 函数：安装MySQL版本
install_mysql_version() {
    local version=$1
    local url=""
    local major_version=""
    
    case $version in
        "5.6")
            url=$MYSQL_5_6_URL
            major_version="5.6"
            ;;
        "5.7")
            url=$MYSQL_5_7_URL
            major_version="5.7"
            ;;
        *)
            print_error "不支持的版本: $version"
            return 1
            ;;
    esac
    
    # 检查是否已安装
    if check_version_installed "$major_version"; then
        print_warning "MySQL ${major_version} 已经安装"
        read -p "是否重新安装？(y/n): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            return 0
        fi
    fi
    
    # 下载MySQL
    download_mysql "$major_version" "$url" || return 1
    
    # 解压安装
    print_info "解压MySQL ${major_version}到 ${MYSQL_BASE}..."
    cd "$MYSQL_BASE"
    
    local filename=$(basename "$url")
    tar -zxf "/tmp/$filename"
    
    # 创建版本目录的软链接
    local extracted_dir=$(tar -tzf "/tmp/$filename" | head -1 | cut -d'/' -f1)
    if [ -L "mysql-${major_version}" ] || [ -e "mysql-${major_version}" ]; then
        rm -rf "mysql-${major_version}"
    fi
    ln -s "$extracted_dir" "mysql-${major_version}"
    
    # 设置权限
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "mysql-${major_version}"
    
    # 创建版本特定的命令软链接
    print_info "创建版本特定的命令..."
    create_version_commands "$major_version"
    
    # 创建版本目录
    create_directories "$major_version"
    
    print_success "MySQL ${major_version} 安装完成！"
    echo
    echo "可用命令:"
    echo "  mysql${major_version} - MySQL客户端"
    echo "  mysqldump${major_version} - 数据库备份工具"
    echo "  mysqladmin${major_version} - MySQL管理工具"
    echo
}

# 函数：创建版本特定的命令
create_version_commands() {
    local version=$1
    local mysql_dir="${MYSQL_BASE}/mysql-${version}"
    local commands=("mysql" "mysqldump" "mysqladmin" "mysqlbinlog" "mysqlcheck")
    
    for cmd in "${commands[@]}"; do
        if [ -f "${mysql_dir}/bin/${cmd}" ]; then
            ln -sf "${mysql_dir}/bin/${cmd}" "/usr/bin/${cmd}${version}"
        fi
    done
}

# 函数：安装版本菜单
install_version_menu() {
    clear
    echo "======================================"
    echo "安装MySQL版本"
    echo "======================================"
    echo "1. MySQL 5.6"
    echo "2. MySQL 5.7"
    echo "3. 返回主菜单"
    echo "======================================"
    read -p "请选择 [1-3]: " choice
    
    case $choice in
        1)
            install_mysql_version "5.6"
            ;;
        2)
            install_mysql_version "5.7"
            ;;
        3)
            return
            ;;
        *)
            print_error "无效的选择"
            ;;
    esac
    
    read -p "按回车键继续..."
}

# 函数：获取版本的所有实例
get_version_instances() {
    local version=$1
    local instances=()
    
    if [ -d "${DATA_BASE}/${version}" ]; then
        for instance_dir in "${DATA_BASE}/${version}"/instance*; do
            if [ -d "$instance_dir" ]; then
                local instance_name=$(basename "$instance_dir")
                local instance_num=${instance_name#instance}
                
                # 根据版本计算端口
                local port
                if [ "$version" = "5.6" ]; then
                    port=$((PORT_RANGE_5_6_START + instance_num - 1))
                else
                    port=$((PORT_RANGE_5_7_START + instance_num - 1))
                fi
                
                # 检查服务状态
                local service_name="mysqld-${version}-${port}"
                local status="已停止"
                if systemctl is-active --quiet "$service_name" 2>/dev/null; then
                    status="运行中"
                fi
                
                instances+=("端口 ${port} (${status})")
            fi
        done
    fi
    
    printf '%s\n' "${instances[@]}"
}

# 函数：获取下一个可用端口
get_next_available_port() {
    local version=$1
    local start_port
    local end_port
    
    if [ "$version" = "5.6" ]; then
        start_port=$PORT_RANGE_5_6_START
        end_port=$PORT_RANGE_5_6_END
    else
        start_port=$PORT_RANGE_5_7_START
        end_port=$PORT_RANGE_5_7_END
    fi
    
    for ((port=start_port; port<=end_port; port++)); do
        # 检查端口是否被使用
        if ! netstat -tlnp 2>/dev/null | grep -q ":${port}\\s"; then
            # 检查是否已有该端口的实例目录
            local instance_num=$((port - start_port + 1))
            if [ ! -d "${DATA_BASE}/${version}/instance${instance_num}" ]; then
                echo $port
                return 0
            fi
        fi
    done
    
    return 1
}

# 函数：生成实例配置文件
generate_instance_config() {
    local version=$1
    local port=$2
    local instance_num=$3
    
    local config_file="${CONFIG_BASE}/${version}/my${port}.cnf"
    local data_dir="${DATA_BASE}/${version}/instance${instance_num}"
    local socket_file="/tmp/mysql-${version}-${port}.sock"
    local pid_file="${RUN_BASE}/mysqld-${version}-${port}.pid"
    local error_log="${LOG_BASE}/${version}/error-${port}.log"
    
    print_info "生成配置文件: $config_file"
    
    cat > "$config_file" << EOF
[client]
port = ${port}
socket = ${socket_file}
default-character-set = utf8mb4

[mysql]
prompt="MySQL ${version} [${port}]> "
no-auto-rehash

[mysqld]
user = ${MYSQL_USER}
basedir = ${MYSQL_BASE}/mysql-${version}
datadir = ${data_dir}
port = ${port}
socket = ${socket_file}
pid-file = ${pid_file}

character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
init_connect = 'SET NAMES utf8mb4'
skip-character-set-client-handshake

log-error = ${error_log}
slow_query_log = 1
slow_query_log_file = ${LOG_BASE}/${version}/slow-${port}.log
long_query_time = 2

EOF

    if [ "$version" = "5.7" ]; then
        echo "sql_mode = ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION" >> "$config_file"
    fi
    
    chown ${MYSQL_USER}:${MYSQL_GROUP} "$config_file"
    chmod 644 "$config_file"
}

# 函数：创建systemd服务
create_systemd_service() {
    local version=$1
    local port=$2
    
    local service_name="mysqld-${version}-${port}"
    local service_file="/etc/systemd/system/${service_name}.service"
    local config_file="${CONFIG_BASE}/${version}/my${port}.cnf"
    
    print_info "创建systemd服务: $service_name"
    
    cat > "$service_file" << EOF
[Unit]
Description=MySQL ${version} Server (Port ${port})
Documentation=man:mysqld(8)
Documentation=http://dev.mysql.com/doc/refman/en/using-systemd.html
After=network.target
After=syslog.target

[Install]
WantedBy=multi-user.target

[Service]
User=${MYSQL_USER}
Group=${MYSQL_GROUP}
Type=simple
TimeoutStartSec=300
PermissionsStartOnly=true

ExecStartPre=/bin/mkdir -p ${RUN_BASE}
ExecStartPre=/bin/chown ${MYSQL_USER}:${MYSQL_GROUP} ${RUN_BASE}
ExecStartPre=/bin/mkdir -p /tmp
ExecStartPre=/bin/chmod 1777 /tmp

ExecStart=${MYSQL_BASE}/mysql-${version}/bin/mysqld --defaults-file=${config_file}
LimitNOFILE=65535
Restart=on-failure
RestartPreventExitStatus=1
PrivateTmp=false
EOF

    systemctl daemon-reload
    systemctl enable ${service_name}
}

# 函数：初始化数据库
initialize_database() {
    local version=$1
    local port=$2
    local instance_num=$3
    
    local data_dir="${DATA_BASE}/${version}/instance${instance_num}"
    local config_file="${CONFIG_BASE}/${version}/my${port}.cnf"
    
    print_info "初始化MySQL ${version}实例 (端口: ${port})..."
    
    # 清空数据目录
    if [ -d "$data_dir" ] && [ "$(ls -A $data_dir)" ]; then
        print_warning "数据目录不为空，清理中..."
        rm -rf "$data_dir"/*
    fi
    
    # 根据版本选择初始化方法
    if [ "$version" = "5.6" ]; then
        # MySQL 5.6 使用 mysql_install_db
        "${MYSQL_BASE}/mysql-${version}/scripts/mysql_install_db" \
            --defaults-file="$config_file" \
            --basedir="${MYSQL_BASE}/mysql-${version}" \
            --datadir="$data_dir" \
            --user=$MYSQL_USER \
            --explicit_defaults_for_timestamp
    else
        # MySQL 5.7 使用 mysqld --initialize-insecure
        "${MYSQL_BASE}/mysql-${version}/bin/mysqld" \
            --defaults-file="$config_file" \
            --initialize-insecure \
            --user=$MYSQL_USER
    fi
    
    if [ $? -ne 0 ]; then
        print_error "数据库初始化失败"
        return 1
    fi
    
    print_success "数据库初始化完成（无密码）"
    return 0
}

# 函数：启动实例并设置密码
start_instance_and_set_password() {
    local version=$1
    local port=$2
    
    local service_name="mysqld-${version}-${port}"
    
    # 启动服务
    print_info "启动MySQL实例..."
    systemctl start $service_name
    
    # 等待服务启动
    print_info "等待MySQL启动..."
    local count=0
    while [ $count -lt 30 ]; do
        if "${MYSQL_BASE}/mysql-${version}/bin/mysqladmin" -h127.0.0.1 -P${port} -uroot ping &>/dev/null; then
            break
        fi
        sleep 1
        count=$((count + 1))
    done
    
    if [ $count -eq 30 ]; then
        print_error "MySQL启动超时"
        return 1
    fi
    
    print_success "MySQL实例启动成功"
    
    # 设置root密码
    echo
    print_info "现在设置root密码..."
    local password=""
    local confirm_password=""
    
    while true; do
        read -s -p "请输入新的root密码: " password
        echo
        read -s -p "确认密码: " confirm_password
        echo
        
        if [ "$password" != "$confirm_password" ]; then
            print_error "两次输入的密码不一致，请重新输入"
            continue
        fi
        
        if [ -z "$password" ]; then
            print_error "密码不能为空"
            continue
        fi
        
        break
    done
    
    # 设置密码
    if [ "$version" = "5.6" ]; then
        "${MYSQL_BASE}/mysql-${version}/bin/mysql" -h127.0.0.1 -P${port} -uroot << EOF
SET PASSWORD FOR 'root'@'localhost' = PASSWORD('${password}');
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
EOF
    else
        "${MYSQL_BASE}/mysql-${version}/bin/mysql" -h127.0.0.1 -P${port} -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '${password}';
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
EOF
    fi
    
    if [ $? -eq 0 ]; then
        print_success "密码设置成功！"
        
        # 保存密码信息
        local password_file="/root/.mysql_passwords"
        echo "MySQL ${version} - Port ${port}: ${password}" >> "$password_file"
        chmod 600 "$password_file"
        
        echo
        echo "======================================"
        echo "实例部署完成！"
        echo "连接命令: mysql${version} -h127.0.0.1 -P${port} -uroot -p"
        echo "密码已保存到: $password_file"
        echo "======================================"
    else
        print_error "密码设置失败"
        return 1
    fi
    
    return 0
}

# 函数：部署新实例
deploy_new_instance() {
    clear
    echo "======================================"
    echo "部署新实例"
    echo "======================================"
    
    # 选择版本
    echo "请选择MySQL版本:"
    echo "1. MySQL 5.6"
    echo "2. MySQL 5.7"
    echo "3. 返回主菜单"
    read -p "请选择 [1-3]: " version_choice
    
    local version
    case $version_choice in
        1) version="5.6" ;;
        2) version="5.7" ;;
        3) return ;;
        *) print_error "无效的选择"; return ;;
    esac
    
    # 检查版本是否已安装
    if ! check_version_installed "$version"; then
        print_error "MySQL ${version} 未安装，请先安装"
        read -p "按回车键继续..."
        return
    fi
    
    # 显示现有实例
    echo
    echo "当前MySQL ${version}已有实例:"
    local instances=$(get_version_instances "$version")
    if [ -z "$instances" ]; then
        echo "  (无)"
    else
        echo "$instances" | while read line; do
            echo "  - $line"
        done
    fi
    
    # 选择端口
    echo
    local suggested_port=$(get_next_available_port "$version")
    if [ -z "$suggested_port" ]; then
        print_error "没有可用的端口"
        read -p "按回车键继续..."
        return
    fi
    
    local port_start port_end
    if [ "$version" = "5.6" ]; then
        port_start=$PORT_RANGE_5_6_START
        port_end=$PORT_RANGE_5_6_END
    else
        port_start=$PORT_RANGE_5_7_START
        port_end=$PORT_RANGE_5_7_END
    fi
    
    read -p "请输入要部署的新实例端口 [${port_start}-${port_end}] (建议: ${suggested_port}): " port
    
    # 如果用户没有输入，使用建议的端口
    if [ -z "$port" ]; then
        port=$suggested_port
    fi
    
    # 验证端口
    if [ "$port" -lt "$port_start" ] || [ "$port" -gt "$port_end" ]; then
        print_error "端口必须在 ${port_start}-${port_end} 范围内"
        read -p "按回车键继续..."
        return
    fi
    
    # 检查端口是否被占用
    if netstat -tlnp 2>/dev/null | grep -q ":${port}\\s"; then
        print_error "端口 ${port} 已被占用"
        read -p "按回车键继续..."
        return
    fi
    
    # 计算实例编号
    local instance_num=$((port - port_start + 1))
    local data_dir="${DATA_BASE}/${version}/instance${instance_num}"
    
    # 检查实例是否已存在
    if [ -d "$data_dir" ]; then
        print_error "实例已存在: $data_dir"
        read -p "按回车键继续..."
        return
    fi
    
    # 开始部署
    echo
    print_info "正在部署MySQL ${version}实例 (端口: ${port})..."
    
    # 创建实例目录
    print_info "创建数据目录..."
    mkdir -p "$data_dir"
    mkdir -p "${LOG_BASE}/${version}"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "$data_dir"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "${LOG_BASE}/${version}"
    
    # 生成配置文件
    generate_instance_config "$version" "$port" "$instance_num"
    
    # 创建systemd服务
    create_systemd_service "$version" "$port"
    
    # 初始化数据库
    initialize_database "$version" "$port" "$instance_num"
    if [ $? -ne 0 ]; then
        read -p "按回车键继续..."
        return
    fi
    
    # 启动实例并设置密码
    start_instance_and_set_password "$version" "$port"
    
    read -p "按回车键继续..."
}

# 函数：管理实例菜单
manage_instance_menu() {
    clear
    echo "======================================"
    echo "实例管理"
    echo "======================================"
    echo "1. 启动实例"
    echo "2. 停止实例"
    echo "3. 重启实例"
    echo "4. 查看实例状态"
    echo "5. 修改root密码"
    echo "6. 返回主菜单"
    echo "======================================"
    read -p "请选择 [1-6]: " action_choice
    
    case $action_choice in
        1) manage_instance_action "start" ;;
        2) manage_instance_action "stop" ;;
        3) manage_instance_action "restart" ;;
        4) manage_instance_action "status" ;;
        5) change_root_password ;;
        6) return ;;
        *) print_error "无效的选择" ;;
    esac
    
    read -p "按回车键继续..."
}

# 函数：执行实例管理操作
manage_instance_action() {
    local action=$1
    
    # 选择版本
    echo
    echo "请选择版本:"
    echo "1. MySQL 5.6"
    echo "2. MySQL 5.7"
    read -p "选择: " version_choice
    
    local version
    case $version_choice in
        1) version="5.6" ;;
        2) version="5.7" ;;
        *) print_error "无效的选择"; return ;;
    esac
    
    # 显示该版本的实例
    echo
    echo "MySQL ${version} 实例列表:"
    local instances=$(get_version_instances "$version")
    if [ -z "$instances" ]; then
        echo "  (无实例)"
        return
    fi
    
    # 显示实例并构建端口列表
    local ports=()
    echo "$instances" | while read line; do
        echo "  $line"
        # 提取端口号
        if [[ $line =~ 端口[[:space:]]+([0-9]+) ]]; then
            ports+=(${BASH_REMATCH[1]})
        fi
    done
    
    # 选择端口
    echo
    read -p "请输入要${action}的端口号: " port
    
    # 验证端口
    local port_start port_end
    if [ "$version" = "5.6" ]; then
        port_start=$PORT_RANGE_5_6_START
        port_end=$PORT_RANGE_5_6_END
    else
        port_start=$PORT_RANGE_5_7_START
        port_end=$PORT_RANGE_5_7_END
    fi
    
    if [ "$port" -lt "$port_start" ] || [ "$port" -gt "$port_end" ]; then
        print_error "无效的端口号"
        return
    fi
    
    # 执行操作
    local service_name="mysqld-${version}-${port}"
    
    case $action in
        "start")
            print_info "正在启动 MySQL ${version} 端口 ${port}..."
            systemctl start $service_name
            if [ $? -eq 0 ]; then
                print_success "启动成功！"
            else
                print_error "启动失败"
            fi
            ;;
        "stop")
            print_info "正在停止 MySQL ${version} 端口 ${port}..."
            systemctl stop $service_name
            if [ $? -eq 0 ]; then
                print_success "停止成功！"
            else
                print_error "停止失败"
            fi
            ;;
        "restart")
            print_info "正在重启 MySQL ${version} 端口 ${port}..."
            systemctl restart $service_name
            if [ $? -eq 0 ]; then
                print_success "重启成功！"
            else
                print_error "重启失败"
            fi
            ;;
        "status")
            echo
            systemctl status $service_name --no-pager
            ;;
    esac
}

# 函数：修改root密码
change_root_password() {
    # 选择版本
    echo
    echo "请选择版本:"
    echo "1. MySQL 5.6"
    echo "2. MySQL 5.7"
    read -p "选择: " version_choice
    
    local version
    case $version_choice in
        1) version="5.6" ;;
        2) version="5.7" ;;
        *) print_error "无效的选择"; return ;;
    esac
    
    # 显示该版本的运行中实例
    echo
    echo "MySQL ${version} 运行中的实例:"
    local has_running=false
    
    if [ -d "${DATA_BASE}/${version}" ]; then
        for instance_dir in "${DATA_BASE}/${version}"/instance*; do
            if [ -d "$instance_dir" ]; then
                local instance_name=$(basename "$instance_dir")
                local instance_num=${instance_name#instance}
                
                # 计算端口
                local port
                if [ "$version" = "5.6" ]; then
                    port=$((PORT_RANGE_5_6_START + instance_num - 1))
                else
                    port=$((PORT_RANGE_5_7_START + instance_num - 1))
                fi
                
                # 检查服务状态
                local service_name="mysqld-${version}-${port}"
                if systemctl is-active --quiet "$service_name" 2>/dev/null; then
                    echo "  端口 ${port}"
                    has_running=true
                fi
            fi
        done
    fi
    
    if [ "$has_running" = false ]; then
        print_warning "没有运行中的实例"
        return
    fi
    
    # 选择端口
    echo
    read -p "请输入要修改密码的端口号: " port
    
    # 获取当前密码
    echo
    read -s -p "请输入当前root密码: " current_password
    echo
    
    # 测试连接
    if ! "${MYSQL_BASE}/mysql-${version}/bin/mysql" -h127.0.0.1 -P${port} -uroot -p"${current_password}" -e "SELECT 1" &>/dev/null; then
        print_error "连接失败，请检查密码是否正确"
        return
    fi
    
    # 输入新密码
    local new_password=""
    local confirm_password=""
    
    while true; do
        read -s -p "请输入新的root密码: " new_password
        echo
        read -s -p "确认密码: " confirm_password
        echo
        
        if [ "$new_password" != "$confirm_password" ]; then
            print_error "两次输入的密码不一致，请重新输入"
            continue
        fi
        
        if [ -z "$new_password" ]; then
            print_error "密码不能为空"
            continue
        fi
        
        break
    done
    
    # 修改密码
    if [ "$version" = "5.6" ]; then
        "${MYSQL_BASE}/mysql-${version}/bin/mysql" -h127.0.0.1 -P${port} -uroot -p"${current_password}" << EOF
SET PASSWORD FOR 'root'@'localhost' = PASSWORD('${new_password}');
FLUSH PRIVILEGES;
EOF
    else
        "${MYSQL_BASE}/mysql-${version}/bin/mysql" -h127.0.0.1 -P${port} -uroot -p"${current_password}" << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '${new_password}';
FLUSH PRIVILEGES;
EOF
    fi
    
    if [ $? -eq 0 ]; then
        print_success "密码修改成功！"
        
        # 更新密码文件
        local password_file="/root/.mysql_passwords"
        local temp_file="/tmp/.mysql_passwords.tmp"
        
        # 删除旧的密码记录并添加新的
        grep -v "MySQL ${version} - Port ${port}:" "$password_file" > "$temp_file" 2>/dev/null || touch "$temp_file"
        echo "MySQL ${version} - Port ${port}: ${new_password}" >> "$temp_file"
        mv "$temp_file" "$password_file"
        chmod 600 "$password_file"
    else
        print_error "密码修改失败"
    fi
}

# 函数：列出所有实例
list_all_instances() {
    clear
    echo "======================================"
    echo "所有MySQL实例"
    echo "======================================"
    
    local has_instances=false
    
    # 列出5.6实例
    if check_version_installed "5.6"; then
        echo
        echo "MySQL 5.6 实例:"
        local instances_5_6=$(get_version_instances "5.6")
        if [ -z "$instances_5_6" ]; then
            echo "  (无)"
        else
            echo "$instances_5_6" | while read line; do
                echo "  - $line"
                has_instances=true
            done
        fi
    fi
    
    # 列出5.7实例
    if check_version_installed "5.7"; then
        echo
        echo "MySQL 5.7 实例:"
        local instances_5_7=$(get_version_instances "5.7")
        if [ -z "$instances_5_7" ]; then
            echo "  (无)"
        else
            echo "$instances_5_7" | while read line; do
                echo "  - $line"
                has_instances=true
            done
        fi
    fi
    
    if [ "$has_instances" = false ]; then
        echo
        print_warning "当前没有任何MySQL实例"
    fi
    
    echo "======================================"
    read -p "按回车键继续..."
}

# 函数：删除实例
delete_instance() {
    clear
    echo "======================================"
    echo "删除实例"
    echo "======================================"
    
    # 选择版本
    echo "请选择版本:"
    echo "1. MySQL 5.6"
    echo "2. MySQL 5.7"
    echo "3. 返回主菜单"
    read -p "选择 [1-3]: " version_choice
    
    local version
    case $version_choice in
        1) version="5.6" ;;
        2) version="5.7" ;;
        3) return ;;
        *) print_error "无效的选择"; return ;;
    esac
    
    # 显示该版本的实例
    echo
    echo "MySQL ${version} 实例列表:"
    local instances=$(get_version_instances "$version")
    if [ -z "$instances" ]; then
        echo "  (无实例)"
        read -p "按回车键继续..."
        return
    fi
    
    echo "$instances" | while read line; do
        echo "  $line"
    done
    
    # 选择要删除的端口
    echo
    read -p "请输入要删除的实例端口号: " port
    
    # 验证端口
    local port_start port_end
    if [ "$version" = "5.6" ]; then
        port_start=$PORT_RANGE_5_6_START
        port_end=$PORT_RANGE_5_6_END
    else
        port_start=$PORT_RANGE_5_7_START
        port_end=$PORT_RANGE_5_7_END
    fi
    
    if [ "$port" -lt "$port_start" ] || [ "$port" -gt "$port_end" ]; then
        print_error "无效的端口号"
        read -p "按回车键继续..."
        return
    fi
    
    # 计算实例编号
    local instance_num=$((port - port_start + 1))
    local data_dir="${DATA_BASE}/${version}/instance${instance_num}"
    
    # 检查实例是否存在
    if [ ! -d "$data_dir" ]; then
        print_error "实例不存在"
        read -p "按回车键继续..."
        return
    fi
    
    # 确认删除
    echo
    print_warning "确定要删除 MySQL ${version} 端口 ${port} 的实例吗？"
    print_warning "这将删除所有数据且无法恢复！"
    read -p "输入 'YES' 确认删除: " confirm
    
    if [ "$confirm" != "YES" ]; then
        print_info "操作已取消"
        read -p "按回车键继续..."
        return
    fi
    
    # 停止服务
    local service_name="mysqld-${version}-${port}"
    print_info "停止服务..."
    systemctl stop $service_name 2>/dev/null
    systemctl disable $service_name 2>/dev/null
    
    # 删除相关文件
    print_info "删除相关文件..."
    rm -rf "$data_dir"
    rm -f "${CONFIG_BASE}/${version}/my${port}.cnf"
    rm -f "/etc/systemd/system/${service_name}.service"
    rm -f "${LOG_BASE}/${version}/error-${port}.log"
    rm -f "${LOG_BASE}/${version}/slow-${port}.log"
    
    # 重载systemd
    systemctl daemon-reload
    
    print_success "实例删除完成"
    read -p "按回车键继续..."
}

# 主函数
main() {
    # 检查权限和系统
    check_root
    check_system
    install_dependencies
    create_mysql_user
    
    # 主循环
    while true; do
        show_main_menu
        read -p "请输入选项 [1-6]: " choice
        
        case $choice in
            1)
                install_version_menu
                ;;
            2)
                deploy_new_instance
                ;;
            3)
                manage_instance_menu
                ;;
            4)
                list_all_instances
                ;;
            5)
                delete_instance
                ;;
            6)
                print_info "退出程序"
                exit 0
                ;;
            *)
                print_error "无效的选择，请重新输入"
                read -p "按回车键继续..."
                ;;
        esac
    done
}

# 执行主函数
main "$@"
