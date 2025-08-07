#!/bin/bash
# 服务配置脚本 - 整合Nginx和PHP-FPM配置

# 设置错误处理
set -e
trap 'echo "错误发生在第 $LINENO 行"; exit 1' ERR

# 加载公共函数
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/common.sh"
source "$SCRIPT_DIR/../utils/logger.sh"

# 定义变量
NGINX_CONF="/etc/nginx/nginx.conf"
NGINX_CONF_DIR="/etc/nginx/conf.d"
PHP_FPM_SERVICE="php80-php-fpm"
WEB_ROOT="/opt/www/discuz"

# 函数：检查服务状态
check_services() {
    log_step 1 "检查服务状态"
    
    # 检查Nginx
    if command_exists nginx; then
        log_success "Nginx已安装"
        if systemctl is-active --quiet nginx; then
            log_info "Nginx服务正在运行"
        else
            log_warning "Nginx服务未运行"
        fi
    else
        log_error_exit "Nginx未安装，请先运行install_nginx.sh"
    fi
    
    # 检查PHP-FPM
    if systemctl list-unit-files | grep -q "$PHP_FPM_SERVICE"; then
        log_success "PHP-FPM已安装"
        if systemctl is-active --quiet "$PHP_FPM_SERVICE"; then
            log_info "PHP-FPM服务正在运行"
        else
            log_warning "PHP-FPM服务未运行"
        fi
    else
        log_error_exit "PHP-FPM未安装，请先运行install_php.sh"
    fi
}

# 函数：配置SELinux（如果启用）
configure_selinux() {
    log_step 2 "配置SELinux"
    
    if command_exists getenforce; then
        local selinux_status=$(getenforce)
        if [[ "$selinux_status" != "Disabled" ]]; then
            log_info "配置SELinux上下文..."
            
            # 设置网站目录的SELinux上下文
            semanage fcontext -a -t httpd_sys_content_t "$WEB_ROOT(/.*)?" 2>/dev/null || true
            restorecon -Rv "$WEB_ROOT" || true
            
            # 允许httpd连接网络（用于外部数据库连接）
            setsebool -P httpd_can_network_connect 1 || true
            
            # 允许httpd写入特定目录
            local writable_dirs=(
                "$WEB_ROOT/data"
                "$WEB_ROOT/config"
                "$WEB_ROOT/uc_client/data"
                "$WEB_ROOT/uc_server/data"
            )
            
            for dir in "${writable_dirs[@]}"; do
                if [[ -d "$dir" ]]; then
                    semanage fcontext -a -t httpd_sys_rw_content_t "$dir(/.*)?" 2>/dev/null || true
                    restorecon -Rv "$dir" || true
                fi
            done
            
            log_success "SELinux配置完成"
        else
            log_info "SELinux已禁用，跳过配置"
        fi
    else
        log_info "系统未安装SELinux"
    fi
}

# 函数：优化系统参数
optimize_system() {
    log_step 3 "优化系统参数"
    
    # 优化内核参数
    cat > /etc/sysctl.d/99-lnmp.conf << 'EOF'
# LNMP优化参数
net.ipv4.tcp_fin_timeout = 30
net.ipv4.tcp_keepalive_time = 300
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_tw_recycle = 0
net.core.netdev_max_backlog = 8192
net.ipv4.tcp_max_syn_backlog = 8192
net.core.somaxconn = 8192

# 文件描述符限制
fs.file-max = 65535

# 内存优化
vm.swappiness = 10
EOF

    # 应用内核参数
    sysctl -p /etc/sysctl.d/99-lnmp.conf
    
    # 设置文件描述符限制
    cat > /etc/security/limits.d/99-lnmp.conf << 'EOF'
# LNMP文件描述符限制
nginx    soft    nofile    65535
nginx    hard    nofile    65535
EOF

    log_success "系统参数优化完成"
}

# 函数：配置日志轮转
configure_logrotate() {
    log_step 4 "配置日志轮转"
    
    # Nginx日志轮转
    cat > /etc/logrotate.d/nginx << 'EOF'
/var/log/nginx/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 640 nginx nginx
    sharedscripts
    postrotate
        if [ -f /var/run/nginx.pid ]; then
            kill -USR1 `cat /var/run/nginx.pid`
        fi
    endscript
}
EOF

    # PHP-FPM日志轮转
    cat > /etc/logrotate.d/php-fpm << 'EOF'
/var/log/php-fpm/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 640 nginx nginx
    sharedscripts
    postrotate
        /bin/kill -SIGUSR1 `cat /var/run/php-fpm/php-fpm.pid 2>/dev/null` 2>/dev/null || true
    endscript
}
EOF

    log_success "日志轮转配置完成"
}

# 函数：创建监控脚本
create_monitoring_scripts() {
    log_step 5 "创建监控脚本"
    
    local monitor_dir="/opt/lnmp/monitor"
    mkdir -p "$monitor_dir"
    
    # 服务状态检查脚本
    cat > "$monitor_dir/check_services.sh" << 'EOF'
#!/bin/bash
# LNMP服务状态检查脚本

echo "=== LNMP服务状态检查 ==="
echo "时间: $(date)"
echo

# 检查Nginx
echo "Nginx状态:"
if systemctl is-active --quiet nginx; then
    echo "  状态: 运行中"
    echo "  进程: $(pgrep -c nginx)"
    echo "  端口: $(ss -tlnp | grep :80 | wc -l) 个监听"
else
    echo "  状态: 未运行"
fi
echo

# 检查PHP-FPM
echo "PHP-FPM状态:"
if systemctl is-active --quiet php80-php-fpm; then
    echo "  状态: 运行中"
    echo "  进程: $(pgrep -c php-fpm)"
    echo "  端口: $(ss -tlnp | grep :9000 | wc -l) 个监听"
else
    echo "  状态: 未运行"
fi
echo

# 检查磁盘空间
echo "磁盘使用情况:"
df -h | grep -E "^/|Filesystem"
echo

# 检查内存使用
echo "内存使用情况:"
free -h
echo

# 检查负载
echo "系统负载:"
uptime
EOF

    chmod +x "$monitor_dir/check_services.sh"
    
    # 服务重启脚本
    cat > "$monitor_dir/restart_services.sh" << 'EOF'
#!/bin/bash
# LNMP服务重启脚本

echo "重启LNMP服务..."

# 重启PHP-FPM
echo "重启PHP-FPM..."
systemctl restart php80-php-fpm
sleep 2

# 重启Nginx
echo "重启Nginx..."
systemctl restart nginx
sleep 2

# 检查状态
echo
echo "服务状态:"
systemctl status nginx --no-pager | grep Active
systemctl status php80-php-fpm --no-pager | grep Active
EOF

    chmod +x "$monitor_dir/restart_services.sh"
    
    log_success "监控脚本创建完成"
    log_info "监控脚本位置: $monitor_dir"
}

# 函数：创建备份脚本
create_backup_scripts() {
    log_step 6 "创建备份脚本"
    
    local backup_dir="/opt/lnmp/backup"
    mkdir -p "$backup_dir"
    
    cat > "$backup_dir/backup_discuz.sh" << 'EOF'
#!/bin/bash
# Discuz备份脚本

BACKUP_ROOT="/opt/lnmp/backup/data"
WEB_ROOT="/opt/www/discuz"
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="$BACKUP_ROOT/discuz_$DATE"

echo "开始备份Discuz..."
echo "备份目录: $BACKUP_DIR"

# 创建备份目录
mkdir -p "$BACKUP_DIR"

# 备份网站文件
echo "备份网站文件..."
tar -czf "$BACKUP_DIR/discuz_files.tar.gz" -C "$WEB_ROOT" . \
    --exclude="data/attachment/*" \
    --exclude="data/cache/*" \
    --exclude="data/template/*"

# 单独备份附件（如果需要）
if [ "$1" == "--with-attachments" ]; then
    echo "备份附件..."
    tar -czf "$BACKUP_DIR/discuz_attachments.tar.gz" -C "$WEB_ROOT" data/attachment
fi

# 备份配置文件
echo "备份配置文件..."
cp -r "$WEB_ROOT/config" "$BACKUP_DIR/"
cp -r /etc/nginx/conf.d/discuz.conf "$BACKUP_DIR/"

# 清理旧备份（保留7天）
echo "清理旧备份..."
find "$BACKUP_ROOT" -name "discuz_*" -type d -mtime +7 -exec rm -rf {} \; 2>/dev/null || true

echo "备份完成！"
echo "备份位置: $BACKUP_DIR"
echo
echo "注意：此脚本只备份文件，数据库需要单独备份！"
EOF

    chmod +x "$backup_dir/backup_discuz.sh"
    
    log_success "备份脚本创建完成"
    log_info "备份脚本位置: $backup_dir"
}

# 函数：启动所有服务
start_all_services() {
    log_step 7 "启动所有服务"
    
    # 启动PHP-FPM
    if ! systemctl is-active --quiet "$PHP_FPM_SERVICE"; then
        log_info "启动PHP-FPM..."
        systemctl start "$PHP_FPM_SERVICE"
        wait_for_service "$PHP_FPM_SERVICE"
    fi
    
    # 启动Nginx
    if ! systemctl is-active --quiet nginx; then
        log_info "启动Nginx..."
        systemctl start nginx
        wait_for_service nginx
    fi
    
    # 设置开机自启
    log_info "设置服务开机自启..."
    systemctl enable nginx
    systemctl enable "$PHP_FPM_SERVICE"
    
    log_success "所有服务启动完成"
}

# 函数：验证服务配置
verify_configuration() {
    log_step 8 "验证服务配置"
    
    # 检查Nginx配置
    log_info "测试Nginx配置..."
    if nginx -t; then
        log_success "Nginx配置正确"
    else
        log_error "Nginx配置错误"
    fi
    
    # 检查PHP-FPM配置
    log_info "检查PHP-FPM配置..."
    if systemctl status "$PHP_FPM_SERVICE" --no-pager | grep -q "active (running)"; then
        log_success "PHP-FPM运行正常"
    else
        log_error "PHP-FPM运行异常"
    fi
    
    # 检查端口监听
    log_info "检查端口监听..."
    if ss -tlnp | grep -q ":80"; then
        log_success "Nginx正在监听80端口"
    else
        log_error "Nginx未监听80端口"
    fi
    
    if ss -tlnp | grep -q ":9000"; then
        log_success "PHP-FPM正在监听9000端口"
    else
        log_error "PHP-FPM未监听9000端口"
    fi
}

# 主函数
main() {
    log_script_start "服务配置脚本"
    
    # 检查权限
    check_root || exit 1
    
    # 执行配置步骤
    check_services
    configure_selinux
    optimize_system
    configure_logrotate
    create_monitoring_scripts
    create_backup_scripts
    start_all_services
    verify_configuration
    
    # 完成
    log_separator
    log_success "服务配置完成！"
    log_info "监控脚本: /opt/lnmp/monitor/"
    log_info "备份脚本: /opt/lnmp/backup/"
    log_info "检查服务: /opt/lnmp/monitor/check_services.sh"
    log_separator
    
    log_script_end "服务配置脚本" 0
}

# 执行主函数
main "$@"