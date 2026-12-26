#!/usr/bin/env bash
##
# Adjust project repository based on user input.
#
# This script initializes a new project from the Scaffold template by:
# - Replacing placeholder values (namespace, project name, author)
# - Removing unwanted components (PHP, NodeJS, Shell, etc.)
# - Cleaning up template-specific files
# - Configuring selected features (release drafter, renovate, docs)
#
# The script can run interactively (with prompts) or non-interactively (with
# options). Passing any option switches to non-interactive mode: prompts are
# skipped, unspecified choices use their defaults, and --author and --license
# are required.
# --namespace and --name are required unless --github-owner, --github-repo or
# the 'origin' remote supply them.
#
# @usage:
# Interactive prompt:
# ./install.sh
#
# Interactive one-liner (downloads Scaffold, then prompts):
# curl -fsSL https://getscaffold.dev/install.sh | bash
#
# Non-interactive:
# ./install.sh --namespace=AcmeApp --name=acme-app --author="Jane Doe" \
#   --license=MIT
#
# Non-interactive one-liner (for AI agents and automation):
# curl -fsSL https://getscaffold.dev/install.sh | \
#   bash -s -- --namespace=AcmeApp --name=acme-app --author="Jane Doe" \
#   --license=MIT
#
# When run without the template present (for example piped from curl in an
# empty directory), the script downloads the Scaffold into the current
# directory and then initializes it. The directory must be empty. Piping with
# no options prompts interactively; pass options to run unattended.
#
# Configure the GitHub repository of an existing project (needs GitHub CLI and
# SCAFFOLD_GITHUB_TOKEN):
# curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github
#
# Merge the changes of the latest Scaffold release into an existing project:
# curl -fsSL https://getscaffold.dev/install.sh | bash -s -- update
#
# Repeat an install from the answers it saved:
# ./install.sh --answers=.scaffold.json
#
# Run "./install.sh --help" for the full list of options.
#
# shellcheck disable=SC2162,SC2015

set -euo pipefail
[ "${SCRIPT_DEBUG-}" = "1" ] && set -x

# Scaffold version. The release workflow rewrites it to the release tag in the
# 'install.sh' it attaches to the release; stays "dev" in a plain checkout.
SCAFFOLD_VERSION="dev"

# Commit of the release tag. The release workflow stamps it with the version,
# so the signed installer downloads the tree it was built from and not
# whatever the tag points to later. Empty in a plain checkout.
SCAFFOLD_COMMIT=""

# Identity values. Populated from options or interactive prompts.
namespace=""
project=""
author=""
license=""
project_pascalcase=""
php_namespace=""

# Feature selections. An empty value means "not set on the command line"; it is
# resolved later from an interactive prompt or a non-interactive default.
use_php=""
use_php_command=""
php_command_name=""
use_php_command_build=""
use_php_script=""
php_script_name=""
use_php_mutation=""
use_nodejs=""
use_nodejs_typescript=""
use_nodejs_library=""
use_shell=""
shell_command_name=""
use_docker=""
docker_image_name=""
docker_registry=""
use_release_drafter=""
use_pr_autoassign=""
use_funding=""
use_pr_template=""
use_renovate=""
use_docs=""
use_test_actions=""
use_audit=""
use_schedule=""
use_windows=""
use_ai=""
remove_self=""

# GitHub repository configuration. Empty values follow the same rule as the
# feature selections above.
use_github=""
github_owner=""
github_repo=""
github_settings=""
github_description=""
github_merge=""
github_labels=""
github_labels_prune=""
github_security=""
github_immutable_releases=""
github_ruleset=""
github_required_checks=""
github_create=""
github_visibility=""
github_push=""
github_wait_checks=""
github_wait_timeout=""
github_release_reviewers=""
github_project=""
github_project_name=""
github_project_number=""
dry_run=0

# Seconds between CI polls, and seconds the first CI run may take to appear.
github_poll_interval=10
github_runs_timeout=60

# Where a derived identity value came from, named in validation errors.
# Empty when the value was typed or passed as its own option.
namespace_source=""
project_source=""
github_owner_source=""
github_repo_source=""

# Values the identity prompts and the reproduce command treat as defaults.
namespace_default=""
project_default=""
github_owner_default=""
github_repo_default=""

# Repository state read from the GitHub API as "key=value" lines.
github_repo_state=""

# Whether the repository exists on GitHub: "y", "n", or empty before the read.
github_repo_exists=""

# Set once this run creates the repository, and to the pushed commit.
github_created=0
github_pushed_sha=""

# The required status checks rule computed from CI, as a JSON object.
github_checks_rule=""

# Ruleset that targets only the default branch, as "ID<TAB>NAME".
github_ruleset_match=""

# CI runs of the pushed commit as "status<TAB>conclusion<TAB>name" lines.
github_runs=""

# App that owns the check runs of GitHub Actions workflows.
GITHUB_ACTIONS_APP_ID=15368

# Licenses a generated project can use: SPDX identifiers and "proprietary".
LICENSES="GPL-3.0-or-later MIT Apache-2.0 BSD-3-Clause proprietary"

# File in a generated project that holds the Scaffold version and the answers.
ANSWERS_FILE=".scaffold.json"

# Answers saved in ANSWERS_FILE as "key|variable|type|parent". A key is the
# name of the option that sets the answer. Types:
#   text: a string
#   flag: "y" or "n", saved as true or false
#   not:  a flag saved as its opposite
# An answer with a parent variable is saved as an empty string unless the
# parent is "y".
# Only the listed variables are saved, so never list one that holds a secret.
#
# kcov cannot trace the rows of a multi-line array.
# LCOV_EXCL_START
ANSWERS=(
  "namespace|namespace|text|"
  "name|project|text|"
  "author|author|text|"
  "license|license|text|"
  "php|use_php|flag|"
  "php-namespace|php_namespace|text|use_php"
  "php-command|use_php_command|flag|"
  "php-command-name|php_command_name|text|use_php_command"
  "phar|use_php_command_build|flag|"
  "php-script|use_php_script|flag|"
  "php-script-name|php_script_name|text|use_php_script"
  "php-mutation|use_php_mutation|flag|"
  "nodejs|use_nodejs|flag|"
  "nodejs-typescript|use_nodejs_typescript|flag|"
  "nodejs-library|use_nodejs_library|flag|"
  "shell|use_shell|flag|"
  "shell-command-name|shell_command_name|text|use_shell"
  "docker|use_docker|flag|"
  "docker-registry|docker_registry|text|use_docker"
  "docker-image-name|docker_image_name|text|use_docker"
  "release-drafter|use_release_drafter|flag|"
  "pr-autoassign|use_pr_autoassign|flag|"
  "funding|use_funding|flag|"
  "pr-template|use_pr_template|flag|"
  "renovate|use_renovate|flag|"
  "docs|use_docs|flag|"
  "test-actions|use_test_actions|flag|"
  "audit|use_audit|flag|"
  "schedule|use_schedule|flag|"
  "windows|use_windows|flag|"
  "ai|use_ai|flag|"
  "keep|remove_self|not|"
)
# LCOV_EXCL_STOP

# File to read the answers from, passed as --answers.
answers_path=""

# Options built from the answers file, and the options it has no answer for.
answers_args=()
answers_missing=()

# File in the template that names the version and commit of its archive.
ARCHIVE_INFO_FILE=".scaffold/archive.txt"

# Version and commit of the template that this run installs.
template_version=""
template_commit=""

# Labels applied to the GitHub repository as "name|colour|description".
GITHUB_LABELS=(
  "AUTOMERGE|934BF4|Pull request has been approved and set to automerge"
  "BLOCKED|D93F0B|Issue or pull request is blocked"
  "CONFLICT|BC143E|Pull request has a conflict that needs to be resolved before it can be merged"
  "Dependencies|62E795|Pull request was raised automatically by a dependency bot"
  "DO NOT MERGE|D93F0B|Do not merge this pull request"
  "Do not review|D93F0B|Do not review this pull request"
  "Needs review|5319E7|Pull request needs a review from assigned developers"
  "Ready for test|0E8A16|Pull request is ready for manual testing"
  "Ready to be merged|C2E0C6|Pull request is ready to be merged (assigned after testing is complete)"
  "Requires more work|B60205|Pull request was reviewed and reviewer(s) asked to work further on the pull request"
  "UPSTREAM|FBCA04|Issue or pull request is related to an upstream project"
  "URGENT|D93F0B|Pull request needs to be urgently reviewed"
)

# Single-select fields of the GitHub project as
# "field|option|color|description", grouped by field.
#
# Kcov cannot trace the lines of a multi-line array.
# LCOV_EXCL_START
GITHUB_PROJECT_OPTIONS=(
  "Status|Backlog|GREEN|This item hasn't been started"
  "Status|Ready|BLUE|This is ready to be picked up"
  "Status|In progress|YELLOW|This is actively being worked on"
  "Status|In review|PURPLE|This item is in review"
  "Status|Done|ORANGE|This has been completed"
  "Priority|P0|RED|"
  "Priority|P1|ORANGE|"
  "Priority|P2|YELLOW|"
  "Size|XS|GREEN|"
  "Size|S|PURPLE|"
  "Size|M|RED|"
  "Size|L|YELLOW|"
  "Size|XL|PINK|"
)
# LCOV_EXCL_STOP

# Token access that the GitHub project calls need, named in skip messages.
GITHUB_PROJECT_PERMISSION="the project scope, or Projects: write on the organization"

# Ruleset that protects the default branch.
GITHUB_RULESET_NAME="default-branch"

# Ruleset that limits who can create, move and delete tags.
GITHUB_TAG_RULESET_NAME="tags"

# Deployment environment that holds the release signing secrets.
GITHUB_RELEASE_ENVIRONMENT="release"

# Tag pattern of the only refs that can deploy to the release environment.
GITHUB_RELEASE_TAG_POLICY="*.*.*"

# Deployment environment that holds the Docker Hub credentials of the canary
# push.
GITHUB_CANARY_ENVIRONMENT="canary"

# Branch of the only ref that can deploy to the canary environment.
GITHUB_CANARY_BRANCH_POLICY="main"

# Workflow whose canary push reads the canary environment.
GITHUB_CANARY_WORKFLOW=".github/workflows/test-docker.yml"

# Ref (tag, branch, or commit) to bootstrap the template from when the script is
# run without the template present. Empty means "use SCAFFOLD_COMMIT or the
# release of SCAFFOLD_VERSION", or the default branch for "dev".
archive_ref=""

# Ref of the Scaffold version that a project is on, passed as --from. Empty
# means "the version in the answers file".
archive_from=""

# Sub-command: "install" initialises the template, "github" only configures
# the GitHub repository, "update" merges template changes into a project.
subcommand="install"

# Versions of an update, the project directory, and the directory that holds
# the 2 generated versions.
update_from=""
update_to=""
update_project=""
update_dir=""

# Files of an update by outcome, and the lock files that need a refresh.
update_changed=()
update_added=()
update_removed=()
update_deleted=()
update_conflicts=()
update_locks=()

# Whether to run interactively. Disabled as soon as any option is passed.
interactive=1

#-------------------------------------------------------------------------------
# STRING UTILITIES
#-------------------------------------------------------------------------------

##
# Convert a string to various naming conventions.
#
# @param $1 string Input string to convert
# @param $2 string Conversion type
#
# Conversion types:
#   namespace   : PascalCase, no spaces/hyphens (MyNamespace)
#   package_name: lowercase with hyphens (my-package-name)
#
# @return string Converted string
#
convert_string() {
  local input_string="${1}"
  local conversion_type="${2}"

  case "${conversion_type}" in
    "namespace")
      echo "${input_string}" | awk -F" " '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) substr($i,2); } 1' | tr -d ' -'
      ;;
    "package_name")
      echo "${input_string}" | tr ' ' '-' | tr '[:upper:]' '[:lower:]'
      ;;
    *)
      echo "Error: Invalid conversion type '${conversion_type}'" >&2
      return 1
      ;;
  esac
}

to_lowercase() {
  echo "${1}" | tr '[:upper:]' '[:lower:]'
}

to_pascalcase() { echo "${1}" | awk -F'[-_ ]' '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) substr($i,2); } 1' OFS=''; }

##
# Build the PHP namespace from the project namespace and the project name.
#
# PHP compares namespaces case-insensitively, so a name that differs from the
# namespace only in case adds no second segment.
#
# @param $1 string Project namespace in PascalCase
# @param $2 string Project name in PascalCase
#
# @return string PHP namespace without a trailing separator
#
php_namespace_default() {
  local vendor="${1}"
  local package="${2}"

  if [ "$(to_lowercase "${vendor}")" = "$(to_lowercase "${package}")" ]; then
    echo "${vendor}"
    return 0
  fi

  # A segment of a PHP namespace cannot start with a digit.
  [[ ${package} != [0-9]* ]] || package="_${package}"

  printf '%s\\%s\n' "${vendor}" "${package}"
}

#-------------------------------------------------------------------------------
# FILE OPERATION FUNCTIONS
#-------------------------------------------------------------------------------

##
# List the files containing a needle, restricted to template-owned paths.
#
# '.claude' holds both template-owned and consumer-owned files, so it is
# excluded from the recursive search and its shipped paths are searched
# explicitly. Paths are NUL-terminated, so callers read them with 'xargs -0'
# and a space in the project path stays inside 1 argument.
#
# @param $1 string Needle (string to find)
# @param $2 string Path relative to the project root to search instead of the
#                  whole tree (optional)
#
sweep_files() {
  local needle="${1}"
  local target="${2:-}"

  if [ -n "${target}" ]; then
    grep -rIl --null "${needle}" "$(pwd)/${target}" 2>/dev/null || true
    return 0
  fi

  # 'composer.lock' holds third-party author names that match the needles,
  # and process_composer_lock() rewrites its hash instead.
  grep -rIl --null --exclude-dir=".git" --exclude-dir=".idea" --exclude-dir=".claude" --exclude-dir="vendor" --exclude-dir="node_modules" --exclude="composer.lock" "${needle}" "$(pwd)" || true
  grep -rIl --null "${needle}" "$(pwd)/.claude/settings.json" 2>/dev/null || true
}

##
# Replace all occurrences of a string in files.
#
# @param $1 string Needle (string to find)
# @param $2 string Replacement (string to replace with, taken literally)
#
replace_string_content() {
  local needle="${1}"
  local replacement
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  # '&' and '\' are special in a sed replacement, and '!' is the delimiter.
  replacement="$(printf '%s' "${2}" | sed 's/[\\&!]/\\&/g')"
  sweep_files "${needle}" | xargs -0 sed "${sed_opts[@]}" "s!${needle}!${replacement}!g" || true
}

remove_string_content() {
  local token="${1}"
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  sweep_files "${token}" | LC_ALL=C.UTF-8 xargs -0 sed "${sed_opts[@]}" -e "/^${token}/d" || true
}

remove_string_content_line() {
  local token="${1}"
  local target="${2:-}"
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  sweep_files "${token}" "${target}" | LC_ALL=C.UTF-8 xargs -0 sed "${sed_opts[@]}" -e "/${token}/d" || true
}

##
# Drop a workflow's suppression entries from the zizmor configuration.
#
# 'zizmor.yml' is absent when Actions linting is not selected, and grepping a
# missing file errors.
#
# @param $1 string Workflow file name
#
remove_zizmor_entry() {
  [ -f zizmor.yml ] || return 0

  remove_string_content_line "${1}" "zizmor.yml"
}

##
# Remove the template's own 'scaffold-*' workflows and their zizmor entries.
#
remove_scaffold_workflows() {
  local workflow

  for workflow in .github/workflows/scaffold-*.yml; do
    [ -e "${workflow}" ] || continue
    rm -f "${workflow}"
    remove_zizmor_entry "${workflow##*/}"
  done
}

##
# Remove tokens and their enclosed content from files.
# Tokens use format: #;< TOKEN ... #;> TOKEN
#
# @param $1 string Token name (without #;< or #;> prefixes)
#
# Example - the whole block below is removed, markers included:
#   #;< PHP
#   Some PHP-specific content
#   #;> PHP
#
remove_tokens_with_content() {
  local token="${1}"
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  sweep_files "#;> $token" | LC_ALL=C.UTF-8 xargs -0 sed "${sed_opts[@]}" -e "/#;< $token/,/#;> $token/d" || true
}

uncomment_line() {
  local file_name="${1}"
  local start_string="${2}"
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  LC_ALL=C.UTF-8 sed "${sed_opts[@]}" -e "s/^# ${start_string}/${start_string}/" "${file_name}"
}

remove_special_comments() {
  local token="#;"
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  sweep_files "${token}" | LC_ALL=C.UTF-8 xargs -0 sed "${sed_opts[@]}" -e "/${token}/d" || true
}

#-------------------------------------------------------------------------------
# USER INTERACTION FUNCTIONS
#-------------------------------------------------------------------------------

##
# Prompt user for input with optional default value.
#
# @param $1 string Prompt text
# @param $2 string Default value (optional)
# @return string User input or default value
#
ask() {
  local label="${1}"
  local prompt="${1}"
  local default="${2-}"
  local result=""

  if [ -n "${default}" ]; then
    prompt="${prompt} [${default}]: "
  else
    prompt="${prompt}: "
  fi

  while [ -z "${result}" ]; do
    if ! read -p "${prompt}" result; then
      # Stdin reached EOF with no value. This happens when the script is piped
      # (e.g. 'curl ... | bash') without options, so there is nothing to read.
      if [ -n "${default}" ]; then
        result="${default}"
        break
      fi
      echo "Error: No input available for '${label}'. Pass options (run with --help) or run interactively." >&2
      exit 1
    fi
    if [ -n "${default}" ] && [ -z "${result}" ]; then
      result="${default}"
    fi
  done
  echo "${result}"
}

##
# Prompt user for yes/no answer.
#
# Accepts 'y', 'yes', 'n' and 'no' in any case, and asks again after any other
# answer.
#
# @param $1 string Prompt text
# @param $2 string Default value (Y or N, default: Y)
# @return string 'y' or 'n'
#
ask_yesno() {
  local prompt="${1}"
  local default="${2:-Y}"
  local eof=0
  local result

  while :; do
    read -p "${prompt} [$([ "${default}" = "Y" ] && echo "Y/n" || echo "y/N")]: " result || eof=1
    result="$(to_lowercase "${result:-${default}}")"

    case "${result}" in
      y | yes)
        echo "y"
        return 0
        ;;
      n | no)
        echo "n"
        return 0
        ;;
    esac

    # No further answer can arrive after EOF, so take the default.
    if [ "${eof}" = "1" ]; then
      to_lowercase "${default}"
      return 0
    fi
  done
}

##
# Print the allowed value that equals the input, ignoring case.
#
# @param $1 string Input value
# @param $2 string Space-separated allowed values
# @return string Matching value as spelled in the list
#
match_choice() {
  local value
  local option

  value="$(to_lowercase "${1}")"

  for option in ${2}; do
    if [ "$(to_lowercase "${option}")" = "${value}" ]; then
      echo "${option}"
      return 0
    fi
  done

  return 1
}

##
# Prompt user to choose one of the allowed values.
#
# Accepts a value in any case and returns it as spelled in the list.
#
# @param $1 string Prompt text
# @param $2 string Default value
# @param $3 string Space-separated allowed values
# @return string Chosen value
#
ask_choice() {
  local label="${1}"
  local default="${2}"
  local options="${3}"
  local choices
  local result

  choices="$(echo "${options}" | tr ' ' '/')"

  while :; do
    if ! read -p "${label} (${choices}) [${default}]: " result; then
      # Stdin reached EOF with no value. This happens when the script is piped
      # (e.g. 'curl ... | bash') without options, so there is nothing to read.
      if [ -n "${default}" ]; then
        result="${default}"
        break
      fi
      echo "Error: No input available for '${label}'. Pass options (run with --help) or run interactively." >&2
      exit 1
    fi
    result="$(match_choice "${result:-${default}}" "${options}")" && break
  done

  echo "${result}"
}

##
# Prompt user for a value that may be left empty.
#
# @param $1 string Prompt text
# @param $2 string Default value, returned on empty input (optional)
# @return string User input or default value
#
ask_optional() {
  local prompt="${1}"
  local default="${2-}"
  local result=""

  if [ -n "${default}" ]; then
    prompt="${prompt} [${default}]: "
  else
    prompt="${prompt}: "
  fi

  read -p "${prompt}" result || true
  echo "${result:-${default}}"
}

#-------------------------------------------------------------------------------
# INPUT VALIDATION FUNCTIONS
#-------------------------------------------------------------------------------

##
# Check whether a command is available.
#
# @param $1 string Command name
#
has_command() {
  command -v "${1}" >/dev/null 2>&1
}

check_dependencies() {
  local missing=() required=("sed" "grep" "tr" "awk" "curl")
  for cmd in "${required[@]}"; do has_command "${cmd}" || missing+=("${cmd}"); done
  [ ${#missing[@]} -gt 0 ] && echo "Error: Missing required commands: ${missing[*]}" >&2 && return 1
  return 0
}

validate_namespace() {
  [[ ${1} =~ ^[A-Z][a-zA-Z0-9]*$ ]] || {
    echo "Error: Namespace must be PascalCase (e.g., MyNamespace)" >&2
    return 1
  }
}

validate_php_namespace() {
  local pattern='^[a-zA-Z_][a-zA-Z0-9_]*(\\[a-zA-Z_][a-zA-Z0-9_]*)*$'

  [[ ${1} =~ ${pattern} ]] || {
    echo "Error: PHP namespace must be segments separated by single backslashes (e.g., 'Acme\HttpClient')" >&2
    return 1
  }

  # PHP resolves a leading 'namespace' segment as the current namespace.
  [ "$(to_lowercase "${1%%\\*}")" != "namespace" ] || {
    echo "Error: PHP namespace cannot start with the reserved word 'namespace'" >&2
    return 1
  }
}

validate_project_name() {
  [[ ${1} =~ ^[a-z0-9-]+$ ]] && [[ ! ${1} =~ ^- ]] && [[ ! ${1} =~ -$ ]] || {
    echo "Error: Project name must be lowercase with hyphens (e.g., my-project)" >&2
    return 1
  }
}

validate_author() {
  [ -n "${1}" ] || {
    echo "Error: Author name cannot be empty" >&2
    return 1
  }

  [[ ${1} != *[[:cntrl:]]* ]] || {
    echo "Error: Author name cannot contain control characters" >&2
    return 1
  }

  # The name is written into JSON strings, a quoted Dockerfile label and a
  # JavaScript template literal that the docs site renders as HTML, where these
  # characters are special.
  [[ ${1} != *[\"\\\`\$\<\>]* ]] || {
    echo "Error: Author name cannot contain double quotes, backslashes, backticks, dollar signs or angle brackets" >&2
    return 1
  }
}

##
# Validate a file name that an option or a prompt sets.
#
# The name is the target of a moved file, and it is written into workflow
# commands and Claude Code permission rules.
#
# @param $1 string File name
# @param $2 string Label, e.g. "Shell command name"
#
validate_file_name() {
  [[ ${1} =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || {
    echo "Error: ${2} must hold only letters, digits, dots, hyphens and underscores, and start with a letter, a digit or an underscore: '${1}'" >&2
    return 1
  }
}

##
# Validate a Docker image name.
#
# The name is written into workflow commands and Claude Code permission rules.
#
# @param $1 string Image name
#
validate_docker_image_name() {
  [[ ${1} =~ ^[A-Za-z0-9][A-Za-z0-9._:/-]*$ ]] || {
    echo "Error: Docker image name must be an image name (e.g., acme/my-image): '${1}'" >&2
    return 1
  }
}

##
# Validate the custom names of the selected features.
#
validate_custom_names() {
  [ "${use_php_command}" != "y" ] || validate_file_name "${php_command_name}" "CLI command name" || return 1
  [ "${use_php_script}" != "y" ] || validate_file_name "${php_script_name}" "CLI script name" || return 1
  [ "${use_shell}" != "y" ] || validate_file_name "${shell_command_name}" "Shell command name" || return 1
  [ "${use_docker}" != "y" ] || validate_docker_image_name "${docker_image_name}" || return 1
}

validate_php_mode() {
  if [ "${use_php_command}" = "y" ] && [ "${use_php_script}" = "y" ]; then
    echo "Error: --php-command and --php-script cannot be used together." >&2
    return 1
  fi
}

##
# Validate a comma-separated list of merge methods.
#
# @param $1 string Merge methods, e.g. "squash,rebase"
#
validate_github_merge() {
  local methods="${1}"
  local method
  local count=0

  for method in ${methods//,/ }; do
    case "${method}" in
      merge | squash | rebase) count=$((count + 1)) ;;
      *)
        echo "Error: Invalid merge method for --github-merge: ${method}. Allowed values: merge, squash, rebase." >&2
        return 1
        ;;
    esac
  done

  [ "${count}" -gt 0 ] || {
    echo "Error: --github-merge needs at least 1 of: merge, squash, rebase." >&2
    return 1
  }
}

##
# Validate the number of a GitHub project.
#
# @param $1 string Project number
#
validate_github_project_number() {
  [[ ${1} =~ ^[1-9][0-9]*$ ]] || {
    echo "Error: Invalid value for --github-project-number: ${1}. Pass the number from the project's URL." >&2
    return 1
  }
}

validate_github_project() {
  if [ -n "${github_project_name}" ] && [ -n "${github_project_number}" ]; then
    echo "Error: --github-project-name and --github-project-number cannot be used together." >&2
    return 1
  fi
}

##
# Validate an identity value and exit when it is invalid.
#
# A derived value was never typed, so its error names the source and the
# option that overrides it.
#
# @param $1 string Validator function
# @param $2 string Value to validate
# @param $3 string Label, e.g. "Namespace"
# @param $4 string Source of a derived value, e.g. "--github-owner" (optional)
# @param $5 string Option that sets the value explicitly
#
validate_identity_value() {
  local validator="${1}"
  local value="${2}"
  local label="${3}"
  local source="${4}"
  local option="${5}"

  if [ -z "${source}" ]; then
    "${validator}" "${value}" || exit 1
    return 0
  fi

  "${validator}" "${value}" 2>/dev/null && return 0

  echo "Error: ${label} derived from ${source} is invalid: '${value}'. Pass ${option} explicitly." >&2
  exit 1
}

#-------------------------------------------------------------------------------
# SAVED ANSWERS
#-------------------------------------------------------------------------------

##
# Resolve the version and commit of the template in the current directory.
#
# The archive's own record wins, because the script in an archive carries no
# version. A git commit counts only in a clone of the template: any other
# repository has a history of its own.
#
# Sets template_version to a release or "dev", and template_commit to the
# commit of a "dev" template when it is known.
#
resolve_template_source() {
  local version=""
  local commit=""

  if [ -f "${ARCHIVE_INFO_FILE}" ]; then
    version="$(sed -n 's/^version=//p' "${ARCHIVE_INFO_FILE}")"
    commit="$(sed -n 's/^commit=//p' "${ARCHIVE_INFO_FILE}")"
  fi

  # Outside an archive, the file holds the placeholders that git expands.
  if [[ ! ${commit} =~ ^[0-9a-f]{40}$ ]]; then
    version="${SCAFFOLD_VERSION}"
    commit=""

    if [ "${version}" = "dev" ] && [ "$(to_lowercase "$(origin_slug)")" = "alexskrypnyk/scaffold" ]; then
      version="$(git describe --tags --exact-match HEAD 2>/dev/null || true)"
      commit="$(git rev-parse HEAD 2>/dev/null || true)"
    fi
  fi

  # 'git describe' appends the distance and the hash to the tag of an ancestor.
  if ! is_release_version "${version}" || [[ ${version} =~ -[0-9]+-g[0-9a-f]+$ ]]; then
    version="dev"
  fi

  template_version="${version}"
  template_commit=""
  [ "${version}" != "dev" ] || template_commit="${commit}"
}

##
# Record the version of a release installer in the template it downloaded.
#
# A template chosen by --ref or SCAFFOLD_ARCHIVE_URL is not the one of the
# installer's release, so it keeps the record of its archive.
#
stamp_template_source() {
  [ "${SCAFFOLD_VERSION}" != "dev" ] || return 0
  [ -n "${SCAFFOLD_COMMIT}" ] || return 0
  [ -z "${archive_ref}" ] || return 0
  [ -z "${SCAFFOLD_ARCHIVE_URL:-}" ] || return 0

  printf 'version=%s\ncommit=%s\n' "${SCAFFOLD_VERSION}" "${SCAFFOLD_COMMIT}" >"${ARCHIVE_INFO_FILE}"
}

##
# Print a string as a JSON string.
#
# @param $1 string Value
#
json_string() {
  printf '"%s"' "$(printf '%s' "${1}" | sed 's/[\\"]/\\&/g')"
}

##
# Write the template version and every answer to ANSWERS_FILE.
#
# Each key takes 1 line, so load_answers() can read the file without a JSON
# parser.
#
write_answers() {
  local entry key variable type parent value
  local json

  json="{"$'\n'"    \"version\": $(json_string "${template_version}")"
  json="${json},"$'\n'"    \"commit\": $(json_string "${template_commit}")"

  for entry in "${ANSWERS[@]}"; do
    IFS='|' read -r key variable type parent <<<"${entry}"
    value="${!variable:-}"

    case "${type}" in
      flag) [ "${value}" = "y" ] && value="true" || value="false" ;;
      not) [ "${value}" = "n" ] && value="true" || value="false" ;;
      *)
        [ -z "${parent}" ] || [ "${!parent:-}" = "y" ] || value=""
        value="$(json_string "${value}")"
        ;;
    esac

    json="${json},"$'\n'"    \"${key}\": ${value}"
  done

  printf '%s\n}\n' "${json}" >"${ANSWERS_FILE}"
}

##
# Convert the answers file to the options that repeat its answers.
#
# Fills answers_args with the options, and answers_missing with the entries of
# ANSWERS that the file does not hold. An empty string is an answer that did
# not apply, so it adds no option.
#
# @param $1 string Path to the answers file
#
# @return int 1 when a value has the wrong type.
#
load_answers() {
  local file="${1}"
  local entry key variable type parent value

  answers_args=()
  answers_missing=()

  for entry in "${ANSWERS[@]}"; do
    IFS='|' read -r key variable type parent <<<"${entry}"
    value="$(sed -n "s/^[[:space:]]*\"${key}\"[[:space:]]*:[[:space:]]*\(.*[^,[:space:]]\)[[:space:]]*,\{0,1\}[[:space:]]*\$/\1/p" "${file}" | head -n 1)"

    if [ -z "${value}" ]; then
      answers_missing+=("${entry}")
      continue
    fi

    case "${type}:${value}" in
      flag:true | not:true) answers_args+=("--${key}") ;;
      flag:false | not:false) answers_args+=("--no-${key}") ;;
      text:\"*\")
        value="${value#\"}"
        value="$(printf '%s' "${value%\"}" | sed 's/\\\(["\\/]\)/\1/g')"
        [ -n "${value}" ] || continue

        answers_args+=("--${key}=${value}")
        ;;
      *)
        echo "Error: Invalid value for '${key}' in ${file}: ${value}." >&2
        return 1
        ;;
    esac
  done
}

##
# Check that an option supplies each answer missing from the answers file.
#
# A file saved by an earlier version has no answer for a newer option. The
# option's default could change the project, so the user has to choose.
#
# @return int 1 when an answer is still missing.
#
require_answers() {
  local entry key variable type parent
  local unanswered=""

  for entry in ${answers_missing[@]+"${answers_missing[@]}"}; do
    IFS='|' read -r key variable type parent <<<"${entry}"
    [ -n "${!variable:-}" ] || unanswered="${unanswered:+${unanswered} }--${key}"
  done

  [ -n "${unanswered}" ] || return 0

  echo "Error: ${answers_path} has no answer for: ${unanswered}" >&2
  echo "Pass each option, or its --no- form, to match what the project does today." >&2
  return 1
}

##
# Apply the answers file, with the command-line options taking precedence.
#
# @param $@ string Command-line options
#
apply_answers() {
  [ -n "${answers_path}" ] || return 0

  load_answers "${answers_path}" || exit 1
  parse_args ${answers_args[@]+"${answers_args[@]}"} "$@"
  require_answers || exit 1
}

#-------------------------------------------------------------------------------
# COMPONENT REMOVAL FUNCTIONS
#-------------------------------------------------------------------------------

remove_php() {
  remove_php_command
  remove_php_command_build
  remove_php_mutation
  remove_php_script
  remove_php_classes
  remove_php_library
  remove_php_entrypoint
  remove_php_release

  rm -f composer.json || true
  rm -f composer.lock || true
  rm -Rf vendor || true
  rm -Rf tests/phpunit || true
  rm -f phpcs.xml || true
  rm -f phpstan.neon || true
  rm -f phpunit.xml || true
  rm -f rector.php || true

  remove_string_content_line "\/tests" ".gitattributes"
  remove_string_content_line "\/phpcs.xml" ".gitattributes"
  remove_string_content_line "\/phpstan.neon" ".gitattributes"
  remove_string_content_line "\/phpunit.xml" ".gitattributes"
  remove_string_content_line "\/rector.php" ".gitattributes"

  rm -f .github/workflows/test-php.yml || true

  remove_tokens_with_content "PHP"

  # Remove "composer" from renovate matchManagers and php language rule.
  if [ -f renovate.json ]; then
    local sed_opts
    sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
    sed "${sed_opts[@]}" 's/\["npm", "composer"\]/["npm"]/' renovate.json
    sed "${sed_opts[@]}" 's/\["composer"\]/[]/' renovate.json
    remove_renovate_rules '"matchDepNames": \["php"\]'
  fi
}

remove_php_command() {
  rm -f bin/php-command || true
  rmdir bin >/dev/null 2>&1 || true
  rm -Rf src/Command || true
  rm -f tests/phpunit/Functional/RollDiceCommandTest.php || true
  rm -f tests/phpunit/Functional/SayHelloCommandTest.php || true

  remove_tokens_with_content "PHP_COMMAND"

  remove_string_content_line '"bin\/php-command"'
}

remove_php_command_build() {
  rm -f box.json || true
  remove_tokens_with_content "PHP_PHAR"

  [ -f composer.json ] || return 0

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  # JSON carries no token markers, so the Box build and the bin plugin that
  # installs Box are removed by key. The "build" range ends on the array's
  # closing bracket with or without a comma, so it never runs to the end of
  # the file.
  sed "${sed_opts[@]}" \
    -e '/^ *"bamarni\/composer-bin-plugin": /d' \
    -e '/^ *"build": \[$/,/^ *\],\{0,1\}$/d' \
    -e 's/^\( *"reset": "rm -Rf vendor\) vendor-bin /\1 /' \
    composer.json
}

##
# Remove mutation testing with Infection.
#
remove_php_mutation() {
  rm -f infection.json5 || true
  remove_tokens_with_content "PHP_MUTATION"

  remove_string_content_line "\/infection.json5" ".gitattributes"

  [ -f composer.json ] || return 0

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  # The plugin and the script are the last entries of their sections, so the
  # entry before each one loses its trailing comma.
  sed "${sed_opts[@]}" \
    -e '/^ *"infection\/infection": /d' \
    -e '/^ *"infection\/extension-installer": /d' \
    -e '/^ *"test-mutation": /d' \
    -e 's/^\( *"ergebnis\/composer-normalize": true\),$/\1/' \
    -e 's/^\( *"test-coverage": "phpunit"\),$/\1/' \
    composer.json
}

##
# Remove the release workflow, which exists only to attach an asset to a tag.
#
remove_php_release() {
  rm -f .github/workflows/release-php.yml || true

  remove_zizmor_entry "release-php.yml"

  remove_tokens_with_content "PHP_RELEASE"
}

##
# Keep either the checksum signing notes or the notes for a project whose
# release workflows attach no asset.
#
# Every release workflow that attaches an asset signs its checksums, so the
# 2 sets of notes depend on the same workflows.
#
remove_unused_release_signing() {
  local workflow

  for workflow in release-php.yml release-nodejs.yml release-shell.yml; do
    if [ -f ".github/workflows/${workflow}" ]; then
      remove_tokens_with_content "!RELEASE_SIGNING"
      return 0
    fi
  done

  remove_tokens_with_content "RELEASE_SIGNING"
}

##
# Remove the release approval notes from a project with no release workflow
# that waits for the approval of the release environment.
#
remove_unused_release_approval() {
  local workflow

  for workflow in release-php.yml release-nodejs.yml release-shell.yml release-docker.yml; do
    [ ! -f ".github/workflows/${workflow}" ] || return 0
  done

  remove_tokens_with_content "RELEASE_APPROVAL"
}

##
# Remove the pre-release test notes from a project with no test workflow that
# leaves matrix entries to a manual run.
#
remove_unused_test_matrix() {
  local workflow

  for workflow in test-php.yml test-nodejs.yml test-shell.yml; do
    [ ! -f ".github/workflows/${workflow}" ] || return 0
  done

  remove_tokens_with_content "TEST_MATRIX"
}

remove_php_script() {
  local new_name="${1:-php-script}"
  rm -f php-script || true
  rm -f tests/phpunit/Unit/ExampleScriptUnitTest.php || true
  rm -f tests/phpunit/Unit/ScriptUnitTestCase.php || true
  rm -f tests/phpunit/Functional/ScriptFunctionalTestCase.php || true
  rm -f tests/phpunit/Functional/ExampleScriptFunctionalTest.php || true
  remove_tokens_with_content "PHP_SCRIPT"
  remove_string_content_line '"php-script"'

  replace_string_content '"'"${new_name}"'",' '"'"${new_name}"'"'
}

##
# Remove the class source directory and the tooling references to it.
#
remove_php_classes() {
  rm -Rf src || true

  remove_tokens_with_content "!PHP_SCRIPT"
}

##
# Remove the class-library example and notes from a project with an entry point.
#
remove_php_library() {
  rm -f src/Example.php || true
  rm -f tests/phpunit/Unit/ExampleUnitTest.php || true

  remove_tokens_with_content "PHP_LIBRARY"
}

##
# Remove the declaration and the documentation of an executable entry point.
#
remove_php_entrypoint() {
  remove_tokens_with_content "!PHP_LIBRARY"

  [ -f composer.json ] || return 0

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  # An empty "bin" array passes 'composer validate' but fails the
  # 'composer normalize' check the shipped workflow runs. Both ends of the
  # range are anchored so an unexpected layout removes nothing instead of
  # swallowing the keys that follow.
  sed "${sed_opts[@]}" -e '/^ *"bin": \[$/,/^ *\],$/d' composer.json
}

##
# Remove the lock file and the platform pin that keeps it installable.
#
# A library resolves its dependencies fresh on every PHP version it supports,
# so it commits no lock file and pins no platform.
#
remove_composer_lock() {
  rm -f composer.lock || true

  if [ -f .gitignore ]; then
    uncomment_line ".gitignore" "\/composer.lock"
  fi

  [ -f composer.json ] || return 0

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  sed "${sed_opts[@]}" -e '/^ *"platform": {$/,/^ *},$/d' composer.json
}

##
# Remove the release cooldown from 'composer.json'.
#
# A library commits no lock file, so every CI run resolves its dependencies
# and the cooldown would reject a constraint floor younger than 3 days.
#
remove_composer_cooldown() {
  [ -f composer.json ] || return 0

  # The awk program is not bash, so kcov cannot trace its lines.
  # LCOV_EXCL_START
  awk '
    skip {
      depth += gsub(/[{]/, "{") - gsub(/[}]/, "}")
      if (depth <= 0) { skip = 0; removed = 1 }
      next
    }
    /^ *"cooldown": [{]$/ { skip = 1; depth = 1; next }
    {
      # A removed last key leaves a trailing comma before the closing brace.
      if (removed && $0 ~ /^ *[}]/) { sub(/,$/, "", held) }
      removed = 0
      if (has_held) { print held }
      held = $0
      has_held = 1
    }
    END { if (has_held) { print held } }
  ' composer.json >composer.json.tmp
  # LCOV_EXCL_STOP
  mv composer.json.tmp composer.json
}

remove_nodejs() {
  rm -f package.json || true
  rm -f package-lock.json || true
  rm -f yarn.lock || true
  rm -f .npmrc || true
  rm -Rf node_modules || true

  rm -f nodejs-script || true
  rm -f eslint.config.js || true
  rm -f .c8rc.json || true
  rm -Rf tests/nodejs || true

  remove_string_content_line "\/.npmignore" ".gitattributes"

  rm -f .github/workflows/test-nodejs.yml || true
  rm -f .github/workflows/release-nodejs.yml || true

  remove_zizmor_entry "release-nodejs.yml"

  remove_tokens_with_content "NODEJS"

  # Remove "npm" from renovate matchManagers and node/yarn language rule.
  if [ -f renovate.json ]; then
    local sed_opts
    sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
    sed "${sed_opts[@]}" 's/\["npm", "composer"\]/["composer"]/' renovate.json
    sed "${sed_opts[@]}" 's/\["npm"\]/[]/' renovate.json
    remove_renovate_rules '"matchDepNames": \["node", "yarn"\]'
  fi
}

remove_shell() {
  rm -f shell-command.sh || true
  rm -Rf tests/bats || true

  rm -f .github/workflows/test-shell.yml || true
  rm -f .github/workflows/release-shell.yml || true

  remove_zizmor_entry "release-shell.yml"

  remove_tokens_with_content "SHELL"
}

##
# Remove the notes that apply only to a project without Shell.
#
remove_non_shell() {
  remove_tokens_with_content "!SHELL"
}

remove_docker() {
  rm -f Dockerfile || true
  rm -f entrypoint.sh || true
  rm -f tests/bats/entrypoint.bats || true

  rm -f .github/workflows/test-docker.yml || true
  rm -f .github/workflows/release-docker.yml || true

  remove_tokens_with_content "DOCKER"
  remove_tokens_with_content "REGISTRY_GHCR"
  remove_tokens_with_content "REGISTRY_DOCKERHUB"
}

##
# Print the default Docker image name.
#
# GHCR accepts a push from 'GITHUB_TOKEN' only under the repository owner, so
# a known GitHub owner replaces the namespace for that registry.
#
docker_image_name_default() {
  local owner="${namespace}"

  if [ "${docker_registry:-ghcr}" = "ghcr" ] && [ -n "${github_owner}" ]; then
    owner="${github_owner}"
  fi

  echo "$(to_lowercase "${owner}")/${project}"
}

##
# Fill an empty Docker image name with its default.
#
# Runs after the GitHub answers, which can set the owner that the GHCR default
# takes.
#
apply_docker_image_default() {
  [ "${use_docker}" = "y" ] || return 0

  : "${docker_image_name:=$(docker_image_name_default)}"
}

##
# Print the image reference that the Docker workflows publish.
#
# The image name carries no registry host, so a GitHub Container Registry
# image gets 'ghcr.io' here. A name that already starts with it is kept.
#
docker_image_ref() {
  if [ "${docker_registry:-ghcr}" != "ghcr" ] || [[ ${docker_image_name} == ghcr.io/* ]]; then
    echo "${docker_image_name}"
    return 0
  fi

  echo "ghcr.io/${docker_image_name}"
}

##
# Keep the workflow steps and notes of the selected registry only.
#
process_docker_registry() {
  if [ "${docker_registry:-ghcr}" = "ghcr" ]; then
    remove_tokens_with_content "REGISTRY_DOCKERHUB"
  else
    remove_tokens_with_content "REGISTRY_GHCR"
  fi
}

remove_release_drafter() {
  rm -f .github/workflows/draft-release-notes.yml || true
  rm -f .github/release-drafter.yml || true
  remove_tokens_with_content "RELEASEDRAFTER"
}

remove_pr_autoassign() {
  rm -f .github/workflows/assign-author.yml || true
}

remove_funding() {
  rm -f .github/FUNDING.yml || true
}

remove_pr_template() {
  rm -f .github/PULL_REQUEST_TEMPLATE.md || true
}

remove_renovate() {
  rm -f renovate.json || true
  remove_tokens_with_content "RENOVATE"
}

remove_renovate_managers() {
  remove_renovate_rules '"matchManagers": \[\]'
}

##
# Remove every 'packageRules' entry holding a line that matches a pattern.
#
# Entries are kept whole and the commas between them are rewritten, so an
# entry of any size can be removed from any position, including the last one.
#
# @param $1 Extended regular expression to match within an entry.
#
remove_renovate_rules() {
  [ -f renovate.json ] || return 0

  # The awk program is not bash, so kcov cannot trace its lines.
  # LCOV_EXCL_START
  PATTERN="${1}" awk '
    in_rule {
      rule = rule "\n" $0
      if ($0 ~ ENVIRON["PATTERN"]) { drop = 1 }
      if ($0 ~ /^        [}],?$/) {
        in_rule = 0
        sub(/,$/, "", rule)
        if (!drop) { rules[++count] = rule }
      }
      next
    }
    /^        [{]$/ { in_rule = 1; drop = 0; rule = $0; next }
    /^    \]/ {
      for (i = 1; i <= count; i++) { print rules[i] (i < count ? "," : "") }
      count = 0
    }
    { print }
  ' renovate.json >renovate.json.tmp
  # LCOV_EXCL_STOP
  mv renovate.json.tmp renovate.json
}

##
# Stop Renovate from raising the floor of a library's runtime constraints.
#
# A library's runtime constraints are the support window its consumers
# inherit, and with no committed lock file a bump changes nothing the project
# resolves.
#
# @param $1 Renovate manager, such as 'composer' or 'npm'.
# @param $2 Manifest file name.
# @param $3 Dependency type that holds the runtime constraints.
#
disable_renovate_runtime_updates() {
  [ -f renovate.json ] || return 0

  local rule
  printf -v rule '        {\n            "matchManagers": ["%s"],\n            "matchFileNames": ["%s"],\n            "matchDepTypes": ["%s"],\n            "enabled": false\n        },\n' "${1}" "${2}" "${3}"

  # BSD 'sed a\' strips leading whitespace from the appended text, and awk
  # rejects a newline in a '-v' value, so the rule is passed through ENVIRON.
  RULE="${rule}" awk '{ print } /"packageRules": \[/ { printf "%s", ENVIRON["RULE"] }' renovate.json >renovate.json.tmp
  mv renovate.json.tmp renovate.json
}

remove_ai() {
  rm -f CLAUDE.md || true
  rm -f AGENTS.md || true
  rm -Rf .claude || true

  remove_tokens_with_content "AI"
}

remove_docs() {
  rm -Rf docs || true
  remove_string_content_line "\/docs" ".gitattributes"

  rm -f .github/workflows/test-docs.yml || true
  rm -f .github/workflows/release-docs.yml || true

  remove_tokens_with_content "DOCS"
}

remove_test_actions() {
  rm -f .github/workflows/test-actions.yml || true
  rm -f .github/.yamllint-for-gha.yml || true
  rm -f zizmor.yml || true
}

remove_audit() {
  rm -f .github/workflows/audit.yml || true

  remove_tokens_with_content "AUDIT"
}

process_audit() {
  [ -f .github/workflows/audit.yml ] || return 0

  # CodeQL fails on a language with no source files, and only the Node.js
  # script and the documentation site hold JavaScript.
  if [ "${use_nodejs:-n}" != "y" ] && [ "${use_docs:-n}" != "y" ]; then
    local sed_opts
    sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
    sed "${sed_opts[@]}" 's/languages: actions,javascript-typescript$/languages: actions/' .github/workflows/audit.yml
  fi
}

remove_schedule() {
  remove_tokens_with_content "SCHEDULE"
}

remove_windows() {
  remove_tokens_with_content "WINDOWS"
}

#-------------------------------------------------------------------------------
# PROCESSING FUNCTIONS
#-------------------------------------------------------------------------------

##
# Reduce the PHP stack to a class library with no entry point.
#
process_php_library() {
  remove_php_command
  remove_php_command_build
  remove_php_script
  remove_php_entrypoint
  remove_php_release
  remove_composer_lock
  remove_composer_cooldown
  disable_renovate_runtime_updates "composer" "composer.json" "require"
}

##
# Replace the NodeJS script with its TypeScript version.
#
# The TypeScript files, with a manifest and a lock file of their own, replace
# the JavaScript ones. The tests stay in JavaScript and run the compiled script,
# which is the file that npm and the GitHub release ship.
#
process_nodejs_typescript() {
  local file

  remove_tokens_with_content "!TYPESCRIPT"

  for file in eslint.config.js nodejs-script.ts package-lock.json package.json tsconfig.json; do
    cp ".scaffold/nodejs-typescript/${file}" "${file}"
  done

  rm -f nodejs-script

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  sed "${sed_opts[@]}" 's!"nodejs-script"!"dist/nodejs-script.js"!' .c8rc.json
  sed "${sed_opts[@]}" "s!^  'nodejs-script',\$!  'dist/nodejs-script.js',!" tests/nodejs/_helper.js

  # The PHAR build ignores the same directory.
  if ! grep -qx '/dist' .gitignore; then
    awk '$0 == "/node_modules" { print "/dist" } { print }' .gitignore >.gitignore.tmp
    mv .gitignore.tmp .gitignore
  fi
}

##
# Remove the notes and workflow steps that apply only to TypeScript.
#
remove_nodejs_typescript() {
  remove_tokens_with_content "TYPESCRIPT"
}

##
# Reduce the NodeJS stack to a library that commits no lock file.
#
# Without a lock file 'npm ci' refuses to run, so CI installs with
# 'npm install' and resolves the latest versions the ranges allow.
#
process_nodejs_library() {
  rm -f package-lock.json || true

  if [ -f .gitignore ]; then
    uncomment_line ".gitignore" "\/package-lock.json"
  fi

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')

  local workflow
  for workflow in .github/workflows/test-nodejs.yml .github/workflows/release-nodejs.yml; do
    [ -f "${workflow}" ] || continue
    sed "${sed_opts[@]}" 's/run: npm ci --ignore-scripts$/run: npm install --ignore-scripts/' "${workflow}"
  done

  if [ -f CONTRIBUTING.dist.md ]; then
    sed "${sed_opts[@]}" 's/^npm ci$/npm install/' CONTRIBUTING.dist.md
  fi

  disable_renovate_runtime_updates "npm" "package.json" "dependencies"
}

##
# Remove the notes that apply only to a project without NodeJS.
#
remove_non_nodejs() {
  remove_tokens_with_content "!NODEJS"
}

##
# Remove the notes that apply only to a NodeJS library.
#
remove_nodejs_library() {
  remove_tokens_with_content "NODEJS_LIBRARY"
}

##
# Remove the template's cooldown exemption for its maintainer's packages.
#
remove_composer_cooldown_exemption() {
  [ -f composer.json ] || return 0

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')
  # The exemption is the only "ignore" object in the template's
  # 'composer.json', and "period" is the last key of "cooldown" without it.
  sed "${sed_opts[@]}" -e '/^ *"ignore": {$/,/^ *},\{0,1\}$/d' -e 's/^\( *"period": "[^"]*"\),$/\1/' composer.json
}

##
# Refresh the lock file hash after the changes to 'composer.json'.
#
# Updating only the 'php' platform package keeps every locked version, drops
# packages that are no longer required and needs no network. Without Composer
# the stale lock file is removed, so CI resolves the dependencies instead.
#
process_composer_lock() {
  [ -f composer.lock ] || return 0

  if has_command composer && COMPOSER_DISABLE_NETWORK=1 composer update php --no-install --no-scripts --no-plugins --no-audit --no-progress --ignore-platform-reqs --quiet >/dev/null 2>&1; then
    return 0
  fi

  rm -f composer.lock
  echo "Warning: Composer could not refresh composer.lock, so it was removed. Run 'composer update' and commit composer.lock."
}

##
# Trim Claude Code permission rules to match the selected features.
#
# The template ships '.claude/settings.json' with the full command allow-list.
# Rules for features that were not selected are removed so that a generated
# project only pre-approves commands it can actually run.
#
process_claude_settings() {
  local file=".claude/settings.json"
  [ -f "${file}" ] || return 0

  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')

  [ "${use_php:-n}" != "y" ] && sed "${sed_opts[@]}" -e '/"Bash(composer /d' -e '/phpcs:/d' -e '/phpcbf:/d' -e '/phpstan:/d' -e '/rector:/d' -e '/phpunit:/d' "${file}"
  [ "${use_php_mutation:-n}" != "y" ] && sed "${sed_opts[@]}" -e '/"Bash(composer test-mutation)"/d' "${file}"
  [ "${use_shell:-n}" != "y" ] && sed "${sed_opts[@]}" -e '/bats:/d' "${file}"
  [ "${use_nodejs:-n}" != "y" ] && sed "${sed_opts[@]}" -e '/"Bash(npm run lint/d' -e '/"Bash(npm run test/d' "${file}"
  [ "${use_docs:-n}" != "y" ] && sed "${sed_opts[@]}" -e '/"Bash(npm start)"/d' -e '/"Bash(npm run spellcheck)"/d' "${file}"
  [ "${use_docker:-n}" != "y" ] && sed "${sed_opts[@]}" -e '/"Bash(docker /d' "${file}"

  # The TypeScript build and the documentation site share 'npm run build'.
  if [ "${use_nodejs_typescript:-n}" != "y" ] && [ "${use_docs:-n}" != "y" ]; then
    sed "${sed_opts[@]}" -e '/"Bash(npm run build)"/d' "${file}"
  fi

  # 'npm install' is shared by the NodeJS feature and the documentation site, so
  # keep it while either is present.
  if [ "${use_nodejs:-n}" != "y" ] && [ "${use_docs:-n}" != "y" ]; then
    sed "${sed_opts[@]}" -e '/"Bash(npm install)"/d' "${file}"
  fi

  # Drop a trailing comma left on the final array element after any removals.
  awk 'NR>1{if($0~/^ *]/)sub(/,$/,"",prev);print prev}{prev=$0}END{if(NR>0)print prev}' "${file}" >"${file}.tmp" && mv "${file}.tmp" "${file}"
}

process_readme() {
  local project="${1}"

  mv README.dist.md "README.md" >/dev/null 2>&1 || true

  replace_string_content 'alt="Yourproject logo"' "alt=\"${project} logo\""
}

##
# Fit the project name into the placeholder logos.
#
# The README logos print the whole name in a 200px circle. A font size of
# 220 / length keeps a name of the widest lowercase letter inside the circle.
# The docs site logos print only the first letter, because the navbar draws
# them 32px high.
#
# @param $1 string Project name
#
process_logo() {
  local project="${1}"
  local size initial file
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')

  size=$((220 / ${#project}))
  [ "${size}" -gt 40 ] && size=40
  [ "${size}" -lt 1 ] && size=1
  initial="$(echo "${project:0:1}" | tr '[:lower:]' '[:upper:]')"

  for file in logo.svg logo-dark.svg; do
    [ -f "${file}" ] && sed "${sed_opts[@]}" -e "s!font-size=\"20\"!font-size=\"${size}\"!" "${file}"
  done

  for file in docs/static/img/logo.svg docs/static/img/logo-dark.svg; do
    [ -f "${file}" ] && sed "${sed_opts[@]}" -e "s!>Y</text>!>${initial}</text>!" "${file}"
  done

  return 0
}

##
# Promote the distributable CONTRIBUTING guide to its final name.
#
# Scaffold keeps its own CONTRIBUTING.md; CONTRIBUTING.dist.md is the guide that
# ships to generated projects, mirroring the README.dist.md handling.
#
process_contributing() {
  mv CONTRIBUTING.dist.md "CONTRIBUTING.md" >/dev/null 2>&1 || true
}

##
# Replace Scaffold's own security policy with the distributable one.
#
process_security() {
  mv -f SECURITY.dist.md "SECURITY.md" >/dev/null 2>&1 || true
}

##
# Replace Scaffold's own release guide with the distributable one.
#
process_releasing() {
  mv -f RELEASING.dist.md "RELEASING.md" >/dev/null 2>&1 || true
}

##
# Write the selected license to 'LICENSE' and the package manifests.
#
# The template's own 'LICENSE' holds the GPL-3.0 text, so that license keeps
# the file. The other texts name the author with the 'Your Name' placeholder,
# which process_internal() replaces.
#
process_license() {
  local npm_license="${license}"
  local file
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')

  if [ "${license}" != "GPL-3.0-or-later" ]; then
    sed "s/\[year\]/$(date +%Y)/" ".scaffold/licenses/${license}.txt" >LICENSE
  fi

  if [ "${license}" = "proprietary" ]; then
    # npm accepts only SPDX identifiers and its own 'UNLICENSED' value.
    npm_license="UNLICENSED"
    remove_tokens_with_content "LICENSE_BADGE"
  fi

  if [ -f composer.json ]; then
    sed "${sed_opts[@]}" "s/^\( *\"license\": \)\"[^\"]*\"/\1\"${license}\"/" composer.json
  fi

  for file in package.json tests/bats/package.json; do
    [ -f "${file}" ] || continue
    sed "${sed_opts[@]}" "s/^\( *\"license\": \)\"[^\"]*\"/\1\"${npm_license}\"/" "${file}"
  done

  # A lock file lists the license of every dependency too. The project itself
  # is the entry with the empty key.
  for file in package-lock.json tests/bats/package-lock.json; do
    [ -f "${file}" ] || continue
    sed "${sed_opts[@]}" "/^ *\"\": {\$/,/^ *\"license\": /s/^\( *\"license\": \)\"[^\"]*\"/\1\"${npm_license}\"/" "${file}"
  done
}

##
# Replace the self-update skill references with placeholder tokens.
#
# The initialised project must keep instructions that point at the upstream
# template repository rather than at the project's own namespace. These
# references are hidden behind tokens before the bulk replacements run and
# put back afterwards by restore_skill_references().
#
protect_skill_references() {
  replace_string_content "https://raw.githubusercontent.com/AlexSkrypnyk/scaffold/refs/tags/TAG/.scaffold/skills/update-consumer-scaffold/SKILL.md" "__SCAFFOLD_SKILL_URL__"
  replace_string_content "gh release view --repo AlexSkrypnyk/scaffold" "__SCAFFOLD_SKILL_RELEASE__"
  replace_string_content "update-consumer-scaffold" "__SCAFFOLD_SKILL_NAME__"
  replace_string_content "update scaffold" "__SCAFFOLD_SKILL_TRIGGER__"
}

##
# Restore the self-update skill references hidden by protect_skill_references().
#
restore_skill_references() {
  replace_string_content "__SCAFFOLD_SKILL_URL__" "https://raw.githubusercontent.com/AlexSkrypnyk/scaffold/refs/tags/TAG/.scaffold/skills/update-consumer-scaffold/SKILL.md"
  replace_string_content "__SCAFFOLD_SKILL_RELEASE__" "gh release view --repo AlexSkrypnyk/scaffold"
  replace_string_content "__SCAFFOLD_SKILL_NAME__" "update-consumer-scaffold"
  replace_string_content "__SCAFFOLD_SKILL_TRIGGER__" "update scaffold"
}

##
# Replace the links to the GitHub repository with a token when its owner is
# known.
#
# The namespace drops the hyphens of a login, so a link built from it can name
# an account of someone else. Package names keep the namespace, so only the
# forms that name a GitHub repository are replaced. Without a known owner they
# get the namespace. The token keeps the bulk replacements from changing a
# repository name that contains a placeholder.
#
protect_github_references() {
  [ -n "${github_owner}" ] || return 0

  local prefix

  for prefix in "github.com/" "github:" "(?i:" "--repo " "codecov.io/gh/" "img.shields.io/github/issues/" "img.shields.io/github/issues-pr/" "img.shields.io/github/v/release/" "img.shields.io/github/license/"; do
    # The leading bracket keeps grep from reading '--repo' as an option.
    replace_string_content "[${prefix:0:1}]${prefix:1}yournamespace/yourproject" "${prefix}__SCAFFOLD_GITHUB_REPOSITORY__"
  done
}

##
# Put the GitHub repository in the links that protect_github_references() hid.
#
restore_github_references() {
  local project="${1}"

  replace_string_content "__SCAFFOLD_GITHUB_REPOSITORY__" "${github_owner}/${github_repo:-${project}}"
}

##
# Replace the PHP namespace placeholder with tokens.
#
# The resolved namespace can contain another placeholder, so the tokens keep
# the bulk replacements from changing it.
#
protect_php_namespace() {
  # The needles are regular expressions, so each backslash is written twice.
  # JSON escapes the separator, so it needs a needle of its own.
  replace_string_content 'YourNamespace\\\\YourProject' "__SCAFFOLD_PHP_NAMESPACE_JSON__"
  replace_string_content 'YourNamespace\\YourProject' "__SCAFFOLD_PHP_NAMESPACE__"
}

##
# Put the PHP namespace in place of the protect_php_namespace() tokens.
#
# @param $1 string PHP namespace without a trailing separator
#
restore_php_namespace() {
  local php_namespace="${1}"

  replace_string_content "__SCAFFOLD_PHP_NAMESPACE_JSON__" "$(printf '%s' "${php_namespace}" | sed 's/\\/\\\\/g')"
  replace_string_content "__SCAFFOLD_PHP_NAMESPACE__" "${php_namespace}"
}

process_internal() {
  local namespace="${1}"
  local project="${2}"
  local author="${3}"
  local project_pascalcase="${4}"
  local php_namespace="${5}"
  local namespace_lowercase

  namespace_lowercase="$(to_lowercase "${namespace}")"

  rm -Rf ".scaffold" || true

  remove_scaffold_workflows

  protect_skill_references

  # Replace the real repository name with the placeholder token used in the
  # replacements below.
  replace_string_content "AlexSkrypnyk/scaffold" "yournamespace/yourproject"
  # A code owner is a GitHub account, so a known owner wins over the
  # namespace, which drops the hyphens of a login.
  replace_string_content "@AlexSkrypnyk" "@${github_owner:-yournamespace}"
  replace_string_content "github: yournamespace" "github: ${github_owner:-yournamespace}"
  protect_github_references
  protect_php_namespace

  replace_string_content "YourNamespace" "${namespace}"
  replace_string_content "yournamespace" "${namespace_lowercase}"
  replace_string_content "yourproject" "${project}"
  replace_string_content "Yourproject" "${project_pascalcase}"
  replace_string_content "Your Name" "${author}"
  replace_string_content "Alex Skrypnyk" "${author}"

  restore_github_references "${project}"
  restore_php_namespace "${php_namespace}"

  remove_string_content "Generic project scaffold template"

  restore_skill_references

  remove_string_content "# Uncomment the lines below"
  uncomment_line ".gitattributes" "\/.editorconfig"
  uncomment_line ".gitattributes" "\/.gitattributes"
  uncomment_line ".gitattributes" "\/.gitignore"
  uncomment_line ".gitattributes" "\/.scaffold.json"
  uncomment_line ".gitattributes" "\/docs"
  uncomment_line ".gitattributes" "\/logo.svg"
  uncomment_line ".gitattributes" "\/logo-dark.svg"
  uncomment_line ".gitattributes" "\/tests"
  uncomment_line ".gitattributes" "\/phpcs.xml"
  uncomment_line ".gitattributes" "\/phpstan.neon"
  uncomment_line ".gitattributes" "\/phpunit.xml"
  uncomment_line ".gitattributes" "\/rector.php"
  uncomment_line ".gitattributes" "\/infection.json5"
  uncomment_line ".gitattributes" "\/.npmignore"
  uncomment_line ".gitattributes" "\/.npmrc"

  remove_tokens_with_content "META"
  remove_special_comments
}

#-------------------------------------------------------------------------------
# GITHUB REPOSITORY CONFIGURATION
#-------------------------------------------------------------------------------

##
# Turn off command tracing until xtrace_restore().
#
# SCRIPT_DEBUG traces every expanded command, which would print the token.
# kcov reads coverage from the same trace, so the lines that run with tracing
# off are marked as excluded.
#
xtrace_suspend() {
  xtrace_was_on=0

  case $- in
    *x*)
      xtrace_was_on=1
      set +x
      ;;
  esac
}

##
# Turn command tracing back on when xtrace_suspend() turned it off.
#
xtrace_restore() {
  # LCOV_EXCL_START
  [ "${xtrace_was_on:-0}" != "1" ] || set -x
  # LCOV_EXCL_STOP
}

##
# Check whether SCAFFOLD_GITHUB_TOKEN is set, without tracing its value.
#
github_token_set() {
  local status=0

  xtrace_suspend
  # LCOV_EXCL_START
  [ -n "${SCAFFOLD_GITHUB_TOKEN:-}" ] || status=1
  xtrace_restore
  # LCOV_EXCL_STOP

  return "${status}"
}

##
# Run 'gh' authenticated with SCAFFOLD_GITHUB_TOKEN only.
#
# GH_TOKEN overrides the account 'gh' is logged in with, and GITHUB_TOKEN is
# blanked so a token already exported in the shell is never used.
#
gh_run() {
  local status=0

  xtrace_suspend
  # LCOV_EXCL_START
  GH_TOKEN="${SCAFFOLD_GITHUB_TOKEN:-}" GITHUB_TOKEN="" gh "$@" || status=$?
  xtrace_restore
  # LCOV_EXCL_STOP

  return "${status}"
}

##
# Run a 'gh' call that changes the repository, or print it under --dry-run.
#
# A request body passed on stdin with '--input -' is printed with the call.
#
gh_write() {
  if [ "${dry_run}" != "1" ]; then
    gh_run "$@"
    return
  fi

  local call
  printf -v call ' %q' "$@"
  echo "  [dry-run] gh${call}"

  case " $* " in
    *" --input - "*) sed 's/^/    /' ;;
  esac
}

##
# Check the prerequisites of the GitHub calls and report everything missing.
#
# @return int 0 when 'gh' is installed and SCAFFOLD_GITHUB_TOKEN is set.
#
github_prerequisites() {
  local reasons=""
  local actions=""

  if ! has_command gh; then
    reasons="'gh' is not installed"
    actions="Install GitHub CLI (https://cli.github.com)"
  fi

  if ! github_token_set; then
    reasons="${reasons:+${reasons}; }SCAFFOLD_GITHUB_TOKEN is not set"

    if [ -n "${actions}" ]; then
      actions="${actions} and set SCAFFOLD_GITHUB_TOKEN"
    else
      actions="Set SCAFFOLD_GITHUB_TOKEN"
    fi
  fi

  [ -n "${reasons}" ] || return 0

  # The install removes this script at the end, so the hint downloads it.
  echo "Skipping GitHub repository settings: ${reasons}."
  echo "${actions}, then run 'curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github'."

  return 1
}

##
# Print the GitHub "owner/repo" of the 'origin' remote.
#
# Prints nothing outside a repository root, without an 'origin' remote and for
# a remote not on GitHub.
#
origin_slug() {
  [ -e .git ] || return 0
  has_command git || return 0

  local url
  url="$(git remote get-url origin 2>/dev/null || true)"
  url="${url%/}"
  url="${url%.git}"

  [[ ${url} =~ github\.com[:/]([^/]+)/([^/]+)$ ]] || return 0

  echo "${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"
}

##
# Print the GitHub "owner/repo" of the project's 'origin' remote.
#
# Prints nothing for a plain clone of the template itself.
#
github_origin() {
  local slug
  slug="$(origin_slug)"

  [ "$(to_lowercase "${slug}")" != "alexskrypnyk/scaffold" ] || return 0

  echo "${slug}"
}

##
# Check that the GitHub owner and repository match the 'origin' remote.
#
# An empty owner or repository takes the remote's value. The remote is never
# rewritten, so another repository would receive this checkout's history.
#
# @return int 1 when they name another repository than 'origin'.
#
github_check_origin() {
  local origin
  origin="$(github_origin)"

  [ -n "${origin}" ] || return 0

  local wanted="${github_owner:-${origin%%/*}}/${github_repo:-${origin#*/}}"

  [ "$(to_lowercase "${wanted}")" != "$(to_lowercase "${origin}")" ] || return 0

  echo "Error: GitHub repository ${wanted} does not match the 'origin' remote ${origin}. Change the options or the remote." >&2
  return 1
}

##
# Resolve the GitHub owner and repository from options and 'origin', then
# derive the namespace and project defaults from them.
#
# Exits when the options name another repository than 'origin', because the
# remote is never rewritten.
#
resolve_github_identity() {
  [ -z "${github_owner}" ] || github_owner_source="--github-owner"
  [ -z "${github_repo}" ] || github_repo_source="--github-repo"

  github_check_origin || exit 1

  local origin
  origin="$(github_origin)"

  if [ -n "${origin}" ]; then
    if [ -z "${github_owner}" ]; then
      github_owner="${origin%%/*}"
      github_owner_source="the 'origin' remote"
    fi

    if [ -z "${github_repo}" ]; then
      github_repo="${origin#*/}"
      github_repo_source="the 'origin' remote"
    fi
  fi

  [ -z "${github_owner}" ] || namespace_default="$(to_pascalcase "${github_owner}")"
  [ -z "${github_repo}" ] || project_default="$(convert_string "${github_repo//_/-}" "package_name")"
}

##
# Fill the namespace and project not passed as options with derived defaults.
#
apply_identity_defaults() {
  if [ -z "${namespace}" ] && [ -n "${namespace_default}" ]; then
    namespace="${namespace_default}"
    namespace_source="${github_owner_source}"
  fi

  if [ -z "${project}" ] && [ -n "${project_default}" ]; then
    project="${project_default}"
    project_source="${github_repo_source}"
  fi
}

##
# Fill the GitHub owner and repository left empty by options and 'origin'.
#
# The owner falls back to the token's login, never to the namespace.
#
# @param $1 string Repository name to fall back to
#
github_default_identity() {
  if [ -z "${github_owner}" ]; then
    github_owner="$(gh_run api user --jq .login 2>/dev/null || true)"
  fi

  if [ -z "${github_repo}" ]; then
    github_repo="${1}"
  fi

  github_owner_default="${github_owner}"
  github_repo_default="${github_repo}"
}

##
# Fill the GitHub section choices not set on the command line.
#
github_apply_defaults() {
  : "${github_settings:=y}"
  : "${github_labels:=y}"
  : "${github_labels_prune:=y}"
  : "${github_security:=y}"
  : "${github_immutable_releases:=y}"
  : "${github_ruleset:=y}"
  : "${github_merge:=squash,rebase}"
  : "${github_required_checks:=y}"
  : "${github_create:=n}"
  : "${github_visibility:=public}"
  : "${github_push:=y}"
  : "${github_wait_checks:=y}"
  : "${github_wait_timeout:=1800}"
  : "${github_project:=n}"
}

##
# Read the repository state that the sections compare against.
#
# Sets github_repo_exists to "y", or to "n" on a 404.
#
# @return int 0 when read, 3 when the repository does not exist, 1 otherwise.
#
github_load_repo() {
  if [[ ! ${github_owner} =~ ^[A-Za-z0-9-]+$ ]]; then
    echo "Error: Invalid GitHub owner: '${github_owner}'. Pass --github-owner." >&2
    return 1
  fi

  if [[ ! ${github_repo} =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "Error: Invalid GitHub repository: '${github_repo}'. Pass --github-repo." >&2
    return 1
  fi

  local keys='"default_branch", "description", "allow_merge_commit", "allow_squash_merge", "allow_rebase_merge", "squash_merge_commit_title", "squash_merge_commit_message", "allow_auto_merge", "allow_update_branch", "delete_branch_on_merge", "has_issues", "has_wiki", "has_projects", "has_discussions", "private"'
  local output

  if output="$(gh_run api "repos/${github_owner}/${github_repo}" --jq ". as \$repo | [${keys}][] | \"\\(.)=\\(\$repo[.] | if . == null then \"\" else . end)\"" 2>&1)"; then
    github_repo_state="${output}"
    github_repo_exists="y"
    return 0
  fi

  if [[ ${output} == *"HTTP 404"* ]]; then
    github_repo_exists="n"
    return 3
  fi

  echo "Error: Could not read GitHub repository ${github_owner}/${github_repo}: ${output//$'\n'/ }" >&2
  return 1
}

##
# Report a repository that does not exist and is not being created.
#
github_missing_error() {
  echo "Error: GitHub repository ${github_owner}/${github_repo} does not exist, or the token cannot access it. Pass --github-create to create it." >&2
}

##
# Print 1 value of the repository state read by github_load_repo().
#
# @param $1 string Key, e.g. "has_wiki"
#
github_state() {
  local line

  while IFS= read -r line; do
    if [ "${line%%=*}" = "${1}" ]; then
      echo "${line#*=}"
      return 0
    fi
  done <<<"${github_repo_state}"
}

##
# Report a failed GitHub call of 1 section.
#
# @param $1 string Section label, e.g. "Ruleset"
# @param $2 string Token permission the call needs
# @param $3 string Output of the failed call
# @return int 2 when the section is skipped on a 403, 1 otherwise.
#
github_section_error() {
  local label="${1}"
  local permission="${2}"
  local output="${3//$'\n'/ }"

  # A failed GraphQL call prints the response body before the message.
  [[ ${output} != *"}gh: "* ]] || output="gh: ${output##*\}gh: }"

  if [[ ${output} == *"Upgrade to GitHub Pro"* ]]; then
    echo "  ${label}: skipped (needs GitHub Pro or a public repository)"
    return 2
  fi

  # GraphQL reports a missing permission with HTTP 200 and 1 of 2 messages.
  if [[ ${output} == *"HTTP 403"* || ${output} == *"has not been granted the required scopes"* || ${output} == *"Resource not accessible by"* ]]; then
    echo "  ${label}: skipped (token lacks ${permission})"
    return 2
  fi

  echo "  ${label}: failed (${output})" >&2
  return 1
}

##
# Run a write call of 1 section and report a failure.
#
# @param $1 string Section label
# @param $2 string Token permission the call needs
# @param $@ Arguments for 'gh'
# @return int 0 on success, 2 when skipped on a 403, 1 otherwise.
#
github_call() {
  local label="${1}"
  local permission="${2}"
  shift 2

  local output

  # Only the dry-run listing is shown; each section reports its own outcome.
  if output="$(gh_write "$@" 2>&1)"; then
    [ "${dry_run}" != "1" ] || [ -z "${output}" ] || echo "${output}"
    return 0
  fi

  github_section_error "${label}" "${permission}" "${output}"
}

##
# Print the outcome of 1 section, worded for a dry run when needed.
#
# @param $1 string Section label
# @param $2 string Outcome of a dry run, e.g. "would update"
# @param $3 string Outcome of a real run, e.g. "updated"
# @param $4 string Details (optional)
#
github_report() {
  local outcome="${3}"

  [ "${dry_run}" != "1" ] || outcome="${2}"

  echo "  ${1}: ${outcome}${4:+ ${4}}"
}

##
# Run 1 section, treating a skip on a 403 as success.
#
# @param $@ Section function and its arguments
#
github_run_section() {
  "$@" && return 0

  [ "$?" -eq 2 ]
}

##
# Print the general settings to apply as "key=value" lines.
#
github_desired_settings() {
  local merge=",${github_merge},"
  local pair
  local value

  for pair in merge:allow_merge_commit squash:allow_squash_merge rebase:allow_rebase_merge; do
    value="false"
    [[ ${merge} != *",${pair%%:*},"* ]] || value="true"
    echo "${pair#*:}=${value}"
  done

  if [[ ${merge} == *",squash,"* ]]; then
    echo "squash_merge_commit_title=PR_TITLE"
    echo "squash_merge_commit_message=BLANK"
  fi

  echo "allow_auto_merge=true"
  echo "allow_update_branch=true"
  echo "delete_branch_on_merge=true"
  echo "has_issues=true"
  echo "has_wiki=false"

  # Turning the setting off would hide the board of a linked project.
  if [ "${github_project}" = "y" ]; then
    echo "has_projects=true"
  elif ! github_has_linked_project; then
    echo "has_projects=false"
  fi

  echo "has_discussions=false"

  # An empty description is never sent, so an existing one is never blanked.
  # Each line is 1 setting, so a newline in the description would add others.
  [ -z "${github_description}" ] || echo "description=${github_description//[$'\r\n']/ }"
}

##
# Apply the general settings that differ from the repository state.
#
github_apply_settings() {
  local args=()
  local changed=()
  local line
  local key
  local value

  while IFS= read -r line; do
    key="${line%%=*}"
    value="${line#*=}"

    [ "$(github_state "${key}")" != "${value}" ] || continue

    changed+=("${key}")

    case "${value}" in
      true | false) args+=(-F "${key}=${value}") ;;
      *) args+=(-f "${key}=${value}") ;;
    esac
  done < <(github_desired_settings)

  if [ "${#changed[@]}" -eq 0 ]; then
    echo "  General settings: unchanged"
    return 0
  fi

  github_call "General settings" "Administration: write" api --method PATCH "repos/${github_owner}/${github_repo}" --silent "${args[@]}" || return $?

  github_report "General settings" "would update" "updated" "${changed[*]}"
}

##
# Create or update the baked-in labels, and delete the others when pruning.
#
# Label names match case-insensitively, as they do on GitHub.
#
github_apply_labels() {
  local slug="${github_owner}/${github_repo}"
  local output=""

  # A dry run that would create the repository has no labels to read.
  if [ "${github_repo_exists}" != "n" ] && ! output="$(gh_run api "repos/${slug}/labels" --paginate --jq '.[] | [.name, .color, (.description // "")] | join("\t")' 2>&1)"; then
    github_section_error "Labels" "Issues: read" "${output}"
    return $?
  fi

  local lines=()
  local names=()
  local line

  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    lines+=("${line}")
    names+=("$(to_lowercase "${line%%$'\t'*}")")
  done <<<"${output}"

  local created=0
  local updated=0
  local unchanged=0
  local deleted=0
  local wanted="|"
  local entry name colour description lower existing rest i

  for entry in "${GITHUB_LABELS[@]}"; do
    name="${entry%%|*}"
    rest="${entry#*|}"
    colour="${rest%%|*}"
    description="${rest#*|}"
    lower="$(to_lowercase "${name}")"
    wanted="${wanted}${lower}|"

    existing=""
    for ((i = 0; i < ${#names[@]}; i++)); do
      if [ "${names[i]}" = "${lower}" ]; then
        existing="${lines[i]#*$'\t'}"
        break
      fi
    done

    if [ -n "${existing}" ] && [ "$(to_lowercase "${existing%%$'\t'*}")" = "$(to_lowercase "${colour}")" ] && [ "${existing#*$'\t'}" = "${description}" ]; then
      unchanged=$((unchanged + 1))
      continue
    fi

    github_call "Labels" "Issues: write" label create "${name}" --repo "${slug}" --color "${colour}" --description "${description}" --force || return $?

    if [ -n "${existing}" ]; then
      updated=$((updated + 1))
    else
      created=$((created + 1))
    fi
  done

  if [ "${github_labels_prune}" = "y" ]; then
    for ((i = 0; i < ${#names[@]}; i++)); do
      [[ ${wanted} != *"|${names[i]}|"* ]] || continue

      github_call "Labels" "Issues: write" label delete "${lines[i]%%$'\t'*}" --repo "${slug}" --yes || return $?
      deleted=$((deleted + 1))
    done
  fi

  local summary

  if [ "${dry_run}" = "1" ]; then
    summary="${created} to create, ${updated} to update, ${unchanged} unchanged"
    [ "${github_labels_prune}" != "y" ] || summary="${summary}, ${deleted} to delete"
  else
    summary="${created} created, ${updated} updated, ${unchanged} unchanged"
    [ "${github_labels_prune}" != "y" ] || summary="${summary}, ${deleted} deleted"
  fi

  echo "  Labels: ${summary}"
}

##
# Check whether the repository is private.
#
# A repository that a dry run would create has no state, so --github-visibility
# decides.
#
github_is_private() {
  if [ "${github_repo_exists}" = "n" ]; then
    [ "${github_visibility}" = "private" ]
    return
  fi

  [ "$(github_state private)" = "true" ]
}

##
# Turn on secret scanning and push protection.
#
# GitHub offers both free only on public repositories, so a private one is
# skipped. The statuses read as empty without administration access, and the
# write then reports the missing permission.
#
github_apply_secret_scanning() {
  local label="Secret scanning"
  local slug="${github_owner}/${github_repo}"
  local output=""

  if github_is_private; then
    echo "  ${label}: skipped (needs a public repository)"
    return 0
  fi

  # A dry run that would create the repository has no statuses to read.
  if [ "${github_repo_exists}" != "n" ] && ! output="$(gh_run api "repos/${slug}" --jq '"\(.security_and_analysis.secret_scanning.status // "") \(.security_and_analysis.secret_scanning_push_protection.status // "")"' 2>&1)"; then
    github_section_error "${label}" "Administration: read" "${output}"
    return $?
  fi

  local statuses=("${output%% *}" "${output#* }")
  local features=(secret_scanning secret_scanning_push_protection)
  local changed=()
  local body=""
  local i

  for i in 0 1; do
    [ "${statuses[i]}" != "enabled" ] || continue

    changed+=("${features[i]}")
    body="${body:+${body}, }\"${features[i]}\": {\"status\": \"enabled\"}"
  done

  if [ "${#changed[@]}" -eq 0 ]; then
    echo "  ${label}: unchanged"
    return 0
  fi

  github_call "${label}" "Administration: write" api --method PATCH "repos/${slug}" --silent --input - <<<"{\"security_and_analysis\": {${body}}}" || return $?
  github_report "${label}" "would enable" "enabled" "${changed[*]}"
}

##
# Turn on Dependabot alerts.
#
# The read succeeds with no body when the alerts are on, and answers 404 when
# they are off.
#
github_apply_dependabot_alerts() {
  local label="Dependabot alerts"
  local slug="${github_owner}/${github_repo}"
  local output=""

  # A dry run that would create the repository has no setting to read.
  if [ "${github_repo_exists}" != "n" ]; then
    if output="$(gh_run api "repos/${slug}/vulnerability-alerts" 2>&1)"; then
      echo "  ${label}: unchanged"
      return 0
    fi

    if [[ ${output} != *"HTTP 404"* ]]; then
      github_section_error "${label}" "Administration: read" "${output}"
      return $?
    fi
  fi

  github_call "${label}" "Administration: write" api --method PUT "repos/${slug}/vulnerability-alerts" --silent || return $?
  github_report "${label}" "would enable" "enabled"
}

##
# Turn on private vulnerability reporting.
#
# GitHub offers it only on public repositories, so a private one is skipped.
#
github_apply_vulnerability_reporting() {
  local label="Private vulnerability reporting"
  local slug="${github_owner}/${github_repo}"
  local output=""

  if github_is_private; then
    echo "  ${label}: skipped (needs a public repository)"
    return 0
  fi

  # A dry run that would create the repository has no setting to read.
  if [ "${github_repo_exists}" != "n" ]; then
    if ! output="$(gh_run api "repos/${slug}/private-vulnerability-reporting" --jq .enabled 2>&1)"; then
      github_section_error "${label}" "Administration: read" "${output}"
      return $?
    fi

    if [ "${output}" = "true" ]; then
      echo "  ${label}: unchanged"
      return 0
    fi
  fi

  github_call "${label}" "Administration: write" api --method PUT "repos/${slug}/private-vulnerability-reporting" --silent || return $?
  github_report "${label}" "would enable" "enabled"
}

##
# Make the default GITHUB_TOKEN of workflows read-only and stop workflows from
# creating or approving pull requests.
#
github_apply_workflow_token() {
  local label="Workflow token"
  local slug="${github_owner}/${github_repo}"
  local output=""

  # A dry run that would create the repository has no setting to read.
  if [ "${github_repo_exists}" != "n" ]; then
    if ! output="$(gh_run api "repos/${slug}/actions/permissions/workflow" --jq '"\(.default_workflow_permissions) \(.can_approve_pull_request_reviews)"' 2>&1)"; then
      github_section_error "${label}" "Administration: read" "${output}"
      return $?
    fi

    if [ "${output}" = "read false" ]; then
      echo "  ${label}: unchanged"
      return 0
    fi
  fi

  github_call "${label}" "Administration: write" api --method PUT "repos/${slug}/actions/permissions/workflow" --silent -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false || return $?
  github_report "${label}" "would set to read-only, no pull request approvals" "set to read-only, no pull request approvals"
}

##
# Print the body of the tag ruleset.
#
# Releases run on any tag push, so only the maintain (actor 2) and admin
# (actor 5) repository roles may create, move or delete tags.
#
# @param $1 string Extra rules as comma-separated JSON objects (optional)
# @param $2 string Extra bypass actors as comma-separated JSON objects
#                  (optional)
#
github_tag_ruleset_body() {
  local rules='{"type": "creation"}, {"type": "update"}, {"type": "deletion"}'
  local actors='{"actor_id": 2, "actor_type": "RepositoryRole", "bypass_mode": "always"}, {"actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always"}'

  [ -z "${1:-}" ] || rules="${rules}, ${1}"
  [ -z "${2:-}" ] || actors="${actors}, ${2}"

  cat <<JSON
{
  "name": "${GITHUB_TAG_RULESET_NAME}",
  "target": "tag",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["~ALL"], "exclude": []}},
  "rules": [${rules}],
  "bypass_actors": [${actors}]
}
JSON
}

##
# Create the tag ruleset, or update it when it exists.
#
github_apply_tag_ruleset() {
  github_upsert_ruleset "Tag ruleset" "${GITHUB_TAG_RULESET_NAME}" "tag" github_tag_ruleset_body '.type != "creation" and .type != "update" and .type != "deletion"' '(.actor_type == "RepositoryRole" and (.actor_id == 2 or .actor_id == 5)) | not' "${GITHUB_TAG_RULESET_NAME}"
}

##
# Print the wanted required reviewers of the release environment as
# "ID LOGIN" lines.
#
# The logins come from github_release_reviewers, or default to the token's
# user.
#
github_release_reviewer_ids() {
  local login
  local id

  if [ -z "${github_release_reviewers}" ]; then
    gh_run api user --jq '"\(.id) \(.login)"'
    return
  fi

  for login in ${github_release_reviewers//,/ }; do
    id="$(gh_run api "users/${login}" --jq .id)" || return 1
    echo "${id} ${login}"
  done
}

##
# Limit a deployment environment to 1 ref pattern, creating it when missing.
#
# A job reads the secrets of an environment only when its ref can deploy to
# it. An environment with custom policies keeps them.
#
# Any other environment switches to custom policies. With no limit every ref
# deploys, and with protected branches only every branch deploys when the
# repository has no branch protection rules, while no tag ever does.
#
# The update request replaces the wait timer and the required reviewers, so the
# existing ones are read and sent back. Existing reviewers are kept. With
# reviewers on, the reviewers of github_release_reviewer_ids() that are missing
# are added, but the default reviewer only to an environment with none.
# GitHub offers required reviewers on a private repository only on GitHub
# Enterprise, so a private repository gets them only from an explicit
# github_release_reviewers. A failed reviewer lookup
# still applies the deployment policy, so the section fails only after the
# environment is limited.
#
# @param $1 string Section label, e.g. "Release environment"
# @param $2 string Environment name
# @param $3 string Policy name pattern, e.g. "*.*.*"
# @param $4 string Policy ref type: "tag" or "branch"
# @param $5 string Refs the policy names, for the report, e.g. "*.*.* tags"
# @param $6 string "1" to add required reviewers (optional)
# @return int 1 when the reviewer lookup or a call failed, 2 when skipped on a
#             403.
#
github_apply_environment() {
  local label="${1}"
  local name="${2}"
  local policy="${3}"
  local policy_type="${4}"
  local refs="${5}"
  local add_reviewers="${6:-0}"
  local path="repos/${github_owner}/${github_repo}/environments/${name}"
  local base='{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
  local body=""
  local state="missing"
  local reviewers=""
  local added=""
  local details="${name}"
  local note=""
  local status=0
  local output=""
  local list=1
  local modified=0
  local id
  local login

  # Prints the state ("custom" or "open"), the update body without reviewers
  # and the reviewers as comma-separated JSON objects, 1 per line. The
  # reviewers are built as strings, because gojq sorts the keys of an object
  # and the lookup below matches the "type" then "id" order.
  local jq_state='(if .deployment_branch_policy.custom_branch_policies == true then "custom" else "open" end), ({deployment_branch_policy: {protected_branches: false, custom_branch_policies: true}} + ([.protection_rules[]? | select(.type == "wait_timer") | {wait_timer}] | add // {}) + ([.protection_rules[]? | select(.type == "required_reviewers") | {prevent_self_review}] | add // {}) | tojson), ([.protection_rules[]? | select(.type == "required_reviewers") | .reviewers[]? | "{\"type\":\"\(.type)\",\"id\":\(.reviewer.id)}"] | join(","))'

  # A dry run that would create the repository has no environment to read.
  if [ "${github_repo_exists}" != "n" ]; then
    if output="$(gh_run api "${path}" --jq "${jq_state}" 2>&1)"; then
      { IFS= read -r state && IFS= read -r body && IFS= read -r reviewers; } <<<"${output}" || true
    elif [[ ${output} != *"HTTP 404"* ]]; then
      github_section_error "${label}" "Actions: read" "${output}"
      return $?
    fi
  fi

  [ -n "${body}" ] || body="${base}"

  if [ "${add_reviewers}" = "1" ] && [ -z "${github_release_reviewers}" ] && github_is_private; then
    note=" (reviewers skipped: a private repository needs GitHub Enterprise and --github-release-reviewers)"
  elif [ "${add_reviewers}" = "1" ] && { [ -z "${reviewers}" ] || [ -n "${github_release_reviewers}" ]; }; then
    # A failed lookup still lets the deployment policy apply below.
    if ! output="$(github_release_reviewer_ids 2>&1)"; then
      note=" (reviewers failed: ${output//$'\n'/ })"
      status=1
      output=""
    fi

    while read -r id login; do
      [ -n "${id}" ] || continue
      [[ ",${reviewers}," != *",{\"type\":\"User\",\"id\":${id}},"* ]] || continue

      reviewers="${reviewers:+${reviewers},}{\"type\":\"User\",\"id\":${id}}"
      added="${added:+${added}, }${login}"
    done <<<"${output}"
  fi

  if [ "${state}" != "custom" ] || [ -n "${added}" ]; then
    [ -z "${reviewers}" ] || body="${body%\}},\"reviewers\":[${reviewers}]}"
    github_call "${label}" "Administration: write" api --method PUT "${path}" --silent --input - <<<"${body}" || return $?
    modified=1
  fi

  # A missing environment has no policies to list. GitHub lists policies only
  # with custom policies on, which a dry run did not switch on.
  output=""
  [ "${state}" != "missing" ] || list=0
  [ "${state}" != "open" ] || [ "${dry_run}" != "1" ] || list=0

  if [ "${list}" = "1" ] && ! output="$(gh_run api "${path}/deployment-branch-policies" --paginate --jq '.branch_policies[] | .name' 2>&1)"; then
    github_section_error "${label}" "Actions: read" "${output}"
    return $?
  fi

  if [ -z "${output}" ]; then
    github_call "${label}" "Administration: write" api --method POST "${path}/deployment-branch-policies" --silent -f "name=${policy}" -f "type=${policy_type}" || return $?
    details="${details} for ${refs}"
    modified=1
  fi

  [ -z "${added}" ] || details="${details}, reviewed by ${added}"

  if [ "${modified}" = "0" ]; then
    echo "  ${label}: unchanged${note}"
  elif [ "${state}" = "missing" ]; then
    github_report "${label}" "would create" "created" "${details}${note}"
  else
    github_report "${label}" "would update" "updated" "${details}${note}"
  fi

  return "${status}"
}

##
# Limit the release environment to version tags and require a reviewer,
# creating it when missing.
#
# Its secrets sign the release assets and push the release image, and every
# release job waits for a reviewer to approve it.
#
github_apply_release_environment() {
  github_apply_environment "Release environment" "${GITHUB_RELEASE_ENVIRONMENT}" "${GITHUB_RELEASE_TAG_POLICY}" tag "${GITHUB_RELEASE_TAG_POLICY} tags" 1
}

##
# Limit the canary environment to the main branch, creating it when missing.
#
# Only a GITHUB_CANARY_WORKFLOW that reads the Docker Hub credentials from the
# environment needs it, so any other project is skipped without a report.
#
github_apply_canary_environment() {
  grep -qs "environment: ${GITHUB_CANARY_ENVIRONMENT}" "${GITHUB_CANARY_WORKFLOW}" || return 0

  github_apply_environment "Canary environment" "${GITHUB_CANARY_ENVIRONMENT}" "${GITHUB_CANARY_BRANCH_POLICY}" branch "the ${GITHUB_CANARY_BRANCH_POLICY} branch"
}

##
# Apply the security settings.
#
# A setting skipped on a 403 does not stop the others.
#
# @return int 1 when any setting failed.
#
github_apply_security() {
  local failed=0
  local setting

  for setting in github_apply_secret_scanning github_apply_dependabot_alerts github_apply_vulnerability_reporting github_apply_workflow_token github_apply_tag_ruleset github_apply_release_environment github_apply_canary_environment; do
    github_run_section "${setting}" || failed=1
  done

  return "${failed}"
}

##
# Read whether releases of the repository are immutable.
#
# Prints "ENABLED ENFORCED_BY_OWNER", e.g. "true false".
#
github_immutable_releases_status() {
  gh_run api "repos/${github_owner}/${github_repo}/immutable-releases" --jq '"\(.enabled) \(.enforced_by_owner)"' 2>&1
}

##
# Make releases published from now on immutable, so their tag and assets
# cannot change.
#
# GitHub can still read the setting as off right after a successful write, so
# it is read back and written once more when it did not take.
#
# A 'release-php.yml' that never publishes the release, in a project with no
# other release workflow to publish it, attaches its assets after the
# maintainer publishes. An immutable release rejects them, so such a project
# is skipped.
#
github_apply_immutable_releases() {
  local slug="${github_owner}/${github_repo}"
  local output=""
  local workflow=".github/workflows/release-php.yml"

  if [ -f "${workflow}" ] && [ ! -f .github/workflows/release-nodejs.yml ] && [ ! -f .github/workflows/release-shell.yml ] && ! grep -q -- '--draft=false' "${workflow}"; then
    echo "  Immutable releases: skipped (release-php.yml attaches assets after the release is published; update the project from Scaffold first)"
    return 0
  fi

  # A dry run that would create the repository has no setting to read.
  if [ "${github_repo_exists}" != "n" ]; then
    if ! output="$(github_immutable_releases_status)"; then
      github_section_error "Immutable releases" "Administration: read" "${output}"
      return $?
    fi

    if [ "${output#* }" = "true" ]; then
      echo "  Immutable releases: unchanged (enforced by the owner)"
      return 0
    fi

    if [ "${output%% *}" = "true" ]; then
      echo "  Immutable releases: unchanged"
      return 0
    fi
  fi

  local attempt

  for attempt in 1 2; do
    github_call "Immutable releases" "Administration: write" api --method PUT "repos/${slug}/immutable-releases" --silent || return $?

    if [ "${dry_run}" = "1" ]; then
      echo "  Immutable releases: would enable"
      return 0
    fi

    if ! output="$(github_immutable_releases_status)"; then
      github_section_error "Immutable releases" "Administration: read" "${output}"
      return $?
    fi

    if [ "${output%% *}" = "true" ]; then
      echo "  Immutable releases: enabled"
      return 0
    fi
  done

  echo "  Immutable releases: failed (still disabled after ${attempt} attempts)" >&2
  return 1
}

##
# Read the repository owner, the repository and the projects linked to it.
#
# @param $1 string jq filter for the response
#
github_read_linked_projects() {
  # GitHub answers with an error for a repository that a dry run would create,
  # so only the owner is read.
  if [ "${github_repo_exists}" = "n" ]; then
    # shellcheck disable=SC2016
    gh_run api graphql -f "owner=${github_owner}" -f 'query=query($owner: String!) { repositoryOwner(login: $owner) { __typename id } }' --jq "${1}" 2>&1
    return
  fi

  # shellcheck disable=SC2016
  gh_run api graphql -f "owner=${github_owner}" -f "repo=${github_repo}" -f 'query=query($owner: String!, $repo: String!) { repositoryOwner(login: $owner) { __typename id repository(name: $repo) { id projectsV2(first: 100, query: "is:open") { nodes { id url closed title } } } } }' --jq "${1}" 2>&1
}

##
# Check whether an open project is, or can be, linked to the repository.
#
# A repository without the Projects setting is not read. A failed read counts
# as linked, because the token may have no access to the projects.
#
github_has_linked_project() {
  [ "$(github_state has_projects)" = "true" ] || return 1

  local output
  output="$(github_read_linked_projects 'any(.data.repositoryOwner.repository.projectsV2.nodes[]?; . != null and (.closed | not))')" || return 0

  [ "${output}" = "true" ]
}

##
# Check whether SCAFFOLD_GITHUB_TOKEN is a fine-grained token, without tracing
# its value.
#
github_token_fine_grained() {
  local status=0

  xtrace_suspend
  # LCOV_EXCL_START
  [[ ${SCAFFOLD_GITHUB_TOKEN:-} == github_pat_* ]] || status=1
  xtrace_restore
  # LCOV_EXCL_STOP

  return "${status}"
}

##
# Print the project fields and their options as a JSON array.
#
github_project_fields_json() {
  local json=""
  local current=""
  local entry field option color description

  for entry in "${GITHUB_PROJECT_OPTIONS[@]}"; do
    IFS='|' read -r field option color description <<<"${entry}"

    if [ "${field}" != "${current}" ]; then
      [ -z "${json}" ] || json="${json}]}, "
      json="${json}{\"name\": \"${field}\", \"options\": ["
      current="${field}"
    else
      json="${json}, "
    fi

    json="${json}{\"name\": \"${option}\", \"color\": \"${color}\", \"description\": \"${description}\"}"
  done

  echo "[${json}]}]"
}

##
# Print the jq filter that works out the change of each project field.
#
# The filter prints 1 line per field with 5 tab-separated values: the action,
# the field name, the field ID, the names of the options to add and the full
# list of options as JSON. The action is "create", "update", "same", or "taken"
# when a field of another type has the name. An unused value is "-".
#
# An update replaces every option, and an option sent without its ID loses its
# items, so the existing options are sent back unchanged. Names match
# case-insensitively.
#
# A new project gets the options in the listed order. The options GitHub
# created it with keep their IDs, because its built-in workflows refer to
# them, and "Todo" becomes "Backlog".
#
# @param $1 string "true" for a project this run created, "false" otherwise
#
github_project_fields_filter() {
  cat <<JQ
[.data.node.fields.nodes[]? | select(.name != null)] as \$fields
| $(github_project_fields_json)[] as \$wanted
| ([\$fields[] | select((.name | ascii_downcase) == (\$wanted.name | ascii_downcase))][0]) as \$field
| if \$field == null then
    ["create", \$wanted.name, "-", (\$wanted.options | map(.name) | join(", ")), (\$wanted.options | tojson)]
  elif \$field.options == null then
    ["taken", \$wanted.name, "-", "-", "-"]
  else
    [\$wanted.options[] | select((.name | ascii_downcase) as \$name | all(\$field.options[]; (.name | ascii_downcase) != \$name))] as \$missing
    | if \$missing == [] then
        ["same", \$wanted.name, "-", "-", "-"]
      elif ${1} then
        [\$wanted.options[] | . as \$option | ([\$field.options[] | (.name | ascii_downcase) as \$name | select(\$name == (\$option.name | ascii_downcase) or (\$option.name == "Backlog" and \$name == "todo")) | {id}][0] // {}) + \$option] as \$options
        | [\$field.options[] | select(.id as \$id | all(\$options[]; .id != \$id))] as \$others
        | ["update", \$wanted.name, \$field.id, (\$missing | map(.name) | join(", ")), (\$options + \$others | tojson)]
      else
        ["update", \$wanted.name, \$field.id, (\$missing | map(.name) | join(", ")), (\$field.options + \$missing | tojson)]
      end
  end
| join("\t")
JQ
}

##
# Add the missing fields and options to a project.
#
# @param $1 string Project ID
# @param $2 string "true" for a project this run created, "false" otherwise
#
github_apply_project_fields() {
  local label="Project fields"
  local project_id="${1}"
  local output

  # shellcheck disable=SC2016
  if ! output="$(gh_run api graphql -f "id=${project_id}" -f 'query=query($id: ID!) { node(id: $id) { ... on ProjectV2 { fields(first: 100) { nodes { ... on ProjectV2FieldCommon { id name } ... on ProjectV2SingleSelectField { options { id name color description } } } } } } }' --jq "$(github_project_fields_filter "${2}")" 2>&1)"; then
    github_section_error "${label}" "${GITHUB_PROJECT_PERMISSION}" "${output}"
    return $?
  fi

  local changes=""
  local action name id added options body

  while IFS=$'\t' read -r action name id added options; do
    # shellcheck disable=SC2016
    case "${action}" in
      create)
        body='{"query": "mutation($id: ID!, $name: String!, $options: [ProjectV2SingleSelectFieldOptionInput!]!) { createProjectV2Field(input: {projectId: $id, dataType: SINGLE_SELECT, name: $name, singleSelectOptions: $options}) { clientMutationId } }", "variables": {"id": "'"${project_id}"'", "name": "'"${name}"'", "options": '"${options}"'}}'
        ;;
      update)
        body='{"query": "mutation($id: ID!, $options: [ProjectV2SingleSelectFieldOptionInput!]!) { updateProjectV2Field(input: {fieldId: $id, singleSelectOptions: $options}) { clientMutationId } }", "variables": {"id": "'"${id}"'", "options": '"${options}"'}}'
        ;;
      taken)
        echo "  ${label}: skipped ${name} (a field of another type has this name)"
        continue
        ;;
      *) continue ;;
    esac

    github_call "${label}" "${GITHUB_PROJECT_PERMISSION}" api graphql --silent --input - <<<"${body}" || return $?
    changes="${changes:+${changes}, }${name} (${added})"
  done <<<"${output}"

  if [ -z "${changes}" ]; then
    echo "  ${label}: unchanged"
    return 0
  fi

  github_report "${label}" "would add" "added" "${changes}"
}

##
# Create a project linked to the repository, with its fields.
#
# @param $1 string Owner ID
# @param $2 string Repository ID, empty for a repository a dry run would create
# @param $3 string Project name
#
github_create_project() {
  local label="Project"
  local output

  # shellcheck disable=SC2016
  if ! output="$(gh_write api graphql -f "ownerId=${1}" -f "repositoryId=${2:-REPOSITORY_ID}" -f "title=${3}" -f 'query=mutation($ownerId: ID!, $repositoryId: ID!, $title: String!) { createProjectV2(input: {ownerId: $ownerId, repositoryId: $repositoryId, title: $title}) { projectV2 { id url } } }' --jq '.data.createProjectV2.projectV2 | "\(.id)\t\(.url)"' 2>&1)"; then
    github_section_error "${label}" "${GITHUB_PROJECT_PERMISSION}" "${output}"
    return $?
  fi

  if [ "${dry_run}" = "1" ]; then
    echo "${output}"
    echo "  ${label}: would create ${3}"
    echo "  Project fields: would add Status, Priority, Size"
    return 0
  fi

  local url="${output#*$'\t'}"

  echo "  ${label}: created ${3} (${url})"
  # No API call turns on a built-in workflow.
  echo "  ${label}: to add new issues automatically, turn on 'Auto-add to project' at ${url}/workflows"

  github_apply_project_fields "${output%%$'\t'*}" true
}

##
# Create or update the GitHub project of the repository.
#
# The project is the one with github_project_number, or the open project linked
# to the repository that has the wanted name. Without either, a new one is
# created. A repository linked only to projects of other names is skipped
# unless a name was given, so it does not end up with 2 boards.
#
# @return int 0 on success, 2 when skipped, 1 otherwise.
#
github_apply_project() {
  local label="Project"
  local name="${github_project_name:-${github_repo}}"
  local output=""

  # Prints the owner and the repository, then 1 line per open linked project.
  if ! output="$(github_read_linked_projects '.data.repositoryOwner | "\(.__typename)\t\(.id)\t\(.repository.id // "")", (.repository.projectsV2.nodes[]? | select(. != null and (.closed | not)) | "\(.id)\t\(.url)\t\(.title)")')"; then
    github_section_error "${label}" "${GITHUB_PROJECT_PERMISSION}" "${output}"
    return $?
  fi

  local owner_type owner_id repo_id
  IFS=$'\t' read -r owner_type owner_id repo_id <<<"${output%%$'\n'*}"

  if [ "${owner_type}" = "User" ] && github_token_fine_grained; then
    echo "  ${label}: skipped (a fine-grained token cannot access the projects of a personal account; use a classic token with the project scope)"
    return 2
  fi

  local linked=()
  local line

  while IFS= read -r line; do
    linked+=("${line}")
  done < <(sed 1d <<<"${output}")

  local project=""
  local others=""
  local is_linked=0
  local title

  if [ -n "${github_project_number}" ]; then
    # shellcheck disable=SC2016
    if ! project="$(gh_run api graphql -f "owner=${github_owner}" -F "number=${github_project_number}" -f 'query=query($owner: String!, $number: Int!) { repositoryOwner(login: $owner) { ... on ProjectV2Owner { projectV2(number: $number) { id url title } } } }' --jq '.data.repositoryOwner.projectV2 | "\(.id)\t\(.url)\t\(.title)"' 2>&1)"; then
      github_section_error "${label}" "${GITHUB_PROJECT_PERMISSION}" "${project}"
      return $?
    fi

    for line in ${linked[@]+"${linked[@]}"}; do
      [ "${line%%$'\t'*}" != "${project%%$'\t'*}" ] || is_linked=1
    done
  else
    for line in ${linked[@]+"${linked[@]}"}; do
      title="${line#*$'\t'*$'\t'}"

      if [ "$(to_lowercase "${title}")" != "$(to_lowercase "${name}")" ]; then
        others="${others:+${others}; }${title}"
        continue
      fi

      if [ -n "${project}" ]; then
        echo "  ${label}: skipped (several projects named ${name} are linked to the repository. Pass --github-project-number)"
        return 2
      fi

      project="${line}"
      is_linked=1
    done

    if [ -z "${project}" ] && [ -n "${others}" ] && [ -z "${github_project_name}" ]; then
      echo "  ${label}: skipped (the repository is linked to ${others}. Pass --github-project-number to use a project, or --github-project-name to create another)"
      return 2
    fi
  fi

  if [ -z "${project}" ]; then
    github_create_project "${owner_id}" "${repo_id}" "${name}" || return $?
  else
    if [ "${is_linked}" = "1" ]; then
      echo "  ${label}: unchanged"
    else
      # shellcheck disable=SC2016
      github_call "${label}" "${GITHUB_PROJECT_PERMISSION}" api graphql --silent -f "projectId=${project%%$'\t'*}" -f "repositoryId=${repo_id:-REPOSITORY_ID}" -f 'query=mutation($projectId: ID!, $repositoryId: ID!) { linkProjectV2ToRepository(input: {projectId: $projectId, repositoryId: $repositoryId}) { clientMutationId } }' || return $?
      github_report "${label}" "would link" "linked" "${project#*$'\t'*$'\t'}"
    fi

    github_apply_project_fields "${project%%$'\t'*}" false || return $?
  fi

  # The general settings turn the setting on when they are applied. A new
  # repository has it on.
  if [ "${github_settings}" = "y" ] || [ "${github_repo_exists}" = "n" ] || [ "$(github_state has_projects)" = "true" ]; then
    return 0
  fi

  github_call "Projects setting" "Administration: write" api --method PATCH "repos/${github_owner}/${github_repo}" --silent -F has_projects=true || return $?
  github_report "Projects setting" "would enable" "enabled"
}

##
# Print the body of the default branch ruleset.
#
# The release workflows accept a tag on a version branch, such as '1.x', so the
# ruleset covers those branches too.
#
# The admin repository role (actor 5) bypasses the ruleset, so the owner can
# still push directly.
#
# @param $1 string Extra rules as comma-separated JSON objects (optional)
# @param $2 string Extra bypass actors as comma-separated JSON objects
#                  (optional)
#
github_ruleset_body() {
  local rules='{"type": "deletion"}, {"type": "non_fast_forward"}'
  local actors='{"actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always"}'

  [ -z "${1:-}" ] || rules="${rules}, ${1}"
  [ -z "${2:-}" ] || actors="${actors}, ${2}"

  cat <<JSON
{
  "name": "${GITHUB_RULESET_NAME}",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH", "refs/heads/[0-9]*.x"], "exclude": []}},
  "rules": [${rules}],
  "bypass_actors": [${actors}]
}
JSON
}

##
# Find an active ruleset of any name that targets only the default branch.
#
# The list of rulesets leaves out their conditions, so each one is read.
#
# A ruleset that anyone but the admin role bypasses is not reused, because they
# would then bypass the rules added to it.
#
# Sets github_ruleset_match to "ID<TAB>NAME", left empty when none matches.
#
# @param $1 string Section label, e.g. "Ruleset"
# @return int 0 on success, 2 when several match, when others bypass the match
#             or on a 403, 1 otherwise.
#
github_find_default_branch_ruleset() {
  local label="${1}"
  local slug="${github_owner}/${github_repo}"
  local branch
  local output
  local line
  local matches=""
  local bypassed=""
  local count=0
  branch="$(github_state default_branch)"
  branch="${branch:-main}"
  github_ruleset_match=""

  if ! output="$(gh_run api "repos/${slug}/rulesets" --paginate --jq '.[] | select(.enforcement == "active" and .target == "branch" and .source_type == "Repository") | "\(.id)\t\(.name)"' 2>&1)"; then
    github_section_error "${label}" "Administration: read" "${output}"
    return $?
  fi

  # Prints "match", "bypassed" when others than the admin role bypass the
  # matching ruleset, or "other".
  local jq_match="if (.conditions.ref_name | ((.exclude // []) == []) and ((.include // []) | length > 0 and all(.[]; . == \"~DEFAULT_BRANCH\" or . == \"refs/heads/${branch//\"/\\\"}\"))) then (if any(.bypass_actors[]?; .actor_type != \"RepositoryRole\" or .actor_id != 5) then \"bypassed\" else \"match\" end) else \"other\" end"

  while IFS= read -r line; do
    [ -n "${line}" ] || continue

    if ! output="$(gh_run api "repos/${slug}/rulesets/${line%%$'\t'*}" --jq "${jq_match}" 2>&1)"; then
      github_section_error "${label}" "Administration: read" "${output}"
      return $?
    fi

    [ "${output}" != "other" ] || continue
    [ "${output}" != "bypassed" ] || bypassed=1

    github_ruleset_match="${line}"
    matches="${matches:+${matches}; }${line#*$'\t'}"
    count=$((count + 1))
  done <<<"${output}"

  if [ "${count}" -gt 1 ]; then
    echo "  ${label}: skipped (several rulesets target only the default branch: ${matches}. Rename 1 of them to ${GITHUB_RULESET_NAME})"
    return 2
  fi

  if [ -n "${bypassed}" ]; then
    echo "  ${label}: skipped (${matches} targets only the default branch, and others than admins can bypass it. Review its bypass list, then rename it to ${GITHUB_RULESET_NAME})"
    return 2
  fi
}

##
# Print the jq filter that works out the update of an existing ruleset.
#
# The filter prints 5 lines: the rules and the bypass actors to add to the
# body as comma-separated JSON objects, "unchanged" or "changed", the names of
# the required checks kept from other apps, and the names of those removed.
#
# A given required status checks rule replaces the GitHub Actions checks. The
# checks of other apps stay, and so do the other parameters of the rule. A
# check with no app stays unless a given check has the same name.
#
# @param $1 string Ruleset body without extra rules or bypass actors
# @param $2 string jq condition that holds for each rule to keep
# @param $3 string jq condition that holds for each bypass actor to keep
# @param $4 string Required status checks rule as a JSON object (optional)
#
github_ruleset_update_filter() {
  cat <<JQ
def sorted_rules: map(if .type == "required_status_checks" then .parameters.required_status_checks |= sort_by(.context, .integration_id) else . end) | sort_by(.type);
def sorted_actors: sort_by(.actor_type, .actor_id);
${1} as \$base
| ${4:-null} as \$new
| ([.rules[]? | select(.type == "required_status_checks") | .parameters][0] // {}) as \$parameters
| [\$new.parameters.required_status_checks[]?.context] as \$names
| [\$parameters.required_status_checks[]? | select(\$new != null) | .replaced = (.context as \$name | any(\$names[]; . == \$name))] as \$current
| [\$current[] | select(.integration_id != ${GITHUB_ACTIONS_APP_ID} and (.integration_id != null or (.replaced | not))) | del(.replaced)] as \$kept
| [\$current[] | select(.integration_id == ${GITHUB_ACTIONS_APP_ID} and (.replaced | not)) | .context] as \$removed
| [\$new | select(. != null) | .parameters += (\$parameters + {required_status_checks: (.parameters.required_status_checks + \$kept)})] as \$checks
| ([.rules[]? | select(${2})] + \$checks) as \$rules
| [.bypass_actors[]? | select(${3})] as \$actors
| (
    .name == \$base.name
    and .enforcement == \$base.enforcement
    and .conditions == \$base.conditions
    and ([.rules[]?] | sorted_rules) == (\$base.rules + \$rules | sorted_rules)
    and ([.bypass_actors[]?] | sorted_actors) == (\$base.bypass_actors + \$actors | sorted_actors)
  ) as \$same
| (\$rules | map(tojson) | join(", ")),
  (\$actors | map(tojson) | join(", ")),
  (if \$same then "unchanged" else "changed" end),
  (\$kept | map(.context) | join("; ")),
  (\$removed | join("; "))
JQ
}

##
# Create a ruleset, or update the one with the same name and target.
#
# The update body replaces the rules and bypass actors, so the ones the caller
# does not manage are read and sent back. Without a branch ruleset of that
# name, one that targets only the default branch is updated and renamed, so
# the branch does not end up with 2.
#
# @param $1 string Section label, e.g. "Ruleset"
# @param $2 string Ruleset name
# @param $3 string Ruleset target: "branch" or "tag"
# @param $4 string Function that prints the body, given extra rules and extra
#                  bypass actors as comma-separated JSON objects
# @param $5 string jq condition that holds for each rule to keep
# @param $6 string jq condition that holds for each bypass actor to keep
# @param $7 string Details for the report
# @param $8 string Required status checks rule as a JSON object (optional)
#
github_upsert_ruleset() {
  local label="${1}"
  local name="${2}"
  local target="${3}"
  local body="${4}"
  local keep_rule="${5}"
  local keep_actor="${6}"
  local details="${7}"
  local checks_rule="${8:-}"
  local slug="${github_owner}/${github_repo}"
  local output=""

  # A dry run that would create the repository has no rulesets to read.
  if [ "${github_repo_exists}" != "n" ] && ! output="$(gh_run api "repos/${slug}/rulesets" --paginate --jq ".[] | select(.name == \"${name}\" and .target == \"${target}\" and .source_type == \"Repository\") | .id" 2>&1)"; then
    github_section_error "${label}" "Administration: read" "${output}"
    return $?
  fi

  local id="${output%%$'\n'*}"

  if [ -z "${id}" ] && [ "${target}" = "branch" ] && [ "${github_repo_exists}" != "n" ]; then
    github_find_default_branch_ruleset "${label}" || return $?
    id="${github_ruleset_match%%$'\t'*}"
    [ -z "${id}" ] || details="${details} (renamed from ${github_ruleset_match#*$'\t'})"
  fi

  if [ -z "${id}" ]; then
    github_call "${label}" "Administration: write" api --method POST "repos/${slug}/rulesets" --silent --input - <<<"$("${body}" "${checks_rule}")" || return $?
    github_report "${label}" "would create" "created" "${details}"
    return 0
  fi

  if ! output="$(gh_run api "repos/${slug}/rulesets/${id}" --jq "$(github_ruleset_update_filter "$("${body}")" "${keep_rule}" "${keep_actor}" "${checks_rule}")" 2>&1)"; then
    github_section_error "${label}" "Administration: read" "${output}"
    return $?
  fi

  local rules=""
  local actors=""
  local state=""
  local kept_checks=""
  local removed_checks=""
  { IFS= read -r rules && IFS= read -r actors && IFS= read -r state && IFS= read -r kept_checks && IFS= read -r removed_checks; } <<<"${output}" || true

  [ -z "${kept_checks}" ] || echo "  Required checks: kept ${kept_checks}"

  if [ "${state}" = "unchanged" ]; then
    echo "  ${label}: unchanged"
    return 0
  fi

  github_call "${label}" "Administration: write" api --method PUT "repos/${slug}/rulesets/${id}" --silent --input - <<<"$("${body}" "${rules}" "${actors}")" || return $?
  [ -z "${removed_checks}" ] || github_report "Required checks" "would remove" "removed" "${removed_checks}"
  github_report "${label}" "would update" "updated" "${details}"
}

##
# Create the default branch ruleset, or update it when it exists.
#
# A given required status checks rule replaces the GitHub Actions checks of
# the existing one; without it, the existing one is kept.
#
# @param $1 string Required status checks rule as a JSON object (optional)
#
github_apply_ruleset() {
  local checks_rule="${1:-}"
  local details="${GITHUB_RULESET_NAME}"
  local keep_rule='.type != "deletion" and .type != "non_fast_forward"'

  if [ -n "${checks_rule}" ]; then
    details="${details} with required checks"
    keep_rule="${keep_rule} and .type != \"required_status_checks\""
  fi

  github_upsert_ruleset "Ruleset" "${GITHUB_RULESET_NAME}" "branch" github_ruleset_body "${keep_rule}" '(.actor_type == "RepositoryRole" and .actor_id == 5) | not' "${details}" "${checks_rule}"
}

##
# Check whether a workflow file read from stdin runs on pull requests to a
# branch.
#
# Reads the top-level 'on' key, quoted or not, in its string, list and map
# forms, and only the events directly under it. A 'pull_request' trigger
# counts only when no 'paths', 'paths-ignore' or 'branches-ignore' filter can
# skip it, and when its 'branches' list, if any, matches the branch. Comments
# are ignored, and 'pull_request_target' does not count.
#
# @param $1 string Branch the pull requests target (default: main)
#
github_workflow_has_pull_request() {
  # The awk program is not bash, so kcov cannot trace its lines.
  # LCOV_EXCL_START
  awk -v branch="${1:-main}" -v sq="'" '
    function unquote(value) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
      gsub("^[\"" sq "]|[\"" sq "]$", "", value)
      return value
    }
    function glob_match(pattern, text, re) {
      re = pattern
      gsub(/\./, "\\.", re)
      gsub(/\*+/, ".*", re)
      gsub(/\?/, ".", re)
      return text ~ ("^" re "$")
    }
    function add_branches(list, count, parts, i, pattern) {
      count = split(list, parts, ",")
      for (i = 1; i <= count; i++) {
        pattern = unquote(parts[i])
        if (pattern == "") continue
        has_branches = 1
        if (glob_match(pattern, branch)) branch_matches = 1
      }
    }
    {
      line = $0
      sub(/[[:space:]]+#.*$/, "", line)
      if (line ~ /^[[:space:]]*(#.*)?$/) next
      match(line, /^[[:space:]]*/)
      indent = RLENGTH
      key = substr(line, indent + 1)
    }
    indent == 0 {
      in_on = (key ~ ("^[\"" sq "]?on[\"" sq "]?:"))
      in_pr = 0
      base = 0
      if (in_on) {
        rest = key
        sub(/^[^:]*:/, "", rest)
        if (rest ~ /(^|[^a-z_])pull_request([^a-z_]|$)/) found = 1
      }
      next
    }
    !in_on { next }
    base == 0 { base = indent }
    indent <= base {
      in_pr = 0
      in_branches = 0
      if (indent == base && key ~ ("^(-[[:space:]]+)?[\"" sq "]?pull_request[\"" sq "]?[[:space:]]*(:.*)?$")) {
        found = 1
        in_pr = 1
        pr_indent = 0
      }
      next
    }
    in_pr {
      if (pr_indent == 0) pr_indent = indent
      if (indent == pr_indent) {
        in_branches = 0
        if (key ~ /^(paths|paths-ignore|branches-ignore):/) filtered = 1
        if (key ~ /^branches:/) {
          in_branches = 1
          rest = key
          sub(/^branches:/, "", rest)
          # Brackets inside a pattern, such as "[0-9]+.x", are part of it.
          sub(/^[[:space:]]*\[/, "", rest)
          sub(/\][[:space:]]*$/, "", rest)
          if (rest ~ /[^[:space:]]/) add_branches(rest)
        }
      } else if (in_branches && key ~ /^-/) {
        sub(/^-[[:space:]]*/, "", key)
        add_branches(key)
      }
    }
    END { exit (found && !filtered && (!has_branches || branch_matches)) ? 0 : 1 }
  '
  # LCOV_EXCL_STOP
}

##
# Build the required status checks rule from a list of check names.
#
# @param $1 string Check names, 1 per line
#
github_checks_rule_json() {
  local checks=""
  local name

  while IFS= read -r name; do
    [ -n "${name}" ] || continue
    name="${name//\\/\\\\}"
    name="${name//\"/\\\"}"
    checks="${checks:+${checks}, }{\"context\": \"${name}\", \"integration_id\": ${GITHUB_ACTIONS_APP_ID}}"
  done <<<"${1}"

  [ -n "${checks}" ] || return 0

  echo "{\"type\": \"required_status_checks\", \"parameters\": {\"strict_required_status_checks_policy\": false, \"do_not_enforce_on_create\": false, \"required_status_checks\": [${checks}]}}"
}

##
# Work out the required checks from the latest commit on the default branch.
#
# Only GitHub Actions checks from workflows with a 'pull_request' trigger
# count, because a push-only check never reports on a pull request and would
# block every one. A manual run does not count, because it can add jobs that
# pull requests never start. Each check is traced through its check suite to
# the workflow file at that commit, read through the API so no checkout is
# needed.
#
# Sets github_checks_rule, left empty when no check qualifies.
#
# @return int 0 on success, 2 when skipped on a 403, 1 otherwise.
#
github_compute_checks() {
  local slug="${github_owner}/${github_repo}"
  local branch
  branch="$(github_state default_branch)"
  branch="${branch:-main}"
  github_checks_rule=""

  # Branch names may hold URL metacharacters, which must not end the path.
  local ref="${branch//%/%25}"
  ref="${ref//#/%23}"
  ref="${ref//\?/%3F}"

  local output

  if ! output="$(gh_run api "repos/${slug}/commits/${ref}/check-runs" --paginate --jq ".check_runs[] | select(.app.id == ${GITHUB_ACTIONS_APP_ID} and .conclusion != \"skipped\" and .conclusion != \"cancelled\" and .conclusion != \"neutral\") | [(.check_suite.id | tostring), .head_sha, .name] | join(\"\\t\")" 2>&1)"; then
    # An empty repository has no commit on its default branch to read.
    if [[ ${output} == *"No commit found for SHA"* ]]; then
      echo "  Required checks: none found, because ${branch} has no commits"
      return 0
    fi

    github_section_error "Required checks" "Checks: read" "${output}"
    return $?
  fi

  local suites="|"
  local check_names=""
  local line suite sha name run event path head decision

  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    suite="${line%%$'\t'*}"
    line="${line#*$'\t'}"
    sha="${line%%$'\t'*}"
    name="${line#*$'\t'}"

    # Each check suite is 1 workflow run, so its file is read once.
    if [[ ${suites} == *"|${suite}:"* ]]; then
      decision="${suites#*|"${suite}":}"
      decision="${decision%%|*}"
    else
      decision="n"

      if ! run="$(gh_run api "repos/${slug}/actions/runs?check_suite_id=${suite}" --jq '.workflow_runs[0] | [.event // "", .path // "", .head_branch // ""] | join("\t")' 2>&1)"; then
        github_section_error "Required checks" "Actions: read" "${run}"
        return $?
      fi

      IFS=$'\t' read -r event path head <<<"${run}"

      # These runs start the matrix entries that other pull requests leave out.
      case "${event}:${head}" in
        workflow_dispatch:* | pull_request*:release/*) path="" ;;
      esac

      if [ -n "${path}" ] && gh_run api -H "Accept: application/vnd.github.raw" "repos/${slug}/contents/${path}?ref=${sha}" 2>/dev/null | github_workflow_has_pull_request "${branch}"; then
        decision="y"
      fi

      suites="${suites}${suite}:${decision}|"
    fi

    [ "${decision}" = "n" ] || check_names="${check_names}${name}"$'\n'
  done <<<"${output}"

  check_names="$(printf '%s' "${check_names}" | sort -u)"

  if [ -z "${check_names}" ]; then
    echo "  Required checks: none found on ${branch}"
    return 0
  fi

  github_checks_rule="$(github_checks_rule_json "${check_names}")"
  echo "  Required checks: ${check_names//$'\n'/; }"
}

##
# Print the command that adds the required checks once CI has run.
#
github_rerun_hint() {
  echo "  After CI finishes, run the following command to require its checks:"
  echo "    curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github --github-owner=${github_owner} --github-repo=${github_repo} --no-github-settings --no-github-labels"
}

##
# List the CI runs of the pushed commit as "status<TAB>conclusion<TAB>name".
#
# Sets github_runs. A commit can start more runs than the default page of 20,
# so the limit is raised.
#
# @return int 1 when the runs cannot be listed.
#
github_list_runs() {
  local output

  if ! output="$(gh_run run list --repo "${github_owner}/${github_repo}" --commit "${github_pushed_sha}" --limit 100 --json status,conclusion,name --jq '.[] | [.status, (.conclusion // ""), .name] | join("\t")' 2>&1)"; then
    echo "  CI: could not list the runs (${output//$'\n'/ })" >&2
    return 1
  fi

  github_runs="${output}"
}

##
# Wait for the CI runs of the pushed commit to finish.
#
# Polls instead of using 'timeout', which macOS does not ship. An interrupt
# stops the wait and prints the command to finish the job later.
#
# @return int 0 when every run finished, 1 when none appeared, the runs could
#   not be listed or the deadline passed.
#
github_wait_for_runs() {
  local deadline=$((SECONDS + github_runs_timeout))
  github_runs=""

  trap 'github_wait_interrupted' INT

  echo "  Waiting for the CI runs of the pushed commit"

  while :; do
    if ! github_list_runs; then
      trap - INT
      return 1
    fi

    [ -z "${github_runs}" ] || break

    if [ "${SECONDS}" -ge "${deadline}" ]; then
      trap - INT
      echo "  CI: no runs started within ${github_runs_timeout}s"
      return 1
    fi

    sleep "${github_poll_interval}"
  done

  deadline=$((SECONDS + github_wait_timeout))

  while grep -qv $'^completed\t' <<<"${github_runs}"; do
    if [ "${SECONDS}" -ge "${deadline}" ]; then
      trap - INT
      echo "  CI: runs still in progress after ${github_wait_timeout}s"
      return 1
    fi

    sleep "${github_poll_interval}"

    if ! github_list_runs; then
      trap - INT
      return 1
    fi
  done

  trap - INT

  local total
  local failed
  total="$(grep -c . <<<"${github_runs}")"
  failed="$(awk -F '\t' '$2 != "success" && $2 != "skipped" && $2 != "neutral" { print $3 }' <<<"${github_runs}")"

  echo "  CI: ${total} runs finished"

  if [ -n "${failed}" ]; then
    echo "  Warning: these runs failed, so pull requests stay blocked until CI passes: ${failed//$'\n'/; }"
  fi

  return 0
}

##
# Stop waiting for CI on an interrupt.
#
github_wait_interrupted() {
  echo
  echo "  CI: waiting was interrupted, so the ruleset has no required checks."
  github_rerun_hint
  exit 130
}

##
# Check the prerequisites of creating and pushing a repository.
#
# @return int 0 when 'git' is installed and git user.email is set.
#
github_creation_prerequisites() {
  if ! has_command git; then
    echo "Skipping repository creation: 'git' is not installed."
    return 1
  fi

  if [ -z "$(git config user.email 2>/dev/null || true)" ]; then
    echo "Skipping repository creation: git user.email is not set. Run 'git config --global user.email \"you@example.com\"' first."
    return 1
  fi
}

##
# Run a 'git' call that changes the repository, or print it under --dry-run.
#
git_write() {
  if [ "${dry_run}" != "1" ]; then
    git "$@"
    return
  fi

  local call
  printf -v call ' %q' "$@"
  echo "  [dry-run] git${call}"
}

##
# Print the path of this script when it is removed at the end of the run.
#
# "${BASH_SOURCE[0]}" is empty when the script is piped through 'curl ... |
# bash', so only a real file on disk is printed.
#
self_removal_path() {
  local script_path="${BASH_SOURCE[0]:-}"

  [ "${remove_self}" != "n" ] || return 0
  [ -n "${script_path}" ] && [ -f "${script_path}" ] || return 0

  echo "${script_path}"
}

##
# Remove this script, unless --keep was passed or it was piped.
#
remove_self_script() {
  local script_path
  script_path="$(self_removal_path)"

  [ -z "${script_path}" ] || rm -- "${script_path}" || true
}

##
# Print a pathspec that leaves this script out of a commit.
#
# The script is removed only at the very end of the run, after the commit, so
# it never reaches the project's history. Prints nothing when the script stays
# or lives outside the current directory.
#
github_self_exclude() {
  local script_path
  script_path="$(self_removal_path)"

  [ -n "${script_path}" ] || return 0

  script_path="${script_path#"${PWD}"/}"
  script_path="${script_path#./}"

  [[ ${script_path} != /* ]] || return 0

  echo ":(exclude)${script_path}"
}

##
# Push with SCAFFOLD_GITHUB_TOKEN, independent of local git credentials.
#
# The empty helper clears any configured one, and the inline helper reads the
# token from the environment, so it never appears on the command line.
#
# @param $1 string Repository URL
# @param $2 string Branch to push
#
github_git_push() {
  local status=0

  xtrace_suspend
  # LCOV_EXCL_START
  # shellcheck disable=SC2016
  SCAFFOLD_GITHUB_TOKEN="${SCAFFOLD_GITHUB_TOKEN:-}" GIT_TERMINAL_PROMPT=0 git_write -c credential.helper= -c 'credential.helper=!f() { echo username=x-access-token; echo "password=${SCAFFOLD_GITHUB_TOKEN}"; }; f' push -q "${1}" "HEAD:refs/heads/${2}" || status=$?
  xtrace_restore
  # LCOV_EXCL_STOP

  return "${status}"
}

##
# Create the GitHub repository and push the local commits to it.
#
# Initialises git and commits every file when needed. An existing 'origin'
# is never rewritten.
#
# @return int 1 when any step failed.
#
github_create_repo() {
  local slug="${github_owner}/${github_repo}"
  local url="https://github.com/${slug}.git"
  local exclude
  local fresh=0

  github_creation_prerequisites || return 1

  exclude="$(github_self_exclude)"

  echo "  Creating ${github_visibility} repository ${slug}"

  if [ ! -e .git ]; then
    fresh=1
    git_write init -q || return 1
    git_write symbolic-ref HEAD refs/heads/main || return 1
  fi

  if [ "${fresh}" = "1" ] || ! git rev-parse --verify -q HEAD >/dev/null 2>&1; then
    git_write add -A -- . ${exclude:+"${exclude}"} || return 1
    git_write commit -q -m "Initial commit." || return 1
  elif [ -n "$(git status --porcelain -- . ${exclude:+"${exclude}"} 2>/dev/null)" ]; then
    echo "  Warning: uncommitted changes are not pushed."
  fi

  local rc=0
  github_call "Repository" "Administration: write" repo create "${slug}" "--${github_visibility}" || rc=$?
  [ "${rc}" -eq 0 ] || return 1

  if [ "${fresh}" = "1" ] || ! git remote get-url origin >/dev/null 2>&1; then
    git_write remote add origin "${url}" || return 1
  fi

  github_created=1

  if [ "${github_push}" = "n" ]; then
    echo "  Push: skipped"
  else
    local branch="main"
    [ "${fresh}" = "1" ] || branch="$(git symbolic-ref --short HEAD 2>/dev/null || echo main)"

    # A re-run finds the repository and skips creation, so the push has to be
    # finished by hand.
    if ! github_git_push "${url}" "${branch}"; then
      echo "  Push: failed. The repository exists but is empty. Push with 'git push -u origin ${branch}', then run 'curl -fsSL https://getscaffold.dev/install.sh | bash -s -- github' to apply the settings." >&2
      return 1
    fi

    git_write config "branch.${branch}.remote" origin
    git_write config "branch.${branch}.merge" "refs/heads/${branch}"

    if [ "${dry_run}" != "1" ]; then
      github_pushed_sha="$(git rev-parse HEAD)"
      echo "  Pushed ${branch} to ${url}"
    fi
  fi

  # A dry run creates nothing, so there is no new state to read.
  [ "${dry_run}" = "1" ] || github_load_repo
}

##
# Apply the ruleset to a repository this run created.
#
# The ruleset goes on first without checks. After the first CI run finishes,
# its pull-request checks are added.
#
github_apply_new_ruleset() {
  github_apply_ruleset || return $?

  if [ "${dry_run}" = "1" ]; then
    if [ "${github_wait_checks}" != "n" ] && [ "${github_push}" != "n" ]; then
      echo "  CI: would wait for the first CI run and require its checks"
    fi

    return 0
  fi

  if [ "${github_wait_checks}" = "n" ] || [ -z "${github_pushed_sha}" ]; then
    github_rerun_hint
    return 0
  fi

  if ! github_wait_for_runs; then
    github_rerun_hint
    return 0
  fi

  github_compute_checks || return $?

  if [ -z "${github_checks_rule}" ]; then
    github_rerun_hint
    return 0
  fi

  github_apply_ruleset "${github_checks_rule}"
}

##
# Apply the ruleset to an existing repository, with the checks of its latest
# CI run when requested.
#
github_apply_existing_ruleset() {
  if [ "${github_required_checks}" != "y" ]; then
    github_apply_ruleset
    return
  fi

  github_compute_checks || return $?

  github_apply_ruleset "${github_checks_rule}" || return $?

  [ -n "${github_checks_rule}" ] || github_rerun_hint
}

##
# Apply the selected sections to the GitHub repository.
#
# A section skipped on a 403 neither stops the others nor fails the run.
#
# @return int 1 when the repository cannot be read or any section failed.
#
configure_github() {
  echo
  echo "Configuring GitHub repository ${github_owner}/${github_repo}"
  [ "${dry_run}" != "1" ] || echo "  Dry run: nothing is changed."

  if [ -z "${github_repo_exists}" ]; then
    local rc=0
    github_load_repo || rc=$?
    [ "${rc}" -eq 0 ] || [ "${rc}" -eq 3 ] || return 1
  fi

  if [ "${github_repo_exists}" = "n" ]; then
    if [ "${github_create}" != "y" ]; then
      github_missing_error
      return 1
    fi

    github_create_repo || return 1
  fi

  local failed=0

  if [ "${github_settings}" = "y" ]; then
    github_run_section github_apply_settings || failed=1
  fi

  if [ "${github_labels}" = "y" ]; then
    github_run_section github_apply_labels || failed=1
  fi

  if [ "${github_security}" = "y" ]; then
    github_apply_security || failed=1
  fi

  if [ "${github_immutable_releases}" = "y" ]; then
    github_run_section github_apply_immutable_releases || failed=1
  fi

  # Before the ruleset, which can wait for CI.
  if [ "${github_project}" = "y" ]; then
    github_run_section github_apply_project || failed=1
  fi

  if [ "${github_ruleset}" = "y" ] && [ "${github_created}" = "1" ]; then
    github_run_section github_apply_new_ruleset || failed=1
  elif [ "${github_ruleset}" = "y" ]; then
    github_run_section github_apply_existing_ruleset || failed=1
  fi

  if [ "${failed}" = "1" ]; then
    echo "GitHub repository settings finished with errors." >&2
    return 1
  fi

  echo "GitHub repository settings complete."
}

##
# Prompt for the GitHub repository and the sections to apply.
#
# A repository that does not exist is offered for creation, and the creation
# prompts appear only then.
#
# @return int 1 when the repository cannot be read or is not created.
#
github_collect_interactive() {
  github_owner="$(ask "  GitHub owner" "${github_owner}")"
  github_repo="$(ask "  GitHub repository" "${github_repo}")"

  github_check_origin || return 1

  local rc=0
  github_load_repo || rc=$?

  if [ "${rc}" -eq 3 ]; then
    if [ "${github_create}" != "y" ]; then
      github_create="$(ask_yesno "  ${github_owner}/${github_repo} does not exist. Create it")"
      [ "${github_create}" = "y" ] || return 1
    fi

    github_creation_prerequisites || return 1

    github_visibility="$(ask_choice "  Visibility" "public" "public private")"
  elif [ "${rc}" -ne 0 ]; then
    return 1
  elif [ "${github_create}" = "y" ]; then
    echo "  ${github_owner}/${github_repo} already exists, so only its settings are applied."
    github_create="n"
  fi

  github_settings="$(ask_yesno "  Apply general settings")"
  if [ "${github_settings}" = "y" ]; then
    github_description="$(ask_optional "    Description" "$(github_state description)")"
  fi

  github_labels="$(ask_yesno "  Apply labels")"
  github_labels_prune="n"
  if [ "${github_labels}" = "y" ]; then
    github_labels_prune="$(ask_yesno "    Delete labels not in the list")"
  fi

  github_security="$(ask_yesno "  Apply security settings")"

  github_immutable_releases="$(ask_yesno "  Make published releases immutable")"

  github_ruleset="$(ask_yesno "  Protect the default branch with a ruleset")"

  if [ "${github_ruleset}" = "y" ] && [ "${github_create}" = "y" ]; then
    github_wait_checks="$(ask_yesno "    Wait for the first CI run and require its checks")"
  elif [ "${github_ruleset}" = "y" ]; then
    github_required_checks="$(ask_yesno "    Require checks from the latest CI run")"
  fi

  github_project="$(ask_yesno "  Create or update a GitHub project" "N")"
  if [ "${github_project}" = "y" ]; then
    while :; do
      github_project_number="$(ask_optional "    Number of an existing project (optional)")"
      [ -n "${github_project_number}" ] || break
      validate_github_project_number "${github_project_number}" && break
    done

    if [ -z "${github_project_number}" ]; then
      github_project_name="$(ask "    Project name" "${github_repo}")"
      [ "${github_project_name}" != "${github_repo}" ] || github_project_name=""
    fi
  fi

  github_apply_defaults
}

##
# Offer to configure the GitHub repository during an interactive install.
#
# The prompts appear only when the prerequisites pass. Without a '.git'
# directory the offer is to create the repository.
#
collect_github_interactive() {
  use_github="n"

  github_prerequisites || return 0

  if [ ! -e .git ] && github_creation_prerequisites; then
    use_github="$(ask_yesno "Create a GitHub repository" "N")"
    [ "${use_github}" = "y" ] || return 0
    github_create="y"
  else
    use_github="$(ask_yesno "Configure GitHub repository settings" "N")"
    [ "${use_github}" = "y" ] || return 0
  fi

  github_default_identity "${project}"
  github_collect_interactive || use_github="n"
}

##
# Resolve the GitHub repository for a non-interactive install with --github.
#
collect_github_noninteractive() {
  [ "${use_github}" = "y" ] || return 0

  if ! github_prerequisites; then
    use_github="n"
    return 0
  fi

  github_default_identity "${project}"
  github_apply_defaults
}

##
# Configure the GitHub repository of an existing project.
#
# Needs neither the template nor the identity options, and leaves the project
# files untouched.
#
github_main() {
  github_prerequisites || exit 1

  resolve_github_identity
  github_default_identity "$(basename "${PWD}")"

  if [ "${interactive}" = "1" ]; then
    github_collect_interactive || exit 1
  else
    github_apply_defaults
  fi

  configure_github || exit 1
}

#-------------------------------------------------------------------------------
# ARGUMENT PARSING
#-------------------------------------------------------------------------------

usage() {
  cat <<'USAGE'
Usage: ./install.sh [OPTIONS]
       ./install.sh update [OPTIONS]
       ./install.sh github [OPTIONS]

Initialise a new project from the Scaffold template. The 'update' command merges
template changes into an existing project, and the 'github' command configures
the GitHub repository of an existing project.

With no options the script runs interactively and prompts for every choice.
Passing any option switches to non-interactive mode: prompts are skipped,
unspecified choices use their defaults, and --namespace, --name, --author and
--license are required unless --github-owner, --github-repo or the 'origin'
remote supply the first 2.

One-liner (interactive - downloads Scaffold, then prompts):
  curl -fsSL https://getscaffold.dev/install.sh | bash

One-liner (non-interactive):
  curl -fsSL https://getscaffold.dev/install.sh | \
    bash -s -- --namespace=AcmeApp --name=acme-app --author="Jane Doe" \
    --license=MIT

When run without the template present (e.g. piped from curl in an empty
directory), the script downloads the Scaffold into the current directory first,
then initialises it. The directory must be empty. Piping with no options prompts
interactively. Set SCAFFOLD_ARCHIVE_URL to bootstrap from a specific archive URL.

Identity and license (required in non-interactive mode):
  --namespace=VALUE              Project namespace in PascalCase (e.g. AcmeApp).
                                 Defaults to the GitHub owner when one is given.
  --name=VALUE                   Project name in kebab-case (e.g. acme-app).
                                 Defaults to the GitHub repository when one is
                                 given.
  --author=VALUE                 Author name (e.g. "Jane Doe").
  --license=VALUE                License of the project: GPL-3.0-or-later, MIT,
                                 Apache-2.0, BSD-3-Clause or proprietary.

Features (enabled by default unless noted; use --no-<name> to disable):
  --php, --no-php                PHP support.
  --php-namespace=VALUE          Full PHP namespace (e.g. 'Acme\HttpClient').
                                 Defaults to the namespace followed by the name
                                 in PascalCase, or to the namespace alone when
                                 both match.
  --php-command                  Use the Symfony CLI command app (default).
  --no-php-command               Do not use the Symfony CLI command app.
  --php-script                   Use a single-file script instead of the app.
  --no-php-script                Do not use a single-file script. Combined with
                                 --no-php-command, scaffolds a class library
                                 with the PHP tooling and no entry point.
  --php-command-name=VALUE       CLI command file name (default: project name).
  --php-script-name=VALUE        Script file name (default: project name).
  --phar, --no-phar              Build a PHAR (default: on).
  --php-mutation, --no-php-mutation
                                 Mutation testing with Infection. Not available
                                 for a single-file script (default: off).
  --nodejs, --no-nodejs          NodeJS support.
  --nodejs-typescript, --no-nodejs-typescript
                                 Write the NodeJS script in TypeScript and
                                 ship it as compiled JavaScript (default: off).
  --nodejs-library, --no-nodejs-library
                                 Treat the NodeJS project as a library that
                                 commits no package-lock.json (default: off).
  --shell, --no-shell            Shell script support.
  --shell-command-name=VALUE     Shell script name (default: project name).
  --docker, --no-docker          Docker support (default: off).
  --docker-image-name=VALUE      Docker image name (default: namespace/project;
                                 on GHCR, the GitHub owner replaces the
                                 namespace when it is known).
  --docker-registry=VALUE        Registry the image is published to: ghcr
                                 (GitHub Container Registry) or dockerhub
                                 (default: ghcr).
  --release-drafter, --no-release-drafter   GitHub Release Drafter.
  --pr-autoassign, --no-pr-autoassign       GitHub PR author auto-assign.
  --funding, --no-funding        GitHub funding configuration.
  --pr-template, --no-pr-template            GitHub pull request template.
  --renovate, --no-renovate      Renovate configuration.
  --docs, --no-docs              Documentation site.
  --test-actions, --no-test-actions  GitHub Actions linting (default: off).
  --audit, --no-audit            Security audit with OpenSSF Scorecard, CodeQL
                                 and Semgrep (default: on).
  --schedule, --no-schedule      Daily scheduled build (default: on).
  --windows, --no-windows        Run the test workflows on Windows too
                                 (default: off).
  --ai, --no-ai                  AI agents configuration (default: on).
  --keep, --no-keep              Keep this install script (default: removed).

Saved answers:
  --answers=FILE                 Read the answers from the .scaffold.json that
                                 an earlier install wrote. Other options
                                 override the file. An option the file has no
                                 answer for is required.

Update a project:
  update                         Command: merge the changes between the project's
                                 Scaffold version and a newer one into the
                                 project. Run it on a new branch with a clean
                                 working tree. It never commits, and it leaves
                                 the project's own code alone. A clash with a
                                 local edit gets git conflict markers, and the
                                 command then exits with code 2.
  --ref=VALUE                    Version to update to (default: the release of
                                 this install script, or the latest release for
                                 'dev').
  --from=VALUE                   Version the project is on. Required when the
                                 project has no .scaffold.json: the answers are
                                 then read from the project's files, and any
                                 option above overrides them.
  --dry-run                      List the changes without making them.

GitHub repository (needs GitHub CLI and SCAFFOLD_GITHUB_TOKEN):
  github                         Command: configure the GitHub repository of an
                                 existing project without touching its files.
                                 Every section but the project is on unless
                                 turned off.
  --github, --no-github          Configure the GitHub repository after init
                                 (default: off).
  --github-owner=VALUE           GitHub user or organisation (default: the
                                 'origin' remote, then the token's login).
  --github-repo=VALUE            GitHub repository (default: the 'origin'
                                 remote, then the project name, or the current
                                 directory name for the 'github' command).
  --github-settings, --no-github-settings
                                 General settings (default: on).
  --github-description=VALUE     Repository description (default: unchanged).
  --github-merge=VALUE           Allowed merge methods, comma-separated: merge,
                                 squash, rebase (default: squash,rebase).
  --github-labels, --no-github-labels
                                 Labels (default: on).
  --github-labels-prune, --no-github-labels-prune
                                 Delete labels not in the list (default: on).
  --github-security, --no-github-security
                                 Security settings: secret scanning, push
                                 protection, Dependabot alerts, private
                                 vulnerability reporting, a read-only workflow
                                 token, a tag ruleset that limits tags to the
                                 maintain and admin roles, a release
                                 environment that only version tags can
                                 deploy to and a reviewer approves, and a
                                 canary environment that only main can
                                 deploy to when test-docker.yml uses it
                                 (default: on).
                                 The token needs Administration: write.
  --github-release-reviewers=VALUE
                                 Required reviewers of the release
                                 environment, as comma-separated GitHub logins
                                 (default: the token's user when the
                                 environment has no reviewers, and none on a
                                 private repository).
  --github-immutable-releases, --no-github-immutable-releases
                                 Make published releases immutable
                                 (default: on). Skipped when release-php.yml
                                 attaches assets after publishing and no
                                 release-nodejs.yml or release-shell.yml
                                 publishes the release.
  --github-ruleset, --no-github-ruleset
                                 Default branch ruleset (default: on).
  --github-required-checks, --no-github-required-checks
                                 Require the pull-request checks of the latest
                                 CI run on the default branch (default: on).
  --github-project, --no-github-project
                                 Create a GitHub project linked to the
                                 repository, or add the missing Status,
                                 Priority and Size options to the linked one
                                 (default: off). The token needs the project
                                 scope, or Projects: write on the organization.
  --github-project-name=VALUE    Name of the project (default: the repository
                                 name). Implies --github-project.
  --github-project-number=VALUE  Number of an existing project to link and
                                 update. Implies --github-project.
  --github-create, --no-github-create
                                 Create the repository when it does not exist:
                                 initialise git, commit, create and push
                                 (default: off). Implies --github.
  --github-visibility=VALUE      Visibility of a created repository: public or
                                 private (default: public).
  --github-push, --no-github-push
                                 Push a created repository (default: on).
  --github-wait-checks, --no-github-wait-checks
                                 After creating, wait for the first CI run and
                                 require its checks (default: on).
  --github-wait-timeout=SECONDS  How long to wait for CI (default: 1800).
  --dry-run                      Print the GitHub changes without making them.

Environment:
  SCAFFOLD_GITHUB_TOKEN          GitHub token for every GitHub call. The
                                 account 'gh' is logged in with and any
                                 GITHUB_TOKEN are never used.

Other:
  --ref=VALUE                    Bootstrap from a tag, branch or commit when the
                                 template is absent (default: the release of
                                 this install script, or 'main' for 'dev').
                                 Needs Scaffold 1.5.0 or later.
  --yes, -y                      Run non-interactively using defaults.
  --help, -h                     Show this help and exit.
  --version                      Print the version ("dev" unless released).
USAGE
}

##
# Parse command-line options.
#
# Any recognised option disables interactive mode. Unknown options and the
# --help flag terminate the script.
#
parse_args() {
  if [ "$#" -gt 0 ]; then
    interactive=0
  fi

  while [ "$#" -gt 0 ]; do
    case "${1}" in
      --namespace=*) namespace="${1#*=}" ;;
      --name=*) project="${1#*=}" ;;
      --author=*) author="${1#*=}" ;;
      --license=*)
        if ! license="$(match_choice "${1#*=}" "${LICENSES}")"; then
          echo "Error: Invalid value for --license: ${1#*=}. Allowed values: ${LICENSES// /, }." >&2
          echo "Run with --help for usage." >&2
          exit 1
        fi
        ;;
      --php-namespace=*) php_namespace="${1#*=}" ;;

      --php) use_php="y" ;;
      --no-php) use_php="n" ;;
      --php-command) use_php_command="y" ;;
      --no-php-command) use_php_command="n" ;;
      --php-script) use_php_script="y" ;;
      --no-php-script) use_php_script="n" ;;
      --php-command-name=*)
        php_command_name="${1#*=}"
        use_php_command="y"
        ;;
      --php-script-name=*)
        php_script_name="${1#*=}"
        use_php_script="y"
        ;;
      --phar) use_php_command_build="y" ;;
      --no-phar) use_php_command_build="n" ;;
      --php-mutation) use_php_mutation="y" ;;
      --no-php-mutation) use_php_mutation="n" ;;

      --nodejs) use_nodejs="y" ;;
      --no-nodejs) use_nodejs="n" ;;
      --nodejs-typescript) use_nodejs_typescript="y" ;;
      --no-nodejs-typescript) use_nodejs_typescript="n" ;;
      --nodejs-library) use_nodejs_library="y" ;;
      --no-nodejs-library) use_nodejs_library="n" ;;

      --shell) use_shell="y" ;;
      --no-shell) use_shell="n" ;;
      --shell-command-name=*)
        shell_command_name="${1#*=}"
        use_shell="y"
        ;;

      --docker) use_docker="y" ;;
      --no-docker) use_docker="n" ;;
      --docker-image-name=*)
        docker_image_name="${1#*=}"
        use_docker="y"
        ;;
      --docker-registry=*)
        docker_registry="${1#*=}"
        case "${docker_registry}" in
          ghcr | dockerhub) ;;
          *)
            echo "Error: Invalid value for --docker-registry: ${docker_registry}. Allowed values: ghcr, dockerhub." >&2
            echo "Run with --help for usage." >&2
            exit 1
            ;;
        esac
        use_docker="y"
        ;;

      --release-drafter) use_release_drafter="y" ;;
      --no-release-drafter) use_release_drafter="n" ;;
      --pr-autoassign) use_pr_autoassign="y" ;;
      --no-pr-autoassign) use_pr_autoassign="n" ;;
      --funding) use_funding="y" ;;
      --no-funding) use_funding="n" ;;
      --pr-template) use_pr_template="y" ;;
      --no-pr-template) use_pr_template="n" ;;
      --renovate) use_renovate="y" ;;
      --no-renovate) use_renovate="n" ;;
      --docs) use_docs="y" ;;
      --no-docs) use_docs="n" ;;
      --test-actions) use_test_actions="y" ;;
      --no-test-actions) use_test_actions="n" ;;
      --audit) use_audit="y" ;;
      --no-audit) use_audit="n" ;;
      --schedule) use_schedule="y" ;;
      --no-schedule) use_schedule="n" ;;
      --windows) use_windows="y" ;;
      --no-windows) use_windows="n" ;;

      --ai) use_ai="y" ;;
      --no-ai) use_ai="n" ;;

      --keep) remove_self="n" ;;
      --no-keep) remove_self="y" ;;

      --answers=*)
        answers_path="${1#*=}"
        if [ ! -f "${answers_path}" ] || [ ! -r "${answers_path}" ]; then
          echo "Error: Cannot read the answers file: ${answers_path}" >&2
          exit 1
        fi
        ;;

      --github) use_github="y" ;;
      --no-github) use_github="n" ;;
      --github-owner=*) github_owner="${1#*=}" ;;
      --github-repo=*) github_repo="${1#*=}" ;;
      --github-settings) github_settings="y" ;;
      --no-github-settings) github_settings="n" ;;
      --github-description=*) github_description="${1#*=}" ;;
      --github-merge=*)
        github_merge="${1#*=}"
        github_merge="${github_merge//[[:space:]]/}"
        if ! validate_github_merge "${github_merge}"; then
          echo "Run with --help for usage." >&2
          exit 1
        fi
        ;;
      --github-labels) github_labels="y" ;;
      --no-github-labels) github_labels="n" ;;
      --github-labels-prune) github_labels_prune="y" ;;
      --no-github-labels-prune) github_labels_prune="n" ;;
      --github-security) github_security="y" ;;
      --no-github-security) github_security="n" ;;
      --github-release-reviewers=*)
        github_release_reviewers="${1#*=}"
        github_release_reviewers="${github_release_reviewers//[[:space:]]/}"
        if [[ ! ${github_release_reviewers} =~ ^[A-Za-z0-9-]+(,[A-Za-z0-9-]+)*$ ]]; then
          echo "Error: Invalid value for --github-release-reviewers: ${github_release_reviewers}. Pass comma-separated GitHub logins." >&2
          echo "Run with --help for usage." >&2
          exit 1
        fi
        ;;
      --github-immutable-releases) github_immutable_releases="y" ;;
      --no-github-immutable-releases) github_immutable_releases="n" ;;
      --github-ruleset) github_ruleset="y" ;;
      --no-github-ruleset) github_ruleset="n" ;;
      --github-required-checks) github_required_checks="y" ;;
      --no-github-required-checks) github_required_checks="n" ;;
      --github-project) github_project="y" ;;
      --no-github-project) github_project="n" ;;
      --github-project-name=*)
        github_project_name="${1#*=}"
        github_project="y"
        ;;
      --github-project-number=*)
        github_project_number="${1#*=}"
        if ! validate_github_project_number "${github_project_number}"; then
          echo "Run with --help for usage." >&2
          exit 1
        fi
        github_project="y"
        ;;
      --github-create)
        github_create="y"
        use_github="y"
        ;;
      --no-github-create) github_create="n" ;;
      --github-visibility=*)
        github_visibility="${1#*=}"
        case "${github_visibility}" in
          public | private) ;;
          *)
            echo "Error: Invalid value for --github-visibility: ${github_visibility}. Allowed values: public, private." >&2
            echo "Run with --help for usage." >&2
            exit 1
            ;;
        esac
        ;;
      --github-push) github_push="y" ;;
      --no-github-push) github_push="n" ;;
      --github-wait-checks) github_wait_checks="y" ;;
      --no-github-wait-checks) github_wait_checks="n" ;;
      --github-wait-timeout=*)
        github_wait_timeout="${1#*=}"
        if [[ ! ${github_wait_timeout} =~ ^[0-9]+$ ]]; then
          echo "Error: Invalid value for --github-wait-timeout: ${github_wait_timeout}. Pass a number of seconds." >&2
          echo "Run with --help for usage." >&2
          exit 1
        fi
        # A leading zero would otherwise make the arithmetic read it as octal.
        github_wait_timeout=$((10#${github_wait_timeout}))
        ;;
      --dry-run) dry_run=1 ;;

      --ref=*) archive_ref="${1#*=}" ;;
      --from=*) archive_from="${1#*=}" ;;

      --yes | -y) interactive=0 ;;
      --help | -h)
        usage
        exit 0
        ;;
      --version)
        echo "${SCAFFOLD_VERSION}"
        exit 0
        ;;
      *)
        echo "Error: Unknown option: ${1}" >&2
        echo "Run with --help for usage." >&2
        exit 1
        ;;
    esac
    shift
  done

  validate_php_mode || exit 1
  validate_github_project || exit 1
}

#-------------------------------------------------------------------------------
# INPUT COLLECTION
#-------------------------------------------------------------------------------

require_identity() {
  local missing=()
  [ -z "${namespace}" ] && missing+=("--namespace")
  [ -z "${project}" ] && missing+=("--name")
  [ -z "${author}" ] && missing+=("--author")
  [ -z "${license}" ] && missing+=("--license")

  if [ "${#missing[@]}" -gt 0 ]; then
    echo "Error: Missing required option(s) in non-interactive mode: ${missing[*]}" >&2
    echo "Run with --help for usage." >&2
    exit 1
  fi
}

##
# Coerce raw identity input into canonical values and validate them.
#
normalize_inputs() {
  project="$(convert_string "${project}" "package_name")"
  namespace="$(convert_string "${namespace}" "namespace")"
  project_pascalcase="$(to_pascalcase "${project}")"

  validate_identity_value validate_namespace "${namespace}" "Namespace" "${namespace_source}" "--namespace"
  validate_identity_value validate_project_name "${project}" "Name" "${project_source}" "--name"
  validate_author "${author}" || exit 1
}

##
# Resolve and validate the PHP namespace of a project that uses PHP.
#
resolve_php_namespace() {
  [ "${use_php}" = "y" ] || return 0

  # 'composer.json' writes a namespace with a trailing separator.
  php_namespace="${php_namespace%\\}"
  : "${php_namespace:=$(php_namespace_default "${namespace}" "${project_pascalcase}")}"
  validate_php_namespace "${php_namespace}" || exit 1
}

##
# Fill any choice not set on the command line with its default value.
#
# Mirrors the defaults offered by the interactive prompts so that a
# non-interactive run with no feature options yields the same result.
#
apply_noninteractive_defaults() {
  : "${use_php:=y}"
  : "${use_nodejs:=y}"
  : "${use_shell:=y}"
  : "${use_docker:=n}"
  : "${use_release_drafter:=y}"
  : "${use_pr_autoassign:=y}"
  : "${use_funding:=y}"
  : "${use_pr_template:=y}"
  : "${use_renovate:=y}"
  : "${use_docs:=y}"
  : "${use_test_actions:=n}"
  : "${use_audit:=y}"
  : "${use_schedule:=y}"
  : "${use_windows:=n}"
  : "${use_ai:=y}"
  : "${remove_self:=y}"
  : "${use_github:=n}"

  if [ "${use_php}" = "y" ]; then
    if [ "${use_php_script}" = "y" ]; then
      : "${use_php_command:=n}"
    else
      : "${use_php_command:=y}"
    fi

    if [ "${use_php_command}" = "y" ]; then
      : "${php_command_name:=${project}}"
      : "${use_php_command_build:=y}"
      use_php_script="n"
      php_script_name="<unset>"
    else
      # Declining the command app offers the script next, as the prompts do;
      # declining both leaves a class library with no entry point.
      : "${use_php_script:=y}"
      use_php_command_build="n"
      php_command_name="<unset>"

      if [ "${use_php_script}" = "y" ]; then
        : "${php_script_name:=${project}}"
      else
        php_script_name="<unset>"
      fi
    fi

    # Infection mutates only '.php' files, and the script has no extension.
    [ "${use_php_script}" != "y" ] || use_php_mutation="n"
    : "${use_php_mutation:=n}"
  else
    use_php_command="n"
    use_php_command_build="n"
    use_php_mutation="n"
    use_php_script="n"
    php_command_name="<unset>"
    php_script_name="<unset>"
  fi

  if [ "${use_nodejs}" = "y" ]; then
    : "${use_nodejs_typescript:=n}"
    : "${use_nodejs_library:=n}"
  else
    use_nodejs_typescript="n"
    use_nodejs_library="n"
  fi

  [ "${use_shell}" = "y" ] && : "${shell_command_name:=${project}}"
  [ "${use_docker}" = "y" ] && : "${docker_registry:=ghcr}"

  return 0
}

print_summary() {
  echo
  echo "            Summary"
  echo "---------------------------------"
  echo "Namespace                        : ${namespace}"
  echo "Project                          : ${project}"
  echo "Author                           : ${author}"
  echo "License                          : ${license}"
  echo "Use PHP                          : ${use_php}"
  [ "${use_php}" = "y" ] && echo "  PHP namespace                  : ${php_namespace}"
  echo "  Use CLI command app            : ${use_php_command}"
  echo "    CLI command name             : ${php_command_name}"
  echo "    Build PHAR                   : ${use_php_command_build}"
  echo "  Use simple script              : ${use_php_script}"
  [ "${use_php_script}" = "y" ] && echo "    Simple script name           : ${php_script_name}"
  echo "  Use mutation testing           : ${use_php_mutation}"
  echo "Use NodeJS                       : ${use_nodejs}"
  echo "  Use TypeScript                 : ${use_nodejs_typescript}"
  echo "  Is it a library                : ${use_nodejs_library}"
  echo "Use Shell                        : ${use_shell}"
  echo "Use Docker                       : ${use_docker}"
  [ "${use_docker}" = "y" ] && echo "  Docker registry                : ${docker_registry}"
  [ "${use_docker}" = "y" ] && echo "  Docker image name              : ${docker_image_name}"
  echo "Use GitHub release drafter       : ${use_release_drafter}"
  echo "Use GitHub PR author auto-assign : ${use_pr_autoassign}"
  echo "Use GitHub funding               : ${use_funding}"
  echo "Use GitHub PR template           : ${use_pr_template}"
  echo "Use Renovate                     : ${use_renovate}"
  echo "Use Docs                         : ${use_docs}"
  echo "Use GitHub Actions linting       : ${use_test_actions}"
  echo "Use security audit               : ${use_audit}"
  echo "Use scheduled builds             : ${use_schedule}"
  echo "Use Windows in CI                : ${use_windows}"
  echo "Use AI agents                    : ${use_ai}"
  echo "Remove this script               : ${remove_self}"
  echo "Configure GitHub repository      : ${use_github}"
  if [ "${use_github}" = "y" ]; then
    echo "  Repository                     : ${github_owner}/${github_repo}"
    if [ "${github_create}" = "y" ]; then
      echo "  Create repository              : y"
      echo "    Visibility                   : ${github_visibility}"
      echo "    Push                         : ${github_push}"
    fi
    echo "  General settings               : ${github_settings}"
    echo "  Labels                         : ${github_labels}"
    echo "    Delete labels not in list    : ${github_labels_prune}"
    echo "  Security settings              : ${github_security}"
    echo "  Immutable releases             : ${github_immutable_releases}"
    echo "  GitHub project                 : ${github_project}"
    if [ "${github_project}" = "y" ] && [ -n "${github_project_number}" ]; then
      echo "    Project number               : ${github_project_number}"
    elif [ "${github_project}" = "y" ]; then
      echo "    Project name                 : ${github_project_name:-${github_repo}}"
    fi
    echo "  Default branch ruleset         : ${github_ruleset}"
    if [ "${github_ruleset}" = "y" ] && [ "${github_create}" = "y" ]; then
      echo "    Wait for CI, require checks  : ${github_wait_checks}"
    elif [ "${github_ruleset}" = "y" ]; then
      echo "    Require latest CI checks     : ${github_required_checks}"
    fi
  fi
  echo "---------------------------------"
  echo
}

##
# Print the non-interactive command that reproduces the interactive answers.
#
# Choices equal to their non-interactive default and values that would be
# derived again are left out. SCAFFOLD_GITHUB_TOKEN is never included.
#
print_reproduce_command() {
  local args=()

  [ -n "${namespace_source}" ] || args+=("--namespace=${namespace}")
  [ -n "${project_source}" ] || args+=("--name=${project}")
  args+=("--author=${author}")
  args+=("--license=${license}")

  if [ "${use_php}" != "y" ]; then
    args+=("--no-php")
  elif [ "${use_php_command}" = "y" ]; then
    [ "${php_command_name}" = "${project}" ] || args+=("--php-command-name=${php_command_name}")
    [ "${use_php_command_build}" = "y" ] || args+=("--no-phar")
  else
    args+=("--no-php-command")

    if [ "${use_php_script}" != "y" ]; then
      args+=("--no-php-script")
    elif [ "${php_script_name}" != "${project}" ]; then
      args+=("--php-script-name=${php_script_name}")
    fi
  fi

  [ "${use_php_mutation}" != "y" ] || args+=("--php-mutation")

  if [ "${use_nodejs}" != "y" ]; then
    args+=("--no-nodejs")
  else
    [ "${use_nodejs_typescript}" != "y" ] || args+=("--nodejs-typescript")
    [ "${use_nodejs_library}" != "y" ] || args+=("--nodejs-library")
  fi

  if [ "${use_shell}" != "y" ]; then
    args+=("--no-shell")
  elif [ "${shell_command_name}" != "${project}" ]; then
    args+=("--shell-command-name=${shell_command_name}")
  fi

  if [ "${use_docker}" = "y" ]; then
    local image_default
    image_default="$(docker_image_name_default)"

    # Without '--github', only an owner read from 'origin' comes back on replay.
    if [ "${use_github}" != "y" ] && [ "${github_owner_source}" != "the 'origin' remote" ]; then
      image_default="$(github_owner="" docker_image_name_default)"
    fi

    if [ "${docker_image_name}" != "${image_default}" ]; then
      args+=("--docker-image-name=${docker_image_name}")
    elif [ "${docker_registry}" = "ghcr" ]; then
      args+=("--docker")
    fi

    [ "${docker_registry}" = "ghcr" ] || args+=("--docker-registry=${docker_registry}")
  fi

  [ "${use_release_drafter}" = "y" ] || args+=("--no-release-drafter")
  [ "${use_pr_autoassign}" = "y" ] || args+=("--no-pr-autoassign")
  [ "${use_funding}" = "y" ] || args+=("--no-funding")
  [ "${use_pr_template}" = "y" ] || args+=("--no-pr-template")
  [ "${use_renovate}" = "y" ] || args+=("--no-renovate")
  [ "${use_docs}" = "y" ] || args+=("--no-docs")
  [ "${use_test_actions}" != "y" ] || args+=("--test-actions")
  [ "${use_audit}" = "y" ] || args+=("--no-audit")
  [ "${use_schedule}" = "y" ] || args+=("--no-schedule")
  [ "${use_windows}" != "y" ] || args+=("--windows")
  [ "${use_ai}" = "y" ] || args+=("--no-ai")

  [ "${remove_self}" != "n" ] || args+=("--keep")

  if [ "${use_github}" = "y" ]; then
    args+=("--github")
    [ "${github_create}" != "y" ] || args+=("--github-create")
    [ "${github_create}" != "y" ] || [ "${github_visibility}" = "public" ] || args+=("--github-visibility=${github_visibility}")
    [ "${github_owner}" = "${github_owner_default}" ] || args+=("--github-owner=${github_owner}")
    [ "${github_repo}" = "${github_repo_default}" ] || args+=("--github-repo=${github_repo}")
    [ "${github_settings}" = "y" ] || args+=("--no-github-settings")
    [ -z "${github_description}" ] || [ "${github_description}" = "$(github_state description)" ] || args+=("--github-description=${github_description}")
    [ "${github_labels}" = "y" ] || args+=("--no-github-labels")
    [ "${github_labels_prune}" = "y" ] || [ "${github_labels}" != "y" ] || args+=("--no-github-labels-prune")
    [ "${github_security}" = "y" ] || args+=("--no-github-security")
    [ "${github_immutable_releases}" = "y" ] || args+=("--no-github-immutable-releases")
    if [ -n "${github_project_number}" ]; then
      args+=("--github-project-number=${github_project_number}")
    elif [ -n "${github_project_name}" ]; then
      args+=("--github-project-name=${github_project_name}")
    elif [ "${github_project}" = "y" ]; then
      args+=("--github-project")
    fi
    [ "${github_ruleset}" = "y" ] || args+=("--no-github-ruleset")
    [ "${github_ruleset}" != "y" ] || [ "${github_create}" != "y" ] || [ "${github_wait_checks}" = "y" ] || args+=("--no-github-wait-checks")
    [ "${github_ruleset}" != "y" ] || [ "${github_create}" = "y" ] || [ "${github_required_checks}" = "y" ] || args+=("--no-github-required-checks")
  fi

  local command="./install.sh"
  local arg

  for arg in "${args[@]}"; do
    if [[ ${arg} == *=* ]]; then
      command="${command} ${arg%%=*}=$(printf '%q' "${arg#*=}")"
    else
      command="${command} ${arg}"
    fi
  done

  echo "To repeat this setup without prompts, run:"
  echo "  ${command}"
  echo
}

collect_interactive() {
  echo "Please follow the prompts to adjust your project configuration"
  echo

  resolve_github_identity

  if [ -z "${namespace}" ]; then
    namespace="$(ask "Namespace (PascalCase)" "${namespace_default}")"
    [ -z "${namespace_default}" ] || [ "${namespace}" != "${namespace_default}" ] || namespace_source="${github_owner_source}"
  fi

  if [ -z "${project}" ]; then
    project="$(ask "Project" "${project_default}")"
    [ -z "${project_default}" ] || [ "${project}" != "${project_default}" ] || project_source="${github_repo_source}"
  fi

  [ -z "${author}" ] && author="$(ask "Author")"

  normalize_inputs

  license="$(ask_choice "License" "GPL-3.0-or-later" "${LICENSES}")"

  use_php="$(ask_yesno "Use PHP")"
  resolve_php_namespace

  use_php_command="n"
  use_php_command_build="n"
  use_php_script="n"
  use_php_mutation="n"
  php_command_name="<unset>"
  if [ "${use_php}" = "y" ]; then
    use_php_command="$(ask_yesno "  Use CLI command app")"
    if [ "${use_php_command}" = "y" ]; then
      php_command_name=$(ask "    CLI command name" "${project}")
      use_php_command_build="$(ask_yesno "    Build PHAR")"
      use_php_script="n"
      php_script_name="<unset>"
    else
      use_php_script="$(ask_yesno "  Use simple script")"
      php_command_name="<unset>"
      php_script_name="<unset>"
      use_php_command_build="n"

      if [ "${use_php_script}" = "y" ]; then
        php_script_name=$(ask "    CLI script name" "${project}")
      fi
    fi

    [ "${use_php_script}" = "y" ] || use_php_mutation="$(ask_yesno "  Use mutation testing" "N")"
  fi

  use_nodejs="$(ask_yesno "Use NodeJS")"
  use_nodejs_typescript="n"
  use_nodejs_library="n"
  if [ "${use_nodejs}" = "y" ]; then
    use_nodejs_typescript="$(ask_yesno "  Use TypeScript" "N")"
    use_nodejs_library="$(ask_yesno "  Is it a library" "N")"
  fi

  use_shell="$(ask_yesno "Use Shell")"
  if [ "${use_shell}" = "y" ]; then
    shell_command_name=$(ask "  Shell command name" "${project}")
  fi

  use_docker="$(ask_yesno "Use Docker" "N")"
  if [ "${use_docker}" = "y" ]; then
    docker_registry="$(ask_choice "  Docker registry" "ghcr" "ghcr dockerhub")"

    local docker_image_default
    docker_image_default="$(docker_image_name_default)"
    docker_image_name=$(ask "  Docker image name" "${docker_image_default}")
    # An accepted default is recomputed once the GitHub answers set the owner.
    [ "${docker_image_name}" != "${docker_image_default}" ] || docker_image_name=""
  fi

  use_release_drafter="$(ask_yesno "Use GitHub release drafter")"
  use_pr_autoassign="$(ask_yesno "Use GitHub PR author auto-assign")"
  use_funding="$(ask_yesno "Use GitHub funding")"
  use_pr_template="$(ask_yesno "Use GitHub PR template")"
  use_renovate="$(ask_yesno "Use Renovate")"
  use_docs="$(ask_yesno "Use docs")"
  use_test_actions="$(ask_yesno "Use GitHub Actions linting" "N")"
  use_audit="$(ask_yesno "Use security audit")"
  use_schedule="$(ask_yesno "Use scheduled builds")"
  use_windows="$(ask_yesno "Use Windows in CI" "N")"

  use_ai="$(ask_yesno "Use AI agents")"

  remove_self="$(ask_yesno "Remove this script")"

  collect_github_interactive

  apply_docker_image_default

  validate_custom_names || exit 1

  print_summary

  print_reproduce_command

  local should_proceed
  should_proceed="$(ask_yesno "Proceed with project init")"

  if [ "${should_proceed}" != "y" ]; then
    echo
    echo "Aborting."
    exit 1
  fi
}

collect_noninteractive() {
  resolve_github_identity

  apply_identity_defaults

  require_identity

  normalize_inputs

  apply_noninteractive_defaults

  resolve_php_namespace

  collect_github_noninteractive

  apply_docker_image_default

  validate_custom_names || exit 1

  print_summary
}

#-------------------------------------------------------------------------------
# TEMPLATE BOOTSTRAP
#-------------------------------------------------------------------------------

##
# Check whether the Scaffold template is present in the current directory.
#
# The '.scaffold' directory ships with the template and is removed once init
# completes, so its presence means "the template is here, initialise in place".
#
template_present() {
  [ -d ".scaffold" ]
}

##
# Check whether the current directory is empty, including dotfiles.
#
dir_is_empty() {
  [ -z "$(ls -A)" ]
}

is_release_version() {
  [[ ${1} =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]
}

##
# Print the URL of the template archive of a tag, branch or commit.
#
# A bare name can match a branch as well as a tag, so a version-shaped ref
# names the tag explicitly.
#
# @param $1 string Ref
#
archive_url_for_ref() {
  local ref="${1}"
  ! is_release_version "${ref}" || ref="refs/tags/${ref}"

  echo "https://github.com/AlexSkrypnyk/scaffold/archive/${ref}.tar.gz"
}

##
# Resolve the URL of the template archive to download.
#
# Precedence: an explicit SCAFFOLD_ARCHIVE_URL wins (an exact archive URL);
# then --ref pins to a tag, branch, or commit; then a release installer uses
# the archive of its stamped commit, so it installs the release it came from.
# An installer with a version and no commit uses the archive of the tag.
# The development installer uses the default branch.
#
# @return string Archive URL.
#
resolve_archive_url() {
  if [ -n "${SCAFFOLD_ARCHIVE_URL:-}" ]; then
    echo "${SCAFFOLD_ARCHIVE_URL}"
    return 0
  fi

  if [ -n "${archive_ref}" ]; then
    archive_url_for_ref "${archive_ref}"
    return 0
  fi

  if [ -n "${SCAFFOLD_COMMIT}" ]; then
    archive_url_for_ref "${SCAFFOLD_COMMIT}"
    return 0
  fi

  if [ "${SCAFFOLD_VERSION}" != "dev" ]; then
    archive_url_for_ref "${SCAFFOLD_VERSION}"
    return 0
  fi

  echo "https://github.com/AlexSkrypnyk/scaffold/archive/refs/heads/main.tar.gz"
}

##
# Download, extract, validate, and promote the template into the current dir.
#
# The archive is staged in a sub-directory and only promoted once it is
# confirmed to contain '.scaffold' and 'install.sh'. A failed download, a
# partial extraction, or an archive that is not a Scaffold leaves the current
# directory clean instead of tripping the empty-directory guard on the next
# attempt.
#
# @param $1 string Archive URL to download.
# @param $2 string Other name of the installer to accept and rename to
#                  'install.sh' (optional). Versions before 1.5.0 ship
#                  'init.sh'.
# @return int 0 when the template was promoted, non-zero on any failure.
#
fetch_and_stage_template() {
  local url="${1}"
  local alias="${2:-}"
  local staging=".scaffold-bootstrap"

  rm -Rf "${staging}"
  mkdir -p "${staging}"

  if ! curl -fsSL "${url}" -o "${staging}/scaffold.tar.gz"; then
    echo "Error: failed to download the template archive from ${url}." >&2
    rm -Rf "${staging}"
    return 1
  fi

  if ! tar -xzf "${staging}/scaffold.tar.gz" -C "${staging}" --strip-components=1; then
    echo "Error: failed to extract the template archive." >&2
    rm -Rf "${staging}"
    return 1
  fi

  rm -f "${staging}/scaffold.tar.gz"

  if [ ! -d "${staging}/.scaffold" ]; then
    echo "Error: the downloaded archive is not a Scaffold template." >&2
    rm -Rf "${staging}"
    return 1
  fi

  if [ -n "${alias}" ] && [ ! -f "${staging}/install.sh" ] && [ -f "${staging}/${alias}" ]; then
    mv "${staging}/${alias}" "${staging}/install.sh"
  fi

  if [ ! -f "${staging}/install.sh" ]; then
    echo "Error: the downloaded archive has no 'install.sh'. Use Scaffold 1.5.0 or later." >&2
    rm -Rf "${staging}"
    return 1
  fi

  # Promote the validated staged contents (including dotfiles) into the current
  # directory, then remove the now-empty staging directory.
  local entry
  for entry in "${staging}"/* "${staging}"/.[!.]*; do
    [ -e "${entry}" ] || continue
    mv "${entry}" .
  done
  rm -Rf "${staging}"
}

##
# Download the template into the current directory, then re-run in place.
#
# Requires an empty directory so nothing is clobbered. After the download, the
# extracted script is re-executed with stdin reconnected to the terminal, so
# interactive prompts work when this instance was read from a pipe. Does not
# return.
#
bootstrap_template() {
  if ! has_command tar; then
    echo "Error: 'tar' is required to bootstrap the template." >&2
    exit 1
  fi

  if ! dir_is_empty; then
    echo "Error: current directory is not empty. Bootstrapping requires an empty directory." >&2
    exit 1
  fi

  local url
  url="$(resolve_archive_url)"

  echo "Downloading Scaffold from ${url}"

  if ! fetch_and_stage_template "${url}"; then
    exit 1
  fi

  stamp_template_source

  # A piped stdin is already at EOF, so interactive mode reads from the terminal
  # when it can be opened. Other modes keep the inherited stdin, so
  # non-interactive and CI runs, where /dev/tty exists but cannot be opened, are
  # unaffected.
  if [ "${interactive}" = "1" ] && : 2>/dev/null </dev/tty; then
    # The tests have no terminal.
    # LCOV_EXCL_START
    exec bash ./install.sh "$@" </dev/tty
    # LCOV_EXCL_STOP
  fi

  exec bash ./install.sh "$@"
}

#-------------------------------------------------------------------------------
# PROJECT UPDATE
#-------------------------------------------------------------------------------

##
# Check whether a release version is lower than another.
#
# A pre-release suffix is ignored, so '2.0.0-rc.1' equals '2.0.0'.
#
# @param $1 string Version
# @param $2 string Version to compare with
#
version_lt() {
  local left right i

  IFS=. read -r -a left <<<"${1%%-*}"
  IFS=. read -r -a right <<<"${2%%-*}"

  for i in 0 1 2; do
    [ "${left[i]}" -eq "${right[i]}" ] || break
  done

  [ "${left[i]}" -lt "${right[i]}" ]
}

##
# Check that the current directory holds a project that can be updated.
#
# A dry run changes nothing, so it needs neither a clean working tree nor a
# feature branch.
#
update_check_project() {
  local cmd

  for cmd in git tar; do
    has_command "${cmd}" || {
      echo "Error: '${cmd}' is required to update a project." >&2
      return 1
    }
  done

  if template_present; then
    echo "Error: this directory holds the Scaffold template. Run ./install.sh to create a project first." >&2
    return 1
  fi

  if [ ! -e .git ] || ! git rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
    echo "Error: run the update in the root directory of the project's git repository." >&2
    return 1
  fi

  [ "${dry_run}" != "1" ] || return 0

  if [ -n "$(git status --porcelain)" ]; then
    echo "Error: the working tree has uncommitted changes. Commit or stash them first." >&2
    return 1
  fi

  local branch default
  branch="$(git symbolic-ref --quiet --short HEAD || true)"
  default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD || true)"
  default="${default#origin/}"

  # Without a record of the remote's default branch, both usual names count.
  if [ -z "${branch}" ] || [ "${branch}" = "${default}" ] || { [ -z "${default}" ] && [[ ${branch} =~ ^(main|master)$ ]]; }; then
    echo "Error: the update needs a branch of its own, not '${branch:-a detached HEAD}'. Create one with 'git switch -c feature/update-scaffold'." >&2
    return 1
  fi
}

##
# Resolve the ref of the Scaffold version that the project is on.
#
# GitHub serves the commits of forks under the template's own URL, so a commit
# that a changed answers file names could hold any code. Only a release version
# is taken from the file.
#
# Sets update_from to a version, or to the ref passed as --from.
#
update_resolve_from() {
  local version="" commit=""

  update_from="${archive_from}"
  [ -z "${update_from}" ] || return 0

  if [ ! -f "${answers_path}" ]; then
    echo "Error: ${answers_path} not found. Pass the Scaffold version that the project was created with or last updated to, such as --from=1.10.0." >&2
    return 1
  fi

  version="$(sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*$/\1/p' "${answers_path}" | head -n 1)"

  if is_release_version "${version}"; then
    update_from="${version}"
    return 0
  fi

  commit="$(sed -n 's/^[[:space:]]*"commit"[[:space:]]*:[[:space:]]*"\([0-9a-f]*\)".*$/\1/p' "${answers_path}" | head -n 1)"
  echo "Error: ${answers_path} names no Scaffold release. Pass the version or commit that the project is on as --from." >&2
  [ -z "${commit}" ] || echo "The file names commit ${commit}. Check that it is on the 'main' branch of AlexSkrypnyk/scaffold before you pass it." >&2
  return 1
}

##
# Resolve the Scaffold version to update to.
#
# A release installer updates to its own release. The development installer
# has none, so it takes the latest release.
#
# Sets update_to to a version, or to an empty string when it is not known
# before the download.
#
update_resolve_to() {
  local url

  update_to=""

  if [ -n "${archive_ref}" ]; then
    ! is_release_version "${archive_ref}" || update_to="${archive_ref}"
    return 0
  fi

  [ -z "${SCAFFOLD_ARCHIVE_URL:-}" ] || return 0

  if [ "${SCAFFOLD_VERSION}" != "dev" ]; then
    update_to="${SCAFFOLD_VERSION}"
  else
    url="$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/AlexSkrypnyk/scaffold/releases/latest" || true)"

    if ! is_release_version "${url##*/}"; then
      echo "Error: failed to find the latest Scaffold release. Pass the version as --ref." >&2
      return 1
    fi

    update_to="${url##*/}"
    archive_ref="${update_to}"
  fi

  if is_release_version "${update_from}" && version_lt "${update_to}" "${update_from}"; then
    echo "Error: the project is on Scaffold ${update_from}, which is newer than ${update_to}. To move to an older version, pass it as --ref." >&2
    return 1
  fi
}

##
# Print the first value of a string key in a JSON file with 1 key per line.
#
# @param $1 string File path
# @param $2 string Key
#
json_value() {
  [ -f "${1}" ] || return 0

  sed -n "s/^[[:space:]]*\"${2}\": *\"\(.*\)\",\{0,1\}\$/\1/p" "${1}" | head -n 1
}

##
# Print "y" when a file or directory exists, or "n".
#
exists_yesno() {
  [ -e "${1}" ] && echo "y" || echo "n"
}

##
# Print "y" when a test workflow of the template contains a string, or "n".
#
# @param $1 string String to find
#
workflows_contain() {
  local name

  for name in php nodejs shell docs docker actions; do
    if grep -qsF -- "${1}" ".github/workflows/test-${name}.yml"; then
      echo "y"
      return 0
    fi
  done

  echo "n"
}

##
# Work out the answers of a project that has no answers file.
#
# An answer given as an option wins. A wrong guess is harmless to the merge:
# both versions are generated with it, so it only leaves out changes to files
# that the project does not have.
#
detect_answers() {
  local manifest="composer.json"
  local full vendor package value file

  [ -f "${manifest}" ] || manifest="package.json"
  full="$(json_value "${manifest}" name)"
  full="${full#@}"
  vendor="${full%%/*}"
  package="${full#*/}"

  # The PHP namespace keeps the case that the package name lost.
  value="$(sed -n 's/^ *"\([A-Za-z0-9]*\)\\\\.*": *"src\/\{0,1\}",\{0,1\}$/\1/p' composer.json 2>/dev/null | head -n 1 || true)"
  [ "$(to_lowercase "${value}")" = "$(to_lowercase "${vendor}")" ] || value="$(to_pascalcase "${vendor}")"
  : "${namespace:=${value}}"
  : "${project:=${package}}"

  if [ -z "${author}" ]; then
    [ ! -f "${manifest}" ] || author="$(sed -n '/^ *"authors\{0,1\}": *[[{]/,/}/s/^ *"name": *"\(.*\)",\{0,1\}$/\1/p' "${manifest}" | head -n 1)"
    : "${author:=$(git config user.name || true)}"
  fi

  if [ -z "${license}" ]; then
    value="$(json_value "${manifest}" license)"
    [ "${value}" != "UNLICENSED" ] || value="proprietary"

    if [ -n "${value}" ] && ! license="$(match_choice "${value}" "${LICENSES}")"; then
      license="proprietary"
      echo "Scaffold doesn't offer the ${value} license, so the answers name it 'proprietary'. The update keeps the project's license."
    fi
  fi

  : "${use_php:=$(exists_yesno composer.json)}"

  if [ "${use_php}" = "y" ]; then
    if [ -z "${php_namespace}" ] && [ -f composer.json ]; then
      # JSON writes each separator as 2 backslashes.
      php_namespace="$(sed -n 's/^ *"\(.*\)\\\\": *"src\/\{0,1\}",\{0,1\}$/\1/p' composer.json | head -n 1 | sed 's/\\\\/\\/g')"
      [ -n "${php_namespace}" ] || php_namespace="$(sed -n 's/^ *"\(.*\)\\\\Tests\\\\": .*$/\1/p' composer.json | head -n 1 | sed 's/\\\\/\\/g')"
    fi

    # The first path of the "bin" array names the entry point.
    value=""
    [ ! -f composer.json ] || value="$(sed -n '/^ *"bin": *\[/,/\]/s/^ *"\([^"]*\)",\{0,1\}$/\1/p' composer.json | head -n 1)"

    if [ -z "${use_php_command}${use_php_script}" ]; then
      use_php_command="n"
      use_php_script="n"

      # Before 1.4.0, the command app had its entry point in the root directory.
      if [[ ${value} == bin/* ]] || { [ -n "${value}" ] && [ -d src/Command ]; }; then
        use_php_command="y"
      elif [ -n "${value}" ]; then
        use_php_script="y"
      fi
    fi

    value="${value##*/}"

    [ "${use_php_command}" != "y" ] || : "${php_command_name:=${value}}"
    [ "${use_php_script}" != "y" ] || : "${php_script_name:=${value}}"
    : "${use_php_command_build:=$(exists_yesno box.json)}"
  fi

  : "${use_nodejs:=$(exists_yesno package.json)}"
  : "${use_nodejs_typescript:=$(exists_yesno tsconfig.json)}"
  if [ -z "${use_nodejs_library}" ]; then
    grep -qsx '/package-lock.json' .gitignore && use_nodejs_library="y" || use_nodejs_library="n"
  fi

  if [ -z "${shell_command_name}" ]; then
    for file in "${project}.sh" *.sh; do
      [ -f "${file}" ] || continue
      case "${file}" in
        install.sh | init.sh | entrypoint.sh) continue ;;
      esac
      shell_command_name="${file%.sh}"
      break
    done
  fi
  if [ -z "${use_shell}" ]; then
    [ -n "${shell_command_name}" ] && [ -d tests/bats ] && use_shell="y" || use_shell="n"
  fi

  : "${use_docker:=$(exists_yesno Dockerfile)}"
  if [ "${use_docker}" = "y" ]; then
    if [ -z "${docker_registry}" ]; then
      grep -qsF 'secrets.DOCKER_USER' .github/workflows/test-docker.yml && docker_registry="dockerhub" || docker_registry="ghcr"
    fi
    if [ -z "${docker_image_name}" ] && [ -f .github/workflows/test-docker.yml ]; then
      docker_image_name="$(sed -n "s/^ *tags: \([^ :]*\):test\$/\1/p" .github/workflows/test-docker.yml | head -n 1)"
      docker_image_name="${docker_image_name#ghcr.io/}"
    fi
  fi

  : "${use_release_drafter:=$(exists_yesno .github/workflows/draft-release-notes.yml)}"
  : "${use_pr_autoassign:=$(exists_yesno .github/workflows/assign-author.yml)}"
  : "${use_funding:=$(exists_yesno .github/FUNDING.yml)}"
  : "${use_pr_template:=$(exists_yesno .github/PULL_REQUEST_TEMPLATE.md)}"
  : "${use_renovate:=$(exists_yesno renovate.json)}"
  : "${use_docs:=$(exists_yesno docs/docusaurus.config.js)}"
  : "${use_test_actions:=$(exists_yesno .github/workflows/test-actions.yml)}"
  : "${use_audit:=$(exists_yesno .github/workflows/audit.yml)}"
  : "${use_schedule:=$(workflows_contain 'schedule:')}"
  : "${use_windows:=$(workflows_contain 'windows-latest')}"
  : "${use_ai:=$(exists_yesno AGENTS.md)}"

  if [ -z "${remove_self}" ]; then
    [ -f install.sh ] || [ -f init.sh ] && remove_self="n" || remove_self="y"
  fi
}

##
# Print the answers that the answers file holds, 1 per line.
#
print_saved_answers() {
  local entry key variable type parent
  local missing

  missing="$(printf '%s\n' ${answers_missing[@]+"${answers_missing[@]}"})"

  for entry in "${ANSWERS[@]}"; do
    ! grep -qxF -- "${entry}" <<<"${missing}" || continue
    IFS='|' read -r key variable type parent <<<"${entry}"
    echo "--${key}: ${!variable:-}"
  done
}

##
# Resolve the answers that both generated versions use.
#
# The options can only supply answers that the file does not hold. A changed
# answer would apply to both versions, so its files would look like files that
# the project deleted.
#
# @param $@ string Command-line options
#
update_resolve_answers() {
  if [ ! -f "${answers_path}" ]; then
    detect_answers
    collect_noninteractive
    return 0
  fi

  local saved changed

  load_answers "${answers_path}" || exit 1
  parse_args ${answers_args[@]+"${answers_args[@]}"}
  saved="$(print_saved_answers)"
  parse_args "$@"
  changed="$(print_saved_answers | grep -vxF -- "${saved}" || true)"

  if [ -n "${changed}" ]; then
    echo "Error: an update can't change an answer saved in ${answers_path}:" >&2
    echo "${changed}" >&2
    return 1
  fi

  require_answers || return 1

  collect_noninteractive >/dev/null
}

##
# Check whether an installer has an option.
#
# @param $1 string Path to the installer
# @param $2 string Option, with a value when it takes one
#
installer_supports() {
  if [[ ${2} == *=* ]]; then
    grep -qF -- "${2%%=*}=*)" "${1}"
  else
    grep -qF -- "${2})" "${1}"
  fi
}

##
# Print the option of a 1.x installer that repeats the project's choice of
# architecture docs.
#
arch_docs_option() {
  local skill=".claude/skills/update-architecture-docs/SKILL.md"

  if [ ! -f "${skill}" ]; then
    echo "--no-ai-arch-docs"
  elif grep -qF 'plantuml -tsvg' "${skill}"; then
    echo "--ai-arch-docs=plantuml"
  else
    echo "--ai-arch-docs=mermaid"
  fi
}

##
# Give the project's license to both generated versions.
#
# The project can use a license that Scaffold does not offer. With the same
# value on both sides, the merge never changes it.
#
update_keep_license() {
  local file range value dir
  local sed_opts
  sed_opts=(-i) && [ "$(uname)" = "Darwin" ] && sed_opts=(-i '')

  for file in composer.json package.json tests/bats/package.json package-lock.json tests/bats/package-lock.json; do
    [ -f "${file}" ] || continue

    # A lock file lists the license of every dependency too. The project itself
    # is the entry with the empty key.
    range='1,$'
    [[ ${file} != *-lock.json ]] || range='/^ *"": {$/,/^ *"license": /'

    value="$(sed -n "${range}s/^ *\"license\": \"\([^\"]*\)\".*\$/\1/p" "${file}" | head -n 1 | sed 's/[\\&!]/\\&/g')"
    [ -n "${value}" ] || continue

    for dir in base target; do
      [ ! -f "${update_dir}/${dir}/${file}" ] || sed "${sed_opts[@]}" "${range}s!^\( *\"license\": \)\"[^\"]*\"!\1\"${value}\"!" "${update_dir}/${dir}/${file}"
    done
  done
}

##
# Create a project from a Scaffold version in a directory of its own.
#
# Every version runs its own installer. An installer without --answers gets
# the answers as options, without the options that it does not have.
#
# @param $1 string Name of the directory in update_dir
# @param $2 string URL of the archive
#
update_generate() {
  local dir="${update_dir}/${1}"
  local url="${2}"
  local installer="${dir}/install.sh"
  local option
  local options=()

  mkdir -p "${dir}"
  echo "Downloading Scaffold from ${url}"
  (cd "${dir}" && fetch_and_stage_template "${url}" init.sh) || return 1

  if [ "${1}" = "target" ]; then
    (cd "${dir}" && stamp_template_source)
    update_read_target "${dir}"
  fi

  if installer_supports "${installer}" "--answers="; then
    options=("--answers=${update_dir}/${ANSWERS_FILE}")
  else
    load_answers "${update_dir}/${ANSWERS_FILE}" || return 1
    for option in "${answers_args[@]}"; do
      ! installer_supports "${installer}" "${option}" || options+=("${option}")
    done
  fi

  # The first installers put a value into a sed command without escaping it. A
  # '!' ends the value there, and the rest runs as sed code.
  # shellcheck disable=SC1003
  if [[ ${options[*]-} == *"!"* ]] && ! grep -qF 's/[\\&!]/' "${installer}"; then
    echo "Error: the installer in ${url} can't take an answer with '!'." >&2
    return 1
  fi

  for option in "$(arch_docs_option)" "--github-owner=${github_owner}" "--github-repo=${github_repo}"; do
    [[ ${option} != *= ]] || continue
    ! installer_supports "${installer}" "${option}" || options+=("${option}")
  done

  if ! (cd "${dir}" && env -u SCAFFOLD_ARCHIVE_URL -u SCAFFOLD_GITHUB_TOKEN bash ./install.sh ${options[@]+"${options[@]}"} </dev/null >"${dir}.log" 2>&1); then
    echo "Error: failed to create a project from ${url}:" >&2
    tail -n 20 "${dir}.log" >&2
    return 1
  fi
}

##
# Read what the target template says about itself before its installer runs.
#
# Sets update_to to the version, or to "dev", and keeps the migration notes.
#
# @param $1 string Directory of the target template
#
update_read_target() {
  # The release of this script says nothing about a target chosen by --ref.
  local SCAFFOLD_VERSION="dev"

  cd "${1}"
  resolve_template_source
  cd "${update_project}"

  # An archive of a version before 2.0 holds no record of its version.
  if [ "${template_version}" = "dev" ] && [ -n "${update_to}" ]; then
    template_version="${update_to}"
    template_commit=""
  fi

  update_to="${template_version}"
  [ "${update_to}" != "dev" ] || update_to="${archive_ref:-dev}"

  [ ! -d "${1}/.scaffold/migrations" ] || cp -R "${1}/.scaffold/migrations" "${update_dir}/migrations"
}

##
# Check whether a file belongs to the project and not to the template.
#
# The template ships an example of the project's code and its tests. The
# listed test files are shared tooling, so they follow the template.
#
# @param $1 string File path
#
update_is_project_file() {
  case "${1}" in
    tests/bats/_helper.bash | tests/bats/.gitignore | tests/bats/package.json | tests/nodejs/_helper.js) return 1 ;;
    LICENSE | bin/* | src/* | tests/* | docs/content/* | entrypoint.sh | nodejs-script | nodejs-script.ts) return 0 ;;
    "${php_command_name}" | "${php_script_name}" | "${shell_command_name}.sh") return 0 ;;
    # A 1.x project owns the architecture docs that it was created with.
    docs/architecture/* | .claude/skills/update-architecture-docs/*) return 0 ;;
  esac

  return 1
}

same_mode() {
  [ "$([ -x "${1}" ] && echo 1)" = "$([ -x "${2}" ] && echo 1)" ]
}

##
# Check whether 2 files match, or are both absent.
#
same_file() {
  [ -e "${1}" ] || [ -e "${2}" ] || return 0

  cmp -s "${1}" "${2}" && same_mode "${1}" "${2}"
}

##
# Check whether a path is, or lies under, a symbolic link.
#
is_symlinked() {
  local path="${1}"

  while [ "${path}" != "." ]; do
    [ ! -L "${path}" ] || return 0
    path="$(dirname "${path}")"
  done

  return 1
}

##
# Write a file of the project, unless this is a dry run.
#
# The file is replaced and not written in place, because bash could still be
# reading a project's own copy of this script.
#
# @param $1 string File path
# @param $2 string File with the new content
# @param $3 string File with the new permissions
#
update_write() {
  [ "${dry_run}" != "1" ] || return 0

  local is_new=0
  [ -e "${1}" ] || is_new=1

  mkdir -p "$(dirname "${1}")"
  cp -p "${3}" "${update_dir}/new"
  cat "${2}" >"${update_dir}/new"
  mv -f "${update_dir}/new" "${1}"

  # 'git diff' shows a new file only when git knows of it. A file that the
  # project ignores stays ignored.
  [ "${is_new}" = "0" ] || git add --intent-to-add -- "${1}" 2>/dev/null || true
}

##
# Merge the template's change of 1 file into the project.
#
# @param $1 string File path
#
update_file() {
  local file="${1}"
  local base="${update_dir}/base/${file}"
  local target="${update_dir}/target/${file}"
  local mode="${file}"
  local status=0

  ! same_file "${base}" "${target}" || return 0

  if is_symlinked "${file}" || { [ -e "${file}" ] && [ ! -f "${file}" ]; }; then
    update_conflicts+=("${file} (not a regular file, so it was left as is)")
    return 0
  fi

  if [ ! -e "${file}" ]; then
    if [ ! -e "${base}" ]; then
      update_added+=("${file}")
      update_write "${file}" "${target}" "${target}"
    elif [ -e "${target}" ]; then
      update_deleted+=("${file}")
    fi

    return 0
  fi

  ! same_file "${file}" "${target}" || return 0

  # Git can't bring back a file that it doesn't track.
  if ! git ls-files --error-unmatch -- "${file}" >/dev/null 2>&1; then
    update_conflicts+=("${file} (not tracked by git, so it was left as is)")
    return 0
  fi

  if [ ! -e "${target}" ]; then
    if ! same_file "${file}" "${base}"; then
      update_conflicts+=("${file} (removed from the template, but changed in the project, so it was kept)")
      return 0
    fi

    update_removed+=("${file}")
    if [ "${dry_run}" != "1" ]; then
      rm -f -- "${file}"
      rmdir -p "$(dirname "${file}")" 2>/dev/null || true
    fi

    return 0
  fi

  if [ ! -e "${base}" ]; then
    base="${update_dir}/empty"
    : >"${base}"
  elif ! same_mode "${base}" "${target}"; then
    mode="${target}"
  fi

  # Git merges no binary file, not even one that only the template changed.
  if cmp -s "${file}" "${base}"; then
    cat "${target}" >"${update_dir}/merged"
  else
    git merge-file -p -L "Project" -L "Scaffold ${update_from}" -L "Scaffold ${update_to}" "${file}" "${base}" "${target}" >"${update_dir}/merged" 2>/dev/null || status=$?
  fi

  # The status is the number of conflicts, up to 127, or an error.
  if [ "${status}" -gt 127 ]; then
    update_conflicts+=("${file} (binary file, so it was left as is)")
    return 0
  fi

  if [ "${status}" -gt 0 ]; then
    update_conflicts+=("${file}")
  elif cmp -s "${update_dir}/merged" "${file}" && same_mode "${file}" "${mode}"; then
    return 0
  else
    update_changed+=("${file}")
  fi

  update_write "${file}" "${update_dir}/merged" "${mode}"
}

##
# Update a lock file, or report that it needs a refresh.
#
# A text merge of a lock file gives a broken one. The template's lock file fits
# only a manifest that the project did not change.
#
# @param $1 string Path to the lock file
# @param $2 string Path to its manifest
# @param $3 string Command that refreshes the lock file
#
update_lock() {
  local lock="${1}"
  local manifest="${2}"
  local base="${update_dir}/base"
  local target="${update_dir}/target"

  [ -f "${manifest}" ] || return 0
  ! same_file "${base}/${lock}" "${target}/${lock}" || ! same_file "${base}/${manifest}" "${target}/${manifest}" || return 0

  if [ ! -e "${lock}" ]; then
    # A lock file that only the target has is one the project should start to
    # commit.
    [ ! -e "${base}/${lock}" ] && [ -e "${target}/${lock}" ] || return 0
  elif cmp -s "${lock}" "${target}/${lock}"; then
    return 0
  elif cmp -s "${lock}" "${base}/${lock}" && [ -e "${target}/${lock}" ] && ! is_symlinked "${lock}" && git ls-files --error-unmatch -- "${lock}" >/dev/null 2>&1; then
    if cmp -s "${manifest}" "${base}/${manifest}" || cmp -s "${manifest}" "${target}/${manifest}"; then
      update_changed+=("${lock}")
      update_write "${lock}" "${target}/${lock}" "${lock}"
      return 0
    fi
  fi

  update_locks+=("${lock}: ${3}")
}

##
# Merge the difference between the 2 generated versions into the project.
#
update_merge() {
  local file

  # Before the manifests change, because their state decides what happens.
  update_lock composer.lock composer.json "composer update --no-install --no-scripts"
  update_lock package-lock.json package.json "npm install --package-lock-only --ignore-scripts"
  update_lock docs/package-lock.json docs/package.json "npm --prefix docs install --package-lock-only --ignore-scripts"
  update_lock tests/bats/package-lock.json tests/bats/package.json "npm --prefix tests/bats install --package-lock-only --ignore-scripts"

  while IFS= read -r file; do
    case "${file}" in
      "${ANSWERS_FILE}" | composer.lock | package-lock.json | */package-lock.json) continue ;;
    esac

    update_is_project_file "${file}" || update_file "${file}"
  done < <(for file in base target; do (cd "${update_dir}/${file}" && find . -type f | sed 's/^\.\///'); done | LC_ALL=C sort -u)
}

##
# Save the answers and the new version.
#
update_save_answers() {
  local saved="${update_dir}/target/${ANSWERS_FILE}"

  # An installer of a version before 2.0 saves no answers.
  if [ ! -f "${saved}" ]; then
    (cd "${update_dir}" && write_answers)
    saved="${update_dir}/${ANSWERS_FILE}"
  fi

  [ -f "${answers_path}" ] && update_write "${answers_path}" "${saved}" "${answers_path}" || update_write "${answers_path}" "${saved}" "${saved}"
}

##
# Print a list with a title, or nothing for an empty list.
#
# @param $1 string Title
# @param $@ string List items
#
print_list() {
  local title="${1}"
  shift

  [ "$#" -gt 0 ] || return 0

  echo
  echo "${title} ($#):"
  printf '  %s\n' "$@"
}

##
# Print the notes of every version between the project's and the target.
#
# Each note describes the steps that a merge can't make. A version that is not
# a release has no place in the order, so it sets no limit.
#
update_print_migrations() {
  local file version

  while IFS= read -r version; do
    ! is_release_version "${update_from}" || version_lt "${update_from}" "${version}" || continue
    ! is_release_version "${update_to}" || ! version_lt "${update_to}" "${version}" || continue

    echo
    cat "${update_dir}/migrations/${version}.md"
  done < <(for file in "${update_dir}"/migrations/[0-9]*.md; do
    [ ! -f "${file}" ] || basename "${file}" .md
  done | sort -t . -k 1,1n -k 2,2n -k 3,3n)
}

update_print_summary() {
  echo
  if [ "${dry_run}" = "1" ]; then
    echo "Dry run: Scaffold ${update_from} -> ${update_to}. No file was changed."
  else
    echo "Updated Scaffold ${update_from} -> ${update_to}. Nothing was committed: review the changes with 'git diff'."
  fi

  print_list "Changed" ${update_changed[@]+"${update_changed[@]}"}
  print_list "Added" ${update_added[@]+"${update_added[@]}"}
  print_list "Removed" ${update_removed[@]+"${update_removed[@]}"}
  print_list "Deleted by the project and not brought back" ${update_deleted[@]+"${update_deleted[@]}"}
  print_list "Conflicts to resolve" ${update_conflicts[@]+"${update_conflicts[@]}"}
  print_list "Lock files to refresh after the conflicts" ${update_locks[@]+"${update_locks[@]}"}

  update_print_migrations
}

##
# Merge the changes of a newer Scaffold version into an existing project.
#
# Both versions are generated in the git directory, so the working tree holds
# nothing but the result.
#
# @param $@ string Command-line options
#
# @return int 2 when the project has conflicts to resolve.
#
update_main() {
  if [ -n "${answers_path}" ]; then
    echo "Error: --answers doesn't work with the 'update' command, which reads ${ANSWERS_FILE}." >&2
    exit 1
  fi

  answers_path="${ANSWERS_FILE}"
  update_project="${PWD}"

  update_check_project || exit 1
  update_resolve_from || exit 1
  update_resolve_to || exit 1

  if [ "${update_from}" = "${update_to}" ]; then
    echo "The project is already on Scaffold ${update_to}."
    return 0
  fi

  update_resolve_answers "$@" || exit 1

  update_dir="$(git rev-parse --absolute-git-dir)/scaffold-update-$$"
  trap 'rm -Rf "${update_dir}"' EXIT
  rm -Rf "${update_dir}"
  mkdir -p "${update_dir}"
  (cd "${update_dir}" && write_answers)

  update_generate base "$(archive_url_for_ref "${update_from}")" || exit 1
  update_generate target "$(resolve_archive_url)" || exit 1

  update_keep_license
  update_merge
  update_save_answers
  update_print_summary

  [ "${#update_conflicts[@]}" -eq 0 ] || exit 2
}

#-------------------------------------------------------------------------------
# MAIN FUNCTION
#-------------------------------------------------------------------------------

##
# Apply the selected configuration to the project files.
#
process_project() {
  : "${namespace:?Namespace is required}"
  : "${project:?Project is required}"
  : "${author:?Author is required}"
  : "${license:?License is required}"

  # Reads '.scaffold', which process_internal() removes.
  resolve_template_source

  if [ "${use_php}" = "y" ]; then
    # Runs before the renames, so it never deletes a file with a custom name.
    [ "${use_php_mutation:-n}" = "y" ] || remove_php_mutation

    if [ "${use_php_command}" = "y" ]; then
      if [ "${use_php_command_build:-n}" != "y" ]; then
        remove_php_command_build
        remove_php_release
      fi

      replace_string_content "php-command" "${php_command_name}"
      mv "bin/php-command" "bin/${php_command_name}" >/dev/null 2>&1 || true
      remove_php_script "bin/${php_command_name}"
      remove_php_library
    elif [ "${use_php_script:-n}" = "y" ]; then
      remove_php_command
      remove_php_command_build
      remove_php_classes
      remove_php_library
      replace_string_content "php-script" "${php_script_name}"
      mv "php-script" "${php_script_name}" >/dev/null 2>&1 || true
    else
      process_php_library
    fi
  else
    remove_php
  fi

  if [ "${use_nodejs}" != "y" ]; then
    remove_nodejs
  else
    remove_non_nodejs
    if [ "${use_nodejs_typescript:-n}" = "y" ]; then
      process_nodejs_typescript
    else
      remove_nodejs_typescript
    fi
    if [ "${use_nodejs_library:-n}" = "y" ]; then
      process_nodejs_library
    else
      remove_nodejs_library
    fi
  fi

  if [ "${use_shell}" = "y" ]; then
    remove_non_shell
    replace_string_content "shell-command.sh" "${shell_command_name}.sh"
    mv "shell-command.sh" "${shell_command_name}.sh" >/dev/null 2>&1 || true
  else
    remove_shell
  fi

  remove_unused_release_signing

  if [ "${use_docker}" = "y" ]; then
    process_docker_registry
    replace_string_content "yournamespace/yourdockerimage" "$(docker_image_ref)"
  else
    remove_docker
  fi

  remove_unused_release_approval
  remove_unused_test_matrix

  [ "${use_release_drafter}" != "y" ] && remove_release_drafter
  [ "${use_pr_autoassign}" != "y" ] && remove_pr_autoassign
  [ "${use_funding}" != "y" ] && remove_funding
  [ "${use_pr_template}" != "y" ] && remove_pr_template
  [ "${use_renovate}" != "y" ] && remove_renovate
  [ "${use_ai}" != "y" ] && remove_ai
  [ "${use_docs}" != "y" ] && remove_docs
  [ "${use_test_actions}" != "y" ] && remove_test_actions

  if [ "${use_audit}" = "y" ]; then
    process_audit
  else
    remove_audit
  fi

  [ "${use_schedule}" != "y" ] && remove_schedule
  [ "${use_windows}" != "y" ] && remove_windows

  process_claude_settings

  remove_renovate_managers

  process_readme "${project}"

  process_logo "${project}"

  process_contributing

  process_security

  process_releasing

  process_license

  remove_composer_cooldown_exemption

  process_internal "${namespace}" "${project}" "${author}" "${project_pascalcase}" "${php_namespace}"

  process_composer_lock

  # After the bulk replacements, so an answer that contains a placeholder is
  # saved as given.
  write_answers

  echo
  echo "Initialization complete."
}

main() {
  case "${1:-}" in
    github | update)
      subcommand="${1}"
      shift
      ;;
  esac

  parse_args "$@"

  check_dependencies || exit 1

  if [ "${subcommand}" = "update" ]; then
    update_main "$@"
    return 0
  fi

  if [ -n "${archive_from}" ]; then
    echo "Error: --from works only with the 'update' command." >&2
    exit 1
  fi

  if [ "${subcommand}" = "github" ]; then
    # Piped through 'curl ... | bash', stdin holds the rest of the script, so
    # the prompts read from the terminal. Redirecting only this call keeps
    # bash reading the script from the pipe.
    if [ "${interactive}" = "1" ] && [ ! -t 0 ] && : 2>/dev/null </dev/tty; then
      github_main </dev/tty
    else
      github_main
    fi

    return 0
  fi

  if ! template_present; then
    bootstrap_template "$@"
  fi

  apply_answers "$@"

  if [ "${interactive}" = "1" ]; then
    collect_interactive
  else
    collect_noninteractive
  fi

  process_project

  if [ "${use_github}" = "y" ]; then
    configure_github || exit 1
  fi

  # Last, so a failed or interrupted run keeps the script for a re-run.
  remove_self_script
}

# Run main only when the script is executed, not when it is sourced. Piped
# through 'bash -s', the script has no source file and "${BASH_SOURCE[0]}" is
# empty, so main runs in that case too.
#
# Every file and network operation is inside a function that only main calls,
# and main is the final statement. A truncated 'curl ... | bash' download
# runs at most the top-level variable and option setup.
if [ -z "${BASH_SOURCE[0]:-}" ] || [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  main "$@"
fi
