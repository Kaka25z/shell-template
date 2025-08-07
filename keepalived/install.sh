#!/bin/bash
#
# Nginx-Keepalived监控服务安装脚本
# 用于安装和配置监控服务
#

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 打印带颜色的消息
print_message() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

# 检查是否以root权限运行
check_root() {
    if [ "$EUID" -ne 0 ]; then
        print_message $RED "错误：此脚本需要root权限运行"
        exit 1
    fi
}

# 检查系统是否支持systemd
check_systemd() {
    if ! command -v systemctl &> /dev/null; then
        print_message $RED "错误：系统不支持systemd"
        exit 1
    fi
}

# 安装监控脚本
install_monitor_script() {
    print_message $GREEN "正在安装监控脚本..."
    
    # 复制脚本到系统目录
    cp nginx-keepalived-monitor.sh /usr/local/bin/
    chmod +x /usr/local/bin/nginx-keepalived-monitor.sh
    
    print_message $GREEN "监控脚本安装完成"
}

# 安装systemd服务
install_systemd_service() {
    print_message $GREEN "正在安装systemd服务..."
    
    # 复制服务文件
    cp nginx-keepalived-monitor.service /etc/systemd/system/
    
    # 重新加载systemd配置
    systemctl daemon-reload
    
    print_message $GREEN "systemd服务安装完成"
}

# 配置日志轮转
setup_logrotate() {
    print_message $GREEN "正在配置日志轮转..."
    
    cat > /etc/logrotate.d/nginx-keepalived-monitor << EOF
/var/log/nginx-keepalived-monitor.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    create 0644 root root
    postrotate
        systemctl reload nginx-keepalived-monitor.service > /dev/null 2>&1 || true
    endscript
}
EOF
    
    print_message $GREEN "日志轮转配置完成"
}

# 启动服务
start_service() {
    print_message $GREEN "正在启动监控服务..."
    
    # 启用服务开机自启
    systemctl enable nginx-keepalived-monitor.service
    
    # 启动服务
    systemctl start nginx-keepalived-monitor.service
    
    # 检查服务状态
    if systemctl is-active --quiet nginx-keepalived-monitor.service; then
        print_message $GREEN "监控服务启动成功"
    else
        print_message $RED "监控服务启动失败"
        systemctl status nginx-keepalived-monitor.service
        exit 1
    fi
}

# 显示安装信息
show_info() {
    echo
    print_message $GREEN "========================================="
    print_message $GREEN "Nginx-Keepalived监控服务安装完成！"
    print_message $GREEN "========================================="
    echo
    print_message $YELLOW "服务管理命令："
    echo "  启动服务: systemctl start nginx-keepalived-monitor"
    echo "  停止服务: systemctl stop nginx-keepalived-monitor"
    echo "  重启服务: systemctl restart nginx-keepalived-monitor"
    echo "  查看状态: systemctl status nginx-keepalived-monitor"
    echo "  查看日志: journalctl -u nginx-keepalived-monitor -f"
    echo
    print_message $YELLOW "日志文件位置："
    echo "  /var/log/nginx-keepalived-monitor.log"
    echo
}

# 主函数
main() {
    print_message $GREEN "开始安装Nginx-Keepalived监控服务..."
    
    # 检查环境
    check_root
    check_systemd
    
    # 执行安装步骤
    install_monitor_script
    install_systemd_service
    setup_logrotate
    start_service
    
    # 显示安装信息
    show_info
}

# 执行主函数
main