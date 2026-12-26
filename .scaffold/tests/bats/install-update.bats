#!/usr/bin/env bats
#
# Unit tests for the 'update' command of install.sh.
#
# Variables under test are assigned by the sourced install.sh, which shellcheck
# does not follow (SC2154). The mocks are invoked indirectly (SC2329), and each
# test runs in its own subshell (SC2030, SC2031).
# shellcheck disable=SC2030,SC2031,SC2034,SC2154,SC2329

load _helper
load "../../../install.sh"

export GIT_AUTHOR_NAME="Test" GIT_AUTHOR_EMAIL="test@example.com"
export GIT_COMMITTER_NAME="Test" GIT_COMMITTER_EMAIL="test@example.com"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="commit.gpgsign" GIT_CONFIG_VALUE_0="false"

##
# Create a project with 1 commit on a feature branch, and enter it.
#
create_project() {
  mkdir -p "${BATS_TEST_TMPDIR}/project"
  cd "${BATS_TEST_TMPDIR}/project" || return 1
  git init -q
  echo "readme" >README.md
  commit_project
  git checkout -q -b feature/update
}

commit_project() {
  git add -A
  git commit -q -m "Changed."
}

##
# Create a project and the directories of the 2 generated versions.
#
create_update() {
  create_project
  update_dir="${BATS_TEST_TMPDIR}/update"
  update_from="1.0.0"
  update_to="2.0.0"
  mkdir -p "${update_dir}/base" "${update_dir}/target"
}

##
# Write a file to the base, the target and the project. '-' leaves it out.
#
write_versions() {
  local file="${1}" dir

  shift
  for dir in "${update_dir}/base" "${update_dir}/target" .; do
    mkdir -p "$(dirname "${dir}/${file}")"
    [ "${1}" = "-" ] || printf '%b' "${1}" >"${dir}/${file}"
    shift
  done
}

@test "version_lt compares the numbers of a version" {
  local lower=("1.9.0" "1.10.0" "1.0.0" "2.0.0" "2.0.0" "2.0.1" "0.9.9" "1.0.0")
  local not_lower=("1.10.0" "1.9.0" "2.0.0" "1.9.9" "2.0.0" "2.0.0" "2.0.0" "2.0.0-rc.1" "2.0.0-rc.1" "2.0.0")
  local i

  for ((i = 0; i < ${#lower[@]}; i += 2)); do
    run version_lt "${lower[i]}" "${lower[i + 1]}"
    assert_success
  done

  for ((i = 0; i < ${#not_lower[@]}; i += 2)); do
    run version_lt "${not_lower[i]}" "${not_lower[i + 1]}"
    assert_failure
  done
}

@test "update_check_project accepts a clean feature branch" {
  create_project

  run update_check_project
  assert_success
}

@test "update_check_project needs git and tar" {
  create_project
  has_command() { [ "${1}" != "tar" ]; }

  run update_check_project
  assert_failure
  assert_output_contains "Error: 'tar' is required to update a project."
}

@test "update_check_project refuses the template" {
  create_project
  mkdir .scaffold

  run update_check_project
  assert_failure
  assert_output_contains "this directory holds the Scaffold template"
}

@test "update_check_project needs the root of a repository with a commit" {
  create_project
  mkdir -p docs
  cd docs || return 1
  run update_check_project
  assert_failure
  assert_output_contains "root directory of the project's git repository"

  mkdir -p "${BATS_TEST_TMPDIR}/empty"
  cd "${BATS_TEST_TMPDIR}/empty" || return 1
  git init -q
  run update_check_project
  assert_failure
}

@test "update_check_project needs a clean working tree, except for a dry run" {
  create_project
  echo "new" >new.txt

  run update_check_project
  assert_failure
  assert_output_contains "the working tree has uncommitted changes"

  dry_run=1
  run update_check_project
  assert_success
}

@test "update_check_project refuses the default branch and a detached HEAD" {
  create_project

  git checkout -q -b main 2>/dev/null || git checkout -q main
  run update_check_project
  assert_failure
  assert_output_contains "a branch of its own, not 'main'"

  git checkout -q -b develop
  run update_check_project
  assert_success

  git update-ref refs/remotes/origin/develop HEAD
  git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
  run update_check_project
  assert_failure
  assert_output_contains "a branch of its own, not 'develop'"

  git checkout -q --detach
  run update_check_project
  assert_failure
  assert_output_contains "a detached HEAD"
}

@test "update_resolve_from needs the version of the project" {
  run update_resolve_from
  assert_failure
  assert_output_contains "Error: pass the Scaffold version that the project was created with or last updated to"

  for archive_from in main 0123456789abcdef0123456789abcdef01234567 refs/tags/2.1.0 2.1; do
    run update_resolve_from
    assert_failure
    assert_output_contains "Error: --from takes a Scaffold release"
  done

  archive_from="2.1.0"
  update_resolve_from
  assert_equal "${update_from}" "2.1.0"
}

@test "update_resolve_to picks the target version" {
  SCAFFOLD_ARCHIVE_URL=""
  update_from="2.0.0"

  archive_ref="1.9.0"
  update_resolve_to
  assert_equal "${update_to}" "1.9.0"

  archive_ref="main"
  update_resolve_to
  assert_equal "${update_to}" ""

  archive_ref=""
  SCAFFOLD_ARCHIVE_URL="file:///archive.tar.gz"
  update_resolve_to
  assert_equal "${update_to}" ""

  SCAFFOLD_ARCHIVE_URL=""
  SCAFFOLD_VERSION="2.1.0"
  update_resolve_to
  assert_equal "${update_to}" "2.1.0"
  assert_equal "${archive_ref}" ""

  SCAFFOLD_VERSION="1.12.0"
  run update_resolve_to
  assert_failure
  assert_output_contains "the project is on Scaffold 2.0.0, which is newer than 1.12.0"
}

@test "update_resolve_to finds the latest release for the development installer" {
  SCAFFOLD_ARCHIVE_URL=""
  update_from="2.0.0"

  curl() { echo "https://github.com/AlexSkrypnyk/scaffold/releases/tag/2.3.0"; }
  update_resolve_to
  assert_equal "${update_to}" "2.3.0"
  assert_equal "${archive_ref}" "2.3.0"

  archive_ref=""
  curl() { return 22; }
  run update_resolve_to
  assert_failure
  assert_output_contains "failed to find the latest Scaffold release"
}

@test "detect_answers reads a PHP command app" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  mkdir -p src .github/workflows docs tests/bats .claude
  cat >composer.json <<'JSON'
{
    "name": "acmeapp/http-client",
    "license": "mit",
    "authors": [
        {
            "name": "Jane Doe",
            "email": "jane@example.com"
        }
    ],
    "autoload": {
        "psr-4": {
            "AcmeApp\\Tools\\": "src/"
        }
    },
    "bin": [
        "bin/client"
    ]
}
JSON
  touch box.json package.json tsconfig.json renovate.json AGENTS.md install.sh entrypoint.sh Dockerfile docs/docusaurus.config.js tool.sh
  echo "/package-lock.json" >.gitignore
  printf 'on:\n  schedule:\n' >.github/workflows/test-php.yml
  # shellcheck disable=SC2016
  printf '          tags: ghcr.io/acme/api:test\n' >.github/workflows/test-docker.yml

  detect_answers

  assert_equal "${namespace}" "AcmeApp"
  assert_equal "${project}" "http-client"
  assert_equal "${author}" "Jane Doe"
  assert_equal "${license}" "MIT"
  assert_equal "${php_namespace}" 'AcmeApp\Tools'
  assert_equal "${use_php_command}${use_php_script}${use_php_command_build}" "yny"
  assert_equal "${php_command_name}" "client"
  assert_equal "${use_nodejs}${use_nodejs_typescript}${use_nodejs_library}" "yyy"
  assert_equal "${use_shell}" "y"
  assert_equal "${shell_command_name}" "tool"
  assert_equal "${use_docker}" "y"
  assert_equal "${docker_registry}" "ghcr"
  assert_equal "${docker_image_name}" "acme/api"
  assert_equal "${use_schedule}${use_windows}${use_renovate}${use_docs}${use_ai}" "ynyyy"
  assert_equal "${use_audit}${use_funding}${use_pr_template}" "nnn"
  assert_equal "${remove_self}" "n"
}

@test "detect_answers reads a PHP script, an old entry point and a library" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  printf '{\n    "name": "acme/run",\n    "autoload-dev": {\n        "Acme\\\\App\\\\Tests\\\\": "tests/phpunit"\n    },\n    "bin": [\n        "run"\n    ]\n}\n' >composer.json

  (
    detect_answers
    assert_equal "${namespace}" "Acme"
    assert_equal "${php_namespace}" 'Acme\App'
    assert_equal "${use_php_command}${use_php_script}" "ny"
    assert_equal "${php_script_name}" "run"
    assert_equal "${use_shell}" "n"
    assert_equal "${remove_self}" "y"
  )

  mkdir -p src/Command
  (
    detect_answers
    assert_equal "${use_php_command}${use_php_script}" "yn"
    assert_equal "${php_command_name}" "run"
  )

  sed -i.bak '/"bin"/,/]/d' composer.json
  detect_answers
  assert_equal "${use_php_command}${use_php_script}" "nn"
}

@test "detect_answers reads a Node.js project and names an unknown license" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  mkdir -p .github/workflows
  printf '{\n    "name": "@acme-org/tool",\n    "license": "ISC",\n    "author": {\n        "name": "Jane Doe"\n    }\n}\n' >package.json
  # shellcheck disable=SC2016
  echo '${{ secrets.DOCKER_USER }}' >.github/workflows/test-docker.yml
  touch Dockerfile

  detect_answers >output.txt
  assert_file_contains output.txt "Scaffold doesn't offer the ISC license"
  assert_equal "${namespace}" "AcmeOrg"
  assert_equal "${project}" "tool"
  assert_equal "${author}" "Jane Doe"
  assert_equal "${license}" "proprietary"
  assert_equal "${use_php}" "n"
  assert_equal "${docker_registry}" "dockerhub"

  license=""
  sed -i.bak 's/ISC/UNLICENSED/' package.json
  run detect_answers
  assert_success
  assert_output ""
}

@test "detect_answers reads a project without a manifest" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  local root="${BATS_TEST_DIRNAME}/../../.."
  local value

  echo '[![Issues](https://img.shields.io/github/issues/acme-org/my_tool.svg)](https://github.com/acme-org/my_tool/issues)' >README.md
  sed 's/\[year\]/2026/;s/Your Name/Jane Doe/' "${root}/.scaffold/licenses/MIT.txt" >LICENSE
  detect_answers
  assert_equal "${namespace}/${project}/${author}/${license}" "AcmeOrg/my-tool/Jane Doe/MIT"

  # The remote wins over the README.
  git init --quiet
  git remote add origin git@github.com:other-org/app.git
  namespace="" project="" author="" license=""
  detect_answers
  assert_equal "${namespace}/${project}" "OtherOrg/app"

  for value in proprietary BSD-3-Clause; do
    sed 's/\[year\]/2026/;s/Your Name/Jane Doe/' "${root}/.scaffold/licenses/${value}.txt" >LICENSE
    author="" license=""
    detect_answers
    assert_equal "${author}/${license}" "Jane Doe/${value}"
  done

  cp "${root}/.scaffold/licenses/Apache-2.0.txt" LICENSE
  assert_equal "$(license_file_value)" "Apache-2.0"

  cp "${root}/LICENSE" LICENSE
  assert_equal "$(license_file_value)" "GPL-3.0-or-later"

  echo "My own terms" >LICENSE
  assert_equal "$(license_file_value)" ""

  rm LICENSE
  assert_equal "$(license_file_value)" ""
}

@test "detect_answers keeps the answers given as options" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  printf '{\n    "name": "acme/run",\n    "license": "MIT",\n    "bin": [\n        "bin/run"\n    ]\n}\n' >composer.json

  parse_args --namespace=Other --name=app --author="John Doe" --license=Apache-2.0 --php-script-name=main --php-namespace='Other\App' --docker --shell --no-keep --windows
  detect_answers
  assert_equal "${namespace}/${project}/${author}/${license}" "Other/app/John Doe/Apache-2.0"
  assert_equal "${php_script_name}" "main"
  assert_equal "${use_php_command}" ""
  assert_equal "${php_namespace}" 'Other\App'
  assert_equal "${use_docker}${use_shell}${use_windows}${remove_self}" "yyyy"
}

@test "update_resolve_answers lists 1 option per answer of the project" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  printf '{\n    "name": "acme/app",\n    "license": "MIT",\n    "autoload": {\n        "psr-4": {\n            "Acme\\\\App\\\\": "src/"\n        }\n    },\n    "bin": [\n        "bin/run"\n    ]\n}\n' >composer.json
  parse_args --author="Jane O'Doe" --keep --windows

  update_resolve_answers >output.txt
  assert_equal "$(printf '%s\n' "${update_options[@]}")" "--namespace=Acme
--name=app
--author=Jane O'Doe
--license=MIT
--php
--php-namespace=Acme\\App
--php-command
--php-command-name=run
--no-phar
--no-php-script
--no-php-mutation
--no-nodejs
--no-nodejs-typescript
--no-nodejs-library
--no-shell
--no-docker
--no-release-drafter
--no-pr-autoassign
--no-funding
--no-pr-template
--no-renovate
--no-docs
--no-test-actions
--no-audit
--no-schedule
--windows
--no-ai
--keep"

  assert_file_contains output.txt "Answers read from the project's files (28):"
  assert_file_contains output.txt "  --php-command-name=run"
  assert_file_contains output.txt "To correct an answer, run the command again with the right option."
}

@test "every answer is an option of parse_args" {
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

@test "arch_docs_option repeats the architecture docs of the project" {
  cd "${BATS_TEST_TMPDIR}" || return 1
  local skill=".claude/skills/update-architecture-docs"

  assert_equal "$(arch_docs_option)" "--no-ai-arch-docs"

  mkdir -p "${skill}"
  echo "mermaid" >"${skill}/SKILL.md"
  assert_equal "$(arch_docs_option)" "--ai-arch-docs=mermaid"

  echo "plantuml -tsvg" >"${skill}/SKILL.md"
  assert_equal "$(arch_docs_option)" "--ai-arch-docs=plantuml"
}

@test "update_is_project_file tells the project's code from the template" {
  php_command_name="client"
  php_script_name="run"
  shell_command_name="tool"
  local file

  for file in LICENSE src/A.php bin/client client run tool.sh tests/phpunit/ATest.php tests/bats/a.bats docs/content/a.mdx docs/architecture/README.md entrypoint.sh nodejs-script; do
    run update_is_project_file "${file}"
    assert_success
  done

  for file in README.md composer.json tests/bats/_helper.bash tests/bats/package.json tests/nodejs/_helper.js docs/package.json Dockerfile; do
    run update_is_project_file "${file}"
    assert_failure
  done
}

@test "update_file applies each kind of change" {
  create_update
  write_versions same "a\n" "a\n" "local\n"
  write_versions changed "a\n" "b\n" "a\n"
  write_versions image "a\0a" "b\0b" "a\0a"
  write_versions merged "1\n2\n3\n4\n5\n" "1\n2\n3\n4\nT\n" "P\n2\n3\n4\n5\n"
  write_versions finished "a\n" "b\n" "b\n"
  write_versions deleted "a\n" "b\n" -
  write_versions gone "a\n" - -
  write_versions dir/removed "a\n" - "a\n"
  commit_project
  write_versions new/added - "new\n" -

  local file
  for file in same changed image merged finished deleted gone dir/removed new/added; do
    update_file "${file}"
  done

  assert_equal "${update_changed[*]}" "changed image merged"
  assert_equal "${update_added[*]}" "new/added"
  assert_equal "${update_removed[*]}" "dir/removed"
  assert_equal "${update_deleted[*]}" "deleted"
  assert_equal "${#update_conflicts[@]}" "0"

  assert_equal "$(cat same)" "local"
  assert_equal "$(cat changed)" "b"
  cmp image "${update_dir}/target/image"
  assert_equal "$(tr '\n' ' ' <merged)" "P 2 3 4 T "
  assert_equal "$(cat new/added)" "new"
  assert_file_not_exists deleted
  assert_dir_not_exists dir
  assert_equal "$(git diff --name-only --diff-filter=A)" "new/added"
}

@test "update_file reports each kind of conflict" {
  create_update
  echo "ignored" >.gitignore
  write_versions clash "a\n" "template\n" "project\n"
  write_versions both - "template\n" "project\n"
  write_versions removed "a\n" - "project\n"
  write_versions removed-mode "a\n" - "a\n"
  chmod +x removed-mode
  write_versions binary "a\0a" "b\0b" "c\0c"
  write_versions linked "a\n" "b\n" -
  ln -s README.md linked
  mkdir -p outside
  ln -s outside linkdir
  commit_project
  write_versions ignored - "template\n" "project\n"
  mkdir -p "${update_dir}/target/linkdir"
  echo "x" >"${update_dir}/target/linkdir/file"

  local file
  for file in clash both removed removed-mode binary linked ignored linkdir/file; do
    update_file "${file}"
  done

  assert_equal "${#update_conflicts[@]}" "8"
  assert_equal "${update_conflicts[0]}" "clash"
  assert_equal "${update_conflicts[1]}" "both"
  assert_equal "$(cat clash)" "<<<<<<< Project
project
=======
template
>>>>>>> Scaffold 2.0.0"
  assert_file_contains both "<<<<<<< Project"
  assert_equal "$(cat removed)" "project"
  assert_file_exists removed-mode
  assert_equal "$(cat ignored)" "project"
  assert_equal "$(cat README.md)" "readme"
  assert_file_not_exists outside/file
  assert_equal "$(git status --porcelain | tr '\n' ' ')" " M both  M clash "
}

@test "update_file follows a change of the permissions" {
  create_update
  write_versions tool "a\n" "a\n" "a\n"
  write_versions edited "1\n2\n3\n" "1\n2\n3\n" "P\n2\n3\n"
  chmod +x "${update_dir}/target/tool" "${update_dir}/target/edited"
  commit_project

  update_file tool
  update_file edited

  assert_equal "${update_changed[*]}" "tool edited"
  [ -x tool ]
  [ -x edited ]
  assert_equal "$(head -n 1 edited)" "P"
}

@test "update_file changes nothing in a dry run" {
  create_update
  write_versions changed "a\n" "b\n" "a\n"
  write_versions clash "a\n" "template\n" "project\n"
  write_versions removed "a\n" - "a\n"
  commit_project
  write_versions added - "new\n" -
  dry_run=1

  local file
  for file in changed clash removed added; do
    update_file "${file}"
  done

  assert_equal "${update_changed[*]} ${update_conflicts[*]} ${update_removed[*]} ${update_added[*]}" "changed clash removed added"
  assert_equal "$(git status --porcelain)" ""
}

@test "update_lock replaces only the lock file of an unchanged manifest" {
  create_update
  write_versions a.json "1" "2" "1"
  write_versions a.lock "1" "2" "1"
  write_versions b.json "1" "2" "local"
  write_versions b.lock "1" "2" "1"
  write_versions c.json "1" "2" "1"
  write_versions c.lock "1" "2" "local"
  write_versions d.json "1" "1" "1"
  write_versions d.lock "1" "1" "local"
  write_versions e.json "1" "2" "1"
  write_versions e.lock "1" "2" -
  write_versions f.json "1" "2" "1"
  write_versions f.lock - "2" -
  write_versions g.json "1" "2" -
  write_versions h.json "1" "2" "1"
  write_versions h.lock "1" "2" "2"
  commit_project

  local name
  for name in a b c d e f g h; do
    update_lock "${name}.lock" "${name}.json" "refresh ${name}"
  done

  assert_equal "${update_changed[*]}" "a.lock"
  assert_equal "$(cat a.lock)" "2"
  assert_equal "${update_locks[*]}" "b.lock: refresh b c.lock: refresh c f.lock: refresh f"
}

@test "update_keep_license gives the project's license to both versions" {
  create_update
  local manifest='{\n    "license": "%s"\n}\n'
  local lock='{\n    "packages": {\n        "": {\n            "license": "%s"\n        },\n        "dep": {\n            "license": "BSD"\n        }\n    }\n}\n'

  # shellcheck disable=SC2059
  write_versions composer.json "$(printf "${manifest}" GPL)" "$(printf "${manifest}" proprietary)" "$(printf "${manifest}" 'SEE LICENSE IN a/b&c!')"
  # shellcheck disable=SC2059
  write_versions package-lock.json "$(printf "${lock}" GPL)" "$(printf "${lock}" UNLICENSED)" "$(printf "${lock}" ISC)"
  write_versions package.json "{}\n" "{}\n" "{}\n"

  update_keep_license

  local dir
  for dir in base target; do
    assert_file_contains "${update_dir}/${dir}/composer.json" '"license": "SEE LICENSE IN a/b&c!"'
    assert_file_contains "${update_dir}/${dir}/package-lock.json" '"license": "ISC"'
    assert_file_contains "${update_dir}/${dir}/package-lock.json" '"license": "BSD"'
  done
}

@test "update_print_migrations prints the notes between the 2 versions" {
  update_dir="${BATS_TEST_TMPDIR}"
  mkdir -p "${update_dir}/migrations"
  local version
  for version in 1.4.0 2.0.0 2.2.0 2.10.0 3.0.0; do
    echo "Notes of ${version}" >"${update_dir}/migrations/${version}.md"
  done

  update_from="2.0.0"
  update_to="2.10.0"
  run update_print_migrations
  assert_output "
Notes of 2.2.0

Notes of 2.10.0"

  update_from="main"
  update_to="main"
  run update_print_migrations
  assert_output_contains "Notes of 1.4.0"
  assert_output_contains "Notes of 3.0.0"

  rm -Rf "${update_dir}/migrations"
  run update_print_migrations
  assert_success
  assert_output ""
}

##
# Create the archive of a template whose installer keeps the given files.
#
# @param $1 Version.
# @param $2 Name of the installer.
# @param $3 Installer code.
#
create_version() {
  local dir="${BATS_TEST_TMPDIR}/versions/${1}"

  mkdir -p "${dir}/pkg/.scaffold/migrations"
  echo "Notes of ${1}" >"${dir}/pkg/.scaffold/migrations/${1}.md"
  echo "version ${1}" >"${dir}/pkg/config.txt"
  printf '%s\nrm -Rf .scaffold install.sh\n' "${3}" >"${dir}/pkg/${2}"
  tar -czf "${BATS_TEST_TMPDIR}/${1}.tar.gz" -C "${dir}" pkg
}

create_updatable_project() {
  create_project
  printf '{\n    "name": "acme/app",\n    "license": "MIT",\n    "authors": [\n        {\n            "name": "Jane Doe"\n        }\n    ]\n}\n' >composer.json
  echo "version 1.0.0" >config.txt
  commit_project
  git remote add origin https://github.com/acme-org/app.git
  archive_url_for_ref() { echo "file://${BATS_TEST_TMPDIR}/${1}.tar.gz"; }
}

@test "main update runs the installer of each version with the options it has" {
  # Neither text is code of this file: each installer reads its own options.
  # shellcheck disable=SC2016
  create_version 1.0.0 init.sh 'case x in --namespace=*) ;; --no-docker) ;; esac; echo "$*" >"${BATS_TEST_TMPDIR}/args.txt"'
  # shellcheck disable=SC2016
  create_version 2.0.0 install.sh 'case x in --name=*) ;; --github-owner=*) ;; esac; echo "$*" >args.txt'
  create_updatable_project

  run main update --from=1.0.0 --ref=2.0.0
  assert_success
  assert_output_contains "Updated Scaffold 1.0.0 -> 2.0.0."
  assert_output_contains "Notes of 2.0.0"
  assert_output_not_contains "Notes of 1.0.0"
  assert_equal "$(cat config.txt)" "version 2.0.0"
  assert_equal "$(cat args.txt)" "--name=app --github-owner=acme-org"
  assert_equal "$(cat "${BATS_TEST_TMPDIR}/args.txt")" "--namespace=Acme --no-docker"
  assert_output_contains "Name 2.0.0 in the commit message"
  assert_equal "$(git status --porcelain | tr '\n' ' ')" " A args.txt  M config.txt "
  assert_equal "$(find .git -maxdepth 1 -name "scaffold-update*")" ""

  commit_project
  run main update --from=2.0.0 --ref=2.0.0
  assert_success
  assert_output "The project is already on Scaffold 2.0.0."
}

@test "main update names a target that is not a release by its ref" {
  create_version 1.0.0 install.sh ':'
  create_version main install.sh ':'
  create_updatable_project

  run main update --from=1.0.0 --ref=main --dry-run
  assert_success
  assert_output_contains "Dry run: Scaffold 1.0.0 -> main. No file was changed."
  assert_output_not_contains "in the commit message"
  assert_equal "$(git status --porcelain)" ""
}

@test "main update needs --from" {
  create_updatable_project

  run main update --ref=2.0.0
  assert_equal "${status}" "1"
  assert_output_contains "such as --from=1.10.0"
}

@test "main update exits with 2 on a conflict" {
  create_version 1.0.0 install.sh ':'
  create_version 2.0.0 install.sh ':'
  create_updatable_project
  echo "local" >config.txt
  commit_project

  run main update --from=1.0.0 --ref=2.0.0
  assert_equal "${status}" "2"
  assert_output_contains "Conflicts to resolve (1):"
}

@test "main update stops when a version can't be created" {
  create_version 1.0.0 install.sh 'echo "Error: broken installer." >&2; exit 1'
  create_updatable_project

  run main update --from=1.0.0 --ref=2.0.0
  assert_equal "${status}" "1"
  assert_output_contains "failed to create a project from"
  assert_output_contains "Error: broken installer."

  run main update --from=0.0.1 --ref=2.0.0
  assert_equal "${status}" "1"
  assert_output_contains "failed to download the template archive"
  assert_equal "$(git status --porcelain)" ""
  assert_equal "$(find .git -maxdepth 1 -name "scaffold-update*")" ""
}

@test "main update gives no '!' to an installer that doesn't escape it" {
  # shellcheck disable=SC2016
  create_version 1.0.0 install.sh 'case x in --author=*) ;; esac; touch "${BATS_TEST_TMPDIR}/ran"'
  create_version 2.0.0 install.sh ':'
  create_updatable_project

  run main update --from=1.0.0 --ref=2.0.0 --author='A!e;id'
  assert_equal "${status}" "1"
  assert_output_contains "can't take an answer with '!'"
  assert_file_not_exists "${BATS_TEST_TMPDIR}/ran"
  assert_equal "$(git status --porcelain)" ""

  # shellcheck disable=SC2016
  create_version 1.0.0 install.sh 'case x in --author=*) ;; esac; : "s/[\\&!]/"'
  run main update --from=1.0.0 --ref=2.0.0 --author='A!e;id'
  assert_success
}

@test "main rejects --from without the update command" {
  run main --from=1.0.0
  assert_failure
  assert_output_contains "Error: --from works only with the 'update' command."
}
