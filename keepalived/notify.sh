#!/bin/bash
#
# Keepalived状态切换通知脚本
# 用于记录keepalived状态变化
#

STATE=$1
LOG_FILE="/var/log/keepalived_notify.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

case $STATE in
    master)
        echo "[$TIMESTAMP] Keepalived切换为MASTER状态" >> "$LOG_FILE"
        # 可以在这里添加其他操作，如发送邮件通知
        ;;
    backup)
        echo "[$TIMESTAMP] Keepalived切换为BACKUP状态" >> "$LOG_FILE"
        ;;
    fault)
        echo "[$TIMESTAMP] Keepalived进入FAULT状态" >> "$LOG_FILE"
        ;;
    *)
        echo "[$TIMESTAMP] Keepalived状态未知: $STATE" >> "$LOG_FILE"
        ;;
esac

exit 0