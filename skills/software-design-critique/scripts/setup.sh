#!/usr/bin/env bash
# 사용법: setup.sh policy|rego|architecture|relations|algorithm|proof ...
# 필요한 것만 설치한다. 위치는 SDC_TOOLS로 바꿀 수 있다(기본값 ~/.software-design-critique).
set -euo pipefail
T="${SDC_TOOLS:-$HOME/.software-design-critique}"; mkdir -p "$T"
[ $# -gt 0 ] || { sed -n 2,3p "$0"; exit 1; }
get() { curl -fsSL --retry 2 -o "$2.part" "$1" && mv "$2.part" "$2"; }
pipi() { python3 -m pip install -q "$@" 2>/dev/null || python3 -m pip install -q --break-system-packages "$@"; }
need() { command -v "$1" >/dev/null || { echo "$1 이(가) 필요하다" >&2; exit 1; }; }
case "$(uname -sm)" in
  "Linux x86_64") OPA=opa_linux_amd64_static; DFY=x64-ubuntu-22.04 ;;
  "Linux aarch64") OPA=opa_linux_arm64_static; DFY= ;;
  "Darwin arm64") OPA=opa_darwin_arm64_static; DFY=arm64-macos-13 ;;
  "Darwin x86_64") OPA=opa_darwin_amd64; DFY=x64-macos-13 ;;
  *) OPA=; DFY= ;;
esac
has() { [ -n "$1" ] || { echo "이 플랫폼은 $2 자동 설치를 지원하지 않는다. 직접 설치한다." >&2; exit 1; }; }
for k in "$@"; do case "$k" in
  policy) pipi z3-solver==5.5.0.0 ;;
  rego) has "$OPA" OPA; pipi z3-solver==5.5.0.0
    [ -x "$T/opa" ] || { get https://github.com/open-policy-agent/opa/releases/download/v1.23.3/$OPA "$T/opa"; chmod +x "$T/opa"; } ;;
  architecture) need node; need java
    [ -x "$T/node_modules/.bin/quint" ] || npm install --silent --no-audit --no-fund --prefix "$T" @informalsystems/quint@0.35.1 ;;
  relations) need java
    [ -f "$T/alloy.jar" ] || get https://github.com/AlloyTools/org.alloytools.alloy/releases/download/v6.2.0/org.alloytools.alloy.dist.jar "$T/alloy.jar" ;;
  algorithm) pipi hypothesis==6.179.0 crosshair-tool==0.0.119 ;;
  proof) has "$DFY" Dafny
    [ -x "$T/dafny/dafny" ] || { get https://github.com/dafny-lang/dafny/releases/download/v4.11.0/dafny-4.11.0-$DFY.zip "$T/dafny.zip"
      python3 -c 'import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$T/dafny.zip" "$T"
      find "$T/dafny" -type f \( -name dafny -o -name 'z3*' \) -exec chmod +x {} +; rm "$T/dafny.zip"; } ;;
  *) echo "모르는 항목: $k" >&2; exit 1 ;;
esac; echo "준비됨: $k"; done
echo "도구 위치: $T"
