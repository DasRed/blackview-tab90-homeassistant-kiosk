#!/usr/bin/env bash
# =============================================================================
#  Blackview Tab90 WiFi -> Home Assistant wall panel (stock Android 15)
#
#  The bootloader of the Tab90 cannot be unlocked, so the stock firmware stays.
#  Over ADB (no root) the script removes everything a wall panel does not need,
#  sets the system up and installs Kite AOS as the only home app.
#
#  Display: Kite AOS (github.com/andrew-malitchuk/kite-aos) with the Android
#  system WebView, connected to Home Assistant over MQTT (brightness, screen on/off,
#  reload, URL, sensors). Kite is a patched build, see kite/patches and the docs.
#
#  Steps: prerequisites -> connect tablet -> remove apps -> install Kite ->
#         system settings -> set up Kite -> reboot test
#
#  ./setup.sh             set up a tablet (safe to run again)
#  ./setup.sh --restore   bring the removed system apps back (only while the tablet still boots)
# =============================================================================
set -u

cd "$(dirname "$0")" || exit 1
ROOT=$(pwd)
# shellcheck disable=SC1091
. "$ROOT/kite/version.env"
RELEASE_URL="https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/releases/download/kite-$KITE_VERSION"
KITE_APK="$ROOT/apk/kite-aos-$KITE_VERSION-arm64.apk"
KITE_SUMS="$ROOT/apk/SHA256SUMS"
PKG="dev.kite.aos"
HOST_ACT="$PKG/presentation.feature.host.source.host.HostActivity"
ADMIN="$PKG/presentation.core.platform.source.receiver.ApplicationDeviceAdminReceiver"
CONFIG_DEVICE="/sdcard/Download/kite-config.json"
LAUNCHER="com.blackview.launcher"
# Packages that must stay (older versions of the list removed them)
KEEP_APPS="com.google.android.apps.wellbeing com.google.android.sdksandbox"
ENV_FILE="$ROOT/kite.env"            # dashboard URL and MQTT data, shared by all tablets
APPS="$ROOT/src/removed-apps.txt"
LOGDIR="$ROOT/logs"
mkdir -p "$LOGDIR" "$ROOT/apk"
LOG="$LOGDIR/setup-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

# ----------------------------------------------------------------------------- output
if [ -t 1 ] || [ -n "${FORCE_COLOR:-}" ]; then
  B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; C=$'\033[36m'; N=$'\033[0m'
else B=""; G=""; Y=""; R=""; C=""; N=""; fi
step()  { echo; echo "${B}${C}==> $*${N}"; }
info()  { echo "    $*"; }
ok()    { echo "    ${G}OK${N}  $*"; }
warn()  { echo "    ${Y}!!${N}  $*"; }
fail()  { echo; echo "${R}${B}ERROR:${N} $*"; echo "Log: $LOG"; exit 1; }
ask()   { local a; read -r -p "    ${B}?${N}  $* [y/N] " a </dev/tty; case "$a" in y|Y|yes|Yes|j|J) return 0;; *) return 1;; esac; }
pause() { read -r -p "    ${B}>${N}  $* – press Enter to continue " _ </dev/tty; }
# input VAR "question" "default"
input() { local a; read -r -p "    ${B}?${N}  $2 [${3}]: " a </dev/tty; printf -v "$1" '%s' "${a:-$3}"; }

# wait_until "description" TIMEOUT_SECONDS command...  (0 = no limit)
wait_until() {
  local desc=$1 timeout=$2; shift 2
  local start=$SECONDS n=0
  printf "    ... %s " "$desc"
  while ! "$@" >/dev/null 2>&1; do
    if [ "$timeout" -gt 0 ] && [ $((SECONDS - start)) -ge "$timeout" ]; then echo " ${Y}(timed out)${N}"; return 1; fi
    n=$((n + 1)); [ $((n % 5)) -eq 0 ] && printf "."
    sleep 2
  done
  echo " ${G}ok${N}"
}

# ----------------------------------------------------------------------------- ADB
adb_state()  { adb devices 2>/dev/null | awk 'NR>1 && NF>=2 {print $2; exit}'; }
adb_ready()  { [ "$(adb_state)" = "device" ]; }
adb_unauth() { [ "$(adb_state)" = "unauthorized" ]; }
adb_count()  { adb devices 2>/dev/null | awk 'NR>1 && NF>=2' | wc -l | tr -d ' '; }
ash()        { adb shell "$@" 2>/dev/null | tr -d '\r'; }
prop()       { ash getprop "$1"; }
pkgs_user0() { ash pm list packages --user 0 | sed 's/^package://'; }
app_list()   { sed 's/#.*//' "$APPS" | awk 'NF {print $1}'; }
kite_version()  { ash dumpsys package "$PKG" | awk -F= '/versionName=/{print $2; exit}'; }
kite_is_home()  { ash cmd package resolve-activity --brief -c android.intent.category.HOME -a android.intent.action.MAIN | grep -q "$PKG/"; }
kite_is_owner() { ash dpm list-owners | grep -q "$PKG"; }
# GeckoView running = Gecko child processes of the app are alive
kite_gecko()    { ash dumpsys activity services "$PKG" | grep -q "GeckoChildProcessServices"; }
# WebView running = renderer process of the system WebView is alive for Kite
kite_webview()  { ash dumpsys activity services "$PKG" | grep -q "SandboxedProcessService"; }
boot_done()     { [ "$(prop sys.boot_completed)" = "1" ]; }
json_esc()   { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
apk_ok()     { [ -f "$KITE_APK" ] && [ -f "$KITE_SUMS" ] \
               && (cd "$(dirname "$KITE_APK")" && grep -E "  $(basename "$KITE_APK")$" "$KITE_SUMS" | shasum -a 256 -c - >/dev/null 2>&1); }

# ----------------------------------------------------------------------------- 1. prerequisites
prerequisites() {
  step "1/7  Prerequisites on the Mac"
  if ! command -v adb >/dev/null 2>&1; then
    command -v brew >/dev/null 2>&1 || fail "adb is missing and Homebrew is not installed (brew.sh)."
    info "Installing android-platform-tools (adb)"
    brew install android-platform-tools || fail "brew install android-platform-tools failed."
  fi
  ok "adb: $(adb version | head -1)"
  [ -f "$APPS" ] || fail "src/removed-apps.txt is missing."

  if ! apk_ok; then
    info "Downloading Kite AOS $KITE_VERSION from the release kite-$KITE_VERSION"
    if ! { curl -fL --progress-bar -o "$KITE_APK.part" "$RELEASE_URL/$(basename "$KITE_APK")" \
           && mv "$KITE_APK.part" "$KITE_APK" \
           && curl -fsSL -o "$KITE_SUMS" "$RELEASE_URL/SHA256SUMS"; }; then
      fail "Download failed. Build the APK yourself (tools/build-kite.sh) and put it into apk/ with its SHA256SUMS."
    fi
  fi
  apk_ok || fail "Checksum of the Kite APK does not match (apk/SHA256SUMS)."
  ok "Kite AOS $KITE_VERSION is ready"

  # Settings shared by all tablets (asked once, then read from kite.env)
  # shellcheck disable=SC1090
  [ -f "$ENV_FILE" ] && . "$ENV_FILE"
  if [ -z "${DASHBOARD_URL:-}" ] || [ -z "${MQTT_HOST:-}" ]; then
    info "One-time settings (stored in kite.env, without password):"
    input DASHBOARD_URL "Home Assistant URL" "${DASHBOARD_URL:-http://homeassistant.local:8123}"
    input MQTT_HOST     "MQTT broker (host/IP)" "${MQTT_HOST:-homeassistant.local}"
    input MQTT_PORT     "MQTT port" "${MQTT_PORT:-1883}"
    input MQTT_USER     "MQTT user" "${MQTT_USER:-}"
    printf 'DASHBOARD_URL=%q\nMQTT_HOST=%q\nMQTT_PORT=%q\nMQTT_USER=%q\n' \
      "$DASHBOARD_URL" "$MQTT_HOST" "$MQTT_PORT" "$MQTT_USER" > "$ENV_FILE"
  fi
  ok "Dashboard: $DASHBOARD_URL · MQTT: ${MQTT_USER:+$MQTT_USER@}$MQTT_HOST:${MQTT_PORT:-1883}"
}

# ----------------------------------------------------------------------------- 2. connect tablet
connect_device() {
  step "2/7  Connect the tablet"
  if ! adb_ready; then
    info "On the tablet:"
    info "  1. Finish the setup wizard up to the home screen (skip the Google account)"
    info "  2. Settings -> About tablet -> tap 'Build number' 7 times"
    info "  3. Settings -> System -> Developer options -> turn on 'USB debugging'"
    info "  4. Connect it to the Mac with a DATA cable and confirm 'Allow USB debugging?'"
    local warned=0
    printf "    ... waiting for the tablet "
    while ! adb_ready; do
      if adb_unauth && [ $warned -eq 0 ]; then echo; warn "Tablet found but not authorized – please confirm on the tablet"; printf "    ... "; warned=1; fi
      printf "."; sleep 2
    done
    echo " ${G}ok${N}"
  fi
  [ "$(adb_count)" = "1" ] || fail "More than one Android device connected. Please connect only the tablet."
  export ANDROID_SERIAL; ANDROID_SERIAL=$(adb get-serialno | tr -d '\r')

  local dev build
  dev=$(prop ro.product.device); build=$(prop ro.build.display.id)
  info "Serial: $ANDROID_SERIAL"
  info "Device: $(prop ro.product.model) / $dev / Android $(prop ro.build.version.release)"
  info "Firmware: $build"
  ash getprop > "$LOGDIR/$ANDROID_SERIAL-getprop-$(date +%Y%m%d-%H%M%S).txt"
  [ "$dev" = "Tab_90_WiFi" ] || { warn "This is not a Blackview Tab90 WiFi."; ask "Continue anyway (at your own risk)?" || exit 1; }
  case "$build" in Tab_90_WiFi_EEA_Q30_V1.0_A15_01_20250311*) ;; *)
    warn "Different firmware ($build) – the app list was made for 20250311."; ask "Continue anyway?" || exit 1 ;;
  esac

  local lvl; lvl=$(ash dumpsys battery | awk '/level:/{print $2; exit}')
  [ -n "$lvl" ] && [ "$lvl" -lt 30 ] && warn "Battery only at $lvl % – please keep it on the charger."

  if ash dumpsys account | grep -q "Account {"; then
    warn "An account is signed in on the tablet. For a clean wall panel, better do"
    info "    Settings -> System -> Reset options -> Erase all data first, then start the script again."
    ask "Continue with the current state anyway?" || exit 0
  fi
}

# ----------------------------------------------------------------------------- 3. remove apps
remove_apps() {
  step "3/7  Remove unneeded apps"
  local have p removed=0 failed=0 res
  have=$(pkgs_user0)
  for p in $(app_list); do
    echo "$have" | grep -qx "$p" || continue
    res=$(ash pm uninstall -k --user 0 "$p")
    if [ "$res" = "Success" ]; then removed=$((removed + 1)); info "removed: $p"
    else failed=$((failed + 1)); warn "$p: $res"; fi
  done
  if [ "$failed" -gt 0 ]; then warn "System apps: $removed removed, $failed not possible"
  else ok "System apps: $removed removed"; fi
  for p in $KEEP_APPS; do
    echo "$have" | grep -qx "$p" || { ash cmd package install-existing --user 0 "$p" >/dev/null && info "restored: $p"; }
  done

  # Apps installed by the user (e.g. Fully Kiosk or the Home Assistant app)
  local extra
  extra=$(ash pm list packages -3 --user 0 | sed 's/^package://' | grep -vx "$PKG")
  if [ -n "$extra" ]; then
    info "Additionally installed apps:"
    printf '%s\n' "$extra" | while IFS= read -r line; do echo "      $line"; done
    if ask "Uninstall these apps including their data?"; then
      for p in $extra; do
        res=$(ash pm uninstall "$p")
        if [ "$res" = "Success" ]; then info "uninstalled: $p"
        else warn "$p: $res"; info "    Is it a device admin (e.g. Fully Kiosk)? Turn that off in Settings -> Security first."; fi
      done
    fi
  fi
}

# After the cleanup: does the Settings app still start, is Wi-Fi still connected?
check_system() {
  local t crash
  t=$(ash date +"%m-%d %H:%M:%S.000")
  ash am start -W -n com.android.settings/.Settings >/dev/null
  sleep 4
  crash=$(adb logcat -b crash -d -T "$t" 2>/dev/null | grep -A2 "Process: com.android.settings" | grep -m1 -E "Exception|Error" | sed 's/^.*: //')
  ash am force-stop com.android.settings
  if [ -n "$crash" ]; then
    warn "The Settings app crashes: $crash"
    info "    A removed package is needed (./setup.sh --restore brings everything back)."
  else
    ok "Settings app starts"
  fi
  if ash cmd wifi status | grep -q -i "is connected to"; then ok "Wi-Fi connected"
  else warn "Wi-Fi not connected – please check on the tablet"; fi
}

restore_apps() {
  step "Restore removed system apps"
  local p res
  for p in $(app_list); do
    res=$(ash cmd package install-existing --user 0 "$p")
    case "$res" in *installed*) info "restored: $p";; *) warn "$p: $res";; esac
  done
  ash cmd package install-existing --user 0 "$LAUNCHER" >/dev/null
  ash cmd role remove-role-holder --user 0 android.app.role.HOME "$PKG" >/dev/null
  ash settings put global hide_error_dialogs 0
  ok "Done – the Blackview launcher is the home screen again."
}

# ----------------------------------------------------------------------------- 4. install Kite
install_kite() {
  step "4/7  Install Kite AOS"
  if [ "$(kite_version)" = "$KITE_VERSION" ]; then ok "Kite AOS $KITE_VERSION is installed"; return 0; fi
  ash settings put global verifier_verify_adb_installs 0       # no Play Protect dialog on adb install
  local cur out; cur=$(kite_version)
  info "Installing ${cur:+(replaces $cur) }..."
  out=$(adb install -r -g "$KITE_APK" 2>&1); echo "$out" | tail -1 | sed 's/^/      /'
  if echo "$out" | grep -q "INSTALL_FAILED_UPDATE_INCOMPATIBLE"; then
    # The installed Kite is signed with another key (e.g. the official release) -> remove it first
    kite_is_owner && fail "Kite $cur is device owner and cannot be replaced – reset the tablet to factory settings."
    warn "Kite $cur is signed with another key and gets removed (its settings are lost)."
    ash pm uninstall "$PKG" >/dev/null
    adb install -r -g "$KITE_APK" || fail "Installing Kite AOS failed."
  elif ! echo "$out" | grep -q "^Success"; then
    fail "Installing Kite AOS failed."
  fi
  ok "Kite AOS $(kite_version) installed"
}

# ----------------------------------------------------------------------------- 5. system settings
configure_system() {
  step "5/7  System settings"
  # Screen
  ash settings put global stay_on_while_plugged_in 7            # on while powered
  ash settings put system screen_off_timeout 2147483647
  ash settings put system screen_brightness_mode 0               # no adaptive brightness
  ash settings put secure screensaver_enabled 0
  ash settings put secure screensaver_activate_on_dock 0
  ash settings put secure screensaver_activate_on_sleep 0
  ash locksettings set-disabled true >/dev/null                  # no lock screen on power-on
  # Quiet
  ash settings put global heads_up_notifications_enabled 0       # no banners over the dashboard
  ash settings put global window_animation_scale 0
  ash settings put global transition_animation_scale 0
  ash settings put global animator_duration_scale 0
  ash settings put global low_power 0
  # Navigation: gestures instead of 3 buttons (Kite hides the bars in full screen)
  ash cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.gestural >/dev/null
  ok "Screen stays on, no lock screen, no banners, gesture navigation"

  # Kite: all permissions of its setup wizard up front
  local p
  for p in CAMERA RECORD_AUDIO POST_NOTIFICATIONS; do ash pm grant "$PKG" "android.permission.$p" >/dev/null; done
  ash appops set "$PKG" SYSTEM_ALERT_WINDOW allow                # return to the kiosk, start after boot
  ash appops set "$PKG" WRITE_SETTINGS allow                     # brightness
  ash appops set "$PKG" SCHEDULE_EXACT_ALARM allow               # daily reload, relaunch after a crash
  ash appops set "$PKG" RUN_ANY_IN_BACKGROUND allow
  ash appops set "$PKG" RUN_IN_BACKGROUND allow
  ash dumpsys deviceidle whitelist +"$PKG" >/dev/null            # no battery optimization
  ash am set-standby-bucket "$PKG" active
  ash dpm set-active-admin --user 0 "$ADMIN" >/dev/null          # screen off via MQTT
  ok "Kite: permissions, device admin, no battery optimization"

  ash cmd role add-role-holder --user 0 android.app.role.HOME "$PKG" >/dev/null
  kite_is_home || ash cmd package set-home-activity --user 0 "$HOST_ACT" >/dev/null
  if kite_is_home; then
    ok "Kite is the home screen"
    # Remove the Blackview launcher: otherwise it shows up after a Kite crash (its task lies below Kite).
    # Without it Android restarts Kite as the only home app.
    if pkgs_user0 | grep -qx "$LAUNCHER"; then
      ash pm uninstall -k --user 0 "$LAUNCHER" >/dev/null && ok "Blackview launcher removed (Kite restarts after a crash)"
    fi
  else
    warn "Kite could not be set as home screen – the Blackview launcher stays"
  fi
  # No crash dialogs ("Kite keeps stopping") on the wall panel
  ash settings put global show_first_crash_dialog 0
  ash settings put global hide_error_dialogs 1
}

# ----------------------------------------------------------------------------- 6. set up Kite
setup_kite() {
  step "6/7  Set up Kite"
  local tail client
  tail=$(printf '%s' "$ANDROID_SERIAL" | tail -c 4)
  input DISPLAY_NAME "Name of this panel in Home Assistant" "Wall panel $tail"
  # Kite only allows A-Z a-z 0-9 _ - . and spaces in the name (max. 64)
  DISPLAY_NAME=$(printf '%s' "$DISPLAY_NAME" | sed 's/ä/ae/g; s/ö/oe/g; s/ü/ue/g; s/Ä/Ae/g; s/Ö/Oe/g; s/Ü/Ue/g; s/ß/ss/g' \
                 | LC_ALL=C tr -cd 'A-Za-z0-9_. -' | cut -c1-64)
  info "Name in Kite/Home Assistant: $DISPLAY_NAME"
  client="kite-$(printf '%s' "$ANDROID_SERIAL" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9')"

  # Kite configuration (format of Kite's export; Kite never exports the MQTT password)
  local cfg="$LOGDIR/$ANDROID_SERIAL-kite-config.json"
  cat > "$cfg" <<JSON
{
  "dashboardUrl": "$(json_esc "$DASHBOARD_URL")",
  "whitelistUrl": "http://",
  "trustAllSsl": false,
  "theme": "Dark",
  "dockPosition": "Left",
  "isAutoReturnEnabled": true,
  "webEngine": "AndroidWebView",
  "mqttIp": "$(json_esc "$MQTT_HOST")",
  "mqttPort": "$(json_esc "${MQTT_PORT:-1883}")",
  "mqttClientId": "$client",
  "mqttUsername": "$(json_esc "${MQTT_USER:-}")",
  "mqttFriendlyName": "$(json_esc "$DISPLAY_NAME")",
  "isMqttEnabled": true,
  "isMotionEnabled": false
}
JSON
  adb push "$cfg" "$CONFIG_DEVICE" >/dev/null || fail "Could not copy the configuration to the tablet."
  ok "Configuration is on the tablet: Download/kite-config.json (MQTT client: $client)"

  ash am start -n "$HOST_ACT" >/dev/null
  info "On the tablet:"
  info "  1. Setup wizard: permissions are already granted -> Next;"
  info "     dashboard URL: $DASHBOARD_URL -> Finish"
  info "  2. Open the settings (button at the edge)"
  info "     -> Import configuration -> Download/kite-config.json"
  info "  3. Settings -> MQTT: enter the password"
  info "  4. Settings -> Resilience: 'Scheduled reload' on, hour 3"
  info "  5. Sign in to Home Assistant with the wall panel user and pick the dashboard"
  pause "When everything is done"

  # Do not leave a Settings task behind Kite: if Kite dies (native crash),
  # Android would bring that task to the front instead of restarting Kite as home app.
  ash am force-stop com.android.settings
  ash am force-stop "$PKG"; sleep 2; ash am start -n "$HOST_ACT" >/dev/null
  # Note: the foss build always pre-warms GeckoView (even with engine WebView) -> check the WebView only
  if wait_until "waiting for the WebView" 60 kite_webview; then
    ok "Dashboard runs on the system WebView"
  else
    warn "WebView renderer not detected – check Kite settings -> Web kiosk -> Browser engine"
    kite_gecko && warn "GeckoView is running – set the engine to 'Android WebView' (or import kite-config.json again)"
  fi
  ash rm -f "$CONFIG_DEVICE"
}

# ----------------------------------------------------------------------------- 7. reboot test
# A missing system package often only shows on the next boot: e.g. without
# com.google.android.sdksandbox system_server crashes in PackageManagerService and the
# tablet hangs in the boot animation (without root only a factory reset helps).
reboot_check() {
  step "7/7  Reboot test"
  info "Rebooting the tablet ..."
  adb reboot
  sleep 5
  wait_until "waiting for the tablet" 120 adb_ready || fail "The tablet does not answer over adb after the reboot."
  if ! wait_until "waiting for the system to boot" 180 boot_done; then
    warn "The system does not finish booting – crash in the system process:"
    adb logcat -d -b crash 2>/dev/null | grep -A4 "FATAL EXCEPTION IN SYSTEM PROCESS" | tail -10 | sed 's/^/      /'
    fail "The tablet hangs while booting – probably a removed package is needed (src/removed-apps.txt). Only a factory reset helps: adb reboot recovery -> Wipe data/factory reset."
  fi
  ok "System booted"
  if wait_until "waiting for Kite with WebView" 90 kite_webview; then ok "Kite runs after the reboot"
  else warn "Kite is not running after the reboot – please check on the tablet"; fi
}

# ----------------------------------------------------------------------------- main
echo "${B}Blackview Tab90 -> Home Assistant wall panel (Kite AOS)${N}   (log: $LOG)"
if [ "${1:-}" = "--restore" ]; then
  command -v adb >/dev/null 2>&1 || fail "adb is missing (brew install android-platform-tools)."
  connect_device; restore_apps; exit 0
fi
prerequisites
connect_device
remove_apps
check_system
install_kite
configure_system
setup_kite
reboot_check
step "Done"
ok "Tablet $ANDROID_SERIAL is set up."
info "In Home Assistant '$DISPLAY_NAME' appears via MQTT discovery with:"
info "  brightness, volume, screen on/off, reload, home, clear cache, URL, sensors."
info "Hide header and sidebar: kiosk-mode from HACS."
