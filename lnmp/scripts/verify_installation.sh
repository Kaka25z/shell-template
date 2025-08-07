#!/bin/bash
# 部署验证脚本

# 设置错误处理
set -e
trap 'echo "错误发生在第 $LINENO 行"; exit 1' ERR

# 加载公共函数
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/common.sh"
source "$SCRIPT_DIR/../utils/logger.sh"

# 定义变量
NGINX_BIN="/usr/sbin/nginx"
PHP_BIN="/opt/remi/php80/root/usr/bin/php"
WEB_ROOT="/opt/www/discuz"
TEST_PASSED=0
TEST_FAILED=0
TEST_WARNINGS=0

# 测试结果函数
test_pass() {
    local test_name=$1
    print_success "✓ $test_name"
    TEST_PASSED=$((TEST_PASSED + 1))
}

test_fail() {
    local test_name=$1
    local reason=$2
    print_error "✗ $test_name - $reason"
    TEST_FAILED=$((TEST_FAILED + 1))
}

test_warn() {
    local test_name=$1
    local reason=$2
    print_warning "⚠ $test_name - $reason"
    TEST_WARNINGS=$((TEST_WARNINGS + 1))
}

# 1. 检查Nginx安装
check_nginx() {
    log_step 1 "检查Nginx安装"
    
    # 检查二进制文件
    if [[ -x "$NGINX_BIN" ]]; then
        test_pass "Nginx二进制文件存在"
        
        # 检查版本
        local nginx_version=$($NGINX_BIN -v 2>&1 | grep -oP 'nginx/\K[0-9.]+')
        if [[ "$nginx_version" == "1.28.0" ]]; then
            test_pass "Nginx版本正确: $nginx_version"
        else
            test_warn "Nginx版本不匹配" "期望: 1.28.0, 实际: $nginx_version"
        fi
    else
        test_fail "Nginx二进制文件" "未找到或不可执行"
    fi
    
    # 检查配置文件
    if [[ -f "/etc/nginx/nginx.conf" ]]; then
        test_pass "Nginx主配置文件存在"
        
        # 测试配置
        if $NGINX_BIN -t &>/dev/null; then
            test_pass "Nginx配置语法正确"
        else
            test_fail "Nginx配置语法" "$($NGINX_BIN -t 2>&1)"
        fi
    else
        test_fail "Nginx主配置文件" "未找到"
    fi
    
    # 检查服务状态
    if systemctl is-active --quiet nginx; then
        test_pass "Nginx服务运行中"
    else
        test_fail "Nginx服务" "未运行"
    fi
    
    # 检查端口监听
    if ss -tlnp | grep -q ":80.*nginx"; then
        test_pass "Nginx监听80端口"
    else
        test_fail "Nginx端口监听" "未监听80端口"
    fi
}

# 2. 检查PHP安装
check_php() {
    log_step 2 "检查PHP安装"
    
    # 检查PHP CLI
    if [[ -x "$PHP_BIN" ]]; then
        test_pass "PHP CLI存在"
        
        # 检查版本
        local php_version=$($PHP_BIN -v | head -n1 | grep -oP 'PHP \K[0-9.]+')
        if [[ "$php_version" =~ ^8\.0 ]]; then
            test_pass "PHP版本正确: $php_version"
        else
            test_warn "PHP版本" "期望: 8.0.x, 实际: $php_version"
        fi
    else
        test_fail "PHP CLI" "未找到或不可执行"
    fi
    
    # 检查PHP-FPM服务
    if systemctl is-active --quiet php80-php-fpm; then
        test_pass "PHP-FPM服务运行中"
    else
        test_fail "PHP-FPM服务" "未运行"
    fi
    
    # 检查PHP-FPM端口
    if ss -tlnp | grep -q ":9000.*php-fpm"; then
        test_pass "PHP-FPM监听9000端口"
    else
        test_fail "PHP-FPM端口监听" "未监听9000端口"
    fi
    
    # 检查必需的PHP扩展
    local required_extensions=(
        "mysqli"
        "pdo_mysql"
        "gd"
        "mbstring"
        "xml"
        "json"
        "curl"
        "zip"
        "opcache"
    )
    
    log_info "检查PHP扩展..."
    for ext in "${required_extensions[@]}"; do
        if $PHP_BIN -m | grep -q "^$ext$"; then
            test_pass "PHP扩展 $ext"
        else
            test_fail "PHP扩展 $ext" "未安装"
        fi
    done
}

# 3. 检查Discuz安装
check_discuz() {
    log_step 3 "检查Discuz部署"
    
    # 检查网站目录
    if [[ -d "$WEB_ROOT" ]]; then
        test_pass "网站目录存在"
    else
        test_fail "网站目录" "未找到: $WEB_ROOT"
        return
    fi
    
    # 检查关键文件
    local key_files=(
        "index.php"
        "admin.php"
        "install/index.php"
        "config/config_global_default.php"
    )
    
    for file in "${key_files[@]}"; do
        if [[ -f "$WEB_ROOT/$file" ]]; then
            test_pass "Discuz文件: $file"
        else
            test_fail "Discuz文件" "未找到: $file"
        fi
    done
    
    # 检查目录权限
    local writable_dirs=(
        "data"
        "config"
        "uc_client/data/cache"
        "uc_server/data"
    )
    
    log_info "检查目录权限..."
    for dir in "${writable_dirs[@]}"; do
        local full_path="$WEB_ROOT/$dir"
        if [[ -d "$full_path" ]]; then
            if [[ -w "$full_path" ]]; then
                test_pass "目录可写: $dir"
            else
                test_fail "目录权限" "$dir 不可写"
            fi
        else
            test_warn "目录不存在" "$dir"
        fi
    done
}

# 4. 检查Web访问
check_web_access() {
    log_step 4 "检查Web访问"
    
    # 获取服务器IP
    local server_ip=$(ip addr show | grep 'inet ' | grep -v '127.0.0.1' | awk '{print $2}' | cut -d/ -f1 | head -n1)
    
    # 创建测试PHP文件
    local test_file="$WEB_ROOT/test_connection.php"
    cat > "$test_file" << 'EOF'
<?php
header('Content-Type: text/plain');
echo "PHP_OK\n";
echo "Version: " . PHP_VERSION . "\n";
echo "Server: " . $_SERVER['SERVER_SOFTWARE'] . "\n";
?>
EOF
    chown nginx:nginx "$test_file"
    
    # 测试HTTP访问
    log_info "测试HTTP访问..."
    if command_exists curl; then
        local response=$(curl -s "http://localhost/test_connection.php" 2>/dev/null || echo "FAIL")
        if [[ "$response" =~ "PHP_OK" ]]; then
            test_pass "PHP通过Nginx正常解析"
        else
            test_fail "PHP解析" "无法通过Nginx访问PHP"
        fi
    else
        test_warn "跳过HTTP测试" "curl未安装"
    fi
    
    # 清理测试文件
    rm -f "$test_file"
    
    # 测试Discuz安装页面
    if command_exists curl; then
        local install_response=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost/install/" 2>/dev/null || echo "000")
        if [[ "$install_response" == "200" ]]; then
            test_pass "Discuz安装页面可访问"
        else
            test_warn "Discuz安装页面" "HTTP状态码: $install_response"
        fi
    fi
}

# 5. 检查系统资源
check_system_resources() {
    log_step 5 "检查系统资源"
    
    # 检查磁盘空间
    local disk_usage=$(df -h / | awk 'NR==2 {print $5}' | sed 's/%//')
    if [[ $disk_usage -lt 80 ]]; then
        test_pass "磁盘空间充足 (使用率: ${disk_usage}%)"
    elif [[ $disk_usage -lt 90 ]]; then
        test_warn "磁盘空间" "使用率较高: ${disk_usage}%"
    else
        test_fail "磁盘空间" "使用率过高: ${disk_usage}%"
    fi
    
    # 检查内存
    local memory_usage=$(free | awk '/^Mem:/ {printf "%.0f", $3/$2 * 100}')
    if [[ $memory_usage -lt 80 ]]; then
        test_pass "内存使用正常 (使用率: ${memory_usage}%)"
    else
        test_warn "内存使用" "使用率较高: ${memory_usage}%"
    fi
    
    # 检查系统负载
    local load_avg=$(uptime | awk -F'load average:' '{print $2}' | awk '{print $1}' | sed 's/,//')
    local cpu_cores=$(nproc)
    if (( $(echo "$load_avg < $cpu_cores" | bc -l) )); then
        test_pass "系统负载正常 (${load_avg}/${cpu_cores})"
    else
        test_warn "系统负载" "负载较高: ${load_avg}/${cpu_cores}"
    fi
}

# 6. 安全检查
check_security() {
    log_step 6 "安全检查"
    
    # 检查install目录
    if [[ -d "$WEB_ROOT/install" ]]; then
        test_warn "安全警告" "install目录仍然存在，安装后应删除"
    else
        test_pass "install目录已删除"
    fi
    
    # 检查配置文件权限
    if [[ -f "$WEB_ROOT/config/config_global.php" ]]; then
        local config_perms=$(stat -c %a "$WEB_ROOT/config/config_global.php" 2>/dev/null || echo "000")
        if [[ "$config_perms" == "777" ]]; then
            test_warn "配置文件权限" "config_global.php权限为777，建议改为644"
        else
            test_pass "配置文件权限合理"
        fi
    fi
    
    # 检查PHP信息泄露
    if [[ -f "$WEB_ROOT/phpinfo.php" ]] || [[ -f "/opt/www/default/phpinfo.php" ]]; then
        test_warn "安全警告" "存在phpinfo.php文件，生产环境应删除"
    else
        test_pass "无phpinfo.php文件"
    fi
    
    # 检查错误显示设置
    local display_errors=$($PHP_BIN -i | grep "display_errors" | grep -v "cli" | awk '{print $3}')
    if [[ "$display_errors" == "Off" ]]; then
        test_pass "PHP错误显示已关闭"
    else
        test_warn "PHP设置" "display_errors未关闭"
    fi
}

# 生成验证报告
generate_report() {
    log_separator "="
    log_info "部署验证报告"
    log_separator "="
    
    echo
    echo "验证结果统计:"
    echo "=============="
    echo "✓ 通过: $TEST_PASSED 项"
    echo "✗ 失败: $TEST_FAILED 项"
    echo "⚠ 警告: $TEST_WARNINGS 项"
    echo
    
    if [[ $TEST_FAILED -eq 0 ]]; then
        print_success "部署验证通过！所有关键组件正常运行。"
    else
        print_error "部署验证失败！存在 $TEST_FAILED 个错误需要修复。"
    fi
    
    if [[ $TEST_WARNINGS -gt 0 ]]; then
        print_warning "存在 $TEST_WARNINGS 个警告，建议检查并优化。"
    fi
    
    echo
    log_separator "="
}

# 主函数
main() {
    log_script_start "部署验证脚本"
    
    # 执行检查
    check_nginx
    check_php
    check_discuz
    check_web_access
    check_system_resources
    check_security
    
    # 生成报告
    generate_report
    
    # 根据结果返回退出码
    if [[ $TEST_FAILED -eq 0 ]]; then
        log_script_end "部署验证脚本" 0
        exit 0
    else
        log_script_end "部署验证脚本" 1
        exit 1
    fi
}

# 执行主函数
main "$@"