#!/bin/bash 

yum install -y gcc gcc-c++ make pcre-devel zlib-devel openssl-devel wget tar
yum groupinstall "Development Tools" -y

cd /tmp

wget https://www.lua.org/ftp/lua-5.4.6.tar.gz
tar -xf lua-5.4.6.tar.gz
cd lua-5.4.6

make linux -j $(nproc)
make install

lua -v

cd /tmp

wget http://www.haproxy.org/download/3.2/src/haproxy-3.2.3.tar.gz

tar -xf haproxy-3.2.3.tar.gz
cd haproxy-3.2.3

make TARGET=linux-glibc USE_OPENSSL=1 USE_PCRE=1 USE_ZLIB=1 USE_SYSTEMD=1 USE_LUA=1 -j $(nproc)
make install PREFIX=/usr/local/haproxy

ln /usr/local/haproxy/sbin/haproxy /usr/sbin/haproxy

groupadd haproxy
useradd -g haproxy -s /sbin/nologin haproxy

mkdir -p /etc/haproxy
mkdir -p /var/lib/haproxy

cat > /etc/haproxy/haproxy.cfg << EOF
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
    stats auth admin:q1w2e3r4y5

frontend http-in
    bind *:80
    default_backend web

backend web
    server web1 10.0.0.11:80 check
    server web2 10.0.0.12:80 check
EOF

cat >> /etc/systemd/system/haproxy.service << EOF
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

systemctl daemon-reload
systemctl enable haproxy --now

systemctl status haproxy

haproxy -v
