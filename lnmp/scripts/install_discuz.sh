#!/bin/bash
# Discuz! X3.5 部署脚本

# 设置错误处理
set -e
trap 'echo "错误发生在第 $LINENO 行"; exit 1' ERR

# 加载公共函数
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../utils/common.sh"
source "$SCRIPT_DIR/../utils/logger.sh"

# 定义变量
DISCUZ_URL="https://gitee.com/Discuz/DiscuzX/attach_files/2044572/download"
DISCUZ_FILE="DiscuzX_3.5.zip"
TEMP_DIR="/tmp/discuz-install"
WEB_ROOT="/opt/www/discuz"
WEB_USER="nginx"
WEB_GROUP="nginx"

# 函数：安装必要工具
install_tools() {
    log_step 1 "安装必要工具"
    
    local tools=("unzip" "wget")
    
    for tool in "${tools[@]}"; do
        if ! command_exists "$tool"; then
            log_info "安装工具: $tool"
            yum install -y "$tool" || log_error_exit "安装 $tool 失败"
        else
            log_info "工具已安装: $tool"
        fi
    done
    
    log_success "工具安装完成"
}

# 函数：创建网站目录
create_web_directory() {
    log_step 2 "创建网站目录"
    
    # 创建父目录
    mkdir -p "$(dirname "$WEB_ROOT")"
    
    # 如果目录已存在，备份
    if [[ -d "$WEB_ROOT" ]]; then
        local backup_dir="${WEB_ROOT}.bak.$(date +%Y%m%d%H%M%S)"
        log_warning "网站目录已存在，备份到: $backup_dir"
        mv "$WEB_ROOT" "$backup_dir"
    fi
    
    # 创建新目录
    mkdir -p "$WEB_ROOT"
    
    log_success "网站目录创建完成: $WEB_ROOT"
}

# 函数：下载Discuz
download_discuz() {
    log_step 3 "下载Discuz! X3.5"
    
    # 创建临时目录
    mkdir -p "$TEMP_DIR"
    cd "$TEMP_DIR"
    
    # 下载文件
    if [[ -f "$DISCUZ_FILE" ]]; then
        log_info "Discuz文件已存在，跳过下载"
    else
        log_info "开始下载Discuz! X3.5..."
        download_file "$DISCUZ_URL" "$DISCUZ_FILE"
    fi
    
    # 检查文件
    if [[ ! -f "$DISCUZ_FILE" ]]; then
        log_error_exit "Discuz文件下载失败"
    fi
    
    log_success "Discuz下载完成"
}

# 函数：解压并部署Discuz
deploy_discuz() {
    log_step 4 "解压并部署Discuz"
    
    cd "$TEMP_DIR"
    
    # 解压文件
    log_info "解压Discuz文件..."
    unzip -q -o "$DISCUZ_FILE" || log_error_exit "解压失败"
    
    # 查找upload目录
    local upload_dir=""
    if [[ -d "upload" ]]; then
        upload_dir="upload"
    else
        # 查找可能的upload目录位置
        upload_dir=$(find . -name "upload" -type d | head -n 1)
    fi
    
    if [[ -z "$upload_dir" ]] || [[ ! -d "$upload_dir" ]]; then
        log_error "未找到upload目录，尝试查找源文件..."
        
        # 列出解压后的内容
        log_info "解压后的文件结构:"
        ls -la
        
        # 查找可能的Discuz文件
        if [[ -d "DiscuzX" ]]; then
            cd "DiscuzX"
            if [[ -d "upload" ]]; then
                upload_dir="upload"
            fi
        fi
    fi
    
    if [[ -z "$upload_dir" ]] || [[ ! -d "$upload_dir" ]]; then
        log_error_exit "未找到Discuz源码目录"
    fi
    
    log_info "找到Discuz源码目录: $upload_dir"
    
    # 复制文件到网站目录
    log_info "复制文件到网站目录..."
    cp -rf "$upload_dir"/* "$WEB_ROOT/" || log_error_exit "文件复制失败"
    
    # 复制其他必要文件（如果存在）
    if [[ -f "readme.html" ]]; then
        cp -f "readme.html" "$WEB_ROOT/"
    fi
    
    log_success "Discuz部署完成"
}

# 函数：设置目录权限
set_permissions() {
    log_step 5 "设置目录权限"
    
    log_info "设置文件所有者..."
    chown -R "$WEB_USER:$WEB_GROUP" "$WEB_ROOT"
    
    log_info "设置基础权限..."
    find "$WEB_ROOT" -type f -exec chmod 644 {} \;
    find "$WEB_ROOT" -type d -exec chmod 755 {} \;
    
    log_info "设置可写目录权限..."
    
    # Discuz需要写权限的目录列表
    local writable_dirs=(
        "data"
        "data/attachment"
        "data/attachment/album"
        "data/attachment/common"
        "data/attachment/forum"
        "data/attachment/group"
        "data/attachment/portal"
        "data/attachment/profile"
        "data/attachment/swfupload"
        "data/attachment/temp"
        "data/avatar"
        "data/cache"
        "data/download"
        "data/log"
        "data/plugindata"
        "data/template"
        "data/threadcache"
        "data/addonmd5"
        "uc_client/data/cache"
        "uc_server/data"
        "uc_server/data/avatar"
        "uc_server/data/backup"
        "uc_server/data/cache"
        "uc_server/data/logs"
        "uc_server/data/tmp"
        "uc_server/data/view"
        "config"
    )
    
    for dir in "${writable_dirs[@]}"; do
        local full_path="$WEB_ROOT/$dir"
        if [[ ! -d "$full_path" ]]; then
            mkdir -p "$full_path"
            log_info "创建目录: $dir"
        fi
        chmod -R 777 "$full_path"
        log_info "设置可写权限: $dir"
    done
    
    # 设置配置文件权限
    local config_files=(
        "config/config_global.php"
        "config/config_ucenter.php"
        "uc_server/data/config.inc.php"
    )
    
    for file in "${config_files[@]}"; do
        local full_path="$WEB_ROOT/$file"
        if [[ -f "$full_path" ]]; then
            chmod 777 "$full_path"
            log_info "设置配置文件权限: $file"
        fi
    done
    
    log_success "权限设置完成"
}

# 函数：创建安装引导文件
create_install_guide() {
    log_step 6 "创建安装引导文件"
    
    cat > "$WEB_ROOT/install_guide.html" << 'EOF'
<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <title>Discuz! X3.5 安装引导</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 40px; line-height: 1.6; }
        h1 { color: #333; }
        .info { background: #f0f0f0; padding: 20px; border-radius: 5px; }
        .warning { color: #ff6600; font-weight: bold; }
        .success { color: #009900; font-weight: bold; }
        code { background: #f4f4f4; padding: 2px 5px; border-radius: 3px; }
        ol li { margin-bottom: 10px; }
    </style>
</head>
<body>
    <h1>Discuz! X3.5 安装引导</h1>
    
    <div class="info">
        <p class="success">✓ Discuz! X3.5 已成功部署到服务器！</p>
        <p>现在您可以通过以下步骤完成安装：</p>
    </div>
    
    <h2>安装步骤</h2>
    <ol>
        <li>访问安装页面：<a href="/install/" target="_blank">点击这里开始安装</a></li>
        <li>按照安装向导的提示进行操作</li>
        <li>准备好数据库连接信息：
            <ul>
                <li>数据库服务器地址</li>
                <li>数据库名称</li>
                <li>数据库用户名</li>
                <li>数据库密码</li>
            </ul>
        </li>
        <li>设置管理员账号和密码</li>
        <li>完成安装后，<span class="warning">请务必删除 install 目录</span></li>
    </ol>
    
    <h2>重要提示</h2>
    <ul>
        <li class="warning">安装完成后必须删除 install 目录，以确保安全</li>
        <li>建议定期备份数据库和附件</li>
        <li>及时更新到最新版本</li>
    </ul>
    
    <h2>目录权限检查</h2>
    <p>以下目录已设置为可写权限：</p>
    <ul>
        <li><code>data/</code> 及其子目录</li>
        <li><code>config/</code></li>
        <li><code>uc_client/data/cache/</code></li>
        <li><code>uc_server/data/</code> 及其子目录</li>
    </ul>
    
    <h2>技术支持</h2>
    <ul>
        <li>官方网站：<a href="https://www.discuz.net/" target="_blank">Discuz! 官网</a></li>
        <li>官方论坛：<a href="https://www.discuz.net/forum.php" target="_blank">Discuz! 论坛</a></li>
    </ul>
</body>
</html>
EOF

    chown "$WEB_USER:$WEB_GROUP" "$WEB_ROOT/install_guide.html"
    log_success "安装引导文件创建完成"
}

# 函数：配置Nginx站点
configure_nginx_site() {
    log_step 7 "配置Nginx站点"
    
    # 复制Discuz站点配置
    cp "$SCRIPT_DIR/../configs/discuz.conf" "/etc/nginx/conf.d/discuz.conf"
    
    # 测试Nginx配置
    log_info "测试Nginx配置..."
    if nginx -t; then
        log_success "Nginx配置测试通过"
        
        # 重载Nginx
        log_info "重载Nginx配置..."
        if systemctl is-active --quiet nginx; then
            systemctl reload nginx
            log_success "Nginx配置重载成功"
        else
            log_warning "Nginx未运行，请手动启动"
        fi
    else
        log_error "Nginx配置测试失败，请检查配置"
    fi
}

# 函数：清理临时文件
cleanup() {
    log_step 8 "清理临时文件"
    cleanup_temp_files "$TEMP_DIR"
}

# 函数：显示安装信息
show_installation_info() {
    log_separator
    log_success "Discuz! X3.5 部署完成！"
    log_separator
    
    # 获取服务器IP
    local server_ip=$(ip addr show | grep 'inet ' | grep -v '127.0.0.1' | awk '{print $2}' | cut -d/ -f1 | head -n1)
    
    log_info "访问信息:"
    log_info "  安装引导: http://${server_ip}/install_guide.html"
    log_info "  安装页面: http://${server_ip}/install/"
    log_info "  网站目录: $WEB_ROOT"
    
    log_separator
    log_warning "重要提示:"
    log_warning "1. 请准备好数据库连接信息"
    log_warning "2. 安装完成后必须删除 install 目录"
    log_warning "3. 建议修改 config 目录权限为 755"
    log_separator
}

# 主函数
main() {
    log_script_start "Discuz! X3.5 部署脚本"
    
    # 检查系统
    check_root || exit 1
    
    # 执行部署步骤
    install_tools
    create_web_directory
    download_discuz
    deploy_discuz
    set_permissions
    create_install_guide
    configure_nginx_site
    cleanup
    
    # 显示安装信息
    show_installation_info
    
    log_script_end "Discuz! X3.5 部署脚本" 0
}

# 执行主函数
main "$@"