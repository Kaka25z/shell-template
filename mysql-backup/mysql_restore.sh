#!/bin/bash
#
# MySQL 5.7 恢复脚本 - 适用于 CentOS 7
# 基于Percona XtraBackup进行全量和增量恢复
# 作者: MySQL备份管理系统
# 版本: 1.0
# 日期: 2025-01-24
#

# 配置变量
MYSQL_USER="root"
MYSQL_PASSWORD=""
MYSQL_HOST="localhost"
MYSQL_PORT=3306
MYSQL_DATADIR="/var/lib/mysql"
MYSQL_SOCKET="/tmp/mysql.sock"

# 备份配置
BACKUP_BASE_DIR="/data/backup"
FULL_BACKUP_DIR="${BACKUP_BASE_DIR}/full"
INCR_BACKUP_DIR="${BACKUP_BASE_DIR}/incremental"
BINLOG_BACKUP_DIR="${BACKUP_BASE_DIR}/binlog"
RESTORE_LOG_DIR="/var/log/mysql-restore"
RESTORE_LOG_FILE="${RESTORE_LOG_DIR}/restore.log"

# 恢复临时目录
RESTORE_TEMP_DIR="/tmp/mysql_restore"
PREPARED_BACKUP_DIR="${RESTORE_TEMP_DIR}/prepared"

# XtraBackup配置
INNOBACKUPEX_BIN="/usr/bin/innobackupex"
XTRABACKUP_PARALLEL=4
MYSQL_BIN="/usr/bin/mysql"
MYSQLD_BIN="/usr/sbin/mysqld"
MYSQLD_SAFE_BIN="/usr/bin/mysqld_safe"

# 系统服务
MYSQL_SERVICE="mysqld"
SYSTEMCTL_BIN="/usr/bin/systemctl"

# 日期时间
DATE=$(date +%Y%m%d_%H%M%S)

# 颜色代码
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 函数：日志记录
log_message() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case $level in
        "INFO")
            echo -e "${GREEN}[INFO]${NC} $timestamp - $message" | tee -a "$RESTORE_LOG_FILE"
            ;;
        "WARN")
            echo -e "${YELLOW}[WARN]${NC} $timestamp - $message" | tee -a "$RESTORE_LOG_FILE"
            ;;
        "ERROR")
            echo -e "${RED}[ERROR]${NC} $timestamp - $message" | tee -a "$RESTORE_LOG_FILE"
            ;;
        "DEBUG")
            echo -e "${BLUE}[DEBUG]${NC} $timestamp - $message" | tee -a "$RESTORE_LOG_FILE"
            ;;
    esac
}

# 函数：检查环境
check_prerequisites() {
    log_message "INFO" "检查恢复环境..."
    
    # 检查操作系统
    if [ ! -f /etc/redhat-release ]; then
        log_message "ERROR" "此脚本仅支持 CentOS/RHEL 系统"
        exit 1
    fi
    
    # 检查用户权限
    if [ "$(id -u)" -ne 0 ]; then
        log_message "ERROR" "此脚本需要root权限运行"
        exit 1
    fi
    
    # 检查innobackupex
    if [ ! -x "$INNOBACKUPEX_BIN" ]; then
        log_message "ERROR" "innobackupex未安装: $INNOBACKUPEX_BIN"
        exit 1
    fi
    
    # 创建必要目录
    for dir in "$RESTORE_LOG_DIR" "$RESTORE_TEMP_DIR" "$PREPARED_BACKUP_DIR"; do
        [ ! -d "$dir" ] && mkdir -p "$dir"
    done
    
    log_message "INFO" "环境检查完成"
}

# 函数：列出可用备份
list_available_backups() {
    echo "=== 可用的全量备份 ==="
    if [ -d "$FULL_BACKUP_DIR" ]; then
        ls -la "$FULL_BACKUP_DIR"/*.tar.gz 2>/dev/null | while read -r line; do
            local backup_file=$(echo "$line" | awk '{print $9}')
            local backup_name=$(basename "$backup_file" .tar.gz)
            local meta_file="${FULL_BACKUP_DIR}/${backup_name}.meta"
            
            if [ -f "$meta_file" ]; then
                local backup_date=$(grep "backup_date=" "$meta_file" | cut -d'=' -f2)
                local backup_size=$(grep "backup_size=" "$meta_file" | cut -d'=' -f2)
                echo "  [$backup_name] 日期: $backup_date, 大小: $backup_size"
            else
                echo "  [$backup_name] (无元数据)"
            fi
        done
    else
        echo "  未找到全量备份"
    fi
    
    echo
    echo "=== 可用的增量备份 ==="
    if [ -d "$INCR_BACKUP_DIR" ]; then
        ls -la "$INCR_BACKUP_DIR"/*.tar.gz 2>/dev/null | while read -r line; do
            local backup_file=$(echo "$line" | awk '{print $9}')
            local backup_name=$(basename "$backup_file" .tar.gz)
            local meta_file="${INCR_BACKUP_DIR}/${backup_name}.meta"
            
            if [ -f "$meta_file" ]; then
                local backup_date=$(grep "backup_date=" "$meta_file" | cut -d'=' -f2)
                local backup_size=$(grep "backup_size=" "$meta_file" | cut -d'=' -f2)
                local base_backup=$(grep "base_backup_dir=" "$meta_file" | cut -d'=' -f2)
                echo "  [$backup_name] 日期: $backup_date, 大小: $backup_size, 基于: $(basename "$base_backup")"
            else
                echo "  [$backup_name] (无元数据)"
            fi
        done
    else
        echo "  未找到增量备份"
    fi
}

# 函数：停止MySQL服务
stop_mysql_service() {
    log_message "INFO" "停止MySQL服务..."
    
    if $SYSTEMCTL_BIN is-active --quiet $MYSQL_SERVICE; then
        $SYSTEMCTL_BIN stop $MYSQL_SERVICE
        
        # 等待服务完全停止
        local timeout=30
        while [ $timeout -gt 0 ] && $SYSTEMCTL_BIN is-active --quiet $MYSQL_SERVICE; do
            sleep 1
            ((timeout--))
        done
        
        if $SYSTEMCTL_BIN is-active --quiet $MYSQL_SERVICE; then
            log_message "ERROR" "无法停止MySQL服务"
            exit 1
        else
            log_message "INFO" "MySQL服务已停止"
        fi
    else
        log_message "INFO" "MySQL服务未运行"
    fi
}

# 函数：启动MySQL服务
start_mysql_service() {
    log_message "INFO" "启动MySQL服务..."
    
    $SYSTEMCTL_BIN start $MYSQL_SERVICE
    
    # 等待服务启动
    local timeout=60
    while [ $timeout -gt 0 ] && ! $SYSTEMCTL_BIN is-active --quiet $MYSQL_SERVICE; do
        sleep 1
        ((timeout--))
    done
    
    if $SYSTEMCTL_BIN is-active --quiet $MYSQL_SERVICE; then
        log_message "INFO" "MySQL服务启动成功"
        
        # 等待MySQL完全就绪
        timeout=30
        while [ $timeout -gt 0 ]; do
            if $MYSQL_BIN -u$MYSQL_USER -p$MYSQL_PASSWORD -e "SELECT 1" >/dev/null 2>&1; then
                log_message "INFO" "MySQL服务就绪"
                return 0
            fi
            sleep 2
            ((timeout--))
        done
        
        log_message "WARN" "MySQL服务启动但未完全就绪"
    else
        log_message "ERROR" "MySQL服务启动失败"
        return 1
    fi
}

# 函数：备份当前数据目录
backup_current_datadir() {
    if [ -d "$MYSQL_DATADIR" ]; then
        local backup_name="${MYSQL_DATADIR}_backup_${DATE}"
        log_message "INFO" "备份当前数据目录到: $backup_name"
        
        cp -r "$MYSQL_DATADIR" "$backup_name"
        if [ $? -eq 0 ]; then
            log_message "INFO" "数据目录备份完成"
            echo "$backup_name" > "${RESTORE_TEMP_DIR}/original_datadir_backup"
        else
            log_message "ERROR" "数据目录备份失败"
            exit 1
        fi
    fi
}

# 函数：解压备份文件
extract_backup() {
    local backup_file=$1
    local extract_dir=$2
    
    log_message "INFO" "解压备份文件: $(basename "$backup_file")"
    
    # 使用tar解压
    tar -xzf "$backup_file" -C "$(dirname "$extract_dir")" 
    
    if [ $? -eq 0 ]; then
        log_message "INFO" "备份文件解压完成"
        
        # 如果是压缩备份，需要解压缩
        if find "$extract_dir" -name "*.qp" | head -1 | grep -q .; then
            log_message "INFO" "检测到压缩文件，开始解压缩..."
            
            find "$extract_dir" -name "*.qp" | xargs -I {} -P $XTRABACKUP_PARALLEL qpress -d {} 
            find "$extract_dir" -name "*.qp" -delete
            
            log_message "INFO" "文件解压缩完成"
        fi
        
        return 0
    else
        log_message "ERROR" "备份文件解压失败"
        return 1
    fi
}

# 函数：准备全量备份
prepare_full_backup() {
    local backup_name=$1
    local backup_file="${FULL_BACKUP_DIR}/${backup_name}.tar.gz"
    local extract_dir="${RESTORE_TEMP_DIR}/${backup_name}"
    
    log_message "INFO" "准备全量备份: $backup_name"
    
    # 解压备份文件
    if ! extract_backup "$backup_file" "$extract_dir"; then
        return 1
    fi
    
    # 准备备份（应用redo log）
    log_message "INFO" "应用redo日志..."
    $INNOBACKUPEX_BIN --apply-log --redo-only "$extract_dir" 2>&1 | tee -a "$RESTORE_LOG_FILE"
    
    if [ ${PIPESTATUS[0]} -eq 0 ]; then
        log_message "INFO" "全量备份准备完成"
        return 0
    else
        log_message "ERROR" "全量备份准备失败"
        return 1
    fi
}

# 函数：应用增量备份
apply_incremental_backup() {
    local base_dir=$1
    local incr_backup_name=$2
    local incr_backup_file="${INCR_BACKUP_DIR}/${incr_backup_name}.xbstream"
    local incr_extract_dir="${RESTORE_TEMP_DIR}/${incr_backup_name}"
    
    log_message "INFO" "应用增量备份: $incr_backup_name"
    
    # 解压增量备份文件
    if ! extract_backup "$incr_backup_file" "$incr_extract_dir"; then
        return 1
    fi
    
    # 准备增量备份
    log_message "INFO" "准备增量备份..."
    $XTRABACKUP_BIN --prepare --target-dir="$base_dir" --incremental-dir="$incr_extract_dir" --parallel=$XTRABACKUP_PARALLEL 2>&1 | tee -a "$RESTORE_LOG_FILE"
    
    if [ ${PIPESTATUS[0]} -eq 0 ]; then
        log_message "INFO" "增量备份应用完成"
        
        # 清理临时目录
        rm -rf "$incr_extract_dir"
        return 0
    else
        log_message "ERROR" "增量备份应用失败"
        return 1
    fi
}

# 函数：完成备份准备
finalize_backup_preparation() {
    local prepared_dir=$1
    
    log_message "INFO" "完成备份准备..."
    
    # 最后一次prepare，确保数据一致性
    $XTRABACKUP_BIN --prepare --target-dir="$prepared_dir" --parallel=$XTRABACKUP_PARALLEL 2>&1 | tee -a "$RESTORE_LOG_FILE"
    
    if [ ${PIPESTATUS[0]} -eq 0 ]; then
        log_message "INFO" "备份准备最终完成"
        return 0
    else
        log_message "ERROR" "备份准备最终失败"
        return 1
    fi
}

# 函数：恢复数据文件
restore_datafiles() {
    local prepared_dir=$1
    
    log_message "INFO" "恢复数据文件到: $MYSQL_DATADIR"
    
    # 清空原数据目录
    if [ -d "$MYSQL_DATADIR" ]; then
        rm -rf "${MYSQL_DATADIR:?}"/*
    else
        mkdir -p "$MYSQL_DATADIR"
    fi
    
    # 复制准备好的数据文件
    cp -r "$prepared_dir"/* "$MYSQL_DATADIR"/
    
    if [ $? -eq 0 ]; then
        # 设置正确的权限
        chown -R mysql:mysql "$MYSQL_DATADIR"
        chmod 750 "$MYSQL_DATADIR"
        
        log_message "INFO" "数据文件恢复完成"
        return 0
    else
        log_message "ERROR" "数据文件恢复失败"
        return 1
    fi
}

# 函数：全量恢复
full_restore() {
    local backup_name=$1
    
    if [ -z "$backup_name" ]; then
        log_message "ERROR" "请指定要恢复的全量备份名称"
        return 1
    fi
    
    local backup_file="${FULL_BACKUP_DIR}/${backup_name}.tar.gz"
    if [ ! -f "$backup_file" ]; then
        log_message "ERROR" "备份文件不存在: $backup_file"
        return 1
    fi
    
    log_message "INFO" "开始全量恢复: $backup_name"
    
    # 停止MySQL服务
    stop_mysql_service
    
    # 备份当前数据目录
    backup_current_datadir
    
    # 准备备份
    local extract_dir="${RESTORE_TEMP_DIR}/${backup_name}"
    if ! prepare_full_backup "$backup_name"; then
        log_message "ERROR" "全量备份准备失败"
        return 1
    fi
    
    # 完成准备
    if ! finalize_backup_preparation "$extract_dir"; then
        return 1
    fi
    
    # 恢复数据文件
    if ! restore_datafiles "$extract_dir"; then
        return 1
    fi
    
    # 启动MySQL服务
    if start_mysql_service; then
        log_message "INFO" "全量恢复完成"
        
        # 验证恢复
        verify_restore
        return 0
    else
        log_message "ERROR" "MySQL服务启动失败，恢复可能有问题"
        return 1
    fi
}

# 函数：增量恢复
incremental_restore() {
    local full_backup_name=$1
    shift
    local incremental_backups=("$@")
    
    if [ -z "$full_backup_name" ]; then
        log_message "ERROR" "请指定全量备份名称"
        return 1
    fi
    
    log_message "INFO" "开始增量恢复，全量备份: $full_backup_name"
    log_message "INFO" "增量备份列表: ${incremental_backups[*]}"
    
    # 停止MySQL服务
    stop_mysql_service
    
    # 备份当前数据目录
    backup_current_datadir
    
    # 准备全量备份
    local extract_dir="${RESTORE_TEMP_DIR}/${full_backup_name}"
    if ! prepare_full_backup "$full_backup_name"; then
        return 1
    fi
    
    # 按顺序应用增量备份
    for incr_backup in "${incremental_backups[@]}"; do
        if [ ! -f "${INCR_BACKUP_DIR}/${incr_backup}.tar.gz" ]; then
            log_message "ERROR" "增量备份文件不存在: ${incr_backup}.tar.gz"
            return 1
        fi
        
        if ! apply_incremental_backup "$extract_dir" "$incr_backup"; then
            return 1
        fi
    done
    
    # 完成准备
    if ! finalize_backup_preparation "$extract_dir"; then
        return 1
    fi
    
    # 恢复数据文件
    if ! restore_datafiles "$extract_dir"; then
        return 1
    fi
    
    # 启动MySQL服务
    if start_mysql_service; then
        log_message "INFO" "增量恢复完成"
        
        # 验证恢复
        verify_restore
        return 0
    else
        log_message "ERROR" "MySQL服务启动失败，恢复可能有问题"
        return 1
    fi
}

# 函数：时点恢复
point_in_time_restore() {
    local full_backup_name=$1
    local target_datetime=$2
    shift 2
    local incremental_backups=("$@")
    
    log_message "INFO" "开始时点恢复到: $target_datetime"
    
    # 首先执行增量恢复
    if ! incremental_restore "$full_backup_name" "${incremental_backups[@]}"; then
        return 1
    fi
    
    log_message "INFO" "准备应用binlog到指定时间点..."
    
    # 查找相关的binlog文件
    local binlog_files=$(find "$BINLOG_BACKUP_DIR" -name "mysql-bin.*" -type f | sort)
    
    if [ -z "$binlog_files" ]; then
        log_message "WARN" "未找到binlog文件，无法进行时点恢复"
        return 0
    fi
    
    # 应用binlog到指定时间点
    for binlog_file in $binlog_files; do
        log_message "INFO" "应用binlog文件: $(basename "$binlog_file")"
        
        mysqlbinlog --stop-datetime="$target_datetime" "$binlog_file" | \
        $MYSQL_BIN -u$MYSQL_USER -p$MYSQL_PASSWORD 2>&1 | tee -a "$RESTORE_LOG_FILE"
        
        if [ ${PIPESTATUS[0]} -ne 0 ] || [ ${PIPESTATUS[1]} -ne 0 ]; then
            log_message "WARN" "应用binlog文件时出现警告: $(basename "$binlog_file")"
        fi
    done
    
    log_message "INFO" "时点恢复完成"
    verify_restore
}

# 函数：验证恢复
verify_restore() {
    log_message "INFO" "验证数据库恢复状态..."
    
    # 检查MySQL服务状态
    if ! $SYSTEMCTL_BIN is-active --quiet $MYSQL_SERVICE; then
        log_message "ERROR" "MySQL服务未运行"
        return 1
    fi
    
    # 检查数据库连接
    if ! $MYSQL_BIN -u$MYSQL_USER -p$MYSQL_PASSWORD -e "SELECT 1" >/dev/null 2>&1; then
        log_message "ERROR" "无法连接到MySQL数据库"
        return 1
    fi
    
    # 检查数据库列表
    local db_count=$($MYSQL_BIN -u$MYSQL_USER -p$MYSQL_PASSWORD -e "SHOW DATABASES;" 2>/dev/null | wc -l)
    log_message "INFO" "数据库数量: $((db_count - 1))"
    
    # 检查存储引擎状态
    local innodb_status=$($MYSQL_BIN -u$MYSQL_USER -p$MYSQL_PASSWORD -e "SHOW ENGINE INNODB STATUS\G" 2>/dev/null | grep -c "ACTIVE")
    log_message "INFO" "InnoDB状态检查: $innodb_status"
    
    # 执行简单的完整性检查
    log_message "INFO" "执行表完整性检查..."
    $MYSQL_BIN -u$MYSQL_USER -p$MYSQL_PASSWORD -e "
        SELECT 
            table_schema,
            COUNT(*) as table_count,
            ROUND(SUM(data_length + index_length) / 1024 / 1024, 2) AS size_mb
        FROM information_schema.tables 
        WHERE table_schema NOT IN ('information_schema', 'performance_schema', 'mysql', 'sys')
        GROUP BY table_schema;
    " 2>/dev/null | tee -a "$RESTORE_LOG_FILE"
    
    log_message "INFO" "恢复验证完成"
}

# 函数：清理临时文件
cleanup_temp_files() {
    log_message "INFO" "清理临时文件..."
    
    if [ -d "$RESTORE_TEMP_DIR" ]; then
        rm -rf "$RESTORE_TEMP_DIR"
        log_message "INFO" "临时文件清理完成"
    fi
}

# 函数：回滚恢复
rollback_restore() {
    log_message "WARN" "开始回滚恢复操作..."
    
    # 检查是否有原始数据目录备份
    local original_backup_file="${RESTORE_TEMP_DIR}/original_datadir_backup"
    
    if [ -f "$original_backup_file" ]; then
        local original_backup_path=$(cat "$original_backup_file")
        
        if [ -d "$original_backup_path" ]; then
            log_message "INFO" "恢复原始数据目录..."
            
            # 停止MySQL服务
            stop_mysql_service
            
            # 删除当前数据目录
            rm -rf "${MYSQL_DATADIR:?}"
            
            # 恢复原始数据目录
            mv "$original_backup_path" "$MYSQL_DATADIR"
            
            # 设置权限
            chown -R mysql:mysql "$MYSQL_DATADIR"
            
            # 启动MySQL服务
            if start_mysql_service; then
                log_message "INFO" "成功回滚到原始状态"
            else
                log_message "ERROR" "回滚后MySQL服务启动失败"
            fi
        else
            log_message "ERROR" "原始数据目录备份不存在: $original_backup_path"
        fi
    else
        log_message "ERROR" "未找到原始数据目录备份信息"
    fi
}

# 函数：显示帮助信息
show_help() {
    cat << EOF
MySQL 5.7 恢复脚本 - CentOS 7

用法: $0 [选项]

选项:
  -f, --full BACKUP_NAME              执行全量恢复
  -i, --incremental FULL INCR1 INCR2  执行增量恢复
  -p, --point-in-time FULL DATETIME INCR1 INCR2  时点恢复
  -l, --list                          列出可用备份
  -v, --verify                        验证当前数据库状态
  -r, --rollback                      回滚恢复操作
  -c, --cleanup                       清理临时文件
  -h, --help                          显示帮助信息

示例:
  $0 --list                           # 列出所有备份
  $0 --full 20250124_020000_full      # 恢复指定全量备份
  $0 --incremental 20250124_020000_full 20250125_030000_incr 20250126_030000_incr
  $0 --point-in-time 20250124_020000_full "2025-01-26 14:30:00" 20250125_030000_incr
  $0 --rollback                       # 回滚到恢复前状态
  
警告: 
  - 恢复操作会覆盖当前数据，请确保已备份重要数据
  - 建议在测试环境中先验证恢复过程
  - 增量恢复需要按时间顺序提供备份名称
  
配置文件位置: $0.conf
日志文件位置: $RESTORE_LOG_FILE
EOF
}

# 主函数
main() {
    # 检查参数
    if [ $# -eq 0 ]; then
        show_help
        exit 1
    fi
    
    # 解析命令行参数
    case $1 in
        -f|--full)
            if [ -z "$2" ]; then
                log_message "ERROR" "请指定全量备份名称"
                exit 1
            fi
            ACTION="full"
            BACKUP_NAME=$2
            ;;
        -i|--incremental)
            if [ $# -lt 3 ]; then
                log_message "ERROR" "增量恢复需要至少指定全量备份和一个增量备份"
                exit 1
            fi
            ACTION="incremental"
            FULL_BACKUP_NAME=$2
            shift 2
            INCREMENTAL_BACKUPS=("$@")
            ;;
        -p|--point-in-time)
            if [ $# -lt 4 ]; then
                log_message "ERROR" "时点恢复需要指定全量备份、目标时间和至少一个增量备份"
                exit 1
            fi
            ACTION="point_in_time"
            FULL_BACKUP_NAME=$2
            TARGET_DATETIME=$3
            shift 3
            INCREMENTAL_BACKUPS=("$@")
            ;;
        -l|--list)
            ACTION="list"
            ;;
        -v|--verify)
            ACTION="verify"
            ;;
        -r|--rollback)
            ACTION="rollback"
            ;;
        -c|--cleanup)
            ACTION="cleanup"
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "错误: 无效的参数"
            show_help
            exit 1
            ;;
    esac
    
    # 执行操作
    log_message "INFO" "MySQL恢复脚本启动 - 操作: $ACTION"
    
    case $ACTION in
        "full")
            check_prerequisites
            full_restore "$BACKUP_NAME"
            ;;
        "incremental")
            check_prerequisites
            incremental_restore "$FULL_BACKUP_NAME" "${INCREMENTAL_BACKUPS[@]}"
            ;;
        "point_in_time")
            check_prerequisites
            point_in_time_restore "$FULL_BACKUP_NAME" "$TARGET_DATETIME" "${INCREMENTAL_BACKUPS[@]}"
            ;;
        "list")
            list_available_backups
            ;;
        "verify")
            verify_restore
            ;;
        "rollback")
            check_prerequisites
            rollback_restore
            ;;
        "cleanup")
            cleanup_temp_files
            ;;
    esac
    
    log_message "INFO" "恢复操作完成"
}

# 信号处理 - 清理临时文件
trap cleanup_temp_files EXIT INT TERM

# 脚本入口
main "$@"