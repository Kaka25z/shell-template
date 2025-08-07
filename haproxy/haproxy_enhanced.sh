#!/bin/bash

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    exit 1
}

backup_config() {
    local backup_dir="/etc/haproxy/backups"
    local timestamp=$(date "+%Y%m%d_%H%M%S")
    local backup_file="$backup_dir/haproxy.cfg.$timestamp"
    
    mkdir -p "$backup_dir"
    
    if [[ -f "/etc/haproxy/haproxy.cfg" ]]; then
        cp "/etc/haproxy/haproxy.cfg" "$backup_file"
        log "配置文件已备份至: $backup_file"
    else
        warn "配置文件不存在，跳过备份"
    fi
}

validate_config() {
    if /usr/sbin/haproxy -f /etc/haproxy/haproxy.cfg -c &>/dev/null; then
        log "配置文件语法检查通过"
        return 0
    else
        error "配置文件语法错误，请检查配置"
        return 1
    fi
}

view_config() {
    echo
    log "当前HAProxy配置文件内容:"
    echo "==========================================="
    if [[ -f "/etc/haproxy/haproxy.cfg" ]]; then
        cat -n /etc/haproxy/haproxy.cfg
    else
        warn "配置文件不存在"
    fi
    echo "==========================================="
    echo
}

edit_config() {
    echo
    log "编辑HAProxy配置文件"
    
    if [[ ! -f "/etc/haproxy/haproxy.cfg" ]]; then
        warn "配置文件不存在，是否创建默认配置？(y/n)"
        read -p "选择: " create_default
        if [[ "$create_default" == "y" || "$create_default" == "Y" ]]; then
            create_default_config
        else
            return
        fi
    fi
    
    backup_config
    
    echo "请选择编辑方式:"
    echo "1) 使用vi编辑器"
    echo "2) 使用nano编辑器"
    echo "3) 替换整个配置文件"
    echo "4) 返回主菜单"
    echo
    read -p "请选择 (1-4): " edit_choice
    
    case $edit_choice in
        1)
            if command -v vi &> /dev/null; then
                vi /etc/haproxy/haproxy.cfg
            else
                error "vi编辑器不可用"
            fi
            ;;
        2)
            if command -v nano &> /dev/null; then
                nano /etc/haproxy/haproxy.cfg
            else
                error "nano编辑器不可用"
            fi
            ;;
        3)
            replace_config
            ;;
        4)
            return
            ;;
        *)
            error "无效选择"
            ;;
    esac
    
    echo
    log "配置文件编辑完成，正在验证配置..."
    if validate_config; then
        echo
        read -p "是否重启HAProxy服务使配置生效？(y/n): " restart_choice
        if [[ "$restart_choice" == "y" || "$restart_choice" == "Y" ]]; then
            systemctl restart haproxy
            if systemctl is-active --quiet haproxy; then
                log "HAProxy服务重启成功，配置已生效"
            else
                error "HAProxy服务重启失败"
            fi
        fi
    fi
}

replace_config() {
    echo
    log "替换配置文件内容"
    echo "请输入新的配置内容（输入EOF结束）:"
    echo
    
    local new_config=""
    local line
    
    while IFS= read -r line; do
        if [[ "$line" == "EOF" ]]; then
            break
        fi
        new_config+="$line\n"
    done
    
    if [[ -n "$new_config" ]]; then
        echo -e "$new_config" > /etc/haproxy/haproxy.cfg
        log "配置文件已更新"
    else
        warn "未输入任何内容，配置文件未更改"
    fi
}

restore_default_config() {
    echo
    log "恢复默认配置文件"
    
    if [[ -f "/etc/haproxy/haproxy.cfg" ]]; then
        backup_config
    fi
    
    read -p "确认要恢复到默认配置吗？这将覆盖当前配置 (y/n): " confirm
    
    if [[ "$confirm" == "y" || "$confirm" == "Y" ]]; then
        create_default_config
        log "已恢复默认配置文件"
        
        if validate_config; then
            read -p "是否重启HAProxy服务使配置生效？(y/n): " restart_choice
            if [[ "$restart_choice" == "y" || "$restart_choice" == "Y" ]]; then
                systemctl restart haproxy
                if systemctl is-active --quiet haproxy; then
                    log "HAProxy服务重启成功，默认配置已生效"
                else
                    error "HAProxy服务重启失败"
                fi
            fi
        fi
    else
        log "操作已取消"
    fi
}

list_backups() {
    local backup_dir="/etc/haproxy/backups"
    
    echo
    log "配置文件备份列表:"
    echo "==========================================="
    
    if [[ -d "$backup_dir" && $(ls -1 "$backup_dir"/haproxy.cfg.* 2>/dev/null | wc -l) -gt 0 ]]; then
        ls -la "$backup_dir"/haproxy.cfg.* | awk '{print $9, $5, $6, $7, $8}' | column -t
    else
        warn "暂无配置文件备份"
    fi
    
    echo "==========================================="
    echo
}

restore_from_backup() {
    local backup_dir="/etc/haproxy/backups"
    
    list_backups
    
    if [[ ! -d "$backup_dir" || $(ls -1 "$backup_dir"/haproxy.cfg.* 2>/dev/null | wc -l) -eq 0 ]]; then
        warn "没有可用的备份文件"
        return
    fi
    
    echo "请输入要恢复的备份文件名（不包含路径）:"
    read -p "备份文件名: " backup_filename
    
    local backup_file="$backup_dir/$backup_filename"
    
    if [[ -f "$backup_file" ]]; then
        backup_config
        cp "$backup_file" "/etc/haproxy/haproxy.cfg"
        log "已从备份恢复配置文件: $backup_filename"
        
        if validate_config; then
            read -p "是否重启HAProxy服务使配置生效？(y/n): " restart_choice
            if [[ "$restart_choice" == "y" || "$restart_choice" == "Y" ]]; then
                systemctl restart haproxy
                if systemctl is-active --quiet haproxy; then
                    log "HAProxy服务重启成功，配置已生效"
                else
                    error "HAProxy服务重启失败"
                fi
            fi
        fi
    else
        error "备份文件不存在: $backup_filename"
    fi
}

config_menu() {
    while true; do
        echo
        echo "========================================="
        echo "        HAProxy 配置文件管理"
        echo "========================================="
        echo "1) 查看当前配置文件"
        echo "2) 编辑配置文件"
        echo "3) 恢复默认配置"
        echo "4) 查看备份列表"
        echo "5) 从备份恢复配置"
        echo "6) 验证配置文件语法"
        echo "7) 返回主菜单"
        echo
        read -p "请选择 (1-7): " config_choice
        
        case $config_choice in
            1)
                view_config
                ;;
            2)
                edit_config
                ;;
            3)
                restore_default_config
                ;;
            4)
                list_backups
                ;;
            5)
                restore_from_backup
                ;;
            6)
                if [[ -f "/etc/haproxy/haproxy.cfg" ]]; then
                    validate_config
                else
                    warn "配置文件不存在"
                fi
                ;;
            7)
                break
                ;;
            *)
                error "无效选择"
                ;;
        esac
        
        echo
        read -p "按回车键继续..."
    done
}

install_haproxy() {
    log "开始安装HAProxy依赖包..."
    yum install -y gcc gcc-c++ make pcre-devel zlib-devel openssl-devel wget tar || error "依赖包安装失败"
    yum groupinstall "Development Tools" -y || error "开发工具安装失败"

    cd /tmp

    log "下载并编译Lua 5.4.6..."
    wget -q https://www.lua.org/ftp/lua-5.4.6.tar.gz || error "Lua下载失败"
    tar -xf lua-5.4.6.tar.gz
    cd lua-5.4.6
    make linux -j $(nproc) > /dev/null 2>&1 || error "Lua编译失败"
    make install > /dev/null 2>&1 || error "Lua安装失败"

    cd /tmp

    log "下载并编译HAProxy 3.2.3..."
    wget -q http://www.haproxy.org/download/3.2/src/haproxy-3.2.3.tar.gz || error "HAProxy下载失败"
    tar -xf haproxy-3.2.3.tar.gz
    cd haproxy-3.2.3
    make TARGET=linux-glibc USE_OPENSSL=1 USE_PCRE=1 USE_ZLIB=1 USE_SYSTEMD=1 USE_LUA=1 -j $(nproc) > /dev/null 2>&1 || error "HAProxy编译失败"
    make install PREFIX=/usr/local/haproxy > /dev/null 2>&1 || error "HAProxy安装失败"

    ln -sf /usr/local/haproxy/sbin/haproxy /usr/sbin/haproxy

    log "创建HAProxy用户和目录..."
    groupadd -f haproxy
    id -u haproxy &>/dev/null || useradd -g haproxy -s /sbin/nologin haproxy
    mkdir -p /etc/haproxy /var/lib/haproxy /etc/ssl/haproxy

    create_systemd_service
    log "HAProxy安装完成！"
}

create_systemd_service() {
    cat > /etc/systemd/system/haproxy.service << 'EOF'
[Unit]
Description=HAProxy Load Balancer
After=network.target

[Service]
ExecStartPre=/usr/sbin/haproxy -f /etc/haproxy/haproxy.cfg -c
ExecStart=/usr/sbin/haproxy -Ws -f /etc/haproxy/haproxy.cfg
ExecReload=/bin/kill -USR2 $MAINPID
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
}

create_default_config() {
    cat > /etc/haproxy/haproxy.cfg << 'EOF'
global
    log 127.0.0.1 local3 info
    chroot /usr/local/haproxy
    stats socket /var/lib/haproxy/haproxy.sock mode 600 level admin
    user haproxy
    group haproxy
    daemon
    pidfile /var/lib/haproxy/haproxy.pid

defaults
    log global
    mode http
    option httplog
    timeout connect 5000
    timeout client  50000
    timeout server  50000

listen stats
    bind 0.0.0.0:9999
    stats enable
    stats uri /haproxy-status
    stats auth admin:q1w2e3r4y5

frontend http-in
    bind *:80
    default_backend web

backend web
    server web1 127.0.0.1:8080 check
EOF
}

generate_ssl_cert() {
    local cert_path="/etc/ssl/haproxy"
    
    log "生成自签SSL证书..."
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout "$cert_path/haproxy.key" \
        -out "$cert_path/haproxy.crt" \
        -subj "/C=CN/ST=State/L=City/O=Organization/CN=localhost" \
        > /dev/null 2>&1 || error "SSL证书生成失败"
    
    cat "$cert_path/haproxy.crt" "$cert_path/haproxy.key" > "$cert_path/haproxy.pem"
    chmod 600 "$cert_path/haproxy.pem"
    chown haproxy:haproxy "$cert_path/haproxy.pem"
    
    log "SSL证书生成完成: $cert_path/haproxy.pem"
}

configure_static_dynamic_separation() {
    echo
    log "配置动静分离功能"
    echo "请输入后端服务器信息:"
    
    read -p "静态资源服务器IP: " static_ip
    read -p "静态资源服务器端口: " static_port
    read -p "动态资源服务器IP: " dynamic_ip
    read -p "动态资源服务器端口: " dynamic_port
    
    [[ -z "$static_ip" || -z "$static_port" || -z "$dynamic_ip" || -z "$dynamic_port" ]] && error "所有字段都必须填写"
    
    backup_config
    
    cat > /etc/haproxy/haproxy.cfg << EOF
global
    log 127.0.0.1 local3 info
    chroot /usr/local/haproxy
    stats socket /var/lib/haproxy/haproxy.sock mode 600 level admin
    user haproxy
    group haproxy
    daemon
    pidfile /var/lib/haproxy/haproxy.pid

defaults
    log global
    mode http
    option httplog
    timeout connect 5000
    timeout client  50000
    timeout server  50000

listen stats
    bind 0.0.0.0:9999
    stats enable
    stats uri /haproxy-status
    stats auth admin:q1w2e3r4y5

frontend http-in
    bind *:80
    
    acl is_static path_end .css .js .jpg .jpeg .png .gif .ico .svg .woff .woff2 .ttf .eot .html .htm
    
    use_backend static_servers if is_static
    default_backend dynamic_servers

backend static_servers
    server static1 $static_ip:$static_port check

backend dynamic_servers
    server dynamic1 $dynamic_ip:$dynamic_port check
EOF
    
    log "动静分离配置完成"
}

configure_acl_whitelist() {
    echo
    log "配置ACL白名单访问控制"
    echo "请输入允许访问的IP地址或网段（多个用空格分隔）:"
    read -p "白名单: " whitelist
    
    [[ -z "$whitelist" ]] && error "白名单不能为空"
    
    local acl_rules=""
    local use_backend_rules=""
    
    for ip in $whitelist; do
        acl_rules+="\n    acl allowed_ip src $ip"
    done
    
    backup_config
    
    sed -i '/frontend http-in/,/backend/ {
        /bind \*:80/a\
\
    # ACL白名单规则'"$acl_rules"'\
    http-request deny unless allowed_ip
    }' /etc/haproxy/haproxy.cfg
    
    log "ACL白名单配置完成，允许的IP/网段: $whitelist"
}

configure_https() {
    echo
    log "配置HTTPS功能"
    
    generate_ssl_cert
    
    backup_config
    
    sed -i '/bind \*:80/a\    bind *:443 ssl crt /etc/ssl/haproxy/haproxy.pem' /etc/haproxy/haproxy.cfg
    sed -i '/frontend http-in/,/backend/ {
        /bind \*:443/a\
\
    # 重定向HTTP到HTTPS\
    redirect scheme https code 301 if !{ ssl_fc }
    }' /etc/haproxy/haproxy.cfg
    
    log "HTTPS配置完成，HTTP请求将自动重定向到HTTPS"
}

start_haproxy() {
    systemctl daemon-reload
    systemctl enable haproxy
    systemctl restart haproxy
    
    if systemctl is-active --quiet haproxy; then
        log "HAProxy服务启动成功！"
        echo
        log "服务状态: $(systemctl is-active haproxy)"
        log "管理界面: http://YOUR_IP:9999/haproxy-status (admin:q1w2e3r4y5)"
        haproxy -v
    else
        error "HAProxy服务启动失败，请检查配置"
    fi
}

main() {
    echo "=========================================="
    echo "        HAProxy 增强安装脚本"
    echo "=========================================="
    echo
    
    if ! command -v haproxy &> /dev/null; then
        install_haproxy
        create_default_config
    else
        log "HAProxy已安装，跳过安装步骤"
    fi
    
    echo
    echo "请选择操作:"
    echo "1) 动静分离配置"
    echo "2) ACL白名单访问控制"
    echo "3) HTTPS自动配置"
    echo "4) 全部配置"
    echo "5) 使用默认配置并启动"
    echo "6) 配置文件管理"
    echo
    read -p "请选择 (1-6): " choice
    
    case $choice in
        1)
            configure_static_dynamic_separation
            start_haproxy
            ;;
        2)
            configure_acl_whitelist
            start_haproxy
            ;;
        3)
            configure_https
            start_haproxy
            ;;
        4)
            configure_static_dynamic_separation
            configure_acl_whitelist
            configure_https
            start_haproxy
            ;;
        5)
            create_default_config
            start_haproxy
            ;;
        6)
            config_menu
            ;;
        *)
            error "无效选择"
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi