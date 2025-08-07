#!/bin/bash

read -p "请输入要配置的域名：" domain

mkdir -p /usr/local/html/$domain

cat > /usr/local/nginx/conf.d/vhost_$domain.conf << EOF
server {
    listen 80;
    
    server_name $domain;
    root {{WEB_ROOT}};
    index index.html index.htm index.php;
    
    # 主要位置配置
    location / {
        try_files $uri $uri/ =404;
    }
}
EOF

sed -i "s|{{WEB_ROOT}}|/usr/local/html/$domain|g" /usr/local/nginx/conf.d/vhost_$domain.conf

echo "<h1>Welcome to Nginx on domain $domain</h1>" >

nginx -t
nginx -s reload