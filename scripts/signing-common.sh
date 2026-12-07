#!/bin/bash

CUEPROMPT_LOCAL_SIGNING_NAME="CuePrompt Local Development"

cueprompt_list_signing_identities() {
  security find-identity -v -p codesigning 2>/dev/null || true
}

cueprompt_identity_line_for_pattern() {
  local pattern="$1"
  cueprompt_list_signing_identities | grep "$pattern" | head -1 || true
}

cueprompt_identity_hash_from_line() {
  local line="$1"
  echo "$line" | awk '{print $2}'
}

cueprompt_identity_name_from_line() {
  local line="$1"
  echo "$line" | sed -n 's/.*"\([^"]*\)".*/\1/p'
}

cueprompt_identity_name_for_identity() {
  local identity="$1"
  local line=""

  if [ -z "$identity" ]; then
    return 1
  fi

  if echo "$identity" | grep -Eq '^[A-Fa-f0-9]{40}$'; then
    line=$(cueprompt_list_signing_identities | awk -v hash="$identity" '$2 == hash { print; exit }')
  else
    line=$(cueprompt_list_signing_identities | grep -F "\"$identity\"" | head -1 || true)
  fi

  if [ -n "$line" ]; then
    cueprompt_identity_name_from_line "$line"
    return 0
  fi

  echo "$identity"
}

cueprompt_is_developer_id_identity() {
  local identity="$1"
  local resolved_name=""

  resolved_name="$(cueprompt_identity_name_for_identity "$identity" || true)"
  [[ "$resolved_name" == Developer\ ID\ Application* ]]
}

cueprompt_detect_signing_identity() {
  local explicit_identity="${CODE_SIGN_IDENTITY:-${CUEPROMPT_CODE_SIGN_IDENTITY:-}}"
  local line=""
  local patterns=(
    "Developer ID Application"
    "Apple Development"
    "Mac Developer"
    "$CUEPROMPT_LOCAL_SIGNING_NAME"
  )
  local pattern

  if [ -n "$explicit_identity" ]; then
    echo "$explicit_identity"
    return 0
  fi

  for pattern in "${patterns[@]}"; do
    line=$(cueprompt_identity_line_for_pattern "$pattern")
    if [ -n "$line" ]; then
      cueprompt_identity_hash_from_line "$line"
      return 0
    fi
  done

  return 1
}

cueprompt_detect_signing_identity_name() {
  local explicit_identity="${CODE_SIGN_IDENTITY:-${CUEPROMPT_CODE_SIGN_IDENTITY:-}}"
  local line=""
  local patterns=(
    "Developer ID Application"
    "Apple Development"
    "Mac Developer"
    "$CUEPROMPT_LOCAL_SIGNING_NAME"
  )
  local pattern

  if [ -n "$explicit_identity" ]; then
    echo "$explicit_identity"
    return 0
  fi

  for pattern in "${patterns[@]}"; do
    line=$(cueprompt_identity_line_for_pattern "$pattern")
    if [ -n "$line" ]; then
      cueprompt_identity_name_from_line "$line"
      return 0
    fi
  done

  return 1
}

cueprompt_signature_kind() {
  local app_path="$1"
  local details

  if ! details=$(codesign -dvvv "$app_path" 2>&1); then
    echo "unsigned"
    return 0
  fi

  if echo "$details" | grep -q "Signature=adhoc"; then
    echo "adhoc"
    return 0
  fi

  echo "stable"
}

# Sparkle's nested components (Autoupdate, Updater.app, XPC services) are shipped
# ad-hoc signed. They have to be re-signed with the same identity as the app,
# deepest first, or the framework seal covers an ad-hoc binary and Sparkle's
# team-ID checks reject the installer connection.
cueprompt_sign_nested_sparkle() {
  local framework="$1"
  local sign_target="$2"
  local version_dir="$framework/Versions/B"

  [ -d "$framework" ] || return 0

  local args=(--force --options runtime "--preserve-metadata=identifier,entitlements" --sign "$sign_target")
  if [ "$sign_target" != "-" ]; then
    args+=(--timestamp)
  fi

  if [ -f "$version_dir/Autoupdate" ]; then
    codesign "${args[@]}" "$version_dir/Autoupdate"
  fi
  if [ -d "$version_dir/Updater.app" ]; then
    codesign "${args[@]}" "$version_dir/Updater.app"
  fi
  for xpc in "$version_dir/XPCServices/"*.xpc; do
    [ -d "$xpc" ] && codesign "${args[@]}" "$xpc"
  done
  codesign "${args[@]}" "$framework"
}

cueprompt_sign_app_bundle() {
  local app_path="$1"
  local entitlements_path="$2"
  local identity="${3:-}"
  local sign_target="${identity:--}"
  local sparkle_framework="$app_path/Contents/Frameworks/Sparkle.framework"

  cueprompt_sign_nested_sparkle "$sparkle_framework" "$sign_target"

  if [ "$sign_target" = "-" ]; then
    codesign --force --sign - --identifier "com.cueprompt.app" "$app_path"
  else
    codesign --force --sign "$sign_target" --options runtime --timestamp \
      --entitlements "$entitlements_path" "$app_path"
  fi
}
