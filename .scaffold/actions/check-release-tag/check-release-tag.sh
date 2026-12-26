#!/usr/bin/env bash
##
# Check that a tag is a version on the default branch or on the branch of its
# major version.
#
# Reads DEFAULT_BRANCH, GITHUB_REF_NAME and GITHUB_SHA from the environment.

set -eo pipefail

[[ ${GITHUB_REF_NAME} =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || {
  echo "::error::Tag '${GITHUB_REF_NAME}' is not a version."
  exit 1
}
# A version branch, such as '1.x', holds the fixes of 1 major version.
version_branch="${GITHUB_REF_NAME%%.*}.x"
on_branch() { git merge-base --is-ancestor "${GITHUB_SHA}" "origin/${1}"; }
on_branch "${DEFAULT_BRANCH}" || on_branch "${version_branch}" || {
  echo "::error::Tag '${GITHUB_REF_NAME}' is on neither '${DEFAULT_BRANCH}' nor '${version_branch}'."
  exit 1
}
