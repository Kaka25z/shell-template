#!/bin/bash

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 配置
TOOL_PATH="../../mysql_manage_tool.sh"
TEST_DB="test_shop"
TEST_USER="shop_admin"
TEST_PASSWORD="Shop@2024"
SQL_DIR="./sql_files"

# 函数：打印步骤
print_step() {
    echo
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}步骤 $1: $2${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo
}

# 函数：执行命令并显示
execute_cmd() {
    echo -e "${GREEN}执行命令：${NC}"
    echo "$ $1"
    echo
    eval "$1"
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ 成功${NC}"
    else
        echo -e "${RED}✗ 失败${NC}"
    fi
    echo
}

# 主测试流程
echo -e "${YELLOW}MySQL管理工具测试演示${NC}"
echo "测试环境："
echo "- 数据库: $TEST_DB"
echo "- 用户: $TEST_USER"
echo "- SQL文件目录: $SQL_DIR"
echo

# 检查工具是否存在
if [ ! -f "$TOOL_PATH" ]; then
    echo -e "${RED}错误：找不到管理工具脚本 $TOOL_PATH${NC}"
    exit 1
fi

# 检查SQL文件目录
if [ ! -d "$SQL_DIR" ]; then
    echo -e "${RED}错误：找不到SQL文件目录 $SQL_DIR${NC}"
    exit 1
fi

# 提示输入root密码
echo -e "${YELLOW}请准备MySQL root密码，测试过程中需要输入${NC}"
read -p "按Enter键继续..."

# 步骤1：查看现有用户
print_step 1 "查看现有MySQL用户"
execute_cmd "$TOOL_PATH -a list-users"

# 步骤2：创建测试数据库
print_step 2 "创建测试数据库"
execute_cmd "$TOOL_PATH -a create-db -d $TEST_DB"

# 步骤3：创建测试用户
print_step 3 "创建测试用户"
echo "将创建用户: $TEST_USER"
echo "密码: $TEST_PASSWORD"
execute_cmd "$TOOL_PATH -a create-user -u $TEST_USER -p $TEST_PASSWORD -h localhost"

# 步骤4：授予数据库权限
print_step 4 "授予用户权限"
execute_cmd "$TOOL_PATH -a grant -u $TEST_USER -d $TEST_DB --privileges 'ALL PRIVILEGES'"

# 步骤5：导入表结构
print_step 5 "导入表结构"
execute_cmd "$TOOL_PATH -a import -f $SQL_DIR/01_create_tables.sql -d $TEST_DB"

# 步骤6：导入测试数据
print_step 6 "导入测试数据"
execute_cmd "$TOOL_PATH -a import -f $SQL_DIR/02_insert_data.sql -d $TEST_DB"

# 步骤7：导入视图
print_step 7 "导入视图"
execute_cmd "$TOOL_PATH -a import -f $SQL_DIR/03_create_views.sql -d $TEST_DB"

# 步骤8：导入存储过程
print_step 8 "导入存储过程"
execute_cmd "$TOOL_PATH -a import -f $SQL_DIR/04_create_procedures.sql -d $TEST_DB"

# 步骤9：批量导入演示
print_step 9 "批量导入演示"
echo "创建新数据库并批量导入所有SQL文件"
execute_cmd "$TOOL_PATH -a batch-import -D $SQL_DIR -d ${TEST_DB}_batch --create-db"

# 步骤10：创建只读用户
print_step 10 "创建只读用户"
execute_cmd "$TOOL_PATH -a create-user -u ${TEST_USER}_readonly -p ReadOnly@2024 -h localhost"
execute_cmd "$TOOL_PATH -a grant -u ${TEST_USER}_readonly -d $TEST_DB --privileges 'SELECT'"

# 完成
echo
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}测试完成！${NC}"
echo -e "${GREEN}========================================${NC}"
echo
echo "测试结果摘要："
echo "1. 创建了数据库: $TEST_DB 和 ${TEST_DB}_batch"
echo "2. 创建了用户: $TEST_USER (完全权限) 和 ${TEST_USER}_readonly (只读权限)"
echo "3. 导入了表结构、数据、视图和存储过程"
echo
echo "您可以使用以下命令连接测试："
echo "mysql -h localhost -u $TEST_USER -p$TEST_PASSWORD $TEST_DB"
echo
echo "清理命令（如需要）："
echo "$TOOL_PATH -a delete-user -u $TEST_USER -h localhost"
echo "$TOOL_PATH -a delete-user -u ${TEST_USER}_readonly -h localhost"
echo "mysql -uroot -p -e 'DROP DATABASE IF EXISTS $TEST_DB, ${TEST_DB}_batch;'"