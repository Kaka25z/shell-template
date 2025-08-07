#!/bin/bash
#
# Nginx-Keepalived独立监控脚本
# 持续监控nginx状态，并根据nginx状态控制keepalived服务
# 作为独立服务运行，不依赖于keepalived
#
# 作者: Nginx-Keepalived监控服务
# 版本: 2.0
# 日期: 2025-01-18

# 配置参数
NGINX_PROCESS_NAME="nginx"
KEEPALIVED_SERVICE="keepalived"
LOG_FILE="/var/log/nginx-keepalived-monitor.log"
STATE_FILE="/var/run/nginx-keepalived-monitor.state"
CHECK_INTERVAL=1  # 检查间隔（秒）
NGINX_START_WAIT=3  # nginx恢复后等待启动keepalived的时间（秒）

# 日志函数
log_message() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $message" | tee -a "$LOG_FILE"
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
    if systemctl is-active --quiet "$KEEPALIVED_SERVICE" 2>/dev/null; then
        return 0  # keepalived正在运行
    else
        return 1  # keepalived未运行
    fi
}

# 启动keepalived服务
start_keepalived() {
    log_message "INFO" "正在启动keepalived服务..."
    if systemctl start "$KEEPALIVED_SERVICE" 2>&1 | tee -a "$LOG_FILE"; then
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
    if systemctl stop "$KEEPALIVED_SERVICE" 2>&1 | tee -a "$LOG_FILE"; then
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

# 信号处理函数
cleanup() {
    log_message "INFO" "监控服务正在停止..."
    echo "stopped" > "$STATE_FILE"
    exit 0
}

# 主监控循环
monitor_loop() {
    local nginx_down_count=0
    local nginx_recovery_wait=0
    
    while true; do
        # 检查nginx状态
        if check_nginx_process; then
            # nginx正在运行
            nginx_down_count=0
            
            # 如果之前nginx是down的，可能需要等待一下再启动keepalived
            if [ $nginx_recovery_wait -gt 0 ]; then
                nginx_recovery_wait=$((nginx_recovery_wait - 1))
                log_message "INFO" "nginx已恢复，等待${nginx_recovery_wait}秒后启动keepalived..."
                sleep $CHECK_INTERVAL
                continue
            fi
            
            if ! check_keepalived_status; then
                # keepalived未运行，需要启动
                log_message "INFO" "检测到nginx正在运行，但keepalived未运行"
                if start_keepalived; then
                    log_message "INFO" "keepalived服务已成功启动"
                else
                    log_message "ERROR" "keepalived服务启动失败，将在下次检查时重试"
                fi
            fi
        else
            # nginx未运行
            nginx_down_count=$((nginx_down_count + 1))
            
            # 设置恢复等待计数器
            nginx_recovery_wait=$NGINX_START_WAIT
            
            if [ $nginx_down_count -eq 1 ]; then
                log_message "WARNING" "首次检测到nginx未运行"
            fi
            
            if check_keepalived_status; then
                # keepalived正在运行，需要停止
                log_message "WARNING" "nginx已停止，正在停止keepalived"
                if stop_keepalived; then
                    log_message "INFO" "keepalived服务已成功停止"
                else
                    log_message "ERROR" "keepalived服务停止失败，将在下次检查时重试"
                fi
            fi
        fi
        
        # 等待下次检查
        sleep $CHECK_INTERVAL
    done
}

# 主函数
main() {
    # 检查是否以root权限运行
    if [ "$EUID" -ne 0 ]; then
        echo "错误：此脚本需要root权限运行"
        exit 1
    fi
    
    # 确保日志目录存在
    mkdir -p "$(dirname "$LOG_FILE")"
    mkdir -p "$(dirname "$STATE_FILE")"
    
    # 设置信号处理
    trap cleanup SIGINT SIGTERM
    
    log_message "INFO" "Nginx-Keepalived监控服务启动"
    log_message "INFO" "检查间隔: ${CHECK_INTERVAL}秒"
    log_message "INFO" "Nginx恢复等待时间: ${NGINX_START_WAIT}秒"
    
    # 启动监控循环
    monitor_loop
}

# 执行主函数
main "$@"