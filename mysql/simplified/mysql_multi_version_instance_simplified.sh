#!/bin/bash
set -euo pipefail

# 配置变量
MYSQL_BASE="/usr/local"
DATA_BASE="/data/mysql"
CONFIG_BASE="/etc/mysql"
LOG_BASE="/var/log/mysql"
MYSQL_USER="mysql"

# 版本信息
declare -A VERSIONS=(
    ["5.6"]="5.6.51"
    ["5.7"]="5.7.44"
)

declare -A DOWNLOAD_URLS=(
    ["5.6"]="https://downloads.mysql.com/archives/get/p/23/file/mysql-5.6.51-linux-glibc2.12-x86_64.tar.gz"
    ["5.7"]="https://downloads.mysql.com/archives/get/p/23/file/mysql-5.7.44-linux-glibc2.12-x86_64.tar.gz"
)

declare -A PORT_RANGES=(
    ["5.6_start"]=3306 ["5.6_end"]=3315
    ["5.7_start"]=3316 ["5.7_end"]=3325
)

# 统一日志函数
log() {
    echo -e "\033[0;34m[$(date +'%Y-%m-%d %H:%M:%S')] $*\033[0m"
}

# 错误处理
error() {
    echo -e "\033[0;31m[ERROR] $*\033[0m" >&2
    exit 1
}

# 检查环境
check_env() {
    [[ $EUID -ne 0 ]] && error "请使用root用户运行"
    [[ ! -f /etc/redhat-release ]] && error "仅支持CentOS/RHEL系统"
    
    # 安装依赖
    yum install -y libaio numactl-libs wget &>/dev/null || true
    
    # 创建用户
    id mysql &>/dev/null || useradd -r -s /sbin/nologin mysql
}

# 检查版本是否已安装
is_version_installed() {
    local version=$1
    [[ -d "$MYSQL_BASE/mysql-$version" && -f "$MYSQL_BASE/mysql-$version/bin/mysqld" ]]
}

# 安装MySQL版本
install_version() {
    local version=$1
    
    is_version_installed "$version" && { log "MySQL $version 已安装"; return 0; }
    
    log "安装 MySQL $version..."
    
    # 下载
    local url="${DOWNLOAD_URLS[$version]}"
    local filename=$(basename "$url")
    
    cd /tmp
    [[ ! -f "$filename" ]] && wget "$url" -O "$filename"
    
    # 解压安装
    cd "$MYSQL_BASE"
    tar -zxf "/tmp/$filename"
    
    local extracted_dir=$(tar -tzf "/tmp/$filename" | head -1 | cut -d'/' -f1)
    [[ -L "mysql-$version" ]] && rm -f "mysql-$version"
    ln -s "$extracted_dir" "mysql-$version"
    chown -R mysql:mysql "mysql-$version"
    
    # 创建版本命令
    for cmd in mysql mysqldump mysqladmin; do
        ln -sf "$MYSQL_BASE/mysql-$version/bin/$cmd" "/usr/bin/${cmd}${version}"
    done
    
    # 创建目录
    mkdir -p "$DATA_BASE/$version" "$CONFIG_BASE/$version" "$LOG_BASE/$version"
    chown -R mysql:mysql "$DATA_BASE/$version" "$LOG_BASE/$version"
    
    log "MySQL $version 安装完成"
}

# 获取下一个可用端口
get_next_port() {
    local version=$1
    local start=${PORT_RANGES["${version}_start"]}
    local end=${PORT_RANGES["${version}_end"]}
    
    for ((port=start; port<=end; port++)); do
        if ! netstat -tlnp 2>/dev/null | grep -q ":${port}\\s" && \
           [[ ! -d "$DATA_BASE/$version/instance$((port-start+1))" ]]; then
            echo $port
            return 0
        fi
    done
    return 1
}

# 生成配置文件
gen_config() {
    local version=$1 port=$2 instance_num=$3
    
    cat > "$CONFIG_BASE/$version/my${port}.cnf" << EOF
[client]
socket = /tmp/mysql-${version}-${port}.sock

[mysqld]
user = mysql
basedir = $MYSQL_BASE/mysql-$version
datadir = $DATA_BASE/$version/instance$instance_num
port = $port
socket = /tmp/mysql-${version}-${port}.sock
pid-file = /var/run/mysqld/mysqld-${version}-${port}.pid

character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
skip-name-resolve

log-error = $LOG_BASE/$version/error-${port}.log
slow_query_log = 1
slow_query_log_file = $LOG_BASE/$version/slow-${port}.log
long_query_time = 2

max_connections = 500
innodb_buffer_pool_size = 512M
innodb_log_file_size = 128M
innodb_flush_log_at_trx_commit = 1
innodb_file_per_table = 1

explicit_defaults_for_timestamp = 1
EOF

    [[ "$version" == "5.7" ]] && echo "sql_mode = STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION" >> "$CONFIG_BASE/$version/my${port}.cnf"
    
    chmod 644 "$CONFIG_BASE/$version/my${port}.cnf"
}

# 创建服务
create_service() {
    local version=$1 port=$2
    
    cat > /etc/systemd/system/mysqld-${version}-${port}.service << EOF
[Unit]
Description=MySQL $version Server (Port $port)
After=network.target

[Service]
Type=simple
User=mysql
Group=mysql
ExecStartPre=/bin/mkdir -p /var/run/mysqld /tmp
ExecStartPre=/bin/chown mysql:mysql /var/run/mysqld
ExecStart=$MYSQL_BASE/mysql-$version/bin/mysqld --defaults-file=$CONFIG_BASE/$version/my${port}.cnf
LimitNOFILE=65535
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable mysqld-${version}-${port}
}

# 部署实例
deploy_instance() {
    local version=$1
    
    is_version_installed "$version" || error "请先安装 MySQL $version"
    
    local port=$(get_next_port "$version")
    [[ -z "$port" ]] && error "没有可用端口"
    
    local start=${PORT_RANGES["${version}_start"]}
    local instance_num=$((port - start + 1))
    
    log "部署 MySQL $version 实例 (端口: $port)..."
    
    # 创建目录
    mkdir -p "$DATA_BASE/$version/instance$instance_num"
    chown -R mysql:mysql "$DATA_BASE/$version/instance$instance_num"
    
    # 生成配置
    gen_config "$version" "$port" "$instance_num"
    
    # 创建服务
    create_service "$version" "$port"
    
    # 初始化数据库
    log "初始化数据库..."
    if [[ "$version" == "5.6" ]]; then
        "$MYSQL_BASE/mysql-$version/scripts/mysql_install_db" \
            --defaults-file="$CONFIG_BASE/$version/my${port}.cnf" \
            --basedir="$MYSQL_BASE/mysql-$version" \
            --datadir="$DATA_BASE/$version/instance$instance_num" \
            --user=mysql &>/dev/null
    else
        "$MYSQL_BASE/mysql-$version/bin/mysqld" \
            --defaults-file="$CONFIG_BASE/$version/my${port}.cnf" \
            --initialize-insecure --user=mysql &>/dev/null
    fi
    
    # 启动服务
    systemctl start mysqld-${version}-${port}
    
    # 等待启动
    for i in {1..30}; do
        "$MYSQL_BASE/mysql-$version/bin/mysqladmin" -h127.0.0.1 -P${port} -uroot ping &>/dev/null && break
        sleep 1
    done
    
    # 设置密码
    read -s -p "设置root密码: " password
    echo
    
    if [[ "$version" == "5.6" ]]; then
        "$MYSQL_BASE/mysql-$version/bin/mysql" -h127.0.0.1 -P${port} -uroot << EOF
SET PASSWORD FOR 'root'@'localhost' = PASSWORD('$password');
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
EOF
    else
        "$MYSQL_BASE/mysql-$version/bin/mysql" -h127.0.0.1 -P${port} -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$password';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
EOF
    fi
    
    # 保存密码
    echo "MySQL $version - Port $port: $password" >> /root/.mysql_passwords
    chmod 600 /root/.mysql_passwords
    
    log "实例部署完成！连接: mysql${version} -h127.0.0.1 -P${port} -uroot -p"
}

# 列出实例
list_instances() {
    echo "MySQL 实例列表:"
    echo
    
    for version in "${!VERSIONS[@]}"; do
        is_version_installed "$version" || continue
        
        echo "MySQL $version:"
        local start=${PORT_RANGES["${version}_start"]}
        local end=${PORT_RANGES["${version}_end"]}
        local found=false
        
        for ((port=start; port<=end; port++)); do
            local instance_num=$((port - start + 1))
            if [[ -d "$DATA_BASE/$version/instance$instance_num" ]]; then
                local status="已停止"
                systemctl is-active --quiet "mysqld-${version}-${port}" && status="运行中"
                echo "  端口 $port ($status)"
                found=true
            fi
        done
        
        [[ "$found" == "false" ]] && echo "  (无实例)"
        echo
    done
}

# 管理实例
manage_instance() {
    local action=$1 version=$2 port=$3
    local service="mysqld-${version}-${port}"
    
    case $action in
        start|stop|restart)
            log "${action} MySQL $version 端口 $port..."
            systemctl $action $service
            ;;
        status)
            systemctl status $service --no-pager
            ;;
        remove)
            read -p "确定删除？输入 YES 确认: " confirm
            [[ "$confirm" != "YES" ]] && { log "已取消"; return; }
            
            systemctl stop $service 2>/dev/null
            systemctl disable $service 2>/dev/null
            
            local start=${PORT_RANGES["${version}_start"]}
            local instance_num=$((port - start + 1))
            
            rm -rf "$DATA_BASE/$version/instance$instance_num"
            rm -f "$CONFIG_BASE/$version/my${port}.cnf"
            rm -f "/etc/systemd/system/$service.service"
            rm -f "$LOG_BASE/$version/error-${port}.log"
            rm -f "$LOG_BASE/$version/slow-${port}.log"
            
            systemctl daemon-reload
            log "实例已删除"
            ;;
    esac
}

# 显示菜单
show_menu() {
    cat << EOF

MySQL 多版本多实例管理
====================
1. 安装 MySQL 版本
2. 部署新实例
3. 列出所有实例
4. 管理实例
5. 退出
====================
EOF
}

# 主函数
main() {
    check_env
    
    while true; do
        show_menu
        read -p "选择操作 [1-5]: " choice
        
        case $choice in
            1)
                echo "1) MySQL 5.6  2) MySQL 5.7"
                read -p "选择版本: " v
                case $v in
                    1) install_version "5.6" ;;
                    2) install_version "5.7" ;;
                    *) log "无效选择" ;;
                esac
                ;;
            2)
                echo "1) MySQL 5.6  2) MySQL 5.7"
                read -p "选择版本: " v
                case $v in
                    1) deploy_instance "5.6" ;;
                    2) deploy_instance "5.7" ;;
                    *) log "无效选择" ;;
                esac
                ;;
            3)
                list_instances
                ;;
            4)
                echo "操作: 1)start 2)stop 3)restart 4)status 5)remove"
                read -p "选择: " action_choice
                
                local action=""
                case $action_choice in
                    1) action="start" ;;
                    2) action="stop" ;;
                    3) action="restart" ;;
                    4) action="status" ;;
                    5) action="remove" ;;
                    *) log "无效选择"; continue ;;
                esac
                
                read -p "输入版本 (5.6/5.7): " version
                read -p "输入端口: " port
                
                manage_instance "$action" "$version" "$port"
                ;;
            5)
                log "退出"
                exit 0
                ;;
            *)
                log "无效选择"
                ;;
        esac
        
        read -p "按回车继续..."
    done
}

# 命令行模式
if [[ $# -gt 0 ]]; then
    case $1 in
        install)
            check_env
            install_version "$2"
            ;;
        deploy)
            check_env
            deploy_instance "$2"
            ;;
        list)
            list_instances
            ;;
        *)
            echo "用法: $0 [install VERSION|deploy VERSION|list]"
            echo "      $0  # 交互式菜单"
            exit 1
            ;;
    esac
else
    main
fi