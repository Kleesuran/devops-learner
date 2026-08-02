#!/bin/bash
# cleanup.sh - 清理阿里云学习资源
# 用法: bash scripts/cleanup.sh [--dry-run]
#
# 警告：此脚本会删除云资源，请确认后使用！

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

DRY_RUN=false
if [[ "${1:-}" == "--dry-run" ]]; then
    DRY_RUN=true
    echo -e "${YELLOW}[DRY RUN]${NC} 仅展示将被清理的资源，不实际删除"
    echo ""
fi

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
skip()  { echo -e "${YELLOW}[SKIP]${NC} $*"; }

delete_resource() {
    local description="$1"
    shift
    if $DRY_RUN; then
        echo -e "  ${YELLOW}[DRY RUN]${NC} 将删除: $description"
        echo "    命令: $*"
    else
        info "删除: $description"
        "$@" 2>/dev/null || skip "$description 删除失败或不存在"
    fi
}

check_aliyun_cli() {
    if ! command -v aliyun &>/dev/null; then
        echo -e "${RED}[ERROR]${NC} 阿里云 CLI 未安装，请先运行 setup-aliyun-cli.sh"
        exit 1
    fi

    if ! aliyun ecs DescribeRegions &>/dev/null; then
        echo -e "${RED}[ERROR]${NC} 阿里云 CLI 未配置或凭证无效，请运行 'aliyun configure'"
        exit 1
    fi
}

cleanup_ack_clusters() {
    info "检查 ACK 集群..."
    local clusters
    clusters=$(aliyun cs DescribeClustersV1 2>/dev/null | grep -o '"cluster_id":"[^"]*"' | cut -d'"' -f4 || true)

    if [[ -z "$clusters" ]]; then
        info "没有找到 ACK 集群"
        return
    fi

    for cluster_id in $clusters; do
        local name
        name=$(aliyun cs DescribeClusterDetail --ClusterId "$cluster_id" 2>/dev/null | grep -o '"name":"[^"]*"' | cut -d'"' -f4 || echo "unknown")
        delete_resource "ACK 集群 $name ($cluster_id)" \
            aliyun cs DeleteCluster --ClusterId "$cluster_id"
    done
}

cleanup_ecs_instances() {
    info "检查 ECS 实例..."
    local instances
    instances=$(aliyun ecs DescribeInstances --Status Running \
        --output cols=InstanceId,InstanceName rows=Instances.Instance[] 2>/dev/null || true)

    if [[ -z "$instances" ]] || echo "$instances" | grep -q "没有"; then
        info "没有找到运行中的 ECS 实例"
        return
    fi

    echo "$instances"
    echo ""
    read -rp "是否删除以上所有 ECS 实例？(y/N) " answer
    if [[ ! "$answer" =~ ^[Yy]$ ]]; then
        skip "ECS 实例清理"
        return
    fi

    local ids
    ids=$(aliyun ecs DescribeInstances --Status Running \
        --output cols=InstanceId rows=Instances.Instance[] 2>/dev/null | tail -n +2 | tr -d ' ' || true)

    for instance_id in $ids; do
        delete_resource "ECS 实例 $instance_id" \
            aliyun ecs DeleteInstance --InstanceId "$instance_id" --Force true
    done
}

cleanup_slb() {
    info "检查 SLB 实例..."
    local slbs
    slbs=$(aliyun slb DescribeLoadBalancers \
        --output cols=LoadBalancerId,LoadBalancerName rows=LoadBalancers.LoadBalancer[] 2>/dev/null || true)

    if [[ -z "$slbs" ]] || echo "$slbs" | grep -q "没有"; then
        info "没有找到 SLB 实例"
        return
    fi

    echo "$slbs"

    local ids
    ids=$(aliyun slb DescribeLoadBalancers \
        --output cols=LoadBalancerId rows=LoadBalancers.LoadBalancer[] 2>/dev/null | tail -n +2 | tr -d ' ' || true)

    for slb_id in $ids; do
        delete_resource "SLB 实例 $slb_id" \
            aliyun slb DeleteLoadBalancer --LoadBalancerId "$slb_id"
    done
}

cleanup_eip() {
    info "检查弹性公网 IP..."
    local eips
    eips=$(aliyun vpc DescribeEipAddresses \
        --output cols=AllocationId,IpAddress rows=EipAddresses.EipAddress[] 2>/dev/null || true)

    if [[ -z "$eips" ]] || echo "$eips" | grep -q "没有"; then
        info "没有找到 EIP 实例"
        return
    fi

    echo "$eips"

    local ids
    ids=$(aliyun vpc DescribeEipAddresses \
        --output cols=AllocationId rows=EipAddresses.EipAddress[] 2>/dev/null | tail -n +2 | tr -d ' ' || true)

    for eip_id in $ids; do
        delete_resource "EIP $eip_id" \
            aliyun vpc ReleaseEipAddress --AllocationId "$eip_id"
    done
}

cleanup_oss_buckets() {
    info "检查 OSS Bucket..."
    local buckets
    buckets=$(aliyun oss ls 2>/dev/null | grep "oss://" | awk '{print $NF}' || true)

    if [[ -z "$buckets" ]]; then
        info "没有找到 OSS Bucket"
        return
    fi

    echo "$buckets"
    echo ""
    warn "OSS Bucket 删除是不可逆操作，其中所有数据将丢失！"
    read -rp "是否删除以上所有 OSS Bucket？(y/N) " answer
    if [[ ! "$answer" =~ ^[Yy]$ ]]; then
        skip "OSS Bucket 清理"
        return
    fi

    for bucket in $buckets; do
        delete_resource "OSS Bucket $bucket" \
            aliyun oss rm "$bucket" --all-type -r -f
    done
}

cleanup_rds() {
    info "检查 RDS 实例..."
    local rds_instances
    rds_instances=$(aliyun rds DescribeDBInstances \
        --output cols=DBInstanceId,DBInstanceStatus rows=Items.DBInstance[] 2>/dev/null || true)

    if [[ -z "$rds_instances" ]] || echo "$rds_instances" | grep -q "没有"; then
        info "没有找到 RDS 实例"
        return
    fi

    echo "$rds_instances"

    local ids
    ids=$(aliyun rds DescribeDBInstances \
        --output cols=DBInstanceId rows=Items.DBInstance[] 2>/dev/null | tail -n +2 | tr -d ' ' || true)

    for rds_id in $ids; do
        delete_resource "RDS 实例 $rds_id" \
            aliyun rds DeleteDBInstance --DBInstanceId "$rds_id"
    done
}

main() {
    echo "========================================="
    echo "  DevOps Learner - 阿里云资源清理"
    echo "========================================="
    echo ""

    check_aliyun_cli

    echo -e "${RED}警告：此脚本将删除你的阿里云学习资源！${NC}"
    echo "删除操作不可逆，请确保已备份重要数据。"
    echo ""

    if ! $DRY_RUN; then
        read -rp "确认继续？(y/N) " answer
        if [[ ! "$answer" =~ ^[Yy]$ ]]; then
            info "已取消"
            exit 0
        fi
    fi

    echo ""
    cleanup_ack_clusters
    echo ""
    cleanup_ecs_instances
    echo ""
    cleanup_slb
    echo ""
    cleanup_eip
    echo ""
    cleanup_oss_buckets
    echo ""
    cleanup_rds
    echo ""

    echo "========================================="
    info "清理完成！"
    echo "========================================="
    echo ""
    info "提示："
    echo "  - 使用 --dry-run 参数预览将删除的资源"
    echo "  - 建议用 Terraform 管理资源，terraform destroy 一键清理"
    echo "  - 定期检查账单：https://usercenter2.aliyun.com/"
}

main "$@"
