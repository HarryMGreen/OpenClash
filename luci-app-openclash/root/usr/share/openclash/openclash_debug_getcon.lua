#!/usr/bin/lua

require "nixio"
require "luci.util"
require "luci.sys"
local uci = require("luci.model.uci").cursor()
local fs = require "luci.openclash"
local json = require "luci.jsonc"
local datatype = require "luci.cbi.datatypes"
local addr = arg[1]

local function s(e)
local t=0
local a={' KB',' MB',' GB',' TB'}
repeat
e=e/1024
t=t+1
until(e<=1024)
return string.format("%.1f",e)..a[t]
end

local function debug_getcon()
	local info, ip, host, diag_info
	ip = luci.sys.exec("uci -q get network.lan.ipaddr |awk -F '/' '{print $1}' 2>/dev/null |tr -d '\n'")
	if not ip or ip == "" then
		ip = luci.sys.exec("ip address show $(uci -q -p /tmp/state get network.lan.ifname) | grep -w 'inet'  2>/dev/null |grep -Eo 'inet [0-9.]+' | awk '{print $2}' | tr -d '\n'")
	end
	if not ip or ip == "" then
		ip = luci.sys.exec("ip addr show 2>/dev/null | grep -w 'inet' | grep 'global' | grep 'brd' | grep -Eo 'inet [0-9.]+' | awk '{print $2}' | head -n 1 | tr -d '\n'")
	end
	local port = uci:get("openclash", "config", "cn_port")
	local passwd = uci:get("openclash", "config", "dashboard_password") or ""
	if ip and port then
		info = fs.curl_secret(passwd, string.format('-sL -m 3 -H "Content-Type: application/json" -XGET http://%s:%s/connections', fs.shq(ip), fs.shq(port)))
		if info then
			info = json.parse(info)
		end
		if info then
			for i = 1, #(info.connections or {}) do
				local cn = info.connections[i]
				local md = cn.metadata or {}
				host = (md.host and md.host ~= "") and md.host or "Empty"
				if not addr then
					-- Append connection metadata directly to the log file; the
					-- previous shell echo allowed command injection via remote-
					-- controlled connection values (SNI/Host, rulePayload, chains)
					local dbg = io.open("/tmp/openclash_debug.log", "a")
					if dbg then
						dbg:write(string.format("%s. SourceIP:【%s】 - Host:【%s】 - DestinationIP:【%s】 - Network:【%s】 - RulePayload:【%s】 - Lastchain:【%s】\n", i, md.sourceIP or "", host, md.destinationIP or "", md.network or "", cn.rulePayload or "", (cn.chains or {})[1] or ""))
						dbg:close()
					end
				elseif addr == "netflix-nflxvideo" then
					if string.match(host, "nflxvideo.net") or string.match(host, "amazonaws.com") then
						print(host)
					end
				else
					if datatype.hostname(addr) and string.lower(addr) == host  or datatype.ipaddr(addr) and addr == md.destinationIP then
						print("id: "..(cn.id or ""))
						print("start: "..(cn.start or ""))
						print("download: "..s(cn.download or 0))
						print("upload: "..s(cn.upload or 0))
						print("rule: "..(cn.rule or ""))
						print("rulePayload: "..(cn.rulePayload or ""))
						print("chains: ")
						for o = 1, #(cn.chains or {}) do
							print("  "..o..": "..(cn.chains[o] or ""))
						end
						print("metadata: ")
						print("  sourceIP: "..(md.sourceIP or ""))
						print("  sourcePort: "..(md.sourcePort or ""))
						print("  host: "..host)
						print("  destinationIP: "..(md.destinationIP or ""))
						print("  destinationPort: "..(md.destinationPort or ""))
						print("  network: "..(md.network or ""))
						print("  type: "..(md.type or ""))
						print("")
					end
				end
			end
		end
	end
	os.exit(0)
end

debug_getcon()