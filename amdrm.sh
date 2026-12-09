#!/bin/zsh
# AMDRM: route FairPlay DRM (Netflix etc. in Safari / WKWebView apps) to the AMD GPU
# on Hackintoshes whose SMBIOS sends DRM to the Intel iGPU.
#
#   amdrm.sh on       enable  (then restart the streaming app)
#   amdrm.sh off      disable and verify the system is back to stock
#   amdrm.sh status   show current state
#
# How: a root-owned /Library/Managed Preferences/com.apple.AppleGVA.plist with
# gvaForceAMDKE=YES. The WebKit GPU process sandbox only allows AppleGVA prefs from
# /Library/Managed Preferences (~/Library and /Library/Preferences are denied).
# While ON, any video *decode* session that starts also uses the AMD GPU; encoding
# (screen sharing, Sidecar, AirPlay, recording) stays on Intel.

MP="/Library/Managed Preferences"
PLIST="$MP/com.apple.AppleGVA.plist"
TAG="amdrm"
LEGACY_TAG="drm-amd.sh"                          # files written by the pre-rename script
LEGACY_MARKS=("$HOME/.local/bin/.drm-amd-created-mp" "$(cd "$(dirname "$0")" && pwd)/.drm-amd-created-mp")

pb()   { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST" 2>/dev/null; }
ours() { local t="$(pb _managedBy)"; [[ "$t" == "$TAG" || "$t" == "$LEGACY_TAG" ]]; }

# Value as apps see it. NOT `defaults read`: it ignores Managed Preferences entirely.
# Prints "1" when ON, nothing when unset.
visible() {
  osascript -l JavaScript -e 'ObjC.import("Foundation");
    var v = $.NSUserDefaults.alloc.initWithSuiteName("com.apple.AppleGVA").objectForKey("gvaForceAMDKE");
    v.isNil() ? "" : ObjC.unwrap(v.description)' 2>/dev/null
}

status() {
  if [[ -e "$PLIST" ]]; then
    if ours; then echo "File:    $PLIST (ours)"; else echo "File:    $PLIST (NOT created by amdrm)"; fi
  else
    echo "File:    none"
  fi
  if [[ "$(visible)" == "1" ]]; then echo "State:   ON  (apps see gvaForceAMDKE=1)"; else echo "State:   OFF"; fi
}

case "$1" in
  on)
    if [[ -e "$PLIST" ]] && ! ours; then
      echo "Refusing: $PLIST exists and was not created by amdrm. Inspect it first."; exit 1
    fi
    sudo -v || exit 1
    # Remember whether we created the folder, inside the plist itself (survives moving the script).
    CREATED=false
    if [[ -d "$MP" ]]; then
      [[ -e "$PLIST" && "$(pb _createdFolder)" == "true" ]] && CREATED=true
    else
      sudo mkdir -p "$MP"; CREATED=true
    fi
    TMP=$(mktemp -t applegva).plist
    /usr/libexec/PlistBuddy -c "Add :gvaForceAMDKE bool true" \
                            -c "Add :_managedBy string $TAG" \
                            -c "Add :_createdFolder bool $CREATED" "$TMP" >/dev/null
    sudo install -o root -g wheel -m 644 "$TMP" "$PLIST"; rm -f "$TMP"
    # cfprefsd may have cached "no managed prefs"; restart it if the value isn't served yet.
    [[ "$(visible)" == "1" ]] || { sudo killall cfprefsd; sleep 1; }
    status
    echo "Restart the streaming app (or at least start playback again) for it to take effect."
    ;;
  off)
    if [[ -e "$PLIST" ]] && ! ours; then
      echo "Refusing: $PLIST was not created by amdrm; leaving it alone."; status; exit 1
    fi
    sudo -v || exit 1
    REMOVE_DIR=false
    [[ "$(pb _createdFolder)" == "true" ]] && REMOVE_DIR=true
    for m in $LEGACY_MARKS; do [[ -e "$m" ]] && { REMOVE_DIR=true; rm -f "$m"; }; done
    sudo rm -f "$PLIST"
    [[ "$REMOVE_DIR" == "true" ]] && sudo rmdir "$MP" 2>/dev/null   # only if empty
    [[ -z "$(visible)" ]] || { sudo killall cfprefsd; sleep 1; }
    status
    [[ -z "$(visible)" ]] && echo "Back to stock: Intel handles DRM/decode as before (DRM playback will fail)." \
                          || echo "WARNING: setting still visible; reboot to clear."
    ;;
  status|"")
    status
    ;;
  *)
    echo "usage: $(basename "$0") on|off|status"; exit 1
    ;;
esac
