
local NXFS = require "nixio.fs"
local SYS  = require "luci.sys"
local HTTP = require "luci.http"
local DISP = require "luci.dispatcher"
local UTIL = require "luci.util"
local fs = require "luci.openclash"
local PCDATA = require("luci.xml").pcdata
local uci = require("luci.model.uci").cursor()
local CHIF = "0"

-- The ucode bridge (luci/ucodebridge.lua) does not expose `tostring` inside
-- bridged Lua code; keep a fallback so this page renders on both engines.
local tostring = tostring or function(v)
	if v == nil then return "nil" end
	local t = type(v)
	if t == "string" then return v end
	if t == "number" then return string.format("%.14g", v) end
	if t == "boolean" then return v and "true" or "false" end
	return t
end

font_green = [[<b style=color:green>]]
font_off = [[</b>]]
bold_on  = [[<strong>]]
bold_off = [[</strong>]]
align_mid = [[<p align="center">]]
align_mid_off = [[</p>]]

-- Ensure an active config exists, called after uploading or removing a
-- config file. When the current config_path is unset, points at the file
-- just touched, or no longer exists on disk, re-point it at the first
-- available config (falling back to config.yaml).
function default_config_set(f)
	local cf = uci:get("openclash", "config", "config_path")
	if cf == "/etc/openclash/config/"..f or not cf or cf == "" or not fs.isfile(cf) then
		-- An upload that already left config_path pointing at the new
		-- file needs no re-pointing.
		if CHIF == "1" and cf == "/etc/openclash/config/"..f then
			return
		end
		local fis = fs.glob("/etc/openclash/config/*")[1]
		if fis ~= nil then
			local fcf = fs.basename(fis)
			if fcf then
				uci:set("openclash", "config", "config_path", "/etc/openclash/config/"..fcf)
				uci:commit("openclash")
			end
		else
			uci:set("openclash", "config", "config_path", "/etc/openclash/config/config.yaml")
			uci:commit("openclash")
		end
	end
end

-- Reject tar archives that would escape the extraction directory
-- (absolute paths, ".." components) or plant links (tar-slip).
-- Returns true only if every member is a safe relative regular path.
function tar_safe(archive)
	-- A missing or unreadable archive lists nothing, which would pass the
	-- member checks below vacuously.
	if not fs.isfile(archive) then return false end
	-- List names only: the field count of a verbose listing differs between
	-- tar implementations, and a member name may contain spaces.
	local f = io.popen("tar -tzf " .. fs.shq(archive) .. " 2>/dev/null", "r")
	if not f then return false end
	for entry in f:lines() do
		local line = entry:gsub("%s+$", "")
		if line:sub(1, 1) == "/" or line:find("..", 1, true) then
			f:close(); return false
		end
	end
	f:close()
	-- Only the verbose listing reveals the entry type: l/h = link
	local v = io.popen("tar -tvzf " .. fs.shq(archive) .. " 2>/dev/null", "r")
	if not v then return false end
	for entry in v:lines() do
		local t = entry:sub(1, 1)
		if t == "l" or t == "h" then
			v:close(); return false
		end
	end
	v:close()
	return true
end

ful = SimpleForm("upload", translate("Config Manage"), nil)
ful.reset = false
ful.submit = false

sul =ful:section(SimpleSection, "")
o = sul:option(FileUpload, "")
o.template = "openclash/upload"
um = sul:option(DummyValue, "", nil)
um.template = "openclash/dvalue"

local dir, fd, clash, upfile
-- Upload staging state, held outside the file handler because it has to
-- survive the per-chunk invocations. fp is the resolved upload type, target
-- the final path, tmpfile the staged copy, written the bytes emitted so far
-- and expected the size the multipart part declared.
local fp, target, tmpfile, written, expected
clash = "/etc/openclash/clash"
dir = "/etc/openclash/config/"
bakck_dir="/etc/openclash/backup"
core_dir="/etc/openclash/core/core/"
backup_dir="/tmp/"
create_bakck_dir=fs.mkdir(bakck_dir)

HTTP.setfilehandler(
	function(meta, chunk, eof)
		-- Resolve the upload type once. The select precedes the file input in
		-- the form, so the field is available when the first part arrives;
		-- re-reading it on every chunk only re-enters the request parser for a
		-- value that cannot change mid-upload.
		if not fp then
			fp = HTTP.formvalue("file_type")
		end
		if not fd then
			if not meta then return end

			-- Sanitize the uploaded file name: basename only, strict charset
			-- (blocks path traversal and shell metacharacters)
			upfile = tostring(meta.file or ""):match("([^/\\]+)$") or ""
			if not fs.is_safe_name(upfile) then
				upfile = nil
				um.value = translate("upload file error.")
				return
			end

			if fp == "config" then
				target = dir .. upfile
			elseif fp == "clash" or fp == "clash_tun" or fp == "clash_meta" then
				create_core_dir=fs.mkdir(core_dir)
				target = core_dir .. upfile
			elseif fp == "backup-file" then
				target = backup_dir .. upfile
			end

			if not target then
				um.value = translate("upload file error.")
				return
			end

			-- Stage into a sibling ".part" file and promote it only once the
			-- whole body has arrived and verified. Opening the destination
			-- directly with "w" truncates it before a single byte is confirmed,
			-- so a short write or a dropped connection left a half-written file
			-- on disk that the page still reported as saved. The staging file
			-- lives beside the target because rename(2) cannot cross devices.
			expected = tonumber(meta.size)
			tmpfile = target .. ".part"
			if meta and chunk then fd = nixio.open(tmpfile, "w") end

			if not fd then
				um.value = translate("upload file error.")
				return
			end
			written = 0
		end
		if chunk and fd then
			-- nixio's write is a single write(2) and may emit fewer bytes than
			-- asked for. Retry the remainder rather than dropping the tail.
			local off = 1
			while off <= #chunk do
				local n = fd:write(chunk:sub(off))
				if not n or n <= 0 then
					fd:close()
					fd = nil
					if tmpfile then fs.unlink(tmpfile) end
					tmpfile = nil
					um.value = translate("upload file error.")
					return
				end
				off = off + n
			end
			written = written + #chunk
		end
		if eof and fd then
			fd:close()
			fd = nil
			-- Promote the staged file only when the byte count matches the
			-- declared part size. A shortfall means the body was truncated in
			-- transit: discard the staging file and leave whatever was there
			-- before untouched, instead of publishing a partial config.
			if (expected and written ~= expected) or not fs.rename(tmpfile, target) then
				if tmpfile then fs.unlink(tmpfile) end
				tmpfile = nil
				um.value = translate("upload file error.")
				return
			end
			tmpfile = nil
			if fp == "config" then
				CHIF = "1"
				if fs.IsYamlFile(upfile) then
					local yamlbackup="/etc/openclash/backup/" .. upfile
					local c=fs.copy(dir .. upfile,yamlbackup)
					default_config_set(upfile)
				end
				if fs.IsYmlFile(upfile) then
					local ymlname=string.lower(string.sub(upfile,0,-5))
					local ymlbackup="/etc/openclash/backup/".. ymlname .. ".yaml"
					local c=fs.rename(dir .. upfile,"/etc/openclash/config/".. ymlname .. ".yaml")
					local c=fs.copy("/etc/openclash/config/".. ymlname .. ".yaml",ymlbackup)
					local yamlname=ymlname .. ".yaml"
					default_config_set(yamlname)
				end
				um.value = translate("File saved to") .. ' "/etc/openclash/config/"'
			elseif fp == "clash" or fp == "clash_tun" or fp == "clash_meta" then
				if string.lower(string.sub(upfile, -7, -1)) == ".tar.gz" then
					if tar_safe(core_dir .. upfile) then
						os.execute(string.format("tar -C '/etc/openclash/core/core' -xzf '%s' >/dev/null 2>&1", (core_dir .. upfile)))
						fs.unlink(core_dir .. upfile)
						local first = io.popen('ls -1 ' .. fs.shq(core_dir) .. ' 2>/dev/null | head -n 1', "r"):read("*l")
						if first and first ~= "" then
							os.execute(string.format("mv '%s%s' '/etc/openclash/core/%s' >/dev/null 2>&1", core_dir, first, fp))
						end
					else
						um.value = translate("Unsafe Archive Rejected")
						fs.unlink(core_dir .. upfile)
					end
				elseif string.lower(string.sub(upfile, -3, -1)) == ".gz" then
					os.execute(string.format("mv '%s' '/etc/openclash/core/%s.gz' >/dev/null 2>&1", (core_dir .. upfile), fp))
					os.execute("gzip -fd '/etc/openclash/core/%s.gz' >/dev/null 2>&1" %fp)
					fs.unlink("/etc/openclash/core/%s.gz" %fp)
				else
					local first = io.popen('ls -1 ' .. fs.shq(core_dir) .. ' 2>/dev/null | head -n 1', "r"):read("*l")
					if first and first ~= "" then
						os.execute(string.format("mv '%s%s' '/etc/openclash/core/%s' >/dev/null 2>&1", core_dir, first, fp))
					end
				end
				os.execute("chmod 755 /etc/openclash/core/%s >/dev/null 2>&1" %fp)
				os.execute("rm -rf %s >/dev/null 2>&1" %core_dir)
				um.value = translate("File saved to") .. ' "/etc/openclash/core/"'
			elseif fp == "backup-file" then
				if tar_safe(backup_dir .. upfile) then
					os.execute("tar -C '/etc/openclash/' -xzf '%s' >/dev/null 2>&1" % (backup_dir .. upfile))
					os.execute("mv /etc/openclash/openclash /etc/config/openclash >/dev/null 2>&1")
					fs.unlink(backup_dir .. upfile)
					um.value = translate("Backup File Restore Successful!")
				else
					um.value = translate("Unsafe Archive Rejected")
					fs.unlink(backup_dir .. upfile)
				end
			end
			fs.unlink("/tmp/Proxy_Group")
		end
	end
)

if HTTP.formvalue("upload") then
	local f = HTTP.formvalue("ulfile")
	if not f or #f <= 0 then
		um.value = translate("No Specify Upload File")
	end
end

local e,a={}
-- A staging file left behind by an upload whose connection dropped before eof
-- is not a config, so keep it out of the list. The row counter is separate
-- from the glob index so skipping leaves no hole in e for the Table to trip
-- over when a row button resolves e[t].
local n=0
for t,o in ipairs(fs.glob("/etc/openclash/config/*"))do
if not o:match("%.part$") then
a=fs.stat(o)
if a then
n=n+1
e[n]={}
e[n].name=fs.basename(o)
BACKUP_FILE="/etc/openclash/backup/".. e[n].name
if fs.mtime(BACKUP_FILE) then
   e[n].mtime=os.date("%Y-%m-%d %H:%M:%S",fs.mtime(BACKUP_FILE))
else
   e[n].mtime=os.date("%Y-%m-%d %H:%M:%S",a.mtime)
end
if uci:get("openclash", "config", "config_path") and string.sub(uci:get("openclash", "config", "config_path"), 23, -1) == e[n].name then
   e[n].state=translate("Enable")
else
   e[n].state=translate("Disable")
end
e[n].size=fs.filesize(a.size)
e[n].check=translate(fs.config_check(o))
e[n].remove=0
end
end
end

form=SimpleForm("config_file_list",translate("Config File List"))
form.reset=false
form.submit=false
tb=form:section(Table,e)
st=tb:option(DummyValue,"state",translate("State"))
nm=tb:option(DummyValue,"name",translate("Config Alias"))
mt=tb:option(DummyValue,"mtime",translate("Update Time"))
sz=tb:option(DummyValue,"size",translate("Size"))
ck=tb:option(DummyValue,"check",translate("Grammar Check"))
st.template="openclash/cfg_check"
ck.template="openclash/cfg_check"

btnis=tb:option(Button,"switch",translate("Switch Config"))
btnis.template="openclash/other_button"
btnis.render=function(o,t,a)
if not e[t] then return false end
if fs.IsYamlFile(e[t].name) or fs.IsYmlFile(e[t].name) then
a.display=""
else
a.display="none"
end
o.inputstyle="apply"
Button.render(o,t,a)
end
btnis.write=function(a,t)
fs.unlink("/tmp/Proxy_Group")
uci:set("openclash", "config", "config_path", "/etc/openclash/config/"..e[t].name)
uci:commit("openclash")
HTTP.redirect(luci.dispatcher.build_url("admin", "services", "openclash", "config"))
end

btned=tb:option(Button,"edit",translate("Edit"))
btned.render=function(o,t,a)
o.inputstyle="apply"
Button.render(o,t,a)
end
btned.write=function(a,t)
	local file_path = "etc/openclash/config/" .. fs.basename(e[t].name)
	HTTP.redirect(DISP.build_url("admin", "services", "openclash", "other-file-edit", "config", "%s") %file_path)
end

btncp=tb:option(Button,"copy",translate("Copy Config"))
btncp.template="openclash/other_button"
btncp.render=function(o,t,a)
if not e[t] then return false end
if fs.IsYamlFile(e[t].name) or fs.IsYmlFile(e[t].name) then
a.display=""
else
a.display="none"
end
o.inputstyle="apply"
Button.render(o,t,a)
end
btncp.write=function(a,t)
	local num = 1
	while true do
		num = num + 1
		if not fs.isfile("/etc/openclash/config/"..fs.filename(e[t].name).."("..num..")"..".yaml") then
			fs.copy("/etc/openclash/config/"..e[t].name, "/etc/openclash/config/"..fs.filename(e[t].name).."("..num..")"..".yaml")
			break
		end
	end
	HTTP.redirect(luci.dispatcher.build_url("admin", "services", "openclash", "config"))
end

btnrn=tb:option(DummyValue,"/etc/openclash/config/",translate("Rename"))
btnrn.template="openclash/input_rename"
btnrn.rawhtml = true
btnrn.render=function(c,t,a)
c.value = e[t].name
Button.render(c,t,a)
end

btndl = tb:option(Button,"download",translate("Download Config"))
btndl.template="openclash/other_button"
btndl.render=function(e,t,a)
e.inputstyle="remove"
Button.render(e,t,a)
end
btndl.write = function (a,t)
	local sPath, sFile, fd, block
	sPath = "/etc/openclash/config/"..e[t].name
	sFile = NXFS.basename(sPath)
	if fs.isdirectory(sPath) then
		fd = io.popen("tar -C " .. fs.shq(sPath) .. " -cz .", "r")
		sFile = sFile .. ".tar.gz"
	else
		fd = nixio.open(sPath, "r")
	end
	if not fd then
		return
	end
	HTTP.header('Content-Disposition', 'attachment; filename="%s"' % {sFile})
	HTTP.prepare_content("application/octet-stream")
	while true do
		block = fd:read(nixio.const.buffersize)
		if (not block) or (#block ==0) then
			break
		else
			HTTP.write(block)
		end
	end
	fd:close()
	HTTP.close()
end

btndlr = tb:option(Button,"download_run",translate("Download Running Config"))
btndlr.template="openclash/other_button"
btndlr.render=function(c,t,a)
	if nixio.fs.access("/etc/openclash/"..e[t].name)  then
		a.display=""
	else
		a.display="none"
	end
c.inputstyle="remove"
Button.render(c,t,a)
end
btndlr.write = function (a,t)
	local sPath, sFile, fd, block
	sPath = "/etc/openclash/"..e[t].name
	sFile = NXFS.basename(sPath)
	if fs.isdirectory(sPath) then
		fd = io.popen("tar -C " .. fs.shq(sPath) .. " -cz .", "r")
		sFile = sFile .. ".tar.gz"
	else
		fd = nixio.open(sPath, "r")
	end
	if not fd then
		return
	end
	HTTP.header('Content-Disposition', 'attachment; filename="%s"' % {sFile})
	HTTP.prepare_content("application/octet-stream")
	while true do
		block = fd:read(nixio.const.buffersize)
		if (not block) or (#block ==0) then
			break
		else
			HTTP.write(block)
		end
	end
	fd:close()
	HTTP.close()
end

btnrm=tb:option(Button,"remove",translate("Remove"))
btnrm.render=function(e,t,a)
e.inputstyle="reset"
Button.render(e,t,a)
end
btnrm.write=function(a,t)
	fs.unlink("/tmp/Proxy_Group")
	fs.unlink("/etc/openclash/backup/"..fs.basename(e[t].name))
	fs.unlink("/etc/openclash/history/"..fs.filename(e[t].name))
	fs.unlink("/etc/openclash/history/"..fs.filename(e[t].name)..".db")
	fs.unlink("/etc/openclash/"..fs.basename(e[t].name))
	local a=fs.unlink("/etc/openclash/config/"..fs.basename(e[t].name))
	default_config_set(fs.basename(e[t].name))
	if a then table.remove(e,t)end
	HTTP.redirect(DISP.build_url("admin", "services", "openclash","config"))
end

m = SimpleForm("openclash",translate("Config File Edit"))
m.reset = false
m.submit = false

local tab = {
 {user, default}
}

s = m:section(Table, tab)
s.description = align_mid..translate("Support syntax check, press").." "..font_green..bold_on.."F11"..bold_off..font_off.." "..translate("to enter full screen editing mode")..align_mid_off
s.anonymous = true
s.addremove = false

local conf = uci:get("openclash", "config", "config_path")
local dconf = "/usr/share/openclash/res/default.yaml"
if not conf then conf = "/etc/openclash/config/config.yaml" end
local conf_name = fs.basename(conf)
if not conf_name then conf_name = "config.yaml"  end
local sconf = "/etc/openclash/"..conf_name

sev = s:option(TextValue, "user")
sev.description = align_mid..translate("Modify Your Config file:").." "..font_green..bold_on..PCDATA(conf_name)..bold_off..font_off.." "..translate("Here, Except The Settings That Were Taken Over")..align_mid_off
sev.rows = 40
sev.wrap = "off"
sev.cfgvalue = function(self, section)
	return NXFS.readfile(conf) or NXFS.readfile(dconf) or ""
end
sev.write = function(self, section, value)
if (CHIF == "0") then
    value = value:gsub("\r\n?", "\n")
    local old_value = NXFS.readfile(conf)
	  if value ~= old_value then
       NXFS.writefile(conf, value)
    end
end
end

def = s:option(TextValue, "default")
if fs.isfile(sconf) then
	def.description = align_mid..translate("Config File Edited By OpenClash For Running")..align_mid_off
else
	def.description = align_mid..translate("Default Config File With Correct Template")..align_mid_off
end
def.rows = 40
def.wrap = "off"
def.readonly = true
def.cfgvalue = function(self, section)
	return NXFS.readfile(sconf) or NXFS.readfile(dconf) or ""
end
def.write = function(self, section, value)
end

local t = {
    {Commit, Create, Apply}
}

a = m:section(Table, t)

o = a:option(Button, "Commit", " ")
o.inputtitle = translate("Commit Settings")
o.inputstyle = "apply"
o.write = function()
	fs.unlink("/tmp/Proxy_Group")
  uci:commit("openclash")
end

o = a:option(DummyValue, "Create", " ")
o.rawhtml = true
o.template = "openclash/input_file_name"
o.value = "/etc/openclash/config/"

o = a:option(Button, "Apply", " ")
o.inputtitle = translate("Apply Settings")
o.inputstyle = "apply"
o.write = function()
	fs.unlink("/tmp/Proxy_Group")
  uci:set("openclash", "config", "enable", 1)
  uci:commit("openclash")
  SYS.call("/etc/init.d/openclash restart >/dev/null 2>&1 &")
  HTTP.redirect(DISP.build_url("admin", "services", "openclash"))
end

m:append(Template("openclash/config_editor"))

return ful , form , m
