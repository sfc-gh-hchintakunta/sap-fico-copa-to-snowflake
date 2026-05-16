#!/usr/bin/env bash
# Publish sap-fico-copa-to-snowflake to GitHub (sfc-gh-hchintakunta)
set -euo pipefail

REPO_NAME="sap-fico-copa-to-snowflake"
OWNER="sfc-gh-hchintakunta"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

cd "$ROOT"

if [[ -f "$HOME/.github-mcp-env" ]]; then
  # shellcheck source=/dev/null
  source "$HOME/.github-mcp-env"
fi

if [[ -z "${GITHUB_TOKEN:-}" ]]; then
  echo "Error: Set GITHUB_TOKEN or configure ~/.github-mcp-env"
  exit 1
fi

export GIT_TERMINAL_PROMPT=0
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy ALL_PROXY all_proxy
export NO_PROXY='*'

CURL=(curl -sS --noproxy '*')

repo_exists() {
  "${CURL[@]}" -f -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    "https://api.github.com/repos/${OWNER}/${REPO_NAME}" >/dev/null 2>&1
}

create_repo() {
  echo "Creating repository ${OWNER}/${REPO_NAME}..."
  HTTP=$("${CURL[@]}" -o /tmp/gh-create-sap.json -w "%{http_code}" -X POST \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/orgs/${OWNER}/repos" \
    -d "{\"name\":\"${REPO_NAME}\",\"description\":\"SAP FICO CO-PA profitability migration to Snowflake — Segment, Customer, Product, Region, COPA tables\",\"private\":false}")
  if [[ "$HTTP" == "404" || "$HTTP" == "403" ]]; then
    HTTP=$("${CURL[@]}" -o /tmp/gh-create-sap.json -w "%{http_code}" -X POST \
      -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      -H "Accept: application/vnd.github+json" \
      https://api.github.com/user/repos \
      -d "{\"name\":\"${REPO_NAME}\",\"description\":\"SAP FICO CO-PA profitability migration to Snowflake\",\"private\":false}")
  fi
  if [[ "$HTTP" != "201" && "$HTTP" != "422" ]]; then
    echo "Failed to create repo (HTTP ${HTTP}):"
    cat /tmp/gh-create-sap.json
    exit 1
  fi
  echo "Repository ready."
}

if ! repo_exists; then
  create_repo
fi

GIT_DIR="${HOME}/.cache/${REPO_NAME}.git"
if [[ ! -d "$GIT_DIR" ]]; then
  git --git-dir="$GIT_DIR" --work-tree="$ROOT" init -b main
fi
if [[ -e "$ROOT/.git" && ! -f "$ROOT/.git" ]]; then
  rm -rf "$ROOT/.git"
fi
if [[ ! -f "$ROOT/.git" ]]; then
  echo "gitdir: ${GIT_DIR}" > "$ROOT/.git"
fi

git --git-dir="$GIT_DIR" --work-tree="$ROOT" add -A
if ! git --git-dir="$GIT_DIR" --work-tree="$ROOT" diff --cached --quiet; then
  git --git-dir="$GIT_DIR" --work-tree="$ROOT" \
    -c user.name="${GIT_AUTHOR_NAME:-Harish Chintakunta}" \
    -c user.email="${GIT_AUTHOR_EMAIL:-harish.chintakunta@snowflake.com}" \
    commit --no-verify -m "Initial commit: SAP FICO CO-PA profitability solution guide for Snowflake"
fi

echo "Pushing to https://github.com/${OWNER}/${REPO_NAME} ..."
git --git-dir="$GIT_DIR" --work-tree="$ROOT" \
  push "https://x-access-token:${GITHUB_TOKEN}@github.com/${OWNER}/${REPO_NAME}.git" main

echo "Done: https://github.com/${OWNER}/${REPO_NAME}"
