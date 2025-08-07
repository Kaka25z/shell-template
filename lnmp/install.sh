#!/bin/bash
# LNMP + Discuz! X3.5 一键部署脚本

# 设置脚本版本
VERSION="1.0.0"

# 设置错误处理
set -e
trap 'handle_error $LINENO' ERR

# 获取脚本所在目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 加载公共函数
source "$SCRIPT_DIR/utils/common.sh"
source "$SCRIPT_DIR/utils/logger.sh"

# 定义全局变量
INSTALL_LOG="/var/log/lnmp-discuz-install-$(date +%Y%m%d_%H%M%S).log"
SKIP_NGINX=false
SKIP_PHP=false
SKIP_DISCUZ=false
AUTO_YES=false
CUSTOM_DOMAIN=""
CUSTOM_PORT="80"
CLEANUP_AFTER=false

# 错误处理函数
handle_error() {
    local line_no=$1
    log_error "脚本在第 $line_no 行出现错误"
    log_error "查看日志文件: $INSTALL_LOG"
    exit 1
}

# 显示使用帮助
show_help() {
    cat << EOF
LNMP + Discuz! X3.5 一键部署脚本 v$VERSION

使用方法:
    $0 [选项]

选项:
    -h, --help              显示此帮助信息
    -y, --yes               自动确认所有提示
    -d, --domain DOMAIN     设置域名（默认使用IP地址）
    -p, --port PORT         设置HTTP端口（默认80）
    --skip-nginx            跳过Nginx安装
    --skip-php              跳过PHP安装
    --skip-discuz           跳过Discuz部署
    --clean                 安装完成后清理临时文件

示例:
    $0                      # 标准安装
    $0 -y                   # 自动确认安装
    $0 -d example.com       # 指定域名
    $0 --skip-nginx         # 只安装PHP和Discuz

EOF
}

# 解析命令行参数
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            -y|--yes)
                AUTO_YES=true
                shift
                ;;
            -d|--domain)
                CUSTOM_DOMAIN="$2"
                shift 2
                ;;
            -p|--port)
                CUSTOM_PORT="$2"
                shift 2
                ;;
            --skip-nginx)
                SKIP_NGINX=true
                shift
                ;;
            --skip-php)
                SKIP_PHP=true
                shift
                ;;
            --skip-discuz)
                SKIP_DISCUZ=true
                shift
                ;;
            --clean)
                CLEANUP_AFTER=true
                shift
                ;;
            *)
                print_error "未知选项: $1"
                show_help
                exit 1
                ;;
        esac
    done
}

# 显示欢迎信息
show_welcome() {
    clear
    echo
    echo "========================================"
    echo "  LNMP + Discuz! X3.5 一键部署脚本"
    echo "  版本: $VERSION"
    echo "========================================"
    echo
    echo "即将安装以下组件:"
    echo "  - Nginx 1.28.0 (编译安装)"
    echo "  - PHP 8.0 (Remi仓库)"
    echo "  - Discuz! X3.5"
    echo
    echo "目标系统: CentOS 7"
    echo "网站目录: /opt/www/discuz"
    echo
    
    if [[ "$AUTO_YES" != "true" ]]; then
        read -p "是否继续安装？[Y/n] " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]] && [[ ! -z $REPLY ]]; then
            echo "安装已取消"
            exit 0
        fi
    fi
}

# 检查系统环境
check_environment() {
    log_separator
    log_info "检查系统环境..."
    
    # 检查操作系统
    check_os || exit 1
    
    # 检查root权限
    check_root || exit 1
    
    # 检查SELinux
    check_selinux
    
    # 检查防火墙
    check_firewall
    
    # 显示系统信息
    get_system_info
    
    # 检查端口占用
    if [[ "$SKIP_NGINX" != "true" ]]; then
        if ss -tlnp | grep -q ":${CUSTOM_PORT}"; then
            log_error "端口 $CUSTOM_PORT 已被占用"
            exit 1
        fi
    fi
    
    log_success "系统环境检查完成"
}

# 创建安装锁文件
create_lock_file() {
    local lock_file="/var/run/lnmp-install.lock"
    if [[ -f "$lock_file" ]]; then
        log_error "检测到另一个安装进程正在运行"
        log_error "如果确认没有其他安装进程，请删除: $lock_file"
        exit 1
    fi
    echo $$ > "$lock_file"
    trap "rm -f $lock_file" EXIT
}

# 安装Nginx
install_nginx_component() {
    if [[ "$SKIP_NGINX" == "true" ]]; then
        log_info "跳过Nginx安装"
        return 0
    fi
    
    log_separator
    log_info "开始安装Nginx 1.28.0..."
    
    if bash "$SCRIPT_DIR/scripts/install_nginx.sh"; then
        log_success "Nginx安装成功"
    else
        log_error "Nginx安装失败"
        return 1
    fi
}

# 安装PHP
install_php_component() {
    if [[ "$SKIP_PHP" == "true" ]]; then
        log_info "跳过PHP安装"
        return 0
    fi
    
    log_separator
    log_info "开始安装PHP 8.0..."
    
    if bash "$SCRIPT_DIR/scripts/install_php.sh"; then
        log_success "PHP安装成功"
    else
        log_error "PHP安装失败"
        return 1
    fi
}

# 部署Discuz
install_discuz_component() {
    if [[ "$SKIP_DISCUZ" == "true" ]]; then
        log_info "跳过Discuz部署"
        return 0
    fi
    
    log_separator
    log_info "开始部署Discuz! X3.5..."
    
    if bash "$SCRIPT_DIR/scripts/install_discuz.sh"; then
        log_success "Discuz部署成功"
    else
        log_error "Discuz部署失败"
        return 1
    fi
}

# 配置服务
configure_all_services() {
    log_separator
    log_info "配置所有服务..."
    
    if bash "$SCRIPT_DIR/scripts/configure_services.sh"; then
        log_success "服务配置成功"
    else
        log_error "服务配置失败"
        return 1
    fi
}

# 创建卸载脚本
create_uninstall_script() {
    local uninstall_script="/opt/lnmp/uninstall.sh"
    mkdir -p /opt/lnmp
    
    cat > "$uninstall_script" << 'EOF'
#!/bin/bash
# LNMP卸载脚本

echo "警告：此操作将卸载LNMP环境！"
echo "将删除："
echo "  - Nginx"
echo "  - PHP 8.0"
echo "  - Discuz文件"
echo
read -p "确定要继续吗？[y/N] " -n 1 -r
echo

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "卸载已取消"
    exit 0
fi

echo "开始卸载..."

# 停止服务
systemctl stop nginx 2>/dev/null || true
systemctl stop php80-php-fpm 2>/dev/null || true

# 禁用服务
systemctl disable nginx 2>/dev/null || true
systemctl disable php80-php-fpm 2>/dev/null || true

# 删除Nginx
rm -rf /etc/nginx
rm -f /usr/sbin/nginx
rm -rf /var/log/nginx
rm -rf /var/cache/nginx
rm -f /etc/systemd/system/nginx.service

# 卸载PHP
yum remove -y php80* 2>/dev/null || true

# 删除网站目录（备份）
if [[ -d /opt/www/discuz ]]; then
    mv /opt/www/discuz /opt/www/discuz.bak.$(date +%Y%m%d%H%M%S)
    echo "网站目录已备份"
fi

# 删除其他文件
rm -rf /opt/lnmp
rm -f /etc/sysctl.d/99-lnmp.conf
rm -f /etc/security/limits.d/99-lnmp.conf
rm -f /etc/logrotate.d/nginx
rm -f /etc/logrotate.d/php-fpm

# 重载systemd
systemctl daemon-reload

echo "卸载完成！"
echo "注意：网站文件已备份到 /opt/www/discuz.bak.*"
EOF

    chmod +x "$uninstall_script"
    log_info "卸载脚本创建在: $uninstall_script"
}

# 显示安装摘要
show_installation_summary() {
    log_separator "="
    log_success "LNMP + Discuz! X3.5 安装完成！"
    log_separator "="
    
    # 获取服务器IP
    local server_ip=$(ip addr show | grep 'inet ' | grep -v '127.0.0.1' | awk '{print $2}' | cut -d/ -f1 | head -n1)
    
    echo
    echo "安装摘要:"
    echo "=========="
    echo "Nginx版本: 1.28.0"
    echo "PHP版本: 8.0"
    echo "Discuz版本: X3.5"
    echo
    echo "访问地址:"
    echo "=========="
    echo "安装向导: http://${server_ip}/install/"
    echo "安装引导: http://${server_ip}/install_guide.html"
    echo "PHP信息: http://${server_ip}/phpinfo.php"
    echo
    echo "重要目录:"
    echo "=========="
    echo "网站目录: /opt/www/discuz"
    echo "Nginx配置: /etc/nginx/"
    echo "PHP配置: /etc/opt/remi/php80/"
    echo "日志目录: /var/log/nginx/, /var/log/php-fpm/"
    echo
    echo "管理命令:"
    echo "=========="
    echo "启动Nginx: systemctl start nginx"
    echo "启动PHP-FPM: systemctl start php80-php-fpm"
    echo "查看状态: /opt/lnmp/monitor/check_services.sh"
    echo "备份网站: /opt/lnmp/backup/backup_discuz.sh"
    echo "卸载LNMP: /opt/lnmp/uninstall.sh"
    echo
    echo "下一步操作:"
    echo "============"
    echo "1. 准备数据库连接信息"
    echo "2. 访问 http://${server_ip}/install/ 开始安装"
    echo "3. 安装完成后删除 install 目录"
    echo "4. 修改 config 目录权限为 755"
    echo
    
    if [[ -n "$CUSTOM_DOMAIN" ]]; then
        echo "域名配置:"
        echo "=========="
        echo "请将域名 $CUSTOM_DOMAIN 解析到 $server_ip"
        echo "然后访问: http://$CUSTOM_DOMAIN/install/"
        echo
    fi
    
    log_separator "="
}

# 清理临时文件
cleanup_temp_files() {
    if [[ "$CLEANUP_AFTER" == "true" ]]; then
        log_info "清理临时文件..."
        rm -rf /tmp/nginx-install
        rm -rf /tmp/discuz-install
        log_success "临时文件清理完成"
    fi
}

# 主函数
main() {
    # 解析参数
    parse_arguments "$@"
    
    # 记录开始时间
    local start_time=$(date +%s)
    
    # 开始日志
    log_script_start "LNMP + Discuz! X3.5 一键部署脚本 v$VERSION"
    
    # 显示欢迎信息
    show_welcome
    
    # 创建锁文件
    create_lock_file
    
    # 检查环境
    check_environment
    
    # 执行安装
    install_nginx_component
    install_php_component
    install_discuz_component
    configure_all_services
    
    # 创建卸载脚本
    create_uninstall_script
    
    # 清理临时文件
    cleanup_temp_files
    
    # 计算用时
    local end_time=$(date +%s)
    local duration=$((end_time - start_time))
    local minutes=$((duration / 60))
    local seconds=$((duration % 60))
    
    # 显示安装摘要
    show_installation_summary
    
    log_info "安装用时: ${minutes}分${seconds}秒"
    log_info "详细日志: $INSTALL_LOG"
    
    log_script_end "LNMP + Discuz! X3.5 一键部署脚本" 0
}

# 执行主函数
main "$@" | tee -a "$INSTALL_LOG"