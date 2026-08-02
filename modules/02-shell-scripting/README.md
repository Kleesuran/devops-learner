# Module 02: Shell 脚本与自动化

> 预计学习时间：5 天
>
> 本模块将你的 Shell 技能从"能敲命令"提升到"能写自动化脚本"。你将掌握 Bash 高级语法、awk/sed 文本处理、cron 定时任务、错误处理与调试，并在阿里云 ECS 上完成自动化脚本实战。

## 目录

- [1. Bash 高级语法](#1-bash-高级语法)
  - [1.1 变量与字符串处理](#11-变量与字符串处理)
  - [1.2 数组](#12-数组)
  - [1.3 函数](#13-函数)
  - [1.4 条件判断与流程控制](#14-条件判断与流程控制)
  - [1.5 正则表达式与模式匹配](#15-正则表达式与模式匹配)
  - [1.6 命令替换与进程替换](#16-命令替换与进程替换)
- [2. awk 文本处理](#2-awk-文本处理)
  - [2.1 awk 基本语法](#21-awk-基本语法)
  - [2.2 内置变量与函数](#22-内置变量与函数)
  - [2.3 条件与循环](#23-条件与循环)
  - [2.4 实战案例](#24-实战案例)
- [3. sed 文本处理](#3-sed-文本处理)
  - [3.1 sed 基本语法](#31-sed-基本语法)
  - [3.2 常用操作](#32-常用操作)
  - [3.3 实战案例](#33-实战案例)
- [4. cron 定时任务](#4-cron-定时任务)
  - [4.1 crontab 格式](#41-crontab-格式)
  - [4.2 使用示例](#42-使用示例)
  - [4.3 注意事项](#43-注意事项)
  - [4.4 systemd timer（替代方案）](#44-systemd-timer替代方案)
- [5. 错误处理与调试](#5-错误处理与调试)
  - [5.1 set -euo pipefail](#51-set--euo-pipefail)
  - [5.2 trap 错误捕获](#52-trap-错误捕获)
  - [5.3 调试技巧](#53-调试技巧)
  - [5.4 脚本模板](#54-脚本模板)
- [6. 阿里云集成](#6-阿里云集成)
  - [6.1 ECS User Data 初始化脚本](#61-ecs-user-data-初始化脚本)
  - [6.2 aliyun CLI 自动化](#62-aliyun-cli-自动化)
- [7. 动手实验](#7-动手实验)
  - [Lab 1: 系统信息收集脚本](#lab-1-系统信息收集脚本)
  - [Lab 2: 自动备份脚本上传 OSS](#lab-2-自动备份脚本上传-oss)
  - [Cloud-Lab: 使用 User Data 自动初始化 ECS](#cloud-lab-使用-user-data-自动初始化-ecs)
- [8. 本模块小结](#8-本模块小结)

---

## 1. Bash 高级语法

### 1.1 变量与字符串处理

```bash
# ===== 变量基础 =====
name="Alice"                    # 赋值（等号两边不能有空格！）
echo "$name"                    # 引用变量（双引号内展开）
echo '${name}'                  # 单引号内不展开
echo "$name's home is $HOME"   # 混合使用

# ===== 只读变量 =====
readonly PI=3.14159
# PI=3.14                       # 报错：read-only variable

# ===== 变量默认值 =====
echo "${name:-default}"         # 如果 name 未设置，返回 "default"（不修改 name）
echo "${name:=default}"         # 如果 name 未设置，设置 name="default" 并返回
echo "${name:+alternative}"     # 如果 name 已设置，返回 "alternative"
echo "${name:?error message}"   # 如果 name 未设置，输出错误并退出脚本

# ===== 字符串操作 =====
str="Hello, World!"

echo "${#str}"                  # 字符串长度：13
echo "${str:0:5}"               # 子串截取：Hello
echo "${str:7}"                 # 从位置 7 开始：World!
echo "${str,,}"                 # 转小写：hello, world!
echo "${str^^}"                 # 转大写：HELLO, WORLD!

# ===== 替换 =====
file="report_2025_01_06.txt"
echo "${file/2025/2026}"        # 替换第一个：report_2026_01_06.txt
echo "${file//_/ }"             # 替换所有：report 2025 01 06.txt
echo "${file%.txt}"             # 删除后缀：report_2025_01_06
echo "${file%%.*}"              # 删除最长后缀（贪婪）：report_2025_01_06
echo "${file#report_}"          # 删除前缀：2025_01_06.txt
echo "${file##*_}"              # 删除最长前缀（贪婪）：txt

# ===== 路径处理技巧 =====
filepath="/var/log/nginx/access.log"
echo "${filepath##*/}"          # 文件名：access.log
echo "${filepath%/*}"           # 目录名：/var/log/nginx
echo "${filepath%.log}"         # 去掉扩展名：/var/log/nginx/access

# ===== 变量展开引号的重要性 =====
filename="my file.txt"
touch $filename                 # 创建了两个文件：my 和 file.txt（错误！）
touch "$filename"               # 创建了一个文件：my file.txt（正确！）
```

### 1.2 数组

```bash
# ===== 索引数组 =====
fruits=("apple" "banana" "cherry" "date")

echo "${fruits[0]}"             # 第一个元素：apple
echo "${fruits[-1]}"            # 最后一个元素：date
echo "${fruits[@]}"             # 所有元素
echo "${#fruits[@]}"            # 数组长度：4
echo "${fruits[@]:1:2}"         # 切片：banana cherry

# 添加元素
fruits+=("elderberry")

# 遍历
for fruit in "${fruits[@]}"; do
    echo "Fruit: $fruit"
done

# 带索引遍历
for i in "${!fruits[@]}"; do
    echo "$i: ${fruits[$i]}"
done

# 删除元素
unset 'fruits[1]'               # 删除 banana（注意引号）

# ===== 关联数组（Bash 4.0+） =====
declare -A ports
ports[ssh]=22
ports[http]=80
ports[https]=443
ports[mysql]=3306

echo "${ports[http]}"           # 80
echo "${!ports[@]}"             # 所有键：ssh http https mysql
echo "${ports[@]}"              # 所有值

# 遍历关联数组
for service in "${!ports[@]}"; do
    echo "$service → ${ports[$service]}"
done
```

### 1.3 函数

```bash
# ===== 函数定义 =====
# 方式一
greet() {
    local name="$1"             # local 限制变量作用域
    echo "Hello, $name!"
}

# 方式二
function greet() {
    local name="$1"
    echo "Hello, $name!"
}

# 调用
greet "Alice"                   # Hello, Alice!

# ===== 参数与返回值 =====
calculate() {
    local a=$1
    local b=$2
    local op=$3

    case $op in
        add)  echo $((a + b)) ;;
        sub)  echo $((a - b)) ;;
        mul)  echo $((a * b)) ;;
        div)  echo $((a / b)) ;;
        *)    echo "Unknown operation" >&2; return 1 ;;
    esac
    # 函数通过 stdout 输出"返回值"，通过 exit code 表示成功/失败
    return 0
}

# 捕获返回值
result=$(calculate 10 3 add)
echo "10 + 3 = $result"         # 10 + 3 = 13

# 检查是否成功
if result=$(calculate 10 0 div); then
    echo "Result: $result"
else
    echo "Calculation failed"
fi

# ===== 特殊参数 =====
# $0 — 脚本名或函数名
# $1, $2, ... — 位置参数
# $# — 参数个数
# $@ — 所有参数（每个参数独立引用）
# $* — 所有参数（作为一个字符串）
# $? — 上一个命令的退出码

show_args() {
    echo "Function: $0"
    echo "Arg count: $#"
    echo "All args (quoted):"
    for arg in "$@"; do
        echo "  [$arg]"
    done
}

show_args "hello world" "foo" "bar"
# 输出：
# Function: show_args
# Arg count: 3
# All args (quoted):
#   [hello world]
#   [foo]
#   [bar]
```

### 1.4 条件判断与流程控制

```bash
# ===== 条件判断 =====

# 文件测试
[ -f "/etc/passwd" ]            # 文件存在且是普通文件
[ -d "/var/log" ]               # 目录存在
[ -e "/dev/null" ]              # 存在（任何类型）
[ -r "/etc/passwd" ]            # 可读
[ -w "/tmp" ]                   # 可写
[ -x "/usr/bin/ls" ]            # 可执行
[ -s "/var/log/messages" ]      # 文件非空
[ -L "/usr/bin/python" ]        # 是符号链接

# 字符串测试
[ -z "$str" ]                   # 字符串为空
[ -n "$str" ]                   # 字符串非空
[ "$str1" = "$str2" ]           # 相等（注意空格！）
[ "$str1" != "$str2" ]          # 不等
[[ "$str" == pattern* ]]        # 模式匹配（双括号支持）
[[ "$str" =~ ^[0-9]+$ ]]       # 正则匹配

# 数值测试
[ "$a" -eq "$b" ]               # 等于
[ "$a" -ne "$b" ]               # 不等于
[ "$a" -gt "$b" ]               # 大于
[ "$a" -lt "$b" ]               # 小于
[ "$a" -ge "$b" ]               # 大于等于
[ "$a" -le "$b" ]               # 小于等于

# ===== [[ ]] vs [ ] =====
# [[ ]] 是 Bash 关键字，更安全（不会做词分割和路径展开）
# 支持 && || 逻辑运算，支持正则匹配
# 推荐在 Bash 脚本中使用 [[ ]]

if [[ -f "$config" && -r "$config" ]]; then
    source "$config"
fi

# ===== if-elif-else =====
check_port() {
    local port=$1
    if ss -tlnp | grep -q ":${port} "; then
        echo "Port $port is in use"
        return 1
    elif [[ $port -lt 1024 ]]; then
        echo "Port $port is privileged (< 1024)"
    else
        echo "Port $port is available"
    fi
}

# ===== case 语句 =====
case "$1" in
    start|up)
        echo "Starting service..."
        ;;
    stop|down)
        echo "Stopping service..."
        ;;
    restart)
        echo "Restarting service..."
        ;;
    status)
        echo "Checking status..."
        ;;
    *)
        echo "Usage: $0 {start|stop|restart|status}"
        exit 1
        ;;
esac

# ===== 循环 =====
# for 循环
for i in {1..10}; do
    echo "Iteration $i"
done

# C 风格 for 循环
for ((i=0; i<10; i++)); do
    echo "i=$i"
done

# while 循环
while read -r line; do
    echo "Processing: $line"
done < input.txt

# 读取命令输出
while IFS= read -r line; do
    echo "$line"
done < <(find /var/log -name "*.log" -type f)

# until 循环（条件为 false 时执行）
count=0
until [[ $count -ge 5 ]]; do
    echo "Count: $count"
    ((count++))
done

# select 菜单（交互式）
echo "Select an action:"
select action in "start" "stop" "restart" "quit"; do
    case $action in
        start)  echo "Starting..." ;;
        stop)   echo "Stopping..." ;;
        restart) echo "Restarting..." ;;
        quit)   break ;;
        *)      echo "Invalid option" ;;
    esac
done
```

### 1.5 正则表达式与模式匹配

```bash
# ===== Bash 内置模式匹配（glob） =====
# *   — 匹配任意字符
# ?   — 匹配单个字符
# [abc] — 匹配字符集中的字符
# [!abc] — 不匹配字符集

# 文件名匹配
ls *.log                      # 所有 .log 文件
ls file?.txt                  # file1.txt, fileA.txt 等

# ===== Bash 正则表达式（[[ =~ ]]） =====
email="alice@example.com"
if [[ "$email" =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$ ]]; then
    echo "Valid email"
fi

# 提取匹配部分
url="https://api.example.com:8080/v1/users"
if [[ "$url" =~ ^(https?)://([^/:]+):?([0-9]*)(/.*) ]]; then
    echo "Protocol: ${BASH_REMATCH[1]}"    # https
    echo "Host: ${BASH_REMATCH[2]}"        # api.example.com
    echo "Port: ${BASH_REMATCH[3]}"        # 8080
    echo "Path: ${BASH_REMATCH[4]}"        # /v1/users
fi

# ===== grep 正则 =====
grep -E "^[0-9]{4}-[0-9]{2}-[0-9]{2}" log.txt    # 匹配日期格式
grep -P "\d{3}-\d{4}" phone.txt                    # Perl 正则（需要 -P）
grep -i "error" log.txt                            # 忽略大小写
grep -c "error" log.txt                            # 计数
grep -v "debug" log.txt                            # 反向匹配
grep -r "TODO" ./src/                              # 递归搜索
grep -n "error" log.txt                            # 显示行号

# ===== 常用正则模式 =====
# IP 地址
grep -E "([0-9]{1,3}\.){3}[0-9]{1,3}"

# 邮箱
grep -E "[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}"

# URL
grep -E "https?://[a-zA-Z0-9./?_@&=-]+"

# 日期 YYYY-MM-DD
grep -E "[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])"
```

### 1.6 命令替换与进程替换

```bash
# ===== 命令替换 =====
# 推荐用 $() 而非反引号 ``（可读性更好，支持嵌套）
today=$(date +%Y-%m-%d)
echo "Today is $today"

# 嵌套
echo "Yesterday was $(date -d "$(date +%Y-%m-%d) - 1 day" +%Y-%m-%d)"

# 数组赋值
files=($(find /var/log -name "*.log" -type f))
echo "Found ${#files[@]} log files"

# ===== 进程替换 =====
# <() — 将命令输出作为文件（只读）
# >() — 将输入传递给命令（写入）

# 比较两个命令的输出
diff <(sort file1.txt) <(sort file2.txt)

# 从进程替换读取
while read -r line; do
    echo "Processing: $line"
done < <(ps aux | grep nginx)

# tee 到进程替换
echo "data" | tee >(grep "data" > /tmp/match.txt) >(wc -l > /tmp/count.txt)
```

---

## 2. awk 文本处理

### 2.1 awk 基本语法

`awk` 是强大的文本分析工具，按行处理输入，将每行按分隔符拆分为字段。

```bash
# 基本语法：awk 'pattern { action }' file

# 打印所有行
awk '{ print }' /etc/passwd
awk '{ print $0 }' /etc/passwd        # $0 是整行

# 打印特定字段
awk -F: '{ print $1, $3 }' /etc/passwd    # 用户名和 UID
# -F: 指定分隔符为冒号

# 带标题
awk -F: 'BEGIN { print "USER\tUID" } { print $1 "\t" $3 }' /etc/passwd

# 打印最后一行
awk 'END { print }' /etc/passwd

# 打印行号
awk '{ print NR, $0 }' /etc/passwd        # NR 是行号

# 打印特定行
awk 'NR==5' /etc/passwd                   # 第 5 行
awk 'NR>=10 && NR<=20' /etc/passwd        # 第 10-20 行
```

### 2.2 内置变量与函数

```bash
# ===== 内置变量 =====
# $0          — 整行
# $1, $2, ... — 第 1, 2, ... 个字段
# NF          — 当前行的字段数（Number of Fields）
# NR          — 当前行号（Number of Records，全局）
# FNR         — 当前文件的行号（多文件时每个文件重新计数）
# FS          — 输入字段分隔符（默认空格）
# OFS         — 输出字段分隔符（默认空格）
# RS          — 输入记录分隔符（默认换行）
# ORS         — 输出记录分隔符（默认换行）
# FILENAME    — 当前处理的文件名

# ===== 常用函数 =====
# length(str)        — 字符串长度
# substr(str, start, len) — 子串
# index(str, sub)    — 子串位置
# split(str, arr, sep) — 拆分为数组
# sub(regex, replace, str) — 替换第一个匹配
# gsub(regex, replace, str) — 替换所有匹配
# tolower(str)       — 转小写
# toupper(str)       — 转大写
# sprintf(fmt, ...)  — 格式化字符串
# system(cmd)        — 执行系统命令

# ===== 示例 =====
# 打印每行的字段数
awk '{ print NF, $0 }' file.txt

# 打印最长行
awk '{ if (length($0) > max) { max = length($0); line = $0 } } END { print line }' file.txt

# 统计文件总行数、单词数、字符数（类似 wc）
awk '
{
    lines++
    words += NF
    chars += length($0) + 1
}
END {
    print lines, words, chars
}' file.txt

# 格式化输出
awk -F: '{ printf "%-20s UID=%-6s HOME=%s\n", $1, $3, $6 }' /etc/passwd
```

### 2.3 条件与循环

```bash
# ===== 条件过滤 =====
# UID >= 1000 的用户
awk -F: '$3 >= 1000 { print $1, $3 }' /etc/passwd

# 非空行
awk 'NF > 0' file.txt

# 非注释行
awk '!/^#/' /etc/ssh/sshd_config

# 多条件
awk -F: '$3 >= 1000 && $7 ~ /bash/ { print $1 }' /etc/passwd

# ===== 范围模式 =====
# 打印从 START 到 END 之间的行
awk '/BEGIN/,/END/' file.txt

# 打印第 5 到第 10 行
awk 'NR>=5 && NR<=10' file.txt

# ===== if-else =====
awk '{
    if ($5 > 90) {
        grade = "A"
    } else if ($5 > 80) {
        grade = "B"
    } else if ($5 > 70) {
        grade = "C"
    } else {
        grade = "D"
    }
    print $1, grade
}' scores.txt

# ===== 循环 =====
# 遍历每行中的每个字段
awk '{
    for (i = 1; i <= NF; i++) {
        printf "Field %d: %s\n", i, $i
    }
    print "---"
}' file.txt

# ===== 关联数组（统计） =====
# 统计每个 IP 的访问次数
awk '{ count[$1]++ } END { for (ip in count) print count[ip], ip }' access.log | sort -rn

# 统计每种 HTTP 状态码的数量
awk '{ count[$9]++ } END { for (code in count) print code, count[code] }' access.log | sort

# 统计每个用户的进程数
ps aux | awk 'NR>1 { count[$1]++ } END { for (user in count) print count[user], user }' | sort -rn
```

### 2.4 实战案例

```bash
# ===== 案例 1: 分析 Nginx 访问日志 =====
# 日志格式：IP - - [时间] "方法 URL 协议" 状态码 大小 "Referer" "UA"

# 统计访问量 Top 10 IP
awk '{ print $1 }' access.log | sort | uniq -c | sort -rn | head -10

# 统计每小时请求量
awk '{ print substr($4, 14, 2) }' access.log | sort | uniq -c

# 找出 4xx 和 5xx 错误
awk '$9 >= 400 { print $1, $7, $9 }' access.log

# 统计 URL 访问量 Top 10
awk '{ print $7 }' access.log | sort | uniq -c | sort -rn | head -10

# ===== 案例 2: 分析 /etc/passwd =====
# 统计各种 Shell 的用户数
awk -F: '{ shells[$7]++ } END { for (s in shells) print shells[s], s }' /etc/passwd | sort -rn

# 列出所有 UID >= 1000 的用户
awk -F: '$3 >= 1000 && $1 != "nobody" { printf "%-15s UID=%-6s HOME=%s\n", $1, $3, $6 }' /etc/passwd

# ===== 案例 3: CSV 处理 =====
# 假设 data.csv:
# name,age,city,salary
# Alice,28,Hangzhou,15000
# Bob,32,Beijing,20000
# Charlie,25,Shanghai,12000

# 计算平均薪资
awk -F, 'NR>1 { sum += $4; count++ } END { print "Average:", sum/count }' data.csv

# 按城市分组统计
awk -F, 'NR>1 { city[$3] += $4; count[$3]++ }
    END { for (c in city) printf "%-15s total=%d avg=%d\n", c, city[c], city[c]/count[c] }' data.csv

# ===== 案例 4: 多文件处理 =====
# 比较两个文件的差异字段
awk -F: '
    NR==FNR { users[$1]=$3; next }
    { if ($1 in users && users[$1] != $3) print $1, "UID changed:", users[$1], "->", $3 }
' passwd_backup /etc/passwd
```

---

## 3. sed 文本处理

### 3.1 sed 基本语法

`sed`（Stream Editor）是流编辑器，对输入流进行文本转换。

```bash
# 基本语法：sed 'command' file
# sed 默认不修改原文件（除非 -i）

# 打印（print）
sed -n '5p' file.txt              # 打印第 5 行
sed -n '5,10p' file.txt           # 打印第 5-10 行
sed -n '/error/p' file.txt        # 打印包含 error 的行（类似 grep）

# 删除（delete）
sed '5d' file.txt                 # 删除第 5 行
sed '5,10d' file.txt              # 删除第 5-10 行
sed '/^$/d' file.txt              # 删除空行
sed '/^#/d' file.txt              # 删除注释行
sed '/^$/d;/^#/d' file.txt        # 删除空行和注释行

# 替换（substitute）
sed 's/old/new/' file.txt         # 替换每行第一个匹配
sed 's/old/new/g' file.txt        # 替换所有匹配（g = global）
sed 's/old/new/2' file.txt        # 替换每行第二个匹配
sed 's/old/new/gI' file.txt       # 忽略大小写（I = ignore case）
sed 's#/old/path#/new/path#g'     # 使用不同分隔符（避免转义 /）
```

### 3.2 常用操作

```bash
# ===== 替换中的反向引用 =====
# \1, \2, ... 引用括号匹配的内容
echo "2025-01-06" | sed 's/\([0-9]\{4\}\)-\([0-9]\{2\}\)-\([0-9]\{2\}\)/\1\/\2\/\3/'
# 输出：2025/01/06

# 使用 -E（扩展正则，推荐）
echo "2025-01-06" | sed -E 's/([0-9]{4})-([0-9]{2})-([0-9]{2})/\1\/\2\/\3/'

# 交换两列
echo "Alice 25" | sed -E 's/(.+) (.+)/\2 \1/'
# 输出：25 Alice

# ===== 插入和追加 =====
sed '3i\New line before line 3' file.txt    # 在第 3 行前插入
sed '3a\New line after line 3' file.txt     # 在第 3 行后追加
sed '/pattern/i\New line before match' file.txt
sed '/pattern/a\New line after match' file.txt

# ===== 修改整行 =====
sed '3c\This replaces line 3' file.txt      # 替换第 3 行
sed '/pattern/c\This replaces the match' file.txt

# ===== 多行操作 =====
# 合并连续行
sed -E ':a; N; $!ba; s/\n/ /g' file.txt     # 将所有行合并为一行

# 删除空行的前后空行
sed '/./,/^$/!d' file.txt

# ===== 地址范围 =====
sed '1,5s/old/new/g' file.txt               # 只在第 1-5 行替换
sed '10,$s/old/new/g' file.txt              # 第 10 行到末尾
sed '/start/,/end/d' file.txt               # 删除 start 到 end 之间的行

# ===== 原地修改（-i） =====
sed -i 's/old/new/g' file.txt               # 直接修改文件
sed -i.bak 's/old/new/g' file.txt           # 修改并备份为 file.txt.bak

# 批量修改多个文件
sed -i 's/old_domain/new_domain/g' *.conf
```

### 3.3 实战案例

```bash
# ===== 案例 1: 修改配置文件 =====
# 修改 Nginx 端口
sed -i 's/listen\s\+80/listen 8080/' /etc/nginx/nginx.conf

# 修改 SSH 端口
sed -i 's/^#*Port.*/Port 2222/' /etc/ssh/sshd_config

# 启用某项配置（去掉注释）
sed -i 's/^#\s*\(PasswordAuthentication\)/\1/' /etc/ssh/sshd_config

# ===== 案例 2: 日志脱敏 =====
# 将手机号中间 4 位替换为 *
sed -E 's/(1[3-9][0-9])[0-9]{4}([0-9]{4})/\1****\2/g' data.txt

# 将邮箱用户名部分替换
sed -E 's/([a-zA-Z0-9._%+-]+)@/\1_DESENSITIZED@/g' data.txt

# ===== 案例 3: 格式化输出 =====
# 给每行加行号
sed '=' file.txt | sed 'N; s/\n/\t/'
# 或
nl file.txt

# 在每行前加时间戳
sed "s/^/$(date '+%Y-%m-%d %H:%M:%S') /" file.txt

# ===== 案例 4: 提取特定内容 =====
# 提取 HTML 中的文本（简单版）
sed 's/<[^>]*>//g' page.html

# 提取引号中的内容
echo 'name="Alice"' | sed -E 's/.*="([^"]+)".*/\1/'
# 输出：Alice

# ===== 案例 5: 批量重命名 =====
# 将所有 .txt 文件名中的空格替换为下划线
for f in *.txt; do
    newname=$(echo "$f" | sed 's/ /_/g')
    [[ "$f" != "$newname" ]] && mv "$f" "$newname"
done
```

---

## 4. cron 定时任务

### 4.1 crontab 格式

```bash
# 查看当前用户的 crontab
crontab -l

# 编辑 crontab
crontab -e

# 删除 crontab
crontab -r

# 查看其他用户的 crontab（需要 root）
crontab -l -u alice

# crontab 格式：
# 分  时  日  月  星期  命令
# 0-59 0-23 1-31 1-12 0-7(0和7都是周日)

# 特殊字符：
# *    — 任意值（每个）
# ,    — 多个值（列表）
# -    — 范围
# /    — 步长

# 示例：
# 0 2 * * *         — 每天凌晨 2:00
# */5 * * * *       — 每 5 分钟
# 0 9-17 * * 1-5    — 工作日 9:00-17:00 每小时
# 0 0 1 * *         — 每月 1 号 0:00
# 0 */2 * * *       — 每 2 小时
# 30 4 * * 0        — 每周日 4:30
```

### 4.2 使用示例

```bash
# ===== 常见定时任务 =====

# 每天凌晨 3 点备份数据库
0 3 * * * /opt/scripts/backup-db.sh >> /var/log/backup.log 2>&1

# 每 5 分钟检查服务状态
*/5 * * * * /opt/scripts/check-service.sh

# 每小时清理临时文件
0 * * * * find /tmp -type f -mtime +1 -delete

# 每周一 8:00 发送周报
0 8 * * 1 /opt/scripts/weekly-report.sh

# 每月 1 号清理旧日志
0 0 1 * * find /var/log -name "*.gz" -mtime +30 -delete

# ===== 实际脚本示例 =====
# /opt/scripts/backup-db.sh
#!/bin/bash
set -euo pipefail

BACKUP_DIR="/backup/mysql"
DATE=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=7

mkdir -p "$BACKUP_DIR"

# 备份
mysqldump -u root -p"${DB_PASSWORD}" --all-databases | gzip > "${BACKUP_DIR}/full_${DATE}.sql.gz"

# 清理旧备份
find "$BACKUP_DIR" -name "full_*.sql.gz" -mtime +${RETENTION_DAYS} -delete

echo "[$(date)] Backup completed: full_${DATE}.sql.gz"
```

### 4.3 注意事项

```bash
# ===== cron 环境变量 =====
# cron 执行时的环境非常精简！
# - PATH 只有 /usr/bin:/bin
# - 没有 ~/.bashrc 中的环境变量
# - 工作目录是用户的家目录

# 解决方案：
# 1. 使用绝对路径
0 3 * * * /usr/local/bin/python3 /opt/scripts/app.py

# 2. 在 crontab 开头设置环境变量
PATH=/usr/local/bin:/usr/bin:/bin
SHELL=/bin/bash
MAILTO=alice@example.com

# 3. 在脚本中 source 环境
0 3 * * * source /etc/profile && /opt/scripts/app.py

# ===== 输出处理 =====
# cron 任务的 stdout 和 stderr 默认会发邮件给用户
# 通常重定向到日志文件
0 3 * * * /opt/scripts/backup.sh >> /var/log/backup.log 2>&1

# 或者丢弃输出
0 3 * * * /opt/scripts/backup.sh > /dev/null 2>&1

# ===== 防止重复执行 =====
# 使用 flock 防止并发执行
0 3 * * * flock -n /tmp/backup.lock /opt/scripts/backup.sh

# 或者在脚本中检查
if ! mkdir /tmp/backup.lock 2>/dev/null; then
    echo "Backup already running" >&2
    exit 1
fi
trap 'rmdir /tmp/backup.lock' EXIT
```

### 4.4 systemd timer（替代方案）

systemd timer 比 cron 更强大（支持随机延迟、日志集成、依赖管理）：

```bash
# ===== 创建 timer =====
# 1. 创建 service
cat > /etc/systemd/system/backup.service << 'EOF'
[Unit]
Description=Database Backup

[Service]
Type=oneshot
ExecStart=/opt/scripts/backup-db.sh
User=root
EOF

# 2. 创建 timer
cat > /etc/systemd/system/backup.timer << 'EOF'
[Unit]
Description=Run backup daily

[Timer]
OnCalendar=*-*-* 03:00:00     # 每天 3:00
RandomizedDelaySec=30min       # 随机延迟（避免所有服务器同时执行）
Persistent=true                # 错过的任务在启动后补执行

[Install]
WantedBy=timers.target
EOF

# 3. 启用
systemctl enable --now backup.timer

# 4. 查看
systemctl list-timers --all
```

---

## 5. 错误处理与调试

### 5.1 set -euo pipefail

这是编写健壮 Shell 脚本的第一法则：

```bash
#!/bin/bash
set -euo pipefail

# -e (errexit)：命令失败时立即退出脚本
# -u (nounset)：使用未定义变量时报错（而非静默使用空字符串）
# -o pipefail：管道中任一命令失败则整个管道返回非零退出码

# ===== -e 的效果 =====
false
echo "This won't print"         # 因为 false 失败，脚本已退出

# 例外：以下情况 -e 不会退出
false || true                   # 在条件中
if false; then ... fi           # 在 if 条件中
! false                         # 用 ! 取反

# ===== -u 的效果 =====
echo "$undefined_var"           # 报错：unbound variable
echo "${undefined_var:-}"       # 安全方式：使用默认空值

# ===== pipefail 的效果 =====
false | true                    # 没有 pipefail：退出码 0
                                # 有 pipefail：退出码 1（false 的退出码）

# 检查管道状态
set -o pipefail
false | true | echo "done"
echo $?                         # 1（因为 false 失败了）
```

### 5.2 trap 错误捕获

```bash
#!/bin/bash
set -euo pipefail

# ===== trap 捕获信号和退出 =====

# 清理临时文件
TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT    # 脚本退出时执行（无论正常还是异常）

# 更完整的清理
cleanup() {
    local exit_code=$?
    echo "Script exiting with code: $exit_code"
    rm -rf "$TMPDIR"
    # 可以发送通知、记录日志等
    return $exit_code
}
trap cleanup EXIT

# ===== 错误处理 =====
error_handler() {
    local line_no=$1
    local error_code=$2
    echo "Error on line $line_no, exit code: $error_code" >&2
    # 发送告警
    # curl -X POST "$WEBHOOK_URL" -d "Script failed at line $line_no"
}
trap 'error_handler ${LINENO} $?' ERR

# ===== 详细调试 trap =====
# 执行每条命令前打印
trap 'echo "[$(date)] Executing: $BASH_COMMAND" >> /tmp/debug.log' DEBUG

# ===== trap 常见用法 =====
# SIGINT (Ctrl+C)
trap 'echo "Interrupted!"; exit 130' INT

# SIGTERM
trap 'echo "Terminated!"; cleanup; exit 143' TERM

# 忽略 SIGHUP（脚本不因终端关闭而退出）
trap '' HUP
```

### 5.3 调试技巧

```bash
# ===== 方法 1: bash -x =====
bash -x script.sh               # 执行并打印每条命令（展开变量后）
bash -x script.sh 2>&1 | head   # 只看前几行

# 在脚本内部开启
set -x                          # 开启调试输出
# ... 需要调试的代码 ...
set +x                          # 关闭调试输出

# 只调试特定函数
debug_function() {
    set -x
    # ... 函数体 ...
    set +x
}

# ===== 方法 2: bash -n（语法检查） =====
bash -n script.sh               # 检查语法，不执行

# ===== 方法 3: bash -v（打印原始命令） =====
bash -v script.sh               # 打印每条命令（未展开变量）

# ===== 方法 4: 自定义日志函数 =====
log() {
    local level=$1
    shift
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$level] $*" >&2
}

log INFO "Starting backup"
log WARN "Disk usage above 80%"
log ERROR "Backup failed"

# ===== 方法 5: 断言函数 =====
assert() {
    if ! eval "$1"; then
        echo "ASSERTION FAILED: $1" >&2
        echo "  at line ${BASH_LINENO[0]} in ${FUNCNAME[1]:-main}" >&2
        exit 1
    fi
}

assert "[ -f /etc/passwd ]"
assert "[ \$(id -u) -eq 0 ]"
```

### 5.4 脚本模板

```bash
#!/bin/bash
#================================================================
# 脚本名称: template.sh
# 描述: 脚本功能描述
# 作者: Your Name
# 创建日期: 2025-01-06
# 版本: 1.0
#================================================================

set -euo pipefail

# ===== 常量 =====
readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly LOG_FILE="/var/log/${SCRIPT_NAME%.sh}.log"
readonly LOCK_FILE="/tmp/${SCRIPT_NAME%.sh}.lock"

# ===== 默认配置 =====
CONFIG_FILE="${SCRIPT_DIR}/config.conf"
DRY_RUN=false
VERBOSE=false

# ===== 日志函数 =====
log() {
    local level=$1; shift
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $*" | tee -a "$LOG_FILE" >&2
}
log_info()  { log INFO "$@"; }
log_warn()  { log WARN "$@"; }
log_error() { log ERROR "$@"; }

# ===== 清理函数 =====
cleanup() {
    local exit_code=$?
    rm -f "$LOCK_FILE"
    log_info "Script exited with code: $exit_code"
    exit $exit_code
}
trap cleanup EXIT INT TERM

# ===== 帮助信息 =====
usage() {
    cat << EOF
Usage: $SCRIPT_NAME [OPTIONS]

Options:
    -c, --config FILE    配置文件路径 (默认: $CONFIG_FILE)
    -n, --dry-run        模拟运行，不实际操作
    -v, --verbose        详细输出
    -h, --help           显示帮助

Examples:
    $SCRIPT_NAME --config /etc/myapp/config.yml
    $SCRIPT_NAME --dry-run --verbose
EOF
}

# ===== 参数解析 =====
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -c|--config)  CONFIG_FILE="$2"; shift 2 ;;
            -n|--dry-run) DRY_RUN=true; shift ;;
            -v|--verbose) VERBOSE=true; shift ;;
            -h|--help)    usage; exit 0 ;;
            *)            log_error "Unknown option: $1"; usage; exit 1 ;;
        esac
    done
}

# ===== 前置检查 =====
preflight_check() {
    # 检查是否 root
    if [[ $(id -u) -ne 0 ]]; then
        log_error "This script must be run as root"
        exit 1
    fi

    # 检查依赖
    for cmd in curl jq tar; do
        if ! command -v "$cmd" &>/dev/null; then
            log_error "Required command not found: $cmd"
            exit 1
        fi
    done

    # 防止重复运行
    if [[ -f "$LOCK_FILE" ]]; then
        log_error "Script is already running (lock file: $LOCK_FILE)"
        exit 1
    fi
    echo $$ > "$LOCK_FILE"
}

# ===== 主逻辑 =====
main() {
    parse_args "$@"
    log_info "Starting $SCRIPT_NAME"
    $VERBOSE && log_info "Config: $CONFIG_FILE, Dry run: $DRY_RUN"

    preflight_check

    # ===== 在这里写你的主逻辑 =====
    log_info "Doing something useful..."

    log_info "Completed successfully"
}

main "$@"
```

---

## 6. 阿里云集成

### 6.1 ECS User Data 初始化脚本

User Data 是创建 ECS 时传入的初始化脚本，实例首次启动时自动执行。

```bash
#!/bin/bash
# User Data 脚本 — ECS 首次启动时自动执行
# 注意：必须以 #!/bin/bash 开头

set -euo pipefail

# 日志输出到 /var/log/user-data.log
exec > >(tee /var/log/user-data.log) 2>&1
echo "=== User Data script started at $(date) ==="

# ===== 系统更新 =====
yum update -y

# ===== 安装基础工具 =====
yum install -y \
    vim wget curl git \
    htop iotop iftop \
    jq unzip \
    python3 python3-pip

# ===== 配置时区 =====
timedatectl set-timezone Asia/Shanghai

# ===== 配置 Swap =====
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile swap swap defaults 0 0' >> /etc/fstab

# ===== 安装 Docker =====
yum install -y docker
systemctl enable --now docker

# ===== 安装 Nginx =====
yum install -y nginx
cat > /usr/share/nginx/html/index.html << 'EOF'
<!DOCTYPE html>
<html>
<head><title>DevOps Learner</title></head>
<body>
<h1>Hello from ECS User Data!</h1>
<p>Instance initialized at: TIMESTAMP</p>
</body>
</html>
EOF
sed -i "s/TIMESTAMP/$(date '+%Y-%m-%d %H:%M:%S')/" /usr/share/nginx/html/index.html
systemctl enable --now nginx

# ===== 安装阿里云 CLI =====
pip3 install aliyun-cli-python || true

# ===== 配置 logrotate =====
cat > /etc/logrotate.d/user-data << 'EOF'
/var/log/user-data.log {
    weekly
    rotate 4
    compress
    missingok
    notifempty
}
EOF

echo "=== User Data script completed at $(date) ==="
```

**在阿里云控制台使用 User Data**：

1. 创建 ECS 时，展开"高级配置"
2. 在"实例自定义数据"中选择"文本"
3. 粘贴上述脚本
4. 创建实例后，脚本在首次启动时自动执行

### 6.2 aliyun CLI 自动化

```bash
# ===== 安装 aliyun CLI =====
# 方式一：官方安装脚本
curl -fsSL https://aliyuncli.alicdn.com/aliyun-cli-linux-latest-amd64.tgz -o aliyun-cli.tgz
tar xzf aliyun-cli.tgz
mv aliyun /usr/local/bin/

# 方式二：pip 安装
pip3 install aliyun-cli-python

# ===== 配置认证 =====
aliyun configure
# Configuring profile:
#   Access Key Id: <your-access-key-id>
#   Access Key Secret: <your-access-key-secret>
#   Default Region Id: cn-hangzhou
#   Default Output Format: json
#   Default Language: zh

# ===== 常用 ECS 操作 =====
# 列出所有实例
aliyun ecs DescribeInstances --output cols=InstanceId,InstanceName,Status,PublicIpAddress

# 启动/停止实例
aliyun ecs StartInstance --InstanceId i-xxxxx
aliyun ecs StopInstance --InstanceId i-xxxxx

# 查看实例详情
aliyun ecs DescribeInstances --InstanceIds '["i-xxxxx"]'

# ===== 批量操作脚本 =====
# 停止所有带特定标签的实例
#!/bin/bash
set -euo pipefail

TAG_KEY="Environment"
TAG_VALUE="test"

# 获取实例 ID 列表
INSTANCE_IDS=$(aliyun ecs DescribeInstances \
    --Tag.1.Key "$TAG_KEY" \
    --Tag.1.Value "$TAG_VALUE" \
    | jq -r '.Instances.Instance[].InstanceId')

for id in $INSTANCE_IDS; do
    echo "Stopping instance: $id"
    aliyun ecs StopInstance --InstanceId "$id" --ForceStop true
done

echo "Stopped ${#INSTANCE_IDS[@]} instances"

# ===== OSS 操作 =====
# 安装 ossutil
pip3 install ossutil

# 配置
ossutil config -e oss-cn-hangzhou.aliyuncs.com -i <access-key-id> -k <access-key-secret>

# 上传文件
ossutil cp local-file.txt oss://my-bucket/path/

# 下载文件
ossutil cp oss://my-bucket/path/file.txt ./

# 同步目录
ossutil sync /local/dir/ oss://my-bucket/dir/

# 列出文件
ossutil ls oss://my-bucket/path/
```

---

## 7. 动手实验

### Lab 1: 系统信息收集脚本

**目标**：编写一个脚本收集并展示系统信息。

```bash
#!/bin/bash
set -euo pipefail

# ===== 颜色定义 =====
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ===== 输出函数 =====
section() {
    echo -e "\n${BLUE}═══════════════════════════════════════${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}═══════════════════════════════════════${NC}"
}

info() {
    printf "${GREEN}%-20s${NC} %s\n" "$1:" "$2"
}

warn() {
    printf "${YELLOW}%-20s${NC} %s\n" "$1:" "$2"
}

# ===== 收集信息 =====
section "系统基本信息"
info "主机名" "$(hostname)"
info "操作系统" "$(cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2 | tr -d '"')"
info "内核版本" "$(uname -r)"
info "系统时间" "$(date '+%Y-%m-%d %H:%M:%S %Z')"
info "运行时间" "$(uptime -p 2>/dev/null || uptime)"
info "当前用户" "$(whoami)"
info "登录用户" "$(who | wc -l) 个"

section "CPU 信息"
info "CPU 型号" "$(grep 'model name' /proc/cpuinfo | head -1 | cut -d: -f2 | xargs)"
info "CPU 核心数" "$(nproc)"
info "负载均值" "$(cat /proc/loadavg | awk '{print $1, $2, $3}')"

section "内存信息"
MEM_TOTAL=$(free -m | awk '/Mem:/ {print $2}')
MEM_USED=$(free -m | awk '/Mem:/ {print $3}')
MEM_FREE=$(free -m | awk '/Mem:/ {print $4}')
MEM_PERCENT=$((MEM_USED * 100 / MEM_TOTAL))

info "总内存" "${MEM_TOTAL} MB"
info "已使用" "${MEM_USED} MB (${MEM_PERCENT}%)"
info "可用" "${MEM_FREE} MB"

if [[ $MEM_PERCENT -gt 80 ]]; then
    warn "内存告警" "使用率超过 80%！"
fi

SWAP_TOTAL=$(free -m | awk '/Swap:/ {print $2}')
SWAP_USED=$(free -m | awk '/Swap:/ {print $3}')
info "Swap 总量" "${SWAP_TOTAL} MB"
info "Swap 已使用" "${SWAP_USED} MB"

section "磁盘信息"
df -hT -x tmpfs -x devtmpfs | column -t

# 检查磁盘使用率
while IFS= read -r line; do
    usage=$(echo "$line" | awk '{print $6}' | tr -d '%')
    mount=$(echo "$line" | awk '{print $7}')
    if [[ -n "$usage" && "$usage" =~ ^[0-9]+$ && $usage -gt 80 ]]; then
        warn "磁盘告警" "$mount 使用率 ${usage}%"
    fi
done < <(df -h -x tmpfs -x devtmpfs | tail -n +2)

section "网络信息"
info "主机名" "$(hostname -f 2>/dev/null || hostname)"

# 获取公网 IP
PUBLIC_IP=$(curl -s --connect-timeout 5 ifconfig.me 2>/dev/null || echo "无法获取")
info "公网 IP" "$PUBLIC_IP"

# 内网 IP
echo -e "${GREEN}内网接口:${NC}"
ip -4 addr show | grep inet | awk '{print "  " $NF ": " $2}'

section "服务状态"
for svc in sshd nginx docker; do
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
        printf "  ${GREEN}✓${NC} %-15s running\n" "$svc"
    else
        printf "  ${RED}✗${NC} %-15s not running\n" "$svc"
    fi
done

section "最近登录"
last -5 2>/dev/null || echo "无法获取登录记录"

echo ""
echo -e "${GREEN}信息收集完成${NC} — $(date)"
```

**保存为 `sysinfo.sh`，测试运行**：

```bash
chmod +x sysinfo.sh
./sysinfo.sh
```

### Lab 2: 自动备份脚本上传 OSS

**目标**：编写自动备份脚本，打包指定目录并上传到阿里云 OSS。

```bash
#!/bin/bash
#================================================================
# 脚本名称: backup-to-oss.sh
# 描述: 备份指定目录并上传到阿里云 OSS
#================================================================

set -euo pipefail

# ===== 配置 =====
readonly SCRIPT_NAME="$(basename "$0")"
readonly LOG_FILE="/var/log/backup-to-oss.log"

# 备份源目录
BACKUP_SOURCE="${BACKUP_SOURCE:-/var/www}"
# OSS 目标路径
OSS_BUCKET="${OSS_BUCKET:-oss://my-backup-bucket}"
OSS_PATH="${OSS_PATH:-/backups/$(hostname)}"
# 保留天数
RETENTION_DAYS="${RETENTION_DAYS:-7}"
# 本地临时目录
LOCAL_BACKUP_DIR="/tmp/backups"

# ===== 日志 =====
log() {
    local level=$1; shift
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$level] $*" | tee -a "$LOG_FILE"
}
log_info()  { log INFO "$@"; }
log_error() { log ERROR "$@"; }

# ===== 清理 =====
cleanup() {
    local exit_code=$?
    rm -rf "$LOCAL_BACKUP_DIR"
    if [[ $exit_code -ne 0 ]]; then
        log_error "Backup failed with exit code: $exit_code"
    fi
    exit $exit_code
}
trap cleanup EXIT INT TERM

# ===== 前置检查 =====
preflight() {
    # 检查备份源目录
    if [[ ! -d "$BACKUP_SOURCE" ]]; then
        log_error "Backup source not found: $BACKUP_SOURCE"
        exit 1
    fi

    # 检查 ossutil
    if ! command -v ossutil &>/dev/null; then
        log_error "ossutil not found. Install: pip3 install ossutil"
        exit 1
    fi

    # 检查 OSS 连接
    if ! ossutil ls "$OSS_BUCKET" &>/dev/null; then
        log_error "Cannot access OSS bucket: $OSS_BUCKET"
        exit 1
    fi
}

# ===== 执行备份 =====
do_backup() {
    local date_tag
    date_tag=$(date +%Y%m%d_%H%M%S)
    local backup_name="backup_$(hostname)_${date_tag}.tar.gz"
    local local_path="${LOCAL_BACKUP_DIR}/${backup_name}"

    mkdir -p "$LOCAL_BACKUP_DIR"

    log_info "Starting backup of $BACKUP_SOURCE"
    log_info "Backup file: $backup_name"

    # 打包（排除不需要的文件）
    tar czf "$local_path" \
        --exclude='*.log' \
        --exclude='*.tmp' \
        --exclude='.git' \
        --exclude='node_modules' \
        -C "$(dirname "$BACKUP_SOURCE")" \
        "$(basename "$BACKUP_SOURCE")"

    # 显示备份大小
    local size
    size=$(du -h "$local_path" | cut -f1)
    log_info "Backup size: $size"

    # 计算 MD5
    local md5
    md5=$(md5sum "$local_path" | cut -d' ' -f1)
    log_info "MD5: $md5"

    # 上传到 OSS
    log_info "Uploading to ${OSS_BUCKET}${OSS_PATH}/${backup_name}"
    ossutil cp "$local_path" "${OSS_BUCKET}${OSS_PATH}/${backup_name}"

    # 上传 MD5 文件
    echo "$md5  $backup_name" > "${LOCAL_BACKUP_DIR}/${backup_name}.md5"
    ossutil cp "${LOCAL_BACKUP_DIR}/${backup_name}.md5" "${OSS_BUCKET}${OSS_PATH}/${backup_name}.md5"

    log_info "Upload completed successfully"

    # 清理 OSS 上的旧备份
    log_info "Cleaning backups older than $RETENTION_DAYS days"
    local cutoff_date
    cutoff_date=$(date -d "-${RETENTION_DAYS} days" +%Y%m%d 2>/dev/null || date -v-${RETENTION_DAYS}d +%Y%m%d)

    ossutil ls "${OSS_BUCKET}${OSS_PATH}/" | grep "backup_" | awk '{print $NF}' | while read -r remote_file; do
        local file_date
        file_date=$(echo "$remote_file" | grep -oP '\d{8}' | head -1)
        if [[ -n "$file_date" && "$file_date" < "$cutoff_date" ]]; then
            log_info "Removing old backup: $remote_file"
            ossutil rm "$remote_file"
        fi
    done
}

# ===== 发送通知 =====
notify() {
    local status=$1
    local message=$2

    # 如果有钉钉 Webhook，发送通知
    if [[ -n "${DINGTALK_WEBHOOK:-}" ]]; then
        curl -s -X POST "$DINGTALK_WEBHOOK" \
            -H 'Content-Type: application/json' \
            -d "{
                \"msgtype\": \"text\",
                \"text\": {
                    \"content\": \"[$status] $message\"
                }
            }" > /dev/null
    fi
}

# ===== 主逻辑 =====
main() {
    log_info "========== Backup started =========="
    preflight
    do_backup
    notify "成功" "$(hostname) 备份完成: $(date)"
    log_info "========== Backup completed =========="
}

main "$@"
```

**配置 cron 定时执行**：

```bash
# 编辑 crontab
crontab -e

# 每天凌晨 3 点执行备份
0 3 * * * BACKUP_SOURCE=/var/www OSS_BUCKET=oss://my-backup-bucket /opt/scripts/backup-to-oss.sh >> /var/log/backup-cron.log 2>&1
```

### Cloud-Lab: 使用 User Data 自动初始化 ECS

**目标**：创建 ECS 时通过 User Data 自动配置开发环境。

**Step 1: 编写 User Data 脚本**

```bash
#!/bin/bash
# cloud-init User Data 脚本
# 在 ECS 首次启动时自动执行

set -euo pipefail
exec > >(tee /var/log/user-data.log) 2>&1
echo "=== User Data started at $(date) ==="

# ===== 系统配置 =====
timedatectl set-timezone Asia/Shanghai
hostnamectl set-hostname devops-lab

# ===== 安装基础工具 =====
yum install -y \
    vim-enhanced wget curl git tree \
    htop iotop iftop sysstat \
    jq unzip bash-completion \
    python3 python3-pip

# ===== 配置 Swap =====
if [[ ! -f /swapfile ]]; then
    fallocate -l 2G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile
    echo '/swapfile swap swap defaults 0 0' >> /etc/fstab
fi

# ===== 安装 Docker =====
yum install -y docker
systemctl enable --now docker
usermod -aG docker $(awk -F: '$3>=1000 && $3<60000 {print $1; exit}' /etc/passwd)

# ===== 安装 Nginx =====
yum install -y nginx
cat > /usr/share/nginx/html/index.html << HTMLEOF
<!DOCTYPE html>
<html>
<head><title>DevOps Learner Lab</title></head>
<body>
<h1>ECS Initialized by User Data!</h1>
<p>Hostname: $(hostname)</p>
<p>Initialized at: $(date '+%Y-%m-%d %H:%M:%S')</p>
<p>OS: $(cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2 | tr -d '"')</p>
</body>
</html>
HTMLEOF
systemctl enable --now nginx

# ===== 安装 Docker Compose =====
COMPOSE_VERSION="v2.24.0"
curl -SL "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-$(uname -m)" \
    -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose

# ===== 配置 Bash =====
cat > /etc/profile.d/devops.sh << 'PROFEOF'
export EDITOR=vim
export HISTTIMEFORMAT="%F %T "
export HISTSIZE=10000
alias ll='ls -alFh'
alias la='ls -A'
alias ..='cd ..'
alias ...='cd ../..'
PROFEOF

# ===== 安装阿里云 CLI =====
pip3 install aliyun-cli-python 2>/dev/null || true

# ===== 配置 logrotate =====
cat > /etc/logrotate.d/user-data << 'EOF'
/var/log/user-data.log {
    weekly
    rotate 4
    compress
    missingok
    notifempty
}
EOF

echo "=== User Data completed at $(date) ==="
```

**Step 2: 创建 ECS**

1. 在阿里云控制台创建 ECS
2. 在"高级配置" → "实例自定义数据"中粘贴上述脚本
3. 选择 Alibaba Cloud Linux 3 镜像
4. 创建并等待实例启动

**Step 3: 验证**

```bash
# SSH 登录 ECS
ssh root@<ECS_IP>

# 检查初始化结果
cat /var/log/user-data.log       # 查看执行日志
hostnamectl                      # 检查主机名
docker --version                 # 检查 Docker
nginx -v                         # 检查 Nginx
curl http://localhost            # 检查 Web 页面
cat /etc/profile.d/devops.sh     # 检查 Bash 配置
swapon --show                    # 检查 Swap
```

---

## 8. 本模块小结

恭喜你完成了 Shell 脚本与自动化模块！你学到了：

| 技能 | 核心命令/概念 |
|------|-------------|
| Bash 高级语法 | 变量操作、数组、函数、正则、流程控制 |
| awk | 文本分析、字段处理、统计、关联数组 |
| sed | 文本替换、插入删除、配置文件修改 |
| cron | 定时任务、环境变量、flock 防重复 |
| 错误处理 | `set -euo pipefail`、trap、调试技巧 |
| 阿里云集成 | User Data、aliyun CLI、ossutil |

**脚本编写最佳实践**：

1. 始终以 `#!/bin/bash` 和 `set -euo pipefail` 开头
2. 使用函数组织代码，保持逻辑清晰
3. 添加日志输出（带时间戳和级别）
4. 使用 trap 清理临时文件
5. 使用 flock 防止重复执行
6. 使用绝对路径（cron 环境中尤其重要）
7. 先 dry-run 测试，再正式执行

**下一步**：完成 [checkpoint.md](checkpoint.md) 自测，通过后进入 Module 03: Git 高级工作流。
