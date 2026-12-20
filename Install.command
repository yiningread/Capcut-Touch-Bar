#!/bin/zsh
cd "$(dirname "$0")"
zsh ./install.sh
echo
echo "按回车关闭…"
read -r _
