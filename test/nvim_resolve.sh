#!/usr/bin/env bash
# Headless test of which binary freight.start() launches. Runs against a copy of
# the Lua plugin in a temp "plugin root" (so a fake `_build` can be planted) and
# a temp XDG data dir (so a fake release install can be planted). install.install
# and jobstart are stubbed: no network, no process. Requires: nvim.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cat > "$work/case.lua" <<'LUA'
-- Args via env: CASE_INSTALLED (version stamp or ""), CASE_DEV ("1" plants a
-- dev build), CASE_INSTALL_OK ("1"/"0"), CASE_EXPECT ("release"|"dev"|"none"),
-- CASE_EXPECT_DOWNLOAD ("1"/"0").
local root = os.getenv("CASE_ROOT")
vim.opt.runtimepath:prepend(root)
local install = require("freight.install")
local dir = vim.fn.stdpath("data") .. "/freight"
vim.fn.mkdir(dir, "p")
local function write(path, text, exec)
  local f = assert(io.open(path, "w")); f:write(text); f:close()
  if exec then vim.fn.setfperm(path, "rwxr-xr-x") end
end
local stamp = os.getenv("CASE_INSTALLED")
if stamp ~= "" then
  write(install.binary_path(), "#!/bin/sh\n", true)
  write(dir .. "/version", stamp .. "\n")
end
local dev = root .. "/_build/default/bin/main.exe"
if os.getenv("CASE_DEV") == "1" then
  vim.fn.mkdir(vim.fn.fnamemodify(dev, ":h"), "p")
  write(dev, "#!/bin/sh\n", true)
end

local downloaded = false
install.install = function()
  downloaded = true
  if os.getenv("CASE_INSTALL_OK") ~= "1" then return false, "freight: download failed" end
  write(install.binary_path(), "#!/bin/sh\n", true)
  write(dir .. "/version", install.version .. "\n")
  return true, "freight: installed " .. install.version
end
local launched
vim.fn.jobstart = function(cmd) launched = cmd[1]; return 42 end
vim.notify = function() end

require("freight").start()

local expect = os.getenv("CASE_EXPECT")
local want = ({ release = install.binary_path(), dev = dev })[expect]
local fails = {}
if launched ~= want then
  table.insert(fails, ("launched %s, want %s"):format(tostring(launched), tostring(want)))
end
if downloaded ~= (os.getenv("CASE_EXPECT_DOWNLOAD") == "1") then
  table.insert(fails, "download called: " .. tostring(downloaded))
end
if #fails > 0 then
  io.stderr:write(table.concat(fails, "; ") .. "\n")
  vim.cmd("cquit 1")
end
vim.cmd("qa!")
LUA

current="$(sed -n 's/^M\.version = "\(.*\)"$/\1/p' "$repo/lua/freight/install.lua")"
failed=0
run_case() {
  local name="$1"; shift
  local root="$work/$name/plugin"
  mkdir -p "$root"
  cp -R "$repo/lua" "$root/"
  if env "$@" CASE_ROOT="$root" XDG_DATA_HOME="$work/$name/data" \
      nvim --headless -u NONE -i NONE -c "luafile $work/case.lua" 2>"$work/$name.err"; then
    echo "ok   $name"
  else
    echo "FAIL $name: $(cat "$work/$name.err")"; failed=1
  fi
}

run_case matching_release_wins_over_dev \
  CASE_INSTALLED="$current" CASE_DEV=1 CASE_INSTALL_OK=1 CASE_EXPECT=release CASE_EXPECT_DOWNLOAD=0
run_case outdated_release_downloads_not_dev \
  CASE_INSTALLED=v0.0.1 CASE_DEV=1 CASE_INSTALL_OK=1 CASE_EXPECT=release CASE_EXPECT_DOWNLOAD=1
run_case outdated_release_download_fails_falls_back_to_dev \
  CASE_INSTALLED=v0.0.1 CASE_DEV=1 CASE_INSTALL_OK=0 CASE_EXPECT=dev CASE_EXPECT_DOWNLOAD=1
run_case outdated_release_no_dev_download_fails_launches_nothing \
  CASE_INSTALLED=v0.0.1 CASE_DEV=0 CASE_INSTALL_OK=0 CASE_EXPECT=none CASE_EXPECT_DOWNLOAD=1
run_case never_installed_uses_dev_without_download \
  CASE_INSTALLED= CASE_DEV=1 CASE_INSTALL_OK=1 CASE_EXPECT=dev CASE_EXPECT_DOWNLOAD=0
run_case nothing_present_downloads \
  CASE_INSTALLED= CASE_DEV=0 CASE_INSTALL_OK=1 CASE_EXPECT=release CASE_EXPECT_DOWNLOAD=1

exit "$failed"
