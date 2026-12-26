#!/usr/bin/env bats
#
# Tests for .scaffold/actions/check-release-tag/check-release-tag.sh.
# shellcheck disable=SC2154

load _helper

# Create a repository with a 'main', a '1.x', an '11.x' and a 'feature' branch
# on 'origin', each with a commit of its own.
setup_file() {
  export REPO_DIR="${BATS_FILE_TMPDIR}/repo"
  git init -q -b main "${REPO_DIR}"
  commit base
  local branch
  for branch in 1.x 11.x feature; do
    git -C "${REPO_DIR}" switch -q -c "${branch}" main
    commit "${branch}"
    git -C "${REPO_DIR}" update-ref "refs/remotes/origin/${branch}" HEAD
  done
  git -C "${REPO_DIR}" switch -q main
  commit main
  git -C "${REPO_DIR}" update-ref refs/remotes/origin/main HEAD
}

commit() {
  git -C "${REPO_DIR}" -c user.name=Yoda -c user.email=yoda@example.com -c commit.gpgsign=false commit -q --allow-empty -m "${1}"
}

# Check a tag that points to the head of a branch.
#
# @param $1 string The tag.
# @param $2 string The branch.
check_tag() {
  local script="${PWD}/.scaffold/actions/check-release-tag/check-release-tag.sh"
  export DEFAULT_BRANCH=main
  export GITHUB_REF_NAME="${1}"
  GITHUB_SHA="$(git -C "${REPO_DIR}" rev-parse "origin/${2}")"
  export GITHUB_SHA
  run bash -c 'cd "${REPO_DIR}" && bash "${0}"' "${script}"
}

@test "accepts a version on the default branch" {
  check_tag 2.0.0 main
  assert_success
}

@test "accepts a pre-release version" {
  check_tag 2.0.0-rc.1 main
  assert_success
}

@test "accepts a version on its version branch" {
  check_tag 1.10.1 1.x
  assert_success
}

@test "rejects a version on the branch of another major version" {
  check_tag 2.0.1 1.x
  assert_failure
  assert_output_contains "::error::Tag '2.0.1' is on neither 'main' nor '2.x'."
}

@test "rejects a version on a branch with a longer number" {
  check_tag 1.10.1 11.x
  assert_failure
  assert_output_contains "::error::Tag '1.10.1' is on neither 'main' nor '1.x'."
}

@test "rejects a version on another branch" {
  check_tag 1.10.1 feature
  assert_failure
  assert_output_contains "::error::Tag '1.10.1' is on neither 'main' nor '1.x'."
}

@test "rejects a tag that is not a version" {
  local tag
  for tag in v1.10.1 1.10 1.10.1- '1.10.1/x' '1.10.1-a b' "1.10.1"$'\n'"x"; do
    check_tag "${tag}" main
    assert_failure
    assert_output_contains 'is not a version.'
  done
}
