#!/bin/bash
set -e

# System update
yum update -y

# Zabbix repo
rpm -Uvh https://repo.zabbix.com/zabbix/6.4/rhel/8/x86_64/zabbix-release-6.4-1.el8.noarch.rpm

# Packages
yum install -y \
  zabbix-server-mysql zabbix-web-mysql zabbix-apache-conf \
  zabbix-sql-scripts zabbix-selinux-policy zabbix-agent \
  mariadb-server

# MariaDB
systemctl enable --now mariadb

mysql <<EOF
CREATE DATABASE zabbix CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;
CREATE USER 'zabbix'@'localhost' IDENTIFIED BY 'StrongPassword123';
GRANT ALL PRIVILEGES ON zabbix.* TO 'zabbix'@'localhost';
FLUSH PRIVILEGES;
EOF

zcat /usr/share/doc/zabbix-sql-scripts/mysql/server.sql.gz | \
  mysql -uzabbix -p'StrongPassword123' zabbix

sed -i 's/# DBPassword=/DBPassword=StrongPassword123/' \
  /etc/zabbix/zabbix_server.conf

systemctl enable --now zabbix-server zabbix-agent httpd php-fpm
