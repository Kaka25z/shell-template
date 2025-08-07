#!/bin/bash
#
# Nginx健康检查脚本
# 用于keepalived监控nginx状态，当nginx停止时自动停止keepalived
# 当nginx恢复时自动启动keepalived
#
# 作者: Keepalived监控脚本
# 版本: 1.0
# 日期: 2025-01-18

# 配置参数
NGINX_PROCESS_NAME="nginx"
KEEPALIVED_SERVICE="keepalived"
LOG_FILE="/var/log/check_nginx.log"
STATE_FILE="/var/run/check_nginx.state"

# 日志函数
log_message() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $message" >> "$LOG_FILE"
}

# 检查nginx进程是否存在
check_nginx_process() {
    # 使用ps命令检查nginx主进程
    if ps aux | grep -v grep | grep -q "nginx: master process"; then
        return 0  # nginx正在运行
    else
        return 1  # nginx未运行
    fi
}

# 检查keepalived服务状态
check_keepalived_status() {
    if systemctl is-active --quiet "$KEEPALIVED_SERVICE"; then
        return 0  # keepalived正在运行
    else
        return 1  # keepalived未运行
    fi
}

# 启动keepalived服务
start_keepalived() {
    log_message "INFO" "正在启动keepalived服务..."
    if systemctl start "$KEEPALIVED_SERVICE"; then
        log_message "INFO" "keepalived服务启动成功"
        echo "running" > "$STATE_FILE"
        return 0
    else
        log_message "ERROR" "keepalived服务启动失败"
        return 1
    fi
}

# 停止keepalived服务
stop_keepalived() {
    log_message "INFO" "正在停止keepalived服务..."
    if systemctl stop "$KEEPALIVED_SERVICE"; then
        log_message "INFO" "keepalived服务停止成功"
        echo "stopped" > "$STATE_FILE"
        return 0
    else
        log_message "ERROR" "keepalived服务停止失败"
        return 1
    fi
}

# 读取上次状态
get_last_state() {
    if [ -f "$STATE_FILE" ]; then
        cat "$STATE_FILE"
    else
        echo "unknown"
    fi
}

# 主函数
main() {
    # 确保日志目录存在
    mkdir -p "$(dirname "$LOG_FILE")"
    
    # 获取上次状态
    last_state=$(get_last_state)
    
    # 检查nginx状态
    if check_nginx_process; then
        # nginx正在运行
        if ! check_keepalived_status; then
            # keepalived未运行，需要启动
            log_message "INFO" "检测到nginx正在运行，但keepalived未运行"
            start_keepalived
        else
            # 两个服务都在运行，检查是否需要记录状态变化
            if [ "$last_state" != "running" ]; then
                log_message "INFO" "nginx和keepalived都在正常运行"
                echo "running" > "$STATE_FILE"
            fi
        fi
        # 返回0表示检查成功
        exit 0
    else
        # nginx未运行
        log_message "WARNING" "检测到nginx未运行"
        if check_keepalived_status; then
            # keepalived正在运行，需要停止
            log_message "WARNING" "nginx已停止，正在停止keepalived"
            stop_keepalived
        else
            # 两个服务都未运行，检查是否需要记录状态变化
            if [ "$last_state" != "stopped" ]; then
                log_message "INFO" "nginx和keepalived都已停止"
                echo "stopped" > "$STATE_FILE"
            fi
        fi
        # 返回1表示nginx未运行
        exit 1
    fi
}

# 执行主函数
main