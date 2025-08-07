#!/bin/bash
set -euo pipefail

# 配置变量
MYSQL_PREFIX="/usr/local/mysql"
BASE_DIR="/data/mysql"
CONFIG_DIR="/etc/mysql"
PASSWORD="Aa123456="
DEFAULT_INSTANCES=3
START_PORT=3306

# 统一日志函数
log() {
    echo -e "\033[0;34m[$(date +'%Y-%m-%d %H:%M:%S')] $*\033[0m"
}

# 使用帮助
usage() {
    cat << EOF
使用: $0 [选项]

选项:
  -n NUM      实例数量 (默认: $DEFAULT_INSTANCES)
  -p PORT     起始端口 (默认: $START_PORT)
  -a ACTION   操作: deploy|list|start|stop|restart|status|remove
  -i ID       实例ID或'all' (用于管理操作)
  -P PORT     指定端口号 (用于管理操作)
  -h          显示帮助

示例:
  $0 -n 3                    # 部署3个实例
  $0 -a list                 # 列出所有实例
  $0 -a start -i 1           # 启动实例1
  $0 -a stop -P 3307         # 停止端口3307的实例
  $0 -a remove -i all        # 删除所有实例
EOF
}

# 检查环境
check_env() {
    [[ $EUID -ne 0 ]] && { log "请使用root用户运行"; exit 1; }
    [[ ! -f "$MYSQL_PREFIX/bin/mysqld" ]] && { log "MySQL未安装"; exit 1; }
    id mysql &>/dev/null || { log "MySQL用户不存在"; exit 1; }
    
    mkdir -p "$CONFIG_DIR" "$BASE_DIR" /var/log/mysql /var/run/mysqld
}

# 计算内存分配
calc_memory() {
    local instances=$1
    local total_mem=$(free -m | awk '/^Mem:/{print $2}')
    local buffer_size=$((total_mem * 80 / 100 / instances * 60 / 100))
    echo $buffer_size
}

# 生成配置文件
gen_config() {
    local id=$1 port=$2 buffer_size=$3
    
    cat > "$CONFIG_DIR/my${port}.cnf" << EOF
[client]
socket = /tmp/mysql${port}.sock

[mysqld]
user = mysql
basedir = $MYSQL_PREFIX
datadir = $BASE_DIR/instance${id}
port = ${port}
socket = /tmp/mysql${port}.sock
pid-file = /var/run/mysqld/mysqld${port}.pid
server-id = ${id}${port}

character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
skip-name-resolve

max_connections = 500
log-error = /var/log/mysql/instance${id}/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/instance${id}/slow.log
long_query_time = 2

log-bin = /var/log/mysql/instance${id}/mysql-bin
binlog_format = ROW
expire_logs_days = 7

innodb_buffer_pool_size = ${buffer_size}M
innodb_log_file_size = 128M
innodb_flush_log_at_trx_commit = 1
innodb_file_per_table = 1
EOF
    
    chmod 644 "$CONFIG_DIR/my${port}.cnf"
}

# 创建服务
create_service() {
    local id=$1 port=$2
    
    cat > /etc/systemd/system/mysqld${port}.service << EOF
[Unit]
Description=MySQL Instance ${id} (Port ${port})
After=network.target

[Service]
Type=simple
User=mysql
Group=mysql
ExecStartPre=/bin/mkdir -p /var/run/mysqld /tmp/mysql${port}
ExecStartPre=/bin/chown mysql:mysql /var/run/mysqld /tmp/mysql${port}
ExecStart=$MYSQL_PREFIX/bin/mysqld --defaults-file=$CONFIG_DIR/my${port}.cnf
Restart=on-failure
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable mysqld${port}
}

# 初始化实例
init_instance() {
    local id=$1 port=$2
    
    # 创建目录
    for dir in "$BASE_DIR/instance${id}" "/var/log/mysql/instance${id}"; do
        mkdir -p "$dir" && chown -R mysql:mysql "$dir"
    done
    
    # 初始化数据库
    "$MYSQL_PREFIX/bin/mysqld" --defaults-file="$CONFIG_DIR/my${port}.cnf" \
        --initialize-insecure --user=mysql &>/dev/null
    
    # 启动实例
    systemctl start mysqld${port}
    
    # 等待启动
    for i in {1..30}; do
        "$MYSQL_PREFIX/bin/mysqladmin" --defaults-file="$CONFIG_DIR/my${port}.cnf" \
            -uroot ping &>/dev/null && break
        sleep 1
    done
    
    # 设置密码
    "$MYSQL_PREFIX/bin/mysql" --defaults-file="$CONFIG_DIR/my${port}.cnf" -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '$PASSWORD';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
EOF
}

# 部署实例
deploy() {
    local instances=${1:-$DEFAULT_INSTANCES}
    local start_port=${2:-$START_PORT}
    local buffer_size=$(calc_memory $instances)
    
    log "部署 $instances 个MySQL实例..."
    log "每个实例Buffer Pool: ${buffer_size}M"
    
    for ((i=1; i<=instances; i++)); do
        local port=$((start_port + i - 1))
        
        # 检查端口
        netstat -tlnp 2>/dev/null | grep -q ":${port}\\s" && {
            log "端口 $port 已占用，跳过"
            continue
        }
        
        log "部署实例$i (端口: $port)..."
        gen_config $i $port $buffer_size
        create_service $i $port
        init_instance $i $port
        log "实例$i 部署完成"
    done
    
    show_info $instances $start_port
}

# 显示信息
show_info() {
    local instances=$1 start_port=$2
    
    cat << EOF

========================================
MySQL多实例部署完成！
========================================
配置目录: $CONFIG_DIR
数据目录: $BASE_DIR
root密码: $PASSWORD
========================================
实例信息:
EOF
    
    for ((i=1; i<=instances; i++)); do
        local port=$((start_port + i - 1))
        echo "  实例$i: 端口 $port, 服务 mysqld$port"
        echo "    连接: mysql -h127.0.0.1 -P$port -uroot -p"
    done
    
    echo "========================================"
}

# 列出实例
list_instances() {
    log "MySQL实例列表:"
    echo
    
    for config in $CONFIG_DIR/my*.cnf; do
        [[ -f "$config" ]] || continue
        
        local port=$(basename "$config" | sed 's/my\([0-9]*\)\.cnf/\1/')
        local datadir=$(grep "^datadir" "$config" | cut -d= -f2 | tr -d ' ')
        local id=$(basename "$datadir" | sed 's/instance//')
        
        echo "实例$id (端口: $port)"
        if systemctl is-active --quiet mysqld${port}; then
            echo "  状态: 运行中"
        else
            echo "  状态: 已停止"
        fi
    done
}

# 管理实例
manage() {
    local action=$1 target=$2 type=$3
    
    # 确定要操作的服务
    local services=""
    if [[ "$type" == "id" ]]; then
        if [[ "$target" == "all" ]]; then
            services=$(systemctl list-units --type=service | grep "^mysqld[0-9]" | awk '{print $1}')
        else
            # 通过ID查找端口
            for config in $CONFIG_DIR/my*.cnf; do
                [[ -f "$config" ]] || continue
                local datadir=$(grep "^datadir" "$config" | cut -d= -f2 | tr -d ' ')
                local id=$(basename "$datadir" | sed 's/instance//')
                if [[ "$id" == "$target" ]]; then
                    local port=$(basename "$config" | sed 's/my\([0-9]*\)\.cnf/\1/')
                    services="mysqld${port}.service"
                    break
                fi
            done
        fi
    else
        # 直接使用端口
        services="mysqld${target}.service"
    fi
    
    [[ -z "$services" ]] && { log "未找到指定的实例"; return 1; }
    
    # 执行操作
    for service in $services; do
        case $action in
            start|stop|restart)
                log "${action} $service..."
                systemctl $action $service
                ;;
            status)
                systemctl status $service --no-pager
                ;;
        esac
    done
}

# 删除实例
remove() {
    local target=$1 type=$2
    
    read -p "确定要删除吗？输入 'YES' 确认: " confirm
    [[ "$confirm" != "YES" ]] && { log "操作已取消"; return; }
    
    if [[ "$type" == "id" && "$target" == "all" ]]; then
        # 删除所有实例
        systemctl stop 'mysqld*.service' 2>/dev/null
        rm -rf $BASE_DIR/instance* /var/log/mysql/instance*
        rm -f $CONFIG_DIR/my*.cnf /etc/systemd/system/mysqld*.service
    else
        # 删除指定实例
        local port=""
        if [[ "$type" == "id" ]]; then
            # 通过ID查找端口
            for config in $CONFIG_DIR/my*.cnf; do
                [[ -f "$config" ]] || continue
                local datadir=$(grep "^datadir" "$config" | cut -d= -f2 | tr -d ' ')
                local id=$(basename "$datadir" | sed 's/instance//')
                if [[ "$id" == "$target" ]]; then
                    port=$(basename "$config" | sed 's/my\([0-9]*\)\.cnf/\1/')
                    break
                fi
            done
        else
            port=$target
        fi
        
        [[ -z "$port" ]] && { log "未找到指定的实例"; return 1; }
        
        systemctl stop mysqld${port} 2>/dev/null
        systemctl disable mysqld${port} 2>/dev/null
        
        # 获取实例ID
        local config="$CONFIG_DIR/my${port}.cnf"
        if [[ -f "$config" ]]; then
            local datadir=$(grep "^datadir" "$config" | cut -d= -f2 | tr -d ' ')
            local id=$(basename "$datadir" | sed 's/instance//')
            rm -rf "$datadir" "/var/log/mysql/instance${id}"
        fi
        
        rm -f "$config" "/etc/systemd/system/mysqld${port}.service"
    fi
    
    systemctl daemon-reload
    log "删除完成"
}

# 主函数
main() {
    local instances=$DEFAULT_INSTANCES
    local start_port=$START_PORT
    local action="" target="" target_type=""
    
    # 解析参数
    while getopts "n:p:a:i:P:h" opt; do
        case $opt in
            n) instances=$OPTARG ;;
            p) start_port=$OPTARG ;;
            a) action=$OPTARG ;;
            i) target=$OPTARG; target_type="id" ;;
            P) target=$OPTARG; target_type="port" ;;
            h) usage; exit 0 ;;
            *) usage; exit 1 ;;
        esac
    done
    
    check_env
    
    # 执行操作
    case "${action:-deploy}" in
        deploy)
            deploy $instances $start_port
            ;;
        list)
            list_instances
            ;;
        start|stop|restart|status)
            [[ -z "$target" ]] && { log "请指定实例ID(-i)或端口(-P)"; exit 1; }
            manage $action $target $target_type
            ;;
        remove)
            [[ -z "$target" ]] && { log "请指定实例ID(-i)或端口(-P)"; exit 1; }
            remove $target $target_type
            ;;
        *)
            log "未知操作: $action"
            usage
            exit 1
            ;;
    esac
}

# 执行
main "$@"