#!/bin/bash
#
# MySQL 5.7 备份脚本 - 适用于 CentOS 7
# 基于Percona XtraBackup进行全量和增量备份
# 作者: MySQL备份管理系统
# 版本: 1.0
# 日期: 2025-01-24
#

# 配置变量
MYSQL_USER="backup_user"
MYSQL_PASSWORD=""
MYSQL_HOST="localhost"
MYSQL_PORT=3306
MYSQL_SOCKET="/tmp/mysql.sock"

# 备份配置
BACKUP_BASE_DIR="/data/backup"
FULL_BACKUP_DIR="${BACKUP_BASE_DIR}/full"
INCR_BACKUP_DIR="${BACKUP_BASE_DIR}/incremental"
BINLOG_BACKUP_DIR="${BACKUP_BASE_DIR}/binlog"
BACKUP_LOG_DIR="/var/log/mysql-backup"
BACKUP_LOG_FILE="${BACKUP_LOG_DIR}/backup.log"

# 保留策略
FULL_BACKUP_RETENTION=4      # 保留4个全量备份（约1个月）
INCR_BACKUP_RETENTION=7      # 保留7天增量备份
BINLOG_RETENTION_DAYS=30     # 保留30天binlog

# XtraBackup配置
INNOBACKUPEX_BIN="/usr/bin/innobackupex"
XTRABACKUP_PARALLEL=4        # 并行线程数
XTRABACKUP_COMPRESS="true"   # 启用压缩
XTRABACKUP_THROTTLE=100      # I/O限制（MB/s）

# 邮件告警配置
ALERT_EMAIL="admin@example.com"
SMTP_SERVER="localhost"

# 系统工具
MYSQL_BIN="/usr/bin/mysql"
MYSQLADMIN_BIN="/usr/bin/mysqladmin"
GZIP_BIN="/usr/bin/gzip"
TAR_BIN="/usr/bin/tar"

# 日期时间
DATE=$(date +%Y%m%d_%H%M%S)
WEEK_DAY=$(date +%u)

# 颜色代码
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 函数：日志记录
log_message() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case $level in
        "INFO")
            echo -e "${GREEN}[INFO]${NC} $timestamp - $message" | tee -a "$BACKUP_LOG_FILE"
            ;;
        "WARN")
            echo -e "${YELLOW}[WARN]${NC} $timestamp - $message" | tee -a "$BACKUP_LOG_FILE"
            ;;
        "ERROR")
            echo -e "${RED}[ERROR]${NC} $timestamp - $message" | tee -a "$BACKUP_LOG_FILE"
            ;;
    esac
}

# 函数：检查环境
check_environment() {
    log_message "INFO" "开始环境检查..."
    
    # 检查操作系统
    if [ ! -f /etc/redhat-release ]; then
        log_message "ERROR" "此脚本仅支持 CentOS/RHEL 系统"
        exit 1
    fi
    
    local os_version=$(cat /etc/redhat-release)
    log_message "INFO" "操作系统: $os_version"
    
    # 检查MySQL版本
    local mysql_version=$($MYSQL_BIN --version 2>/dev/null | grep -o '5\.7\.[0-9]*')
    if [ -z "$mysql_version" ]; then
        log_message "ERROR" "未找到MySQL 5.7版本"
        exit 1
    fi
    log_message "INFO" "MySQL版本: $mysql_version"
    
    # 检查innobackupex
    if [ ! -x "$INNOBACKUPEX_BIN" ]; then
        log_message "ERROR" "innobackupex未安装或不可执行: $INNOBACKUPEX_BIN"
        exit 1
    fi
    
    local xtrabackup_version=$($INNOBACKUPEX_BIN --version 2>&1 | head -1)
    log_message "INFO" "XtraBackup版本: $xtrabackup_version"
    
    # 检查MySQL连接
    if ! $MYSQLADMIN_BIN -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD ping >/dev/null 2>&1; then
        log_message "ERROR" "无法连接到MySQL服务器"
        exit 1
    fi
    log_message "INFO" "MySQL连接测试成功"
    
    # 检查磁盘空间
    check_disk_space
    
    log_message "INFO" "环境检查完成"
}

# 函数：检查磁盘空间
check_disk_space() {
    local backup_disk_usage=$(df -h "$BACKUP_BASE_DIR" | awk 'NR==2 {print $5}' | sed 's/%//')
    local available_space=$(df -BG "$BACKUP_BASE_DIR" | awk 'NR==2 {print $4}' | sed 's/G//')
    
    log_message "INFO" "备份目录磁盘使用率: ${backup_disk_usage}%"
    log_message "INFO" "备份目录可用空间: ${available_space}GB"
    
    if [ "$backup_disk_usage" -gt 85 ]; then
        log_message "WARN" "备份目录磁盘使用率过高: ${backup_disk_usage}%"
        send_alert "磁盘空间警告" "备份目录磁盘使用率达到${backup_disk_usage}%"
    fi
    
    # 估算数据库大小
    local db_size=$(mysql -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD -e "SELECT ROUND(SUM(data_length + index_length) / 1024 / 1024 / 1024, 2) AS DB_Size_GB FROM information_schema.tables;" 2>/dev/null | tail -1)
    log_message "INFO" "数据库大小: ${db_size}GB"
    
    if [ $(echo "$available_space < $db_size * 2" | bc -l) -eq 1 ]; then
        log_message "ERROR" "可用空间不足，无法进行备份"
        exit 1
    fi
}

# 函数：创建备份目录
create_backup_dirs() {
    for dir in "$BACKUP_BASE_DIR" "$FULL_BACKUP_DIR" "$INCR_BACKUP_DIR" "$BINLOG_BACKUP_DIR" "$BACKUP_LOG_DIR"; do
        if [ ! -d "$dir" ]; then
            mkdir -p "$dir"
            if [ $? -eq 0 ]; then
                log_message "INFO" "创建目录: $dir"
                chown mysql:mysql "$dir"
                chmod 750 "$dir"
            else
                log_message "ERROR" "无法创建目录: $dir"
                exit 1
            fi
        fi
    done
}

# 函数：获取最新的全量备份
get_latest_full_backup() {
    ls -1t "$FULL_BACKUP_DIR"/ 2>/dev/null | head -1
}

# 函数：获取最新的增量备份
get_latest_incremental_backup() {
    ls -1t "$INCR_BACKUP_DIR"/ 2>/dev/null | head -1
}

# 函数：全量备份
full_backup() {
    log_message "INFO" "开始执行全量备份..."
    
    local backup_dir="${FULL_BACKUP_DIR}/${DATE}_full"
    local backup_start_time=$(date)
    
    # 记录备份开始的LSN
    local start_lsn=$($MYSQL_BIN -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD -e "SHOW ENGINE INNODB STATUS\G" 2>/dev/null | grep "Log sequence number" | awk '{print $4}')
    log_message "INFO" "备份开始LSN: $start_lsn"
    
    # 执行innobackupex全量备份
    $INNOBACKUPEX_BIN \
        --host=$MYSQL_HOST \
        --port=$MYSQL_PORT \
        --user=$MYSQL_USER \
        --password=$MYSQL_PASSWORD \
        --parallel=$XTRABACKUP_PARALLEL \
        --compress \
        --compress-threads=$XTRABACKUP_PARALLEL \
        --no-timestamp \
        "$backup_dir" 2>"${backup_dir}.log"
    
    local backup_result=$?
    local backup_end_time=$(date)
    
    if [ $backup_result -eq 0 ]; then
        # 记录备份结束的LSN
        local end_lsn=$($MYSQL_BIN -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD -e "SHOW ENGINE INNODB STATUS\G" 2>/dev/null | grep "Log sequence number" | awk '{print $4}')
        log_message "INFO" "备份结束LSN: $end_lsn"
        
        # 压缩备份目录为tar包
        local backup_tar="${backup_dir}.tar.gz"
        tar -czf "$backup_tar" -C "$(dirname "$backup_dir")" "$(basename "$backup_dir")"
        
        # 生成校验和
        local checksum=$(md5sum "$backup_tar" | awk '{print $1}')
        
        # 创建备份元数据
        cat > "${backup_dir}.meta" << EOF
backup_type=full
backup_date=$DATE
start_time=$backup_start_time
end_time=$backup_end_time
start_lsn=$start_lsn
end_lsn=$end_lsn
checksum=$checksum
mysql_version=$(mysql --version)
xtrabackup_version=$($INNOBACKUPEX_BIN --version 2>&1 | head -1)
backup_size=$(du -h "$backup_tar" | awk '{print $1}')
EOF
        
        log_message "INFO" "全量备份完成: $backup_tar"
        log_message "INFO" "备份大小: $(du -h "$backup_tar" | awk '{print $1}')"
        log_message "INFO" "校验和: $checksum"
        
        # 清理临时目录
        [ -d "$backup_dir" ] && rm -rf "$backup_dir"
        
        # 清理旧的全量备份
        cleanup_old_backups "full"
        
    else
        log_message "ERROR" "全量备份失败，退出码: $backup_result"
        [ -f "${backup_dir}.log" ] && cat "${backup_dir}.log" >> "$BACKUP_LOG_FILE"
        exit 1
    fi
}

# 函数：增量备份
incremental_backup() {
    log_message "INFO" "开始执行增量备份..."
    
    # 获取基准备份目录
    local base_backup_dir=""
    local latest_incr=$(get_latest_incremental_backup)
    
    if [ -n "$latest_incr" ] && [ -f "${INCR_BACKUP_DIR}/${latest_incr}.meta" ]; then
        # 解压最新的增量备份作为基准
        local incr_tar="${INCR_BACKUP_DIR}/${latest_incr}.tar.gz"
        base_backup_dir="${INCR_BACKUP_DIR}/${latest_incr}_extracted"
        mkdir -p "$base_backup_dir"
        tar -xzf "$incr_tar" -C "$base_backup_dir" --strip-components=1
        log_message "INFO" "基于增量备份: $latest_incr"
    else
        local latest_full=$(get_latest_full_backup)
        if [ -z "$latest_full" ]; then
            log_message "ERROR" "未找到全量备份，无法执行增量备份"
            exit 1
        fi
        # 解压全量备份作为基准
        local full_tar="${FULL_BACKUP_DIR}/${latest_full}.tar.gz"
        base_backup_dir="${FULL_BACKUP_DIR}/${latest_full}_extracted"
        mkdir -p "$base_backup_dir"
        tar -xzf "$full_tar" -C "$base_backup_dir" --strip-components=1
        log_message "INFO" "基于全量备份: $latest_full"
    fi
    
    local backup_dir="${INCR_BACKUP_DIR}/${DATE}_incr"
    local backup_start_time=$(date)
    
    # 获取基准备份的LSN
    local base_lsn=""
    if [ -f "${base_backup_dir}/xtrabackup_checkpoints" ]; then
        base_lsn=$(grep "to_lsn" "${base_backup_dir}/xtrabackup_checkpoints" | awk '{print $3}')
    fi
    log_message "INFO" "基准LSN: $base_lsn"
    
    # 执行innobackupex增量备份
    $INNOBACKUPEX_BIN \
        --host=$MYSQL_HOST \
        --port=$MYSQL_PORT \
        --user=$MYSQL_USER \
        --password=$MYSQL_PASSWORD \
        --parallel=$XTRABACKUP_PARALLEL \
        --compress \
        --compress-threads=$XTRABACKUP_PARALLEL \
        --incremental \
        --incremental-basedir="$base_backup_dir" \
        --no-timestamp \
        "$backup_dir" 2>"${backup_dir}.log"
    
    local backup_result=$?
    local backup_end_time=$(date)
    
    if [ $backup_result -eq 0 ]; then
        # 记录备份结束的LSN
        local end_lsn=$($MYSQL_BIN -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD -e "SHOW ENGINE INNODB STATUS\G" 2>/dev/null | grep "Log sequence number" | awk '{print $4}')
        
        # 压缩备份目录为tar包
        local backup_tar="${backup_dir}.tar.gz"
        tar -czf "$backup_tar" -C "$(dirname "$backup_dir")" "$(basename "$backup_dir")"
        
        # 生成校验和
        local checksum=$(md5sum "$backup_tar" | awk '{print $1}')
        
        # 创建备份元数据
        cat > "${backup_dir}.meta" << EOF
backup_type=incremental
backup_date=$DATE
start_time=$backup_start_time
end_time=$backup_end_time
base_backup_dir=$base_backup_dir
base_lsn=$base_lsn
end_lsn=$end_lsn
checksum=$checksum
mysql_version=$(mysql --version)
xtrabackup_version=$($INNOBACKUPEX_BIN --version 2>&1 | head -1)
backup_size=$(du -h "$backup_tar" | awk '{print $1}')
EOF
        
        log_message "INFO" "增量备份完成: $backup_tar"
        log_message "INFO" "备份大小: $(du -h "$backup_tar" | awk '{print $1}')"
        log_message "INFO" "校验和: $checksum"
        
        # 清理临时目录和解压的基准备份
        [ -d "$backup_dir" ] && rm -rf "$backup_dir"
        [ -d "$base_backup_dir" ] && rm -rf "$base_backup_dir"
        
        # 清理旧的增量备份
        cleanup_old_backups "incremental"
        
    else
        log_message "ERROR" "增量备份失败，退出码: $backup_result"
        [ -f "${backup_dir}.log" ] && cat "${backup_dir}.log" >> "$BACKUP_LOG_FILE"
        exit 1
    fi
}

# 函数：二进制日志备份
binlog_backup() {
    log_message "INFO" "开始备份二进制日志..."
    
    local binlog_dir="${BINLOG_BACKUP_DIR}/${DATE}"
    mkdir -p "$binlog_dir"
    
    # 获取当前binlog文件列表
    local binlog_files=$($MYSQL_BIN -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD -e "SHOW BINARY LOGS;" 2>/dev/null | awk 'NR>1 {print $1}')
    
    # 获取MySQL binlog目录
    local mysql_datadir=$($MYSQL_BIN -h $MYSQL_HOST -P $MYSQL_PORT -u $MYSQL_USER -p$MYSQL_PASSWORD -e "SELECT @@datadir;" 2>/dev/null | tail -1)
    
    local copied_count=0
    for binlog in $binlog_files; do
        local src_file="${mysql_datadir}${binlog}"
        local dst_file="${binlog_dir}/${binlog}"
        
        if [ -f "$src_file" ] && [ ! -f "$dst_file" ]; then
            cp "$src_file" "$dst_file"
            if [ $? -eq 0 ]; then
                log_message "INFO" "复制binlog文件: $binlog"
                ((copied_count++))
            else
                log_message "WARN" "复制binlog文件失败: $binlog"
            fi
        fi
    done
    
    # 复制binlog索引文件
    local binlog_index="${mysql_datadir}mysql-bin.index"
    if [ -f "$binlog_index" ]; then
        cp "$binlog_index" "${binlog_dir}/"
        log_message "INFO" "复制binlog索引文件"
    fi
    
    log_message "INFO" "binlog备份完成，复制文件数: $copied_count"
    
    # 清理旧的binlog备份
    cleanup_old_binlog_backups
}

# 函数：清理旧备份
cleanup_old_backups() {
    local backup_type=$1
    local backup_dir=""
    local retention=0
    
    case $backup_type in
        "full")
            backup_dir="$FULL_BACKUP_DIR"
            retention=$FULL_BACKUP_RETENTION
            ;;
        "incremental")
            backup_dir="$INCR_BACKUP_DIR"
            retention=$INCR_BACKUP_RETENTION
            ;;
    esac
    
    log_message "INFO" "清理旧的${backup_type}备份，保留最近${retention}个"
    
    # 获取需要删除的备份列表
    local backups_to_delete=$(ls -1t "$backup_dir"/*.tar.gz 2>/dev/null | tail -n +$((retention + 1)))
    
    for backup in $backups_to_delete; do
        local backup_base="${backup%.*.*}"
        
        # 删除备份文件和元数据
        rm -f "${backup_base}.tar.gz" "${backup_base}.meta" "${backup_base}.log"
        
        if [ $? -eq 0 ]; then
            log_message "INFO" "删除旧备份: $(basename "$backup")"
        else
            log_message "WARN" "删除备份失败: $(basename "$backup")"
        fi
    done
}

# 函数：清理旧的binlog备份
cleanup_old_binlog_backups() {
    log_message "INFO" "清理${BINLOG_RETENTION_DAYS}天前的binlog备份"
    
    find "$BINLOG_BACKUP_DIR" -type d -mtime +$BINLOG_RETENTION_DAYS -exec rm -rf {} \; 2>/dev/null
    
    log_message "INFO" "binlog备份清理完成"
}

# 函数：发送告警邮件
send_alert() {
    local subject=$1
    local message=$2
    
    if [ -n "$ALERT_EMAIL" ] && command -v mail >/dev/null 2>&1; then
        echo "$message" | mail -s "MySQL备份告警: $subject" "$ALERT_EMAIL"
        log_message "INFO" "发送告警邮件: $subject"
    fi
}

# 函数：验证备份完整性
verify_backup() {
    local backup_file=$1
    
    if [ ! -f "$backup_file" ]; then
        log_message "ERROR" "备份文件不存在: $backup_file"
        return 1
    fi
    
    local meta_file="${backup_file%.*.*}.meta"
    if [ -f "$meta_file" ]; then
        local stored_checksum=$(grep "checksum=" "$meta_file" | cut -d'=' -f2)
        local current_checksum=$(md5sum "$backup_file" | awk '{print $1}')
        
        if [ "$stored_checksum" = "$current_checksum" ]; then
            log_message "INFO" "备份文件校验成功: $(basename "$backup_file")"
            return 0
        else
            log_message "ERROR" "备份文件校验失败: $(basename "$backup_file")"
            return 1
        fi
    else
        log_message "WARN" "未找到元数据文件: $meta_file"
        return 1
    fi
}

# 函数：显示帮助信息
show_help() {
    cat << EOF
MySQL 5.7 备份脚本 - CentOS 7

用法: $0 [选项]

选项:
  -f, --full              执行全量备份
  -i, --incremental       执行增量备份  
  -b, --binlog           备份二进制日志
  -a, --auto             自动备份（周日全量，其他增量）
  -v, --verify FILE      验证备份文件完整性
  -c, --cleanup          清理过期备份
  -s, --status           显示备份状态
  -h, --help             显示帮助信息

示例:
  $0 --full                      # 执行全量备份
  $0 --incremental               # 执行增量备份
  $0 --auto                      # 自动备份策略
  $0 --verify /path/backup.tar.gz  # 验证备份
  
配置文件位置: $0.conf
日志文件位置: $BACKUP_LOG_FILE
EOF
}

# 函数：显示备份状态
show_status() {
    echo "=== MySQL备份状态 ==="
    echo "最新全量备份: $(get_latest_full_backup)"
    echo "最新增量备份: $(get_latest_incremental_backup)"
    echo
    echo "全量备份列表:"
    ls -la "$FULL_BACKUP_DIR"/*.tar.gz 2>/dev/null | tail -5
    echo
    echo "增量备份列表:"
    ls -la "$INCR_BACKUP_DIR"/*.tar.gz 2>/dev/null | tail -5
    echo
    echo "磁盘使用情况:"
    df -h "$BACKUP_BASE_DIR"
}

# 主函数
main() {
    # 解析命令行参数
    case $1 in
        -f|--full)
            ACTION="full"
            ;;
        -i|--incremental)
            ACTION="incremental"
            ;;
        -b|--binlog)
            ACTION="binlog"
            ;;
        -a|--auto)
            ACTION="auto"
            ;;
        -v|--verify)
            ACTION="verify"
            VERIFY_FILE=$2
            ;;
        -c|--cleanup)
            ACTION="cleanup"
            ;;
        -s|--status)
            ACTION="status"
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
    
    # 初始化
    create_backup_dirs
    
    # 开始备份流程
    log_message "INFO" "MySQL备份脚本启动 - 操作: $ACTION"
    
    case $ACTION in
        "full")
            check_environment
            full_backup
            binlog_backup
            ;;
        "incremental")
            check_environment
            incremental_backup
            binlog_backup
            ;;
        "binlog")
            check_environment
            binlog_backup
            ;;
        "auto")
            check_environment
            if [ $WEEK_DAY -eq 7 ]; then
                log_message "INFO" "周日执行全量备份"
                full_backup
            else
                log_message "INFO" "工作日执行增量备份"
                incremental_backup
            fi
            binlog_backup
            ;;
        "verify")
            if [ -z "$VERIFY_FILE" ]; then
                log_message "ERROR" "请指定要验证的备份文件"
                exit 1
            fi
            verify_backup "$VERIFY_FILE"
            ;;
        "cleanup")
            cleanup_old_backups "full"
            cleanup_old_backups "incremental"
            cleanup_old_binlog_backups
            ;;
        "status")
            show_status
            ;;
    esac
    
    log_message "INFO" "备份操作完成"
}

# 脚本入口
if [ $# -eq 0 ]; then
    show_help
    exit 1
fi

main "$@"