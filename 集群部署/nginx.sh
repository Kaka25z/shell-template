#!/bin/bash

NGINX_PREFIX="/usr/local/nginx"
NGINX_SBIN="/usr/sbin/nginx"
NGINX_USER="nginx"
NGINX_GROUP="nginx"

yum groupinstall "Development Tools" -y
yum install -y gcc gcc-c++ make pcre-devel zlib-devel openssl-devel wget tar

cd /tmp

wget "http://nginx.org/download/nginx-1.28.0.tar.gz"

groupadd nginx
useradd -r -g nginx -s /sbin/nologin -d /usr/local/nginx/cache -c "nginx user" nginx

tar -xf nginx-1.28.0.tar.gz
cd nginx-1.28.0

./configure \
        --prefix=$NGINX_PREFIX \
        --sbin-path=$NGINX_SBIN \
        --user=$NGINX_USER \
        --group=$NGINX_GROUP \
        --with-http_ssl_module \
        --with-http_v2_module \
        --with-http_realip_module \
        --with-http_geoip_module \
        --with-http_flv_module \
        --with-http_mp4_module \
        --with-http_gunzip_module  \
        --with-http_gzip_static_module \
        --with-http_stub_status_module \
        --with-stream \
        --with-pcre

make -j $(nproc)
make install

cat >> "/etc/systemd/system/nginx.service" << EOF
[Unit]
Description=nginx - high performance web server
Documentation=http://nginx.org/en/docs/
After=network-online.target remote-fs.target nss-lookup.target
Wants=network-online.target

[Service]
Type=forking
PIDFile=/usr/local/nginx/logs/nginx.pid
ExecStart=$NGINX_SBIN
ExecReload=/bin/kill -s HUP \$MAINPID
ExecStop=/bin/kill -s TERM \$MAINPID

[Install]
WantedBy=multi-user.target
EOF

cd ~

cat >> /usr/local/nginx/conf/nginx.conf << EOF
user nginx;
worker_processes auto;

worker_rlimit_nofile 204800;

events {
    use epoll;
    worker_connections 204800;
    multi_accept on;
    }

http {
    include mime.types;
    default_type application/octet-stream;
    server_names_hash_bucket_size 128;
    client_header_buffer_size 32k;
    large_client_header_buffers 4 32k;
    client_max_body_size 1024m;
    sendfile on;
    tcp_nopush on;
    keepalive_timeout 60;
    server_tokens off;
    tcp_nodelay on;
    
    fastcgi_connect_timeout 60;
    fastcgi_send_timeout 60;
    fastcgi_read_timeout 60;
    fastcgi_buffer_size 256k;
    fastcgi_buffers 8 128k;
    fastcgi_busy_buffers_size 256k;
    fastcgi_temp_file_write_size 256k;

    #Gzip Compression
    gzip on;
    gzip_buffers 16 8k;
    gzip_comp_level 6;
    gzip_http_version 1.1;
    gzip_min_length 256;
    gzip_proxied any;
    gzip_vary on;
    gzip_types
        text/xml application/xml application/atom+xml application/rss+xml application/xhtml+xml image/svg+xml
        text/javascript application/javascript application/x-javascript
        text/x-json application/json application/x-web-app-manifest+json
        text/css text/plain text/x-component
        font/opentype application/x-font-ttf application/vnd.ms-fontobject
        image/x-icon;
    gzip_disable "MSIE [1-6]\.(?!.*SV1)";

    #If you have a lot of static files to serve through Nginx then caching of the files' metadata (not the actual files' contents) can save some latency.
    open_file_cache max=1000 inactive=20s;
    open_file_cache_valid 30s;
    open_file_cache_min_uses 2;
    open_file_cache_errors on;

log_format weblog	'[\$time_local] "\$http_x_forwarded_for" "\$http_user_agent"'
			'--\$remote_addr \$remote_user'
                	'"\$request" \$status \$body_bytes_sent "\$http_referer" ';

    server {
    listen 80;
    server_name _;
    root /usr/local/nginx/html;
    index index.html index.htm index.php;
}

    include /usr/local/nginx/conf.d/*.conf;
}
EOF

systemctl daemon-reload
systemctl enable nginx --now

cd /tmp
rm -rf nginx-1.28.0 nginx-1.28.0.tar.gz