#!/bin/bash

read -p "请输入下载文件目录的绝对路径: " download_dir

mkdir -p "$download_dir"

chmod -R 644 "$download_dir"

read -p "请输入下载服务器域名: " domain

cat >> /usr/local/nginx/conf.d/download_$domain.conf << EOF
server {
    listen 80;
    
    server_name $domain;
    root $download_dir;

    
    # 字符集
    charset utf-8;
    
    # 目录浏览
    location / {
        autoindex on;
        autoindex_exact_size off;
        autoindex_localtime on;
        autoindex_format html;
        
        # 文件下载优化
        sendfile on;
        tcp_nopush on;
        tcp_nodelay on;
        
        # 大文件下载超时设置
        client_max_body_size 0;
        client_body_timeout 120s;
        send_timeout 120s;
        
        # 支持断点续传
        add_header Accept-Ranges bytes;
    }
    
    # 下载文件MIME类型
    location ~* \.(zip|rar|7z|tar|gz|bz2|xz)$ {
        add_header Content-Disposition "attachment";
    }
    
    location ~* \.(exe|msi|dmg|pkg|deb|rpm)$ {
        add_header Content-Disposition "attachment";
    }
    
    location ~* \.(iso|img|bin)$ {
        add_header Content-Disposition "attachment";
    }
    
    # 安全配置
    location ~ /\. {
        deny all;
    }
    
    # 防止访问敏感文件
    location ~* \.(conf|ini|log|bak|old|tmp)$ {
        deny all;
    }
    
    # 错误页面
    error_page 404 /404.html;
    location = /404.html {
        return 404 'File not found';
        add_header Content-Type text/plain;
    }
}
EOF

nginx -t
nginx -s reload
