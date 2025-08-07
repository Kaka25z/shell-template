# Nginx-Keepalived 监控解决方案

这是一个用于监控Nginx服务状态并自动控制Keepalived服务的解决方案。当Nginx服务停止时，自动停止Keepalived；当Nginx服务恢复时，自动启动Keepalived。

## 功能特点

- ✅ 每秒检查一次Nginx进程状态
- ✅ 自动控制Keepalived服务的启停
- ✅ 独立运行，不依赖Keepalived服务
- ✅ 支持日志记录和日志轮转
- ✅ 作为systemd服务运行，开机自启
- ✅ 资源占用低，稳定可靠

## 文件说明

```
.
├── nginx-keepalived-monitor.sh      # 主监控脚本（独立服务版本）
├── nginx-keepalived-monitor.service # systemd服务配置文件
├── check_nginx.sh                   # Keepalived健康检查脚本（旧版本）
├── keepalived.conf.example          # Keepalived配置示例
├── notify.sh                        # Keepalived状态通知脚本
├── install.sh                       # 自动安装脚本
└── README.md                        # 本说明文档
```

## 安装方法

### 方法一：使用自动安装脚本（推荐）

```bash
# 添加执行权限
chmod +x install.sh

# 以root权限运行安装脚本
sudo ./install.sh
```

### 方法二：手动安装

1. 复制监控脚本到系统目录：
```bash
sudo cp nginx-keepalived-monitor.sh /usr/local/bin/
sudo chmod +x /usr/local/bin/nginx-keepalived-monitor.sh
```

2. 安装systemd服务：
```bash
sudo cp nginx-keepalived-monitor.service /etc/systemd/system/
sudo systemctl daemon-reload
```

3. 启动服务：
```bash
sudo systemctl enable nginx-keepalived-monitor.service
sudo systemctl start nginx-keepalived-monitor.service
```

## 使用方法

### 服务管理

```bash
# 启动服务
sudo systemctl start nginx-keepalived-monitor

# 停止服务
sudo systemctl stop nginx-keepalived-monitor

# 重启服务
sudo systemctl restart nginx-keepalived-monitor

# 查看服务状态
sudo systemctl status nginx-keepalived-monitor

# 查看实时日志
sudo journalctl -u nginx-keepalived-monitor -f
```

### 日志查看

监控日志保存在：`/var/log/nginx-keepalived-monitor.log`

```bash
# 查看日志
tail -f /var/log/nginx-keepalived-monitor.log

# 查看最近100行日志
tail -n 100 /var/log/nginx-keepalived-monitor.log
```

## 配置说明

### 监控脚本配置

编辑 `/usr/local/bin/nginx-keepalived-monitor.sh`，可以修改以下参数：

```bash
CHECK_INTERVAL=1          # 检查间隔（秒）
NGINX_START_WAIT=3        # Nginx恢复后等待启动Keepalived的时间（秒）
LOG_FILE="/var/log/nginx-keepalived-monitor.log"  # 日志文件路径
```

### Keepalived配置（可选）

如果您还想使用Keepalived的健康检查功能，可以参考 `keepalived.conf.example` 文件配置。

## 工作原理

```mermaid
graph TD
    A[监控服务启动] --> B[每秒检查一次]
    B --> C{Nginx是否运行?}
    C -->|是| D{Keepalived是否运行?}
    C -->|否| E[停止Keepalived]
    D -->|否| F[启动Keepalived]
    D -->|是| G[保持现状]
    E --> B
    F --> B
    G --> B
```

## 故障排查

### 1. 服务无法启动

检查服务状态和日志：
```bash
sudo systemctl status nginx-keepalived-monitor
sudo journalctl -u nginx-keepalived-monitor -n 50
```

### 2. Nginx检测不准确

确认Nginx进程名称：
```bash
ps aux | grep nginx
```

如果进程名称不是标准的 "nginx: master process"，需要修改脚本中的检测逻辑。

### 3. Keepalived无法控制

检查Keepalived服务名称：
```bash
systemctl list-units | grep keepalived
```

确保脚本中的服务名称与实际一致。

## 注意事项

1. **权限要求**：监控脚本需要root权限运行，因为需要控制系统服务。

2. **系统要求**：需要systemd支持（CentOS 7+, Ubuntu 16.04+, Debian 8+）。

3. **资源占用**：脚本每秒检查一次，CPU和内存占用极低。

4. **日志管理**：已配置日志轮转，保留最近7天的日志。

## 卸载方法

```bash
# 停止并禁用服务
sudo systemctl stop nginx-keepalived-monitor
sudo systemctl disable nginx-keepalived-monitor

# 删除文件
sudo rm -f /usr/local/bin/nginx-keepalived-monitor.sh
sudo rm -f /etc/systemd/system/nginx-keepalived-monitor.service
sudo rm -f /etc/logrotate.d/nginx-keepalived-monitor
sudo rm -f /var/log/nginx-keepalived-monitor.log
sudo rm -f /var/run/nginx-keepalived-monitor.state

# 重新加载systemd
sudo systemctl daemon-reload
```

## 版本历史

- v2.0 (2025-01-18)
  - 实现独立监控服务，解决Keepalived停止后无法自动恢复的问题
  - 添加systemd服务支持
  - 添加自动安装脚本
  - 改进日志记录

- v1.0 (2025-01-18)
  - 初始版本，作为Keepalived健康检查脚本

## 许可证

MIT License

## 作者

Nginx-Keepalived监控项目

## 问题反馈

如有问题或建议，请提交Issue或Pull Request。