#!/usr/bin/env bats
#
# Tests for .scaffold/actions/sign-checksums/sign-checksums.sh.
#
# The keys and signatures are real. Only 'curl' is replaced, so no test reaches
# keys.openpgp.org.
# shellcheck disable=SC2030,SC2031,SC2154

load _helper

# Create a key and export both halves.
#
# @param $1 string Name of the key.
# @param $2 string Passphrase, or an empty string for none.
create_key() {
  export GNUPGHOME="${BATS_FILE_TMPDIR}/${1}"
  mkdir -m 700 "${GNUPGHOME}"
  gpg --batch --quiet --pinentry-mode loopback --passphrase "${2}" --quick-generate-key "${1} <${1}@example.com>" ed25519 sign never
  gpg --batch --quiet --pinentry-mode loopback --passphrase "${2}" --armor --export-secret-keys >"${BATS_FILE_TMPDIR}/${1}.private.asc"
  gpg --batch --quiet --armor --export >"${BATS_FILE_TMPDIR}/${1}.public.asc"
  gpgconf --kill gpg-agent
}

setup_file() {
  create_key yoda ''
  create_key luke 'use the force'
}

teardown() {
  gpgconf --kill gpg-agent
}

# Prepare the environment that the action gives the script.
#
# @param $1 string Name of the signing key.
# @param $2 string Name of the key that the keyserver returns, or an empty
#   string when it has none.
prepare() {
  export GNUPGHOME="${BATS_TEST_TMPDIR}/gnupg"
  export RUNNER_TEMP="${BATS_TEST_TMPDIR}/runner"
  export CHECKSUMS="${BATS_TEST_TMPDIR}/release/project.sha256"
  export GPG_PASSPHRASE=''
  export RELEASE_GPG_KEY_EMAIL='yoda+release@example.com'
  GPG_PRIVATE_KEY="$(cat "${BATS_FILE_TMPDIR}/${1}.private.asc")"
  export GPG_PRIVATE_KEY
  export STUB_KEY="${2:+${BATS_FILE_TMPDIR}/${2}.public.asc}"
  export STUB_LOG="${BATS_TEST_TMPDIR}/curl.log"

  mkdir -m 700 "${GNUPGHOME}"
  mkdir -p "${RUNNER_TEMP}" "${BATS_TEST_TMPDIR}/release" "${BATS_TEST_TMPDIR}/bin"
  echo 'checksum  asset' >"${CHECKSUMS}"

  cat >"${BATS_TEST_TMPDIR}/bin/curl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"${STUB_LOG}"
[ -n "${STUB_KEY}" ] || exit 22
while [ "$#" -gt 0 ]; do
  if [ "${1}" = '-o' ]; then
    cp "${STUB_KEY}" "${2}"
  fi
  shift
done
EOF
  chmod +x "${BATS_TEST_TMPDIR}/bin/curl"
  export PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

sign() {
  run bash .scaffold/actions/sign-checksums/sign-checksums.sh
}

@test "signs with a key without a passphrase" {
  prepare yoda yoda
  sign
  assert_success
  assert_file_contains "${CHECKSUMS}.asc" 'BEGIN PGP SIGNATURE'
  assert_file_contains "${STUB_LOG}" 'https://keys.openpgp.org/vks/v1/by-email/yoda%2Brelease%40example.com'
}

@test "signs with a key that has a passphrase" {
  prepare luke luke
  export GPG_PASSPHRASE='use the force'
  sign
  assert_success
  assert_file_contains "${CHECKSUMS}.asc" 'BEGIN PGP SIGNATURE'
}

@test "the signature covers the content of the checksum file" {
  prepare yoda yoda
  sign
  assert_success
  echo 'changed  asset' >"${CHECKSUMS}"
  run gpgv --keyring "${RUNNER_TEMP}/release-key.gpg" "${CHECKSUMS}.asc" "${CHECKSUMS}"
  assert_failure
}

@test "replaces the signature of an earlier run" {
  prepare yoda yoda
  echo 'stale' >"${CHECKSUMS}.asc"
  sign
  assert_success
  assert_file_not_contains "${CHECKSUMS}.asc" 'stale'
}

@test "fails on a wrong passphrase" {
  prepare luke luke
  export GPG_PASSPHRASE='join me'
  sign
  assert_failure
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails without a private key" {
  prepare yoda yoda
  export GPG_PRIVATE_KEY=''
  sign
  assert_failure
  assert_output_contains "::error::The GPG_PRIVATE_KEY secret of the 'release' environment is not set."
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails without a signing address" {
  prepare yoda yoda
  export RELEASE_GPG_KEY_EMAIL=''
  sign
  assert_failure
  assert_output_contains "::error::The RELEASE_GPG_KEY_EMAIL secret of the 'release' environment is not set."
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails on a private key that cannot be imported" {
  prepare yoda yoda
  export GPG_PRIVATE_KEY='not a key'
  sign
  assert_failure
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails when the secret holds 2 keys" {
  prepare yoda yoda
  GPG_PRIVATE_KEY="$(cat "${BATS_FILE_TMPDIR}/yoda.private.asc" "${BATS_FILE_TMPDIR}/luke.private.asc")"
  sign
  assert_failure
  assert_output_contains '::error::GPG_PRIVATE_KEY must hold exactly 1 key.'
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails when the keyserver has no key for the address" {
  prepare yoda ''
  sign
  assert_failure
  assert_output_contains '::error::keys.openpgp.org has no key confirmed for the RELEASE_GPG_KEY_EMAIL address.'
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails when the keyserver confirms another key" {
  prepare yoda luke
  sign
  assert_failure
  assert_output_contains '::error::The key confirmed for the RELEASE_GPG_KEY_EMAIL address on keys.openpgp.org is not signing key '
  assert_file_not_exists "${CHECKSUMS}.asc"
}

@test "fails without a checksum file" {
  prepare yoda yoda
  rm "${CHECKSUMS}"
  sign
  assert_failure
  assert_file_not_exists "${CHECKSUMS}.asc"
}
