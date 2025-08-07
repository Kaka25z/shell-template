#!/bin/bash
# PHP 8.0 安装脚本（使用Remi仓库）

# 设置错误处理
set -e
trap 'echo "错误发生在第 $LINENO 行"; exit 1' ERR

# 加载公共函数
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/common.sh"
source "$SCRIPT_DIR/../utils/logger.sh"

# 定义变量
PHP_VERSION="80"
PHP_FPM_SERVICE="php${PHP_VERSION}-php-fpm"
PHP_FPM_CONF="/etc/opt/remi/php${PHP_VERSION}/php-fpm.d/www.conf"
PHP_INI="/etc/opt/remi/php${PHP_VERSION}/php.ini"
PHP_SESSION_DIR="/var/lib/php/session"

# 函数：安装EPEL仓库
install_epel() {
    log_step 1 "安装EPEL仓库"
    
    if ! rpm -qa | grep -q epel-release; then
        yum install -y epel-release || log_error_exit "安装EPEL仓库失败"
        log_success "EPEL仓库安装成功"
    else
        log_info "EPEL仓库已安装"
    fi
}

# 函数：安装Remi仓库
install_remi() {
    log_step 2 "安装Remi仓库"
    
    if ! rpm -qa | grep -q remi-release; then
        yum install -y https://rpms.remirepo.net/enterprise/remi-release-7.rpm || log_error_exit "安装Remi仓库失败"
        log_success "Remi仓库安装成功"
    else
        log_info "Remi仓库已安装"
    fi
}

# 函数：安装PHP 8.0
install_php() {
    log_step 3 "安装PHP 8.0及扩展"
    
    # PHP 8.0核心包和必需扩展列表
    local php_packages=(
        "php${PHP_VERSION}"
        "php${PHP_VERSION}-php-fpm"
        "php${PHP_VERSION}-php-cli"
        "php${PHP_VERSION}-php-common"
        "php${PHP_VERSION}-php-mysqlnd"
        "php${PHP_VERSION}-php-pdo"
        "php${PHP_VERSION}-php-gd"
        "php${PHP_VERSION}-php-mbstring"
        "php${PHP_VERSION}-php-xml"
        "php${PHP_VERSION}-php-json"
        "php${PHP_VERSION}-php-zip"
        "php${PHP_VERSION}-php-curl"
        "php${PHP_VERSION}-php-opcache"
        "php${PHP_VERSION}-php-intl"
        "php${PHP_VERSION}-php-soap"
        "php${PHP_VERSION}-php-bcmath"
    )
    
    log_info "安装PHP 8.0包..."
    for package in "${php_packages[@]}"; do
        log_info "安装: $package"
    done
    
    yum install -y "${php_packages[@]}" || log_error_exit "安装PHP包失败"
    
    log_success "PHP 8.0及扩展安装完成"
}

# 函数：配置PHP
configure_php() {
    log_step 4 "配置PHP"
    
    # 备份原始配置
    backup_file "$PHP_INI"
    
    # 修改PHP配置
    log_info "优化PHP配置..."
    
    # 基本设置
    sed -i 's/^;date.timezone =.*/date.timezone = Asia\/Shanghai/' "$PHP_INI"
    sed -i 's/^memory_limit =.*/memory_limit = 128M/' "$PHP_INI"
    sed -i 's/^upload_max_filesize =.*/upload_max_filesize = 20M/' "$PHP_INI"
    sed -i 's/^post_max_size =.*/post_max_size = 20M/' "$PHP_INI"
    sed -i 's/^max_execution_time =.*/max_execution_time = 300/' "$PHP_INI"
    sed -i 's/^max_input_time =.*/max_input_time = 300/' "$PHP_INI"
    
    # 安全设置
    sed -i 's/^expose_php =.*/expose_php = Off/' "$PHP_INI"
    sed -i 's/^allow_url_fopen =.*/allow_url_fopen = On/' "$PHP_INI"
    sed -i 's/^allow_url_include =.*/allow_url_include = Off/' "$PHP_INI"
    
    # 错误处理
    sed -i 's/^display_errors =.*/display_errors = Off/' "$PHP_INI"
    sed -i 's/^log_errors =.*/log_errors = On/' "$PHP_INI"
    sed -i 's|^;error_log = syslog|error_log = /var/log/php-fpm/php-error.log|' "$PHP_INI"
    
    # Session设置
    sed -i 's/^session.gc_maxlifetime =.*/session.gc_maxlifetime = 1440/' "$PHP_INI"
    sed -i "s|^;session.save_path =.*|session.save_path = \"$PHP_SESSION_DIR\"|" "$PHP_INI"
    
    # OPcache设置
    cat >> "$PHP_INI" << EOF

; OPcache优化设置
opcache.enable=1
opcache.enable_cli=0
opcache.memory_consumption=128
opcache.interned_strings_buffer=8
opcache.max_accelerated_files=4000
opcache.revalidate_freq=60
opcache.fast_shutdown=1
opcache.enable_file_override=1
opcache.validate_timestamps=1
EOF

    log_success "PHP配置完成"
}

# 函数：配置PHP-FPM
configure_php_fpm() {
    log_step 5 "配置PHP-FPM"
    
    # 备份原始配置
    backup_file "$PHP_FPM_CONF"
    
    # 复制自定义配置
    cp "$SCRIPT_DIR/../configs/www.conf" "$PHP_FPM_CONF"
    
    # 创建必要的目录
    mkdir -p /var/log/php-fpm
    mkdir -p "$PHP_SESSION_DIR"
    chown nginx:nginx "$PHP_SESSION_DIR"
    chmod 770 "$PHP_SESSION_DIR"
    
    log_success "PHP-FPM配置完成"
}

# 函数：配置PHP-FPM systemd服务（处理超时问题）
configure_systemd_timeout() {
    log_step 6 "配置PHP-FPM systemd服务（处理超时问题）"
    
    # 创建systemd覆盖目录
    local override_dir="/etc/systemd/system/${PHP_FPM_SERVICE}.service.d"
    mkdir -p "$override_dir"
    
    # 创建覆盖配置文件，设置无限超时
    cat > "$override_dir/timeout.conf" << EOF
[Service]
TimeoutStartSec=infinity
TimeoutStopSec=30s
Restart=on-failure
RestartSec=5s
EOF

    # 重新加载systemd配置
    systemctl daemon-reload
    
    log_success "PHP-FPM systemd超时配置完成"
}

# 函数：创建PHP信息页面
create_phpinfo() {
    log_step 7 "创建PHP信息页面"
    
    local web_root="/opt/www/default"
    mkdir -p "$web_root"
    
    cat > "$web_root/phpinfo.php" << 'EOF'
<?php
// PHP信息页面 - 请在生产环境中删除此文件
phpinfo();
?>
EOF

    chown -R nginx:nginx "$web_root"
    log_info "PHP信息页面创建在: $web_root/phpinfo.php"
    log_warning "请在确认PHP正常工作后删除此文件"
}

# 函数：创建PHP测试脚本
create_test_scripts() {
    log_step 8 "创建PHP测试脚本"
    
    local test_dir="/opt/www/test"
    mkdir -p "$test_dir"
    
    # 创建数据库连接测试脚本
    cat > "$test_dir/db_test.php" << 'EOF'
<?php
// 数据库连接测试脚本
echo "<h1>数据库连接测试</h1>\n";

// 请修改以下配置
$host = 'localhost';
$user = 'your_username';
$pass = 'your_password';
$db   = 'your_database';

try {
    $mysqli = new mysqli($host, $user, $pass, $db);
    
    if ($mysqli->connect_error) {
        throw new Exception('连接失败: ' . $mysqli->connect_error);
    }
    
    echo "<p style='color:green'>数据库连接成功！</p>\n";
    echo "<p>MySQL服务器版本: " . $mysqli->server_info . "</p>\n";
    
    $mysqli->close();
} catch (Exception $e) {
    echo "<p style='color:red'>错误: " . $e->getMessage() . "</p>\n";
}
?>
EOF

    # 创建扩展检查脚本
    cat > "$test_dir/check_extensions.php" << 'EOF'
<?php
// PHP扩展检查脚本
echo "<h1>PHP扩展检查</h1>\n";
echo "<p>PHP版本: " . PHP_VERSION . "</p>\n";

$required_extensions = [
    'mysqli' => 'MySQL数据库支持',
    'pdo_mysql' => 'PDO MySQL驱动',
    'gd' => '图像处理',
    'mbstring' => '多字节字符串',
    'xml' => 'XML解析',
    'json' => 'JSON支持',
    'curl' => 'CURL网络请求',
    'zip' => 'ZIP压缩',
    'opcache' => 'OPcache加速'
];

echo "<table border='1' cellpadding='5'>\n";
echo "<tr><th>扩展</th><th>描述</th><th>状态</th></tr>\n";

foreach ($required_extensions as $ext => $desc) {
    $loaded = extension_loaded($ext);
    $status = $loaded ? '<span style="color:green">✓ 已加载</span>' : '<span style="color:red">✗ 未加载</span>';
    echo "<tr><td>$ext</td><td>$desc</td><td>$status</td></tr>\n";
}

echo "</table>\n";
?>
EOF

    chown -R nginx:nginx "$test_dir"
    log_info "测试脚本创建在: $test_dir"
}

# 函数：启用并启动PHP-FPM
start_php_fpm() {
    log_step 9 "启动PHP-FPM服务"
    
    # 启用服务
    systemctl enable "$PHP_FPM_SERVICE"
    
    # 启动服务
    systemctl start "$PHP_FPM_SERVICE"
    
    # 等待服务启动
    wait_for_service "$PHP_FPM_SERVICE"
    
    # 检查服务状态
    if systemctl is-active --quiet "$PHP_FPM_SERVICE"; then
        log_success "PHP-FPM服务启动成功"
        
        # 显示进程信息
        log_info "PHP-FPM进程信息:"
        ps aux | grep php-fpm | grep -v grep || true
    else
        log_error_exit "PHP-FPM服务启动失败"
    fi
}

# 函数：验证PHP安装
verify_installation() {
    log_step 10 "验证PHP安装"
    
    # 检查PHP版本
    log_info "PHP版本信息:"
    /opt/remi/php${PHP_VERSION}/root/usr/bin/php -v
    
    # 检查PHP-FPM状态
    log_info "PHP-FPM状态:"
    systemctl status "$PHP_FPM_SERVICE" --no-pager || true
    
    # 检查监听端口
    log_info "PHP-FPM监听端口:"
    ss -tlnp | grep 9000 || log_warning "PHP-FPM可能未在9000端口监听"
    
    log_success "PHP安装验证完成"
}

# 主函数
main() {
    log_script_start "PHP 8.0安装脚本"
    
    # 检查系统
    check_root || exit 1
    check_os || exit 1
    
    # 执行安装步骤
    install_epel
    install_remi
    install_php
    configure_php
    configure_php_fpm
    configure_systemd_timeout
    create_phpinfo
    create_test_scripts
    start_php_fpm
    verify_installation
    
    # 完成
    log_separator
    log_success "PHP 8.0 安装完成！"
    log_info "PHP配置文件: $PHP_INI"
    log_info "PHP-FPM配置: $PHP_FPM_CONF"
    log_info "PHP-FPM服务: $PHP_FPM_SERVICE"
    log_info "PHP信息页面: http://your-server-ip/phpinfo.php"
    log_info "测试脚本目录: /opt/www/test/"
    log_separator
    
    log_script_end "PHP 8.0安装脚本" 0
}

# 执行主函数
main "$@"