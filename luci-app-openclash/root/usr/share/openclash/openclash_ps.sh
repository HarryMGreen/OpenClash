#!/bin/sh

unify_ps_status() {
	if [ "$(ps --version 2>&1 |grep -c procps-ng)" -eq 1 ]; then
		echo "$(ps -efw |grep -v grep |grep -F -c -- "$1")"
	else
		echo "$(ps -w |grep -v grep |grep -F -c -- "$1")"
	fi
}

unify_ps_pids() {
	if [ "$(ps --version 2>&1 |grep -c procps-ng)" -eq 1 ]; then
		echo "$(ps -efw |grep -F -- "$1" |grep -v grep |awk '{print $2}' 2>/dev/null)"
	else
		echo "$(ps -w |grep -F -- "$1" |grep -v grep |awk '{print $1}' 2>/dev/null)"
	fi
}

unify_ps_cfgname() {
	# Anchor on a trailing space so clash_tun/clash_meta are not matched
	if [ "$(ps --version 2>&1 |grep -c procps-ng)" -eq 1 ]; then
		echo "$(ps -efw |grep '/etc/openclash/clash ' 2>/dev/null |grep -v grep |awk -F '-f ' '{print $2}' 2>/dev/null)"
	else
		echo "$(ps -w |grep '/etc/openclash/clash ' 2>/dev/null |grep -v grep |awk -F '-f ' '{print $2}' 2>/dev/null)"
	fi
}