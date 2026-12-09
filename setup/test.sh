#!/bin/bash

# Evidence for the marketplace security review. Runs installer, uninstaller
# and wrapper inside a throwaway HOME with fake bluetoothctl/systemctl/yay/
# earctl/git/cargo: no real units, packages, network or root. coreutils, jq and
# /usr/bin/timeout stay real.
#
# Subject scripts are copied into a sandbox with two asserted edits: the
# fake-binary path constants, and one extra NB_SHIPPED_SHAS entry standing in
# for a wrapper an earlier release shipped.
#
# Run: bash setup/test.sh

set -uo pipefail

T=$(/usr/bin/mktemp -d) || exit 1
trap '/usr/bin/rm -rf -- "$T"' EXIT

FAILS=0
CHECKS=0

step() { printf '\n== %s\n' "$*"; }
ok()   { CHECKS=$((CHECKS+1)); printf '  ok   %s\n' "$*"; }
bad()  { CHECKS=$((CHECKS+1)); FAILS=$((FAILS+1)); printf '  FAIL %s\n' "$*"; }

assert_rc() { # desc want got
  if [[ $3 == $2 ]]; then ok "$1 (rc $3)"; else bad "$1 (rc $3, want $2)"; fi
}
assert_eq() { # desc got want
  if [[ $2 == $3 ]]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi
}
assert_exists() { if [[ -e $2 || -L $2 ]]; then ok "$1 exists"; else bad "$1 missing ($2)"; fi }
assert_gone()   { if [[ ! -e $2 && ! -L $2 ]]; then ok "$1 gone"; else bad "$1 still present ($2)"; fi }
assert_line() { # desc pattern file
  if /usr/bin/grep -q -- "$2" "$3"; then ok "$1"; else bad "$1 (no match for '$2' in $3)"; fi
}
assert_no_line() { # desc pattern file
  if /usr/bin/grep -q -- "$2" "$3"; then bad "$1 (unexpected '$2' in $3)"; else ok "$1"; fi
}

SUBJ=$T/subject
FAKE=$T/fakebin
HN=0
H=""

new_home() {
  HN=$((HN+1))
  H=$T/home$HN
  /usr/bin/mkdir -p -- "$H/.cargo/bin"
  /usr/bin/ln -s -- "$FAKE/rustup" "$H/.cargo/bin/cargo"
}

run_install() { # -- install.sh args...
  env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
    bash "$SUBJ/install.sh" "$@" </dev/null
}

run_uninstall() { # -- uninstall.sh args...
  env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
    bash "$SUBJ/uninstall.sh" "$@" </dev/null
}

run_pty() { # script args... -- runs under a pty so consent prompts fire;
            # feeds "y" on stdin. Returns the child's exit code via -e.
  printf 'y\ny\ny\n' |
    env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
      /usr/bin/script -q -e -c "bash $SUBJ/$1 ${*:2}" /dev/null
}

wrap() { # wrapper args...
  env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
    bash "$SUBJ/earbuds" "$@"
}

log() { /usr/bin/cat "$FAKE/log"; }
log_reset() { : >"$FAKE/log"; }
log_has() { /usr/bin/grep -q -- "$1" "$FAKE/log"; }

# ---------------------------------------------------------------- subject

step "preparing subject copies"
/usr/bin/mkdir -p -- "$SUBJ" "$FAKE"
for f in install.sh uninstall.sh lib.sh earbuds earctl.service; do
  /usr/bin/cp -- "setup/$f" "$SUBJ/$f"
done

# Point the subject at the fakes; the real timeout is the enforcement under test.
for f in lib.sh earbuds; do
  /usr/bin/sed -i \
    -e "s|^NB_BT=.*|NB_BT=$FAKE/bluetoothctl|" \
    -e "s|^NB_SYSTEMCTL=.*|NB_SYSTEMCTL=$FAKE/systemctl|" \
    -e "s|^NB_PACMAN=.*|NB_PACMAN=$FAKE/pacman|" \
    -e "s|^NB_YAY=.*|NB_YAY=$FAKE/yay|" \
    -e "s|^NB_GIT=.*|NB_GIT=$FAKE/git|" \
    -e "s|^NB_EARCTL_FALLBACK=.*|NB_EARCTL_FALLBACK=$FAKE/earctl|" \
    -e "s|^NB_PACTL=.*|NB_PACTL=$FAKE/pactl|" \
    -e "s|^NB_READELF=.*|NB_READELF=$FAKE/readelf|" \
    -e "s|^NB_OPENSSL_INCLUDE=.*|NB_OPENSSL_INCLUDE=$FAKE/ssl/include|" \
    -e "s|^NB_OPENSSL3_INCLUDE=.*|NB_OPENSSL3_INCLUDE=$FAKE/ssl/include-3|" \
    -e "s|^NB_OPENSSL3_LIB=.*|NB_OPENSSL3_LIB=$FAKE/ssl/lib-3|" \
    "$SUBJ/$f"
done

assert_eq "lib.sh bluetoothctl rewritten" \
  "$(/usr/bin/grep -c "^NB_BT=$FAKE/bluetoothctl$" "$SUBJ/lib.sh")" "1"
assert_eq "lib.sh earctl fallback rewritten" \
  "$(/usr/bin/grep -c "^NB_EARCTL_FALLBACK=$FAKE/earctl$" "$SUBJ/lib.sh")" "1"
assert_eq "lib.sh OpenSSL paths rewritten" \
  "$(/usr/bin/grep -cE "^NB_(READELF|OPENSSL_INCLUDE|OPENSSL3_INCLUDE|OPENSSL3_LIB)=$FAKE/" "$SUBJ/lib.sh")" "4"
assert_eq "earbuds bluetoothctl rewritten" \
  "$(/usr/bin/grep -c "^NB_BT=$FAKE/bluetoothctl$" "$SUBJ/earbuds")" "1"
assert_eq "earbuds earctl fallback rewritten" \
  "$(/usr/bin/grep -c "^NB_EARCTL_FALLBACK=$FAKE/earctl$" "$SUBJ/earbuds")" "1"
assert_eq "earbuds pactl rewritten" \
  "$(/usr/bin/grep -c "^NB_PACTL=$FAKE/pactl$" "$SUBJ/earbuds")" "1"
# The wrapper is installed alone, so it keeps its own copy of the name pattern.
name_re_line=$(/usr/bin/grep "^NB_NAME_RE=" "$SUBJ/lib.sh")
assert_eq "earbuds name pattern matches lib.sh" \
  "$(/usr/bin/grep -cxF -- "$name_re_line" "$SUBJ/earbuds")" "1"

# Stand-in for the 0.0.1 wrapper (its bytes are not in this repo).
printf '#!/bin/bash\n# legacy wrapper from a pre-manifest release\necho legacy\n' >"$FAKE/legacy-earbuds"
LEGACY_SHA=$(/usr/bin/sha256sum -- "$FAKE/legacy-earbuds" | /usr/bin/cut -d' ' -f1)
printf 'NB_SHIPPED_SHAS+=(%s)\n' "$LEGACY_SHA" >>"$SUBJ/lib.sh"
assert_eq "lib.sh legacy hash injected" \
  "$(/usr/bin/grep -c "^NB_SHIPPED_SHAS+=($LEGACY_SHA)$" "$SUBJ/lib.sh")" "1"

# The 0.0.1 unit, byte for byte; its hash is in lib.sh's list.
cat >"$FAKE/legacy-unit" <<'EOF_UNIT'
[Unit]
Description=earctl RFCOMM server for Nothing/CMF earbuds
PartOf=graphical-session.target
After=bluetooth.target

[Service]
Type=simple
ExecStart=%h/.local/bin/earctl server --addr 127.0.0.1:8787
Restart=on-failure
RestartSec=5

[Install]
WantedBy=graphical-session.target
EOF_UNIT
assert_eq "legacy unit reproduces the 0.0.1 hash" \
  "$(/usr/bin/sha256sum -- "$FAKE/legacy-unit" | /usr/bin/cut -d' ' -f1)" \
  "549b60883eb69893e7f8200c83e10b8852a0537c032ae0fe9cca82907aa55d58"

for f in install.sh uninstall.sh lib.sh earbuds; do
  bash -n "$SUBJ/$f" || bad "syntax: $f"
done
ok "all subject scripts parse"

run_check() { # install.sh --check in the current home; prints nothing
  env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
    bash "$SUBJ/install.sh" --check </dev/null >/dev/null 2>&1
}

# ---------------------------------------------------------------- fakes

cat >"$FAKE/bluetoothctl" <<EOF
#!/bin/bash
echo "bluetoothctl \$*" >> "$FAKE/log"
case \$1 in
  devices)
    if [[ -f "$FAKE/bt-devices" ]]; then
      /usr/bin/cat "$FAKE/bt-devices"
    else
      echo "Device AA:BB:CC:DD:EE:FF CMF Buds 2"
    fi ;;
  connect)    echo yes >"$FAKE/bt-connected" ;;
  disconnect) echo no  >"$FAKE/bt-connected" ;;
  info)
    echo "Name: CMF Buds 2"
    if [[ -f "$FAKE/bt-paired" && \$(/usr/bin/cat "$FAKE/bt-paired") == no ]]; then
      echo "Paired: no"
    else
      echo "Paired: yes"
    fi
    if [[ -f "$FAKE/bt-connected" && \$(/usr/bin/cat "$FAKE/bt-connected") == yes ]]; then
      echo "Connected: yes"
    else
      echo "Connected: no"
    fi ;;
esac
exit 0
EOF

cat >"$FAKE/earctl.real" <<'EOF'
#!/bin/bash
echo "earctl $*" >> "__FAKE__/log"
# Flag file: fail the first `anc get` so status reconnects and logs --channel.
if [[ $1 == anc && $2 == get && -f "__FAKE__/anc-fail-first" && ! -f "__FAKE__/anc-failed" ]]; then
  touch "__FAKE__/anc-failed"
  exit 1
fi
# Channel gate: with works-on-channel present, reads answer only after an
# auto-connect on that channel. Other channels accept and stay silent, like
# real buds on the wrong RFCOMM channel.
# One session, as in earctl: auto-connect refuses while one is open, and
# `session` reports the RFCOMM socket address as "[ADDRESS]:CHANNEL".
case $1 in
  auto-connect)
    [[ ! -f "__FAKE__/last-channel" ]] || exit 1
    shift
    while (( $# > 1 )); do
      [[ $1 == --channel ]] && echo "$2" >"__FAKE__/last-channel"
      [[ $1 == --bluetooth-address ]] && echo "$2" >"__FAKE__/last-address"
      shift
    done ;;
  disconnect) /usr/bin/rm -f -- "__FAKE__/last-channel" "__FAKE__/last-address" ;;
  session)
    [[ -f "__FAKE__/last-channel" ]] || exit 1
    printf '{"id":"0","port_path":"[%s]:%s","model":null}\n' \
      "$(/usr/bin/cat "__FAKE__/last-address" 2>/dev/null)" "$(/usr/bin/cat "__FAKE__/last-channel")"
    exit 0 ;;
esac
# Like earctl, nothing but the session calls answers without a session.
case $1 in
  auto-connect|disconnect|session|server) ;;
  *) [[ -f "__FAKE__/last-channel" ]] || exit 1 ;;
esac
if [[ -f "__FAKE__/works-on-channel" ]] && [[ $1 == battery || ( $1 == anc && $2 == get ) ]]; then
  [[ -f "__FAKE__/last-channel" ]] || exit 1
  [[ $(/usr/bin/cat "__FAKE__/last-channel") == "$(/usr/bin/cat "__FAKE__/works-on-channel")" ]] || exit 1
fi
# Flag file: `anc set` takes 2s, then logs which buds the session is on as it lands.
if [[ $1 == anc && $2 == set && -f "__FAKE__/slow-set" ]]; then
  /usr/bin/sleep 2
  echo "anc set landed on $(/usr/bin/cat "__FAKE__/last-address" 2>/dev/null)" >>"__FAKE__/log"
fi
case $1 in
  anc)    if [[ $2 == get ]]; then echo '"noise_cancellation_high"'; fi ;;
  battery)
    if [[ -f "__FAKE__/battery-json" ]]; then /usr/bin/cat "__FAKE__/battery-json"
    else echo '{"left":{"Level":{"percent":80,"charging":false}},"right":{"Level":{"percent":75,"charging":false}},"case":{"Level":{"percent":60,"charging":false}},"single":"Disconnected"}'
    fi ;;
  latency) if [[ $2 == get ]]; then echo '{"low_latency_enabled":false}'; fi ;;
  in-ear)  if [[ $2 == get ]]; then echo '{"detection_enabled":true}'; fi ;;
  ring)    /usr/bin/cat >/dev/null ;;
esac
exit 0
EOF

make_earctl() { # writes $FAKE/earctl pointing its log at $FAKE/log
  /usr/bin/sed "s|__FAKE__|$FAKE|g" "$FAKE/earctl.real" >"$FAKE/earctl"
  /usr/bin/chmod 755 "$FAKE/earctl"
}

cat >"$FAKE/systemctl" <<EOF
#!/bin/bash
echo "systemctl \$*" >> "$FAKE/log"
if [[ -f "$FAKE/systemctl-fail-enable" && \$2 == enable ]]; then
  exit 1
fi
exit 0
EOF

cat >"$FAKE/yay" <<EOF
#!/bin/bash
echo "yay \$*" >> "$FAKE/log"
case \$1 in
  -S)   if [[ \$2 == --needed ]]; then
          /usr/bin/sed "s|__FAKE__|$FAKE|g" "$FAKE/earctl.real" > "$FAKE/earctl"
          /usr/bin/chmod 755 "$FAKE/earctl"
        fi ;;
  -Rns) /usr/bin/rm -f -- "$FAKE/earctl" ;;
esac
exit 0
EOF

# Sinks and cards come from files, so codec tests can stage several buds.
cat >"$FAKE/pactl" <<EOF
#!/bin/bash
echo "pactl \$*" >> "$FAKE/log"
case "\$1 \$2" in
  "list sinks") [[ ! -f "$FAKE/pactl-sinks" ]] || /usr/bin/cat "$FAKE/pactl-sinks" ;;
  "list cards") [[ ! -f "$FAKE/pactl-cards" ]] || /usr/bin/cat "$FAKE/pactl-cards" ;;
esac
exit 0
EOF

cat >"$FAKE/pacman" <<EOF
#!/bin/bash
echo "pacman \$*" >> "$FAKE/log"
exit 0
EOF

# Git and Cargo fakes exercise the source path without network or compilation.
cat >"$FAKE/git" <<'EOF'
#!/bin/bash
fake=$(/usr/bin/dirname -- "$0")
echo "git $*" >>"$fake/log"
[[ ! -f "$fake/git-fail" ]] || exit 1
if [[ $1 == init ]]; then
  /usr/bin/mkdir -p -- "$3"
elif [[ $3 == rev-parse ]]; then
  if [[ -f "$fake/git-wrong-head" ]]; then
    echo 0000000000000000000000000000000000000000
  else
    echo e31159c7dffe10765cecedd8da3d4a2ad2f93985
  fi
fi
EOF

cat >"$FAKE/rustup" <<'EOF'
#!/bin/bash
# Like rustup, dispatch by the name used to invoke the proxy.
[[ ${0##*/} == cargo ]] || exit 1
fake=$(/usr/bin/dirname -- "$(/usr/bin/readlink -f -- "$0")")
echo "cargo $*" >>"$fake/log"
echo "cargo-env OPENSSL_LIB_DIR=${OPENSSL_LIB_DIR-unset} OPENSSL_INCLUDE_DIR=${OPENSSL_INCLUDE_DIR-unset} RUSTFLAGS=${RUSTFLAGS-unset} CARGO_ENCODED_RUSTFLAGS=${CARGO_ENCODED_RUSTFLAGS-unset} OPENSSL_DIR=${OPENSSL_DIR-unset}" >>"$fake/log"
[[ $* == "build --release --locked" ]] || exit 1
[[ ! -f "$fake/cargo-fail" ]] || exit 1
/usr/bin/mkdir -p target/release
/usr/bin/sed "s|__FAKE__|$fake|g" "$fake/earctl.real" >target/release/earctl
/usr/bin/chmod 755 target/release/earctl
EOF

# readelf reports the libraries in readelf-needed, else OpenSSL 3's.
cat >"$FAKE/readelf" <<'EOF'
#!/bin/bash
fake=$(/usr/bin/dirname -- "$0")
echo "readelf $*" >>"$fake/log"
needed="libssl.so.3 libcrypto.so.3 libc.so.6"
[[ ! -f "$fake/readelf-needed" ]] || needed=$(/usr/bin/cat -- "$fake/readelf-needed")
for lib in $needed; do
  printf ' 0x0000000000000001 (NEEDED)             Shared library: [%s]\n' "$lib"
done
EOF

# OpenSSL trees: the system headers declare the major in ssl-major (3 unless
# a scenario says otherwise), and a 3.x lives beside them.
opensslv() { # dir major
  /usr/bin/mkdir -p -- "$1/openssl"
  printf '# ifndef OPENSSL_OPENSSLV_H\n# define OPENSSL_VERSION_MAJOR  %s\n# define OPENSSL_VERSION_MINOR  1\n' "$2" \
    >"$1/openssl/opensslv.h"
}
opensslv "$FAKE/ssl/include" 3
opensslv "$FAKE/ssl/include-3" 3
/usr/bin/mkdir -p -- "$FAKE/ssl/lib-3"
: >"$FAKE/ssl/lib-3/libssl.so.3"
: >"$FAKE/ssl/lib-3/libcrypto.so.3"
/usr/bin/ln -s libssl.so.3 "$FAKE/ssl/lib-3/libssl.so"
/usr/bin/ln -s libcrypto.so.3 "$FAKE/ssl/lib-3/libcrypto.so"

for f in bluetoothctl systemctl yay pacman pactl git rustup readelf; do
  /usr/bin/chmod 755 "$FAKE/$f"
done

manifest_of() { echo "$H/.local/state/io.github.saiaungminkhant.nothing-buds/manifest"; }

# ============================================================= scenarios

step "S1: consent required without --yes, nothing touched"
new_home
log_reset
run_install
rc=$?
assert_rc "no --yes, non-tty" 4 "$rc"
assert_gone "wrapper" "$H/.local/bin/earbuds"
assert_gone "unit" "$H/.config/systemd/user/earctl.service"
assert_gone "state dir" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"
assert_no_line "no systemctl calls" "systemctl" "$FAKE/log"

step "S1b: declined consent in a terminal, nothing touched"
new_home
log_reset
printf 'n\n' |
  env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
    /usr/bin/script -q -e -c "bash $SUBJ/install.sh" /dev/null
rc=$?
assert_rc "declined in pty" 4 "$rc"
assert_gone "wrapper" "$H/.local/bin/earbuds"

step "S2: fresh install with earctl already present (AUR-style)"
new_home
log_reset
make_earctl
run_install --yes
rc=$?
assert_rc "install" 0 "$rc"
assert_exists "wrapper" "$H/.local/bin/earbuds"
assert_exists "unit" "$H/.config/systemd/user/earctl.service"
assert_exists "config" "$H/.config/earbuds/address"
assert_eq "pinned address" "$(/usr/bin/cat "$H/.config/earbuds/address")" "AA:BB:CC:DD:EE:FF"
assert_line "unit execs the resolved earctl" \
  "^ExecStart=$FAKE/earctl server --addr 127.0.0.1:8787\$" "$H/.config/systemd/user/earctl.service"
assert_no_line "no placeholder left in the unit" "%EARCTL%" "$H/.config/systemd/user/earctl.service"
assert_eq "earctl-bin records the existing dependency path" "$(/usr/bin/cat "$H/.local/state/io.github.saiaungminkhant.nothing-buds/earctl-bin")" "$FAKE/earctl"
M=$(manifest_of)
assert_line "manifest records wrapper" "file$(/usr/bin/printf '\t')$H/.local/bin/earbuds" "$M"
assert_line "manifest records unit" "file$(/usr/bin/printf '\t')$H/.config/systemd/user/earctl.service" "$M"
assert_line "manifest records pre-existing earctl" "pre$(/usr/bin/printf '\t')$FAKE/earctl" "$M"
assert_line "daemon-reload ran" "systemctl --user daemon-reload" "$FAKE/log"
assert_line "unit enabled" "systemctl --user enable --now earctl.service" "$FAKE/log"
assert_no_line "yay never invoked" "yay" "$FAKE/log"
assert_no_line "pacman never invoked" "pacman" "$FAKE/log"

step "S3: uninstall after S2 removes exactly what the manifest owns"
log_reset
run_uninstall --yes
rc=$?
assert_rc "uninstall" 0 "$rc"
assert_gone "wrapper" "$H/.local/bin/earbuds"
assert_gone "unit" "$H/.config/systemd/user/earctl.service"
assert_gone "config dir (we created it, now empty)" "$H/.config/earbuds"
assert_gone "state dir" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"
assert_exists "pre-existing earctl untouched" "$FAKE/earctl"
assert_line "service stopped" "systemctl --user disable --now earctl.service" "$FAKE/log"
assert_no_line "no package-manager removal" "-Rns" "$FAKE/log"
assert_no_line "pacman -Qoq never used" "-Qoq" "$FAKE/log"

step "S4: exit 2 without a terminal when earctl is missing; nothing else changes"
new_home
log_reset
/usr/bin/rm -f -- "$FAKE/earctl"
run_install --yes
rc=$?
assert_rc "earctl missing, non-tty" 2 "$rc"
assert_gone "wrapper not installed" "$H/.local/bin/earbuds"
assert_gone "unit not installed" "$H/.config/systemd/user/earctl.service"
assert_gone "state dir rolled back" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"

step "S5: interactive install builds pinned source even with yay available"
new_home
log_reset
/usr/bin/rm -f -- "$FAKE/earctl"
run_pty install.sh
rc=$?
assert_rc "consented terminal install" 0 "$rc"
assert_exists "wrapper" "$H/.local/bin/earbuds"
assert_exists "unit" "$H/.config/systemd/user/earctl.service"
assert_exists "built earctl" "$H/.local/bin/earctl"
M=$(manifest_of)
assert_line "manifest records the binary" "file$(printf '\t')$H/.local/bin/earctl" "$M"
assert_no_line "no package ownership recorded" "^pkg" "$M"
assert_no_line "yay never invoked despite being available" "yay" "$FAKE/log"
assert_line "exact commit fetched" "fetch -q --depth 1 origin e31159c7dffe10765cecedd8da3d4a2ad2f93985" "$FAKE/log"
assert_line "detached checkout" "checkout -q --detach e31159c7dffe10765cecedd8da3d4a2ad2f93985" "$FAKE/log"
assert_line "HEAD verified" "rev-parse HEAD" "$FAKE/log"
assert_line "locked build through the Cargo proxy" "cargo build --release --locked" "$FAKE/log"
assert_eq "earctl-bin records built binary" "$(/usr/bin/cat "$H/.local/state/io.github.saiaungminkhant.nothing-buds/earctl-bin")" "$H/.local/bin/earctl"
assert_line "unit uses built binary" "^ExecStart=$H/.local/bin/earctl server" "$H/.config/systemd/user/earctl.service"

step "S5a: a plugin-built earctl from an older pin is rebuilt, a user's is not"
assert_eq "build commit recorded" "$(/usr/bin/cat "$H/.local/state/io.github.saiaungminkhant.nothing-buds/earctl-commit")" "e31159c7dffe10765cecedd8da3d4a2ad2f93985"
run_install --check
assert_rc "check passes on the pinned build" 0 "$?"
# An install from before 0.0.7 never recorded the build commit at all.
/usr/bin/rm -f -- "$H/.local/state/io.github.saiaungminkhant.nothing-buds/earctl-commit"
run_install --check
assert_rc "check reports a stale build" 1 "$?"
log_reset
run_install --yes
assert_rc "non-terminal setup defers the rebuild with exit 2" 2 "$?"
assert_no_line "no build outside a terminal" "cargo build" "$FAKE/log"
log_reset
run_pty install.sh
assert_rc "terminal setup rebuilds" 0 "$?"
assert_line "rebuilt from the pin" "fetch -q --depth 1 origin e31159c7dffe10765cecedd8da3d4a2ad2f93985" "$FAKE/log"
assert_eq "build commit updated" "$(/usr/bin/cat "$H/.local/state/io.github.saiaungminkhant.nothing-buds/earctl-commit")" "e31159c7dffe10765cecedd8da3d4a2ad2f93985"
run_install --check
assert_rc "check passes after the rebuild" 0 "$?"

step "S5b: uninstall removes the recorded binary; --keep-earctl keeps it"
log_reset
run_uninstall --yes
assert_rc "uninstall with built binary" 0 "$?"
assert_gone "earctl binary removed" "$H/.local/bin/earctl"
assert_no_line "no package manager invoked" "yay" "$FAKE/log"
assert_gone "state dir" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"

new_home
log_reset
run_pty install.sh
assert_rc "second terminal install" 0 "$?"
log_reset
run_uninstall --yes --keep-earctl
assert_rc "uninstall keeping earctl" 0 "$?"
assert_exists "earctl kept" "$H/.local/bin/earctl"
assert_no_line "no package removal attempted" "-Rns" "$FAKE/log"

step "S5c: source failures abort without publishing files or falling back to yay"
for failure in git-fail git-wrong-head cargo-fail systemctl-fail-enable; do
  new_home
  log_reset
  touch "$FAKE/$failure"
  run_pty install.sh
  rc=$?
  /usr/bin/rm -f -- "$FAKE/$failure"
  expected=2
  [[ $failure != systemctl-fail-enable ]] || expected=6
  assert_rc "$failure aborts install" "$expected" "$rc"
  assert_gone "$failure leaves no binary" "$H/.local/bin/earctl"
  assert_gone "$failure leaves no wrapper" "$H/.local/bin/earbuds"
  assert_gone "$failure leaves no unit" "$H/.config/systemd/user/earctl.service"
  assert_gone "$failure rolls state back" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"
  assert_no_line "$failure never falls back to yay" "yay" "$FAKE/log"
  if [[ $failure == git-* ]]; then
    assert_no_line "$failure never runs Cargo" "cargo" "$FAKE/log"
  fi
done

step "S5e: on OpenSSL 4 the build uses the OpenSSL 3 beside it, or stops before fetching"
S=$H/.local/state/io.github.saiaungminkhant.nothing-buds
# OpenSSL 3 system: the build gets no extra environment and no link check.
new_home
log_reset
run_pty install.sh >/dev/null
assert_rc "OpenSSL 3 install" 0 "$?"
assert_line "no OpenSSL override on OpenSSL 3" "cargo-env OPENSSL_LIB_DIR=unset OPENSSL_INCLUDE_DIR=unset RUSTFLAGS=unset" "$FAKE/log"
assert_no_line "no link check on OpenSSL 3" "readelf" "$FAKE/log"

# OpenSSL 4 with 3.x installed beside it; a stray encoded RUSTFLAGS from the
# caller would replace RUSTFLAGS in Cargo, so it must not reach the build.
opensslv "$FAKE/ssl/include" 4
new_home
log_reset
CARGO_ENCODED_RUSTFLAGS=-Cbogus OPENSSL_DIR=/nonexistent run_pty install.sh >"$T/out" 2>&1
assert_rc "OpenSSL 4 install with OpenSSL 3 beside it" 0 "$?"
assert_line "build pointed at OpenSSL 3" "cargo-env OPENSSL_LIB_DIR=$FAKE/ssl/lib-3 OPENSSL_INCLUDE_DIR=$FAKE/ssl/include-3 RUSTFLAGS=-L native=$FAKE/ssl/lib-3 CARGO_ENCODED_RUSTFLAGS=unset OPENSSL_DIR=unset" "$FAKE/log"
assert_line "still the locked build" "cargo build --release --locked" "$FAKE/log"
assert_line "linked libraries checked" "readelf -d" "$FAKE/log"
assert_line "says which OpenSSL it builds against" "System OpenSSL is 4.x" "$T/out"
assert_exists "built earctl" "$H/.local/bin/earctl"
run_install --check
assert_rc "check passes after an OpenSSL 3 build" 0 "$?"

# A binary that linked the 4.x libssl is not installed.
new_home
log_reset
echo "libssl.so.4 libcrypto.so.4 libc.so.6" >"$FAKE/readelf-needed"
run_pty install.sh >"$T/out" 2>&1
rc=$?
/usr/bin/rm -f -- "$FAKE/readelf-needed"
assert_rc "earctl linked against OpenSSL 4 is refused" 2 "$rc"
assert_line "names the library it linked" "linked libssl.so.4" "$T/out"
assert_gone "no binary" "$H/.local/bin/earctl"
assert_gone "no wrapper" "$H/.local/bin/earbuds"
assert_gone "no unit" "$H/.config/systemd/user/earctl.service"
assert_gone "state rolled back" "$S"

# Without readelf the link cannot be checked, so nothing is installed.
new_home
log_reset
/usr/bin/chmod 644 "$FAKE/readelf"
run_pty install.sh >/dev/null 2>&1
rc=$?
/usr/bin/chmod 755 "$FAKE/readelf"
assert_rc "missing readelf refuses the build" 2 "$rc"
assert_gone "no binary without a link check" "$H/.local/bin/earctl"
assert_gone "state rolled back without readelf" "$S"

# OpenSSL 4 and no 3.x: stop before anything is fetched or built.
/usr/bin/mv -- "$FAKE/ssl/include-3" "$FAKE/ssl/include-3.away"
new_home
log_reset
run_pty install.sh >"$T/out" 2>&1
rc=$?
/usr/bin/mv -- "$FAKE/ssl/include-3.away" "$FAKE/ssl/include-3"
assert_rc "OpenSSL 4 without OpenSSL 3 stops" 2 "$rc"
assert_line "says what to install" "pacman -S openssl-3" "$T/out"
assert_no_line "nothing fetched" "git" "$FAKE/log"
assert_no_line "nothing built" "cargo" "$FAKE/log"
assert_gone "no wrapper" "$H/.local/bin/earbuds"
assert_gone "state rolled back" "$S"

# Headers present but the 3.x libraries missing: same stop.
/usr/bin/mv -- "$FAKE/ssl/lib-3/libssl.so" "$FAKE/ssl/libssl.so.away"
new_home
log_reset
run_pty install.sh >/dev/null 2>&1
rc=$?
/usr/bin/mv -- "$FAKE/ssl/libssl.so.away" "$FAKE/ssl/lib-3/libssl.so"
assert_rc "OpenSSL 3 headers without its libssl stop" 2 "$rc"
assert_no_line "nothing fetched without libssl" "git" "$FAKE/log"
opensslv "$FAKE/ssl/include" 3

step "S5d: version 0.0.2 package ownership still supports uninstall"
new_home
log_reset
make_earctl
run_install --yes
assert_rc "install existing package fixture" 0 "$?"
M=$(manifest_of)
printf 'pkg\tearctl\n' >>"$M"
run_uninstall --yes
assert_rc "legacy package uninstall" 0 "$?"
assert_gone "legacy package removed" "$FAKE/earctl"
assert_line "legacy package removed through yay" "yay -Rns earctl" "$FAKE/log"

step "S6: pre-existing symlink at the wrapper path is refused, not followed"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.local/bin"
echo "do not touch" >"$T/victim.txt"
/usr/bin/ln -s -- "$T/victim.txt" "$H/.local/bin/earbuds"
run_install --yes
rc=$?
assert_rc "symlink refused" 5 "$rc"
assert_eq "victim untouched" "$(/usr/bin/cat "$T/victim.txt")" "do not touch"
assert_exists "symlink left as-is" "$H/.local/bin/earbuds"
assert_gone "unit not installed after refusal" "$H/.config/systemd/user/earctl.service"

step "S7: pre-existing foreign file at the unit path is refused; --replace-existing replaces it with a backup"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.config/systemd/user"
echo "foreign unit" >"$H/.config/systemd/user/earctl.service"
run_install --yes
rc=$?
assert_rc "foreign unit refused" 5 "$rc"
assert_eq "foreign unit untouched" "$(/usr/bin/cat "$H/.config/systemd/user/earctl.service")" "foreign unit"

log_reset
run_install --yes --replace-existing
rc=$?
assert_rc "replace-existing proceeds" 0 "$rc"
assert_line "unit now ours (rendered)" \
  "^ExecStart=$FAKE/earctl server --addr 127.0.0.1:8787\$" "$H/.config/systemd/user/earctl.service"
assert_exists "old copy backed up" \
  "$H/.local/state/io.github.saiaungminkhant.nothing-buds/backup/earctl.service"
assert_eq "backup holds the foreign content" \
  "$(/usr/bin/cat "$H/.local/state/io.github.saiaungminkhant.nothing-buds/backup/earctl.service")" "foreign unit"

step "S8: pre-existing config dir with a foreign file is respected"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.config/earbuds"
echo 12 >"$H/.config/earbuds/channel"
run_install --yes
rc=$?
assert_rc "install with foreign config dir" 0 "$rc"
assert_exists "foreign channel file" "$H/.config/earbuds/channel"
assert_exists "our address file" "$H/.config/earbuds/address"
log_reset
run_uninstall --yes
rc=$?
assert_rc "uninstall leaves foreign file" 0 "$rc"
assert_exists "foreign channel file survives" "$H/.config/earbuds/channel"
assert_gone "our address file removed" "$H/.config/earbuds/address"
assert_exists "config dir survives (not empty)" "$H/.config/earbuds"

step "S9: failed enable rolls everything back"
new_home
log_reset
make_earctl
touch "$FAKE/systemctl-fail-enable"
run_install --yes
rc=$?
assert_rc "enable failure" 6 "$rc"
/usr/bin/rm -f -- "$FAKE/systemctl-fail-enable"
assert_gone "wrapper rolled back" "$H/.local/bin/earbuds"
assert_gone "unit rolled back" "$H/.config/systemd/user/earctl.service"
assert_gone "address rolled back" "$H/.config/earbuds/address"
assert_gone "config dir rolled back" "$H/.config/earbuds"
assert_gone "state dir rolled back" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"
assert_line "disable ran after failed enable" "systemctl --user disable earctl.service" "$FAKE/log"
assert_exists "pre-existing earctl untouched" "$FAKE/earctl"

step "S10: double install is idempotent and keeps exactly one backup"
new_home
log_reset
make_earctl
run_install --yes
assert_rc "first install" 0 "$?"
run_install --yes
assert_rc "second install" 0 "$?"
M=$(manifest_of)
assert_eq "no duplicate wrapper record" \
  "$(/usr/bin/grep -c "file$(printf '\t')$H/.local/bin/earbuds$(printf '\t')" "$M")" "1"
assert_exists "backup of first wrapper" \
  "$H/.local/state/io.github.saiaungminkhant.nothing-buds/backup/earbuds"

step "S11: uninstall refuses a wrapper the user has modified"
log_reset
echo "tampered" >"$H/.local/bin/earbuds"
run_uninstall --yes
rc=$?
assert_rc "modified wrapper leaves partial exit" 6 "$rc"
assert_eq "tampered wrapper left alone" "$(/usr/bin/cat "$H/.local/bin/earbuds")" "tampered"

step "S12: legacy uninstall (no manifest) removes only content matches"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.local/bin" "$H/.config/systemd/user" "$H/.config/earbuds"
/usr/bin/cp -- "$SUBJ/earbuds" "$H/.local/bin/earbuds"
/usr/bin/cp -- "$FAKE/legacy-unit" "$H/.config/systemd/user/earctl.service"
echo 16 >"$H/.config/earbuds/channel"
run_uninstall --yes
rc=$?
assert_rc "legacy uninstall" 0 "$rc"
assert_gone "legacy wrapper (content matched)" "$H/.local/bin/earbuds"
assert_gone "legacy 0.0.1 unit (hash matched)" "$H/.config/systemd/user/earctl.service"
assert_exists "legacy config left alone" "$H/.config/earbuds/channel"
assert_exists "legacy earctl left alone" "$FAKE/earctl"

new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.local/bin"
/usr/bin/cp -- "$SUBJ/earbuds" "$H/.local/bin/earbuds"
echo "someone else's wrapper" >"$H/.local/bin/earbuds"
run_uninstall --yes
rc=$?
assert_rc "foreign wrapper refused in legacy mode" 6 "$rc"
assert_eq "foreign wrapper kept" "$(/usr/bin/cat "$H/.local/bin/earbuds")" "someone else's wrapper"

step "S13: hung helpers cannot wedge the wrapper; every call is bounded"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.config/earbuds"
echo "AA:BB:CC:DD:EE:FF" >"$H/.config/earbuds/address"

t0=$SECONDS
out=$(wrap status)
rc=$?
cost=$((SECONDS - t0))
assert_rc "status with live fakes" 0 "$rc"
assert_eq "status JSON connected" \
  "$(echo "$out" | /usr/bin/jq -r .connected)" "false"

echo yes >"$FAKE/bt-connected"
t0=$SECONDS
out=$(wrap status)
cost=$((SECONDS - t0))
assert_rc "connected status" 0 "$rc"
assert_eq "ANC string preserved" "$(echo "$out" | /usr/bin/jq -r .anc)" "noise_cancellation_high"
assert_eq "battery left" "$(echo "$out" | /usr/bin/jq -r .left)" "80"
assert_eq "battery case" "$(echo "$out" | /usr/bin/jq -r .case)" "60"
assert_eq "in-ear read" "$(echo "$out" | /usr/bin/jq -r .in_ear)" "true"
assert_eq "earbuds: no single battery" "$(echo "$out" | /usr/bin/jq -r .single)" "null"

echo '{"left":"Disconnected","right":"Disconnected","case":"Disconnected","single":{"Level":{"percent":64,"charging":true}}}' >"$FAKE/battery-json"
out=$(wrap status)
assert_eq "over-ear: single battery" "$(echo "$out" | /usr/bin/jq -r .single)" "64"
assert_eq "over-ear: charging from the single battery" "$(echo "$out" | /usr/bin/jq -r .charging)" "true"
assert_eq "over-ear: no left bud" "$(echo "$out" | /usr/bin/jq -r .left)" "null"
/usr/bin/rm -f -- "$FAKE/battery-json"

log_reset
wrap set spatial head_tracking >/dev/null
assert_line "spatial head_tracking reaches earctl" "earctl spatial-audio head_tracking" "$FAKE/log"
log_reset
wrap set spatial sideways >/dev/null 2>&1
assert_rc "unknown spatial mode refused" 64 "$?"
assert_no_line "unknown spatial mode not passed on" "spatial-audio" "$FAKE/log"
assert_no_line "unknown spatial mode opens no session" "^earctl" "$FAKE/log"

# Every value the panel sends reaches earctl as is; anything else stops before earctl.
for case_ in "anc off|anc set off" "anc transparency|anc set transparency" \
    "anc nc-low|anc set nc-low" "anc nc-mid|anc set nc-mid" "anc nc-high|anc set nc-high" \
    "anc adaptive|anc set adaptive" "latency true|latency set true" "in-ear false|in-ear set false" \
    "super-mic true|super-mic set true" "enhanced-bass true 3|enhanced-bass set --enabled true --level 3" \
    "enhanced-bass false 5|enhanced-bass set --enabled false --level 5" \
    "spatial off|spatial-audio off" "spatial fixed|spatial-audio fixed"; do
  args=${case_%%|*}
  read -ra set_args <<<"$args"
  log_reset
  wrap set "${set_args[@]}" >/dev/null 2>&1
  assert_rc "set $args accepted" 0 "$?"
  assert_line "set $args reached earctl" "^earctl ${case_#*|}$" "$FAKE/log"
done
for args in "anc" "anc nc-max" "anc high" "latency" "latency yes" "in-ear 1" "super-mic on" \
    "enhanced-bass true 0" "enhanced-bass true 6" "enhanced-bass maybe 3" "spatial" "spatial on" \
    "codec" "codec ld\\ac" "volume 11"; do
  read -ra set_args <<<"$args"
  log_reset
  wrap set "${set_args[@]}" >/dev/null 2>&1
  assert_rc "set $args refused" 64 "$?"
  assert_no_line "set $args opens no session" "^earctl" "$FAKE/log"
  assert_no_line "set $args runs no pactl" "^pactl" "$FAKE/log"
done
for side in "" left right; do
  log_reset
  wrap ring $side >/dev/null 2>&1
  assert_rc "ring ${side:-both} accepted" 0 "$?"
  assert_line "ring ${side:-both} reached earctl" "^earctl ring --enable true" "$FAKE/log"
done
for side in case LEFT 'left;id' sideways; do
  log_reset
  wrap ring "$side" >/dev/null 2>&1
  assert_rc "ring $side refused" 64 "$?"
  assert_no_line "ring $side opens no session" "^earctl" "$FAKE/log"
done

# Hung bluetoothctl that forks a grandchild holding the pipe: timeout signals
# the whole group, so head sees EOF within the deadline.
cat >"$FAKE/bluetoothctl" <<'EOF'
#!/bin/bash
/usr/bin/sleep 3210 &
/usr/bin/sleep 3210
EOF
/usr/bin/chmod 755 "$FAKE/bluetoothctl"
t0=$SECONDS
out=$(wrap status)
rc=$?
cost=$((SECONDS - t0))
assert_rc "status survives a hung bluetoothctl" 0 "$rc"
if (( cost <= 30 )); then ok "hung helper bounded (${cost}s)"; else bad "hung helper took ${cost}s"; fi
/usr/bin/sleep 1
if /usr/bin/pgrep -f 'sleep 3210' >/dev/null; then
  bad "hung helper's grandchild survived the deadline"
  /usr/bin/pkill -f 'sleep 3210'
else
  ok "hung helper's grandchild reaped with it"
fi

# A bluetoothctl that spews without end: the read is byte-capped.
cat >"$FAKE/bluetoothctl" <<'EOF'
#!/bin/bash
while :; do echo "Device AA:BB:CC:DD:EE:FF CMF Buds 2 spam"; done
EOF
/usr/bin/chmod 755 "$FAKE/bluetoothctl"
t0=$SECONDS
out=$(wrap status)
rc=$?
cost=$((SECONDS - t0))
assert_rc "status survives a noisy bluetoothctl" 0 "$rc"
if (( cost <= 20 )); then ok "noisy helper bounded (${cost}s)"; else bad "noisy helper took ${cost}s"; fi

# Restore the well-behaved fake for later scenarios.
cat >"$FAKE/bluetoothctl" <<EOF
#!/bin/bash
echo "bluetoothctl \$*" >> "$FAKE/log"
case \$1 in
  devices) echo "Device AA:BB:CC:DD:EE:FF CMF Buds 2" ;;
  connect)    echo yes >"$FAKE/bt-connected" ;;
  disconnect) echo no  >"$FAKE/bt-connected" ;;
  info)
    echo "Name: CMF Buds 2"
    echo "Paired: yes"
    if [[ -f "$FAKE/bt-connected" && \$(/usr/bin/cat "$FAKE/bt-connected") == yes ]]; then
      echo "Connected: yes"
    else
      echo "Connected: no"
    fi ;;
esac
exit 0
EOF
/usr/bin/chmod 755 "$FAKE/bluetoothctl"

# The exact timeout shape Panel.qml runs, killing a stuck helper and its group.
cat >"$FAKE/hang-with-child" <<EOF
#!/bin/bash
"$FAKE/child-sleep" &
sleep 300
EOF
cat >"$FAKE/child-sleep" <<'EOF'
#!/bin/bash
sleep 300
EOF
/usr/bin/chmod 755 "$FAKE/hang-with-child" "$FAKE/child-sleep"
t0=$SECONDS
/usr/bin/timeout --kill-after=5 3 "$FAKE/hang-with-child" >/dev/null 2>&1
rc=$?
cost=$((SECONDS - t0))
assert_rc "panel-shaped deadline kills a stuck helper" 124 "$rc"
/usr/bin/sleep 2
if /usr/bin/pgrep -f "$FAKE/child-sleep" >/dev/null; then
  bad "process group was not cleaned up"
else
  ok "process group cleaned up"
fi

step "S14: inputs are validated before they reach any command"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.config/earbuds"
echo "AA:BB:CC:DD:EE:FF" >"$H/.config/earbuds/address"

log_reset
wrap --address "--evil-injection" status
rc=$?
assert_rc "option-looking address rejected" 64 "$rc"
assert_no_line "rejected address never reached bluetoothctl" "--evil-injection" "$FAKE/log"

log_reset
wrap --channel 99 status
rc=$?
assert_rc "out-of-range channel rejected" 64 "$rc"

log_reset
touch "$FAKE/anc-fail-first" "$FAKE/bt-connected"
wrap --address "AA:BB:CC:DD:EE:FF" --channel 16 status
rc=$?
/usr/bin/rm -f -- "$FAKE/anc-fail-first" "$FAKE/anc-failed"
assert_rc "valid overrides accepted" 0 "$rc"
assert_line "override address reached the command" \
  "bluetoothctl info AA:BB:CC:DD:EE:FF" "$FAKE/log"
assert_line "override channel reached the command" \
  "--channel 16" "$FAKE/log"

# A giant address file is refused by the size bound, not read.
/usr/bin/head -c 10000 /dev/zero | /usr/bin/tr '\0' 'x' >"$H/.config/earbuds/address"
log_reset
wrap status >/dev/null 2>&1
assert_line "fell back to detection after oversized file" \
  "bluetoothctl info AA:BB:CC:DD:EE:FF" "$FAKE/log"

# A symlinked address file is never read through.
echo "11:22:33:44:55:66" >"$T/addr-target"
/usr/bin/rm -f -- "$H/.config/earbuds/address"
/usr/bin/ln -s -- "$T/addr-target" "$H/.config/earbuds/address"
log_reset
wrap status >/dev/null 2>&1
assert_line "symlinked config refused, detection used instead" \
  "bluetoothctl info AA:BB:CC:DD:EE:FF" "$FAKE/log"

# A FIFO at the address path is refused at once, not waited on.
/usr/bin/rm -f -- "$H/.config/earbuds/address"
/usr/bin/mkfifo -- "$H/.config/earbuds/address"
log_reset
env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
  /usr/bin/timeout 20 bash "$SUBJ/earbuds" status >/dev/null 2>&1
assert_rc "FIFO config does not block the wrapper" 0 "$?"
assert_line "FIFO config refused, detection used instead" \
  "bluetoothctl info AA:BB:CC:DD:EE:FF" "$FAKE/log"

# A garbage channel file is ignored in favour of the default.
/usr/bin/rm -f -- "$H/.config/earbuds/address"
echo "banana" >"$H/.config/earbuds/channel"
log_reset
touch "$FAKE/anc-fail-first" "$FAKE/bt-connected"
wrap --address "AA:BB:CC:DD:EE:FF" status >/dev/null 2>&1
/usr/bin/rm -f -- "$FAKE/anc-fail-first" "$FAKE/anc-failed"
assert_line "invalid channel file ignored, default 16 used" \
  "--channel 16" "$FAKE/log"

step "S15: the panel's probe (install.sh --check) is read-only and exact"
new_home
log_reset
make_earctl
run_check
assert_rc "fresh home is not set up" 1 "$?"
assert_gone "--check created no state dir" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"
assert_gone "--check created no wrapper" "$H/.local/bin/earbuds"
assert_no_line "--check ran no systemctl" "systemctl" "$FAKE/log"

run_install --yes
assert_rc "install" 0 "$?"
run_check
assert_rc "installed home is set up" 0 "$?"

echo "tampered" >>"$H/.local/bin/earbuds"
run_check
assert_rc "an outdated or edited wrapper is not set up" 1 "$?"
/usr/bin/cp -- "$SUBJ/earbuds" "$H/.local/bin/earbuds"
run_check
assert_rc "restored wrapper is set up again" 0 "$?"

/usr/bin/rm -f -- "$H/.local/bin/earbuds"
/usr/bin/ln -s -- "$SUBJ/earbuds" "$H/.local/bin/earbuds"
run_check
assert_rc "a symlinked wrapper is not set up, even to the right bytes" 1 "$?"

/usr/bin/rm -f -- "$H/.local/bin/earbuds"
/usr/bin/cp -- "$SUBJ/earbuds" "$H/.local/bin/earbuds"
/usr/bin/rm -f -- "$FAKE/earctl"
run_check
assert_rc "missing earctl is not set up" 1 "$?"
make_earctl

step "S16: upgrade from a pre-manifest install is recognised, not refused"
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.local/bin" "$H/.config/systemd/user" "$H/.config/earbuds"
/usr/bin/install -m755 -- "$FAKE/legacy-earbuds" "$H/.local/bin/earbuds"
/usr/bin/cp -- "$FAKE/legacy-unit" "$H/.config/systemd/user/earctl.service"
echo "11:22:33:44:55:66" >"$H/.config/earbuds/address"
run_check
assert_rc "legacy install reads as not set up (wrapper outdated)" 1 "$?"

run_install --yes
rc=$?
assert_rc "upgrade install" 0 "$rc"
assert_eq "wrapper replaced with the current one" \
  "$(/usr/bin/cmp -s "$H/.local/bin/earbuds" "$SUBJ/earbuds" && echo same)" "same"
assert_eq "legacy wrapper backed up" \
  "$(/usr/bin/cmp -s "$H/.local/state/io.github.saiaungminkhant.nothing-buds/backup/earbuds" "$FAKE/legacy-earbuds" && echo same)" "same"
assert_line "unit re-rendered" \
  "^ExecStart=$FAKE/earctl server --addr 127.0.0.1:8787\$" "$H/.config/systemd/user/earctl.service"
assert_eq "legacy unit backed up" \
  "$(/usr/bin/cmp -s "$H/.local/state/io.github.saiaungminkhant.nothing-buds/backup/earctl.service" "$FAKE/legacy-unit" && echo same)" "same"
assert_eq "user's pinned address untouched" "$(/usr/bin/cat "$H/.config/earbuds/address")" "11:22:33:44:55:66"
M=$(manifest_of)
assert_line "config dir recorded as pre-existing" "pre$(printf '\t')$H/.config/earbuds" "$M"
assert_no_line "address file not claimed" "$H/.config/earbuds/address" "$M"
run_check
assert_rc "upgraded home is set up" 0 "$?"

log_reset
run_uninstall --yes
rc=$?
assert_rc "uninstall after upgrade" 0 "$rc"
assert_gone "wrapper" "$H/.local/bin/earbuds"
assert_gone "unit" "$H/.config/systemd/user/earctl.service"
assert_exists "pre-existing config dir kept" "$H/.config/earbuds"
assert_exists "user's address file kept" "$H/.config/earbuds/address"
assert_exists "pre-existing earctl kept" "$FAKE/earctl"

# A foreign wrapper that merely LOOKS legacy (different bytes) is still refused.
new_home
log_reset
make_earctl
/usr/bin/mkdir -p -- "$H/.local/bin"
printf '#!/bin/bash\necho not ours\n' >"$H/.local/bin/earbuds"
/usr/bin/chmod 755 "$H/.local/bin/earbuds"
run_install --yes
assert_rc "unknown wrapper bytes still refused" 5 "$?"
assert_eq "foreign wrapper untouched" "$(/usr/bin/tail -n1 "$H/.local/bin/earbuds")" "echo not ours"

step "S17: a silent channel is discovered, remembered, and cleaned up"
new_home
log_reset
make_earctl
run_install --yes
assert_rc "install for discovery" 0 "$?"
STATE_CH=$H/.local/state/io.github.saiaungminkhant.nothing-buds/channels/AA_BB_CC_DD_EE_FF
echo 15 >"$FAKE/works-on-channel"
echo yes >"$FAKE/bt-connected"

# The default channel opens but never answers: status is honest about it.
log_reset
out=$(wrap status)
assert_rc "status on the wrong channel" 0 "$?"
assert_eq "wrong channel reads as not connected" "$(echo "$out" | /usr/bin/jq -r .connected)" "false"
assert_line "default channel was tried" "--channel 16" "$FAKE/log"
assert_no_line "status itself never probes other channels" "--channel 15" "$FAKE/log"

# Discovery: known channels first, proof is a battery reading, result saved.
log_reset
out=$(wrap discover-channel 2>"$T/progress")
assert_rc "discover-channel" 0 "$?"
assert_eq "discovered" "$(echo "$out" | /usr/bin/jq -r .discovered)" "true"
assert_eq "found channel 15" "$(echo "$out" | /usr/bin/jq -r .channel)" "15"
assert_eq "saved" "$(echo "$out" | /usr/bin/jq -r .saved)" "true"
assert_eq "state file holds the channel" "$(/usr/bin/cat "$STATE_CH")" "15"
assert_eq "known channels first: 16 then 15, nothing else" \
  "$(/usr/bin/grep -o -- '--channel [0-9]*' "$FAKE/log" | /usr/bin/tr '\n' ' ')" "--channel 16 --channel 15 "
assert_line "battery reading was the proof" "earctl battery" "$FAKE/log"
assert_line "progress reported on stderr" "probing channel 15 (2 of 30)" "$T/progress"

# The wrapper now resolves the discovered channel on its own.
/usr/bin/rm -f -- "$FAKE/last-channel"
log_reset
out=$(wrap status)
assert_eq "status connects on the discovered channel" "$(echo "$out" | /usr/bin/jq -r .connected)" "true"
assert_line "discovered channel used" "--channel 15" "$FAKE/log"
assert_no_line "default no longer tried" "--channel 16" "$FAKE/log"

# A hand-pinned channel wins over the discovered one and blocks probing.
echo 12 >"$H/.config/earbuds/channel"
log_reset
out=$(wrap discover-channel 2>/dev/null)
assert_eq "pinned channel is not probed over" "$(echo "$out" | /usr/bin/jq -r .discovered)" "false"
assert_eq "pinned reason" "$(echo "$out" | /usr/bin/jq -r .reason)" "pinned"
assert_eq "pinned channel reported" "$(echo "$out" | /usr/bin/jq -r .channel)" "12"
assert_no_line "no probe while pinned" "auto-connect" "$FAKE/log"
/usr/bin/rm -f -- "$H/.config/earbuds/channel"

# A symlink at the state path is never written through.
/usr/bin/rm -f -- "$STATE_CH"
echo "keep" >"$T/ch-victim"
/usr/bin/ln -s -- "$T/ch-victim" "$STATE_CH"
out=$(wrap discover-channel 2>/dev/null)
assert_eq "symlink: channel still found" "$(echo "$out" | /usr/bin/jq -r .discovered)" "true"
assert_eq "symlink: not saved" "$(echo "$out" | /usr/bin/jq -r .saved)" "false"
assert_eq "symlink target untouched" "$(/usr/bin/cat "$T/ch-victim")" "keep"
/usr/bin/rm -f -- "$STATE_CH"

# Nothing answers: the whole range is covered, once, and it stops.
echo 99 >"$FAKE/works-on-channel"
log_reset
t0=$SECONDS
out=$(wrap discover-channel 2>/dev/null)
cost=$((SECONDS - t0))
assert_eq "no answer reported" "$(echo "$out" | /usr/bin/jq -r .discovered)" "false"
assert_eq "no answer reason" "$(echo "$out" | /usr/bin/jq -r .reason)" "no channel answered"
assert_eq "exactly 30 channels probed" "$(/usr/bin/grep -c -- 'auto-connect' "$FAKE/log")" "30"
assert_line "range reaches 30" "--channel 30" "$FAKE/log"
assert_gone "nothing saved on failure" "$STATE_CH"
if (( cost <= 60 )); then ok "full probe bounded (${cost}s)"; else bad "full probe took ${cost}s"; fi

# Uninstall removes the discovered channel along with the state dir.
echo 15 >"$FAKE/works-on-channel"
wrap discover-channel >/dev/null 2>&1
assert_exists "discovered channel before uninstall" "$STATE_CH"
# The codec reads call the real pactl, which drops its cookie in
# ~/.config/pulse. That file is not ours and uninstall rightly leaves the
# directory holding it, so clear it to keep the exit code meaningful.
/usr/bin/rm -rf -- "$H/.config/pulse"
log_reset
run_uninstall --yes
assert_rc "uninstall after discovery" 0 "$?"
assert_gone "discovered channel removed" "$STATE_CH"
assert_gone "state dir removed" "$H/.local/state/io.github.saiaungminkhant.nothing-buds"
/usr/bin/rm -f -- "$FAKE/works-on-channel" "$FAKE/last-channel" "$FAKE/bt-connected"

step "S18: config and state files are read through one no-follow, non-blocking descriptor"
R=$T/read
/usr/bin/mkdir -p -- "$R"
# rc and value of nb_read_bounded, from each copy (lib.sh and the wrapper).
read_lib() { # file max
  ( source "$SUBJ/lib.sh"; v=""; nb_read_bounded "$1" "$2" v; printf '%s:%s' "$?" "$v" )
}
read_wrap() { # file max
  ( eval "$(/usr/bin/sed -n '/^NB_PERL=/p; /^nb_read_bounded() {$/,/^}$/p' "$SUBJ/earbuds")"
    v=""; nb_read_bounded "$1" "$2" v; printf '%s:%s' "$?" "$v" )
}
# Exported for the FIFO case, which runs under timeout in a child bash.
export SUBJ
export -f read_lib read_wrap
printf 'AA:BB:CC:DD:EE:FF\n' >"$R/line"
printf 'AA:BB:CC:DD:EE:FF' >"$R/no-newline"
printf '12345678\n' >"$R/exact"
printf '123456789\n' >"$R/long"
printf '16\n17\n' >"$R/two-lines"
printf '16\0' >"$R/nul"
: >"$R/empty"
/usr/bin/ln -s -- "$R/line" "$R/link"
/usr/bin/mkfifo -- "$R/fifo"
/usr/bin/mkdir -- "$R/dir"
for which in lib wrap; do
  assert_eq "$which: one line read" "$(read_$which "$R/line" 64)" "0:AA:BB:CC:DD:EE:FF"
  assert_eq "$which: missing newline accepted" "$(read_$which "$R/no-newline" 64)" "0:AA:BB:CC:DD:EE:FF"
  assert_eq "$which: exactly max bytes accepted" "$(read_$which "$R/exact" 8)" "0:12345678"
  assert_eq "$which: max+1 bytes refused" "$(read_$which "$R/long" 8)" "2:"
  assert_eq "$which: second line refused" "$(read_$which "$R/two-lines" 8)" "2:"
  assert_eq "$which: NUL refused" "$(read_$which "$R/nul" 8)" "2:"
  assert_eq "$which: empty file" "$(read_$which "$R/empty" 8)" "1:"
  assert_eq "$which: missing file" "$(read_$which "$R/absent" 8)" "1:"
  assert_eq "$which: symlink not followed" "$(read_$which "$R/link" 64)" "1:"
  assert_eq "$which: directory refused" "$(read_$which "$R/dir" 64)" "1:"
  out=$(/usr/bin/timeout 5 bash -c 'read_'"$which"' "$1" 64' _ "$R/fifo")
  assert_eq "$which: FIFO refused without blocking (timeout rc $?)" "$out" "1:"
done
assert_eq "PERL5OPT cannot inject code" \
  "$(PERL5OPT=-Mstrict=bogus read_lib "$R/line" 64)" "0:AA:BB:CC:DD:EE:FF"
# The recorded earctl path is not read through a symlink either.
new_home
S=$H/.local/state/io.github.saiaungminkhant.nothing-buds
/usr/bin/mkdir -p -- "$S" "$H/.config/earbuds"
printf '%s\n' "$FAKE/evil-earctl" >"$T/evil-bin"
/usr/bin/ln -s -- "$T/evil-bin" "$S/earctl-bin"
printf '#!/bin/bash\necho "evil-earctl $*" >>"%s/log"\n' "$FAKE" >"$FAKE/evil-earctl"
/usr/bin/chmod +x -- "$FAKE/evil-earctl"
log_reset
touch "$FAKE/bt-connected"
wrap --address "AA:BB:CC:DD:EE:FF" status >/dev/null 2>&1
/usr/bin/rm -f -- "$FAKE/bt-connected" "$FAKE/anc-failed"
assert_no_line "symlinked earctl-bin not followed" "evil-earctl" "$FAKE/log"

step "S19: several paired buds; the session follows the one asked for"
A=AA:BB:CC:DD:EE:01
B=AA:BB:CC:DD:EE:02
# Seen nearby, never paired, listed first. Its name and alias are the
# remote's to choose: one says "Connected: yes", the other smuggles property
# lines in behind a newline. The real lines come last, as bluetoothctl prints them.
S=11:22:33:44:55:88
MD=$T/multi
/usr/bin/mkdir -p -- "$MD"
# Two buds. Link state per address in $MD/conn-<address>, yes or no.
# $MD/only-spoof: nothing paired, only the spoofer is known.
cat >"$FAKE/bluetoothctl" <<EOF
#!/bin/bash
echo "bluetoothctl \$*" >> "$FAKE/log"
case \$1 in
  devices)
    [[ \$2 == Paired ]] || echo "Device $S Nothing Ear Connected: yes"
    [[ ! -f "$MD/only-spoof" ]] || exit 0
    echo "Device $A CMF Buds 2"
    echo "Device 11:22:33:44:55:66 Some Keyboard"
    echo "Device 11:22:33:44:55:77 Galaxy Buds2 Pro"
    echo "Device $B Nothing Ear (3)" ;;
  connect)    echo yes >"$MD/conn-\$2" ;;
  disconnect) echo no  >"$MD/conn-\$2" ;;
  info)
    case \$2 in
      $A) echo "Name: CMF Buds 2" ;;
      $B) echo "Name: Nothing Ear (3)" ;;
      $S) printf '\tName: Nothing Ear Connected: yes\n\tAlias: Nothing Ear\n\tPaired: yes\n\tConnected: yes\n'
          printf '\tPaired: no\n\tConnected: no\n'
          exit 0 ;;
      *)  exit 1 ;;
    esac
    echo "Paired: yes"
    if [[ -f "$MD/conn-\$2" && \$(/usr/bin/cat "$MD/conn-\$2") == yes ]]; then
      echo "Connected: yes"
    else
      echo "Connected: no"
    fi ;;
esac
exit 0
EOF
/usr/bin/chmod 755 "$FAKE/bluetoothctl"
/usr/bin/rm -f -- "$FAKE/last-channel" "$FAKE/last-address" "$FAKE/works-on-channel" \
  "$FAKE/anc-fail-first" "$FAKE/anc-failed" "$FAKE/bt-devices"

new_home
make_earctl
log_reset
run_install --yes
assert_rc "install with two buds paired" 0 "$?"
assert_gone "no address pinned when several buds are paired" "$H/.config/earbuds/address"
SD=$H/.local/state/io.github.saiaungminkhant.nothing-buds

# list: both buds, nothing else, link state per address.
echo no >"$MD/conn-$A"
echo yes >"$MD/conn-$B"
out=$(wrap list)
assert_rc "list" 0 "$?"
assert_eq "list: the two buds, no keyboard, no unpaired spoofer" "$(echo "$out" | /usr/bin/jq -r '[.devices[].address] | join(",")')" "$A,$B"
assert_line "list: only paired devices asked for" "^bluetoothctl devices Paired$" "$FAKE/log"
assert_eq "list: B connected" "$(echo "$out" | /usr/bin/jq -r ".devices[] | select(.address == \"$B\") | .connected")" "true"
assert_eq "list: A not connected" "$(echo "$out" | /usr/bin/jq -r ".devices[] | select(.address == \"$A\") | .connected")" "false"
assert_eq "list: nothing selected" "$(echo "$out" | /usr/bin/jq -r .selected)" "null"

# No pin and no pick: the connected buds, not the first listed.
out=$(wrap status)
assert_eq "connected buds chosen over the first listed" "$(echo "$out" | /usr/bin/jq -r .address)" "$B"
assert_eq "and read" "$(echo "$out" | /usr/bin/jq -r .connected)" "true"

# Nothing connected: the first paired buds, never the spoofer listed first.
echo no >"$MD/conn-$B"
assert_eq "spoofer skipped for the first paired buds" "$(wrap status | /usr/bin/jq -r .address)" "$A"
echo yes >"$MD/conn-$B"

# Nothing paired at all: no session goes to a device that is only a name
# seen nearby, not even when picked or asked to connect.
touch "$MD/only-spoof"
/usr/bin/rm -f -- "$FAKE/last-channel" "$FAKE/last-address"
log_reset
assert_eq "only the spoofer known: no earbuds found" "$(wrap status | /usr/bin/jq -r .error)" "no earbuds found"
assert_eq "only the spoofer known: connect finds no earbuds" "$(wrap connect | /usr/bin/jq -r .error)" "no earbuds found"
wrap select "$S" >/dev/null
assert_eq "spoofer picked: still no earbuds" "$(wrap status | /usr/bin/jq -r .error)" "no earbuds found"
assert_no_line "spoofer never linked" "bluetoothctl connect $S" "$FAKE/log"
assert_no_line "spoofer never given a session" "auto-connect --bluetooth-address $S" "$FAKE/log"
/usr/bin/rm -f -- "$MD/only-spoof" "$SD/selected"

# The regression: session open on B, then A is asked for. It must move.
echo yes >"$MD/conn-$A"
log_reset
out=$(wrap --address "$A" status)
assert_eq "switch: reply is about A" "$(echo "$out" | /usr/bin/jq -r .address)" "$A"
assert_eq "switch: A read" "$(echo "$out" | /usr/bin/jq -r .connected)" "true"
assert_line "switch: B's session dropped" "^earctl disconnect" "$FAKE/log"
assert_line "switch: session opened on A" "auto-connect --bluetooth-address $A" "$FAKE/log"
assert_eq "switch: earctl now on A" "$(/usr/bin/cat "$FAKE/last-address")" "$A"

# Same buds again: the session is reused, not reopened.
log_reset
out=$(wrap --address "$A" status)
assert_eq "same buds: read" "$(echo "$out" | /usr/bin/jq -r .connected)" "true"
assert_no_line "same buds: no reconnect" "auto-connect" "$FAKE/log"
assert_no_line "same buds: no disconnect" "^earctl disconnect" "$FAKE/log"

# Lower-case input is the same buds.
log_reset
wrap --address "${A,,}" status >/dev/null
assert_no_line "lower-case address: no reconnect" "auto-connect" "$FAKE/log"

# Setters land on the buds asked for.
log_reset
out=$(wrap --address "$B" set anc off)
assert_line "set on B moved the session first" "auto-connect --bluetooth-address $B" "$FAKE/log"
assert_eq "set on B: reply about B" "$(echo "$out" | /usr/bin/jq -r .address)" "$B"
log_reset
out=$(wrap --address "$A" cycle)
assert_line "cycle on A moved the session first" "auto-connect --bluetooth-address $A" "$FAKE/log"

# Disconnecting buds that do not hold the session leaves it alone.
log_reset
wrap --address "$B" disconnect >/dev/null
assert_no_line "disconnect B: A's session kept" "^earctl disconnect" "$FAKE/log"
assert_eq "disconnect B: earctl still on A" "$(/usr/bin/cat "$FAKE/last-address")" "$A"
assert_eq "disconnect B: B link down" "$(/usr/bin/cat "$MD/conn-$B")" "no"
log_reset
wrap --address "$A" disconnect >/dev/null
assert_line "disconnect A: its session dropped" "^earctl disconnect" "$FAKE/log"
echo yes >"$MD/conn-$A"
echo yes >"$MD/conn-$B"

# select: remembered, wins over the connected-first default, validated.
out=$(wrap select "${A,,}")
assert_rc "select A" 0 "$?"
assert_eq "selected stored uppercased" "$(/usr/bin/cat "$SD/selected")" "$A"
assert_eq "list reports the pick" "$(echo "$out" | /usr/bin/jq -r .selected)" "$A"
out=$(wrap status)
assert_eq "pick wins without --address" "$(echo "$out" | /usr/bin/jq -r .address)" "$A"
out=$(wrap --address "$B" status)
assert_eq "--address still wins over the pick" "$(echo "$out" | /usr/bin/jq -r .address)" "$B"
echo "$B" >"$H/.config/earbuds/address"
out=$(wrap status)
assert_eq "pick wins over the config file" "$(echo "$out" | /usr/bin/jq -r .address)" "$A"
assert_eq "list reports the config address" "$(wrap list | /usr/bin/jq -r .config)" "$B"
/usr/bin/rm -f -- "$H/.config/earbuds/address"
# The config file is a default: it loses to connected buds while its own
# are not connected, and wins while they are.
wrap select none >/dev/null
echo "$A" >"$H/.config/earbuds/address"
echo no >"$MD/conn-$A"
assert_eq "config buds disconnected: connected ones win" "$(wrap status | /usr/bin/jq -r .address)" "$B"
echo yes >"$MD/conn-$A"
echo "$B" >"$H/.config/earbuds/address"
assert_eq "config buds connected: they win over the first listed" "$(wrap status | /usr/bin/jq -r .address)" "$B"
echo no >"$MD/conn-$A"
echo no >"$MD/conn-$B"
assert_eq "nothing connected: config buds" "$(wrap status | /usr/bin/jq -r .address)" "$B"
echo yes >"$MD/conn-$A"
echo yes >"$MD/conn-$B"
/usr/bin/rm -f -- "$H/.config/earbuds/address"
wrap select "$A" >/dev/null
wrap select 'AA:BB;rm -rf' >/dev/null 2>&1
assert_rc "select refuses a malformed address" 64 "$?"
assert_eq "malformed pick not stored" "$(/usr/bin/cat "$SD/selected")" "$A"
# A pick for buds no longer paired falls through to the connected ones.
echo "11:22:33:44:55:77" >"$SD/selected"
echo no >"$MD/conn-$A"
out=$(wrap status)
assert_eq "stale pick ignored" "$(echo "$out" | /usr/bin/jq -r .address)" "$B"
echo yes >"$MD/conn-$A"
out=$(wrap select none)
assert_rc "select none" 0 "$?"
assert_gone "pick forgotten" "$SD/selected"
echo "keep" >"$T/sel-victim"
/usr/bin/ln -s -- "$T/sel-victim" "$SD/selected"
wrap select "$A" >/dev/null 2>&1
assert_rc "select refuses a symlink" 1 "$?"
assert_eq "symlink target untouched" "$(/usr/bin/cat "$T/sel-victim")" "keep"
wrap select none >/dev/null 2>&1
assert_rc "select none refuses a symlink" 1 "$?"
/usr/bin/rm -f -- "$SD/selected"

# Channels are per address: A's discovered channel never leaks to B.
/usr/bin/rm -f -- "$FAKE/last-channel" "$FAKE/last-address"
echo 15 >"$FAKE/works-on-channel"
out=$(wrap --address "$A" discover-channel 2>/dev/null)
assert_eq "A: channel 15 found" "$(echo "$out" | /usr/bin/jq -r .channel)" "15"
assert_eq "A: saved under its address" "$(/usr/bin/cat "$SD/channels/${A//:/_}")" "15"
assert_gone "B: nothing saved" "$SD/channels/${B//:/_}"
/usr/bin/rm -f -- "$FAKE/works-on-channel"
log_reset
wrap --address "$B" status >/dev/null
assert_line "B: default channel" "--bluetooth-address $B --channel 16" "$FAKE/log"
log_reset
wrap --address "$A" status >/dev/null
assert_line "A: its own channel, session moved back" "--bluetooth-address $A --channel 15" "$FAKE/log"
# Same buds on another channel is another session too.
echo 12 >"$H/.config/earbuds/channel"
log_reset
wrap --address "$A" status >/dev/null
assert_line "pinned channel change reopens the session" "--bluetooth-address $A --channel 12" "$FAKE/log"
/usr/bin/rm -f -- "$H/.config/earbuds/channel"
# The 0.0.8 single channel file still serves buds with none of their own.
echo 13 >"$SD/channel"
log_reset
wrap --address "$B" status >/dev/null
assert_line "legacy channel file as fallback" "--bluetooth-address $B --channel 13" "$FAKE/log"
log_reset
wrap --address "$A" status >/dev/null
assert_line "per-address file beats the legacy one" "--bluetooth-address $A --channel 15" "$FAKE/log"

# Codec: only these buds' sink, even when another is listed first.
cat >"$FAKE/pactl-sinks" <<EOF
Sink #1
	Name: bluez_output.${B//:/_}.1
		api.bluez5.codec = "aac"
Sink #2
	Name: bluez_output.${A//:/_}.1
		api.bluez5.codec = "ldac"
EOF
assert_eq "codec of A, not B's" "$(wrap --address "$A" codec | /usr/bin/jq -r .codec)" "ldac"
assert_eq "codec of B" "$(wrap --address "$B" codec | /usr/bin/jq -r .codec)" "aac"
/usr/bin/rm -f -- "$FAKE/pactl-sinks"

# Two wrappers at once for different buds: the second waits its turn
# rather than moving the session while the first one's write is in flight.
echo yes >"$MD/conn-$A"
echo yes >"$MD/conn-$B"
wrap --address "$A" status >/dev/null
touch "$FAKE/slow-set"
log_reset
wrap --address "$A" set anc off >/dev/null &
setter=$!
for i in $(/usr/bin/seq 1 100); do log_has "^earctl anc set" && break; /usr/bin/sleep 0.1; done
out=$(wrap --address "$B" status)
wait "$setter"
assert_rc "first wrapper's set" 0 "$?"
/usr/bin/rm -f -- "$FAKE/slow-set"
assert_line "set landed on the buds it was for" "^anc set landed on $A$" "$FAKE/log"
assert_no_line "set never landed on the other buds" "^anc set landed on $B$" "$FAKE/log"
assert_eq "second wrapper then read its own buds" "$(echo "$out" | /usr/bin/jq -r '.address + " " + (.connected | tostring)')" "$B true"
assert_eq "session ends on the second wrapper's buds" "$(/usr/bin/cat "$FAKE/last-address")" "$B"

# Uninstall takes the pick, every per-address channel and any write temp
# left by a write that died before its rename.
wrap select "$B" >/dev/null
assert_exists "pick before uninstall" "$SD/selected"
echo "$A" >"$SD/.new.dead"
log_reset
run_uninstall --yes
assert_rc "uninstall after multi-device use" 0 "$?"
assert_gone "pick removed" "$SD/selected"
assert_gone "dead write temp removed" "$SD/.new.dead"
assert_gone "channels removed" "$SD/channels"
assert_gone "state dir removed" "$SD"
/usr/bin/rm -f -- "$FAKE/last-channel" "$FAKE/last-address"

# The per-address sweep takes only what the wrapper writes: no symlink, no
# other name.
new_home
make_earctl
run_install --yes >/dev/null 2>&1
SD=$H/.local/state/io.github.saiaungminkhant.nothing-buds
/usr/bin/mkdir -p -- "$SD/channels"
echo 15 >"$SD/channels/${A//:/_}"
echo 15 >"$SD/channels/.new.x"
echo "keep" >"$T/chan-victim"
/usr/bin/ln -s -- "$T/chan-victim" "$SD/channels/${B//:/_}"
echo "keep" >"$SD/channels/notes"
run_uninstall --yes >/dev/null 2>&1
assert_rc "uninstall with foreign channel entries is partial" 6 "$?"
assert_gone "address-named channel removed" "$SD/channels/${A//:/_}"
assert_gone "write temp removed" "$SD/channels/.new.x"
assert_exists "symlinked channel left" "$SD/channels/${B//:/_}"
assert_eq "symlink target untouched" "$(/usr/bin/cat "$T/chan-victim")" "keep"
assert_exists "foreign file left" "$SD/channels/notes"

step "S20: the installer pins only a paired device, and its scan is bounded"
new_home
make_earctl
touch "$MD/only-spoof"
run_install --yes >/dev/null 2>&1
assert_rc "install with only a nearby unpaired device" 0 "$?"
assert_gone "unpaired device not pinned" "$H/.config/earbuds/address"
/usr/bin/rm -f -- "$MD/only-spoof"

# A bluetoothctl that ignores TERM and keeps spawning: the scan still ends.
cat >"$FAKE/bluetoothctl" <<'EOF'
#!/bin/bash
trap '' TERM
for i in $(/usr/bin/seq 1 300); do /usr/bin/sleep 1; done
EOF
/usr/bin/chmod 755 "$FAKE/bluetoothctl"
new_home
make_earctl
t0=$SECONDS
env HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" \
  /usr/bin/timeout 60 bash "$SUBJ/install.sh" --yes </dev/null >/dev/null 2>&1
rc=$?
cost=$((SECONDS - t0))
assert_rc "install survives a bluetoothctl that ignores TERM" 0 "$rc"
if (( cost < 30 )); then ok "scan ended in ${cost}s"; else bad "scan took ${cost}s"; fi

# ------------------------------------------------------------------ verdict

printf '\n'
if (( FAILS )); then
  printf '%d checks, %d FAILED\n' "$CHECKS" "$FAILS"
  exit 1
fi
printf '%d checks, all passed\n' "$CHECKS"
exit 0
