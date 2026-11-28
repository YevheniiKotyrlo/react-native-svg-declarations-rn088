#!/usr/bin/env bash
# Builds react-native-svg from a branch of a repository (default: software-mansion/react-native-svg
# main) the way it is published (yarn bob, npm pack), installs the tarball in this app beside
# react-native 0.88.1 and typescript 7.0.2, and type-checks App.tsx, which only imports
# react-native-svg, with strict, exactOptionalPropertyTypes and skipLibCheck: false (tsconfig.json).
# The control, Control.tsx (tsconfig.control.json), imports only react-native under the same options:
# what it reports is react-native's own (https://github.com/react/react-native/issues/59647), and
# what App.tsx reports beyond it is what the react-native-svg import adds.
# Usage: ./repro.sh [repository URL] [branch]
# Exit status: 1 while the react-native-svg import adds errors, all of them in
# node_modules/react-native-svg; 0 once it adds none; 2 when a step fails or an error shows elsewhere.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$root/.work"
logs="${REPRO_LOGS:-$root/.logs}"

# The verdict from what the steps printed: ok, defect, or other (with the reason on the same line).
verdict() { # the step that failed (empty when none did), its exit status, tsc's exit status and log, the control's
  local failed="$1" failed_status="$2" check_status="$3" check_log="$4" control_status="$5" control_log="$6"
  local errors control_errors foreign added defects files
  : >"$check_log.added"
  if [ -n "$failed" ]; then echo "other: $failed exited $failed_status"; return; fi
  errors="$(grep -c 'error TS' "$check_log")"
  control_errors="$(grep -c 'error TS' "$control_log")"
  foreign="$(grep 'error TS' "$control_log" | grep -vc '^node_modules/react-native/')"
  if [ "$foreign" -ne 0 ] || { [ "$control_status" -eq 0 ] && [ "$control_errors" -ne 0 ]; } ||
    { [ "$control_status" -ne 0 ] && [ "$control_errors" -eq 0 ]; }; then
    echo "other: the control exited $control_status with $control_errors error(s), $foreign of them outside node_modules/react-native"
    return
  fi
  if { [ "$check_status" -eq 0 ] && [ "$errors" -ne 0 ]; } || { [ "$check_status" -ne 0 ] && [ "$errors" -eq 0 ]; }; then
    echo "other: tsc exited $check_status with $errors error(s)"
    return
  fi
  grep 'error TS' "$control_log" >"$control_log.errors"
  grep 'error TS' "$check_log" | grep -vxF -f "$control_log.errors" >"$check_log.added"
  added="$(grep -c 'error TS' "$check_log.added")"
  if [ "$added" -eq 0 ]; then echo "ok: importing react-native-svg adds no error to the control's $control_errors"; return; fi
  defects="$(grep -c '^node_modules/react-native-svg/' "$check_log.added")"
  if [ "$defects" -ne "$added" ]; then
    echo "other: importing react-native-svg adds $added error(s), $defects of them in node_modules/react-native-svg"
    return
  fi
  files="$(grep -o '^node_modules/react-native-svg/[^(]*' "$check_log.added" | sort -u | wc -l | tr -d ' ')"
  echo "defect: importing react-native-svg adds $added error(s) to the control's $control_errors, all in its declarations ($files file(s))"
}

# The exit status a verdict ends the run with: 0 for ok, 1 for defect, 2 for other.
exit_status() { # verdict
  case "$1" in
    ok:*) return 0 ;;
    defect:*) return 1 ;;
    *) return 2 ;;
  esac
}

run() { # log, directory, command...
  local log="$1" dir="$2" status
  shift 2
  if [ "$dir" = "$root" ]; then echo "\$ $*"; else echo "\$ (cd ${dir#"$root"/} && $*)"; fi
  (cd "$dir" && "$@") >"$log" 2>&1
  status=$?
  echo "  exit $status"
  return "$status"
}

main() {
  local repository="${1:-https://github.com/software-mansion/react-native-svg}" branch="${2:-main}"
  local clone failed="" failed_status=0 check_status=127 control_status=127 commit tarball result status system node_version npm_version
  system="$(uname -srm)" || system=unknown
  node_version="$(node --version)" || return 2
  npm_version="$(npm --version)" || return 2
  echo "System: $system, node $node_version, npm $npm_version"
  rm -rf "$work" "$root/node_modules" "$root/package-lock.json"
  mkdir -p "$work" "$logs"
  : >"$logs/check.log"
  : >"$logs/control.log"
  clone="$work/react-native-svg"
  step() { # name, log, directory, command...
    local name="$1"
    shift
    [ -z "$failed" ] || return 0
    run "$@" || { failed_status=$?; failed="$name"; }
  }
  step "git clone" "$logs/clone.log" "$work" git clone --depth 1 --branch "$branch" "$repository" react-native-svg
  if [ -z "$failed" ]; then
    commit="$(cd "$clone" && git log -1 --format='%H (%cs)')" || { failed_status=$?; failed="git log"; }
    echo "react-native-svg: $repository $branch at $commit"
  fi
  step "yarn install" "$logs/yarn-install.log" "$clone" env PUPPETEER_SKIP_DOWNLOAD=1 npx --yes yarn@1.22.22 install --frozen-lockfile --ignore-scripts --non-interactive
  step "yarn bob" "$logs/bob.log" "$clone" npx --yes yarn@1.22.22 bob
  step "npm pack" "$logs/pack.log" "$clone" npm pack --ignore-scripts --pack-destination ..
  tarball="$(cd "$work" && printf '%s' react-native-svg-*.tgz)" || tarball=react-native-svg-missing.tgz
  step "renaming the tarball" "$logs/rename.log" "$work" mv "$tarball" react-native-svg.tgz
  step "npm install" "$logs/install.log" "$root" npm install --no-audit --no-fund --ignore-scripts --loglevel warn
  if [ -z "$failed" ]; then
    (cd "$root" && node -p '["react-native", "react-native-svg", "typescript", "@types/react"].map((name) => name + " " + require(name + "/package.json").version).join(", ")') ||
      { failed_status=$?; failed="printing the versions"; }
  fi
  if [ -z "$failed" ]; then
    run "$logs/check.log" "$root" npx tsc -p tsconfig.json --pretty false
    check_status=$?
    grep 'error TS' "$logs/check.log" | sed 's/^/  /'
    run "$logs/control.log" "$root" npx tsc -p tsconfig.control.json --pretty false
    control_status=$?
    grep 'error TS' "$logs/control.log" | sed 's/^/  /'
  fi
  result="$(verdict "$failed" "$failed_status" "$check_status" "$logs/check.log" "$control_status" "$logs/control.log")"
  exit_status "$result"
  status=$?
  echo "SUMMARY (exit $status): $result"
  return "$status"
}

if [ "${REPRO_SOURCE_ONLY:-}" != 1 ]; then
  main "$@"
fi
