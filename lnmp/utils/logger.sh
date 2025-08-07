#!/bin/bash
# 日志记录模块

# 日志级别定义
LOG_LEVEL_DEBUG=0
LOG_LEVEL_INFO=1
LOG_LEVEL_WARNING=2
LOG_LEVEL_ERROR=3

# 默认日志级别
LOG_LEVEL=${LOG_LEVEL:-$LOG_LEVEL_INFO}

# 日志文件路径
LOG_DIR="/var/log"
LOG_FILE="${LOG_DIR}/lnmp-discuz-install.log"

# 确保日志目录存在
mkdir -p "$LOG_DIR"

# 日志格式化函数
log_format() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $message"
}

# 写入日志文件
write_log() {
    local level=$1
    local message=$2
    local formatted_message=$(log_format "$level" "$message")
    
    # 写入日志文件
    echo "$formatted_message" >> "$LOG_FILE"
    
    # 根据级别决定是否输出到控制台
    case "$level" in
        "DEBUG")
            [[ $LOG_LEVEL -le $LOG_LEVEL_DEBUG ]] && echo -e "${BLUE}$formatted_message${NC}"
            ;;
        "INFO")
            [[ $LOG_LEVEL -le $LOG_LEVEL_INFO ]] && echo -e "${GREEN}$formatted_message${NC}"
            ;;
        "WARNING")
            [[ $LOG_LEVEL -le $LOG_LEVEL_WARNING ]] && echo -e "${YELLOW}$formatted_message${NC}"
            ;;
        "ERROR")
            [[ $LOG_LEVEL -le $LOG_LEVEL_ERROR ]] && echo -e "${RED}$formatted_message${NC}"
            ;;
    esac
}

# 日志函数
log_debug() {
    write_log "DEBUG" "$1"
}

log_info() {
    write_log "INFO" "$1"
}

log_warning() {
    write_log "WARNING" "$1"
}

log_error() {
    write_log "ERROR" "$1"
}

# 日志分隔线
log_separator() {
    local char=${1:-"="}
    local width=${2:-60}
    local line=$(printf '%*s' "$width" | tr ' ' "$char")
    echo "$line" >> "$LOG_FILE"
    [[ $LOG_LEVEL -le $LOG_LEVEL_INFO ]] && echo "$line"
}

# 记录命令执行
log_command() {
    local command=$1
    log_info "执行命令: $command"
    
    # 执行命令并记录输出
    local output_file=$(mktemp)
    local error_file=$(mktemp)
    
    # 执行命令
    eval "$command" > "$output_file" 2> "$error_file"
    local exit_code=$?
    
    # 记录标准输出
    if [[ -s "$output_file" ]]; then
        log_debug "命令输出:"
        while IFS= read -r line; do
            log_debug "  $line"
        done < "$output_file"
    fi
    
    # 记录错误输出
    if [[ -s "$error_file" ]]; then
        log_error "命令错误:"
        while IFS= read -r line; do
            log_error "  $line"
        done < "$error_file"
    fi
    
    # 清理临时文件
    rm -f "$output_file" "$error_file"
    
    # 记录退出码
    if [[ $exit_code -eq 0 ]]; then
        log_info "命令执行成功 (退出码: $exit_code)"
    else
        log_error "命令执行失败 (退出码: $exit_code)"
    fi
    
    return $exit_code
}

# 记录脚本开始
log_script_start() {
    local script_name=$1
    log_separator "="
    log_info "开始执行脚本: $script_name"
    log_info "执行时间: $(date)"
    log_info "执行用户: $(whoami)"
    log_info "工作目录: $(pwd)"
    log_separator "-"
}

# 记录脚本结束
log_script_end() {
    local script_name=$1
    local exit_code=$2
    log_separator "-"
    if [[ $exit_code -eq 0 ]]; then
        log_info "脚本执行成功: $script_name"
    else
        log_error "脚本执行失败: $script_name (退出码: $exit_code)"
    fi
    log_info "结束时间: $(date)"
    log_separator "="
}

# 记录步骤
log_step() {
    local step_num=$1
    local step_desc=$2
    log_separator "-" 40
    log_info "步骤 $step_num: $step_desc"
    log_separator "-" 40
}

# 记录进度
log_progress() {
    local current=$1
    local total=$2
    local desc=$3
    local percent=$((current * 100 / total))
    log_info "进度: [$current/$total] $percent% - $desc"
}

# 错误处理
log_error_exit() {
    local message=$1
    local exit_code=${2:-1}
    log_error "$message"
    log_error "脚本异常退出 (退出码: $exit_code)"
    exit $exit_code
}

# 导出函数
export -f log_debug log_info log_warning log_error
export -f log_separator log_command log_script_start log_script_end
export -f log_step log_progress log_error_exit
export LOG_FILE LOG_LEVEL