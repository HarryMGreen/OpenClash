#!/bin/bash
. /lib/functions.sh
. /usr/share/openclash/log.sh

OC_LOCK_FILE="/tmp/lock/openclash_proxies_get.lock"
. /usr/share/openclash/openclash_lock.sh

ruby_read_hash()
{
   RUBY_YAML_PARSE="Thread.new{Value = $1; puts Value$2}.join"
   ruby -ryaml -E UTF-8 -e "$RUBY_YAML_PARSE" 2>/dev/null
}

ruby_read()
{
   # Pass the file path via ENV so it is never interpolated into Ruby source
   RUBY_YAML_PARSE="Thread.new{Value = YAML.safe_load(File.read(ENV['OC_YAML_PATH'])); puts Value$2}.join"
   OC_YAML_PATH="$1" ruby -ryaml -E UTF-8 -e "$RUBY_YAML_PARSE" 2>/dev/null
}

CONFIG_FILE=$(uci get openclash.config.config_path 2>/dev/null)
CONFIG_NAME=$(echo "$CONFIG_FILE" |awk -F '/' '{print $5}' 2>/dev/null)
LOGTIME=$(echo $(date "+%Y-%m-%d %H:%M:%S"))
LOG_FILE="/tmp/openclash.log"
set_lock

if [ -z "$CONFIG_FILE" ]; then
	CONFIG_FILE="/etc/openclash/config/$(ls -lt /etc/openclash/config/ | grep -E '.yaml|.yml' | head -n 1 |awk '{print $9}')"
	CONFIG_NAME=$(echo "$CONFIG_FILE" |awk -F '/' '{print $5}' 2>/dev/null)
fi

if [ -z "$CONFIG_NAME" ]; then
   CONFIG_FILE="/etc/openclash/config/config.yaml"
   CONFIG_NAME="config.yaml"
fi

BACKUP_FILE="/etc/openclash/backup/$(echo "$CONFIG_FILE" |awk -F '/' '{print $5}' 2>/dev/null)"

if [ ! -s "$CONFIG_FILE" ] && [ ! -s "$BACKUP_FILE" ]; then
   del_lock
   exit 0
elif [ ! -s "$CONFIG_FILE" ] && [ -s "$BACKUP_FILE" ]; then
   mv "$BACKUP_FILE" "$CONFIG_FILE"
fi

#提取节点部分
proxy_hash=$(ruby_read "$CONFIG_FILE" ".select {|x| 'proxies' == x}")

CFG_FILE="/etc/config/openclash"
match_servers="/tmp/match_servers.list"

#proxy
num=$(ruby_read_hash "$proxy_hash" "['proxies'].count")
count=0

#group
group_hash=$(ruby_read "$CONFIG_FILE" ".select {|x| 'proxy-groups' == x}")

if [ -z "$group_hash" ]; then
	LOG_OUT "Error: Unable To Parse Config File, Please Check And Try Again!"
  sleep 3
  del_lock
  exit 0
fi
	
if [ -z "$num" ]; then
   LOG_OUT "Error: Unable To Parse Config File, Please Check And Try Again!"
   sleep 3
   del_lock
   exit 0
fi

yml_servers_name_get()
{
	 local section="$1"
   config_get "name" "$section" "name" ""
   config_get "config" "$section" "config" ""
   if [ -n "$name" ] && [ "$config" = "$CONFIG_NAME" ]; then
      echo "$server_num.$name" >>"$match_servers"
   fi
   server_num=$(( $server_num + 1 ))
}

LOG_OUT "Start Getting【$CONFIG_NAME】Proxies Setting..."

echo "" >"$match_servers"
server_num=0
config_load "openclash"
config_foreach yml_servers_name_get "servers"

# Set a uci option under $OC_UCI_PREFIX from YAML-derived data. The
# value is stripped of shell metacharacters and passed as a single
# quoted argument, so it can never be re-parsed by the shell.
uci_set_value() {
   local v
   v=$(printf '%s' "$2" | tr -d '\047"\\$`')
   uci -q set "$(printf '%s%s=%s' "$OC_UCI_PREFIX" "$1" "'$v'")"
}

while [ "$count" -lt "$num" ]
do
   #name
   server_name=$(ruby_read_hash "$proxy_hash" "['proxies'][$count]['name']")

   if [ -z "$server_name" ]; then
      let count++
      continue
   fi
   
   #type
   server_type=$(ruby_read_hash "$proxy_hash" "['proxies'][$count]['type']")

   LOG_OUT "Start Getting【$CONFIG_NAME - $server_type - $server_name】Proxy Setting..."
   
#节点存在时获取节点编号
   server_num=$(grep -Fw "$server_name" "$match_servers" 2>/dev/null|awk -F '.' '{print $1}')
   if [ -n "$server_num" ]; then
#更新已有节点
      sed -i "/^${server_num}\./c\#match#" "$match_servers" 2>/dev/null
      uci_set="uci -q set openclash.@servers["$server_num"]."
      OC_UCI_PREFIX="openclash.@servers["$server_num"]."
      uci_get="uci -q get openclash.@servers["$server_num"]."
      uci_add="uci -q add_list openclash.@servers["$server_num"]."
      uci_del="uci -q delete openclash.@servers["$server_num"]."

      if [ -z "$(uci -q get "${uci_get}manual" 2>/dev/null)" ]; then
         ${uci_set}manual="0"
      fi
      uci_set_value type "$server_type"
   else
#添加新节点
      name=openclash
      uci_name_tmp=$(uci add $name servers)
      uci_set="uci -q set $name.$uci_name_tmp."
      OC_UCI_PREFIX="$name.$uci_name_tmp."
      uci_add="uci -q add_list $name.$uci_name_tmp."
      uci_del="uci -q delete $name.$uci_name_tmp."

      ${uci_set}enabled="1"
      ${uci_set}manual="0"
      uci_set_value config "$CONFIG_NAME"
      uci_set_value name "$server_name"
      uci_set_value type "$server_type"
   fi

   OC_UCI_PREFIX="$OC_UCI_PREFIX" ruby -ryaml -E UTF-8 -e "
   begin
   Value = $proxy_hash;
   Thread.new{
   #server
   if Value['proxies'][$count].key?('server') then
      system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'server=' + (Value['proxies'][$count]['server'].to_s ))
   end
   }.join;
   
   Thread.new{
   #port
   if Value['proxies'][$count].key?('port') then
      system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'port=' + (Value['proxies'][$count]['port'].to_s))
   end
   }.join;
   
   Thread.new{
   #udp
   if Value['proxies'][$count].key?('udp') then
      system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'udp=' + (Value['proxies'][$count]['udp'].to_s))
   end
   }.join;
   
   Thread.new{
   #interface-name
   if Value['proxies'][$count].key?('interface-name') then
      system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'interface_name=' + (Value['proxies'][$count]['interface-name'].to_s))
   end
   }.join;
   
   Thread.new{
   #routing-mark
   if Value['proxies'][$count].key?('routing-mark') then
      system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'routing_mark=' + (Value['proxies'][$count]['routing-mark'].to_s))
   end
   }.join;

   Thread.new{
      #ip_version
      if Value['proxies'][$count].key?('ip-version') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'ip_version=' + (Value['proxies'][$count]['ip-version'].to_s))
      end
   }.join
   
   if '$server_type' == 'ss' then
      Thread.new{
      #cipher
      if Value['proxies'][$count].key?('cipher') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'cipher=' + (Value['proxies'][$count]['cipher'].to_s))
      end
      }.join
      
      Thread.new{
      #plugin-opts
      if Value['proxies'][$count].key?('plugin-opts') then
         #mode
         if Value['proxies'][$count]['plugin-opts'].key?('mode') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs=' + (Value['proxies'][$count]['plugin-opts']['mode'].to_s))
         else
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs=none')
         end
         #host:
         if Value['proxies'][$count]['plugin-opts'].key?('host') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'host=' + (Value['proxies'][$count]['plugin-opts']['host'].to_s ))
         end
         #fingerprint
         if Value['proxies'][$count]['plugin-opts'].key?('fingerprint') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fingerprint=' + (Value['proxies'][$count]['plugin-opts']['fingerprint'].to_s))
         end
         if Value['proxies'][$count]['plugin'].to_s == 'v2ray-plugin' then
            #path
            if Value['proxies'][$count]['plugin-opts'].key?('path') then
               system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'path=' + (Value['proxies'][$count]['plugin-opts']['path'].to_s ))
            end
            #mux
            if Value['proxies'][$count]['plugin-opts'].key?('mux') then
               system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'mux=' + (Value['proxies'][$count]['plugin-opts']['mux'].to_s))
            end
            #headers
            if Value['proxies'][$count]['plugin-opts'].key?('headers') then
               if Value['proxies'][$count]['plugin-opts']['headers'].key?('custom') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'custom=' + (Value['proxies'][$count]['plugin-opts']['headers']['custom'].to_s ))
               end
            end
            #tls
            if Value['proxies'][$count]['plugin-opts'].key?('tls') then
               system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'tls=' + (Value['proxies'][$count]['plugin-opts']['tls'].to_s))
            end
            #skip-cert-verify
            if Value['proxies'][$count]['plugin-opts'].key?('skip-cert-verify') then
               system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'skip_cert_verify=' + (Value['proxies'][$count]['plugin-opts']['skip-cert-verify'].to_s))
            end
         end
         if Value['proxies'][$count]['plugin'].to_s == 'shadow-tls' then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs=' + (Value['proxies'][$count]['plugin'].to_s))
            #password
            if Value['proxies'][$count]['plugin-opts'].key?('password') then
               system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_password=' + (Value['proxies'][$count]['plugin-opts']['password'].to_s ))
            end
         end;
      end
      }.join
   end;
   if '$server_type' == 'ssr' then
      Thread.new{
      #cipher
      if Value['proxies'][$count].key?('cipher') then
         if Value['proxies'][$count]['cipher'].to_s == 'none' then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'cipher_ssr=dummy')
         else
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'cipher_ssr=' + (Value['proxies'][$count]['cipher'].to_s))
         end
      end
      }.join
      
      Thread.new{
      #obfs
      if Value['proxies'][$count].key?('obfs') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_ssr=' + (Value['proxies'][$count]['obfs'].to_s))
      end
      }.join
      
      Thread.new{
      #protocol
      if Value['proxies'][$count].key?('protocol') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'protocol=' + (Value['proxies'][$count]['protocol'].to_s))
      end
      }.join
      
      Thread.new{
      #obfs-param
      if Value['proxies'][$count].key?('obfs-param') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_param=' + (Value['proxies'][$count]['obfs-param'].to_s ))
      end
      }.join
      
      Thread.new{
      #protocol-param
      if Value['proxies'][$count].key?('protocol-param') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'protocol_param=' + (Value['proxies'][$count]['protocol-param'].to_s ))
      end
      }.join
   end;
   if '$server_type' == 'vmess' then
      Thread.new{
      #uuid
      if Value['proxies'][$count].key?('uuid') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'uuid=' + (Value['proxies'][$count]['uuid'].to_s))
      end
      }.join
      
      Thread.new{
      #alterId
      if Value['proxies'][$count].key?('alterId') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'alterId=' + (Value['proxies'][$count]['alterId'].to_s))
      end
      }.join
      
      Thread.new{
      #cipher
      if Value['proxies'][$count].key?('cipher') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'securitys=' + (Value['proxies'][$count]['cipher'].to_s))
      end
      }.join
      
      Thread.new{
      #xudp
      if Value['proxies'][$count].key?('xudp') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'xudp=' + (Value['proxies'][$count]['xudp'].to_s))
      end
      }.join;

      Thread.new{
      #packet_encoding
      if Value['proxies'][$count].key?('packet-encoding') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'packet_encoding=' + (Value['proxies'][$count]['packet-encoding'].to_s))
      end
      }.join;

      Thread.new{
      #GlobalPadding
      if Value['proxies'][$count].key?('global-padding') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'global_padding=' + (Value['proxies'][$count]['global-padding'].to_s))
      end
      }.join;

      Thread.new{
      #authenticated_length
      if Value['proxies'][$count].key?('authenticated-length') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'authenticated_length=' + (Value['proxies'][$count]['authenticated-length'].to_s))
      end
      }.join;
      
      Thread.new{
      #tls
      if Value['proxies'][$count].key?('tls') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'tls=' + (Value['proxies'][$count]['tls'].to_s))
      end
      }.join
      
      Thread.new{
      #skip-cert-verify
      if Value['proxies'][$count].key?('skip-cert-verify') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'skip_cert_verify=' + (Value['proxies'][$count]['skip-cert-verify'].to_s))
      end
      }.join
      
      Thread.new{
      #servername
      if Value['proxies'][$count].key?('servername') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'servername=' + (Value['proxies'][$count]['servername'].to_s ))
      end
      }.join

      Thread.new{
      #fingerprint
      if Value['proxies'][$count].key?('fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fingerprint=' + (Value['proxies'][$count]['fingerprint'].to_s))
      end
      }.join

      Thread.new{
      #client_fingerprint
      if Value['proxies'][$count].key?('client-fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'client_fingerprint=' + (Value['proxies'][$count]['client-fingerprint'].to_s))
      end
      }.join
      
      Thread.new{
      #network:
      if Value['proxies'][$count].key?('network') then
         if Value['proxies'][$count]['network'].to_s == 'ws'
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vmess=websocket')
            #ws-path:
            if Value['proxies'][$count].key?('ws-path') then
               system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'ws_opts_path=' + (Value['proxies'][$count]['ws-path'].to_s ))
            end
            #Host:
            if Value['proxies'][$count].key?('ws-headers') then
               system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'ws_opts_headers')
               Value['proxies'][$count]['ws-headers'].keys.each{
               |v|
                  system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'ws_opts_headers=' + (v.to_s + ': '+ Value['proxies'][$count]['ws-headers'][v].to_s ))
               }
            end
            #ws-opts-path:
            if Value['proxies'][$count].key?('ws-opts') then
               if Value['proxies'][$count]['ws-opts'].key?('path') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'ws_opts_path=' + (Value['proxies'][$count]['ws-opts']['path'].to_s ))
               end
               #ws-opts-headers:
               if Value['proxies'][$count]['ws-opts'].key?('headers') then
                  system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'ws_opts_headers')
                  Value['proxies'][$count]['ws-opts']['headers'].keys.each{
                  |v|
                     system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'ws_opts_headers=' + (v.to_s + ': '+ Value['proxies'][$count]['ws-opts']['headers'][v].to_s ))
                  }
               end
               #max-early-data:
               if Value['proxies'][$count]['ws-opts'].key?('max-early-data') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'max_early_data=' + (Value['proxies'][$count]['ws-opts']['max-early-data'].to_s ))
               end
               #early-data-header-name:
               if Value['proxies'][$count]['ws-opts'].key?('early-data-header-name') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'early_data_header_name=' + (Value['proxies'][$count]['ws-opts']['early-data-header-name'].to_s ))
               end
            end
         elsif Value['proxies'][$count]['network'].to_s == 'http'
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vmess=http')
            if Value['proxies'][$count].key?('http-opts') then
               if Value['proxies'][$count]['http-opts'].key?('path') then
                  system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'http_path')
                  Value['proxies'][$count]['http-opts']['path'].each{
                  |x|
                  system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'http_path=' + (x.to_s ))
                  }
               end
               if Value['proxies'][$count]['http-opts'].key?('headers') then
                  if Value['proxies'][$count]['http-opts']['headers'].key?('Connection') then
                     if Value['proxies'][$count]['http-opts']['headers']['Connection'].include?('keep-alive') then
                        system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'keep_alive=true')
                     else
                        system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'keep_alive=false')
                     end
                  end
               end
            end
         elsif Value['proxies'][$count]['network'].to_s == 'h2'
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vmess=h2')
            if Value['proxies'][$count].key?('h2-opts') then
               if Value['proxies'][$count]['h2-opts'].key?('host') then
                  system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'h2_host')
                  Value['proxies'][$count]['h2-opts']['host'].each{
                  |x|
                  system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'h2_host=' + (x.to_s ))
                  }
               end
               if Value['proxies'][$count]['h2-opts'].key?('path') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'h2_path=' + (Value['proxies'][$count]['h2-opts']['path'].to_s ))
               end
            end
         elsif Value['proxies'][$count]['network'].to_s == 'grpc'
            #grpc-service-name
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vmess=grpc')
            if Value['proxies'][$count].key?('grpc-opts') then
               if Value['proxies'][$count]['grpc-opts'].key?('grpc-service-name') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'grpc_service_name=' + (Value['proxies'][$count]['grpc-opts']['grpc-service-name'].to_s ))
               end
            end
         else
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vmess=none')
         end
      end
      }.join
   end;

   #Tuic
   if '$server_type' == 'tuic' then
      Thread.new{
      #tc_ip
      if Value['proxies'][$count].key?('ip') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'tc_ip=' + (Value['proxies'][$count]['ip'].to_s))
      end
      }.join

      Thread.new{
      #tc_token
      if Value['proxies'][$count].key?('token') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'tc_token=' + (Value['proxies'][$count]['token'].to_s))
      end
      }.join

      Thread.new{
      #heartbeat_interval
      if Value['proxies'][$count].key?('heartbeat-interval') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'heartbeat_interval=' + (Value['proxies'][$count]['heartbeat-interval'].to_s))
      end
      }.join

      Thread.new{
      #tc_alpn
      if Value['proxies'][$count].key?('alpn') then
         system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'tc_alpn')
         Value['proxies'][$count]['alpn'].each{
         |x|
            system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'tc_alpn=' + (x.to_s ))
         }
      end;
      }.join

      Thread.new{
      #disable_sni
      if Value['proxies'][$count].key?('disable-sni') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'disable_sni=' + (Value['proxies'][$count]['disable-sni'].to_s))
      end
      }.join

      Thread.new{
      #reduce_rtt
      if Value['proxies'][$count].key?('reduce-rtt') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'reduce_rtt=' + (Value['proxies'][$count]['reduce-rtt'].to_s))
      end
      }.join

      Thread.new{
      #fast_open
      if Value['proxies'][$count].key?('fast-open') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fast_open=' + (Value['proxies'][$count]['fast-open'].to_s))
      end
      }.join

      Thread.new{
      #request_timeout
      if Value['proxies'][$count].key?('request-timeout') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'request_timeout=' + (Value['proxies'][$count]['request-timeout'].to_s))
      end
      }.join

      Thread.new{
      #udp_relay_mode
      if Value['proxies'][$count].key?('udp-relay-mode') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'udp_relay_mode=' + (Value['proxies'][$count]['udp-relay-mode'].to_s))
      end
      }.join

      Thread.new{
      #congestion_controller
      if Value['proxies'][$count].key?('congestion-controller') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'congestion_controller=' + (Value['proxies'][$count]['congestion-controller'].to_s))
      end
      }.join

      Thread.new{
      #max_udp_relay_packet_size
      if Value['proxies'][$count].key?('max-udp-relay-packet-size') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'max_udp_relay_packet_size=' + (Value['proxies'][$count]['max-udp-relay-packet-size'].to_s))
      end
      }.join

      Thread.new{
      #max-open-streams
      if Value['proxies'][$count].key?('max-open-streams') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'max_open_streams=' + (Value['proxies'][$count]['max-open-streams'].to_s))
      end
      }.join
   end;

   #WireGuard
   if '$server_type' == 'wireguard' then
      Thread.new{
      #wg_ip
      if Value['proxies'][$count].key?('ip') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'wg_ip=' + (Value['proxies'][$count]['ip'].to_s))
      end
      }.join

      Thread.new{
      #wg_ipv6
      if Value['proxies'][$count].key?('ipv6') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'wg_ipv6=' + (Value['proxies'][$count]['ipv6'].to_s))
      end
      }.join

      Thread.new{
      #private_key
      if Value['proxies'][$count].key?('private-key') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'private_key=' + (Value['proxies'][$count]['private-key'].to_s))
      end
      }.join

      Thread.new{
      #public_key
      if Value['proxies'][$count].key?('public-key') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'public_key=' + (Value['proxies'][$count]['public-key'].to_s))
      end
      }.join

      Thread.new{
      #preshared_key
      if Value['proxies'][$count].key?('preshared-key') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'preshared_key=' + (Value['proxies'][$count]['preshared-key'].to_s))
      end
      }.join

      Thread.new{
      #wg_mtu
      if Value['proxies'][$count].key?('mtu') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'wg_mtu=' + (Value['proxies'][$count]['mtu'].to_s))
      end
      }.join

      Thread.new{
      #wg_dns
      if Value['proxies'][$count].key?('dns') then
         system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'wg_dns')
         Value['proxies'][$count]['dns'].each{
         |x|
            system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'wg_dns=' + (x.to_s ))
         }
      end;
      }.join
   end;

   if '$server_type' == 'hysteria' then
      Thread.new{
      #hysteria_protocol
      if Value['proxies'][$count].key?('protocol') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_protocol=' + (Value['proxies'][$count]['protocol'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_up
      if Value['proxies'][$count].key?('up') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_up=' + (Value['proxies'][$count]['up'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_down
      if Value['proxies'][$count].key?('down') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_down=' + (Value['proxies'][$count]['down'].to_s))
      end
      }.join

      Thread.new{
      #skip-cert-verify
      if Value['proxies'][$count].key?('skip-cert-verify') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'skip_cert_verify=' + (Value['proxies'][$count]['skip-cert-verify'].to_s))
      end
      }.join

      Thread.new{
      #sni
      if Value['proxies'][$count].key?('sni') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'sni=' + (Value['proxies'][$count]['sni'].to_s ))
      end
      }.join

      Thread.new{
      #alpn
      if Value['proxies'][$count].key?('alpn') then
         system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'hysteria_alpn')
         if Value['proxies'][$count]['alpn'].class.to_s != 'Array' then
            system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'hysteria_alpn=' + (Value['proxies'][$count]['alpn'].to_s ))
         else
            Value['proxies'][$count]['alpn'].each{
            |x|
               system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'hysteria_alpn=' + (x.to_s ))
            }
         end
      end;
      }.join

      Thread.new{
      #recv_window_conn
      if Value['proxies'][$count].key?('recv-window-conn') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'recv_window_conn=' + (Value['proxies'][$count]['recv-window-conn'].to_s))
      end
      }.join

      Thread.new{
      #recv_window
      if Value['proxies'][$count].key?('recv-window') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'recv_window=' + (Value['proxies'][$count]['recv-window'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_obfs
      if Value['proxies'][$count].key?('obfs') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_obfs=' + (Value['proxies'][$count]['obfs'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_auth
      if Value['proxies'][$count].key?('auth') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_auth=' + (Value['proxies'][$count]['auth'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_auth_str
      if Value['proxies'][$count].key?('auth-str') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_auth_str=' + (Value['proxies'][$count]['auth-str'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_ca
      if Value['proxies'][$count].key?('ca') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_ca=' + (Value['proxies'][$count]['ca'].to_s))
      end
      }.join

      Thread.new{
      #hysteria_ca_str
      if Value['proxies'][$count].key?('ca-str') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hysteria_ca_str=' + (Value['proxies'][$count]['ca-str'].to_s))
      end
      }.join

      Thread.new{
      #disable_mtu_discovery
      if Value['proxies'][$count].key?('disable-mtu-discovery') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'disable_mtu_discovery=' + (Value['proxies'][$count]['disable-mtu-discovery'].to_s))
      end
      }.join

      Thread.new{
      #fast_open
      if Value['proxies'][$count].key?('fast-open') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fast_open=' + (Value['proxies'][$count]['fast-open'].to_s))
      end
      }.join

      Thread.new{
      #fingerprint
      if Value['proxies'][$count].key?('fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fingerprint=' + (Value['proxies'][$count]['fingerprint'].to_s))
      end
      }.join

      Thread.new{
      #ports
      if Value['proxies'][$count].key?('ports') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'ports=' + (Value['proxies'][$count]['ports'].to_s))
      end
      }.join

      Thread.new{
      #hop-interval
      if Value['proxies'][$count].key?('hop-interval') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'hop_interval=' + (Value['proxies'][$count]['hop-interval'].to_s))
      end
      }.join
   end;

   if '$server_type' == 'vless' then
      Thread.new{
      #uuid
      if Value['proxies'][$count].key?('uuid') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'uuid=' + (Value['proxies'][$count]['uuid'].to_s))
      end
      }.join
      
      Thread.new{
      #tls
      if Value['proxies'][$count].key?('tls') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'tls=' + (Value['proxies'][$count]['tls'].to_s))
      end
      }.join
      
      Thread.new{
      #skip-cert-verify
      if Value['proxies'][$count].key?('skip-cert-verify') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'skip_cert_verify=' + (Value['proxies'][$count]['skip-cert-verify'].to_s))
      end
      }.join
      
      Thread.new{
      #servername
      if Value['proxies'][$count].key?('servername') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'servername=' + (Value['proxies'][$count]['servername'].to_s ))
      end
      }.join
      
      Thread.new{
      #flow
      if Value['proxies'][$count].key?('flow') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'vless_flow=' + (Value['proxies'][$count]['flow'].to_s ))
      end
      }.join
      
      Thread.new{
      #network:
      if Value['proxies'][$count].key?('network') then
         if Value['proxies'][$count]['network'].to_s == 'ws'
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vless=ws')
            #ws-opts-path:
            if Value['proxies'][$count].key?('ws-opts') then
               if Value['proxies'][$count]['ws-opts'].key?('path') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'ws_opts_path=' + (Value['proxies'][$count]['ws-opts']['path'].to_s ))
               end
               #ws-opts-headers:
               if Value['proxies'][$count]['ws-opts'].key?('headers') then
                  system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'ws_opts_headers')
                  Value['proxies'][$count]['ws-opts']['headers'].keys.each{
                  |v|
                     system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'ws_opts_headers=' + (v.to_s + ': '+ Value['proxies'][$count]['ws-opts']['headers'][v].to_s ))
                  }
               end
            end
         elsif Value['proxies'][$count]['network'].to_s == 'grpc'
            #grpc-service-name
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vless=grpc')
            if Value['proxies'][$count].key?('grpc-opts') then
               if Value['proxies'][$count]['grpc-opts'].key?('grpc-service-name') then
                  system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'grpc_service_name=' + (Value['proxies'][$count]['grpc-opts']['grpc-service-name'].to_s ))
               end
            end
         else
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_vless=none')
         end
      end
      }.join

      Thread.new{
      #xudp
      if Value['proxies'][$count].key?('xudp') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'xudp=' + (Value['proxies'][$count]['xudp'].to_s))
      end
      }.join;

      Thread.new{
      #packet-addr
      if Value['proxies'][$count].key?('packet-addr') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'packet_addr=' + (Value['proxies'][$count]['packet-addr'].to_s))
      end
      }.join;

      Thread.new{
      #packet_encoding
      if Value['proxies'][$count].key?('packet-encoding') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'packet_encoding=' + (Value['proxies'][$count]['packet-encoding'].to_s))
      end
      }.join;

      Thread.new{
      #fingerprint
      if Value['proxies'][$count].key?('fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fingerprint=' + (Value['proxies'][$count]['fingerprint'].to_s))
      end
      }.join

      Thread.new{
      #client_fingerprint
      if Value['proxies'][$count].key?('client-fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'client_fingerprint=' + (Value['proxies'][$count]['client-fingerprint'].to_s))
      end
      }.join
   end;

   if '$server_type' == 'snell' then
      Thread.new{
      if Value['proxies'][$count].key?('obfs-opts') then
         if Value['proxies'][$count]['obfs-opts'].key?('mode') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_snell=' + (Value['proxies'][$count]['obfs-opts']['mode'].to_s))
         else
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_snell=none')
         end
         if Value['proxies'][$count]['obfs-opts'].key?('host') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'host=' + (Value['proxies'][$count]['obfs-opts']['host'].to_s ))
         end
      end
      }.join
      
      Thread.new{
      if Value['proxies'][$count].key?('psk') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'psk=' + (Value['proxies'][$count]['psk'].to_s))
      end
      }.join
      
      Thread.new{
      if Value['proxies'][$count].key?('version') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'snell_version=' + (Value['proxies'][$count]['version'].to_s))
      end
      }.join
   end;

   if '$server_type' == 'socks5' or '$server_type' == 'http' then
      Thread.new{
      if Value['proxies'][$count].key?('username') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'auth_name=' + (Value['proxies'][$count]['username'].to_s ))
      end
      }.join
      
      Thread.new{
      if Value['proxies'][$count].key?('password') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'auth_pass=' + (Value['proxies'][$count]['password'].to_s ))
      end
      }.join
      
      Thread.new{
      #tls
      if Value['proxies'][$count].key?('tls') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'tls=' + (Value['proxies'][$count]['tls'].to_s))
      end
      }.join
      
      Thread.new{
      #skip-cert-verify
      if Value['proxies'][$count].key?('skip-cert-verify') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'skip_cert_verify=' + (Value['proxies'][$count]['skip-cert-verify'].to_s))
      end
      }.join

      Thread.new{
      #http-headers:
      if Value['proxies'][$count].key?('headers') then
         system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'http_headers')
         Value['proxies'][$count]['headers'].keys.each{
         |v|
            system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'http_headers=' + (v.to_s + ': '+ Value['proxies'][$count]['headers'][v].to_s ))
         }
      end
      }.join

      Thread.new{
      #fingerprint
      if Value['proxies'][$count].key?('fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fingerprint=' + (Value['proxies'][$count]['fingerprint'].to_s))
      end
      }.join
   else
      Thread.new{
      if Value['proxies'][$count].key?('password') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'password=' + (Value['proxies'][$count]['password'].to_s ))
      end
      }.join
	end;
   if '$server_type' == 'http' or '$server_type' == 'trojan' then
      Thread.new{
      if Value['proxies'][$count].key?('sni') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'sni=' + (Value['proxies'][$count]['sni'].to_s ))
      end
      }.join
   end;
   if '$server_type' == 'trojan' then
      Thread.new{
      #alpn
      if Value['proxies'][$count].key?('alpn') then
      system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'alpn')
      Value['proxies'][$count]['alpn'].each{
      |x|
      system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'alpn=' + (x.to_s ))
      }
      end
      }.join
      
      Thread.new{
      #grpc-service-name
      if Value['proxies'][$count].key?('grpc-opts') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_trojan=grpc')
         if Value['proxies'][$count]['grpc-opts'].key?('grpc-service-name') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'grpc_service_name=' + (Value['proxies'][$count]['grpc-opts']['grpc-service-name'].to_s ))
         end
      end
      }.join
      
      Thread.new{
      if Value['proxies'][$count].key?('ws-opts') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'obfs_trojan=ws')
         #trojan_ws_path
         if Value['proxies'][$count]['ws-opts'].key?('path') then
            system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'trojan_ws_path=' + (Value['proxies'][$count]['ws-opts']['path'].to_s ))
         end
         #trojan_ws_headers
         if Value['proxies'][$count]['ws-opts'].key?('headers') then
            system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'trojan_ws_headers')
            Value['proxies'][$count]['ws-opts']['headers'].keys.each{
            |v|
               system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'trojan_ws_headers=' + (v.to_s + ': '+ Value['proxies'][$count]['ws-opts']['headers'][v].to_s ))
            }
         end
      end
      }.join
      
      Thread.new{
      #skip-cert-verify
      if Value['proxies'][$count].key?('skip-cert-verify') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'skip_cert_verify=' + (Value['proxies'][$count]['skip-cert-verify'].to_s))
      end
      }.join

      Thread.new{
      #fingerprint
      if Value['proxies'][$count].key?('fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'fingerprint=' + (Value['proxies'][$count]['fingerprint'].to_s))
      end
      }.join

      Thread.new{
      #client_fingerprint
      if Value['proxies'][$count].key?('client-fingerprint') then
         system('uci', '-q', 'set', ENV['OC_UCI_PREFIX'] + 'client_fingerprint=' + (Value['proxies'][$count]['client-fingerprint'].to_s))
      end
      }.join
   end;
   
   rescue Exception => e
   puts '${LOGTIME} Error: Resolve Proxies Failed,【${CONFIG_NAME} - ${server_type} - ${server_name}: ' + e.message + '】'
   end
   " 2>/dev/null >> $LOG_FILE &
   

   #加入策略组
   OC_UCI_PREFIX="$OC_UCI_PREFIX" ruby -ryaml -E UTF-8 -e "
      Thread.new{
      begin
         Value = ${group_hash};
         #proxy
         system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'groups');
         Value['proxy-groups'].each{
         |x|
         if x.key?('proxies') then
            x['proxies'].each{
            |y|
            if y == '$server_name' then
               system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'groups=' + (x['name'] ))
               break
            end
            }
         end
         };;
         #relay
         system('uci', '-q', 'delete', ENV['OC_UCI_PREFIX'] + 'relay_groups');
         Value['proxy-groups'].each{
         |x|
         if x['type'] == 'relay' and x.key?('proxies') then
            x['proxies'].each{
            |y|
            if y == '$server_name' then
               system('uci', '-q', 'add_list', ENV['OC_UCI_PREFIX'] + 'relay_groups=' + (x['name'] + '#relay#' + x['proxies'].index('$server_name') ))
               break
            end
            }
         end
         };
      rescue Exception => e
      puts '${LOGTIME} Error: Resolve Proxies Failed,【${CONFIG_NAME} - ${server_type} - ${server_name}: ' + e.message + '】'
      end
      }.join;
      " 2>/dev/null >> $LOG_FILE &
   let count++
done 2>/dev/null

wait
uci commit openclash
LOG_OUT "Config File【$CONFIG_NAME】Read Successful!"
sleep 3
SLOG_CLEAN
rm -rf /tmp/match_servers.list 2>/dev/null
rm -rf /tmp/yaml_other_group.yaml 2>/dev/null
del_lock