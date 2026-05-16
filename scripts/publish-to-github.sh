#!/usr/bin/env bash
# Publish sap-fico-copa-to-snowflake to GitHub (sfc-gh-hchintakunta)
set -euo pipefail

REPO_NAME="sap-fico-copa-to-snowflake"
OWNER="sfc-gh-hchintakunta"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESC="SAP FICO CO-PA profitability migration to Snowflake"

cd "$ROOT"

if [[ -f "$HOME/.github-mcp-env" ]]; then
  # shellcheck source=/dev/null
  source "$HOME/.github-mcp-env"
fi

if [[ -z "${GITHUB_TOKEN:-}" ]]; then
  echo "Error: Set GITHUB_TOKEN or configure ~/.github-mcp-env"
  exit 1
fi

# Avoid broken corporate proxy for GitHub API (tunnel 403, etc.)
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy ALL_PROXY all_proxy 2>/dev/null || true
export NO_PROXY="*"
export no_proxy="*"

export GIT_TERMINAL_PROMPT=0

CURL_API=(curl -sS --noproxy '*' -H "Authorization: Bearer ${GITHUB_TOKEN}" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28")

repo_exists() {
  local code
  code="$("${CURL_API[@]}" -o /dev/null -w "%{http_code}" "https://api.github.com/repos/${OWNER}/${REPO_NAME}")"
  [[ "$code" == "200" ]]
}

create_repo() {
  local url="$1"
  local http
  http=$("${CURL_API[@]}" -o /tmp/gh-create-sap.json -w "%{http_code}" -X POST "$url" \
    -d "{\"name\":\"${REPO_NAME}\",\"description\":\"${DESC}\",\"private\":false}")
  echo "$http"
}

if ! repo_exists; then
  echo "Creating repository ${OWNER}/${REPO_NAME}..."
  HTTP=$(create_repo "https://api.github.com/orgs/${OWNER}/repos")
  if [[ "$HTTP" == "404" || "$HTTP" == "403" ]]; then
    HTTP=$(create_repo "https://api.github.com/user/repos")
  fi
  # 201 created; 422 often means name already exists on this account
  if [[ "$HTTP" != "201" && "$HTTP" != "422" ]]; then
    echo "Failed to create repo (HTTP ${HTTP}). Response:"
    cat /tmp/gh-create-sap.json
    exit 1
  fi
  echo "Repository ready."
fi

if [[ ! -d .git ]]; then
  git init -b main
  git add -A
  git -c user.name="${GIT_AUTHOR_NAME:-Harish Chintakunta}" \
      -c user.email="${GIT_AUTHOR_EMAIL:-harish.chintakunta@snowflake.com}" \
      commit -m "Initial commit: SAP FICO CO-PA profitability solution guide for Snowflake"
fi

git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/${OWNER}/${REPO_NAME}.git"

echo "Pushing to https://github.com/${OWNER}/${REPO_NAME} ..."
git push "https://x-access-token:${GITHUB_TOKEN}@github.com/${OWNER}/${REPO_NAME}.git" main
git branch --set-upstream-to=origin/main main 2>/dev/null || true

echo "Done: https://github.com/${OWNER}/${REPO_NAME}"
