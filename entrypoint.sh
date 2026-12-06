#!/bin/bash

set -e

resolve_date_format() {
  local tz="${TZ:-}"
  if [ -z "$tz" ]; then
    echo "%Y-%m-%d"
    return
  fi

  local tz_lower
  tz_lower=$(echo "$tz" | tr '[:upper:]' '[:lower:]')

  local mdy_keys=("us/" "new_york" "chicago" "denver" "los_angeles" "phoenix" "anchorage" "honolulu" "manila" "panama" "puerto_rico")
  for key in "${mdy_keys[@]}"; do
    if [[ "$tz_lower" == *"$key"* ]]; then
      echo "%m/%d/%Y"
      return
    fi
  done

  local ymd_keys=("canada/" "toronto" "vancouver" "shanghai" "tokyo" "seoul" "taipei" "budapest" "tehran" "utc" "gmt")
  for key in "${ymd_keys[@]}"; do
    if [[ "$tz_lower" == *"$key"* ]]; then
      echo "%Y-%m-%d"
      return
    fi
  done

  echo "%d/%m/%Y"
}

DATE_FORMAT=$(resolve_date_format)

log_info() {
  echo "$(date "+$DATE_FORMAT %H:%M:%S") | INFO: $*"
}

log_err() {
  echo "$(date "+$DATE_FORMAT %H:%M:%S") | ERROR: $*" >&2
}

if [ ! -z "$TZ" ]; then
  if [ -f "/usr/share/zoneinfo/$TZ" ]; then
    ln -sf "/usr/share/zoneinfo/$TZ" /etc/localtime
    echo "$TZ" > /etc/timezone
    export TZ
    log_info "Timezone set to $TZ."
  else
    log_err "Timezone '$TZ' not found under /usr/share/zoneinfo. Using default."
  fi
fi

declare -A defaults=(
  [platforms]="Android,IPhonePlayer"
  [admin code]=""
  [allow votekick]="true"
  [allow flycam]="false"
  [match map]="Normandy"
  [match type]="conquest,team death-match"
  [max ping]="300"
  [max players]="64"
  [max bots]="0"
  [max score]="500"
  [max time]="15"
  [wait time]="15"
  [max vehicle]="4"
  [damage factor]="1"
  [map destruction]="enabled"
  [friendly fire]="disabled"
  [npc difficulty]="1"
  [transform sync rate]="3"
  [anti-cheat]="enabled"
  [weather override]="none"
  [optimize network]="true"
)

PRESERVE_DATA_ON_UPDATE=${PRESERVE_DATA_ON_UPDATE:-true}
USE_EXISTING_GAME_FILES=${USE_EXISTING_GAME_FILES:-false}
export DATA_DIR="/root"

mkdir -p "$DATA_DIR/editor" "$DATA_DIR/logs"

cd "$DATA_DIR"

VERSION_FILE="$DATA_DIR/.server_version"
INSTALLED_VERSION=$(cat "$VERSION_FILE" 2>/dev/null || echo "")
MANIFEST_FILE="$DATA_DIR/.server_manifest"
CURRENT_BIN=$(ls "$DATA_DIR"/Polyfield_v*_Linux*.x86_64 2>/dev/null | head -n1)

LATEST_URL=""
FULL_URL=""
if ! { [ "$USE_EXISTING_GAME_FILES" = "true" ] && [ -n "$CURRENT_BIN" ]; }; then
  LATEST_URL=$(wget -qO- https://polyfield.net/builds/ | grep -oP 'Polyfield_v[0-9.]+_Linux.*?\.zip' | sort -V | tail -n1) || { log_err "Could not fetch builds list"; exit 1; }
  FULL_URL="https://polyfield.net/builds/$LATEST_URL"
  if [ -z "$LATEST_URL" ]; then
    log_err "Could not find the latest Polyfield Linux version."
    exit 1
  fi
fi

if [ "$USE_EXISTING_GAME_FILES" = "true" ] && [ -n "$CURRENT_BIN" ]; then
  log_info "Using existing Polyfield files in $DATA_DIR. Skipping download."
elif [ -n "$CURRENT_BIN" ] && [ "$INSTALLED_VERSION" == "$LATEST_URL" ] && [ -f "$MANIFEST_FILE" ]; then
  log_info "Latest version ($(basename "$CURRENT_BIN")) is already installed in volume. Skipping download."
else
  log_info "New version detected or binary missing. Downloading from $FULL_URL..."
  
  if [ -f "$MANIFEST_FILE" ]; then
    if [ "$PRESERVE_DATA_ON_UPDATE" = "false" ]; then
      log_info "Cleaning up previous version completely..."
      while IFS= read -r file; do
        [ -n "$file" ] && rm -rf "$file"
      done < "$MANIFEST_FILE"
    else
      log_info "Cleaning up previous version using manifest, preserving user data..."
      while IFS= read -r file; do
        if [[ "$file" == "editor/"* || "$file" == "logs/"* || "$file" == "editor" || "$file" == "logs" || "$file" == "ServerConfig.txt" || "$file" == "banned-users.txt" ]]; then
          continue
        fi
        [ -n "$file" ] && rm -rf "$file"
      done < "$MANIFEST_FILE"
    fi
  fi
  
  rm -f Polyfield_v*_Linux*.x86_64 GameAssembly.so UnityPlayer.so
  rm -rf Polyfield_v*_Linux*_Data
  wget -q -O "Polyfield_Linux.zip" "$FULL_URL" > /dev/null 2>&1
  log_info "Download complete. Extracting files..."
  unzip -Z1 "Polyfield_Linux.zip" > "$MANIFEST_FILE"
  unzip -qo "Polyfield_Linux.zip"
  log_info "Extraction complete."
  rm "Polyfield_Linux.zip"
  NEW_BIN=$(ls "$DATA_DIR"/Polyfield_v*_Linux*.x86_64 | head -n1)
  [ -n "$NEW_BIN" ] && chmod +x "$NEW_BIN"
  echo "$LATEST_URL" > "$VERSION_FILE"
fi

CONFIG_KEYS=(
  "platforms"
  "region"
  "starting port"
  "username"
  "admin code"
  "allow votekick"
  "allow flycam"
  "match map"
  "match type"
  "max ping"
  "max players"
  "max bots"
  "max score"
  "max time"
  "wait time"
  "max vehicle"
  "damage factor"
  "map destruction"
  "friendly fire"
  "npc difficulty"
  "transform sync rate"
  "anti-cheat"
  "weather override"
  "optimize network"
)

CONFIG_PATH="$DATA_DIR/ServerConfig.txt"
if [ -d "$CONFIG_PATH" ]; then
  log_err "$CONFIG_PATH is a directory. It must be a file."
  log_info "To fix: Remove the directory and create an empty file with 'rm -rf $CONFIG_PATH && touch $CONFIG_PATH' on your host."
  exit 1
fi

log_info "Processing ServerConfig.txt..."
declare -A current_config_values
if [ -f "$CONFIG_PATH" ]; then
  log_info "Existing ServerConfig.txt found. Reading current values."
  while IFS='=' read -r key value; do
    key=$(echo "$key" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    value=$(echo "$value" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [[ "$key" =~ ^[[:alnum:][:space:]-]+$ && ! "$key" =~ ^# ]]; then
      current_config_values["$key"]="$value"
    fi
  done < "$CONFIG_PATH"
else
  log_info "ServerConfig.txt not found. Creating a new one."
fi

TMP_CONFIG="${CONFIG_PATH}.tmp"
> "$TMP_CONFIG"

for key in "${CONFIG_KEYS[@]}"; do
  env_var_name="${key//[ -]/_}"
  env_value="${!env_var_name}"

  local_value=""
  if [ -n "$env_value" ]; then
    local_value="$env_value"
  elif [ -n "${current_config_values[$key]}" ]; then
    local_value="${current_config_values[$key]}"
  elif [ -n "${defaults[$key]}" ]; then
    local_value="${defaults[$key]}"
  fi

  if [ -n "$env_value" ] && [ "${current_config_values[$key]}" != "$env_value" ]; then
    log_info "$key: '${current_config_values[$key]}' -> '$env_value'"
  fi

  echo "$key=$local_value" >> "$TMP_CONFIG"
done
mv "$TMP_CONFIG" "$CONFIG_PATH"

if [ -z "$region" ]; then
  log_err "region is required and must be set via environment variable."
  exit 1
fi
if [ -z "$starting_port" ]; then
  log_err "starting_port is required and must be set via environment variable."
  exit 1
fi
if [ -z "$username" ]; then
  log_err "username is required and must be set via environment variable."
  exit 1
fi

log_info "Validating server configuration..."
/validate_config.sh "$CONFIG_PATH"


CONTAINER_ID=$(hostname)

RESTART_REASON="Manual or external request."
if [ "$RESTART_ENABLED" = "true" ]; then
  if [ -n "$RESTART_INTERVAL_HOURS" ]; then
    RESTART_REASON="Configured to restart every $RESTART_INTERVAL_HOURS hours."
  elif [ -n "$RESTART_AT_HOUR" ]; then
    RESTART_REASON="Configured to restart at $RESTART_AT_HOUR $TZ."
  fi
fi

RESTART_ENABLED=${RESTART_ENABLED:-false}

if [ "$RESTART_ENABLED" = "true" ]; then
  if [ -n "$RESTART_INTERVAL_HOURS" ] && [ -n "$RESTART_AT_HOUR" ]; then
    log_err "Set only one of RESTART_INTERVAL_HOURS or RESTART_AT_HOUR."
    exit 1
  fi

  CRON_FILE="/etc/cron.d/polyfield-restart"
  echo "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" > "$CRON_FILE"

  if [ -n "$RESTART_INTERVAL_HOURS" ]; then
    if ! [[ "$RESTART_INTERVAL_HOURS" =~ ^[1-9][0-9]*$ ]]; then
      log_err "RESTART_INTERVAL_HOURS must be a positive integer (1-24)."
      exit 1
    fi
    if [ "$RESTART_INTERVAL_HOURS" -gt 24 ]; then
      log_err "RESTART_INTERVAL_HOURS must be between 1 and 24."
      exit 1
    fi
    INTERVAL="$RESTART_INTERVAL_HOURS"
    echo "0 */$INTERVAL * * * root /bin/touch /tmp/polyfield_restart >> /var/log/polyfield-restart-cron.log 2>&1" >> "$CRON_FILE"
    echo "" >> "$CRON_FILE"
    chmod 0644 "$CRON_FILE"
    log_info "Cronjob configured to signal restart every $INTERVAL hours."

  elif [ -n "$RESTART_AT_HOUR" ]; then
    if [[ "$RESTART_AT_HOUR" =~ ^([0-9]|1[0-9]|2[0-3])$ ]]; then
      HOUR="$RESTART_AT_HOUR"
      MINUTE=0
    elif [[ "$RESTART_AT_HOUR" =~ ^([0-1][0-9]|2[0-3]):([0-5][0-9])$ ]]; then
      HOUR="${RESTART_AT_HOUR%%:*}"
      MINUTE="${RESTART_AT_HOUR##*:}"
    else
      log_err "RESTART_AT_HOUR must be HH or HH:MM (00-23 or 00:00-23:59)."
      exit 1
    fi
    echo "$MINUTE $HOUR * * * root /bin/touch /tmp/polyfield_restart >> /var/log/polyfield-restart-cron.log 2>&1" >> "$CRON_FILE"
    echo "" >> "$CRON_FILE"
    chmod 0644 "$CRON_FILE"
    log_info "Cronjob configured to signal restart daily at $(printf '%02d' $((10#$HOUR))):$(printf '%02d' $((10#$MINUTE)))."
  else
    log_info "RESTART_ENABLED is true but no RESTART_INTERVAL_HOURS or RESTART_AT_HOUR set. Nothing scheduled."
  fi

  if ! pgrep -x cron >/dev/null 2>&1; then
    log_info "Starting cron service..."
    cron
    sleep 1
  else
    log_info "Cron already running."
  fi
else
  log_info "Restart scheduling disabled (RESTART_ENABLED != true)."
fi

log_info "Starting Polyfield server supervisor..."

LOGS_DIR="$DATA_DIR/logs"
RAW_LOG_DIR="$DATA_DIR/raw_logs"
RAW_LOG="$RAW_LOG_DIR/server_raw.log"
LEGACY_RAW_LOG="$DATA_DIR/server_raw.log"
mkdir -p "$LOGS_DIR" "$RAW_LOG_DIR"

if [ -f "$LEGACY_RAW_LOG" ] && [ ! -f "$RAW_LOG" ]; then
  mv "$LEGACY_RAW_LOG" "$RAW_LOG"
  log_info "Migrated raw log to $RAW_LOG"
fi

rotate_raw_log() {
  local retention="${RAW_LOG_RETENTION:-0}"
  local archive_stamp
  local archive_path
  local suffix=1
  local archived_files=()

  if ! [[ "$retention" =~ ^[0-9]+$ ]]; then
    log_err "RAW_LOG_RETENTION must be a non-negative integer. Using 0 (no retention)."
    retention=0
  fi

  if [ ! -f "$RAW_LOG" ]; then
    touch "$RAW_LOG"
    return
  fi

  if [ "$retention" -eq 0 ]; then
    rm -f "$RAW_LOG"
    touch "$RAW_LOG"
    log_info "Raw log rotated without retention."
    return
  fi

  archive_stamp=$(date "+%Y-%m-%d_%H-%M-%S")
  archive_path="$RAW_LOG_DIR/server_raw_${archive_stamp}.log"
  while [ -e "$archive_path" ]; do
    archive_path="$RAW_LOG_DIR/server_raw_${archive_stamp}_${suffix}.log"
    suffix=$((suffix + 1))
  done

  mv "$RAW_LOG" "$archive_path"
  touch "$RAW_LOG"
  log_info "Archived raw log as $(basename "$archive_path")."

  while IFS= read -r archive_path; do
    [ -n "$archive_path" ] && archived_files+=("$archive_path")
  done < <(find "$RAW_LOG_DIR" -maxdepth 1 -type f -name 'server_raw_*.log' -printf '%T@ %p\n' | sort -rn | cut -d' ' -f2-)

  if [ "${#archived_files[@]}" -gt "$retention" ]; then
    for ((suffix=retention; suffix<${#archived_files[@]}; suffix++)); do
      rm -f "${archived_files[$suffix]}"
    done
  fi
}

touch "$RAW_LOG"

BEPINEX_ENABLED=${BEPINEX_ENABLED:-false}
LOG_TO_STDOUT=${LOG_TO_STDOUT:-false}

report_bepinex_plugins() {
  local bepinex_log="$DATA_DIR/BepInEx/LogOutput.log"
  local start_line="${1:-1}"
  local plugin_names
  local current_lines
  local wait_seconds=0

  while [ "$wait_seconds" -lt 30 ] && [ ! -f "$bepinex_log" ]; do
    sleep 1
    wait_seconds=$((wait_seconds + 1))
  done

  while [ "$wait_seconds" -lt 30 ] && [ -f "$bepinex_log" ]; do
    current_lines=$(wc -l < "$bepinex_log" 2>/dev/null || echo 0)
    if [ "$current_lines" -lt "$start_line" ]; then
      start_line=1
    fi

    if tail -n +"$start_line" "$bepinex_log" | grep -q "Chainloader startup complete"; then
      break
    fi

    sleep 1
    wait_seconds=$((wait_seconds + 1))
  done

  if [ ! -f "$bepinex_log" ]; then
    return
  fi

  current_lines=$(wc -l < "$bepinex_log" 2>/dev/null || echo 0)
  if [ "$current_lines" -lt "$start_line" ]; then
    start_line=1
  fi

  if ! tail -n +"$start_line" "$bepinex_log" | grep -q "Chainloader startup complete"; then
    return
  fi

  plugin_names=$(tail -n +"$start_line" "$bepinex_log" |
    sed -n 's/.*Loading \[\(.*\)\].*/\1/p' | sort -u)
  if [ -z "$plugin_names" ]; then
    return
  fi

  while IFS= read -r plugin_name; do
    [ -n "$plugin_name" ] && log_info "BepInEx plugin loaded: $plugin_name"
  done <<PLUGIN_NAMES
$plugin_names
PLUGIN_NAMES
}

LOG_MONITOR_ENABLED=${LOG_MONITOR_ENABLED:-false}
if [ "$LOG_MONITOR_ENABLED" = "true" ] && [ -x /usr/local/bin/polyfield-log-filter.py ]; then
  log_info "Starting log monitor..."
  tail -n 0 -F "$RAW_LOG" 2>/dev/null | python3 -u /usr/local/bin/polyfield-log-filter.py &
  LOG_MONITOR_PID=$!
  log_info "Log monitor pid=$LOG_MONITOR_PID"
fi

POLYFIELD_BIN=$(ls "$DATA_DIR"/Polyfield_v*_Linux*.x86_64 | head -n1)

if [ -z "$POLYFIELD_BIN" ]; then
  log_err "Could not find Polyfield binary to run."
  exit 1
fi

SERVER_STARTED=0

while true; do
  if [ "$SERVER_STARTED" -eq 1 ]; then
    # RAW_LOG_RETENTION is intentionally read for every relaunch so the
    # current container environment controls each automatic restart.
    rotate_raw_log
  fi

  BIN_NAME=$(basename "$POLYFIELD_BIN")
  log_info "Launching $BIN_NAME from volume"
  echo "$(date "+$DATE_FORMAT %H:%M:%S") | INFO: Launching $BIN_NAME from volume" >> "$RAW_LOG"

  BEPINEX_LOG_START_LINE=1
  if [ -f "$DATA_DIR/BepInEx/LogOutput.log" ]; then
    BEPINEX_LOG_START_LINE=$(( $(wc -l < "$DATA_DIR/BepInEx/LogOutput.log") + 1 ))
  fi
  
  cd "$DATA_DIR"
  chmod +x "$DATA_DIR/run_bepinex.sh" "$DATA_DIR/$BIN_NAME" 2>/dev/null || true
  if [ "$BEPINEX_ENABLED" = "true" ]; then
    if [ ! -x "$DATA_DIR/run_bepinex.sh" ] || [ ! -f "$DATA_DIR/libdoorstop.so" ] || [ ! -d "$DATA_DIR/BepInEx" ]; then
      log_err "BEPINEX_ENABLED=true, but the BepInEx installation was not found in $DATA_DIR."
      exit 1
    fi
    log_info "Launching $BIN_NAME through BepInEx."
    ./run_bepinex.sh "./$BIN_NAME" >> "$RAW_LOG" 2>&1 &
  else
    log_info "BepInEx disabled; launching $BIN_NAME directly."
    ./"$BIN_NAME" >> "$RAW_LOG" 2>&1 &
  fi
  CHILD_PID=$!
  if [ "$BEPINEX_ENABLED" = "true" ] && [ "$LOG_TO_STDOUT" = "true" ]; then
    report_bepinex_plugins "$BEPINEX_LOG_START_LINE" &
  fi

  while kill -0 "$CHILD_PID" >/dev/null 2>&1; do
    if [ -f /tmp/polyfield_restart ]; then
      if [ "$LOG_MONITOR_ENABLED" = "true" ]; then
        if [ ! -f /tmp/polyfield_restart_ready ]; then
          sleep 2
          continue
        fi
      fi

      log_info "Restart requested (sentinel found)."
      echo "$(date "+$DATE_FORMAT %H:%M:%S") | INFO: Restart requested (sentinel found)." >> "$RAW_LOG"

      for i in 5 4 3 2 1; do
        echo "$(date "+$DATE_FORMAT %H:%M:%S") | INFO: server_restarting: The server will restart in $i seconds." >> "$RAW_LOG"
        sleep 1
      done

      echo "server_restarting: Restart requested (sentinel found). Reason: $RESTART_REASON" >> "$RAW_LOG"

      rm -f /tmp/polyfield_restart /tmp/polyfield_restart_ready
      kill -TERM "$CHILD_PID" 2>/dev/null || true
      sleep 5
      break
    fi
    sleep 1
  done

  wait "$CHILD_PID" || true
  SERVER_STARTED=1
  log_info "Polyfield process stopped; restarting in 5 seconds..."
  echo "$(date "+$DATE_FORMAT %H:%M:%S") | INFO: Polyfield process stopped; restarting in 5 seconds..." >> "$RAW_LOG"
  sleep 5
done
