#!/bin/bash

# HAProxy 管理脚本
# 功能：编译安装HAProxy，配置动静分离、ACL白名单、HTTPS等功能

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 配置文件路径
HAPROXY_CONFIG="/etc/haproxy/haproxy.cfg"
BACKUP_DIR="/etc/haproxy/backup"
CERT_DIR="/etc/haproxy/certs"

# 打印带颜色的消息
print_msg() {
    local color=$1
    local msg=$2
    echo -e "${color}${msg}${NC}"
}

# 检查是否为root用户
check_root() {
    if [ "$EUID" -ne 0 ]; then 
        print_msg $RED "错误：请使用root权限运行此脚本"
        exit 1
    fi
}

# 备份配置文件
backup_config() {
    if [ -f "$HAPROXY_CONFIG" ]; then
        mkdir -p "$BACKUP_DIR"
        local backup_file="$BACKUP_DIR/haproxy.cfg.$(date +%Y%m%d-%H%M%S)"
        cp "$HAPROXY_CONFIG" "$backup_file"
        print_msg $GREEN "配置已备份到: $backup_file"
        
        # 保留最近5个备份
        ls -t "$BACKUP_DIR"/haproxy.cfg.* 2>/dev/null | tail -n +6 | xargs -r rm
    fi
}

# 检查配置文件语法
check_config() {
    if haproxy -c -f "$HAPROXY_CONFIG" >/dev/null 2>&1; then
        return 0
    else
        print_msg $RED "配置文件语法错误："
        haproxy -c -f "$HAPROXY_CONFIG"
        return 1
    fi
}

# 重启HAProxy服务
restart_haproxy() {
    if check_config; then
        systemctl restart haproxy
        if [ $? -eq 0 ]; then
            print_msg $GREEN "HAProxy服务已成功重启"
        else
            print_msg $RED "HAProxy服务重启失败"
            return 1
        fi
    else
        print_msg $RED "配置文件有误，取消重启"
        return 1
    fi
}

# 编译安装HAProxy
install_haproxy() {
    print_msg $YELLOW "开始安装HAProxy..."
    
    # 安装依赖包
    print_msg $GREEN "安装依赖包..."
    yum install -y gcc gcc-c++ make pcre-devel zlib-devel openssl-devel wget tar || {
        print_msg $RED "依赖包安装失败"
        return 1
    }
    
    # 安装Lua
    print_msg $GREEN "编译安装Lua..."
    cd /tmp
    wget -q https://www.lua.org/ftp/lua-5.4.6.tar.gz
    tar -xf lua-5.4.6.tar.gz
    cd lua-5.4.6
    make linux -j $(nproc) >/dev/null
    make install >/dev/null 2>&1
    
    # 安装HAProxy
    print_msg $GREEN "编译安装HAProxy..."
    cd /tmp
    wget -q http://www.haproxy.org/download/3.2/src/haproxy-3.2.3.tar.gz
    tar -xf haproxy-3.2.3.tar.gz
    cd haproxy-3.2.3
    
    make TARGET=linux-glibc USE_OPENSSL=1 USE_PCRE=1 USE_ZLIB=1 USE_SYSTEMD=1 USE_LUA=1 -j $(nproc)
    make install PREFIX=/usr/local/haproxy >/dev/null 2>&1
    
    # 创建软链接
    ln -sf /usr/local/haproxy/sbin/haproxy /usr/sbin/haproxy
    
    # 创建用户和组
    groupadd haproxy 2>/dev/null
    useradd -g haproxy -s /sbin/nologin haproxy 2>/dev/null
    
    # 创建必要目录
    mkdir -p /etc/haproxy
    mkdir -p /var/lib/haproxy
    mkdir -p "$CERT_DIR"
    
    # 创建默认配置文件
    cat > "$HAPROXY_CONFIG" << 'EOF'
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
    stats auth admin:admin123

frontend http-in
    bind *:80
    default_backend servers

backend servers
    balance roundrobin
    server server1 127.0.0.1:8080 check
EOF

    # 创建systemd服务文件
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

    # 启动服务
    systemctl daemon-reload
    systemctl enable haproxy --now
    
    print_msg $GREEN "HAProxy安装完成！"
    haproxy -v
}

# 配置动静分离
configure_static_dynamic() {
    print_msg $YELLOW "配置动静分离..."
    
    # 备份当前配置
    backup_config
    
    # 收集静态服务器信息
    print_msg $GREEN "请输入静态资源服务器信息（输入空行结束）："
    local static_servers=""
    local count=1
    while true; do
        read -p "静态服务器$count IP:端口: " server
        [ -z "$server" ] && break
        static_servers="${static_servers}    server static$count $server check\n"
        ((count++))
    done
    
    # 收集动态服务器信息
    print_msg $GREEN "请输入动态应用服务器信息（输入空行结束）："
    local dynamic_servers=""
    count=1
    while true; do
        read -p "动态服务器$count IP:端口: " server
        [ -z "$server" ] && break
        dynamic_servers="${dynamic_servers}    server app$count $server check\n"
        ((count++))
    done
    
    # 检查是否已有动静分离配置
    if grep -q "acl static_content" "$HAPROXY_CONFIG"; then
        print_msg $YELLOW "检测到已有动静分离配置，正在更新..."
        # 更新现有配置
        sed -i '/backend static_servers/,/^backend\|^frontend\|^listen\|^$/c\backend static_servers\n    balance roundrobin\n'"$static_servers" "$HAPROXY_CONFIG"
        sed -i '/backend dynamic_servers/,/^backend\|^frontend\|^listen\|^$/c\backend dynamic_servers\n    balance roundrobin\n'"$dynamic_servers" "$HAPROXY_CONFIG"
    else
        # 添加新配置
        # 在frontend http-in中添加ACL规则
        sed -i '/frontend http-in/,/^backend\|^frontend\|^listen/{
            /default_backend/i\    # 动静分离ACL\n    acl static_content path_end .jpg .jpeg .png .gif .css .js .ico .woff .woff2 .ttf .svg .webp\n    \n    # 使用后端\n    use_backend static_servers if static_content
            s/default_backend.*/default_backend dynamic_servers/
        }' "$HAPROXY_CONFIG"
        
        # 添加静态和动态后端配置
        cat >> "$HAPROXY_CONFIG" << EOF

# 静态资源后端
backend static_servers
    balance roundrobin
$(echo -e "$static_servers")

# 动态应用后端
backend dynamic_servers
    balance roundrobin
$(echo -e "$dynamic_servers")
EOF
    fi
    
    # 重启服务
    if restart_haproxy; then
        print_msg $GREEN "动静分离配置完成！"
    else
        print_msg $RED "配置失败，请检查配置文件"
    fi
}

# 配置ACL白名单
configure_acl_whitelist() {
    print_msg $YELLOW "配置ACL白名单..."
    
    # 备份当前配置
    backup_config
    
    # 收集白名单IP
    print_msg $GREEN "请输入允许访问的IP地址或CIDR（如192.168.1.0/24，输入空行结束）："
    local whitelist_ips=""
    while true; do
        read -p "IP/CIDR: " ip
        [ -z "$ip" ] && break
        whitelist_ips="${whitelist_ips} $ip"
    done
    
    if [ -z "$whitelist_ips" ]; then
        print_msg $RED "未输入任何IP地址，取消配置"
        return
    fi
    
    # 检查是否已有ACL配置
    if grep -q "acl whitelist src" "$HAPROXY_CONFIG"; then
        print_msg $YELLOW "检测到已有ACL白名单配置，正在更新..."
        # 更新现有ACL
        sed -i "s/acl whitelist src.*/acl whitelist src$whitelist_ips/" "$HAPROXY_CONFIG"
    else
        # 添加新的ACL配置
        sed -i '/frontend http-in/,/^backend\|^frontend\|^listen/{
            /bind/a\    \n    # ACL白名单\n    acl whitelist src'"$whitelist_ips"'\n    http-request deny if !whitelist
        }' "$HAPROXY_CONFIG"
    fi
    
    # 重启服务
    if restart_haproxy; then
        print_msg $GREEN "ACL白名单配置完成！"
    else
        print_msg $RED "配置失败，请检查配置文件"
    fi
}

# 生成自签名证书
generate_ssl_cert() {
    mkdir -p "$CERT_DIR"
    
    print_msg $GREEN "生成自签名证书..."
    
    # 生成私钥和证书
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout "$CERT_DIR/haproxy.key" \
        -out "$CERT_DIR/haproxy.crt" \
        -subj "/C=CN/ST=Beijing/L=Beijing/O=HAProxy/CN=haproxy.local" \
        >/dev/null 2>&1
    
    # 合并证书和私钥
    cat "$CERT_DIR/haproxy.crt" "$CERT_DIR/haproxy.key" > "$CERT_DIR/haproxy.pem"
    chmod 600 "$CERT_DIR/haproxy.pem"
    
    print_msg $GREEN "证书生成完成：$CERT_DIR/haproxy.pem"
}

# 配置HTTPS
configure_https() {
    print_msg $YELLOW "配置HTTPS..."
    
    # 备份当前配置
    backup_config
    
    # 生成证书
    generate_ssl_cert
    
    # 检查是否已有HTTPS配置
    if grep -q "bind.*:443.*ssl" "$HAPROXY_CONFIG"; then
        print_msg $YELLOW "检测到已有HTTPS配置"
    else
        # 添加HTTPS配置
        # 在global部分添加SSL配置
        sed -i '/^global/,/^defaults/{
            /pidfile/a\    \n    # SSL/TLS配置\n    ssl-default-bind-ciphers ECDHE+AESGCM:ECDHE+AES256:ECDHE+AES128\n    ssl-default-bind-options no-sslv3 no-tlsv10 no-tlsv11\n    tune.ssl.default-dh-param 2048
        }' "$HAPROXY_CONFIG"
        
        # 在frontend添加HTTPS监听和重定向
        sed -i '/frontend http-in/,/^backend\|^frontend\|^listen/{
            /bind.*:80/a\    # HTTPS监听\n    bind *:443 ssl crt '"$CERT_DIR"'/haproxy.pem\n    \n    # HTTP到HTTPS重定向\n    redirect scheme https code 301 if !{ ssl_fc }
        }' "$HAPROXY_CONFIG"
    fi
    
    # 重启服务
    if restart_haproxy; then
        print_msg $GREEN "HTTPS配置完成！"
        print_msg $YELLOW "证书路径：$CERT_DIR/haproxy.pem"
    else
        print_msg $RED "配置失败，请检查配置文件"
    fi
}

# 恢复默认配置
restore_default_config() {
    print_msg $YELLOW "恢复默认配置..."
    
    # 备份当前配置
    backup_config
    
    # 确认操作
    print_msg $RED "警告：此操作将清除所有自定义配置！"
    read -p "确定要恢复默认配置吗？[y/N]: " confirm
    
    if [[ ! $confirm =~ ^[Yy]$ ]]; then
        print_msg $YELLOW "操作已取消"
        return
    fi
    
    # 写入默认配置
    cat > "$HAPROXY_CONFIG" << 'EOF'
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
    stats auth admin:admin123

frontend http-in
    bind *:80
    default_backend servers

backend servers
    balance roundrobin
    server server1 127.0.0.1:8080 check
EOF
    
    # 重启服务
    if restart_haproxy; then
        print_msg $GREEN "已成功恢复默认配置！"
    else
        print_msg $RED "恢复默认配置失败"
    fi
}

# 编辑配置文件
edit_config() {
    print_msg $YELLOW "编辑HAProxy配置文件..."
    
    # 备份当前配置
    backup_config
    
    # 检查编辑器
    local editor=""
    if command -v vim >/dev/null 2>&1; then
        editor="vim"
    elif command -v vi >/dev/null 2>&1; then
        editor="vi"
    elif command -v nano >/dev/null 2>&1; then
        editor="nano"
    else
        print_msg $RED "未找到可用的文本编辑器（vim/vi/nano）"
        return
    fi
    
    print_msg $GREEN "使用 $editor 编辑配置文件..."
    print_msg $YELLOW "提示：编辑完成后保存退出，脚本会自动检查配置并重启服务"
    echo
    read -p "按回车键开始编辑..."
    
    # 编辑配置文件
    $editor "$HAPROXY_CONFIG"
    
    # 检查配置
    print_msg $YELLOW "检查配置文件..."
    if check_config; then
        print_msg $GREEN "配置文件语法正确"
        read -p "是否重启HAProxy服务？[Y/n]: " restart_confirm
        if [[ ! $restart_confirm =~ ^[Nn]$ ]]; then
            restart_haproxy
        fi
    else
        print_msg $RED "配置文件有错误，请重新编辑"
        read -p "是否重新编辑？[Y/n]: " edit_again
        if [[ ! $edit_again =~ ^[Nn]$ ]]; then
            edit_config
        fi
    fi
}

# 查看当前配置
view_config() {
    print_msg $YELLOW "当前HAProxy配置："
    echo "=================================="
    cat "$HAPROXY_CONFIG"
    echo "=================================="
    
    # 显示服务状态
    print_msg $YELLOW "\nHAProxy服务状态："
    systemctl status haproxy --no-pager
}

# 显示菜单
show_menu() {
    echo
    print_msg $YELLOW "========== HAProxy 管理脚本 =========="
    echo "1. 编译安装 HAProxy"
    echo "2. 配置动静分离"
    echo "3. 配置 ACL 白名单"
    echo "4. 配置 HTTPS"
    echo "5. 查看当前配置"
    echo "6. 编辑配置文件"
    echo "7. 恢复默认配置"
    echo "8. 重启 HAProxy 服务"
    echo "9. 退出"
    echo "======================================"
}

# 主函数
main() {
    check_root
    
    while true; do
        show_menu
        read -p "请选择操作 [1-9]: " choice
        
        case $choice in
            1)
                if command -v haproxy >/dev/null 2>&1; then
                    print_msg $YELLOW "HAProxy已安装，版本信息："
                    haproxy -v
                    read -p "是否重新安装？[y/N]: " confirm
                    [[ $confirm =~ ^[Yy]$ ]] && install_haproxy
                else
                    install_haproxy
                fi
                ;;
            2)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    configure_static_dynamic
                fi
                ;;
            3)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    configure_acl_whitelist
                fi
                ;;
            4)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    configure_https
                fi
                ;;
            5)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    view_config
                fi
                ;;
            6)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    edit_config
                fi
                ;;
            7)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    restore_default_config
                fi
                ;;
            8)
                if [ ! -f "$HAPROXY_CONFIG" ]; then
                    print_msg $RED "请先安装HAProxy"
                else
                    restart_haproxy
                fi
                ;;
            9)
                print_msg $GREEN "退出脚本"
                exit 0
                ;;
            *)
                print_msg $RED "无效的选择，请重新输入"
                ;;
        esac
        
        echo
        read -p "按回车键继续..."
    done
}

# 运行主函数
main