# 快速开始指南

## 🚀 三步完成部署

### 第一步：准备环境
```bash
# 确保您有 root 权限
sudo su -

# 进入脚本目录
cd /path/to/lnmp-discuz
```

### 第二步：运行安装
```bash
# 一键安装（推荐）
./install.sh -y

# 或者交互式安装
./install.sh
```

### 第三步：访问安装向导
```bash
# 获取服务器IP
ip addr show | grep inet

# 在浏览器中访问
http://您的服务器IP/install/
```

## 📋 安装前检查清单

- [ ] CentOS 7 系统
- [ ] Root 权限
- [ ] 至少 2GB 内存
- [ ] 10GB 可用磁盘空间
- [ ] 80端口未被占用
- [ ] 能访问互联网

## 💡 常见问题快速解决

### 1. 端口被占用
```bash
# 使用其他端口
./install.sh -p 8080
```

### 2. 跳过某个组件
```bash
# 只安装PHP和Discuz（已有Nginx）
./install.sh --skip-nginx
```

### 3. 查看安装进度
```bash
# 实时查看日志
tail -f /var/log/lnmp-discuz-install*.log
```

## 🔧 安装后必做

1. **删除安装目录**
   ```bash
   rm -rf /opt/www/discuz/install
   ```

2. **准备数据库信息**
   - 数据库主机
   - 数据库名称
   - 用户名和密码

3. **验证安装**
   ```bash
   ./scripts/verify_installation.sh
   ```

## 📞 需要帮助？

- 查看详细文档：[README.md](README.md)
- 查看安装日志：`/var/log/lnmp-discuz-install*.log`
- 检查服务状态：`/opt/lnmp/monitor/check_services.sh`

---
祝您使用愉快！🎉