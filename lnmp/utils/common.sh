#!/bin/bash
# 通用函数库

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 输出函数
print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# 系统检查函数
check_os() {
    if [[ ! -f /etc/redhat-release ]]; then
        print_error "此脚本仅支持CentOS/RHEL系统"
        return 1
    fi
    
    local version=$(rpm -q --qf "%{VERSION}" $(rpm -q --whatprovides redhat-release))
    if [[ "$version" != "7" ]]; then
        print_error "此脚本仅支持CentOS 7，当前版本: $version"
        return 1
    fi
    
    print_success "操作系统检查通过: CentOS $version"
    return 0
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        print_error "此脚本必须以root权限运行"
        return 1
    fi
    print_success "root权限检查通过"
    return 0
}

check_selinux() {
    if command -v getenforce &> /dev/null; then
        local status=$(getenforce)
        if [[ "$status" == "Enforcing" ]]; then
            print_warning "SELinux处于强制模式，可能会影响服务运行"
            print_info "建议临时关闭: setenforce 0"
            return 1
        fi
    fi
    print_success "SELinux检查通过"
    return 0
}

check_firewall() {
    if systemctl is-active --quiet firewalld; then
        print_info "防火墙已启用，将配置必要的端口"
        return 0
    else
        print_warning "防火墙未启用"
        return 0
    fi
}

# 工具函数
download_file() {
    local url=$1
    local dest=$2
    local max_retries=3
    local retry_count=0
    
    print_info "下载文件: $url"
    
    while [[ $retry_count -lt $max_retries ]]; do
        if wget -c -O "$dest" "$url" 2>&1 | tee -a "$LOG_FILE"; then
            print_success "文件下载成功: $dest"
            return 0
        else
            retry_count=$((retry_count + 1))
            print_warning "下载失败，重试 $retry_count/$max_retries"
            sleep 5
        fi
    done
    
    print_error "文件下载失败: $url"
    return 1
}

backup_file() {
    local file=$1
    if [[ -f "$file" ]]; then
        local backup="${file}.bak.$(date +%Y%m%d%H%M%S)"
        cp "$file" "$backup"
        print_info "已备份文件: $file -> $backup"
    fi
}

create_user() {
    local username=$1
    if ! id "$username" &>/dev/null; then
        useradd -r -s /sbin/nologin "$username"
        print_success "创建用户: $username"
    else
        print_info "用户已存在: $username"
    fi
}

set_permissions() {
    local path=$1
    local owner=$2
    local perms=$3
    
    if [[ -e "$path" ]]; then
        chown -R "$owner" "$path"
        chmod -R "$perms" "$path"
        print_success "设置权限: $path -> $owner:$perms"
    else
        print_error "路径不存在: $path"
        return 1
    fi
}

# 检查命令是否存在
command_exists() {
    command -v "$1" &> /dev/null
}

# 安装包检查
check_package() {
    local package=$1
    if rpm -q "$package" &> /dev/null; then
        return 0
    else
        return 1
    fi
}

# 获取系统信息
get_system_info() {
    local cpu_cores=$(nproc)
    local memory_mb=$(free -m | awk '/^Mem:/{print $2}')
    local disk_gb=$(df -h / | awk 'NR==2{print $4}')
    
    print_info "系统信息:"
    print_info "  CPU核心数: $cpu_cores"
    print_info "  内存大小: ${memory_mb}MB"
    print_info "  磁盘剩余: $disk_gb"
}

# 配置防火墙端口
configure_firewall_port() {
    local port=$1
    local protocol=${2:-tcp}
    
    if systemctl is-active --quiet firewalld; then
        firewall-cmd --permanent --add-port=${port}/${protocol}
        firewall-cmd --reload
        print_success "防火墙端口已开放: ${port}/${protocol}"
    fi
}

# 等待服务启动
wait_for_service() {
    local service=$1
    local max_wait=30
    local wait_time=0
    
    print_info "等待服务启动: $service"
    
    while [[ $wait_time -lt $max_wait ]]; do
        if systemctl is-active --quiet "$service"; then
            print_success "服务已启动: $service"
            return 0
        fi
        sleep 1
        wait_time=$((wait_time + 1))
    done
    
    print_error "服务启动超时: $service"
    return 1
}

# 清理临时文件
cleanup_temp_files() {
    local temp_dir=$1
    if [[ -d "$temp_dir" ]]; then
        rm -rf "$temp_dir"
        print_info "清理临时文件: $temp_dir"
    fi
}

# 导出函数
export -f print_info print_success print_error print_warning
export -f check_os check_root check_selinux check_firewall
export -f download_file backup_file create_user set_permissions
export -f command_exists check_package get_system_info
export -f configure_firewall_port wait_for_service cleanup_temp_files