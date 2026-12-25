#!/bin/sh
. /lib/functions.sh
. /usr/share/openclash/ruby.sh
. /usr/share/openclash/log.sh

LOGTIME=$(echo $(date "+%Y-%m-%d %H:%M:%S"))
LOG_FILE="/tmp/openclash.log"
urltest_address_mod=$(uci -q get openclash.config.urltest_address_mod || echo 0)

yml_other_set()
{
   config_load "openclash"
   local fake_ip="$(echo "${12}" |awk -F '/' '{print $1}')"
   OC_YAML_PATH="$3" OC_FAKE_IP="$fake_ip" OC_URLTEST_ADDRESS_MOD="$urltest_address_mod" OC_LOGTIME="$LOGTIME" OC_ARG1="$1" OC_ARG2="$2" OC_ARG3="$3" OC_ARG4="$4" OC_ARG5="$5" OC_ARG6="$6" OC_ARG7="$7" OC_ARG8="$8" OC_ARG9="$9" OC_ARG10="${10}" OC_ARG11="${11}" OC_ARG12="${12}" ruby -ryaml -E UTF-8 -e "
   Value = nil
   begin
      Value = YAML.safe_load(File.read(ENV['OC_YAML_PATH']));
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Load File Failed,【' + e.message + '】';
   end;

   begin
   Thread.new{
      if ENV['OC_ARG4'] == '1' then
         Value['rules']=Value['rules'].to_a.insert(0,
         'DOMAIN-SUFFIX,awesome-hd.me,DIRECT',
         'DOMAIN-SUFFIX,broadcasthe.net,DIRECT',
         'DOMAIN-SUFFIX,chdbits.co,DIRECT',
         'DOMAIN-SUFFIX,classix-unlimited.co.uk,DIRECT',
         'DOMAIN-SUFFIX,empornium.me,DIRECT',
         'DOMAIN-SUFFIX,gazellegames.net,DIRECT',
         'DOMAIN-SUFFIX,hdchina.org,DIRECT',
         'DOMAIN-SUFFIX,hdsky.me,DIRECT',
         'DOMAIN-SUFFIX,icetorrent.org,DIRECT',
         'DOMAIN-SUFFIX,jpopsuki.eu,DIRECT',
         'DOMAIN-SUFFIX,keepfrds.com,DIRECT',
         'DOMAIN-SUFFIX,madsrevolution.net,DIRECT',
         'DOMAIN-SUFFIX,m-team.cc,DIRECT',
         'DOMAIN-SUFFIX,nanyangpt.com,DIRECT',
         'DOMAIN-SUFFIX,ncore.cc,DIRECT',
         'DOMAIN-SUFFIX,open.cd,DIRECT',
         'DOMAIN-SUFFIX,ourbits.club,DIRECT',
         'DOMAIN-SUFFIX,passthepopcorn.me,DIRECT',
         'DOMAIN-SUFFIX,privatehd.to,DIRECT',
         'DOMAIN-SUFFIX,redacted.ch,DIRECT',
         'DOMAIN-SUFFIX,springsunday.net,DIRECT',
         'DOMAIN-SUFFIX,tjupt.org,DIRECT',
         'DOMAIN-SUFFIX,totheglory.im,DIRECT',
         'DOMAIN-SUFFIX,smtp,DIRECT',
         'DOMAIN-KEYWORD,announce,DIRECT',
         'DOMAIN-KEYWORD,torrent,DIRECT',
         'DOMAIN-KEYWORD,tracker,DIRECT'
         );
         match_group=Value['rules'].grep(/(MATCH|FINAL)/)[0];
         if not match_group.nil? then
            common_port_group=match_group.split(',')[2] or common_port_group=match_group.split(',')[1];
            if not common_port_group.nil? then
               ruby_add_index = Value['rules'].index(Value['rules'].grep(/(MATCH|FINAL)/).first);
               ruby_add_index ||= -1;
               Value['rules']=Value['rules'].to_a.insert(ruby_add_index,
               'PROCESS-NAME,aria2c,DIRECT',
               'PROCESS-NAME,BitComet,DIRECT',
               'PROCESS-NAME,fdm,DIRECT',
               'PROCESS-NAME,NetTransport,DIRECT',
               'PROCESS-NAME,qbittorrent,DIRECT',
               'PROCESS-NAME,Thunder,DIRECT',
               'PROCESS-NAME,transmission-daemon,DIRECT',
               'PROCESS-NAME,transmission-qt,DIRECT',
               'PROCESS-NAME,uTorrent,DIRECT',
               'PROCESS-NAME,WebTorrent,DIRECT',
               'PROCESS-NAME,aria2c,DIRECT',
               'PROCESS-NAME,fdm,DIRECT',
               'PROCESS-NAME,Folx,DIRECT',
               'PROCESS-NAME,NetTransport,DIRECT',
               'PROCESS-NAME,qbittorrent,DIRECT',
               'PROCESS-NAME,Thunder,DIRECT',
               'PROCESS-NAME,Transmission,DIRECT',
               'PROCESS-NAME,transmission,DIRECT',
               'PROCESS-NAME,uTorrent,DIRECT',
               'PROCESS-NAME,WebTorrent,DIRECT',
               'PROCESS-NAME,WebTorrent Helper,DIRECT',
               'PROCESS-NAME,v2ray,DIRECT',
               'PROCESS-NAME,ss-local,DIRECT',
               'PROCESS-NAME,ssr-local,DIRECT',
               'PROCESS-NAME,ss-redir,DIRECT',
               'PROCESS-NAME,ssr-redir,DIRECT',
               'PROCESS-NAME,ss-server,DIRECT',
               'PROCESS-NAME,trojan-go,DIRECT',
               'PROCESS-NAME,xray,DIRECT',
               'PROCESS-NAME,hysteria,DIRECT',
               'PROCESS-NAME,UUBooster,DIRECT',
               'PROCESS-NAME,uugamebooster,DIRECT',
               'DST-PORT,80,' + common_port_group,
               'DST-PORT,443,' + common_port_group,
               'DST-PORT,22,' + common_port_group
               );
            end;
         end
         Value['rules'].to_a.collect!{|x|x.to_s.gsub(/(^MATCH.*|^FINAL.*)/, 'MATCH,DIRECT')};
      end;
   }.join;
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Set BT/P2P DIRECT Rules Failed,【' + e.message + '】';
   end;
   
   begin
   Thread.new{
      # OC_ARG10 (enable_meta_core) is a 0/1 flag, so the former
      # `!= '2'` test was always true; the router_self_proxy gate suffices.
      if ENV['OC_ARG6'] == '0' then
         if Value.has_key?('rules') and not Value['rules'].to_a.empty? then
            if Value['rules'].to_a.grep(/SRC-IP-CIDR,#{Regexp.escape(ENV['OC_FAKE_IP'])}/).empty? then
               Value['rules']=Value['rules'].to_a.insert(0,'SRC-IP-CIDR,' + ENV['OC_ARG12'] + ',DIRECT');
            end
            if Value['rules'].to_a.grep(/SRC-IP-CIDR,#{Regexp.escape(ENV['OC_ARG7'])}/).empty? and not ENV['OC_ARG7'].empty? then
               Value['rules']=Value['rules'].to_a.insert(0,'SRC-IP-CIDR,' + ENV['OC_ARG7'] + '/32,DIRECT');
            end;
         else
            Value['rules'] = ['SRC-IP-CIDR,' + ENV['OC_ARG12'] + ',DIRECT', 'SRC-IP-CIDR,' + ENV['OC_ARG7'] + '/32,DIRECT'];
         end;
      elsif Value.has_key?('rules') and not Value['rules'].to_a.empty? then
         Value['rules'].delete('SRC-IP-CIDR,' + ENV['OC_ARG12'] + ',DIRECT');
         Value['rules'].delete('SRC-IP-CIDR,' + ENV['OC_ARG7'] + '/32,DIRECT');
      end;
   }.join;
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Set Router Self Proxy Rule Failed,【' + e.message + '】';
   end

   begin
   Thread.new{
      if File::exist?('/tmp/yaml_groups.yaml') or File::exist?('/tmp/yaml_servers.yaml') then
         if File::exist?('/tmp/yaml_groups.yaml') then
            Value_1 = YAML.safe_load(File.read('/tmp/yaml_groups.yaml'));
            if Value.has_key?('proxy-groups') and not Value['proxy-groups'].to_a.empty? then
               Value['proxy-groups'] = Value['proxy-groups'] + Value_1;
               Value['proxy-groups'] = Value['proxy-groups'].uniq;
            else
               Value['proxy-groups'] = Value_1;
            end;
         end;
         if File::exist?('/tmp/yaml_servers.yaml') then
            Value_2 = YAML.safe_load(File.read('/tmp/yaml_servers.yaml'));
            if Value.has_key?('proxies') and not Value['proxies'].to_a.empty? then
               Value['proxies'] = Value['proxies'] + Value_2['proxies'];
               Value['proxies'] = Value['proxies'].uniq;
            else
               Value['proxies']=Value_2['proxies'];
            end
         end;
      end;
   }.join;
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Game Proxy Merge Failed,【' + e.message + '】';
   end;

   begin
   Thread.new{
   if ENV['OC_ARG2'] == '1' then
   #script
      if ENV['OC_ARG10'] != '1' then
         for i in ['/etc/openclash/custom/openclash_custom_rules.list','/etc/openclash/custom/openclash_custom_rules_2.list'] do
            if File::exist?(i) then
               Value_1 = YAML.safe_load(File.read(i));
               if Value_1 != false then
                  if Value_1.class.to_s == 'Hash' then
                     if Value_1['script'] and Value_1['script'].class.to_s == 'Hash' then
                        if Value.key?('script') and not Value_1['script'].to_a.empty? then
                           if Value['script'].key?('code') and Value_1['script'].key?('code') and (Value['script']['code'] || "") != "" and (Value_1['script']['code'] || "") != "" then
                              if not (Value['script']['code'] || "").include?('def main(ctx, metadata):') then
                                 Value['script']['code'] = Value_1['script']['code'];
                              else
                                 if i == '/etc/openclash/custom/openclash_custom_rules.list' then
                                    if not (Value_1['script']['code'] || "").include?('def main(ctx, metadata):') then
                                       Value['script']['code'].gsub!('def main(ctx, metadata):', \"def main(ctx, metadata):\n\" + Value_1['script']['code']);
                                    else
                                       Value['script']['code'].gsub!('def main(ctx, metadata):', Value_1['script']['code']);
                                    end;
                                 else
                                    insert_index = Value['script']['code'].index(/ctx.geoip/);
                                    insert_index ||= Value['script']['code'].rindex(/return/);
                                    insert_index ||= -1;
                                    if insert_index != -1 then
                                       insert_index  = (Value['script']['code'].rindex(\"\n\", insert_index) || insert_index - 1) + 1;
                                    end
                                    if not (Value_1['script']['code'] || "").include?('def main(ctx, metadata):') then
                                       Value['script']['code'].insert(insert_index, Value_1['script']['code'] || "");
                                    else
                                       Value['script']['code'].insert(insert_index, (Value_1['script']['code'] || "").gsub('def main(ctx, metadata):', ''));
                                    end;
                                 end;
                              end;
                           elsif Value_1['script'].key?('code') then
                              Value['script']['code'] = Value_1['script']['code'];
                           end;
                           if Value['script'].key?('shortcuts') and Value_1['script'].key?('shortcuts') and not Value_1['script']['shortcuts'].to_a.empty? then
                              Value['script']['shortcuts'].merge!(Value_1['script']['shortcuts']);
                           elsif Value_1['script'].key?('shortcuts') and not Value_1['script']['shortcuts'].to_a.empty? then
                              Value['script']['shortcuts'] = Value_1['script']['shortcuts'];
                           end;
                        else
                           Value['script'] = Value_1['script'];
                        end;
                     end;
                  end;
               end;
            end;
         end;
      end;
   #rules
      if Value.has_key?('rules') and not Value['rules'].to_a.empty? then
         if File::exist?('/etc/openclash/custom/openclash_custom_rules.list') then
            Value_1 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules.list'));
            if Value_1 != false then
               if Value_1.class.to_s == 'Hash' then
                  if not Value_1['rules'].to_a.empty? and Value_1['rules'].class.to_s == 'Array' then
                     Value_2 = Value_1['rules'].to_a.reverse!;
                  end;
               elsif Value_1.class.to_s == 'Array' then
                  Value_2 = Value_1.reverse!;
               end;
               if defined? Value_2 then
                  Value_2.each{|x|
                     if ENV['OC_ARG10'] != '1' then
                        if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                           puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                           next
                        end;
                     end;
                     Value['rules'].insert(0,x);
                  };
                  Value['rules'] = Value['rules'].uniq;
               end;
            end;
         end;
         if File::exist?('/etc/openclash/custom/openclash_custom_rules_2.list') then
            Value_3 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules_2.list'));
            if Value_3 != false then
               if Value['rules'].grep(/GEOIP/)[0].nil? or Value['rules'].grep(/GEOIP/)[0].empty? then
                  ruby_add_index = Value['rules'].index(Value['rules'].grep(/DST-PORT,80/).last);
                  ruby_add_index ||= Value['rules'].index(Value['rules'].grep(/(MATCH|FINAL)/).first);
               else
                  ruby_add_index = Value['rules'].index(Value['rules'].grep(/GEOIP/).first);
               end;
               ruby_add_index ||= -1;
               if Value_3.class.to_s == 'Hash' then
                  if not Value_3['rules'].to_a.empty? and Value_3['rules'].class.to_s == 'Array' then
                     Value_4 = Value_3['rules'].to_a.reverse!;
                  end;
               elsif Value_3.class.to_s == 'Array' then
                  Value_4 = Value_3.reverse!;
               end;
               if defined? Value_4 then
                  if ruby_add_index == -1 then
                     Value_4 = Value_4.reverse!;
                  end;
                  Value_4.each{|x|
                     if ENV['OC_ARG10'] != '1' then
                        if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                           puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                           next
                        end;
                     end;
                     Value['rules'].insert(ruby_add_index,x);
                  };
                  Value['rules'] = Value['rules'].uniq;
               end;
            end;
         end;
      else
         if File::exist?('/etc/openclash/custom/openclash_custom_rules.list') then
            Value_1 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules.list'));
            if Value_1 != false then
               if Value_1.class.to_s == 'Hash' then
                 if not Value_1['rules'].to_a.empty? and Value_1['rules'].class.to_s == 'Array' then
                     to_del = []
                     Value_1['rules'].each{|x|
                     if ENV['OC_ARG10'] != '1' then
                        if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                           puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                           to_del << x
                        end;
                     end;
                     };
                     to_del.each{|r| Value_1['rules'].delete(r)}
                    Value['rules'] = Value_1['rules'];
                    Value['rules'] = Value['rules'].uniq;
                 end;
               elsif Value_1.class.to_s == 'Array' then
                  to_del = []
                  Value_1.each{|x|
                  if ENV['OC_ARG10'] != '1' then
                     if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                        puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                        to_del << x
                     end;
                  end;
                  };
                  to_del.each{|r| Value_1.delete(r)}
                  Value['rules'] = Value_1;
                  Value['rules'] = Value['rules'].uniq;
               end;
            end;
         end;
         if File::exist?('/etc/openclash/custom/openclash_custom_rules_2.list') then
            Value_2 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules_2.list'));
            if Value_2 != false then
               if Value['rules'].to_a.empty? then
                  if Value_2.class.to_s == 'Hash' then
                     if not Value_2['rules'].to_a.empty? and Value_2['rules'].class.to_s == 'Array' then
                        to_del = []
                        Value_2['rules'].each{|x|
                        if ENV['OC_ARG10'] != '1' then
                           if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                              puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                              to_del << x
                           end;
                        end;
                        };
                        to_del.each{|r| Value_2['rules'].delete(r)}
                        Value['rules'] = Value_2['rules'];
                        Value['rules'] = Value['rules'].uniq;
                     end;
                  elsif Value_2.class.to_s == 'Array' then
                     to_del = []
                     Value_2.each{|x|
                     if ENV['OC_ARG10'] != '1' then
                        if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                           puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                           to_del << x
                        end;
                     end;
                     };
                     to_del.each{|r| Value_2.delete(r)}
                     Value['rules'] = Value_2;
                     Value['rules'] = Value['rules'].uniq;
                  end;
               else
                  if Value['rules'].grep(/GEOIP/)[0].nil? or Value['rules'].grep(/GEOIP/)[0].empty? then
                     ruby_add_index = Value['rules'].index(Value['rules'].grep(/DST-PORT,80/).last);
                     ruby_add_index ||= Value['rules'].index(Value['rules'].grep(/(MATCH|FINAL)/).first);
                  else
                     ruby_add_index = Value['rules'].index(Value['rules'].grep(/GEOIP/).first);
                  end;
                  ruby_add_index ||= -1;
                  if Value_2.class.to_s == 'Hash' then
                    if not Value_2['rules'].to_a.empty? and Value_2['rules'].class.to_s == 'Array' then
                       Value_3 = Value_2['rules'].to_a.reverse!;
                    end;
                  elsif Value_2.class.to_s == 'Array' then
                     Value_3 = Value_2.reverse!;
                  end;
                  if defined? Value_3 then
                     if ruby_add_index == -1 then
                        Value_3 = Value_3.reverse!;
                     end
                     Value_3.each{|x|
                        if ENV['OC_ARG10'] != '1' then
                           if x =~ /(^GEOSITE,|^AND,|^OR,|^NOT,|^IP-SUFFIX,|^SRC-IP-SUFFIX,|^IN-TYPE,|^SUB-RULE,|PORT,[0-9]+\/+|PORT,[0-9]+-+)/ or x.split(',')[-1] == 'tcp' or x.split(',')[-1] == 'udp' then
                              puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【' + x + '】'
                              next
                           end;
                        end;
                        Value['rules'].insert(ruby_add_index,x);
                     };
                     Value['rules'] = Value['rules'].uniq;
                  end;
               end;
            end;
         end;
      end;
   #SUB-RULE
      if Value.has_key?('sub-rules') and not Value['sub-rules'].to_a.empty? then
         if File::exist?('/etc/openclash/custom/openclash_custom_rules.list') then
            Value_1 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules.list'));
            if Value_1 != false then
               if Value_1.class.to_s == 'Hash' then
                  if not Value_1['sub-rules'].to_a.empty? and Value_1['sub-rules'].class.to_s == 'Hash' then
                     if ENV['OC_ARG10'] == '1' then
                        Value['sub-rules'] = Value['sub-rules'].merge!(Value_1['sub-rules']);
                     else
                        puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【sub-rules】'
                     end;
                  end;
               end;
            end;
         end;
         if File::exist?('/etc/openclash/custom/openclash_custom_rules_2.list') then
            Value_2 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules_2.list'));
            if Value_2 != false then
               if Value_2.class.to_s == 'Hash' then
                  if not Value_2['sub-rules'].to_a.empty? and Value_2['sub-rules'].class.to_s == 'Hash' then
                     if ENV['OC_ARG10'] == '1' then
                        Value['sub-rules'] = Value['sub-rules'].merge!(Value_2['sub-rules']);
                     else
                        puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【sub-rules】'
                     end;
                  end;
               end;
            end;
         end;
      else
         if File::exist?('/etc/openclash/custom/openclash_custom_rules.list') then
            Value_1 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules.list'));
            if Value_1 != false then
               if Value_1.class.to_s == 'Hash' then
                  if not Value_1['sub-rules'].to_a.empty? and Value_1['sub-rules'].class.to_s == 'Hash' then
                     if ENV['OC_ARG10'] == '1' then
                        Value['sub-rules'] = Value_1['sub-rules'];
                     else
                        puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【sub-rules】'
                     end;
                  end;
               end;
            end;
         end;
         if File::exist?('/etc/openclash/custom/openclash_custom_rules_2.list') then
            Value_2 = YAML.safe_load(File.read('/etc/openclash/custom/openclash_custom_rules_2.list'));
            if Value_2 != false then
               if Value_2.class.to_s == 'Hash' then
                  if not Value_2['sub-rules'].to_a.empty? and Value_2['sub-rules'].class.to_s == 'Hash' then
                     if ENV['OC_ARG10'] == '1' then 
                        Value['sub-rules'] = Value_2['sub-rules'];
                     else
                        puts ENV['OC_LOGTIME'] + ' Warning: Skip the Custom Rule that Core not Support【sub-rules】'
                     end;
                  end;
               end;
            end;
         end;
      end;
   end;
   }.join;
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Set Custom Rules Failed,【' + e.message + '】';
   end;

   #loop prevent
   begin
   Thread.new{
      if Value.has_key?('rules') and not Value['rules'].to_a.empty? then
         if Value['rules'].to_a.grep(/(?=.*#{Regexp.escape(ENV['OC_FAKE_IP'])})(?=.*REJECT)/).empty? then
            Value['rules']=Value['rules'].to_a.insert(0,'IP-CIDR,' + ENV['OC_ARG12'] + ',REJECT,no-resolve');
         end;
         if Value['rules'].to_a.grep(/DST-PORT,#{Regexp.escape(ENV['OC_ARG8'])},REJECT/).empty? then
            Value['rules']=Value['rules'].to_a.insert(0,'DST-PORT,' + ENV['OC_ARG8'] + ',REJECT');
         end;
         if Value['rules'].to_a.grep(/DST-PORT,#{Regexp.escape(ENV['OC_ARG9'])},REJECT/).empty? then
            Value['rules']=Value['rules'].to_a.insert(0,'DST-PORT,' + ENV['OC_ARG9'] + ',REJECT');
         end;
      else
         Value['rules']=['IP-CIDR,' + ENV['OC_ARG12'] + ',REJECT,no-resolve','DST-PORT,' + ENV['OC_ARG8'] + ',REJECT','DST-PORT,' + ENV['OC_ARG9'] + ',REJECT'];
      end;
   }.join;
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Set Loop Protect Rules Failed,【' + e.message + '】';
   end;

   #修改测速地址
   begin
   Thread.new{
      if ENV['OC_URLTEST_ADDRESS_MOD'] != '0' then
         if Value.key?('proxy-groups') then
            Value['proxy-groups'].each{
            |x|
            if x['url'] and x['url'] != ENV['OC_URLTEST_ADDRESS_MOD'] then
               x['url']=ENV['OC_URLTEST_ADDRESS_MOD'];
            end;
            };
         end;
      end;
   }.join;
   rescue Exception => e
      puts ENV['OC_LOGTIME'] + ' Error: Edit Speedtest URL Failed,【' + e.message + '】';
   ensure
      File.open(ENV['OC_YAML_PATH'],'w') {|f| YAML.dump(Value, f)} if Value
   end" 2>/dev/null >> $LOG_FILE
}

yml_other_set "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "${10}" "${11}" "${12}"
