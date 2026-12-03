#!/bin/bash
# Buildserver main script
# UNLICENSE
# author: max@fablab.fau.de basti.endres@fablab.fau.de

# The repos are not built here. Their output is fetched from the latest GitHub release.
# The output dir is rebuilt on every run and replaces the old one, so output of repos
# which are no longer in the config disappears.

# Exit on error
set -e

# default config
BUILDSERVER_DIR="$(readlink -f `dirname $0`)/"
REPOS_DIR="${BUILDSERVER_DIR}"
OUTPUT_DIR="${BUILDSERVER_DIR}/public_html/"
repos=()
RELEASE_ASSET="output.tar.gz"

# Read repositories to fetch from config.cfg:
configfile='config.cfg'
source "$(dirname $0)/$configfile"

# an empty or broken config must not wipe the whole output
if (( ${#repos[@]} == 0 )); then
    echo "[!] No repos in ${configfile}, the output stays unchanged." >&2
    exit 1
fi

NEW_OUTPUT_DIR="${REPOS_DIR}/.output-new/"
DOWNLOAD_FILE="${REPOS_DIR}/.release-download.tar.gz"

# usage: fetch-release <repo> <dir>
#
# downloads the asset $RELEASE_ASSET of the latest release of <repo> and extracts it to <dir>
# (called in an `if`, where `set -e` does not apply, hence `|| return 1`)
function fetch-release() {
    curl --silent --show-error --fail --location --max-time 120 \
        -o "${DOWNLOAD_FILE}" \
        "${REPO_URL_PREFIX}${1}/releases/latest/download/${RELEASE_ASSET}" || return 1
    tar --extract --gzip --no-same-owner --file "${DOWNLOAD_FILE}" --directory "${2}" || return 1
    rm -f "${DOWNLOAD_FILE}"
}

# usage: update-status <dir> <success|failed>
#
# writes the status.svg and the status.json of a repo to <dir>
function update-status() {
    if [[ "${2}" == "success" ]]; then
        COLOR="green"
    else
        COLOR="red"
    fi
    curl --silent -o "${1}/status.svg" "https://img.shields.io/badge/build-${2}-${COLOR}.svg" || true
    echo "{ \"status\": \"${2}\", \"updated\": \"$(date +%s)\", \"updated-human\": \"$(date)\" }" > "${1}/status.json"
}

# usage: run
#
# fetches each repo given in $repos to $NEW_OUTPUT_DIR; if this fails, the previous output of the repo is kept
function run() {
    rm -rf "${NEW_OUTPUT_DIR}"
    for repo in "${repos[@]}"; do
        CUR_OUTPUT_DIR="${NEW_OUTPUT_DIR}/${repo}"
        mkdir -p "${CUR_OUTPUT_DIR}"
        if fetch-release "${repo}" "${CUR_OUTPUT_DIR}"; then
            update-status "${CUR_OUTPUT_DIR}" "success"
        else
            echo "[!] Fetching repository '${repo}' failed, keeping the previous output." >&2
            failed=1
            rm -rf "${CUR_OUTPUT_DIR}"
            mkdir -p "${CUR_OUTPUT_DIR}"
            [[ -d "${OUTPUT_DIR}/${repo}" ]] && rsync --recursive "${OUTPUT_DIR}/${repo}/" "${CUR_OUTPUT_DIR}/"
            update-status "${CUR_OUTPUT_DIR}" "failed"
        fi
    done
}

failed=0
run

# replace the old output dir
mkdir -p "${OUTPUT_DIR}"
rsync --delete --recursive "${NEW_OUTPUT_DIR}" "${OUTPUT_DIR}"
rm -rf "${NEW_OUTPUT_DIR}"

exit $failed
