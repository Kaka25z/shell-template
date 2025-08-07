#!/bin/bash

read -p "请输入要配置的端口号：" port
read -p "请输入网站根目录：(绝对路径)" web_root

cat >> /usr/local/nginx/conf.d/vhost_$port.conf << EOF
server {
    listen $port;
    
    server_name _;
    root $web_root;
    index index.html index.htm index.php;
    
    # 主要位置配置
    location / {
        try_files $uri $uri/ =404;
    }
}
EOF


mkdir -p $web_root
echo "<h1>Welcome to Nginx on port $port</h1>" > $web_root/index.html

nginx -t
nginx -s reload