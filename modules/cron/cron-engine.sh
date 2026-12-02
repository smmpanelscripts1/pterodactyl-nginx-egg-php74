#!/bin/bash
# Production Cron-Engine for containers
CRON_CONFIG_FILE="${CRON_CONFIG_FILE:-/home/container/crontab}"
CRON_LOG_FILE="${CRON_LOG_FILE:-/home/container/logs/cron.log}"
MANUAL_REQ="${CRON_MANUAL_REQ:-/home/container/.prmhosting/cron-manual.req}"
MANUAL_OUT="${CRON_MANUAL_OUT:-/home/container/.prmhosting/cron-manual.out}"
MANUAL_STATUS="${CRON_MANUAL_STATUS:-/home/container/.prmhosting/cron-manual.status}"

mkdir -p /home/container/logs /home/container/.prmhosting

log_message() {
  echo "$(date '+%Y-%m-%d %H:%M:%S'): $1" >> "$CRON_LOG_FILE"
}

# Validate command doesn't contain dangerous patterns
validate_command() {
  local cmd="$1"
  if [[ "$cmd" =~ (^|[[:space:]])(rm[[:space:]]+-rf[[:space:]]+/[[:space:]]*$|dd[[:space:]]+if=|mkfs\.|:\(\)\{) ]]; then
    log_message "BLOCKED dangerous command pattern: $cmd"
    return 1
  fi
  return 0
}

run_command() {
  local command="$1"
  local dest_log="$2"
  if ! validate_command "$command"; then
    return 1
  fi
  log_message "Executing: $command"
  /bin/bash -c "$command" >> "$dest_log" 2>&1
  return $?
}

process_manual() {
  [[ -f "$MANUAL_REQ" ]] || return 0
  local cmd
  cmd=$(cat "$MANUAL_REQ" 2>/dev/null || true)
  # Consume request immediately to avoid double-run
  rm -f "$MANUAL_REQ"
  if [[ -z "${cmd// }" ]]; then
    echo "error:empty" > "$MANUAL_STATUS"
    return 0
  fi
  echo "running" > "$MANUAL_STATUS"
  : > "$MANUAL_OUT"
  {
    echo "===== manual run $(date '+%Y-%m-%d %H:%M:%S') ====="
    echo "\$ $cmd"
  } >> "$MANUAL_OUT"
  run_command "$cmd" "$MANUAL_OUT"
  local rc=$?
  echo "exit:$rc" >> "$MANUAL_OUT"
  if [[ $rc -eq 0 ]]; then
    echo "done:$rc" > "$MANUAL_STATUS"
  else
    echo "error:$rc" > "$MANUAL_STATUS"
  fi
  log_message "Manual run finished rc=$rc"
}

execute_if_match() {
  local minute="$1" hour="$2" day="$3" month="$4" weekday="$5" command="$6"

  local curr_min curr_hour curr_day curr_month curr_weekday
  curr_min=$(date '+%M' | sed 's/^0*//')
  curr_hour=$(date '+%H' | sed 's/^0*//')
  curr_day=$(date '+%d' | sed 's/^0*//')
  curr_month=$(date '+%m' | sed 's/^0*//')
  curr_weekday=$(date '+%w')

  [[ -z "$curr_min" ]] && curr_min=0
  [[ -z "$curr_hour" ]] && curr_hour=0
  [[ -z "$curr_day" ]] && curr_day=0
  [[ -z "$curr_month" ]] && curr_month=0

  [[ "$minute" != "*" && "$minute" != "$curr_min" ]] && return
  [[ "$hour" != "*" && "$hour" != "$curr_hour" ]] && return
  [[ "$day" != "*" && "$day" != "$curr_day" ]] && return
  [[ "$month" != "*" && "$month" != "$curr_month" ]] && return
  [[ "$weekday" != "*" && "$weekday" != "$curr_weekday" ]] && return

  run_command "$command" "$CRON_LOG_FILE"
}

run_crontab_once() {
  if [[ ! -f "$CRON_CONFIG_FILE" ]]; then
    return 0
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ -z "${line// }" ]] && continue

    field_count=$(echo "$line" | awk '{print NF}')
    [[ $field_count -lt 6 ]] && {
      log_message "ERROR: Invalid cron line: $line"
      continue
    }

    minute=$(echo "$line" | awk '{print $1}')
    hour=$(echo "$line" | awk '{print $2}')
    day=$(echo "$line" | awk '{print $3}')
    month=$(echo "$line" | awk '{print $4}')
    weekday=$(echo "$line" | awk '{print $5}')
    command=$(echo "$line" | cut -d' ' -f6-)

    execute_if_match "$minute" "$hour" "$day" "$month" "$weekday" "$command"
  done < "$CRON_CONFIG_FILE"
}

log_message "Cron engine started (PID: $$)"
LAST_MIN=""

while true; do
  process_manual

  CUR_MIN=$(date '+%Y-%m-%d %H:%M')
  if [[ "$CUR_MIN" != "$LAST_MIN" ]]; then
    LAST_MIN="$CUR_MIN"
    run_crontab_once
  fi

  sleep 2
done
