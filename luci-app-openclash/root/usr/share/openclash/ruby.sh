#!/bin/sh

ruby_read()
{
local Value RUBY_YAML_PARSE
if [ -z "$1" ] || [ -z "$2" ]; then
	return
fi
# Pass the file path via ENV so it is never interpolated into Ruby source
RUBY_YAML_PARSE="Thread.new{Value = YAML.safe_load(File.read(ENV['OC_YAML_PATH'])); puts Value$2}.join"
if [ -n "$(echo "$2" |grep '.to_yaml' 2>/dev/null)" ]; then
   OC_YAML_PATH="$1" ruby -ryaml -E UTF-8 -e "$RUBY_YAML_PARSE" 2>/dev/null |sed '1d' 2>/dev/null
else
   OC_YAML_PATH="$1" ruby -ryaml -E UTF-8 -e "$RUBY_YAML_PARSE" 2>/dev/null
fi
}

#数组覆盖
ruby_cover()
{
local Value Value_1 RUBY_YAML_PARSE
if [ -z "$1" ] || [ -z "$2" ]; then
	return
fi
RUBY_YAML_PARSE="Thread.new{Value = YAML.safe_load(File.read(ENV['OC_YAML_PATH'])); if File::exist?(ENV['OC_YAML_PATH2']) then Value_1 = YAML.safe_load(File.read(ENV['OC_YAML_PATH2'])); if not ENV['OC_YAML_KEY'].empty? then Value$2=Value_1[ENV['OC_YAML_KEY']]; else Value$2=Value_1 end else if not ENV['OC_YAML_KEY'].empty? then Value.delete(ENV['OC_YAML_KEY']); end; end; File.open(ENV['OC_YAML_PATH'],'w') {|f| YAML.dump(Value, f)}}.join"
OC_YAML_PATH="$1" OC_YAML_PATH2="$3" OC_YAML_KEY="$4" ruby -ryaml -E UTF-8 -e "$RUBY_YAML_PARSE" 2>/dev/null
}

ruby_read_hash_arr()
{
local Value RUBY_YAML_PARSE
if [ -z "$1" ] || [ -z "$2" ]; then
	return
fi
RUBY_YAML_PARSE="Thread.new{Value = YAML.safe_load(File.read(ENV['OC_YAML_PATH'])); Value$2.each do |i| puts i$3 end}.join"
OC_YAML_PATH="$1" ruby -ryaml -E UTF-8 -e "$RUBY_YAML_PARSE" 2>/dev/null
}