#!/bin/sh
# Best-effort advisory locking for the OpenClash helper scripts.
#
# Usage (in the calling script, before set_lock is invoked):
#   OC_LOCK_FILE="/tmp/lock/openclash_foo.lock"
#   . /usr/share/openclash/openclash_lock.sh
#   set_lock     # bounded blocking claim; 0 = held, 1 = wait timed out
#   ...          # work
#   del_lock     # removes the lock only if this process owns it
#
# Callers may ignore set_lock's status: on timeout the script proceeds
# without the lock, which is what the previous 'flock -x <fd>' boilerplate
# effectively did on OpenWrt anyway - busybox's flock applet does not
# support bare fd numbers (it treats them as filenames), so those locks
# silently never engaged. This implements the same noclobber-pidfile
# pattern as init.d and openclash_watchdog.sh:
#   - atomic claim via 'set -o noclobber' (O_EXCL) recording the holder PID
#   - a lock whose holder is dead, or whose PID was reused by a non-
#     openclash process, is stale and gets cleared, so a killed script
#     can never wedge later runs
#   - while a live holder owns the lock, wait up to OC_LOCK_WAIT seconds
#     (default 30), then give up and return 1
#   - del_lock never removes a lock it does not own, so an error path in
#     one instance cannot delete another instance's lock

OC_LOCK_WAIT=${OC_LOCK_WAIT:-30}

set_lock() {
   [ -n "$OC_LOCK_FILE" ] || return 1
   mkdir -p /tmp/lock 2>/dev/null
   chmod 700 /tmp/lock 2>/dev/null
   local wait_i=0
   local lock_pid
   while :; do
      ( set -o noclobber; echo "$$" > "$OC_LOCK_FILE" ) 2>/dev/null && return 0
      lock_pid=$(cat "$OC_LOCK_FILE" 2>/dev/null)
      case "$lock_pid" in
         ''|*[!0-9]*) rm -f "$OC_LOCK_FILE" 2>/dev/null ;;
         *)
            if [ -d "/proc/$lock_pid" ] && grep -q "openclash" "/proc/$lock_pid/cmdline" 2>/dev/null; then
               sleep 1
               wait_i=$((wait_i + 1))
               [ "$wait_i" -ge "$OC_LOCK_WAIT" ] && return 1
               continue
            fi
            rm -f "$OC_LOCK_FILE" 2>/dev/null ;;
      esac
   done
}

del_lock() {
   [ -n "$OC_LOCK_FILE" ] || return 0
   [ "$(cat "$OC_LOCK_FILE" 2>/dev/null)" = "$$" ] && rm -f "$OC_LOCK_FILE"
   return 0
}
