#!/bin/bash
# setup-aliyun-cli.sh - 阿里云 CLI 自动安装与配置脚本
# 用法: bash scripts/setup-aliyun-cli.sh

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

check_command() {
    if command -v "$1" &>/dev/null; then
        info "$1 已安装: $(command -v "$1")"
        return 0
    fi
    return 1
}

install_aliyun_cli() {
    if check_command aliyun; then
        return
    fi

    info "正在安装阿里云 CLI..."

    local os
    os="$(uname -s)"
    local arch
    arch="$(uname -m)"

    case "$os" in
        Linux)
            case "$arch" in
                x86_64)
                    curl -LO https://aliyuncli.alicdn.com/aliyun-cli-linux-latest-amd64.tgz
                    tar -xzf aliyun-cli-linux-latest-amd64.tgz
                    sudo mv aliyun /usr/local/bin/
                    rm -f aliyun-cli-linux-latest-amd64.tgz
                    ;;
                aarch64)
                    curl -LO https://aliyuncli.alicdn.com/aliyun-cli-linux-latest-arm64.tgz
                    tar -xzf aliyun-cli-linux-latest-arm64.tgz
                    sudo mv aliyun /usr/local/bin/
                    rm -f aliyun-cli-linux-latest-arm64.tgz
                    ;;
                *)
                    error "不支持的架构: $arch"
                    ;;
            esac
            ;;
        Darwin)
            if check_command brew; then
                brew install aliyun-cli
            else
                error "请先安装 Homebrew: https://brew.sh"
            fi
            ;;
        *)
            error "不支持的操作系统: $os"
            ;;
    esac

    info "阿里云 CLI 安装完成"
}

install_kubectl() {
    if check_command kubectl; then
        return
    fi

    info "正在安装 kubectl..."

    local os
    os="$(uname -s)"
    local arch
    arch="$(uname -m)"

    case "$os" in
        Linux)
            local version
            version=$(curl -L -s https://dl.k8s.io/release/stable.txt)
            curl -LO "https://dl.k8s.io/release/${version}/bin/linux/${arch}/kubectl"
            sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
            rm -f kubectl
            ;;
        Darwin)
            if check_command brew; then
                brew install kubectl
            else
                error "请先安装 Homebrew: https://brew.sh"
            fi
            ;;
    esac

    info "kubectl 安装完成"
}

install_terraform() {
    if check_command terraform; then
        return
    fi

    info "正在安装 Terraform..."

    local os
    os="$(uname -s)"

    case "$os" in
        Linux)
            local arch
            arch="$(uname -m)"
            case "$arch" in
                x86_64) arch="amd64" ;;
                aarch64) arch="arm64" ;;
            esac
            curl -LO https://releases.hashicorp.com/terraform/1.9.0/terraform_1.9.0_linux_${arch}.zip
            if check_command unzip; then
                unzip "terraform_1.9.0_linux_${arch}.zip"
            else
                sudo apt-get install -y unzip 2>/dev/null || sudo yum install -y unzip 2>/dev/null
                unzip "terraform_1.9.0_linux_${arch}.zip"
            fi
            sudo mv terraform /usr/local/bin/
            rm -f "terraform_1.9.0_linux_${arch}.zip"
            ;;
        Darwin)
            if check_command brew; then
                brew install terraform
            else
                error "请先安装 Homebrew: https://brew.sh"
            fi
            ;;
    esac

    info "Terraform 安装完成"
}

configure_aliyun() {
    info "配置阿里云 CLI..."
    echo ""
    echo "请准备以下信息："
    echo "  1. AccessKey ID（从阿里云控制台 → RAM → 用户 → 创建 AccessKey）"
    echo "  2. AccessKey Secret"
    echo "  3. 默认 Region（推荐 cn-hangzhou）"
    echo ""
    warn "重要：请使用 RAM 用户的 AccessKey，不要用主账号的！"
    echo ""

    aliyun configure
}

main() {
    echo "========================================="
    echo "  DevOps Learner - 环境配置脚本"
    echo "========================================="
    echo ""

    install_aliyun_cli
    echo ""
    install_kubectl
    echo ""
    install_terraform
    echo ""

    echo "========================================="
    info "所有工具安装完成！"
    echo "========================================="
    echo ""

    read -rp "是否现在配置阿里云 CLI？(y/N) " answer
    if [[ "$answer" =~ ^[Yy]$ ]]; then
        configure_aliyun
    else
        echo ""
        info "稍后可以运行 'aliyun configure' 进行配置"
    fi

    echo ""
    info "验证安装："
    echo "  aliyun version"
    echo "  kubectl version --client"
    echo "  terraform version"
}

main "$@"
