#!/bin/bash
yum groupinstall "Development Tools" -y

yum install ImageMagick-devel -y

yum install -y \
    libxml2-devel \
    sqlite-devel \
    openssl-devel \
    curl-devel \
    libpng-devel \
    libjpeg-devel \
    freetype-devel \
    oniguruma-devel \
    libicu-devel \
    bzip2-devel \
    libzip-devel \
    gcc-c++ \
    cyrus-sasl-devel \
    autoconf \
    freetype-devel \
    libmcrypt-devel \
    make \
    wget \
    unzip

#下载php7.4
cd /tmp

wget https://www.php.net/distributions/php-7.4.33.tar.gz
tar -zxvf php-7.4.33.tar.gz
cd php-7.4.33

./configure \
        --prefix=/usr/local/php \
        --with-config-file-path=/usr/local/php/etc \
        --with-config-file-scan-dir=/usr/local/php/etc/php.d \
        --disable-ipv6 \
        --enable-bcmath \
        --enable-calendar \
        --enable-exif \
        --enable-fpm \
        --with-fpm-user=www \
        --with-fpm-group=www \
        --enable-ftp \
        --enable-gd-jis-conv \
        --enable-gd-native-ttf \
        --enable-inline-optimization \
        --enable-mbregex \
        --enable-mbstring \
        --enable-mysqlnd \
        --enable-opcache \
        --enable-pcntl \
        --enable-shmop \
        --enable-soap \
        --enable-sockets \
        --enable-static \
        --enable-sysvsem \
        --enable-wddx \
        --enable-xml \
        --with-curl \
        --with-gd \
        --with-jpeg-dir \
        --with-freetype-dir \
        --with-xpm-dir \
        --with-png-dir \
        --with-gettext \
        --with-iconv \
        --with-libxml-dir \
        --with-mcrypt \
        --with-mhash \
        --with-mysqli \
        --with-pdo-mysql \
        --with-pear \
        --with-openssl \
        --with-xmlrpc \
        --with-zlib \
        --disable-debug \
        --disable-phpdbg

make -j $(nproc) && make install

cp /root/php.ini /usr/local/php/etc/php.ini
cp /root/php-fpm.conf /usr/local/php/etc/php-fpm.conf

cat > /etc/systemd/system/php-fpm.service << EOF
[Unit]
Description=PHP FastCGI Process Manager
After=syslog.target network.target

[Service]
Type=simple
PIDFile=/run/php-fpm.pid
ExecStart=/usr/local/php/sbin/php-fpm --nodaemonize --fpm-config /usr/local/php/etc/php-fpm.conf
ExecReload=/bin/kill -USR2 $MAINPID

[Install]
WantedBy=multi-user.target
EOF

useradd -r -s /sbin/nologin -M www
mkdir -p /home/wwwlogs

systemctl daemon-reload
systemctl enable php-fpm --now

echo 'export PATH=/usr/local/php/bin:/usr/local/php/sbin:$PATH' | tee /etc/profile.d/php.sh

source /etc/profile.d/php.sh

rm -rf /tmp/php-7.4.33.tar.gz

#安装redis插件

cd /tmp

wget https://pecl.php.net/get/redis-6.0.0.tgz

tar -zxvf redis-6.0.0.tgz
cd redis-6.0.0

/usr/local/php/bin/phpize

./configure --with-php-config=/usr/local/php/bin/php-config && make -j $(nproc) && make install
source /etc/profile.d/php.sh

echo extension=redis.so > /usr/local/php/etc/php.ini

systemctl restart php-fpm

rm -rf /tmp/redis-6.0.0.tgz
rm -rf /tmp/redis-6.0.0
rm -rf /tmp/php-7.4.33