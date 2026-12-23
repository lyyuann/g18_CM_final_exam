#!/bin/bash
# ============================================================
# 一键环境搭建脚本 - Ubuntu 22.04 VM
# 用途：安装 Docker + minikube + kubectl，配置课程实验环境
# 用法：sudo bash setup.sh
# ============================================================
set -e

echo "=========================================="
echo " 云计算实验环境一键搭建"
echo " 目标：Ubuntu 22.04 / 2核4G+"
echo "=========================================="

# 1. 系统更新
echo "[1/7] 更新系统包..."
apt update -qq && apt upgrade -y -qq
apt install -y curl wget apt-transport-https ca-certificates gnupg lsb-release

# 2. 安装 Docker
echo "[2/7] 安装 Docker Engine..."
if ! command -v docker &>/dev/null; then
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
    apt update -qq
    apt install -y docker-ce docker-ce-cli containerd.io
    systemctl enable docker && systemctl start docker
    echo "OK - Docker installed: $(docker --version)"
else
    echo "SKIP - Docker already installed"
fi

# 3. 配置 Docker 镜像加速（国内环境）
echo "[3/7] 配置 Docker 镜像加速..."
mkdir -p /etc/docker
cat > /etc/docker/daemon.json << 'EOF'
{
  "registry-mirrors": [
    "https://mirror.ccs.tencentyun.com",
    "https://docker.mirrors.ustc.edu.cn"
  ],
  "exec-opt": ["native.cgroupdriver=systemd"]
}
EOF
systemctl daemon-reload && systemctl restart docker
echo "OK - Docker mirrors configured"

# 4. 安装 kubectl
echo "[4/7] 安装 kubectl..."
if ! command -v kubectl &>/dev/null; then
    curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
    chmod +x kubectl && mv kubectl /usr/local/bin/
    echo "OK - kubectl: $(kubectl version --client --short 2>/dev/null || kubectl version --client)"
else
    echo "SKIP - kubectl already installed"
fi

# 5. 安装 minikube
echo "[5/7] 安装 minikube..."
if ! command -v minikube &>/dev/null; then
    curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
    chmod +x minikube-linux-amd64 && mv minikube-linux-amd64 /usr/local/bin/minikube
    echo "OK - minikube: $(minikube version)"
else
    echo "SKIP - minikube already installed"
fi

# 6. 启动 minikube（使用 docker driver，资源适配 2核4G）
echo "[6/7] 启动 minikube 集群..."
if minikube status -f json 2>/dev/null | grep -q '"Running"'; then
    echo "SKIP - minikube already running"
else
    minikube start --driver=docker --cpus=2 --memory=4096 --disk-size=20g \
        --image-repository=registry.cn-hangzhou.aliyuncs.com/google_containers
    echo "OK - minikube cluster started"
fi

# 7. 启用必要插件
echo "[7/7] 启用 minikube 插件..."
minikube addons enable metrics-server
minikube addons enable ingress 2>/dev/null || true

# 验证
echo ""
echo "=========================================="
echo " 环境验证"
echo "=========================================="
echo "Docker:    $(docker --version)"
echo "kubectl:   $(kubectl version --client 2>&1 | head -1)"
echo "minikube:  $(minikube status -f '{{.ClusterStatus}}' 2>/dev/null || echo 'started')"
echo "Nodes:"
kubectl get nodes
echo ""
echo "=========================================="
echo " 环境搭建完成！"
echo " 下一步：bash deploy.sh"
echo "=========================================="
