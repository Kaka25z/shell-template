#!/bin/bash
# 脚本语法检查工具

echo "================================"
echo "LNMP部署脚本语法检查"
echo "================================"
echo

# 颜色定义
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

# 计数器
TOTAL=0
PASSED=0
FAILED=0

# 检查单个文件
check_file() {
    local file=$1
    TOTAL=$((TOTAL + 1))
    
    printf "检查: %-40s " "$file"
    
    if bash -n "$file" 2>/dev/null; then
        echo -e "${GREEN}✓ 通过${NC}"
        PASSED=$((PASSED + 1))
    else
        echo -e "${RED}✗ 失败${NC}"
        FAILED=$((FAILED + 1))
        bash -n "$file"
    fi
}

# 检查所有Shell脚本
echo "检查主脚本..."
check_file "install.sh"
echo

echo "检查工具脚本..."
for file in utils/*.sh; do
    if [[ -f "$file" ]]; then
        check_file "$file"
    fi
done
echo

echo "检查安装脚本..."
for file in scripts/*.sh; do
    if [[ -f "$file" ]]; then
        check_file "$file"
    fi
done
echo

# 检查配置文件
echo "检查配置文件格式..."
echo

# 检查Nginx配置
if [[ -f "configs/nginx.conf" ]]; then
    printf "检查: %-40s " "configs/nginx.conf"
    echo -e "${GREEN}✓ 存在${NC}"
fi

if [[ -f "configs/discuz.conf" ]]; then
    printf "检查: %-40s " "configs/discuz.conf"
    echo -e "${GREEN}✓ 存在${NC}"
fi

if [[ -f "configs/www.conf" ]]; then
    printf "检查: %-40s " "configs/www.conf"
    echo -e "${GREEN}✓ 存在${NC}"
fi

echo
echo "================================"
echo "检查结果汇总"
echo "================================"
echo "总文件数: $TOTAL"
echo -e "通过: ${GREEN}$PASSED${NC}"
echo -e "失败: ${RED}$FAILED${NC}"
echo

if [[ $FAILED -eq 0 ]]; then
    echo -e "${GREEN}所有脚本语法检查通过！${NC}"
    exit 0
else
    echo -e "${RED}发现 $FAILED 个语法错误，请修复后重试。${NC}"
    exit 1
fi