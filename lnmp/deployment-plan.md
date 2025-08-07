# LNMP + Discuz! X3.5 自动部署方案

## 部署环境
- 操作系统：CentOS 7
- Web服务器：Nginx 1.28.0（编译安装）
- PHP版本：8.0
- 论坛程序：Discuz! X3.5
- 网站根目录：/opt/www/discuz
- 数据库：使用外部数据库连接

## 依赖关系分析

### 1. 系统依赖
- 编译工具：gcc, gcc-c++, make, automake, autoconf
- 开发库：pcre-devel, zlib-devel, openssl-devel
- PHP依赖：libxml2-devel, curl-devel, libjpeg-devel, libpng-devel, freetype-devel, openldap-devel

### 2. Nginx编译依赖
- PCRE库：支持正则表达式
- zlib库：支持gzip压缩
- OpenSSL库：支持HTTPS

### 3. PHP 8.0依赖
- 必需扩展：
  - mysqli（连接MySQL）
  - pdo_mysql
  - gd（图片处理）
  - curl
  - mbstring（多字节字符串）
  - xml
  - json
  - fileinfo
  - zip

### 4. Discuz! X3.5要求
- PHP版本 >= 7.4
- 目录权限要求：
  - data/
  - data/cache/
  - data/avatar/
  - data/plugindata/
  - data/download/
  - data/addonmd5/
  - data/template/
  - data/threadcache/
  - data/attachment/
  - data/log/
  - uc_client/data/cache/
  - uc_server/data/cache/

## 部署流程

### 阶段1：环境准备
1. 更新系统包
2. 安装编译工具和依赖库
3. 创建运行用户和目录结构

### 阶段2：Nginx安装
1. 下载Nginx 1.28.0源码
2. 配置编译参数
3. 编译安装
4. 创建systemd服务文件
5. 配置防火墙

### 阶段3：PHP 8.0安装
1. 添加Remi仓库
2. 安装PHP 8.0和必需扩展
3. 配置PHP-FPM
4. 处理systemd超时问题（设置TimeoutStartSec=infinity）
5. 优化PHP配置

### 阶段4：Discuz安装
1. 下载Discuz! X3.5
2. 解压并部署到网站目录
3. 设置目录权限
4. 配置Nginx站点

### 阶段5：配置整合
1. 配置Nginx的PHP解析
2. 创建PHP-FPM池配置
3. 设置日志轮转
4. 安全加固

## 脚本结构设计

```
lnmp-discuz-deploy/
├── install.sh              # 主安装脚本
├── scripts/               
│   ├── install_nginx.sh    # Nginx安装脚本
│   ├── install_php.sh      # PHP安装脚本
│   ├── install_discuz.sh   # Discuz部署脚本
│   └── configure_services.sh # 服务配置脚本
├── configs/
│   ├── nginx.conf          # Nginx主配置
│   ├── discuz.conf         # Discuz站点配置
│   ├── php-fpm.conf        # PHP-FPM配置
│   └── www.conf            # PHP-FPM池配置
├── utils/
│   ├── common.sh           # 通用函数库
│   └── logger.sh           # 日志记录函数
└── logs/                   # 安装日志目录
```

## 关键配置点

### 1. Nginx PHP解析配置
```nginx
location ~ \.php$ {
    fastcgi_pass   127.0.0.1:9000;
    fastcgi_index  index.php;
    fastcgi_param  SCRIPT_FILENAME  $document_root$fastcgi_script_name;
    include        fastcgi_params;
}
```

### 2. PHP-FPM systemd配置
```ini
[Service]
Type=notify
TimeoutStartSec=infinity
ExecStart=/usr/sbin/php-fpm --nodaemonize
```

### 3. 安全配置
- 禁用不必要的PHP函数
- 设置合理的上传限制
- 配置访问控制

## 错误处理策略
1. 每个步骤添加返回值检查
2. 失败时提供回滚选项
3. 详细的日志记录
4. 友好的错误提示

## 部署后验证
1. 服务状态检查
2. PHP信息页面测试
3. Discuz安装向导访问测试
4. 日志文件检查