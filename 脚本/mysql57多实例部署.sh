#!/bin/bash

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 全局变量
MYSQL_PREFIX="/usr/local/mysql"
MYSQL_USER="mysql"
MYSQL_GROUP="mysql"
BASE_DATA_DIR="/data/mysql"
BASE_LOG_DIR="/var/log/mysql"
BASE_RUN_DIR="/var/run/mysqld"
CONFIG_DIR="/etc/mysql"
DEFAULT_PASSWORD="Aa123456="
LOG_FILE="/tmp/mysql_multi_instance_$(date +%Y%m%d_%H%M%S).log"

# 默认配置
DEFAULT_INSTANCES=3
DEFAULT_START_PORT=3306
PORT_INCREMENT=1

# 实际使用的变量
INSTANCES=$DEFAULT_INSTANCES
START_PORT=$DEFAULT_START_PORT
ACTION=""
INSTANCE_ID=""
TARGET_PORT=""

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

# 函数：显示使用帮助
show_usage() {
    cat << EOF
使用方法:
    $0 [选项]

选项:
    -n, --instances NUM     要部署的实例数量 (默认: $DEFAULT_INSTANCES)
    -p, --start-port PORT   起始端口号 (默认: $DEFAULT_START_PORT)
    -a, --action ACTION     管理操作: deploy|list|start|stop|restart|status|remove
    -i, --instance ID       实例ID (1,2,3...) 或 'all' 对所有实例操作 (仅用于启动/停止/重启/状态)
    -P, --port PORT         指定端口号进行管理操作
    -h, --help             显示此帮助信息

示例:
    # 部署3个MySQL实例
    $0 -n 3
    
    # 部署5个实例，从端口3310开始
    $0 -n 5 -p 3310
    
    # 列出所有实例
    $0 -a list
    
    # 使用实例ID启动实例
    $0 -a start -i 1
    
    # 使用端口号启动实例
    $0 -a start -P 3306
    
    # 删除指定端口的实例
    $0 -a remove -P 3307
    
    # 删除所有实例
    $0 -a remove -i all
    
    # 停止所有实例
    $0 -a stop -i all
    
    # 查看指定端口的实例状态
    $0 -a status -P 3308

EOF
}

# 函数：解析命令行参数
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -n|--instances)
                INSTANCES="$2"
                shift 2
                ;;
            -p|--start-port)
                START_PORT="$2"
                shift 2
                ;;
            -a|--action)
                ACTION="$2"
                shift 2
                ;;
            -i|--instance)
                INSTANCE_ID="$2"
                shift 2
                ;;
            -P|--port)
                TARGET_PORT="$2"
                shift 2
                ;;
            -h|--help)
                show_usage
                exit 0
                ;;
            *)
                error "未知选项: $1"
                show_usage
                exit 1
                ;;
        esac
    done
}

# 函数：检查前置条件
check_prerequisites() {
    info "检查前置条件..."
    
    # 检查是否为root用户
    if [ "$EUID" -ne 0 ]; then
        error "请使用root用户运行此脚本"
        exit 1
    fi
    
    # 检查MySQL是否已安装
    if [ ! -d "$MYSQL_PREFIX" ] || [ ! -f "$MYSQL_PREFIX/bin/mysqld" ]; then
        error "MySQL未安装或安装路径不正确: $MYSQL_PREFIX"
        error "请先运行 mysql57_centos7_install.sh 安装MySQL"
        exit 1
    fi
    
    # 检查MySQL用户是否存在
    if ! id "$MYSQL_USER" &>/dev/null; then
        error "MySQL用户不存在: $MYSQL_USER"
        exit 1
    fi
    
    # 创建必要的目录
    mkdir -p "$CONFIG_DIR"
    mkdir -p "$BASE_DATA_DIR"
    mkdir -p "$BASE_LOG_DIR"
    mkdir -p "$BASE_RUN_DIR"
    
    success "前置条件检查完成"
}

# 函数：检查端口是否可用
check_port_available() {
    local port=$1
    if netstat -tlnp 2>/dev/null | grep -q ":${port}\\s"; then
        return 1
    fi
    return 0
}

# 函数：获取系统内存信息
get_system_memory() {
    local total_mem=$(free -m | awk '/^Mem:/{print $2}')
    echo $total_mem
}

# 函数：计算每个实例的内存分配
calculate_instance_memory() {
    local total_mem=$(get_system_memory)
    local instance_count=$1
    
    # 为系统保留20%的内存
    local available_mem=$((total_mem * 80 / 100))
    
    # 每个实例分配的内存
    local instance_mem=$((available_mem / instance_count))
    
    # InnoDB Buffer Pool 占实例内存的60%
    local buffer_pool_size=$((instance_mem * 60 / 100))
    
    echo $buffer_pool_size
}

# 函数：创建实例目录
create_instance_directories() {
    local instance_id=$1
    local port=$2
    
    info "创建实例${instance_id}的目录..."
    
    # 数据目录
    local data_dir="${BASE_DATA_DIR}/instance${instance_id}"
    mkdir -p "$data_dir"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "$data_dir"
    
    # 日志目录
    local log_dir="${BASE_LOG_DIR}/instance${instance_id}"
    mkdir -p "$log_dir"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "$log_dir"
    
    # 临时目录
    local tmp_dir="/tmp/mysql${port}"
    mkdir -p "$tmp_dir"
    chown -R ${MYSQL_USER}:${MYSQL_GROUP} "$tmp_dir"
    
    success "实例${instance_id}目录创建完成"
}

# 函数：生成实例配置文件
generate_instance_config() {
    local instance_id=$1
    local port=$2
    local buffer_pool_size=$3
    
    info "生成实例${instance_id}的配置文件..."
    
    local config_file="${CONFIG_DIR}/my${port}.cnf"
    local data_dir="${BASE_DATA_DIR}/instance${instance_id}"
    local log_dir="${BASE_LOG_DIR}/instance${instance_id}"
    local socket_file="/tmp/mysql${port}.sock"
    local pid_file="${BASE_RUN_DIR}/mysqld${port}.pid"
    
    cat > "$config_file" << EOF
[client]
port = ${port}
socket = ${socket_file}
default-character-set = utf8mb4

[mysql]
prompt="MySQL Instance${instance_id} [\\d]> "
no-auto-rehash

[mysqld]
user = ${MYSQL_USER}
basedir = ${MYSQL_PREFIX}
datadir = ${data_dir}
port = ${port}
socket = ${socket_file}
pid-file = ${pid_file}
character-set-server = utf8mb4
collation-server = utf8mb4_general_ci
init_connect = 'SET NAMES utf8mb4'
skip-character-set-client-handshake
skip-name-resolve

server-id = ${instance_id}${port}

max_connections = 500
max_connect_errors = 1000
max_allowed_packet = 64M
connect_timeout = 20

log-error = ${log_dir}/error.log
slow_query_log = 1
slow_query_log_file = ${log_dir}/slow.log
long_query_time = 2
log_queries_not_using_indexes = 1

log-bin = ${log_dir}/mysql-bin
binlog_format = ROW
expire_logs_days = 7
max_binlog_size = 256M
binlog_cache_size = 2M
sync_binlog = 1


tmpdir = /tmp/mysql${port}
EOF

    chown ${MYSQL_USER}:${MYSQL_GROUP} "$config_file"
    chmod 644 "$config_file"
    
    success "实例${instance_id}配置文件生成完成"
}

# 函数：创建systemd服务文件
create_systemd_service() {
    local instance_id=$1
    local port=$2
    
    info "创建实例${instance_id}的systemd服务..."
    
    local service_name="mysqld${port}"
    local service_file="/etc/systemd/system/${service_name}.service"
    local config_file="${CONFIG_DIR}/my${port}.cnf"
    local pid_file="${BASE_RUN_DIR}/mysqld${port}.pid"
    
    cat > "$service_file" << EOF
[Unit]
Description=MySQL Server Instance ${instance_id} (Port ${port})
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
TimeoutStopSec=300
PermissionsStartOnly=true

# 启动前的准备
ExecStartPre=/bin/mkdir -p ${BASE_RUN_DIR}
ExecStartPre=/bin/chown ${MYSQL_USER}:${MYSQL_GROUP} ${BASE_RUN_DIR}
ExecStartPre=/bin/chmod 755 ${BASE_RUN_DIR}
ExecStartPre=/bin/mkdir -p /tmp/mysql${port}
ExecStartPre=/bin/chown ${MYSQL_USER}:${MYSQL_GROUP} /tmp/mysql${port}

# 启动命令
ExecStart=${MYSQL_PREFIX}/bin/mysqld --defaults-file=${config_file}

# 停止命令
ExecStop=${MYSQL_PREFIX}/bin/mysqladmin --defaults-file=${config_file} shutdown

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
    systemctl enable ${service_name}.service
    
    success "实例${instance_id}的systemd服务创建完成"
}

# 函数：初始化实例
initialize_instance() {
    local instance_id=$1
    local port=$2
    
    info "初始化实例${instance_id}..."
    
    local config_file="${CONFIG_DIR}/my${port}.cnf"
    local data_dir="${BASE_DATA_DIR}/instance${instance_id}"
    
    # 清空数据目录
    if [ -d "$data_dir" ] && [ "$(ls -A $data_dir)" ]; then
        warning "数据目录不为空，清理中..."
        rm -rf "$data_dir"/*
    fi
    
    # 初始化数据库
    "$MYSQL_PREFIX/bin/mysqld" --defaults-file="$config_file" --initialize-insecure --user=$MYSQL_USER >> "$LOG_FILE" 2>&1
    check_result "初始化实例${instance_id}数据库"
    
    # 启动MySQL服务
    info "启动实例${instance_id}..."
    systemctl start mysqld${port}
    check_result "启动实例${instance_id}"
    
    # 等待MySQL启动完成
    info "等待实例${instance_id}启动..."
    local count=0
    while [ $count -lt 30 ]; do
        if "$MYSQL_PREFIX/bin/mysqladmin" --defaults-file="$config_file" -uroot ping &>/dev/null; then
            break
        fi
        sleep 1
        count=$((count + 1))
    done
    
    if [ $count -eq 30 ]; then
        error "实例${instance_id}启动超时"
        return 1
    fi
    
    # 设置root密码
    info "设置实例${instance_id}的root密码..."
    "$MYSQL_PREFIX/bin/mysql" --defaults-file="$config_file" -uroot << EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DEFAULT_PASSWORD}';
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
EOF
    
    check_result "设置实例${instance_id}的root密码"
    
    success "实例${instance_id}初始化完成"
}

# 函数：部署多实例
deploy_instances() {
    info "开始部署${INSTANCES}个MySQL实例..."
    
    # 计算每个实例的内存分配
    local buffer_pool_size=$(calculate_instance_memory $INSTANCES)
    info "每个实例分配的InnoDB Buffer Pool大小: ${buffer_pool_size}M"
    
    for ((i=1; i<=$INSTANCES; i++)); do
        local port=$((START_PORT + (i - 1) * PORT_INCREMENT))
        
        info "========================================"
        info "部署实例${i} (端口: ${port})"
        info "========================================"
        
        # 检查端口是否可用
        if ! check_port_available $port; then
            error "端口${port}已被占用"
            continue
        fi
        
        # 创建实例目录
        create_instance_directories $i $port
        
        # 生成配置文件
        generate_instance_config $i $port $buffer_pool_size
        
        # 创建systemd服务
        create_systemd_service $i $port
        
        # 初始化实例
        initialize_instance $i $port
        
        success "实例${i}部署完成"
        echo
    done
    
    success "所有实例部署完成！"
    show_instance_info
}

# 函数：显示实例信息
show_instance_info() {
    echo
    echo "========================================"
    echo -e "${GREEN}MySQL多实例部署信息${NC}"
    echo "========================================"
    echo "MySQL安装路径: $MYSQL_PREFIX"
    echo "配置文件目录: $CONFIG_DIR"
    echo "数据目录: $BASE_DATA_DIR"
    echo "日志目录: $BASE_LOG_DIR"
    echo "默认root密码: $DEFAULT_PASSWORD"
    echo "========================================"
    echo "实例信息:"
    
    for ((i=1; i<=$INSTANCES; i++)); do
        local port=$((START_PORT + (i - 1) * PORT_INCREMENT))
        echo "  实例${i}:"
        echo "    端口: ${port}"
        echo "    配置文件: ${CONFIG_DIR}/my${port}.cnf"
        echo "    数据目录: ${BASE_DATA_DIR}/instance${i}"
        echo "    Socket: /tmp/mysql${port}.sock"
        echo "    服务名: mysqld${port}"
        echo "    连接命令: mysql -h127.0.0.1 -P${port} -uroot -p"
    done
    
    echo "========================================"
    echo "管理命令:"
    echo "  启动实例: systemctl start mysqld<port>"
    echo "  停止实例: systemctl stop mysqld<port>"
    echo "  重启实例: systemctl restart mysqld<port>"
    echo "  查看状态: systemctl status mysqld<port>"
    echo "========================================"
}

# 函数：获取实例的实际端口
get_instance_port() {
    local instance_id=$1
    
    # 查找该实例的配置文件
    local data_dir="${BASE_DATA_DIR}/instance${instance_id}"
    if [ ! -d "$data_dir" ]; then
        return 1
    fi
    
    # 查找对应的配置文件
    for config_file in ${CONFIG_DIR}/my*.cnf; do
        if [ -f "$config_file" ]; then
            local config_datadir=$(grep "^datadir" "$config_file" 2>/dev/null | awk -F'=' '{print $2}' | tr -d ' ')
            if [ "$config_datadir" = "$data_dir" ]; then
                # 从配置文件中获取端口
                local port=$(grep "^port" "$config_file" | grep -v "^#" | head -1 | awk -F'=' '{print $2}' | tr -d ' ')
                if [ -n "$port" ]; then
                    echo "$port"
                    return 0
                fi
            fi
        fi
    done
    
    return 1
}

# 函数：通过端口获取实例ID
get_instance_id_by_port() {
    local target_port=$1
    
    # 检查配置文件是否存在
    local config_file="${CONFIG_DIR}/my${target_port}.cnf"
    if [ ! -f "$config_file" ]; then
        return 1
    fi
    
    # 从配置文件中获取数据目录
    local data_dir=$(grep "^datadir" "$config_file" 2>/dev/null | awk -F'=' '{print $2}' | tr -d ' ')
    if [ -z "$data_dir" ]; then
        return 1
    fi
    
    # 从数据目录路径中提取实例ID
    local instance_id=$(basename "$data_dir" | sed 's/instance//')
    if [ -n "$instance_id" ]; then
        echo "$instance_id"
        return 0
    fi
    
    return 1
}

# 函数：通过端口管理实例
manage_instance_by_port() {
    local action=$1
    local port=$2
    
    # 检查端口对应的服务是否存在
    local service_name="mysqld${port}"
    
    if [ ! -f "/etc/systemd/system/${service_name}.service" ]; then
        error "端口 ${port} 对应的MySQL实例不存在"
        return 1
    fi
    
    # 获取实例ID（用于显示）
    local instance_id=$(get_instance_id_by_port $port)
    local instance_info=""
    if [ -n "$instance_id" ]; then
        instance_info="实例${instance_id} "
    fi
    
    case $action in
        start)
            info "启动${instance_info}(端口: ${port})..."
            systemctl start $service_name
            check_result "启动${instance_info}(端口: ${port})"
            ;;
        stop)
            info "停止${instance_info}(端口: ${port})..."
            systemctl stop $service_name
            check_result "停止${instance_info}(端口: ${port})"
            ;;
        restart)
            info "重启${instance_info}(端口: ${port})..."
            systemctl restart $service_name
            check_result "重启${instance_info}(端口: ${port})"
            ;;
        status)
            info "${instance_info}(端口: ${port}) 状态:"
            systemctl status $service_name --no-pager
            ;;
        *)
            error "未知操作: $action"
            ;;
    esac
}

# 函数：管理单个实例
manage_single_instance() {
    local action=$1
    local instance_id=$2
    
    # 获取实例的实际端口
    local port=$(get_instance_port $instance_id)
    if [ -z "$port" ]; then
        error "无法找到实例${instance_id}的配置信息"
        return 1
    fi
    
    local service_name="mysqld${port}"
    
    case $action in
        start)
            info "启动实例${instance_id} (端口: ${port})..."
            systemctl start $service_name
            check_result "启动实例${instance_id}"
            ;;
        stop)
            info "停止实例${instance_id} (端口: ${port})..."
            systemctl stop $service_name
            check_result "停止实例${instance_id}"
            ;;
        restart)
            info "重启实例${instance_id} (端口: ${port})..."
            systemctl restart $service_name
            check_result "重启实例${instance_id}"
            ;;
        status)
            info "实例${instance_id} (端口: ${port}) 状态:"
            systemctl status $service_name --no-pager
            ;;
        *)
            error "未知操作: $action"
            ;;
    esac
}

# 函数：管理所有实例
manage_all_instances() {
    local action=$1
    
    # 获取所有MySQL实例服务
    local services=$(systemctl list-units --type=service | grep "^mysqld[0-9]" | awk '{print $1}')
    
    if [ -z "$services" ]; then
        warning "没有找到MySQL实例服务"
        return
    fi
    
    for service in $services; do
        case $action in
            start)
                info "启动服务: $service"
                systemctl start $service
                ;;
            stop)
                info "停止服务: $service"
                systemctl stop $service
                ;;
            restart)
                info "重启服务: $service"
                systemctl restart $service
                ;;
            status)
                info "服务状态: $service"
                systemctl status $service --no-pager
                echo
                ;;
        esac
    done
}

# 函数：列出所有实例
list_instances() {
    info "列出所有MySQL实例..."
    echo
    echo "========================================"
    echo -e "${GREEN}现有MySQL实例列表${NC}"
    echo "========================================"
    
    local instance_found=false
    
    # 扫描所有实例目录
    for instance_dir in ${BASE_DATA_DIR}/instance*; do
        if [ -d "$instance_dir" ]; then
            local instance_id=$(basename "$instance_dir" | sed 's/instance//')
            local port=$(get_instance_port $instance_id)
            
            if [ -n "$port" ]; then
                instance_found=true
                echo "实例${instance_id}:"
                echo "  端口: ${port}"
                echo "  数据目录: ${instance_dir}"
                echo "  配置文件: ${CONFIG_DIR}/my${port}.cnf"
                echo "  服务名: mysqld${port}"
                
                # 检查服务状态
                if systemctl is-active --quiet "mysqld${port}" 2>/dev/null; then
                    echo -e "  状态: ${GREEN}运行中${NC}"
                else
                    echo -e "  状态: ${RED}已停止${NC}"
                fi
                echo
            fi
        fi
    done
    
    if [ "$instance_found" = false ]; then
        warning "没有找到任何MySQL实例"
    fi
    
    echo "========================================"
}

# 函数：删除所有实例
remove_all_instances() {
    warning "确定要删除所有MySQL实例吗？这将删除所有数据！"
    read -p "输入 'YES' 确认: " confirm
    if [ "$confirm" != "YES" ]; then
        info "操作已取消"
        return
    fi
    
    # 停止所有实例
    manage_all_instances stop
    
    # 删除所有实例相关文件
    rm -rf ${BASE_DATA_DIR}/instance*
    rm -rf ${BASE_LOG_DIR}/instance*
    rm -f ${CONFIG_DIR}/my*.cnf
    rm -f /etc/systemd/system/mysqld*.service
    systemctl daemon-reload
    
    success "所有实例已删除"
}

# 函数：通过端口删除实例
remove_instance_by_port() {
    local port=$1
    
    # 检查端口对应的服务是否存在
    local service_name="mysqld${port}"
    local config_file="${CONFIG_DIR}/my${port}.cnf"
    
    if [ ! -f "$config_file" ]; then
        error "端口 ${port} 对应的MySQL实例不存在"
        return 1
    fi
    
    # 获取实例ID和数据目录
    local instance_id=$(get_instance_id_by_port $port)
    local data_dir=""
    
    if [ -n "$instance_id" ]; then
        data_dir="${BASE_DATA_DIR}/instance${instance_id}"
        warning "确定要删除端口 ${port} 的MySQL实例 (实例ID: ${instance_id})吗？这将删除所有数据！"
    else
        warning "确定要删除端口 ${port} 的MySQL实例吗？这将删除所有数据！"
    fi
    
    read -p "输入 'YES' 确认: " confirm
    if [ "$confirm" != "YES" ]; then
        info "操作已取消"
        return
    fi
    
    # 停止实例
    systemctl stop $service_name 2>/dev/null
    systemctl disable $service_name 2>/dev/null
    
    # 删除相关文件
    if [ -n "$instance_id" ]; then
        rm -rf "${BASE_DATA_DIR}/instance${instance_id}"
        rm -rf "${BASE_LOG_DIR}/instance${instance_id}"
    fi
    rm -f "$config_file"
    rm -f "/etc/systemd/system/${service_name}.service"
    systemctl daemon-reload
    
    success "端口 ${port} 的MySQL实例已删除"
}

# 主函数
main() {
    echo "========================================"
    echo "MySQL 5.7 多实例配置部署脚本"
    echo "========================================"
    echo
    
    # 创建日志文件
    touch "$LOG_FILE"
    info "日志文件: $LOG_FILE"
    
    # 解析参数
    parse_arguments "$@"
    
    # 检查前置条件
    check_prerequisites
    
    # 根据操作执行相应功能
    if [ -z "$ACTION" ]; then
        # 默认操作：部署实例
        deploy_instances
    else
        case $ACTION in
            deploy)
                deploy_instances
                ;;
            list)
                list_instances
                ;;
            start|stop|restart|status)
                if [ -n "$TARGET_PORT" ]; then
                    # 使用端口号管理
                    manage_instance_by_port $ACTION $TARGET_PORT
                elif [ -n "$INSTANCE_ID" ]; then
                    # 使用实例ID管理
                    if [ "$INSTANCE_ID" = "all" ]; then
                        manage_all_instances $ACTION
                    else
                        manage_single_instance $ACTION $INSTANCE_ID
                    fi
                else
                    error "请指定实例ID (-i 参数) 或端口号 (-P 参数)"
                    exit 1
                fi
                ;;
            remove)
                if [ -n "$TARGET_PORT" ]; then
                    # 使用端口号删除
                    remove_instance_by_port $TARGET_PORT
                elif [ "$INSTANCE_ID" = "all" ]; then
                    # 删除所有实例
                    remove_all_instances
                else
                    error "请指定端口号 (-P 参数) 或使用 -i all 删除所有实例"
                    exit 1
                fi
                ;;
            *)
                error "未知操作: $ACTION"
                show_usage
                exit 1
                ;;
        esac
    fi
    
    success "操作完成！"
}

# 执行主函数
main "$@"
