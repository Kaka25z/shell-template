# LNMP + Discuz! X3.5 部署流程图

## 整体部署流程

```mermaid
graph TD
    A[开始部署] --> B[检查系统环境]
    B --> C{CentOS 7?}
    C -->|是| D[安装基础依赖]
    C -->|否| E[提示错误并退出]
    
    D --> F[创建目录结构]
    F --> G[安装Nginx 1.28.0]
    G --> H[安装PHP 8.0]
    H --> I[部署Discuz! X3.5]
    I --> J[配置服务]
    J --> K[启动服务]
    K --> L[验证部署]
    L --> M{验证成功?}
    M -->|是| N[输出访问信息]
    M -->|否| O[查看错误日志]
    N --> P[部署完成]
    O --> P
```

## Nginx安装流程

```mermaid
graph LR
    A1[下载Nginx源码] --> A2[安装编译依赖]
    A2 --> A3[配置编译参数]
    A3 --> A4[编译安装]
    A4 --> A5[创建systemd服务]
    A5 --> A6[配置防火墙]
    A6 --> A7[测试Nginx]
```

## PHP安装流程

```mermaid
graph LR
    B1[添加Remi仓库] --> B2[安装PHP 8.0]
    B2 --> B3[安装PHP扩展]
    B3 --> B4[配置PHP-FPM]
    B4 --> B5[处理systemd超时]
    B5 --> B6[优化PHP配置]
    B6 --> B7[测试PHP-FPM]
```

## Discuz部署流程

```mermaid
graph LR
    C1[下载Discuz] --> C2[解压文件]
    C2 --> C3[移动到网站目录]
    C3 --> C4[设置目录权限]
    C4 --> C5[配置Nginx站点]
    C5 --> C6[重载Nginx配置]
```

## 错误处理机制

```mermaid
graph TD
    E1[执行步骤] --> E2{检查返回值}
    E2 -->|成功| E3[继续下一步]
    E2 -->|失败| E4[记录错误日志]
    E4 --> E5{是否可恢复?}
    E5 -->|是| E6[尝试修复]
    E5 -->|否| E7[回滚操作]
    E6 --> E8{修复成功?}
    E8 -->|是| E3
    E8 -->|否| E7
    E7 --> E9[清理环境]
    E9 --> E10[退出脚本]
```

## 目录结构

```
/opt/www/discuz/                 # Discuz根目录
├── admin.php                    # 后台入口
├── api.php                      # API接口
├── config/                      # 配置目录
├── data/                        # 数据目录（需要写权限）
│   ├── attachment/              # 附件目录
│   ├── avatar/                  # 头像目录
│   ├── cache/                   # 缓存目录
│   ├── log/                     # 日志目录
│   └── template/                # 模板缓存
├── install/                     # 安装目录（安装后需删除）
├── source/                      # 源码目录
├── static/                      # 静态资源
├── template/                    # 模板目录
├── uc_client/                   # UCenter客户端
└── uc_server/                   # UCenter服务端

/etc/nginx/                      # Nginx配置目录
├── nginx.conf                   # 主配置文件
├── conf.d/                      # 站点配置目录
│   └── discuz.conf             # Discuz站点配置
└── fastcgi_params              # FastCGI参数

/etc/php-fpm.d/                  # PHP-FPM配置目录
└── www.conf                     # 默认池配置

/var/log/                        # 日志目录
├── nginx/                       # Nginx日志
│   ├── access.log
│   └── error.log
└── php-fpm/                     # PHP-FPM日志
    └── www-error.log
```

## 服务端口分配

| 服务 | 端口 | 说明 |
|------|------|------|
| Nginx | 80 | HTTP服务 |
| Nginx | 443 | HTTPS服务（可选） |
| PHP-FPM | 9000 | FastCGI服务 |

## 权限设置

```bash
# Nginx运行用户
user nginx;

# PHP-FPM运行用户
user = nginx
group = nginx

# 目录权限
/opt/www/discuz/           # 755 nginx:nginx
/opt/www/discuz/data/      # 777 nginx:nginx (及其子目录)
/opt/www/discuz/uc_*/data/ # 777 nginx:nginx