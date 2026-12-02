#!/usr/bin/env sh
# Writes throw-away secrets so CI can validate and compile the configs.
set -eu
cd "$(dirname "$0")"
key="$(openssl rand -base64 32)"
{
  echo 'wifi_ssid: "ci"'
  echo 'wifi_password: "ci-password"'
  echo 'web_username: "ci"'
  echo 'web_password: "ci-password"'
  echo 'fallback_ap_password: "ci-password"'
  for i in 1 2 3 4 5; do echo "brewbubbles${i}_api_key: \"$key\""; done
} > secrets.yaml
