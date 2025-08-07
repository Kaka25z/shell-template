#!/bin/bash

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 脚本目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$SCRIPT_DIR/src"

# 日志函数
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 调用Nginx管理模块
nginx_main() {
    local nginx_script="$SRC_DIR/nginx_manager.sh"
    
    if [ -f "$nginx_script" ]; then
        log_info "启动Nginx管理模块..."
        chmod +x "$nginx_script"
        bash "$nginx_script"
    else
        log_error "Nginx管理脚本不存在: $nginx_script"
        log_info "请确保 nginx_manager.sh 文件在 src 目录中"
    fi
}

# 主菜单
show_menu() {
    clear
    echo -e "${BLUE}==============================${NC}"
    echo -e "${BLUE}     Web服务器管理脚本        ${NC}"
    echo -e "${BLUE}==============================${NC}"
    echo "1. Nginx管理"
    echo "2. PHP管理"
    echo "0. 退出"
    echo -e "${BLUE}==============================${NC}"
}

# PHP管理菜单
show_php_menu() {
    clear
    echo -e "${BLUE}==============================${NC}"
    echo -e "${BLUE}        PHP 管理菜单          ${NC}"
    echo -e "${BLUE}==============================${NC}"
    echo "1. 安装PHP7 (源码编译)"
    echo "2. 查看PHP状态"
    echo "3. 重启PHP-FPM服务"
    echo "0. 返回主菜单"
    echo -e "${BLUE}==============================${NC}"
}

# 调用PHP安装脚本
install_php7() {
    local php_script="$SRC_DIR/php7_modified.sh"
    
    if [ -f "$php_script" ]; then
        log_info "调用PHP7安装脚本..."
        chmod +x "$php_script"
        bash "$php_script"
    else
        log_error "PHP7安装脚本不存在: $php_script"
        log_info "请确保 php7_modified.sh 文件在脚本目录中"
    fi
}

# 检查PHP状态
check_php_status() {
    if command -v /usr/local/php/bin/php >/dev/null 2>&1; then
        log_success "PHP已安装"
        php -v
        echo
        
        # 检查PHP-FPM状态
        if systemctl is-active php-fpm >/dev/null 2>&1; then
            log_success "PHP-FPM服务正在运行"
            systemctl status php-fpm --no-pager -l
        else
            log_warning "PHP-FPM服务未运行"
        fi
    else
        log_warning "PHP未安装"
    fi
}

# 重启PHP-FPM服务
restart_php_fpm() {
    if systemctl list-unit-files | grep -q php-fpm; then
        log_info "重启PHP-FPM服务..."
        systemctl restart php-fpm
        if [ $? -eq 0 ]; then
            log_success "PHP-FPM服务重启成功"
            systemctl status php-fpm --no-pager -l
        else
            log_error "PHP-FPM服务重启失败"
        fi
    else
        log_error "PHP-FPM服务不存在，请先安装PHP"
    fi
}

# PHP管理主程序
php_main() {
    while true; do
        show_php_menu
        read -p "请选择操作 [0-3]: " choice
        
        case $choice in
            1) install_php7 ;;
            2) check_php_status ;;
            3) restart_php_fpm ;;
            0) return ;;
            *) log_error "无效选择" ;;
        esac
        echo
        read -p "按任意键继续..." -n 1
    done
}

# 主程序
main() {
    while true; do
        show_menu
        read -p "请选择操作 [0-2]: " choice
        
        case $choice in
            1) nginx_main ;;
            2) php_main ;;
            0) log_info "退出程序"; exit 0 ;;
            *) log_error "无效选择" ;;
        esac
    done
}

# 脚本入口
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
