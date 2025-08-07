#!/bin/bash

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 全局变量
MYSQL_HOST="localhost"
MYSQL_PORT="3306"
MYSQL_ROOT_USER="root"
MYSQL_ROOT_PASSWORD=""
LOG_FILE="/tmp/mysql_manage_$(date +%Y%m%d_%H%M%S).log"
ACTION=""
TARGET_USER=""
TARGET_PASSWORD=""
TARGET_HOST="%"
TARGET_DATABASE=""
PRIVILEGES="ALL PRIVILEGES"
SQL_FILE=""
SQL_DIRECTORY=""
CREATE_DB="false"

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
        return 0
    else
        error "$1 失败"
        return 1
    fi
}

# 函数：显示使用帮助
show_usage() {
    cat << EOF
MySQL管理工具 v1.0

使用方法:
    $0 [选项]

选项:
    -a, --action ACTION         操作类型
                               用户管理: create-user, delete-user, grant, list-users
                               数据导入: import, batch-import, create-db
    -H, --host HOST            MySQL服务器地址 (默认: localhost)
    -P, --port PORT            MySQL服务器端口 (默认: 3306)
    -u, --user USER            目标用户名
    -p, --password PASSWORD    目标用户密码
    --root-password PASSWORD   MySQL root密码
    -h, --from-host HOST      用户访问主机 (默认: %)
    -d, --database DATABASE    目标数据库
    --privileges PRIVS         权限列表 (默认: ALL PRIVILEGES)
    -f, --file FILE           SQL文件路径
    -D, --directory DIR       SQL文件目录
    --create-db               导入前创建数据库
    --help                    显示此帮助信息

用户管理示例:
    # 创建用户
    $0 -a create-user -u newuser -p password123
    
    # 授予权限
    $0 -a grant -u newuser -d mydatabase --privileges "SELECT,INSERT,UPDATE"
    
    # 查看用户
    $0 -a list-users

数据导入示例:
    # 导入单个SQL文件
    $0 -a import -f /path/to/data.sql -d mydatabase
    
    # 批量导入
    $0 -a batch-import -D /path/to/sql/directory -d mydatabase --create-db

EOF
}

# 函数：解析命令行参数
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -a|--action)
                ACTION="$2"
                shift 2
                ;;
            -H|--host)
                MYSQL_HOST="$2"
                shift 2
                ;;
            -P|--port)
                MYSQL_PORT="$2"
                shift 2
                ;;
            -u|--user)
                TARGET_USER="$2"
                shift 2
                ;;
            -p|--password)
                TARGET_PASSWORD="$2"
                shift 2
                ;;
            --root-password)
                MYSQL_ROOT_PASSWORD="$2"
                shift 2
                ;;
            -h|--from-host)
                TARGET_HOST="$2"
                shift 2
                ;;
            -d|--database)
                TARGET_DATABASE="$2"
                shift 2
                ;;
            --privileges)
                PRIVILEGES="$2"
                shift 2
                ;;
            -f|--file)
                SQL_FILE="$2"
                shift 2
                ;;
            -D|--directory)
                SQL_DIRECTORY="$2"
                shift 2
                ;;
            --create-db)
                CREATE_DB="true"
                shift
                ;;
            --help)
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

# 函数：检查MySQL连接
check_mysql_connection() {
    info "检查MySQL连接..."
    
    local mysql_cmd="mysql -h${MYSQL_HOST} -P${MYSQL_PORT} -u${MYSQL_ROOT_USER}"
    if [ -n "$MYSQL_ROOT_PASSWORD" ]; then
        mysql_cmd="${mysql_cmd} -p${MYSQL_ROOT_PASSWORD}"
    fi
    
    if ! echo "SELECT 1;" | $mysql_cmd &>/dev/null; then
        error "无法连接到MySQL服务器"
        error "请检查连接参数和root密码"
        return 1
    fi
    
    success "MySQL连接正常"
    return 0
}

# 函数：执行MySQL命令
execute_mysql() {
    local sql="$1"
    local database="${2:-}"
    
    local mysql_cmd="mysql -h${MYSQL_HOST} -P${MYSQL_PORT} -u${MYSQL_ROOT_USER}"
    if [ -n "$MYSQL_ROOT_PASSWORD" ]; then
        mysql_cmd="${mysql_cmd} -p${MYSQL_ROOT_PASSWORD}"
    fi
    if [ -n "$database" ]; then
        mysql_cmd="${mysql_cmd} -D${database}"
    fi
    
    echo "$sql" | $mysql_cmd 2>&1
}

# 函数：创建用户
create_user() {
    info "创建MySQL用户: ${TARGET_USER}@${TARGET_HOST}"
    
    # 检查参数
    if [ -z "$TARGET_USER" ]; then
        error "请指定要创建的用户名 (-u 参数)"
        return 1
    fi
    
    if [ -z "$TARGET_PASSWORD" ]; then
        # 提示输入密码
        read -s -p "请输入新用户的密码: " TARGET_PASSWORD
        echo
        read -s -p "请再次输入密码: " password_confirm
        echo
        
        if [ "$TARGET_PASSWORD" != "$password_confirm" ]; then
            error "两次输入的密码不一致"
            return 1
        fi
    fi
    
    # 创建用户
    local sql="CREATE USER IF NOT EXISTS '${TARGET_USER}'@'${TARGET_HOST}' IDENTIFIED BY '${TARGET_PASSWORD}';"
    
    if execute_mysql "$sql"; then
        success "用户 ${TARGET_USER}@${TARGET_HOST} 创建成功"
        info "用户密码已设置"
        return 0
    else
        error "创建用户失败"
        return 1
    fi
}

# 函数：删除用户
delete_user() {
    info "删除MySQL用户: ${TARGET_USER}@${TARGET_HOST}"
    
    # 检查参数
    if [ -z "$TARGET_USER" ]; then
        error "请指定要删除的用户名 (-u 参数)"
        return 1
    fi
    
    # 确认删除
    warning "即将删除用户 ${TARGET_USER}@${TARGET_HOST}"
    read -p "确定要删除吗？(y/n): " confirm
    if [[ ! $confirm =~ ^[Yy]$ ]]; then
        info "操作已取消"
        return 0
    fi
    
    # 删除用户
    local sql="DROP USER IF EXISTS '${TARGET_USER}'@'${TARGET_HOST}';"
    
    if execute_mysql "$sql"; then
        success "用户 ${TARGET_USER}@${TARGET_HOST} 删除成功"
        return 0
    else
        error "删除用户失败"
        return 1
    fi
}

# 函数：授予权限
grant_privileges() {
    info "授予权限给用户: ${TARGET_USER}@${TARGET_HOST}"
    
    # 检查参数
    if [ -z "$TARGET_USER" ]; then
        error "请指定用户名 (-u 参数)"
        return 1
    fi
    
    if [ -z "$TARGET_DATABASE" ]; then
        error "请指定数据库名 (-d 参数)"
        return 1
    fi
    
    # 构建授权SQL
    local sql="GRANT ${PRIVILEGES} ON ${TARGET_DATABASE}.* TO '${TARGET_USER}'@'${TARGET_HOST}';"
    
    info "授予权限: ${PRIVILEGES}"
    info "目标数据库: ${TARGET_DATABASE}"
    
    if execute_mysql "$sql"; then
        # 刷新权限
        execute_mysql "FLUSH PRIVILEGES;"
        success "权限授予成功"
        return 0
    else
        error "权限授予失败"
        return 1
    fi
}

# 函数：列出用户
list_users() {
    info "列出MySQL用户及权限"
    
    echo
    echo "=== MySQL用户列表 ==="
    echo
    
    # 获取用户列表
    local sql="SELECT User, Host FROM mysql.user ORDER BY User, Host;"
    execute_mysql "$sql" | column -t
    
    echo
    echo "=== 用户权限详情 ==="
    echo
    
    # 获取权限信息
    sql="SELECT CONCAT(User, '@', Host) as 'User@Host', 
         CASE 
           WHEN Super_priv = 'Y' THEN 'SUPER'
           WHEN Select_priv = 'Y' AND Insert_priv = 'Y' AND Update_priv = 'Y' AND Delete_priv = 'Y' THEN 'ALL PRIVILEGES'
           ELSE 'LIMITED'
         END as 'Global_Privileges'
         FROM mysql.user 
         WHERE User != 'mysql.sys' AND User != 'mysql.session' AND User != 'mysql.infoschema'
         ORDER BY User, Host;"
    execute_mysql "$sql" | column -t
    
    echo
    success "用户列表获取完成"
}

# 函数：创建数据库
create_database() {
    local database="$1"
    
    info "创建数据库: $database"
    
    local sql="CREATE DATABASE IF NOT EXISTS \`${database}\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;"
    
    if execute_mysql "$sql"; then
        success "数据库 $database 创建成功"
        return 0
    else
        error "数据库创建失败"
        return 1
    fi
}

# 函数：导入SQL文件
import_sql() {
    info "导入SQL文件: $SQL_FILE"
    
    # 检查参数
    if [ -z "$SQL_FILE" ]; then
        error "请指定SQL文件路径 (-f 参数)"
        return 1
    fi
    
    if [ ! -f "$SQL_FILE" ]; then
        error "SQL文件不存在: $SQL_FILE"
        return 1
    fi
    
    if [ -z "$TARGET_DATABASE" ]; then
        error "请指定目标数据库 (-d 参数)"
        return 1
    fi
    
    # 创建数据库（如果需要）
    if [ "$CREATE_DB" = "true" ]; then
        create_database "$TARGET_DATABASE"
    fi
    
    # 导入SQL文件
    info "正在导入数据到数据库: $TARGET_DATABASE"
    
    local mysql_cmd="mysql -h${MYSQL_HOST} -P${MYSQL_PORT} -u${MYSQL_ROOT_USER}"
    if [ -n "$MYSQL_ROOT_PASSWORD" ]; then
        mysql_cmd="${mysql_cmd} -p${MYSQL_ROOT_PASSWORD}"
    fi
    mysql_cmd="${mysql_cmd} -D${TARGET_DATABASE}"
    
    if $mysql_cmd < "$SQL_FILE" 2>&1 | tee -a "$LOG_FILE"; then
        success "SQL文件导入成功"
        info "文件: $SQL_FILE"
        info "数据库: $TARGET_DATABASE"
        return 0
    else
        error "SQL文件导入失败"
        return 1
    fi
}

# 函数：批量导入SQL文件
batch_import() {
    info "批量导入SQL文件"
    
    # 检查参数
    if [ -z "$SQL_DIRECTORY" ]; then
        error "请指定SQL文件目录 (-D 参数)"
        return 1
    fi
    
    if [ ! -d "$SQL_DIRECTORY" ]; then
        error "目录不存在: $SQL_DIRECTORY"
        return 1
    fi
    
    if [ -z "$TARGET_DATABASE" ]; then
        error "请指定目标数据库 (-d 参数)"
        return 1
    fi
    
    # 创建数据库（如果需要）
    if [ "$CREATE_DB" = "true" ]; then
        create_database "$TARGET_DATABASE"
    fi
    
    # 查找SQL文件
    local sql_files=($(find "$SQL_DIRECTORY" -name "*.sql" -type f | sort))
    
    if [ ${#sql_files[@]} -eq 0 ]; then
        warning "未找到任何SQL文件"
        return 1
    fi
    
    info "找到 ${#sql_files[@]} 个SQL文件"
    echo
    
    # 导入每个文件
    local success_count=0
    local fail_count=0
    
    for file in "${sql_files[@]}"; do
        echo "----------------------------------------"
        info "导入文件: $(basename "$file")"
        
        SQL_FILE="$file"
        CREATE_DB="false"  # 数据库已创建，不需要重复创建
        
        if import_sql; then
            ((success_count++))
        else
            ((fail_count++))
            warning "跳过失败的文件: $(basename "$file")"
        fi
        echo
    done
    
    # 显示汇总
    echo "========================================"
    echo -e "${GREEN}导入完成${NC}"
    echo "成功: $success_count 个文件"
    echo "失败: $fail_count 个文件"
    echo "========================================"
    
    if [ $fail_count -eq 0 ]; then
        success "所有文件导入成功"
        return 0
    else
        warning "部分文件导入失败，请查看日志: $LOG_FILE"
        return 1
    fi
}

# 函数：主函数
main() {
    echo "========================================"
    echo "MySQL管理工具 v1.0"
    echo "========================================"
    echo
    
    # 创建日志文件
    touch "$LOG_FILE"
    info "日志文件: $LOG_FILE"
    
    # 解析参数
    parse_arguments "$@"
    
    # 检查是否指定了操作
    if [ -z "$ACTION" ]; then
        error "请指定操作类型 (-a 参数)"
        show_usage
        exit 1
    fi
    
    # 如果没有提供root密码，提示输入
    if [ -z "$MYSQL_ROOT_PASSWORD" ] && [ "$ACTION" != "list-users" ]; then
        read -s -p "请输入MySQL root密码: " MYSQL_ROOT_PASSWORD
        echo
    fi
    
    # 检查MySQL连接
    if ! check_mysql_connection; then
        exit 1
    fi
    
    # 执行相应操作
    case "$ACTION" in
        create-user)
            create_user
            ;;
        delete-user)
            delete_user
            ;;
        grant)
            grant_privileges
            ;;
        list-users)
            list_users
            ;;
        import)
            import_sql
            ;;
        batch-import)
            batch_import
            ;;
        create-db)
            if [ -z "$TARGET_DATABASE" ]; then
                error "请指定数据库名 (-d 参数)"
                exit 1
            fi
            create_database "$TARGET_DATABASE"
            ;;
        *)
            error "未知操作: $ACTION"
            show_usage
            exit 1
            ;;
    esac
    
    # 检查执行结果
    if [ $? -eq 0 ]; then
        echo
        success "操作完成！"
    else
        echo
        error "操作失败，请查看日志: $LOG_FILE"
        exit 1
    fi
}

# 捕获错误
trap 'error "脚本执行出错，请查看日志文件: $LOG_FILE"' ERR

# 执行主函数
main "$@"