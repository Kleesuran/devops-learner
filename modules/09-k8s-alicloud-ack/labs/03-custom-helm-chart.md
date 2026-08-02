# 实验 03：编写自定义 Helm Chart

> 预计用时：75 分钟

## 实验目标

- 从零创建一个完整的 Helm Chart
- 掌握 Go Template 语法在 Kubernetes 模板中的应用
- 使用 `values.yaml` 实现配置参数化
- 理解 Helm 的 Helper 模板、Notes 模板
- 使用 `helm lint` 和 `helm template` 验证 Chart 质量

---

## 前置条件

1. 本地已安装 Helm 3.x
2. 已有一个可部署的 Web 应用镜像（可使用 `nginx:alpine` 代替）
3. 有可用的 ACK 集群用于测试部署

---

## 详细步骤

### 步骤 1：创建 Chart 骨架

```bash
# 在工作目录下创建 Chart
mkdir -p ~/devops-learner-labs && cd ~/devops-learner-labs
helm create mywebapp

# 查看生成的目录结构
tree mywebapp/
# mywebapp/
# ├── Chart.yaml        # Chart 元信息
# ├── values.yaml       # 默认配置值
# ├── templates/        # K8s 资源模板
# │   ├── NOTES.txt     # 安装后提示信息
# │   ├── _helpers.tpl  # 辅助模板函数
# │   ├── deployment.yaml
# │   ├── service.yaml
# │   ├── hpa.yaml
# │   ├── ingress.yaml
# │   └── serviceaccount.yaml
# └── charts/           # 依赖的子 Chart（当前为空）
```

> `helm create` 生成的模板是通用模板，我们将在此基础上改写为自己的 Web 应用 Chart。

### 步骤 2：编辑 Chart.yaml

替换 `mywebapp/Chart.yaml` 的内容：

```yaml
apiVersion: v2
name: mywebapp
description: 一个用于演示的 Web 应用 Helm Chart
type: application
version: 0.1.0    # Chart 版本，每次发布递增
appVersion: "1.0.0"  # 应用的版本号
keywords:
  - webapp
  - nginx
maintainers:
  - name: devops-learner
```

### 步骤 3：编写 values.yaml

替换 `mywebapp/values.yaml` 的内容：

```yaml
# 全局配置
replicaCount: 2

image:
  repository: nginx
  tag: "1.25-alpine"
  pullPolicy: IfNotPresent

imagePullSecrets: []
nameOverride: ""
fullnameOverride: ""

# Pod 配置
podAnnotations: {}
podLabels: {}
podSecurityContext: {}

# Service 配置
service:
  type: ClusterIP
  port: 80
  targetPort: 80

# Ingress 配置
ingress:
  enabled: false
  className: "alb"
  annotations: {}
  hosts:
    - host: webapp.local
      paths:
        - path: /
          pathType: Prefix
  tls: []

# 资源限制
resources:
  requests:
    cpu: 100m
    memory: 128Mi
  limits:
    cpu: 250m
    memory: 256Mi

# ConfigMap 配置
config:
  # 应用名称
  appName: "MyWebApp"
  # 环境
  environment: "production"
  # 自定义配置
  settings:
    debug: "false"
    logLevel: "info"
    maxConnections: "100"

# 健康检查
livenessProbe:
  httpGet:
    path: /
    port: http
  initialDelaySeconds: 10
  periodSeconds: 10

readinessProbe:
  httpGet:
    path: /
    port: http
  initialDelaySeconds: 5
  periodSeconds: 5

# 自动扩缩容（默认关闭）
autoscaling:
  enabled: false
  minReplicas: 2
  maxReplicas: 10
  targetCPUUtilization: 80

# Node 选择器
nodeSelector: {}
tolerations: []
affinity: {}
```

### 步骤 4：编写 _helpers.tpl

替换 `mywebapp/templates/_helpers.tpl`：

```yaml
{{/*
生成应用名称（截断至 63 字符）
*/}}
{{- define "mywebapp.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
生成完整的资源名称前缀
格式: <release-name>-<chart-name>
*/}}
{{- define "mywebapp.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
生成 Chart 标签
*/}}
{{- define "mywebapp.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{ include "mywebapp.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
生成 Selector 标签
*/}}
{{- define "mywebapp.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mywebapp.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}
```

### 步骤 5：编写 Deployment 模板

创建 `mywebapp/templates/deployment.yaml`：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "mywebapp.fullname" . }}
  labels:
    {{- include "mywebapp.labels" . | nindent 4 }}
spec:
  {{- if not .Values.autoscaling.enabled }}
  replicas: {{ .Values.replicaCount }}
  {{- end }}
  selector:
    matchLabels:
      {{- include "mywebapp.selectorLabels" . | nindent 6 }}
  template:
    metadata:
      {{- with .Values.podAnnotations }}
      annotations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      labels:
        {{- include "mywebapp.selectorLabels" . | nindent 8 }}
        {{- with .Values.podLabels }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
    spec:
      {{- with .Values.imagePullSecrets }}
      imagePullSecrets:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      containers:
      - name: {{ .Chart.Name }}
        image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
        imagePullPolicy: {{ .Values.image.pullPolicy }}
        ports:
        - name: http
          containerPort: {{ .Values.service.targetPort }}
          protocol: TCP
        envFrom:
        - configMapRef:
            name: {{ include "mywebapp.fullname" . }}-config
        {{- with .Values.livenessProbe }}
        livenessProbe:
          {{- toYaml . | nindent 10 }}
        {{- end }}
        {{- with .Values.readinessProbe }}
        readinessProbe:
          {{- toYaml . | nindent 10 }}
        {{- end }}
        {{- with .Values.resources }}
        resources:
          {{- toYaml . | nindent 10 }}
        {{- end }}
        volumeMounts:
        - name: config-volume
          mountPath: /etc/nginx/conf.d
      volumes:
      - name: config-volume
        configMap:
          name: {{ include "mywebapp.fullname" . }}-nginx
      {{- with .Values.nodeSelector }}
      nodeSelector:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.affinity }}
      affinity:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.tolerations }}
      tolerations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
```

### 步骤 6：编写 Service 模板

创建 `mywebapp/templates/service.yaml`：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: {{ include "mywebapp.fullname" . }}
  labels:
    {{- include "mywebapp.labels" . | nindent 4 }}
spec:
  type: {{ .Values.service.type }}
  ports:
  - port: {{ .Values.service.port }}
    targetPort: {{ .Values.service.targetPort }}
    protocol: TCP
    name: http
  selector:
    {{- include "mywebapp.selectorLabels" . | nindent 4 }}
```

### 步骤 7：编写 Ingress 模板

创建 `mywebapp/templates/ingress.yaml`：

```yaml
{{- if .Values.ingress.enabled -}}
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: {{ include "mywebapp.fullname" . }}
  labels:
    {{- include "mywebapp.labels" . | nindent 4 }}
  {{- with .Values.ingress.annotations }}
  annotations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
spec:
  {{- if .Values.ingress.className }}
  ingressClassName: {{ .Values.ingress.className }}
  {{- end }}
  {{- if .Values.ingress.tls }}
  tls:
    {{- toYaml .Values.ingress.tls | nindent 4 }}
  {{- end }}
  rules:
  {{- range .Values.ingress.hosts }}
  - host: {{ .host | quote }}
    http:
      paths:
      {{- range .paths }}
      - path: {{ .path }}
        pathType: {{ .pathType }}
        backend:
          service:
            name: {{ include "mywebapp.fullname" $ }}
            port:
              number: {{ $.Values.service.port }}
      {{- end }}
  {{- end }}
{{- end }}
```

### 步骤 8：编写 ConfigMap 模板

创建 `mywebapp/templates/configmap.yaml`：

```yaml
# 应用环境变量 ConfigMap
apiVersion: v1
kind: ConfigMap
metadata:
  name: {{ include "mywebapp.fullname" . }}-config
  labels:
    {{- include "mywebapp.labels" . | nindent 4 }}
data:
  APP_NAME: {{ .Values.config.appName | quote }}
  ENVIRONMENT: {{ .Values.config.environment | quote }}
  {{- range $key, $value := .Values.config.settings }}
  {{ $key | upper }}: {{ $value | quote }}
  {{- end }}
---
# Nginx 配置 ConfigMap
apiVersion: v1
kind: ConfigMap
metadata:
  name: {{ include "mywebapp.fullname" . }}-nginx
  labels:
    {{- include "mywebapp.labels" . | nindent 4 }}
data:
  default.conf: |
    server {
      listen 80;
      server_name _;

      location / {
        root /usr/share/nginx/html;
        index index.html;
      }

      location /health {
        access_log off;
        return 200 'OK';
        add_header Content-Type text/plain;
      }

      location /info {
        return 200 'App: {{ .Values.config.appName }}\nEnv: {{ .Values.config.environment }}';
        add_header Content-Type text/plain;
      }
    }
```

### 步骤 9：编写 NOTES.txt

替换 `mywebapp/templates/NOTES.txt`：

```
🎉 {{ .Chart.Name }} 已成功部署！

Release 名称: {{ .Release.Name }}
Namespace:    {{ .Release.Namespace }}
Replicas:     {{ .Values.replicaCount }}
Image:        {{ .Values.image.repository }}:{{ .Values.image.tag }}

{{- if .Values.ingress.enabled }}

应用已通过 Ingress 暴露：
{{- range .Values.ingress.hosts }}
  http://{{ .host }}
{{- end }}

{{- else if contains "LoadBalancer" .Values.service.type }}

获取应用地址：
  export SERVICE_IP=$(kubectl get svc {{ include "mywebapp.fullname" . }} -n {{ .Release.Namespace }} -o jsonpath="{.status.loadBalancer.ingress[0].ip}")
  echo http://$SERVICE_IP:{{ .Values.service.port }}

{{- else }}

在本地访问应用：
  kubectl port-forward svc/{{ include "mywebapp.fullname" . }} {{ .Values.service.port }}:{{ .Values.service.port }} -n {{ .Release.Namespace }}
  echo http://localhost:{{ .Values.service.port }}

{{- end }}
```

### 步骤 10：验证 Chart

```bash
# Lint 检查
helm lint mywebapp/

# 渲染模板（不实际部署，用于检查生成的 YAML）
helm template test-release mywebapp/

# 渲染并指定自定义 values
helm template test-release mywebapp/ \
  --set ingress.enabled=true \
  --set ingress.hosts[0].host=webapp.example.com \
  --set replicaCount=3
```

### 步骤 11：部署到 ACK

```bash
# 创建测试 namespace
kubectl create namespace helm-lab

# 安装 Chart
helm install mywebapp ./mywebapp \
  --namespace helm-lab \
  --set ingress.enabled=true \
  --set ingress.hosts[0].host=webapp.example.com

# 查看部署状态
kubectl get all -n helm-lab

# 使用 port-forward 测试
kubectl port-forward svc/mywebapp-mywebapp 8080:80 -n helm-lab
# 浏览器访问 http://localhost:8080/info
```

### 步骤 12：打包 Chart

```bash
# 打包为 .tgz 文件
helm package mywebapp/
# 输出: mywebapp-0.1.0.tgz

# 查看包内容
tar -tzf mywebapp-0.1.0.tgz
```

---

## 验证方法

```bash
# 1. Lint 无错误
helm lint mywebapp/
# 期望: 0 error(s), 0 warning(s)

# 2. 模板渲染正确
helm template test mywebapp/ | grep "kind:" | sort | uniq
# 期望包含: ConfigMap, Deployment, Service

# 3. 部署成功
helm list -n helm-lab
# STATUS 应为 deployed

# 4. Pod 正常运行
kubectl get pods -n helm-lab
# 所有 Pod 为 Running

# 5. ConfigMap 内容正确
kubectl get configmap -n helm-lab
kubectl describe configmap mywebapp-mywebapp-config -n helm-lab
```

---

## 思考题

1. **`_helpers.tpl` 中的 `fullname` 模板为什么要截断至 63 字符？** 这与 Kubernetes 的什么限制有关？
2. **`toYaml` 和 `quote` 在模板中分别起什么作用？** 如果去掉 `quote` 会发生什么？
3. **如何在不修改 Chart 的情况下，让不同环境（dev/staging/prod）使用不同的 values？**
4. **ConfigMap 中 Nginx 配置使用了 Go Template 语法，这会导致什么问题？** 如果 `appName` 包含特殊字符怎么办？
5. **如何让这个 Chart 支持 Helm 依赖管理？** 举例说明什么场景需要子 Chart。

---

## 清理步骤

```bash
# 卸载 Release
helm uninstall mywebapp -n helm-lab

# 删除 Namespace
kubectl delete namespace helm-lab

# 删除打包文件
rm -f mywebapp-0.1.0.tgz

# 验证清理完成
kubectl get all -n helm-lab
```
