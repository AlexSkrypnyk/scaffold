#!/usr/bin/env bats
#
# Unit tests for install.sh.
#
# Variables under test are assigned by the sourced install.sh, which shellcheck
# does not follow, so disable "unassigned variable" (SC2154) here. The 'curl'
# mocks are invoked indirectly by install.sh functions under 'run' and cannot be
# traced statically, so "function never invoked" (SC2329) is disabled too. Each
# test runs in its own subshell, so setting a global in 1 test and reading it in
# another is intended (SC2030, SC2031).
# shellcheck disable=SC2030,SC2031,SC2034,SC2154,SC2329

load _helper
load "../../../install.sh"

@test "convert_string converts to each conversion type" {
  local input="I am a_string-With spaces 13"

  TEST_CASES=(
    "$input" "namespace" "IAmA_stringWithSpaces13"
    "$input" "package_name" "i-am-a_string-with-spaces-13"
    "$input" "dummy_type" "Invalid conversion type"
    "$input" "file_name" "Invalid conversion type"
    "HelloWorld" "namespace" "HelloWorld"
    "Hello World" "namespace" "HelloWorld"
    "Hello world" "namespace" "HelloWorld"
    "Hello-world" "namespace" "Helloworld"
    "Acme App" "package_name" "acme-app"
    "acme-app" "package_name" "acme-app"
    "AcmeApp" "package_name" "acmeapp"
  )

  dataprovider_run "convert_string" 3
}

@test "to_pascalcase converts strings to PascalCase" {
  TEST_CASES=(
    "my-awesome-project" "MyAwesomeProject"
    "my_awesome_project" "MyAwesomeProject"
    "my awesome project" "MyAwesomeProject"
    "force-crystal" "ForceCrystal"
    "test-app" "TestApp"
    "single" "Single"
    "mix-case_test project" "MixCaseTestProject"
    "MyAwesomeProject" "MyAwesomeProject"
  )

  dataprovider_run "to_pascalcase" 2
}

@test "php_namespace_default combines the namespace and the project name" {
  TEST_CASES=(
    "Acme" "HttpClient" 'Acme\HttpClient'
    "AcmeApp" "AcmeApp" "AcmeApp"
    "GitHub" "Github" "GitHub"
    "Acme" "AcmeApp" 'Acme\AcmeApp'
    "Acme" "3dTools" 'Acme\_3dTools'
    "Acme" "Http2" 'Acme\Http2'
  )

  dataprovider_run "php_namespace_default" 3
}

@test "validate_php_namespace accepts valid namespaces" {
  local value

  for value in 'Acme' 'Acme\HttpClient' 'acme\_3d\Tools2' 'Acme\Namespace' 'NamespaceTools\Acme'; do
    run validate_php_namespace "${value}"
    assert_success
  done
}

@test "validate_php_namespace rejects invalid namespaces" {
  local value

  for value in '' '\Acme' $'Acme\\' 'Acme\\HttpClient' 'Acme\3dTools' 'Acme/HttpClient' 'Acme Http'; do
    run validate_php_namespace "${value}"
    assert_failure
    assert_output_contains "PHP namespace must be segments separated by single backslashes"
  done
}

@test "validate_php_namespace rejects a leading reserved word" {
  local value

  for value in 'namespace' 'Namespace\Tools'; do
    run validate_php_namespace "${value}"
    assert_failure
    assert_output_contains "PHP namespace cannot start with the reserved word 'namespace'"
  done
}

create_renovate_json() {
  cat >"${1}/renovate.json" <<'RENOVATE'
{
    "extends": ["config:recommended"],
    "automerge": true,
    "rangeStrategy": "bump",
    "dependencyDashboard": true,
    "pinDigests": true,
    "branchPrefix": "deps/",
    "packageRules": [
        {
            "matchDepNames": ["php"],
            "matchManagers": ["composer"],
            "enabled": false
        },
        {
            "matchDepNames": ["node", "yarn"],
            "matchManagers": ["npm"],
            "enabled": false
        },
        {
            "matchManagers": ["npm", "composer"],
            "matchUpdateTypes": ["major"],
            "enabled": false
        },
        {
            "matchPackageNames": ["*"],
            "groupName": "all dependencies",
            "groupSlug": "all"
        }
    ]
}
RENOVATE
}

@test "remove_php removes composer from renovate matchManagers and php language rule" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_php"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/renovate.json" '"matchManagers": ["npm"]'
  assert_file_not_contains "${tmpdir}/renovate.json" '"composer"'
  assert_file_not_contains "${tmpdir}/renovate.json" '"matchDepNames": ["php"]'
  assert_file_contains "${tmpdir}/renovate.json" '"matchDepNames": ["node", "yarn"]'
}

@test "remove_nodejs removes npm from renovate matchManagers and node/yarn language rule" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_nodejs"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_nodejs
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/renovate.json" '"matchManagers": ["composer"]'
  assert_file_not_contains "${tmpdir}/renovate.json" '"npm"'
  assert_file_not_contains "${tmpdir}/renovate.json" '"matchDepNames": ["node", "yarn"]'
  assert_file_contains "${tmpdir}/renovate.json" '"matchDepNames": ["php"]'
}

create_zizmor_yml() {
  cat >"${1}/zizmor.yml" <<'ZIZMOR'
rules:
  superfluous-actions:
    ignore:
      - release-php.yml
      - release-nodejs.yml
ZIZMOR
}

@test "remove_nodejs drops the release workflow zizmor suppression entry" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_nodejs_zizmor"
  mkdir -p "${tmpdir}"
  create_zizmor_yml "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_nodejs
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/zizmor.yml" "release-nodejs.yml"
  assert_file_contains "${tmpdir}/zizmor.yml" "release-php.yml"
}

create_shell_tokens_file() {
  printf 'Intro\n#;< SHELL\nShell only\n#;> SHELL\n#;< !SHELL\nWithout Shell\n#;> !SHELL\nOutro\n' >"${1}/notes.txt"
}

@test "remove_shell removes the Shell workflows and the Shell notes" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_shell"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/shell-command.sh" "${tmpdir}/.github/workflows/test-shell.yml" "${tmpdir}/.github/workflows/release-shell.yml" "${tmpdir}/.github/workflows/release-php.yml"
  create_shell_tokens_file "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_shell
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/shell-command.sh"
  assert_file_not_exists "${tmpdir}/.github/workflows/test-shell.yml"
  assert_file_not_exists "${tmpdir}/.github/workflows/release-shell.yml"
  assert_file_exists "${tmpdir}/.github/workflows/release-php.yml"
  assert_file_not_contains "${tmpdir}/notes.txt" "Shell only"
  assert_file_contains "${tmpdir}/notes.txt" "Without Shell"
  assert_file_contains "${tmpdir}/notes.txt" "Outro"
}

@test "remove_non_shell removes the notes that apply only without Shell" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_non_shell"
  mkdir -p "${tmpdir}"
  create_shell_tokens_file "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_non_shell
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/notes.txt" "Shell only"
  assert_file_not_contains "${tmpdir}/notes.txt" "Without Shell"
  assert_file_contains "${tmpdir}/notes.txt" "Outro"
}

@test "remove_scaffold_workflows removes every scaffold workflow and its zizmor entry" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_scaffold_workflows"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/scaffold-test.yml" "${tmpdir}/.github/workflows/scaffold-release-installer.yml" "${tmpdir}/.github/workflows/release-php.yml"
  create_zizmor_yml "${tmpdir}"
  echo "      - scaffold-release-installer.yml" >>"${tmpdir}/zizmor.yml"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_scaffold_workflows
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/.github/workflows/scaffold-test.yml"
  assert_file_not_exists "${tmpdir}/.github/workflows/scaffold-release-installer.yml"
  assert_file_exists "${tmpdir}/.github/workflows/release-php.yml"
  assert_file_not_contains "${tmpdir}/zizmor.yml" "scaffold-release-installer.yml"
  assert_file_contains "${tmpdir}/zizmor.yml" "release-php.yml"
}

@test "remove_scaffold_workflows is a no-op without scaffold workflows" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_scaffold_workflows_none"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run remove_scaffold_workflows
  popd >/dev/null || return 1

  assert_success
}

@test "remove_zizmor_entry is a no-op without a zizmor.yml" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_zizmor_absent"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_zizmor_entry "release-php.yml"
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/zizmor.yml"
}

@test "remove_php then remove_nodejs empties matchManagers" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_both"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php
  remove_nodejs
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/renovate.json" '"matchManagers": []'
}

@test "remove_renovate_managers removes empty matchManagers block" {
  local tmpdir="${BATS_TEST_TMPDIR}/cleanup"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php
  remove_nodejs
  remove_renovate_managers
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/renovate.json" '"matchManagers"'
  assert_file_not_contains "${tmpdir}/renovate.json" '"matchUpdateTypes"'
  assert_file_contains "${tmpdir}/renovate.json" '"matchPackageNames"'
}

@test "remove_renovate_managers no-ops when matchManagers is not empty" {
  local tmpdir="${BATS_TEST_TMPDIR}/cleanup_noop"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php
  remove_renovate_managers
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/renovate.json" '"matchManagers": ["npm"]'
}

@test "disable_renovate_runtime_updates inserts the rule as the first package rule" {
  local tmpdir="${BATS_TEST_TMPDIR}/require_rule"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  disable_renovate_runtime_updates "composer" "composer.json" "require"
  popd >/dev/null || return 1

  run sed -n '8,15p' "${tmpdir}/renovate.json"
  assert_output '    "packageRules": [
        {
            "matchManagers": ["composer"],
            "matchFileNames": ["composer.json"],
            "matchDepTypes": ["require"],
            "enabled": false
        },
        {'
  assert_file_contains "${tmpdir}/renovate.json" '"matchDepNames": ["php"]'
  assert_file_not_exists "${tmpdir}/renovate.json.tmp"
}

@test "disable_renovate_runtime_updates stacks a second manager's rule above the first" {
  local tmpdir="${BATS_TEST_TMPDIR}/require_rule_npm"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  disable_renovate_runtime_updates "composer" "composer.json" "require"
  disable_renovate_runtime_updates "npm" "package.json" "dependencies"
  popd >/dev/null || return 1

  run sed -n '8,21p' "${tmpdir}/renovate.json"
  assert_output '    "packageRules": [
        {
            "matchManagers": ["npm"],
            "matchFileNames": ["package.json"],
            "matchDepTypes": ["dependencies"],
            "enabled": false
        },
        {
            "matchManagers": ["composer"],
            "matchFileNames": ["composer.json"],
            "matchDepTypes": ["require"],
            "enabled": false
        },
        {'
  assert_file_not_exists "${tmpdir}/renovate.json.tmp"
}

@test "disable_renovate_runtime_updates keeps the rule through remove_nodejs and remove_renovate_managers" {
  local tmpdir="${BATS_TEST_TMPDIR}/require_rule_no_nodejs"
  mkdir -p "${tmpdir}"
  create_renovate_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  disable_renovate_runtime_updates "composer" "composer.json" "require"
  remove_nodejs
  remove_renovate_managers
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/renovate.json" '"matchDepTypes": ["require"]'
  assert_file_contains "${tmpdir}/renovate.json" '"matchDepNames": ["php"]'
  assert_file_not_contains "${tmpdir}/renovate.json" '"npm"'
}

@test "disable_renovate_runtime_updates is a no-op without a renovate.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/require_rule_absent"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  disable_renovate_runtime_updates "composer" "composer.json" "require"
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/renovate.json"
  assert_file_not_exists "${tmpdir}/renovate.json.tmp"
}

create_composer_json() {
  cat >"${1}/composer.json" <<'COMPOSER'
{
    "name": "yournamespace/yourproject",
    "type": "library",
    "bin": [
        "bin/php-command",
        "php-script"
    ],
    "config": {
        "sort-packages": true
    }
}
COMPOSER
}

@test "remove_php_entrypoint drops the composer bin section" {
  local tmpdir="${BATS_TEST_TMPDIR}/entrypoint"
  mkdir -p "${tmpdir}"
  create_composer_json "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_entrypoint
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/composer.json" '"bin"'
  assert_file_not_contains "${tmpdir}/composer.json" 'php-command'
  assert_file_not_contains "${tmpdir}/composer.json" 'php-script'
  assert_file_contains "${tmpdir}/composer.json" '"type": "library"'
  assert_file_contains "${tmpdir}/composer.json" '"sort-packages": true'
}

@test "remove_php_entrypoint is a no-op without a composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/entrypoint_no_composer"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_entrypoint
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/composer.json"
}

create_locked_project() {
  cat >"${1}/composer.json" <<'COMPOSER'
{
    "name": "yournamespace/yourproject",
    "config": {
        "discard-changes": true,
        "platform": {
            "php": "8.3"
        },
        "sort-packages": true
    }
}
COMPOSER
  printf '/.phpunit.cache\n# /composer.lock\n/vendor\n' >"${1}/.gitignore"
  echo '{}' >"${1}/composer.lock"
}

##
# Put a 'composer' stand-in first on PATH that records its arguments.
#
# @param $1 Project directory.
# @param $2 Exit code of the stand-in.
#
mock_composer() {
  mkdir -p "${1}/bin"
  # The stand-in expands its own variables when it runs.
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env bash\necho "COMPOSER_DISABLE_NETWORK=${COMPOSER_DISABLE_NETWORK:-} $*" >"%s/composer.args"\nexit %s\n' "${1}" "${2}" >"${1}/bin/composer"
  chmod +x "${1}/bin/composer"
  PATH="${1}/bin:${PATH}"
}

@test "remove_composer_lock removes the lock, ignores it and drops the platform pin" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_library"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_lock
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/composer.lock"
  assert_file_contains "${tmpdir}/.gitignore" '/composer.lock'
  assert_file_not_contains "${tmpdir}/.gitignore" '# /composer.lock'
  assert_file_not_contains "${tmpdir}/composer.json" '"platform"'
  assert_file_not_contains "${tmpdir}/composer.json" '"php": "8.3"'
  assert_file_contains "${tmpdir}/composer.json" '"discard-changes": true,'
  assert_file_contains "${tmpdir}/composer.json" '"sort-packages": true'
}

@test "remove_composer_lock removes the lock without a .gitignore" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_no_gitignore"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"
  rm "${tmpdir}/.gitignore"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_lock
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/composer.lock"
  assert_file_not_exists "${tmpdir}/.gitignore"
  assert_file_not_contains "${tmpdir}/composer.json" '"platform"'
}

@test "remove_composer_lock ignores the lock without a composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_no_composer"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"
  rm "${tmpdir}/composer.json"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_lock
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/composer.lock"
  assert_file_not_exists "${tmpdir}/composer.json"
  assert_file_not_contains "${tmpdir}/.gitignore" '# /composer.lock'
}

@test "process_composer_lock refreshes the lock offline without installing" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_refresh"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"
  mock_composer "${tmpdir}" 0

  pushd "${tmpdir}" >/dev/null || return 1
  run process_composer_lock
  popd >/dev/null || return 1

  assert_success
  assert_output_not_contains "Warning"
  assert_file_exists "${tmpdir}/composer.lock"
  assert_file_contains "${tmpdir}/composer.args" 'COMPOSER_DISABLE_NETWORK=1 update php --no-install --no-scripts --no-plugins --no-audit --no-progress --ignore-platform-reqs --quiet'
}

@test "process_composer_lock removes the lock that Composer fails to refresh" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_failed"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"
  mock_composer "${tmpdir}" 1

  pushd "${tmpdir}" >/dev/null || return 1
  run process_composer_lock
  popd >/dev/null || return 1

  assert_success
  assert_output_contains "Warning: Composer could not refresh composer.lock, so it was removed. Run 'composer update' and commit composer.lock."
  assert_file_not_exists "${tmpdir}/composer.lock"
}

@test "process_composer_lock removes the lock when Composer is not installed" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_no_composer_binary"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"
  has_command() { [ "${1}" != "composer" ]; }

  pushd "${tmpdir}" >/dev/null || return 1
  run process_composer_lock
  popd >/dev/null || return 1

  assert_success
  assert_output_contains "Warning: Composer could not refresh composer.lock, so it was removed."
  assert_file_not_exists "${tmpdir}/composer.lock"
}

@test "remove_composer_cooldown_exemption drops the exemption and keeps the period" {
  local tmpdir="${BATS_TEST_TMPDIR}/cooldown_period_first"
  mkdir -p "${tmpdir}"
  cat >"${tmpdir}/composer.json" <<'COMPOSER'
{
    "config": {
        "policy": {
            "cooldown": {
                "period": "3 days",
                "ignore": {
                    "alexskrypnyk/*": "Released by the Scaffold maintainer"
                }
            }
        },
        "sort-packages": true
    }
}
COMPOSER

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_cooldown_exemption
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/composer.json" '"ignore"'
  assert_file_not_contains "${tmpdir}/composer.json" 'alexskrypnyk'
  assert_file_contains "${tmpdir}/composer.json" '                "period": "3 days"'
  assert_file_not_contains "${tmpdir}/composer.json" '"period": "3 days",'
  assert_file_contains "${tmpdir}/composer.json" '"sort-packages": true'
}

@test "remove_composer_cooldown_exemption handles the exemption before the period" {
  local tmpdir="${BATS_TEST_TMPDIR}/cooldown_ignore_first"
  mkdir -p "${tmpdir}"
  cat >"${tmpdir}/composer.json" <<'COMPOSER'
{
    "config": {
        "policy": {
            "cooldown": {
                "ignore": {
                    "alexskrypnyk/*": "Released by the Scaffold maintainer"
                },
                "period": "3 days"
            }
        }
    }
}
COMPOSER

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_cooldown_exemption
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/composer.json" '"ignore"'
  assert_file_contains "${tmpdir}/composer.json" '                "period": "3 days"'
  assert_file_contains "${tmpdir}/composer.json" '            }'
}

@test "remove_composer_cooldown_exemption is a no-op without a composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/cooldown_no_composer"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_cooldown_exemption
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/composer.json"
}

@test "remove_composer_cooldown drops the cooldown as the last policy key" {
  local tmpdir="${BATS_TEST_TMPDIR}/cooldown_last"
  mkdir -p "${tmpdir}"
  cat >"${tmpdir}/composer.json" <<'COMPOSER'
{
    "config": {
        "policy": {
            "abandoned": {
                "audit": "report"
            },
            "cooldown": {
                "period": "3 days",
                "ignore": {
                    "alexskrypnyk/*": "Released by the Scaffold maintainer"
                }
            }
        },
        "sort-packages": true
    }
}
COMPOSER

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_cooldown
  popd >/dev/null || return 1

  cat >"${tmpdir}/expected.json" <<'COMPOSER'
{
    "config": {
        "policy": {
            "abandoned": {
                "audit": "report"
            }
        },
        "sort-packages": true
    }
}
COMPOSER

  run diff "${tmpdir}/expected.json" "${tmpdir}/composer.json"
  assert_success
  assert_file_not_exists "${tmpdir}/composer.json.tmp"
}

@test "remove_composer_cooldown keeps the comma before a following key" {
  local tmpdir="${BATS_TEST_TMPDIR}/cooldown_middle"
  mkdir -p "${tmpdir}"
  cat >"${tmpdir}/composer.json" <<'COMPOSER'
{
    "config": {
        "policy": {
            "abandoned": {
                "audit": "report"
            },
            "cooldown": {
                "period": "3 days"
            },
            "advisories": {
                "audit": "fail"
            }
        }
    }
}
COMPOSER

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_cooldown
  popd >/dev/null || return 1

  cat >"${tmpdir}/expected.json" <<'COMPOSER'
{
    "config": {
        "policy": {
            "abandoned": {
                "audit": "report"
            },
            "advisories": {
                "audit": "fail"
            }
        }
    }
}
COMPOSER

  run diff "${tmpdir}/expected.json" "${tmpdir}/composer.json"
  assert_success
}

@test "remove_composer_cooldown is a no-op without a composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/cooldown_remove_no_composer"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_composer_cooldown
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/composer.json"
}

create_nodejs_project() {
  mkdir -p "${1}/.github/workflows"
  printf '/node_modules\n#;< NODEJS_LIBRARY\n# /package-lock.json\n#;> NODEJS_LIBRARY\n/.logs\n' >"${1}/.gitignore"
  printf '      # yamllint disable-line #;< NODEJS_LIBRARY\n      - name: Install npm from the engines floor\n\n      # yamllint disable-line #;> NODEJS_LIBRARY\n      - name: Install dependencies\n        run: npm ci --ignore-scripts\n' >"${1}/.github/workflows/test-nodejs.yml"
  printf 'npm ci\nnpm run lint\n\nnpm ci --prefix tests/bats\n' >"${1}/CONTRIBUTING.dist.md"
  echo '{}' >"${1}/package-lock.json"
  create_renovate_json "${1}"
}

@test "process_nodejs_library removes the lock, ignores it and installs without it" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_library"
  mkdir -p "${tmpdir}"
  create_nodejs_project "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  process_nodejs_library
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/package-lock.json"
  assert_file_contains "${tmpdir}/.gitignore" '/package-lock.json'
  assert_file_not_contains "${tmpdir}/.gitignore" '# /package-lock.json'
  assert_file_contains "${tmpdir}/.github/workflows/test-nodejs.yml" 'run: npm install --ignore-scripts'
  assert_file_not_contains "${tmpdir}/.github/workflows/test-nodejs.yml" 'npm ci'
  assert_file_contains "${tmpdir}/.github/workflows/test-nodejs.yml" 'Install npm from the engines floor'
  assert_file_contains "${tmpdir}/CONTRIBUTING.dist.md" 'npm install'
  assert_file_contains "${tmpdir}/CONTRIBUTING.dist.md" 'npm ci --prefix tests/bats'
  assert_file_contains "${tmpdir}/renovate.json" '"matchDepTypes": ["dependencies"],'

  run grep -x 'npm ci' "${tmpdir}/CONTRIBUTING.dist.md"
  assert_failure
}

@test "process_nodejs_library installs without a lock in the release workflow" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_library_release"
  mkdir -p "${tmpdir}/.github/workflows"
  printf '        run: npm ci --ignore-scripts\n' >"${tmpdir}/.github/workflows/release-nodejs.yml"

  pushd "${tmpdir}" >/dev/null || return 1
  process_nodejs_library
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.github/workflows/release-nodejs.yml" 'run: npm install --ignore-scripts'
  assert_file_not_contains "${tmpdir}/.github/workflows/release-nodejs.yml" 'npm ci'
}

# Creates a project with the JavaScript files that TypeScript replaces.
create_typescript_project() {
  local file

  mkdir -p "${1}/.scaffold/nodejs-typescript" "${1}/tests/nodejs"
  for file in eslint.config.js nodejs-script.ts package-lock.json package.json tsconfig.json; do
    echo "typescript ${file}" >"${1}/.scaffold/nodejs-typescript/${file}"
  done
  echo 'javascript' >"${1}/nodejs-script"
  echo 'javascript' >"${1}/package.json"
  printf '        "nodejs-script"\n' >"${1}/.c8rc.json"
  printf "  'nodejs-script',\n" >"${1}/tests/nodejs/_helper.js"
  printf '#;< TYPESCRIPT\ncompiled\n#;> TYPESCRIPT\n#;< !TYPESCRIPT\nplain\n#;> !TYPESCRIPT\n' >"${1}/AGENTS.md"
}

@test "process_nodejs_typescript replaces the script and runs the tests on the compiled one" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_typescript"
  create_typescript_project "${tmpdir}"
  printf '/node_modules\n/yarn.lock\n' >"${tmpdir}/.gitignore"

  pushd "${tmpdir}" >/dev/null || return 1
  process_nodejs_typescript
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/nodejs-script"
  assert_file_contains "${tmpdir}/nodejs-script.ts" "typescript nodejs-script.ts"
  assert_file_contains "${tmpdir}/package.json" "typescript package.json"
  assert_file_contains "${tmpdir}/package-lock.json" "typescript package-lock.json"
  assert_file_contains "${tmpdir}/tsconfig.json" "typescript tsconfig.json"
  assert_file_contains "${tmpdir}/eslint.config.js" "typescript eslint.config.js"
  assert_file_contains "${tmpdir}/.c8rc.json" '"dist/nodejs-script.js"'
  assert_file_contains "${tmpdir}/tests/nodejs/_helper.js" "'dist/nodejs-script.js',"
  assert_file_contains "${tmpdir}/AGENTS.md" "compiled"
  assert_file_not_contains "${tmpdir}/AGENTS.md" "plain"

  run cat "${tmpdir}/.gitignore"
  assert_output "$(printf '/dist\n/node_modules\n/yarn.lock')"
}

@test "process_nodejs_typescript does not repeat the PHAR build ignore rule" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_typescript_phar"
  create_typescript_project "${tmpdir}"
  printf '/dist\n/node_modules\n' >"${tmpdir}/.gitignore"

  pushd "${tmpdir}" >/dev/null || return 1
  process_nodejs_typescript
  popd >/dev/null || return 1

  run grep -cx '/dist' "${tmpdir}/.gitignore"
  assert_output "1"
}

@test "remove_nodejs_typescript keeps the JavaScript notes" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_javascript"
  create_typescript_project "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_nodejs_typescript
  popd >/dev/null || return 1

  assert_file_exists "${tmpdir}/nodejs-script"
  assert_file_contains "${tmpdir}/AGENTS.md" "plain"
  assert_file_not_contains "${tmpdir}/AGENTS.md" "compiled"
}

@test "process_nodejs_library is a no-op on files that are absent" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_library_empty"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  process_nodejs_library
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/.gitignore"
  assert_file_not_exists "${tmpdir}/.github/workflows/test-nodejs.yml"
  assert_file_not_exists "${tmpdir}/renovate.json"
}

@test "remove_nodejs_library keeps the lock and removes the library blocks" {
  local tmpdir="${BATS_TEST_TMPDIR}/nodejs_application"
  mkdir -p "${tmpdir}"
  create_nodejs_project "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_nodejs_library
  popd >/dev/null || return 1

  assert_file_exists "${tmpdir}/package-lock.json"
  assert_file_not_contains "${tmpdir}/.gitignore" 'package-lock.json'
  assert_file_not_contains "${tmpdir}/.gitignore" 'NODEJS_LIBRARY'
  assert_file_contains "${tmpdir}/.gitignore" '/node_modules'
  assert_file_contains "${tmpdir}/.gitignore" '/.logs'
  assert_file_contains "${tmpdir}/.github/workflows/test-nodejs.yml" 'run: npm ci --ignore-scripts'
  assert_file_not_contains "${tmpdir}/.github/workflows/test-nodejs.yml" 'Install npm from the engines floor'
  assert_file_not_contains "${tmpdir}/.github/workflows/test-nodejs.yml" 'NODEJS_LIBRARY'
}

@test "process_composer_lock is a no-op without a lock" {
  local tmpdir="${BATS_TEST_TMPDIR}/composer_lock_absent"
  mkdir -p "${tmpdir}"
  create_locked_project "${tmpdir}"
  rm "${tmpdir}/composer.lock"
  mock_composer "${tmpdir}" 1

  pushd "${tmpdir}" >/dev/null || return 1
  run process_composer_lock
  popd >/dev/null || return 1

  assert_success
  assert_output_not_contains "Warning"
  assert_file_not_exists "${tmpdir}/composer.args"
}

create_phar_composer_json() {
  cat >"${1}/composer.json" <<'COMPOSER'
{
    "require-dev": {
        "alexskrypnyk/phpunit-helpers": "^0.16.0",
        "bamarni/composer-bin-plugin": "^1.9.1",
        "composer": ">=2.10.3"
    },
    "config": {
        "allow-plugins": {
            "bamarni/composer-bin-plugin": true,
            "dealerdirect/phpcodesniffer-composer-installer": true
        }
    },
    "scripts": {
        "build": [
            "@composer bin box require --dev humbug/box",
            "box validate",
            "box compile"
        ],
        "lint": [
            "phpcs"
        ],
        "reset": "rm -Rf vendor vendor-bin composer.lock",
        "test": "phpunit --no-coverage"
    }
}
COMPOSER
}

@test "remove_php_command_build strips the Box build and the bin plugin from composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/command_build"
  mkdir -p "${tmpdir}"
  create_phar_composer_json "${tmpdir}"
  echo '{"main": "php-command"}' >"${tmpdir}/box.json"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_command_build
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/box.json"
  assert_file_not_contains "${tmpdir}/composer.json" 'bamarni/composer-bin-plugin'
  assert_file_not_contains "${tmpdir}/composer.json" '"build"'
  assert_file_not_contains "${tmpdir}/composer.json" 'box'
  assert_file_not_contains "${tmpdir}/composer.json" 'vendor-bin'
  assert_file_contains "${tmpdir}/composer.json" '"reset": "rm -Rf vendor composer.lock",'
  assert_file_contains "${tmpdir}/composer.json" '"alexskrypnyk/phpunit-helpers": "^0.16.0",'
  assert_file_contains "${tmpdir}/composer.json" '"dealerdirect/phpcodesniffer-composer-installer": true'
  assert_file_contains "${tmpdir}/composer.json" '"lint": ['
  assert_file_contains "${tmpdir}/composer.json" '"test": "phpunit --no-coverage"'
}

@test "remove_php_command_build stops at the build array when it is the last script" {
  local tmpdir="${BATS_TEST_TMPDIR}/command_build_last"
  mkdir -p "${tmpdir}"
  cat >"${tmpdir}/composer.json" <<'COMPOSER'
{
    "scripts": {
        "build": [
            "box compile"
        ]
    },
    "extra": {
        "kept": true
    }
}
COMPOSER

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_command_build
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/composer.json" '"build"'
  assert_file_contains "${tmpdir}/composer.json" '"scripts": {'
  assert_file_contains "${tmpdir}/composer.json" '"extra": {'
  assert_file_contains "${tmpdir}/composer.json" '"kept": true'
}

@test "remove_php_mutation strips Infection from the project" {
  local tmpdir="${BATS_TEST_TMPDIR}/php_mutation"
  mkdir -p "${tmpdir}"
  echo '{}' >"${tmpdir}/infection.json5"
  printf '# /tests           export-ignore\n# /infection.json5 export-ignore\n' >"${tmpdir}/.gitattributes"
  printf 'Before\n# #;< PHP_MUTATION\nMutation\n# #;> PHP_MUTATION\nAfter\n' >"${tmpdir}/workflow.yml"
  cat >"${tmpdir}/composer.json" <<'COMPOSER'
{
    "require-dev": {
        "ergebnis/composer-normalize": "^2.59.0",
        "infection/infection": "^0.35.16",
        "phpunit/phpunit": "^12.5.50"
    },
    "config": {
        "allow-plugins": {
            "ergebnis/composer-normalize": true,
            "infection/extension-installer": true
        }
    },
    "scripts": {
        "test": "phpunit --no-coverage",
        "test-coverage": "phpunit",
        "test-mutation": "infection"
    }
}
COMPOSER

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_mutation
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/infection.json5"
  assert_file_contains "${tmpdir}/.gitattributes" '/tests'
  assert_file_not_contains "${tmpdir}/.gitattributes" 'infection'

  run cat "${tmpdir}/workflow.yml"
  assert_output $'Before\nAfter'

  run cat "${tmpdir}/composer.json"
  assert_output '{
    "require-dev": {
        "ergebnis/composer-normalize": "^2.59.0",
        "phpunit/phpunit": "^12.5.50"
    },
    "config": {
        "allow-plugins": {
            "ergebnis/composer-normalize": true
        }
    },
    "scripts": {
        "test": "phpunit --no-coverage",
        "test-coverage": "phpunit"
    }
}'
}

@test "remove_php_mutation removes the config without a composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/php_mutation_no_composer"
  mkdir -p "${tmpdir}"
  echo '{}' >"${tmpdir}/infection.json5"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_mutation
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/infection.json5"
  assert_file_not_exists "${tmpdir}/composer.json"
}

@test "remove_php_command_build removes box.json without a composer.json" {
  local tmpdir="${BATS_TEST_TMPDIR}/command_build_no_composer"
  mkdir -p "${tmpdir}"
  echo '{"main": "php-command"}' >"${tmpdir}/box.json"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_php_command_build
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/box.json"
  assert_file_not_exists "${tmpdir}/composer.json"
}

@test "protect_skill_references and restore_skill_references round-trip" {
  local tmpdir="${BATS_TEST_TMPDIR}/skill_refs"
  mkdir -p "${tmpdir}"
  cat >"${tmpdir}/AGENTS.md" <<'AGENTS'
gh release view --repo AlexSkrypnyk/scaffold --json tagName --jq .tagName
curl https://raw.githubusercontent.com/AlexSkrypnyk/scaffold/refs/tags/TAG/.scaffold/skills/update-consumer-scaffold/SKILL.md
Invoke the update-consumer-scaffold skill
ask Claude Code to "update scaffold"
AGENTS

  pushd "${tmpdir}" >/dev/null || return 1
  protect_skill_references
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/AGENTS.md" '__SCAFFOLD_SKILL_URL__'
  assert_file_contains "${tmpdir}/AGENTS.md" '__SCAFFOLD_SKILL_RELEASE__'
  assert_file_contains "${tmpdir}/AGENTS.md" '__SCAFFOLD_SKILL_NAME__'
  assert_file_contains "${tmpdir}/AGENTS.md" '__SCAFFOLD_SKILL_TRIGGER__'
  assert_file_not_contains "${tmpdir}/AGENTS.md" 'AlexSkrypnyk/scaffold'

  pushd "${tmpdir}" >/dev/null || return 1
  restore_skill_references
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/AGENTS.md" 'https://raw.githubusercontent.com/AlexSkrypnyk/scaffold/refs/tags/TAG/.scaffold/skills/update-consumer-scaffold/SKILL.md'
  assert_file_contains "${tmpdir}/AGENTS.md" 'gh release view --repo AlexSkrypnyk/scaffold --json tagName --jq .tagName'
  assert_file_contains "${tmpdir}/AGENTS.md" 'Invoke the update-consumer-scaffold skill'
  assert_file_contains "${tmpdir}/AGENTS.md" '"update scaffold"'
  assert_file_not_contains "${tmpdir}/AGENTS.md" '__SCAFFOLD_SKILL'
}

@test "remove_test_actions removes the workflow and its companion configs" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_test_actions"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/test-actions.yml"
  touch "${tmpdir}/.github/.yamllint-for-gha.yml"
  touch "${tmpdir}/zizmor.yml"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_test_actions
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/.github/workflows/test-actions.yml"
  assert_file_not_exists "${tmpdir}/.github/.yamllint-for-gha.yml"
  assert_file_not_exists "${tmpdir}/zizmor.yml"
}

@test "remove_docker removes the image files, the entrypoint test and the workflows" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_docker"
  mkdir -p "${tmpdir}/.github/workflows" "${tmpdir}/tests/bats"
  touch "${tmpdir}/Dockerfile"
  touch "${tmpdir}/entrypoint.sh"
  touch "${tmpdir}/tests/bats/entrypoint.bats"
  touch "${tmpdir}/tests/bats/shell-command.bats"
  touch "${tmpdir}/.github/workflows/test-docker.yml"
  touch "${tmpdir}/.github/workflows/release-docker.yml"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_docker
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/Dockerfile"
  assert_file_not_exists "${tmpdir}/entrypoint.sh"
  assert_file_not_exists "${tmpdir}/tests/bats/entrypoint.bats"
  assert_file_exists "${tmpdir}/tests/bats/shell-command.bats"
  assert_file_not_exists "${tmpdir}/.github/workflows/test-docker.yml"
  assert_file_not_exists "${tmpdir}/.github/workflows/release-docker.yml"
}

@test "remove_audit removes the workflow and the audit token blocks" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_audit"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/audit.yml"
  cat >"${tmpdir}/AGENTS.md" <<'AGENTS'
- `.github/workflows/test-php.yml` - PHP testing
[//]: # (#;< AUDIT)
- `.github/workflows/audit.yml` - Security audit
[//]: # (#;> AUDIT)
AGENTS

  pushd "${tmpdir}" >/dev/null || return 1
  remove_audit
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/.github/workflows/audit.yml"
  assert_file_not_contains "${tmpdir}/AGENTS.md" "audit.yml"
  assert_file_contains "${tmpdir}/AGENTS.md" "test-php.yml"
}

create_audit_workflow() {
  mkdir -p "${1}/.github/workflows"
  cat >"${1}/.github/workflows/audit.yml" <<'WORKFLOW'
      - name: Initialize CodeQL
        with:
          languages: actions,javascript-typescript
          build-mode: none
WORKFLOW
}

@test "process_audit keeps JavaScript analysis with Node.js or docs" {
  local combination
  for combination in "y n" "n y" "y y"; do
    local tmpdir="${BATS_TEST_TMPDIR}/process_audit_${combination// /_}"
    create_audit_workflow "${tmpdir}"

    pushd "${tmpdir}" >/dev/null || return 1
    use_nodejs="${combination% *}" use_docs="${combination#* }" process_audit
    popd >/dev/null || return 1

    assert_file_contains "${tmpdir}/.github/workflows/audit.yml" "languages: actions,javascript-typescript"
  done
}

@test "process_audit removes JavaScript analysis without Node.js and docs" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_audit_none"
  create_audit_workflow "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  use_nodejs="n" use_docs="n" process_audit
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/.github/workflows/audit.yml" "javascript-typescript"
  assert_file_contains "${tmpdir}/.github/workflows/audit.yml" "languages: actions"
  assert_file_contains "${tmpdir}/.github/workflows/audit.yml" "build-mode: none"
}

@test "process_audit is a no-op without the audit workflow" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_audit_absent"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  use_nodejs="n" use_docs="n" run process_audit
  popd >/dev/null || return 1

  assert_success
  assert_file_not_exists "${tmpdir}/.github/workflows/audit.yml"
}

@test "remove_renovate removes the config" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_renovate"
  mkdir -p "${tmpdir}/.github/workflows"
  create_renovate_json "${tmpdir}"
  touch "${tmpdir}/.github/workflows/test-php.yml"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_renovate
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/renovate.json"
  assert_file_exists "${tmpdir}/.github/workflows/test-php.yml"
}

@test "remove_schedule removes the schedule trigger block" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_schedule"
  mkdir -p "${tmpdir}/.github/workflows"
  cat >"${tmpdir}/.github/workflows/test-php.yml" <<'WORKFLOW'
on:
  # yamllint disable-line #;< SCHEDULE
  schedule:
    - cron: '23 4 * * *'
  # yamllint disable-line #;> SCHEDULE
  push:
    branches:
      - main
WORKFLOW

  pushd "${tmpdir}" >/dev/null || return 1
  remove_schedule
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/.github/workflows/test-php.yml" "schedule:"
  assert_file_not_contains "${tmpdir}/.github/workflows/test-php.yml" "SCHEDULE"
  assert_file_contains "${tmpdir}/.github/workflows/test-php.yml" "push:"
}

@test "remove_windows removes the Windows matrix entry and steps" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_windows"
  mkdir -p "${tmpdir}/.github/workflows"
  cat >"${tmpdir}/.github/workflows/test-php.yml" <<'WORKFLOW'
    strategy:
      matrix:
        entry:
          - { php-versions: '8.4', os: 'ubuntu-latest', on-push: true }
          # yamllint disable-line #;< WINDOWS
          - { php-versions: '8.4', os: 'windows-latest', on-push: false }
          # yamllint disable-line #;> WINDOWS
        exclude:
          - entry:
              on-push: false
    steps:
      # yamllint disable-line #;< WINDOWS
      - name: Keep LF line endings on Windows
        if: runner.os == 'Windows'
        run: git config --global core.autocrlf false

      # yamllint disable-line #;> WINDOWS
      - name: Checkout code
WORKFLOW

  pushd "${tmpdir}" >/dev/null || return 1
  remove_windows
  popd >/dev/null || return 1

  run grep -A1 '^    steps:$' "${tmpdir}/.github/workflows/test-php.yml"
  assert_output_contains "      - name: Checkout code"

  run grep -A2 '^        entry:$' "${tmpdir}/.github/workflows/test-php.yml"
  assert_output_contains "          - { php-versions: '8.4', os: 'ubuntu-latest', on-push: true }"
  assert_output_contains "        exclude:"

  assert_file_not_contains "${tmpdir}/.github/workflows/test-php.yml" "windows-latest"
  assert_file_not_contains "${tmpdir}/.github/workflows/test-php.yml" "autocrlf"
  assert_file_not_contains "${tmpdir}/.github/workflows/test-php.yml" "WINDOWS"
  assert_file_contains "${tmpdir}/.github/workflows/test-php.yml" "- name: Checkout code"
}

@test "remove_ai removes the AI agent files and strips the AI token block" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_ai"
  mkdir -p "${tmpdir}/.claude"
  touch "${tmpdir}/CLAUDE.md"
  touch "${tmpdir}/AGENTS.md"
  echo '{}' >"${tmpdir}/.claude/settings.json"
  cat >"${tmpdir}/.gitignore" <<'GITIGNORE'
/vendor
#;< AI
!/.claude/
#;> AI
/node_modules
GITIGNORE

  pushd "${tmpdir}" >/dev/null || return 1
  remove_ai
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/CLAUDE.md"
  assert_file_not_exists "${tmpdir}/AGENTS.md"
  assert_dir_not_exists "${tmpdir}/.claude"
  assert_file_not_contains "${tmpdir}/.gitignore" ".claude"
  assert_file_not_contains "${tmpdir}/.gitignore" "AI"
  assert_file_contains "${tmpdir}/.gitignore" "/vendor"
  assert_file_contains "${tmpdir}/.gitignore" "/node_modules"
}

@test "remove_docs removes the docs directory, its workflows and its export rule" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_docs_full"
  mkdir -p "${tmpdir}/docs"
  touch "${tmpdir}/docs/docusaurus.config.js"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/test-docs.yml"
  touch "${tmpdir}/.github/workflows/release-docs.yml"
  printf '# /docs            export-ignore\n# /tests           export-ignore\n' >"${tmpdir}/.gitattributes"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_docs
  popd >/dev/null || return 1

  assert_dir_not_exists "${tmpdir}/docs"
  assert_file_not_exists "${tmpdir}/.github/workflows/test-docs.yml"
  assert_file_not_exists "${tmpdir}/.github/workflows/release-docs.yml"
  assert_file_not_contains "${tmpdir}/.gitattributes" "/docs"
  assert_file_contains "${tmpdir}/.gitattributes" "/tests"
}

@test "replace_string_content writes special characters literally" {
  local tmpdir="${BATS_TEST_TMPDIR}/replace"
  local replacement
  mkdir -p "${tmpdir}"
  cd "${tmpdir}"

  for replacement in "Jane Doe" "Smith & Co" "Yahoo! Inc" 'Back\slash' 'A/B & C! \1'; do
    printf 'By Your Name, Your Name.\n' >file.txt

    replace_string_content "Your Name" "${replacement}"

    assert_equal "$(cat file.txt)" "By ${replacement}, ${replacement}."
  done
}

@test "validate_author accepts punctuation in names" {
  local name

  for name in "Jane Doe" "Smith & Co" "Yahoo! Inc" "Conan O'Brien" "José Núñez, Jr."; do
    run validate_author "${name}"
    assert_success
  done
}

@test "validate_author rejects control characters" {
  local value

  for value in $'Jane\tDoe' $'Jane\nDoe'; do
    run validate_author "${value}"
    assert_failure
    assert_output_contains "Error: Author name cannot contain control characters"
  done
}

@test "validate_author rejects names that would break the generated files" {
  local name

  run validate_author ""
  assert_failure
  assert_output_contains "Author name cannot be empty"

  for name in 'Jane "JD" Doe' 'Back\slash' 'Back`tick' 'Cash$' '<b>Jane' 'Jane>'; do
    run validate_author "${name}"
    assert_failure
    assert_output_contains "Author name cannot contain"
  done
}

@test "ask_yesno accepts short and full answers in any case" {
  local answer

  for answer in y Y yes YES Yes; do
    run ask_yesno "Use PHP" "N" <<<"${answer}"
    assert_success
    assert_output "y"
  done

  for answer in n N no NO No; do
    run ask_yesno "Use PHP" <<<"${answer}"
    assert_success
    assert_output "n"
  done
}

@test "ask_yesno returns the default on empty input" {
  run ask_yesno "Use PHP" <<<''
  assert_success
  assert_output "y"

  run ask_yesno "Use Docker" "N" <<<''
  assert_success
  assert_output "n"
}

@test "ask_yesno re-prompts on an unknown answer" {
  run ask_yesno "Use PHP" <<<$'yep\nno'
  assert_success
  assert_output "n"
}

@test "ask_yesno returns the default on EOF" {
  run ask_yesno "Use PHP" </dev/null
  assert_success
  assert_output "y"

  run ask_yesno "Use Docker" "N" < <(printf 'maybe')
  assert_success
  assert_output "n"
}

@test "ask_choice returns the default on empty input" {
  run ask_choice "Docker registry" "ghcr" "ghcr dockerhub" <<<''
  assert_success
  assert_output "ghcr"
}

@test "ask_choice accepts a valid value" {
  run ask_choice "Docker registry" "ghcr" "ghcr dockerhub" <<<'dockerhub'
  assert_success
  assert_output "dockerhub"
}

@test "ask_choice lowercases the input" {
  run ask_choice "Docker registry" "ghcr" "ghcr dockerhub" <<<'DOCKERHUB'
  assert_success
  assert_output "dockerhub"
}

@test "ask_choice re-prompts on invalid input until a valid value is given" {
  run ask_choice "Docker registry" "ghcr" "ghcr dockerhub" <<<$'bogus\ndockerhub'
  assert_success
  assert_output "dockerhub"
}

@test "ask_choice re-prompts on multi-word input" {
  run ask_choice "Docker registry" "ghcr" "ghcr dockerhub" <<<$'ghcr dockerhub\ndockerhub'
  assert_success
  assert_output "dockerhub"
}

@test "ask_choice returns the default on EOF" {
  run ask_choice "Docker registry" "ghcr" "ghcr dockerhub" </dev/null
  assert_success
  assert_output "ghcr"
}

@test "ask_choice returns the value as spelled in the list" {
  run ask_choice "License" "MIT" "MIT Apache-2.0" <<<'apache-2.0'
  assert_success
  assert_output "Apache-2.0"

  run ask_choice "License" "MIT" "MIT Apache-2.0" <<<''
  assert_success
  assert_output "MIT"
}

@test "match_choice rejects a value outside the list" {
  local value

  for value in "" "bogus" "MIT Apache-2.0" "Apache" "*"; do
    run match_choice "${value}" "MIT Apache-2.0"
    assert_failure
    assert_output ""
  done
}

@test "parse_args --license accepts every license in any case" {
  # Input, expected license.
  local cases=(
    "GPL-3.0-or-later" "GPL-3.0-or-later"
    "MIT" "MIT"
    "mit" "MIT"
    "apache-2.0" "Apache-2.0"
    "BSD-3-Clause" "BSD-3-Clause"
    "Proprietary" "proprietary"
  )
  local i

  for ((i = 0; i < ${#cases[@]}; i += 2)); do
    parse_args "--license=${cases[i]}"
    assert_equal "${license}" "${cases[i + 1]}"
    assert_equal "${interactive}" "0"
  done
}

@test "parse_args fails on an invalid --license value" {
  local value

  for value in "WTFPL" "UNLICENSED" "GPL-3.0" ""; do
    run parse_args "--license=${value}"
    assert_failure
    assert_output_contains "Error: Invalid value for --license: ${value}. Allowed values: GPL-3.0-or-later, MIT, Apache-2.0, BSD-3-Clause, proprietary."
    assert_output_contains "Run with --help for usage."
  done
}

@test "parse_args without arguments keeps interactive mode" {
  parse_args
  assert_equal "${interactive}" "1"
}

@test "parse_args sets identity values and disables interactive mode" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  assert_equal "${namespace}" "AcmeApp"
  assert_equal "${project}" "acme-app"
  assert_equal "${author}" "Jane Doe"
  assert_equal "${interactive}" "0"
}

@test "parse_args --no-php disables PHP" {
  parse_args --no-php
  assert_equal "${use_php}" "n"
}

@test "parse_args --php-script selects the script sub-mode" {
  parse_args --php-script
  assert_equal "${use_php_script}" "y"
}

@test "parse_args --nodejs-typescript selects TypeScript" {
  parse_args --nodejs-typescript
  assert_equal "${use_nodejs_typescript}" "y"
}

@test "parse_args --no-nodejs-typescript declines TypeScript" {
  parse_args --no-nodejs-typescript
  assert_equal "${use_nodejs_typescript}" "n"
}

@test "parse_args --nodejs-library selects the NodeJS library" {
  parse_args --nodejs-library
  assert_equal "${use_nodejs_library}" "y"
}

@test "parse_args --no-nodejs-library declines the NodeJS library" {
  parse_args --no-nodejs-library
  assert_equal "${use_nodejs_library}" "n"
}

@test "parse_args --no-php-command declines the command sub-mode" {
  parse_args --no-php-command
  assert_equal "${use_php_command}" "n"
}

@test "parse_args --no-php-script declines the script sub-mode" {
  parse_args --no-php-script
  assert_equal "${use_php_script}" "n"
}

@test "parse_args --php-command-name implies the command sub-mode" {
  parse_args --php-command-name=mycli
  assert_equal "${php_command_name}" "mycli"
  assert_equal "${use_php_command}" "y"
}

@test "parse_args --docker-image-name implies Docker support" {
  parse_args --docker-image-name=acme/app
  assert_equal "${docker_image_name}" "acme/app"
  assert_equal "${use_docker}" "y"
}

@test "parse_args --docker-registry=dockerhub selects Docker Hub and implies Docker support" {
  parse_args --docker-registry=dockerhub
  assert_equal "${docker_registry}" "dockerhub"
  assert_equal "${use_docker}" "y"
}

@test "parse_args --docker-registry=ghcr selects GHCR and implies Docker support" {
  parse_args --docker-registry=ghcr
  assert_equal "${docker_registry}" "ghcr"
  assert_equal "${use_docker}" "y"
}

@test "parse_args rejects an unknown Docker registry" {
  run parse_args --docker-registry=gcr
  assert_failure
  assert_output_contains "Error: Invalid value for --docker-registry: gcr. Allowed values: ghcr, dockerhub."
}

@test "apply_noninteractive_defaults publishes Docker images to GHCR" {
  namespace="AcmeApp"
  project="acme-app"
  use_docker="y"
  apply_noninteractive_defaults
  assert_equal "${docker_registry}" "ghcr"
  assert_equal "${docker_image_name}" ""

  docker_registry="dockerhub"
  apply_noninteractive_defaults
  assert_equal "${docker_registry}" "dockerhub"
}

@test "apply_docker_image_default names a GHCR image after the GitHub owner" {
  namespace="AcmeApp"
  project="acme-app"
  github_owner="acme-tools"
  use_docker="y"
  apply_docker_image_default
  assert_equal "${docker_image_name}" "acme-tools/acme-app"
}

@test "apply_docker_image_default leaves the name empty without Docker" {
  namespace="AcmeApp"
  project="acme-app"
  use_docker="n"
  apply_docker_image_default
  assert_equal "${docker_image_name}" ""
}

@test "apply_docker_image_default keeps a given image name" {
  namespace="AcmeApp"
  project="acme-app"
  github_owner="acme-tools"
  use_docker="y"
  docker_image_name="acme/custom"
  apply_docker_image_default
  assert_equal "${docker_image_name}" "acme/custom"
}

@test "docker_image_name_default uses the GitHub owner on GHCR only" {
  namespace="AcmeApp"
  project="acme-app"
  # Registry, GitHub owner, expected default.
  local cases=(
    "ghcr" "Acme-Tools" "acme-tools/acme-app"
    "ghcr" "" "acmeapp/acme-app"
    "dockerhub" "Acme-Tools" "acmeapp/acme-app"
    "" "Acme-Tools" "acme-tools/acme-app"
  )
  local i

  for ((i = 0; i < ${#cases[@]}; i += 3)); do
    docker_registry="${cases[i]}"
    github_owner="${cases[i + 1]}"
    run docker_image_name_default
    assert_output "${cases[i + 2]}"
  done
}

@test "protect_github_references and restore_github_references point links at the GitHub owner" {
  local tmpdir="${BATS_TEST_TMPDIR}/github-references"
  mkdir -p "${tmpdir}"
  # GitHub owner, GitHub repository, expected repository.
  local cases=(
    "" "" "yournamespace/yourproject"
    "jane-doe" "" "jane-doe/acme-app"
    "jane-doe" "acme.app" "jane-doe/acme.app"
  )
  local i

  for ((i = 0; i < ${#cases[@]}; i += 3)); do
    printf '%s\n' "https://github.com/yournamespace/yourproject" "gh release view --repo yournamespace/yourproject" "composer require yournamespace/yourproject" >"${tmpdir}/README.md"
    github_owner="${cases[i]}"
    github_repo="${cases[i + 1]}"

    pushd "${tmpdir}" >/dev/null || return 1
    protect_github_references
    restore_github_references "acme-app"
    popd >/dev/null || return 1

    assert_file_contains "${tmpdir}/README.md" "https://github.com/${cases[i + 2]}"
    assert_file_contains "${tmpdir}/README.md" "--repo ${cases[i + 2]}"
    assert_file_contains "${tmpdir}/README.md" "composer require yournamespace/yourproject"
  done
}

@test "docker_image_ref adds the registry host for GHCR only" {
  # Registry, image name, expected reference.
  local cases=(
    "ghcr" "acme/app" "ghcr.io/acme/app"
    "ghcr" "ghcr.io/acme/app" "ghcr.io/acme/app"
    "dockerhub" "acme/app" "acme/app"
    "" "acme/app" "ghcr.io/acme/app"
  )
  local i

  for ((i = 0; i < ${#cases[@]}; i += 3)); do
    docker_registry="${cases[i]}"
    docker_image_name="${cases[i + 1]}"
    run docker_image_ref
    assert_output "${cases[i + 2]}"
  done
}

@test "parse_args --test-actions enables GitHub Actions linting" {
  parse_args --test-actions
  assert_equal "${use_test_actions}" "y"
}

@test "parse_args --no-test-actions disables GitHub Actions linting" {
  parse_args --no-test-actions
  assert_equal "${use_test_actions}" "n"
}

@test "parse_args --audit enables the security audit" {
  parse_args --audit
  assert_equal "${use_audit}" "y"
}

@test "parse_args --no-audit disables the security audit" {
  parse_args --no-audit
  assert_equal "${use_audit}" "n"
}

@test "parse_args --schedule enables scheduled builds" {
  parse_args --schedule
  assert_equal "${use_schedule}" "y"
}

@test "parse_args --no-schedule disables scheduled builds" {
  parse_args --no-schedule
  assert_equal "${use_schedule}" "n"
}

@test "parse_args --windows enables Windows in CI" {
  parse_args --windows
  assert_equal "${use_windows}" "y"
}

@test "parse_args --no-windows disables Windows in CI" {
  parse_args --no-windows
  assert_equal "${use_windows}" "n"
}

@test "parse_args --ai enables AI agents" {
  parse_args --ai
  assert_equal "${use_ai}" "y"
}

@test "parse_args --no-ai disables AI agents" {
  parse_args --no-ai
  assert_equal "${use_ai}" "n"
}

@test "parse_args --keep preserves the script" {
  parse_args --keep
  assert_equal "${remove_self}" "n"
}

@test "parse_args --yes disables interactive mode" {
  parse_args --yes
  assert_equal "${interactive}" "0"
}

@test "parse_args --ref sets the bootstrap ref" {
  parse_args --ref=1.2.3
  assert_equal "${archive_ref}" "1.2.3"
}

@test "parse_args fails on conflicting PHP sub-modes" {
  run parse_args --php-command --php-script
  assert_failure
  assert_output_contains "cannot be used together"
}

@test "parse_args fails on an unknown option" {
  run parse_args --unknown
  assert_failure
  assert_output_contains "Unknown option"
}

@test "parse_args prints usage for --help" {
  run parse_args --help
  assert_success
  assert_output_contains "Usage: ./install.sh"
}

@test "parse_args prints the version for --version" {
  run parse_args --version
  assert_success
  assert_output "dev"
}

@test "require_identity fails when identity is missing" {
  run require_identity
  assert_failure
  assert_output_contains "Missing required option"
}

@test "collect_noninteractive requires a license" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe"
  run collect_noninteractive
  assert_failure
  assert_output_contains "Error: Missing required option(s) in non-interactive mode: --license"
}

@test "collect_noninteractive prints the license in the summary" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=mit
  run collect_noninteractive
  assert_success
  assert_output_contains "License                          : MIT"
}

@test "normalize_inputs canonicalizes identity values" {
  namespace="Acme App"
  project="Acme App"
  author="Jane Doe"
  normalize_inputs
  assert_equal "${namespace}" "AcmeApp"
  assert_equal "${project}" "acme-app"
  assert_equal "${project_pascalcase}" "AcmeApp"
}

@test "resolve_php_namespace derives the PHP namespace from the namespace and name" {
  namespace="Acme"
  project_pascalcase="HttpClient"
  use_php="y"
  resolve_php_namespace
  assert_equal "${php_namespace}" 'Acme\HttpClient'
}

@test "resolve_php_namespace keeps an explicit PHP namespace" {
  local value

  for value in 'AcmeApp\App' $'AcmeApp\\App\\'; do
    parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=MIT --php --php-namespace="${value}"
    resolve_php_namespace
    assert_equal "${php_namespace}" 'AcmeApp\App'
  done
}

@test "resolve_php_namespace rejects an invalid PHP namespace" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=MIT --php --php-namespace='Acme/HttpClient'
  run resolve_php_namespace
  assert_failure
  assert_output_contains "PHP namespace must be segments separated by single backslashes"
}

@test "the reserved word 'namespace' is rejected only with PHP" {
  parse_args --namespace=Namespace --name=tool --author="Jane Doe" --license=MIT
  run collect_noninteractive
  assert_failure
  assert_output_contains "PHP namespace cannot start with the reserved word 'namespace'"

  parse_args --no-php
  run collect_noninteractive
  assert_success
}

@test "process_internal replaces the PHP namespace in PHP and JSON files" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_internal_php_namespace"
  local value

  for value in 'Acme' 'Acme\HttpClient' 'YourNamespace\yourproject'; do
    rm -Rf "${tmpdir}"
    mkdir -p "${tmpdir}"
    printf '# /.editorconfig   export-ignore\n' >"${tmpdir}/.gitattributes"
    printf '%s\n' 'namespace YourNamespace\YourProject\Command;' >"${tmpdir}/Command.php"
    printf '%s\n' '"YourNamespace\\YourProject\\Tests\\": "tests/phpunit"' >"${tmpdir}/composer.json"

    pushd "${tmpdir}" >/dev/null || return 1
    process_internal "Acme" "http-client" "Jane Doe" "HttpClient" "${value}"
    popd >/dev/null || return 1

    assert_equal "$(cat "${tmpdir}/Command.php")" "namespace ${value}\\Command;"

    assert_equal "$(cat "${tmpdir}/composer.json")" "\"${value/\\/\\\\}\\\\Tests\\\\\": \"tests/phpunit\""
  done
}

@test "collect_noninteractive shows the PHP namespace only with PHP" {
  parse_args --namespace=Acme --name=http-client --author="Jane Doe" --license=MIT
  run collect_noninteractive
  assert_success
  assert_output_contains '  PHP namespace                  : Acme\HttpClient'

  parse_args --no-php
  run collect_noninteractive
  assert_success
  assert_output_not_contains "PHP namespace"
}

@test "collect_noninteractive applies defaults and prints a summary" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "Summary"
  assert_output_contains "AcmeApp"
  assert_output_contains "acme-app"
}

@test "collect_noninteractive keeps the NodeJS script in JavaScript by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use TypeScript                 : n"
}

@test "collect_noninteractive selects TypeScript on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --nodejs-typescript
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use TypeScript                 : y"
}

@test "collect_noninteractive drops TypeScript without NodeJS" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-nodejs --nodejs-typescript
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use TypeScript                 : n"
}

@test "collect_noninteractive keeps the NodeJS project an application by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "  Is it a library                : n"
}

@test "collect_noninteractive selects the NodeJS library on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --nodejs-library
  run collect_noninteractive
  assert_success
  assert_output_contains "  Is it a library                : y"
}

@test "collect_noninteractive drops the NodeJS library without NodeJS" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-nodejs --nodejs-library
  run collect_noninteractive
  assert_success
  assert_output_contains "Use NodeJS                       : n"
  assert_output_contains "  Is it a library                : n"
}

@test "collect_noninteractive honors the script sub-mode" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --php-script
  run collect_noninteractive
  assert_success
  assert_output_contains "Use simple script              : y"
}

@test "collect_noninteractive falls back to the script when only the command app is declined" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-php-command
  run collect_noninteractive
  assert_success
  assert_output_contains "Use CLI command app            : n"
  assert_output_contains "Use simple script              : y"
  assert_output_contains "Simple script name           : acme-app"
}

@test "collect_noninteractive keeps the command app when only the script is declined" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-php-script
  run collect_noninteractive
  assert_success
  assert_output_contains "Use CLI command app            : y"
  assert_output_contains "Use simple script              : n"
}

@test "collect_noninteractive selects the library when both entry points are declined" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-php-command --no-php-script
  run collect_noninteractive
  assert_success
  assert_output_contains "Use PHP                          : y"
  assert_output_contains "Use CLI command app            : n"
  assert_output_contains "CLI command name             : <unset>"
  assert_output_contains "Build PHAR                   : n"
  assert_output_contains "Use simple script              : n"
}

@test "collect_noninteractive keeps mutation testing off by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use mutation testing           : n"
}

@test "collect_noninteractive enables mutation testing for the command app and the library" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --php-mutation
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use mutation testing           : y"

  parse_args --no-php-command --no-php-script
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use mutation testing           : y"
}

@test "collect_noninteractive drops mutation testing without PHP classes" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --php-mutation --php-script
  run collect_noninteractive
  assert_success
  assert_output_contains "Use simple script              : y"
  assert_output_contains "  Use mutation testing           : n"

  parse_args --no-php
  run collect_noninteractive
  assert_success
  assert_output_contains "  Use mutation testing           : n"
}

@test "collect_noninteractive disables features on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-php --docker
  run collect_noninteractive
  assert_success
  assert_output_contains "Use PHP                          : n"
  assert_output_contains "Use Docker                       : y"
  assert_output_contains "Docker registry                : ghcr"
  assert_output_contains "Docker image name              : acmeapp/acme-app"
}

@test "collect_noninteractive keeps GitHub Actions linting off by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "Use GitHub Actions linting       : n"
}

@test "collect_noninteractive enables GitHub Actions linting on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --test-actions
  run collect_noninteractive
  assert_success
  assert_output_contains "Use GitHub Actions linting       : y"
}

@test "collect_noninteractive keeps the security audit on by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "Use security audit               : y"
}

@test "collect_noninteractive disables the security audit on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-audit
  run collect_noninteractive
  assert_success
  assert_output_contains "Use security audit               : n"
}

@test "collect_noninteractive keeps scheduled builds on by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "Use scheduled builds             : y"
}

@test "collect_noninteractive disables scheduled builds on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-schedule
  run collect_noninteractive
  assert_success
  assert_output_contains "Use scheduled builds             : n"
}

@test "collect_noninteractive keeps Windows in CI off by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "Use Windows in CI                : n"
}

@test "collect_noninteractive enables Windows in CI on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --windows
  run collect_noninteractive
  assert_success
  assert_output_contains "Use Windows in CI                : y"
}

@test "collect_noninteractive keeps AI agents on by default" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later
  run collect_noninteractive
  assert_success
  assert_output_contains "Use AI agents                    : y"
}

@test "collect_noninteractive disables AI agents on request" {
  parse_args --namespace=AcmeApp --name=acme-app --author="Jane Doe" --license=GPL-3.0-or-later --no-ai
  run collect_noninteractive
  assert_success
  assert_output_contains "Use AI agents                    : n"
}

create_claude_settings() {
  mkdir -p "${1}/.claude"
  cat >"${1}/.claude/settings.json" <<'SETTINGS'
{
  "permissions": {
    "allow": [
      "Bash(composer install)",
      "Bash(composer lint)",
      "Bash(composer lint-fix)",
      "Bash(composer test)",
      "Bash(composer test-coverage)",
      "Bash(composer test-mutation)",
      "Bash(./vendor/bin/phpcs:*)",
      "Bash(./vendor/bin/phpcbf:*)",
      "Bash(./vendor/bin/phpstan:*)",
      "Bash(./vendor/bin/rector:*)",
      "Bash(./vendor/bin/phpunit:*)",
      "Bash(./tests/bats/node_modules/bats/bin/bats:*)",
      "Bash(npm install)",
      "Bash(npm run lint)",
      "Bash(npm run lint-fix)",
      "Bash(npm run test)",
      "Bash(npm run test-coverage)",
      "Bash(npm start)",
      "Bash(npm run build)",
      "Bash(npm run spellcheck)",
      "Bash(docker build -t yournamespace/yourdockerimage .)",
      "Bash(docker run --rm yournamespace/yourdockerimage)",
      "Bash(docker run --rm -i hadolint/hadolint:v2.15.1@sha256:32dac94127fd60b7b7e3fbfc65e1383b9b5e25c9bfd7b8536de7a539fe68a12d:*)"
    ]
  }
}
SETTINGS
}

@test "process_claude_settings keeps every rule when all features are selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_all"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="y"
  use_php_mutation="y"
  use_shell="y"
  use_nodejs="y"
  use_docs="y"
  use_docker="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(composer test)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(composer test-mutation)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" "bats:"
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm install)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run lint)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run build)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(docker build '
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(docker run '
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(docker run --rm -i hadolint/hadolint:v2.15.1@sha256:32dac94127fd60b7b7e3fbfc65e1383b9b5e25c9bfd7b8536de7a539fe68a12d:*)"'
}

@test "process_claude_settings removes PHP rules when PHP is not selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_no_php"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="n"
  use_shell="y"
  use_nodejs="y"
  use_docs="y"
  use_docker="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(composer '
  assert_file_not_contains "${tmpdir}/.claude/settings.json" "phpstan:"
  assert_file_not_contains "${tmpdir}/.claude/settings.json" "phpunit:"
  assert_file_contains "${tmpdir}/.claude/settings.json" "bats:"
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm install)"'
}

@test "process_claude_settings removes the bats rule when shell is not selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_no_shell"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="y"
  use_shell="n"
  use_nodejs="y"
  use_docs="y"
  use_docker="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/.claude/settings.json" "bats:"
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(composer test)"'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" 'test-mutation'
}

@test "process_claude_settings removes Docker rules when Docker is not selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_no_docker"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="y"
  use_shell="y"
  use_nodejs="y"
  use_docs="y"
  use_docker="n"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(docker '
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm install)"'
}

@test "process_claude_settings keeps the docs npm rules when docs is selected without NodeJS" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_docs_npm"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="y"
  use_shell="y"
  use_nodejs="n"
  use_docs="y"
  use_docker="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm install)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run build)"'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run lint'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run test'
}

@test "process_claude_settings keeps the NodeJS npm rules when NodeJS is selected without docs" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_nodejs_npm"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="y"
  use_shell="y"
  use_nodejs="y"
  use_docs="n"
  use_docker="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm install)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run lint)"'
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run test-coverage)"'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm start)"'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run build)"'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run spellcheck)"'
}

@test "process_claude_settings keeps the build rule for TypeScript without docs" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_typescript"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_nodejs="y"
  use_nodejs_typescript="y"
  use_docs="n"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(npm run build)"'
  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm start)"'
}

@test "process_claude_settings removes npm when neither NodeJS nor docs is selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_no_npm"
  mkdir -p "${tmpdir}"
  create_claude_settings "${tmpdir}"

  use_php="y"
  use_shell="y"
  use_nodejs="n"
  use_docs="n"
  use_docker="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_claude_settings
  popd >/dev/null || return 1

  assert_file_not_contains "${tmpdir}/.claude/settings.json" '"Bash(npm '
  assert_file_contains "${tmpdir}/.claude/settings.json" '"Bash(composer test)"'
}

@test "process_claude_settings no-ops when the settings file is absent" {
  local tmpdir="${BATS_TEST_TMPDIR}/claude_absent"
  mkdir -p "${tmpdir}"

  use_php="n"

  pushd "${tmpdir}" >/dev/null || return 1
  run process_claude_settings
  popd >/dev/null || return 1

  assert_success
  assert_file_not_exists "${tmpdir}/.claude/settings.json"
}

copy_logos() {
  local root="${BATS_TEST_DIRNAME}/../../.."

  mkdir -p "${1}/docs/static/img"
  cp "${root}/logo.svg" "${root}/logo-dark.svg" "${1}/"
  cp "${root}/docs/static/img/logo.svg" "${root}/docs/static/img/logo-dark.svg" "${1}/docs/static/img/"
}

@test "process_logo fits the font size to the name and sets the initial" {
  TEST_CASES=(
    "app" 'font-size="40"' ">A</text>"
    "yourproject" 'font-size="20"' ">Y</text>"
    "my-very-long-project-name" 'font-size="8"' ">M</text>"
    "9lives" 'font-size="36"' ">9</text>"
    "$(printf 'a%.0s' {1..221})" 'font-size="1"' ">A</text>"
  )

  local i
  for ((i = 0; i < ${#TEST_CASES[@]}; i += 3)); do
    local tmpdir="${BATS_TEST_TMPDIR}/process_logo_${i}"
    mkdir -p "${tmpdir}"
    copy_logos "${tmpdir}"

    pushd "${tmpdir}" >/dev/null || return 1
    process_logo "${TEST_CASES[i]}"
    popd >/dev/null || return 1

    assert_file_contains "${tmpdir}/logo.svg" "${TEST_CASES[i + 1]}"
    assert_file_contains "${tmpdir}/logo-dark.svg" "${TEST_CASES[i + 1]}"
    assert_file_contains "${tmpdir}/docs/static/img/logo.svg" "${TEST_CASES[i + 2]}"
    assert_file_contains "${tmpdir}/docs/static/img/logo-dark.svg" "${TEST_CASES[i + 2]}"
  done
}

@test "process_logo keeps the font size of the docs site initial" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_logo_docs_only"
  mkdir -p "${tmpdir}"
  copy_logos "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  process_logo "app"
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/docs/static/img/logo.svg" 'font-size="120"'
}

@test "process_logo succeeds without the docs site logos" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_logo_no_docs"
  mkdir -p "${tmpdir}"
  copy_logos "${tmpdir}"
  rm -rf "${tmpdir}/docs"

  pushd "${tmpdir}" >/dev/null || return 1
  run process_logo "app"
  popd >/dev/null || return 1

  assert_success
  assert_file_contains "${tmpdir}/logo.svg" 'font-size="40"'
  assert_file_not_exists "${tmpdir}/docs/static/img/logo.svg"
}

@test "process_contributing promotes the distributable CONTRIBUTING file" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_contributing"
  mkdir -p "${tmpdir}"
  echo "Contributing guide" >"${tmpdir}/CONTRIBUTING.dist.md"

  pushd "${tmpdir}" >/dev/null || return 1
  process_contributing
  popd >/dev/null || return 1

  assert_file_exists "${tmpdir}/CONTRIBUTING.md"
  assert_file_not_exists "${tmpdir}/CONTRIBUTING.dist.md"
  assert_file_contains "${tmpdir}/CONTRIBUTING.md" "Contributing guide"
}

@test "process_security replaces Scaffold's security policy with the distributable one" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_security"
  mkdir -p "${tmpdir}"
  echo "Scaffold policy" >"${tmpdir}/SECURITY.md"
  echo "Project policy" >"${tmpdir}/SECURITY.dist.md"

  pushd "${tmpdir}" >/dev/null || return 1
  process_security
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/SECURITY.dist.md"
  assert_file_contains "${tmpdir}/SECURITY.md" "Project policy"
  assert_file_not_contains "${tmpdir}/SECURITY.md" "Scaffold policy"
}

@test "process_releasing replaces Scaffold's release guide with the distributable one" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_releasing"
  mkdir -p "${tmpdir}"
  echo "Scaffold release guide" >"${tmpdir}/RELEASING.md"
  echo "Project release guide" >"${tmpdir}/RELEASING.dist.md"

  pushd "${tmpdir}" >/dev/null || return 1
  process_releasing
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/RELEASING.dist.md"
  assert_file_contains "${tmpdir}/RELEASING.md" "Project release guide"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Scaffold release guide"
}

create_releasing_dist() {
  cat >"${1}/RELEASING.dist.md" <<'RELEASING'
Intro
[//]: # (#;< NODEJS)
Run npm version
[//]: # (#;> NODEJS)
[//]: # (#;< !NODEJS)
[//]: # (#;< RELEASE_SIGNING)
Push the tag
[//]: # (#;> RELEASE_SIGNING)
[//]: # (#;< !RELEASE_SIGNING)
Click Publish release
[//]: # (#;> !RELEASE_SIGNING)
[//]: # (#;> !NODEJS)
Outro
RELEASING
}

@test "process_project keeps only the Node.js release steps when Node.js is selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_nodejs"
  mkdir -p "${tmpdir}"
  printf '# /.editorconfig   export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  create_releasing_dist "${tmpdir}"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_nodejs="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/RELEASING.dist.md"
  assert_file_contains "${tmpdir}/RELEASING.md" "Run npm version"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Click Publish release"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Push the tag"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "#;"
  assert_file_contains "${tmpdir}/RELEASING.md" "Outro"
}

@test "process_project keeps only the Node.js release steps for a Node.js library" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_nodejs_library"
  mkdir -p "${tmpdir}"
  printf '# /.editorconfig   export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  echo '{}' >"${tmpdir}/package-lock.json"
  create_releasing_dist "${tmpdir}"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_nodejs="y"
  use_nodejs_library="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/package-lock.json"
  assert_file_contains "${tmpdir}/RELEASING.md" "Run npm version"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Click Publish release"
}

@test "process_project keeps only the Releases page steps when Node.js is not selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_no_nodejs"
  mkdir -p "${tmpdir}"
  printf '# /.editorconfig   export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  create_releasing_dist "${tmpdir}"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_nodejs="n"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/RELEASING.dist.md"
  assert_file_contains "${tmpdir}/RELEASING.md" "Click Publish release"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Run npm version"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Push the tag"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "#;"
  assert_file_contains "${tmpdir}/RELEASING.md" "Outro"
}

@test "process_project keeps only the tag push steps for a PHP script release without Node.js" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_php_script"
  create_release_project "${tmpdir}"
  create_releasing_dist "${tmpdir}"

  use_nodejs="n"
  use_php_command="n"
  use_php_script="y"
  php_script_name="acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/RELEASING.md" "Push the tag"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Click Publish release"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "#;"
}

@test "process_project keeps only the tag push steps for a PHAR release without Node.js" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_phar"
  create_release_project "${tmpdir}"
  create_releasing_dist "${tmpdir}"

  use_nodejs="n"
  use_php_command="y"
  use_php_command_build="y"
  php_command_name="acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/RELEASING.md" "Push the tag"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Click Publish release"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "#;"
}

@test "process_project keeps only the tag push steps for a Shell release without PHP or Node.js" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_shell"
  mkdir -p "${tmpdir}/.github/workflows"
  printf '# /.editorconfig   export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  echo "#!/usr/bin/env bash" >"${tmpdir}/shell-command.sh"
  touch "${tmpdir}/.github/workflows/release-shell.yml"
  create_releasing_dist "${tmpdir}"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_php="n"
  use_nodejs="n"
  use_shell="y"
  shell_command_name="acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_exists "${tmpdir}/.github/workflows/release-shell.yml"
  assert_file_exists "${tmpdir}/acme-app.sh"
  assert_file_contains "${tmpdir}/RELEASING.md" "Push the tag"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Click Publish release"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "#;"
}

@test "process_project keeps only the Releases page steps for a command app without a PHAR" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_releasing_no_phar"
  create_release_project "${tmpdir}"
  create_releasing_dist "${tmpdir}"

  use_nodejs="n"
  use_php_command="y"
  use_php_command_build="n"
  php_command_name="acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/RELEASING.md" "Click Publish release"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "Push the tag"
  assert_file_not_contains "${tmpdir}/RELEASING.md" "#;"
}

@test "process_project runs the full flow and promotes the dist docs" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project"
  mkdir -p "${tmpdir}"
  printf '# /.editorconfig   export-ignore\n# /docs            export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  echo "Contributing dist content" >"${tmpdir}/CONTRIBUTING.dist.md"
  echo "Scaffold policy" >"${tmpdir}/SECURITY.md"
  echo "Security dist content" >"${tmpdir}/SECURITY.dist.md"
  echo "Scaffold release guide" >"${tmpdir}/RELEASING.md"
  echo "Releasing dist content" >"${tmpdir}/RELEASING.dist.md"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_exists "${tmpdir}/README.md"
  assert_file_not_exists "${tmpdir}/README.dist.md"
  assert_file_exists "${tmpdir}/CONTRIBUTING.md"
  assert_file_not_exists "${tmpdir}/CONTRIBUTING.dist.md"
  assert_file_contains "${tmpdir}/SECURITY.md" "Security dist content"
  assert_file_not_exists "${tmpdir}/SECURITY.dist.md"
  assert_file_contains "${tmpdir}/RELEASING.md" "Releasing dist content"
  assert_file_not_exists "${tmpdir}/RELEASING.dist.md"
}

@test "process_project keeps the audit workflow when the audit is selected" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_audit"
  mkdir -p "${tmpdir}"
  printf '# /.editorconfig   export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  create_audit_workflow "${tmpdir}"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_audit="y"
  use_nodejs="n"
  use_docs="n"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_exists "${tmpdir}/.github/workflows/audit.yml"
  assert_file_contains "${tmpdir}/.github/workflows/audit.yml" "languages: actions"
  assert_file_not_contains "${tmpdir}/.github/workflows/audit.yml" "javascript-typescript"
}

@test "process_project applies a custom Docker image name only to Docker references" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_docker"
  mkdir -p "${tmpdir}/.github/workflows"
  printf '# /.editorconfig   export-ignore\n# /docs            export-ignore\n' >"${tmpdir}/.gitattributes"
  printf 'docker pull yournamespace/yourdockerimage\ncomposer require yournamespace/yourproject\n' >"${tmpdir}/README.dist.md"
  echo "Contributing dist content" >"${tmpdir}/CONTRIBUTING.dist.md"
  echo '{"name": "yournamespace/yourproject"}' >"${tmpdir}/package-meta.json"
  echo "tags: yournamespace/yourdockerimage:test" >"${tmpdir}/.github/workflows/test-docker.yml"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_docker="y"
  docker_registry="dockerhub"
  docker_image_name="acme/api-image"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.github/workflows/test-docker.yml" "tags: acme/api-image:test"
  assert_file_contains "${tmpdir}/README.md" "docker pull acme/api-image"
  assert_file_contains "${tmpdir}/README.md" "composer require acmeapp/acme-app"
  assert_file_contains "${tmpdir}/package-meta.json" '"name": "acmeapp/acme-app"'
  assert_file_not_contains "${tmpdir}/package-meta.json" "acme/api-image"
}

@test "process_license writes the selected license to every file" {
  local root="${PWD}"
  local tmpdir
  local year
  local i
  local file
  year="$(date +%Y)"

  # License, npm license, expected line in 'LICENSE'.
  local cases=(
    "GPL-3.0-or-later" "GPL-3.0-or-later" "Template license"
    "MIT" "MIT" "Copyright (c) ${year} Your Name"
    "Apache-2.0" "Apache-2.0" "Apache License"
    "BSD-3-Clause" "BSD-3-Clause" "Copyright (c) ${year}, Your Name"
    "proprietary" "UNLICENSED" "Copyright (c) ${year} Your Name. All rights reserved."
  )

  for ((i = 0; i < ${#cases[@]}; i += 3)); do
    tmpdir="${BATS_TEST_TMPDIR}/process_license_${i}"
    mkdir -p "${tmpdir}/tests/bats" "${tmpdir}/.scaffold"
    cp -R "${root}/.scaffold/licenses" "${tmpdir}/.scaffold/licenses"
    echo "Template license" >"${tmpdir}/LICENSE"
    printf 'keep\n[//]: # (#;< LICENSE_BADGE)\nbadge\n[//]: # (#;> LICENSE_BADGE)\n' >"${tmpdir}/README.md"

    for file in composer.json package.json tests/bats/package.json; do
      printf '{\n    "license": "GPL-3.0-or-later",\n    "type": "library"\n}\n' >"${tmpdir}/${file}"
    done

    for file in package-lock.json tests/bats/package-lock.json; do
      printf '{\n    "packages": {\n        "": {\n            "license": "GPL-3.0-or-later"\n        },\n        "node_modules/dep": {\n            "license": "ISC"\n        }\n    }\n}\n' >"${tmpdir}/${file}"
    done

    license="${cases[i]}"
    pushd "${tmpdir}" >/dev/null || return 1
    process_license
    popd >/dev/null || return 1

    assert_file_contains "${tmpdir}/LICENSE" "${cases[i + 2]}"
    assert_file_not_contains "${tmpdir}/LICENSE" "[year]"
    assert_file_contains "${tmpdir}/composer.json" "\"license\": \"${cases[i]}\","

    for file in package.json tests/bats/package.json; do
      assert_file_contains "${tmpdir}/${file}" "\"license\": \"${cases[i + 1]}\","
    done

    for file in package-lock.json tests/bats/package-lock.json; do
      assert_file_contains "${tmpdir}/${file}" "\"license\": \"${cases[i + 1]}\""
      assert_file_contains "${tmpdir}/${file}" '"license": "ISC"'
    done

    assert_file_contains "${tmpdir}/README.md" "keep"
    if [ "${license}" = "proprietary" ]; then
      assert_file_not_contains "${tmpdir}/README.md" "badge"
    else
      assert_file_contains "${tmpdir}/README.md" "badge"
    fi
  done
}

@test "process_license skips the manifests a project does not have" {
  local root="${PWD}"
  local tmpdir="${BATS_TEST_TMPDIR}/process_license_no_manifests"
  mkdir -p "${tmpdir}/.scaffold"
  cp -R "${root}/.scaffold/licenses" "${tmpdir}/.scaffold/licenses"

  license="MIT"
  pushd "${tmpdir}" >/dev/null || return 1
  process_license
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/LICENSE" "MIT License"
  assert_file_not_exists "${tmpdir}/composer.json"
  assert_file_not_exists "${tmpdir}/package.json"
  assert_file_not_exists "${tmpdir}/package-lock.json"
}

@test "process_docker_registry keeps only the selected registry" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_docker_registry"
  local workflow="${tmpdir}/.github/workflows/test-docker.yml"
  local registry

  for registry in ghcr dockerhub; do
    mkdir -p "${tmpdir}/.github/workflows"
    printf '      # yamllint disable-line #;< REGISTRY_GHCR\n      registry: ghcr.io\n      # yamllint disable-line #;> REGISTRY_GHCR\n      # yamllint disable-line #;< REGISTRY_DOCKERHUB\n      username: DOCKER_USER\n      # yamllint disable-line #;> REGISTRY_DOCKERHUB\n' >"${workflow}"

    docker_registry="${registry}"
    pushd "${tmpdir}" >/dev/null || return 1
    process_docker_registry
    popd >/dev/null || return 1

    if [ "${registry}" = "ghcr" ]; then
      assert_file_contains "${workflow}" "registry: ghcr.io"
      assert_file_not_contains "${workflow}" "DOCKER_USER"
    else
      assert_file_contains "${workflow}" "DOCKER_USER"
      assert_file_not_contains "${workflow}" "ghcr.io"
    fi
  done
}

@test "remove_docker removes the registry blocks" {
  local tmpdir="${BATS_TEST_TMPDIR}/remove_docker_registry"
  mkdir -p "${tmpdir}"
  printf 'keep\n[//]: # (#;< REGISTRY_GHCR)\nghcr\n[//]: # (#;> REGISTRY_GHCR)\n[//]: # (#;< REGISTRY_DOCKERHUB)\nhub\n[//]: # (#;> REGISTRY_DOCKERHUB)\n' >"${tmpdir}/NOTES.md"

  pushd "${tmpdir}" >/dev/null || return 1
  remove_docker
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/NOTES.md" "keep"
  assert_file_not_contains "${tmpdir}/NOTES.md" "ghcr"
  assert_file_not_contains "${tmpdir}/NOTES.md" "hub"
}

@test "process_project prefixes the GHCR host on Docker references" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_docker_ghcr"
  mkdir -p "${tmpdir}/.github/workflows"
  printf '# /.editorconfig   export-ignore\n# /docs            export-ignore\n' >"${tmpdir}/.gitattributes"
  printf 'docker pull yournamespace/yourdockerimage\ncomposer require yournamespace/yourproject\n' >"${tmpdir}/README.dist.md"
  echo "Contributing dist content" >"${tmpdir}/CONTRIBUTING.dist.md"
  echo "tags: yournamespace/yourdockerimage:test" >"${tmpdir}/.github/workflows/test-docker.yml"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_docker="y"
  docker_registry="ghcr"
  docker_image_name="acmeapp/acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_contains "${tmpdir}/.github/workflows/test-docker.yml" "tags: ghcr.io/acmeapp/acme-app:test"
  assert_file_contains "${tmpdir}/README.md" "docker pull ghcr.io/acmeapp/acme-app"
  assert_file_contains "${tmpdir}/README.md" "composer require acmeapp/acme-app"
}

@test "process_project scaffolds a class library when both entry points are declined" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_library"
  mkdir -p "${tmpdir}/src/Command"
  mkdir -p "${tmpdir}/tests/phpunit/Unit"
  printf '# /.editorconfig   export-ignore\n# /docs            export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  echo "Contributing dist content" >"${tmpdir}/CONTRIBUTING.dist.md"
  create_composer_json "${tmpdir}"
  create_renovate_json "${tmpdir}"
  mkdir -p "${tmpdir}/bin"
  echo "<?php // command" >"${tmpdir}/bin/php-command"
  echo "<?php // script" >"${tmpdir}/php-script"
  echo "<?php // library" >"${tmpdir}/src/Example.php"
  echo "<?php // roll dice" >"${tmpdir}/src/Command/RollDiceCommand.php"
  echo "<?php // library test" >"${tmpdir}/tests/phpunit/Unit/ExampleUnitTest.php"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_php="y"
  use_php_command="n"
  use_php_script="n"
  use_renovate="y"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_dir_not_exists "${tmpdir}/bin"
  assert_file_not_exists "${tmpdir}/php-script"
  assert_dir_not_exists "${tmpdir}/src/Command"
  assert_file_exists "${tmpdir}/src/Example.php"
  assert_file_exists "${tmpdir}/tests/phpunit/Unit/ExampleUnitTest.php"
  assert_file_not_contains "${tmpdir}/composer.json" '"bin"'
  assert_file_contains "${tmpdir}/renovate.json" '"matchDepTypes": ["require"]'
}

create_release_workflow() {
  mkdir -p "${1}/.github/workflows"
  cat >"${1}/.github/workflows/release-php.yml" <<'RELEASE'
      - name: Set release version
        run: echo "Release version"
      # yamllint disable-line #;< PHP_PHAR
      - name: Build PHAR
        run: composer build

      # yamllint disable-line #;> PHP_PHAR
      - name: Create Release
        with:
          tag_name: ${{ env.RELEASE_VERSION }}
          files: |
            #;< PHP_PHAR
            ./dist/php-command.phar
            #;> PHP_PHAR
            #;< PHP_SCRIPT
            php-script
            #;> PHP_SCRIPT
RELEASE
}

create_release_project() {
  local tmpdir="${1}"
  mkdir -p "${tmpdir}"
  printf '# /.editorconfig   export-ignore\n# /docs            export-ignore\n' >"${tmpdir}/.gitattributes"
  echo "README dist content" >"${tmpdir}/README.dist.md"
  echo "Contributing dist content" >"${tmpdir}/CONTRIBUTING.dist.md"
  create_composer_json "${tmpdir}"
  create_release_workflow "${tmpdir}"
  create_zizmor_yml "${tmpdir}"
  echo '{"main": "php-command"}' >"${tmpdir}/box.json"
  mkdir -p "${tmpdir}/bin"
  echo "<?php // command" >"${tmpdir}/bin/php-command"
  echo "<?php // script" >"${tmpdir}/php-script"

  namespace="AcmeApp"
  project="acme-app"
  author="Jane Doe"
  license="GPL-3.0-or-later"
  project_pascalcase="AcmeApp"
  remove_self="n"
  use_php="y"
  # Keeps 'zizmor.yml' in the tree so the suppression entries stay assertable,
  # and keeps the Node.js entry as a control for the PHP one.
  use_test_actions="y"
  use_nodejs="y"
}

@test "process_project removes the release workflow when the command app skips the PHAR" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_no_phar"
  create_release_project "${tmpdir}"

  use_php_command="y"
  use_php_command_build="n"
  php_command_name="acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_file_not_exists "${tmpdir}/box.json"
  assert_file_exists "${tmpdir}/bin/acme-app"
  assert_file_not_exists "${tmpdir}/bin/php-command"
  assert_file_contains "${tmpdir}/composer.json" '"bin/acme-app"'
  assert_file_not_contains "${tmpdir}/composer.json" '"bin/acme-app",'
  assert_file_not_contains "${tmpdir}/composer.json" 'php-script'
  assert_file_not_exists "${tmpdir}/.github/workflows/release-php.yml"
  assert_file_not_contains "${tmpdir}/zizmor.yml" "release-php.yml"
  assert_file_contains "${tmpdir}/zizmor.yml" "release-nodejs.yml"
}

@test "process_project keeps the release workflow when the script is the release asset" {
  local tmpdir="${BATS_TEST_TMPDIR}/process_project_script_release"
  create_release_project "${tmpdir}"

  use_php_command="n"
  use_php_script="y"
  php_script_name="acme-app"

  pushd "${tmpdir}" >/dev/null || return 1
  process_project
  popd >/dev/null || return 1

  assert_dir_not_exists "${tmpdir}/bin"
  assert_file_exists "${tmpdir}/acme-app"
  assert_file_exists "${tmpdir}/.github/workflows/release-php.yml"
  assert_file_contains "${tmpdir}/.github/workflows/release-php.yml" "files:"
  assert_file_contains "${tmpdir}/.github/workflows/release-php.yml" "acme-app"
  assert_file_not_contains "${tmpdir}/.github/workflows/release-php.yml" "Build PHAR"
  assert_file_contains "${tmpdir}/zizmor.yml" "release-php.yml"
}

create_release_signing_dist() {
  printf 'Intro\n[//]: # (#;< RELEASE_SIGNING)\nSign the checksums\n[//]: # (#;> RELEASE_SIGNING)\n[//]: # (#;< !RELEASE_SIGNING)\nClick Publish release\n[//]: # (#;> !RELEASE_SIGNING)\nOutro\n' >"${1}/RELEASING.dist.md"
}

@test "remove_unused_release_signing keeps the signing notes while a release workflow signs checksums" {
  local tmpdir="${BATS_TEST_TMPDIR}/release_signing_used"
  mkdir -p "${tmpdir}/.github/workflows"

  local workflow
  for workflow in release-php.yml release-nodejs.yml release-shell.yml; do
    rm -f "${tmpdir}/.github/workflows/"release-*.yml
    touch "${tmpdir}/.github/workflows/${workflow}"
    create_release_signing_dist "${tmpdir}"

    pushd "${tmpdir}" >/dev/null || return 1
    run remove_unused_release_signing
    popd >/dev/null || return 1

    assert_success
    assert_file_contains "${tmpdir}/RELEASING.dist.md" "Sign the checksums"
    assert_file_not_contains "${tmpdir}/RELEASING.dist.md" "Click Publish release"
    assert_file_contains "${tmpdir}/RELEASING.dist.md" "Outro"
  done
}

@test "remove_unused_release_signing removes the signing notes when no release workflow signs checksums" {
  local tmpdir="${BATS_TEST_TMPDIR}/release_signing_unused"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/release-docker.yml"
  create_release_signing_dist "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run remove_unused_release_signing
  popd >/dev/null || return 1

  assert_success
  assert_file_exists "${tmpdir}/.github/workflows/release-docker.yml"
  assert_file_not_contains "${tmpdir}/RELEASING.dist.md" "Sign the checksums"
  assert_file_contains "${tmpdir}/RELEASING.dist.md" "Click Publish release"
  assert_file_contains "${tmpdir}/RELEASING.dist.md" "Outro"
}

create_release_approval_dist() {
  cat >"${1}/RELEASING.dist.md" <<'EOF'
Intro
[//]: # (#;< RELEASE_APPROVAL)
Approve the release
[//]: # (#;> RELEASE_APPROVAL)
Outro
EOF
}

@test "remove_unused_release_approval keeps the approval notes while a release workflow waits for approval" {
  local tmpdir="${BATS_TEST_TMPDIR}/release_approval_used"
  mkdir -p "${tmpdir}/.github/workflows"

  local workflow
  for workflow in release-php.yml release-nodejs.yml release-shell.yml release-docker.yml; do
    rm -f "${tmpdir}/.github/workflows/"release-*.yml
    touch "${tmpdir}/.github/workflows/${workflow}"
    create_release_approval_dist "${tmpdir}"

    pushd "${tmpdir}" >/dev/null || return 1
    run remove_unused_release_approval
    popd >/dev/null || return 1

    assert_success
    assert_file_contains "${tmpdir}/RELEASING.dist.md" "Approve the release"
    assert_file_contains "${tmpdir}/RELEASING.dist.md" "Outro"
  done
}

@test "remove_unused_release_approval removes the approval notes when no release workflow waits for approval" {
  local tmpdir="${BATS_TEST_TMPDIR}/release_approval_unused"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/release-docs.yml"
  create_release_approval_dist "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run remove_unused_release_approval
  popd >/dev/null || return 1

  assert_success
  assert_file_not_contains "${tmpdir}/RELEASING.dist.md" "Approve the release"
  assert_file_contains "${tmpdir}/RELEASING.dist.md" "Intro"
  assert_file_contains "${tmpdir}/RELEASING.dist.md" "Outro"
}

create_test_matrix_dist() {
  cat >"${1}/RELEASING.dist.md" <<'EOF'
Intro
[//]: # (#;< TEST_MATRIX)
Test every version
[//]: # (#;> TEST_MATRIX)
Outro
EOF
}

@test "remove_unused_test_matrix keeps the pre-release notes while a test workflow has a matrix" {
  local tmpdir="${BATS_TEST_TMPDIR}/test_matrix_used"
  mkdir -p "${tmpdir}/.github/workflows"

  local workflow
  for workflow in test-php.yml test-nodejs.yml test-shell.yml; do
    rm -f "${tmpdir}/.github/workflows/"test-*.yml
    touch "${tmpdir}/.github/workflows/${workflow}"
    create_test_matrix_dist "${tmpdir}"

    pushd "${tmpdir}" >/dev/null || return 1
    run remove_unused_test_matrix
    popd >/dev/null || return 1

    assert_success
    assert_file_contains "${tmpdir}/RELEASING.dist.md" "Test every version"
    assert_file_contains "${tmpdir}/RELEASING.dist.md" "Outro"
  done
}

@test "remove_unused_test_matrix removes the pre-release notes when no test workflow has a matrix" {
  local tmpdir="${BATS_TEST_TMPDIR}/test_matrix_unused"
  mkdir -p "${tmpdir}/.github/workflows"
  touch "${tmpdir}/.github/workflows/test-docker.yml"
  create_test_matrix_dist "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run remove_unused_test_matrix
  popd >/dev/null || return 1

  assert_success
  assert_file_not_contains "${tmpdir}/RELEASING.dist.md" "Test every version"
  assert_file_contains "${tmpdir}/RELEASING.dist.md" "Intro"
  assert_file_contains "${tmpdir}/RELEASING.dist.md" "Outro"
}

@test "collect_interactive declines both entry points without asking for a script name" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\ny\nn\nn\n')"

  assert_success
  assert_output_contains "Use CLI command app            : n"
  assert_output_contains "Use simple script              : n"
  assert_output_not_contains "CLI script name"
}

@test "collect_interactive asks about mutation testing for the command app" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\ny\ny\n\ny\ny\nn\nn\n')"

  assert_success
  assert_output_contains "  Use CLI command app            : y"
  assert_output_contains "  Use mutation testing           : y"
  assert_output_contains "Use NodeJS                       : n"
  assert_output_contains './install.sh --namespace=AcmeApp --name=acme-app --author=Jane\ Doe --license=GPL-3.0-or-later --php-mutation --no-nodejs --no-shell'
}

@test "collect_interactive asks about mutation testing for the library" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\ny\nn\nn\ny\nn\nn\n')"

  assert_success
  assert_output_contains "  Use mutation testing           : y"
  assert_output_contains "Use NodeJS                       : n"
  assert_output_contains './install.sh --namespace=AcmeApp --name=acme-app --author=Jane\ Doe --license=GPL-3.0-or-later --no-php-command --no-php-script --php-mutation --no-nodejs --no-shell'
}

@test "collect_interactive skips the mutation testing question for the script" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\ny\nn\ny\n\nn\nn\n')"

  assert_success
  assert_output_contains "  Use simple script              : y"
  assert_output_contains "  Use mutation testing           : n"
  assert_output_contains "Use NodeJS                       : n"
  assert_output_contains "Use Shell                        : n"
}

@test "collect_interactive shows the PHP features as declined without PHP" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\nn\nn\nn\n')"

  assert_success
  assert_output_contains "Use PHP                          : n"
  assert_output_contains "Use CLI command app            : n"
  assert_output_contains "Build PHAR                   : n"
  assert_output_contains "Use simple script              : n"
}

@test "collect_interactive asks whether the NodeJS project is a library" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\nn\ny\nn\ny\nn\n')"

  assert_success
  assert_output_contains "Use NodeJS                       : y"
  assert_output_contains "  Use TypeScript                 : n"
  assert_output_contains "  Is it a library                : y"
  assert_output_contains "Use Shell                        : n"
  assert_output_contains './install.sh --namespace=AcmeApp --name=acme-app --author=Jane\ Doe --license=GPL-3.0-or-later --no-php --nodejs-library --no-shell'
}

@test "collect_interactive asks whether to use TypeScript" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\nn\ny\ny\nn\nn\n')"

  assert_success
  assert_output_contains "  Use TypeScript                 : y"
  assert_output_contains "  Is it a library                : n"
  assert_output_contains './install.sh --namespace=AcmeApp --name=acme-app --author=Jane\ Doe --license=GPL-3.0-or-later --no-php --nodejs-typescript --no-shell'
}

@test "collect_interactive skips the NodeJS library question without NodeJS" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\nn\nn\nn\n')"

  assert_success
  assert_output_contains "Use NodeJS                       : n"
  assert_output_contains "  Is it a library                : n"
  assert_output_contains "Use Shell                        : n"
}

@test "collect_interactive asks for the license" {
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\nWTFPL\nbsd-3-clause\n')"
  assert_success
  assert_output_contains "License                          : BSD-3-Clause"
  assert_output_contains './install.sh --namespace=AcmeApp --name=acme-app --author=Jane\ Doe --license=BSD-3-Clause'
}

@test "collect_interactive publishes Docker images to GHCR by default" {
  local tmpdir="${BATS_TEST_TMPDIR}/collect_interactive_docker_ghcr"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\nn\nn\nn\ny\n\n\n')"
  popd >/dev/null || return 1

  assert_success
  assert_output_contains "Use Docker                       : y"
  assert_output_contains "  Docker registry                : ghcr"
  assert_output_contains "  Docker image name              : acmeapp/acme-app"
  assert_output_contains './install.sh --namespace=AcmeApp --name=acme-app --author=Jane\ Doe --license=GPL-3.0-or-later --no-php --no-nodejs --no-shell --docker'
}

@test "collect_interactive asks for the Docker registry and image name" {
  local tmpdir="${BATS_TEST_TMPDIR}/collect_interactive_docker_hub"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run collect_interactive <<<"$(printf 'AcmeApp\nacme-app\nJane Doe\n\nn\nn\nn\ny\ndockerhub\nacme/api-image\n')"
  popd >/dev/null || return 1

  assert_success
  assert_output_contains "  Docker registry                : dockerhub"
  assert_output_contains "  Docker image name              : acme/api-image"
  assert_output_contains "--docker-image-name=acme/api-image --docker-registry=dockerhub"
}

@test "template_present detects the .scaffold directory" {
  local tmpdir="${BATS_TEST_TMPDIR}/template_present"
  mkdir -p "${tmpdir}/.scaffold"

  pushd "${tmpdir}" >/dev/null || return 1
  run template_present
  popd >/dev/null || return 1

  assert_success
}

@test "template_present fails when .scaffold is absent" {
  local tmpdir="${BATS_TEST_TMPDIR}/template_absent"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run template_present
  popd >/dev/null || return 1

  assert_failure
}

@test "dir_is_empty is true for an empty directory" {
  local tmpdir="${BATS_TEST_TMPDIR}/empty"
  mkdir -p "${tmpdir}"

  pushd "${tmpdir}" >/dev/null || return 1
  run dir_is_empty
  popd >/dev/null || return 1

  assert_success
}

@test "dir_is_empty is false when a dotfile is present" {
  local tmpdir="${BATS_TEST_TMPDIR}/dotfile"
  mkdir -p "${tmpdir}"
  touch "${tmpdir}/.hidden"

  pushd "${tmpdir}" >/dev/null || return 1
  run dir_is_empty
  popd >/dev/null || return 1

  assert_failure
}

@test "resolve_archive_url prefers SCAFFOLD_ARCHIVE_URL" {
  SCAFFOLD_ARCHIVE_URL="file:///tmp/local.tar.gz"
  archive_ref="1.2.3"
  run resolve_archive_url
  assert_success
  assert_output "file:///tmp/local.tar.gz"
}

@test "resolve_archive_url builds an archive URL from --ref" {
  SCAFFOLD_ARCHIVE_URL=""
  archive_ref="feature-x"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/feature-x.tar.gz"
}

@test "resolve_archive_url prefers --ref over the installer version" {
  SCAFFOLD_ARCHIVE_URL=""
  SCAFFOLD_VERSION="9.9.9"
  archive_ref="feature-x"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/feature-x.tar.gz"
}

@test "resolve_archive_url names the tag of a version --ref" {
  SCAFFOLD_ARCHIVE_URL=""
  archive_ref="1.2.3"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/refs/tags/1.2.3.tar.gz"
}

@test "resolve_archive_url names the tag of a prerelease --ref" {
  SCAFFOLD_ARCHIVE_URL=""
  archive_ref="1.2.3-rc.1"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/refs/tags/1.2.3-rc.1.tar.gz"
}

@test "resolve_archive_url keeps a commit --ref bare" {
  SCAFFOLD_ARCHIVE_URL=""
  archive_ref="0123456789abcdef0123456789abcdef01234567"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/0123456789abcdef0123456789abcdef01234567.tar.gz"
}

@test "resolve_archive_url keeps a near-version branch --ref bare" {
  SCAFFOLD_ARCHIVE_URL=""
  archive_ref="1.2"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/1.2.tar.gz"
}

@test "resolve_archive_url prefers --ref over the installer commit" {
  SCAFFOLD_ARCHIVE_URL=""
  SCAFFOLD_VERSION="9.9.9"
  SCAFFOLD_COMMIT="0123456789abcdef0123456789abcdef01234567"
  archive_ref="feature-x"
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/feature-x.tar.gz"
}

@test "resolve_archive_url uses the commit of a release installer" {
  SCAFFOLD_ARCHIVE_URL=""
  SCAFFOLD_VERSION="9.9.9"
  SCAFFOLD_COMMIT="0123456789abcdef0123456789abcdef01234567"
  archive_ref=""
  curl() {
    echo "curl must not be called" >&2
    return 1
  }
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/0123456789abcdef0123456789abcdef01234567.tar.gz"
}

@test "resolve_archive_url uses the tag of a release installer with no commit" {
  SCAFFOLD_ARCHIVE_URL=""
  SCAFFOLD_VERSION="9.9.9"
  SCAFFOLD_COMMIT=""
  archive_ref=""
  curl() {
    echo "curl must not be called" >&2
    return 1
  }
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/refs/tags/9.9.9.tar.gz"
}

@test "resolve_archive_url uses main for the development installer" {
  SCAFFOLD_ARCHIVE_URL=""
  SCAFFOLD_VERSION="dev"
  archive_ref=""
  curl() {
    echo "curl must not be called" >&2
    return 1
  }
  run resolve_archive_url
  assert_success
  assert_output "https://github.com/AlexSkrypnyk/scaffold/archive/refs/heads/main.tar.gz"
}

create_template_tarball() {
  local out="${1}"
  local with_scaffold="${2:-1}"
  local with_installer="${3:-1}"
  local src="${BATS_TEST_TMPDIR}/template_src"
  rm -rf "${src}"
  mkdir -p "${src}/pkg"
  touch "${src}/pkg/composer.json"
  if [ "${with_scaffold}" = "1" ]; then
    mkdir -p "${src}/pkg/.scaffold"
    touch "${src}/pkg/.scaffold/README.md"
  fi
  if [ "${with_installer}" = "1" ]; then
    # shellcheck disable=SC2016
    echo 'echo "Installed with: $*"' >"${src}/pkg/install.sh"
  fi
  tar -czf "${out}" -C "${src}" pkg
}

@test "fetch_and_stage_template promotes a valid archive" {
  local archive="${BATS_TEST_TMPDIR}/valid.tar.gz"
  create_template_tarball "${archive}" 1

  local target="${BATS_TEST_TMPDIR}/valid_target"
  mkdir -p "${target}"

  pushd "${target}" >/dev/null || return 1
  run fetch_and_stage_template "file://${archive}"
  popd >/dev/null || return 1

  assert_success
  assert_dir_exists "${target}/.scaffold"
  assert_file_exists "${target}/composer.json"
  assert_dir_not_exists "${target}/.scaffold-bootstrap"
}

@test "fetch_and_stage_template fails on an archive without .scaffold" {
  local archive="${BATS_TEST_TMPDIR}/invalid.tar.gz"
  create_template_tarball "${archive}" 0

  local target="${BATS_TEST_TMPDIR}/invalid_target"
  mkdir -p "${target}"

  pushd "${target}" >/dev/null || return 1
  run fetch_and_stage_template "file://${archive}"
  popd >/dev/null || return 1

  assert_failure
  assert_output_contains "not a Scaffold template"
  assert_dir_not_exists "${target}/.scaffold-bootstrap"
  assert_file_not_exists "${target}/composer.json"
}

@test "fetch_and_stage_template fails on a template without install.sh" {
  local archive="${BATS_TEST_TMPDIR}/no_installer.tar.gz"
  create_template_tarball "${archive}" 1 0

  local target="${BATS_TEST_TMPDIR}/no_installer_target"
  mkdir -p "${target}"

  pushd "${target}" >/dev/null || return 1
  run fetch_and_stage_template "file://${archive}"
  popd >/dev/null || return 1

  assert_failure
  assert_output_contains "Error: the downloaded archive has no 'install.sh'. Use Scaffold 1.5.0 or later."
  assert_dir_not_exists "${target}/.scaffold-bootstrap"
  assert_dir_not_exists "${target}/.scaffold"
  assert_file_not_exists "${target}/composer.json"
}

@test "fetch_and_stage_template fails when the download fails" {
  local target="${BATS_TEST_TMPDIR}/download_fail_target"
  mkdir -p "${target}"

  pushd "${target}" >/dev/null || return 1
  run fetch_and_stage_template "file://${BATS_TEST_TMPDIR}/missing.tar.gz"
  popd >/dev/null || return 1

  assert_failure
  assert_output_contains "failed to download"
  assert_dir_not_exists "${target}/.scaffold-bootstrap"
}

@test "bootstrap_template runs install.sh of the archive with the same arguments" {
  local archive="${BATS_TEST_TMPDIR}/bootstrap.tar.gz"
  create_template_tarball "${archive}"

  local target="${BATS_TEST_TMPDIR}/bootstrap_target"
  mkdir -p "${target}"
  SCAFFOLD_ARCHIVE_URL="file://${archive}"
  interactive=0

  pushd "${target}" >/dev/null || return 1
  run bootstrap_template --name=acme-app --yes
  popd >/dev/null || return 1

  assert_success
  assert_output_contains "Downloading Scaffold from file://${archive}"
  assert_output_contains "Installed with: --name=acme-app --yes"
  assert_dir_exists "${target}/.scaffold"
}

@test "bootstrap_template fails without tar" {
  local target="${BATS_TEST_TMPDIR}/bootstrap_no_tar_target"
  mkdir -p "${target}"
  has_command() { [ "${1}" != "tar" ]; }

  pushd "${target}" >/dev/null || return 1
  run bootstrap_template
  popd >/dev/null || return 1

  assert_failure
  assert_output_contains "Error: 'tar' is required to bootstrap the template."
  assert_dir_not_exists "${target}/.scaffold-bootstrap"
}

# Set the answers that a non-interactive install with the given options ends
# up with.
resolve_answers() {
  parse_args --namespace=Acme --name=http-client --author="Jane Doe" --license=MIT "$@"
  collect_noninteractive >/dev/null
}

@test "write_answers saves the version and every answer" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  resolve_answers --docker
  template_version="2.0.0"
  template_commit=""

  write_answers

  run cat .scaffold.json
  assert_output '{
    "version": "2.0.0",
    "commit": "",
    "namespace": "Acme",
    "name": "http-client",
    "author": "Jane Doe",
    "license": "MIT",
    "php": true,
    "php-namespace": "Acme\\HttpClient",
    "php-command": true,
    "php-command-name": "http-client",
    "phar": true,
    "php-script": false,
    "php-script-name": "",
    "php-mutation": false,
    "nodejs": true,
    "nodejs-typescript": false,
    "nodejs-library": false,
    "shell": true,
    "shell-command-name": "http-client",
    "docker": true,
    "docker-registry": "ghcr",
    "docker-image-name": "acme/http-client",
    "release-drafter": true,
    "pr-autoassign": true,
    "funding": true,
    "pr-template": true,
    "renovate": true,
    "docs": true,
    "test-actions": false,
    "audit": true,
    "schedule": true,
    "windows": false,
    "ai": true,
    "keep": false
}'
}

@test "write_answers leaves out the GitHub options and the token" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  export SCAFFOLD_GITHUB_TOKEN="secret-token"
  resolve_answers --github-owner=octo-org --github-repo=octo-repo --github-description="Octo description"

  write_answers

  assert_file_not_contains .scaffold.json "secret-token"
  assert_file_not_contains .scaffold.json "octo"
  assert_file_not_contains .scaffold.json "github"
}

@test "write_answers empties the answers of a feature that is off" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  resolve_answers --php-namespace='Acme\Tools' --shell-command-name=tool --docker-image-name=acme/tool --no-php --no-shell --no-docker --no-ai

  write_answers

  local key
  for key in php-namespace php-command-name php-script-name shell-command-name docker-registry docker-image-name; do
    assert_file_contains .scaffold.json "\"${key}\": \"\""
  done
}

@test "apply_answers restores every saved answer" {
  cd "${BATS_TEST_TMPDIR}" || return 1

  local cases=(
    ""
    "--no-php-command --no-php-script --php-mutation --nodejs-library --keep"
    "--php-script-name=run --shell-command-name=tool --nodejs-typescript"
    "--no-php --no-nodejs --no-shell --docker-registry=dockerhub --docker-image-name=acme/api"
    "--no-phar --no-docs --no-ai --windows --test-actions --no-audit --no-schedule"
    "--no-funding --no-renovate --no-pr-template --no-pr-autoassign --no-release-drafter"
  )
  local options

  for options in "${cases[@]}"; do
    # shellcheck disable=SC2086
    (resolve_answers ${options} && write_answers)
    cp .scaffold.json saved.json

    (
      parse_args --answers=saved.json
      apply_answers --answers=saved.json
      collect_noninteractive >/dev/null
      write_answers
    )

    run diff saved.json .scaffold.json
    assert_success
  done
}

@test "apply_answers restores special characters and tolerates another format" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  resolve_answers
  docker_image_name='a"b\c'
  use_docker="y"
  write_answers
  assert_file_contains .scaffold.json '"docker-image-name": "a\"b\\c"'

  # Tabs, CRLF line endings and escaped slashes.
  sed -e 's/^    /	/' -e 's/": /" : /' -e 's/"ghcr"/"ghcr" /' -e $'s/$/\r/' .scaffold.json >saved.json
  docker_image_name=""

  parse_args --answers=saved.json
  apply_answers --answers=saved.json
  assert_equal "${docker_image_name}" 'a"b\c'
  assert_equal "${php_namespace}" 'Acme\HttpClient'

  printf '{\n"docker-image-name": "acme\\/api"\n}\n' >slash.json
  load_answers slash.json
  assert_equal "${answers_args[0]}" "--docker-image-name=acme/api"
}

@test "apply_answers lets the options override the file" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  resolve_answers --keep --no-docs
  write_answers

  parse_args --answers=.scaffold.json --license=Apache-2.0 --docs --no-keep
  apply_answers --answers=.scaffold.json --license=Apache-2.0 --docs --no-keep
  assert_equal "${license}" "Apache-2.0"
  assert_equal "${use_docs}" "y"
  assert_equal "${remove_self}" "y"
  assert_equal "${project}" "http-client"
}

@test "apply_answers does nothing without an answers file" {
  parse_args --namespace=Acme
  run apply_answers --namespace=Acme
  assert_success
  assert_output ""
}

@test "apply_answers requires an option for each missing answer" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  resolve_answers
  write_answers
  sed -e '/"windows"/d' -e '/"audit"/d' .scaffold.json >saved.json
  use_windows=""
  use_audit=""

  run apply_answers_from saved.json
  assert_failure
  assert_output_contains "Error: saved.json has no answer for: --audit --windows"

  run apply_answers_from saved.json --no-windows
  assert_failure
  assert_output_contains "Error: saved.json has no answer for: --audit"
  assert_output_not_contains "--windows"

  run apply_answers_from saved.json --no-windows --audit
  assert_success
}

apply_answers_from() {
  local file="${1}"
  shift
  parse_args --answers="${file}" "$@"
  apply_answers --answers="${file}" "$@"
}

@test "apply_answers rejects invalid values" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  resolve_answers
  write_answers

  # Edit of the file, expected error.
  local cases=(
    's/"php": true/"php": "yes"/' "Invalid value for 'php' in saved.json: \"yes\"."
    's/"name": .*/"name": 12,/' "Invalid value for 'name' in saved.json: 12."
    's/"license": "MIT"/"license": "WTFPL"/' "Invalid value for --license: WTFPL"
    's/"docker-registry": ""/"docker-registry": "quay"/' "Invalid value for --docker-registry: quay"
  )
  local i

  for ((i = 0; i < ${#cases[@]}; i += 2)); do
    sed -e "${cases[i]}" .scaffold.json >saved.json
    run apply_answers_from saved.json
    assert_failure
    assert_output_contains "${cases[i + 1]}"
  done
}

@test "validate_custom_names accepts valid names" {
  local value

  for value in tool my-tool my_tool.php _tool 3d Tool; do
    run validate_file_name "${value}" "Shell command name"
    assert_success
  done

  for value in acme/api ghcr.io/acme/api localhost:5000/acme/api Acme/API; do
    run validate_docker_image_name "${value}"
    assert_success
  done
}

@test "invalid custom names stop the install from options and from saved answers" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  # Option, options that select its feature.
  local cases=(
    "php-command-name" ""
    "php-script-name" "--no-php-command"
    "shell-command-name" ""
    "docker-image-name" "--docker"
  )
  local i value

  for ((i = 0; i < ${#cases[@]}; i += 2)); do
    # shellcheck disable=SC2086
    (resolve_answers ${cases[i + 1]} && write_answers)

    # shellcheck disable=SC2016
    for value in '..' '.git' './tool' '../tool' 'x; id #' '$(id)' 'x)' '-x'; do
      # shellcheck disable=SC2086
      run resolve_answers ${cases[i + 1]} "--${cases[i]}=${value}"
      assert_failure
      assert_output_contains "'${value}'"

      sed -e "s|\"${cases[i]}\": .*|\"${cases[i]}\": \"${value}\",|" .scaffold.json >saved.json
      run install_from_answers saved.json
      assert_failure
      assert_output_contains "'${value}'"
    done
  done
}

install_from_answers() {
  apply_answers_from "${1}"
  collect_noninteractive
}

@test "parse_args rejects an unreadable answers file" {
  run parse_args --answers="${BATS_TEST_TMPDIR}/missing.json"
  assert_failure
  assert_output_contains "Error: Cannot read the answers file: ${BATS_TEST_TMPDIR}/missing.json"

  run parse_args --answers="${BATS_TEST_TMPDIR}"
  assert_failure
}

@test "every saved answer is an option of parse_args" {
  local entry key variable type parent

  for entry in "${ANSWERS[@]}"; do
    IFS='|' read -r key variable type parent <<<"${entry}"

    case "${type}" in
      flag | not)
        run parse_args "--${key}"
        assert_success
        run parse_args "--no-${key}"
        assert_success
        ;;
      *) assert_file_contains "${BATS_TEST_DIRNAME}/../../../install.sh" "      --${key}=" ;;
    esac
  done
}

@test "resolve_template_source reads the record of the archive" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  mkdir -p .scaffold
  local sha="0123456789abcdef0123456789abcdef01234567"

  # Recorded version, expected version, expected commit.
  local cases=(
    "2.0.0" "2.0.0" ""
    "2.0.0-rc.1" "2.0.0-rc.1" ""
    "2.0.0-7-g0123456" "dev" "${sha}"
    "2.0.0-rc.1-7-g0123456" "dev" "${sha}"
    "" "dev" "${sha}"
    "%(describe:tags)" "dev" "${sha}"
  )
  local i

  for ((i = 0; i < ${#cases[@]}; i += 3)); do
    printf 'version=%s\ncommit=%s\n' "${cases[i]}" "${sha}" >.scaffold/archive.txt
    resolve_template_source
    assert_equal "${template_version}" "${cases[i + 1]}"
    assert_equal "${template_commit}" "${cases[i + 2]}"
  done
}

@test "resolve_template_source uses the version of a release installer" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  mkdir -p .scaffold
  # shellcheck disable=SC2016
  printf 'version=$Format:%%(describe:tags)$\ncommit=$Format:%%H$\n' >.scaffold/archive.txt
  SCAFFOLD_VERSION="9.9.9"

  resolve_template_source
  assert_equal "${template_version}" "9.9.9"
  assert_equal "${template_commit}" ""
}

@test "resolve_template_source reads git only in a clone of the template" {
  local repo="${BATS_TEST_TMPDIR}/clone"
  mkdir -p "${repo}"
  cd "${repo}" || return 1
  git init -q
  git -c user.name=Test -c user.email=test@example.com -c commit.gpgsign=false commit -q --allow-empty -m "Initial."
  git remote add origin git@github.com:acme/app.git

  resolve_template_source
  assert_equal "${template_version}" "dev"
  assert_equal "${template_commit}" ""

  git remote set-url origin https://github.com/AlexSkrypnyk/scaffold.git
  resolve_template_source
  assert_equal "${template_version}" "dev"
  assert_equal "${template_commit}" "$(git rev-parse HEAD)"

  git -c tag.gpgsign=false tag 9.9.9
  resolve_template_source
  assert_equal "${template_version}" "9.9.9"
  assert_equal "${template_commit}" ""
}

@test "stamp_template_source records only the template of the installer's release" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  mkdir -p .scaffold
  SCAFFOLD_ARCHIVE_URL=""

  stamp_template_source
  assert_file_not_exists .scaffold/archive.txt

  SCAFFOLD_VERSION="9.9.9"
  stamp_template_source
  assert_file_not_exists .scaffold/archive.txt

  SCAFFOLD_COMMIT="0123456789abcdef0123456789abcdef01234567"
  archive_ref="main"
  stamp_template_source
  assert_file_not_exists .scaffold/archive.txt

  archive_ref=""
  SCAFFOLD_ARCHIVE_URL="https://example.com/archive.tar.gz"
  stamp_template_source
  assert_file_not_exists .scaffold/archive.txt

  SCAFFOLD_ARCHIVE_URL=""
  stamp_template_source
  resolve_template_source
  assert_equal "${template_version}" "9.9.9"
  assert_equal "${template_commit}" ""
}
