#!/usr/bin/env bash
# Runs once after the dev container is created (postCreateCommand). Safe to re-run by hand:
#   bash .devcontainer/post-create.sh
# Each step is retried and does not stop the others. Exits 1 if any step failed.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

log=/tmp/post-create.log
failed=()
step() {
  local name=$1 attempt
  shift
  for attempt in 1 2 3; do
    echo "==> $name (attempt $attempt/3)"
    if "$@"; then return; fi
    sleep $((attempt * 5))
  done
  failed+=("$name")
}

main() {
  # The bind mount and the node_modules volume can be created root-owned.
  step "frontend ownership" sudo chown vscode:vscode frontend frontend/node_modules

  # Needed to build and test: first, so a slow browser download does not hold them up.
  step "dotnet restore" dotnet restore backend
  step "dotnet-ef" dotnet tool update -g dotnet-ef --version '10.*' # same major as EF Core in the projects
  step "npm ci" npm ci --prefix frontend

  # Only needed by the Playwright MCP server (several hundred MB).
  step "Chrome" npx -y playwright install chrome
  step "Chromium for Playwright MCP" npx -y @playwright/mcp@latest install-browser chrome-for-testing

  if ((${#failed[@]})); then
    echo "==> FAILED: $(IFS=,; echo "${failed[*]}"). Log: $log"
    echo "==> Re-run with: bash .devcontainer/post-create.sh"
    return 1
  fi
  echo "==> Dev container ready"
}

main 2>&1 | tee "$log" # pipefail keeps the exit code of main
